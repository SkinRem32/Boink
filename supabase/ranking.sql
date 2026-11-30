-- BOINK! live ranking - plak dit één keer in Supabase (SQL Editor) en klik op Run.
-- Het maakt een tabel voor de scores en een veilige manier om ze in te sturen.

create table if not exists public.scores (
  id          bigint generated always as identity primary key,
  device_id   text        not null,
  naam        text        not null,
  score       integer     not null check (score >= 0 and score <= 1000000),
  maand       text        not null,
  updated_at  timestamptz not null default now(),
  unique (device_id, maand)
);

create index if not exists scores_board on public.scores (maand, score desc);

alter table public.scores enable row level security;

-- Iedereen mag de ranglijst lezen.
drop policy if exists "lezen mag" on public.scores;
create policy "lezen mag" on public.scores for select using (true);

-- Schrijven kan alleen via de functie hieronder, nooit rechtstreeks.
-- Zo kan niemand andermans score weggooien of verlagen.
create or replace function public.submit_score(p_device text, p_naam text, p_score integer)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_naam text;
begin
  if p_device is null or length(p_device) < 8 or length(p_device) > 64 then return; end if;
  if p_score is null or p_score < 0 or p_score > 1000000 then return; end if;

  v_naam := left(regexp_replace(coalesce(p_naam, 'Speler'), '[^a-zA-Z0-9 _.\-]', '', 'g'), 16);
  v_naam := trim(v_naam);
  if length(v_naam) = 0 then v_naam := 'Speler'; end if;

  insert into public.scores (device_id, naam, score, maand)
  values (p_device, v_naam, p_score, to_char(now(), 'YYYY-MM'))
  on conflict (device_id, maand) do update
    set score = greatest(public.scores.score, excluded.score),
        naam = excluded.naam,
        updated_at = now();

  insert into public.scores (device_id, naam, score, maand)
  values (p_device, v_naam, p_score, 'alltime')
  on conflict (device_id, maand) do update
    set score = greatest(public.scores.score, excluded.score),
        naam = excluded.naam,
        updated_at = now();
end;
$$;

grant execute on function public.submit_score(text, text, integer) to anon, authenticated;
