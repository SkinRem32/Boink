-- Waar haken spelers af? (v20.8)
-- Elke nieuwe speler meldt een paar mijlpalen, elk maar 1 keer:
-- app geopend, uitleg klaar, eerste potje, 100 meter, wereld 2, enzovoort.
-- Geen naam, geen e-mail. Alleen de spelerscode, de stap en na hoeveel
-- seconden (sinds de eerste keer openen) hij die stap haalde.

create table if not exists public.stappen (
  speler text not null,
  stap   text not null,
  sec    int  not null default 0,
  dag    date not null default current_date,
  primary key (speler, stap)
);
create index if not exists stappen_stap_dag on public.stappen (stap, dag);
alter table public.stappen enable row level security;
revoke all on public.stappen from anon, authenticated;

create or replace function public.tel_stap(p_speler text, p_stap text, p_sec int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_speler is null or p_speler !~ '^[0-9A-Z]{8,40}$' then return; end if;
  if p_stap is null or not (p_stap = any (array[
    'open','uitleg','uitleg_over','potje1','klaar1','m100','potje3','potje10',
    'wereld2','wereld4','naam','vriend','koop','dag2','dag7'])) then return; end if;
  insert into public.stappen (speler, stap, sec)
  values (p_speler, p_stap, least(greatest(coalesce(p_sec, 0), 0), 100000000))
  on conflict do nothing;
end $$;

-- voor de cijferpagina: van de spelers die in de periode begonnen,
-- hoeveel haalden elke stap, en na hoeveel tijd (mediaan)?
create or replace function public.boink_trechter(p_code text, p_dagen int, p_negeer text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_dagen  int    := least(greatest(coalesce(p_dagen, 30), 1), 365);
  v_negeer text[] := coalesce(p_negeer, '{}'::text[]);
begin
  if not exists (
    select 1 from public.beheer
    where id = 1 and code_hash = encode(sha256(convert_to('boink:' || coalesce(p_code, ''), 'UTF8')), 'hex')
  ) then
    perform pg_sleep(1);
    raise exception 'verkeerde code';
  end if;
  return (
    with nieuw as (
      select speler from public.stappen
      where stap = 'open' and dag > current_date - v_dagen and not (speler = any (v_negeer))
    )
    select coalesce(jsonb_object_agg(s.stap, jsonb_build_object(
             'n', s.n,
             'sec', s.sec)), '{}'::jsonb)
    from (
      select st.stap, count(*) n,
             round(percentile_cont(0.5) within group (order by st.sec))::int sec
      from public.stappen st join nieuw using (speler)
      group by st.stap
    ) s
  );
end $$;

revoke all on function public.tel_stap(text, text, int) from public;
revoke all on function public.boink_trechter(text, int, text[]) from public;
grant execute on function public.tel_stap(text, text, int) to anon, authenticated;
grant execute on function public.boink_trechter(text, int, text[]) to anon, authenticated;
