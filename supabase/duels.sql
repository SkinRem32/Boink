-- ===== duels.sql =====
-- Echte duels tussen vrienden: je daagt iemand uit, jullie spelen dezelfde toren,
-- en daarna zien jullie allebei wie er won. Alles alleen via deze functies.
create table if not exists public.duels (
  id        bigint generated always as identity primary key,
  van       text not null,
  naar      text not null,
  seed      bigint not null,
  kamer     text not null default replace(gen_random_uuid()::text, '-', ''),
  status    text not null default 'open' check (status in ('open','klaar','nee','weg')),
  van_h     integer,
  naar_h    integer,
  van_data  text,
  naar_data text,
  van_gezien  boolean not null default false,
  naar_gezien boolean not null default false,
  gemaakt   timestamptz not null default now(),
  check (van <> naar)
);
create index if not exists duels_van  on public.duels (van, gemaakt desc);
create index if not exists duels_naar on public.duels (naar, gemaakt desc);
alter table public.duels enable row level security;
revoke all on public.duels from anon, authenticated;

create or replace function public.zijn_vrienden(p_a text, p_b text)
returns boolean language sql stable security definer set search_path = public as $$
  select (exists (select 1 from public.vriendschappen where a = least(p_a, p_b) and b = greatest(p_a, p_b))
       or exists (select 1 from public.uitnodigingen where (nieuw = p_a and van = p_b) or (nieuw = p_b and van = p_a)))
     and not exists (select 1 from public.vriend_weg where (ik = p_a and vriend = p_b) or (ik = p_b and vriend = p_a))
     and not exists (select 1 from public.blokkades where (ik = p_a and wie = p_b) or (ik = p_b and wie = p_a))
$$;

-- een duel zoals ik het zie
create or replace function public.duel_json(d public.duels, p_ik text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', d.id, 'seed', d.seed, 'kamer', d.kamer, 'van_mij', d.van = p_ik,
    'ander', x.wie, 'naam', coalesce(pr.naam, public.speler_naam(x.wie)), 'skin', pr.data->>'skin', 'pro', coalesce(pr.data->>'pro','0') = '1',
    'mijn', case when d.van = p_ik then d.van_h else d.naar_h end,
    'zijn', case when d.van = p_ik then d.naar_h else d.van_h end,
    'status', case when d.status = 'open' and d.gemaakt < now() - interval '3 days' then 'verlopen' else d.status end,
    'gezien', case when d.van = p_ik then d.van_gezien else d.naar_gezien end,
    'sec', floor(extract(epoch from now() - d.gemaakt)),
    'w', (select count(*) from public.duels q where q.status = 'klaar' and ((q.van = p_ik and q.naar = x.wie and q.van_h > q.naar_h) or (q.naar = p_ik and q.van = x.wie and q.naar_h > q.van_h))),
    'v', (select count(*) from public.duels q where q.status = 'klaar' and ((q.van = p_ik and q.naar = x.wie and q.van_h < q.naar_h) or (q.naar = p_ik and q.van = x.wie and q.naar_h < q.van_h))))
  from (select case when d.van = p_ik then d.naar else d.van end as wie) x
  left join public.profielen pr on pr.device_id = x.wie
$$;

create or replace function public.duel_daag(p_ik text, p_sleutel text, p_naar text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare d public.duels;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return jsonb_build_object('fout','sleutel'); end if;
  if p_naar is null or p_naar !~ '^[0-9A-Z]{8,40}$' or p_naar = p_ik then return jsonb_build_object('fout','fout'); end if;
  if not public.zijn_vrienden(p_ik, p_naar) then return jsonb_build_object('fout','geen_vriend'); end if;
  -- twee vrienden kunnen nooit twee open duels tegelijk hebben
  perform pg_advisory_xact_lock(hashtext(least(p_ik,p_naar) || greatest(p_ik,p_naar)));
  select * into d from public.duels where status = 'open' and gemaakt > now() - interval '3 days'
    and ((van = p_ik and naar = p_naar) or (van = p_naar and naar = p_ik)) order by id desc limit 1;
  if found then return public.duel_json(d, p_ik) || jsonb_build_object('al', true); end if;
  if (select count(*) from public.duels where van = p_ik and gemaakt > now() - interval '1 day') >= 60 then return jsonb_build_object('fout','vol'); end if;
  -- oude opnames weg, de uitslag blijft
  update public.duels set van_data = null, naar_data = null
    where (van = p_ik or naar = p_ik) and gemaakt < now() - interval '14 days' and (van_data is not null or naar_data is not null);
  insert into public.duels (van, naar, seed) values (p_ik, p_naar, floor(random() * 1000000)::bigint) returning * into d;
  return public.duel_json(d, p_ik);
end $$;

-- mijn potje is klaar. Alleen de eerste keer telt.
create or replace function public.duel_klaar(p_ik text, p_sleutel text, p_id bigint, p_h integer, p_data text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare d public.duels; v_data text := p_data;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return jsonb_build_object('fout','sleutel'); end if;
  if p_h is null or p_h < 0 or p_h > 200000 then return jsonb_build_object('fout','fout'); end if;
  if v_data is not null and (length(v_data) > 60000 or v_data !~ '^[0-9,;-]+$') then v_data := null; end if;
  select * into d from public.duels where id = p_id and (van = p_ik or naar = p_ik) for update;
  if not found then return jsonb_build_object('fout','weg'); end if;
  if d.status = 'open' then
    if d.van = p_ik and d.van_h is null then
      update public.duels set van_h = p_h, van_data = v_data where id = p_id returning * into d;
    elsif d.naar = p_ik and d.naar_h is null then
      update public.duels set naar_h = p_h, naar_data = v_data where id = p_id returning * into d;
    end if;
    if d.van_h is not null and d.naar_h is not null then
      update public.duels set status = 'klaar' where id = p_id returning * into d;
    end if;
  end if;
  return public.duel_json(d, p_ik);
end $$;

-- nee, dank je (of: ik trek hem in)
create or replace function public.duel_nee(p_ik text, p_sleutel text, p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  update public.duels set status = case when naar = p_ik then 'nee' else 'weg' end,
      van_gezien = van_gezien or van = p_ik, naar_gezien = naar_gezien or naar = p_ik or van = p_ik
    where id = p_id and status = 'open' and (van = p_ik or naar = p_ik);
  return 'ok';
end $$;

create or replace function public.mijn_duels(p_ik text, p_sleutel text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(public.duel_json(d, p_ik) order by d.id desc) from (
    select * from public.duels where (van = p_ik or naar = p_ik) and gemaakt > now() - interval '7 days'
      and status <> 'weg' and not (status = 'nee' and naar = p_ik)
      and not exists (select 1 from public.blokkades b where (b.ik = van and b.wie = naar) or (b.ik = naar and b.wie = van))
    order by id desc limit 30) d), '[]'::jsonb);
end $$;

create or replace function public.duel_geest(p_ik text, p_sleutel text, p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return null; end if;
  return (select jsonb_build_object('data', case when d.van = p_ik then d.naar_data else d.van_data end, 'kleur', k.kleur)
    from public.duels d left join public.geest_kleuren k on k.speler = case when d.van = p_ik then d.naar else d.van end
    where d.id = p_id and (d.van = p_ik or d.naar = p_ik));
end $$;

create or replace function public.duel_gezien(p_ik text, p_sleutel text, p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  update public.duels set van_gezien = van_gezien or van = p_ik, naar_gezien = naar_gezien or naar = p_ik
    where id = p_id and (van = p_ik or naar = p_ik) and status <> 'open';
  return 'ok';
end $$;

-- wie alles laat wissen, verdwijnt ook uit de duels
create or replace function public.duels_opruimen() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from public.duels where van = old.speler or naar = old.speler; return old; end $$;
drop trigger if exists duels_weg on public.sleutels;
create trigger duels_weg after delete on public.sleutels for each row execute function public.duels_opruimen();

do $$ declare f text; begin
  foreach f in array array['zijn_vrienden(text,text)','duel_json(public.duels,text)','duels_opruimen()'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated'; end loop;
  foreach f in array array['duel_daag(text,text,text)','duel_klaar(text,text,bigint,integer,text)','duel_nee(text,text,bigint)','mijn_duels(text,text)','duel_geest(text,text,bigint)','duel_gezien(text,text,bigint)'] loop
    execute 'revoke all on function public.' || f || ' from public'; execute 'grant execute on function public.' || f || ' to anon, authenticated'; end loop;
end $$;
