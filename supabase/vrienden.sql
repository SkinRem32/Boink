-- Vrienden op de server (v20.5)
-- Voeg jij iemand toe, dan staat het ook voor hem op de server. Zo zie je
-- elkaar allebei, ook als maar een van de twee de code invulde.
-- Wie een vriend verwijdert, ziet hem niet meer terug (tot hij hem zelf weer toevoegt).

create table if not exists public.vriendschappen (
  a text not null,
  b text not null,
  sinds date not null default current_date,
  primary key (a, b),
  check (a < b)
);
create index if not exists vriendschappen_b on public.vriendschappen (b);
alter table public.vriendschappen enable row level security;
revoke all on public.vriendschappen from anon, authenticated;

create table if not exists public.vriend_weg (
  ik text not null,
  vriend text not null,
  primary key (ik, vriend)
);
alter table public.vriend_weg enable row level security;
revoke all on public.vriend_weg from anon, authenticated;

-- bestaat deze speler?
create or replace function public.speler_bekend(p text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.spelers where speler = p)
      or exists (select 1 from public.sleutels where speler = p)
      or exists (select 1 from public.profielen where device_id = p)
      or exists (select 1 from public.scores where device_id = p)
      or exists (select 1 from public.uitnodigingen where nieuw = p or van = p);
$$;
revoke all on function public.speler_bekend(text) from public, anon, authenticated;

create or replace function public.voeg_vriend(p_ik text, p_sleutel text, p_vriend text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if p_vriend is null or p_vriend !~ '^[0-9A-Z]{8,40}$' or p_vriend = p_ik then return 'fout'; end if;
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if not public.speler_bekend(p_vriend) then return 'onbekend'; end if;
  delete from public.vriend_weg where ik = p_ik and vriend = p_vriend;
  if exists (select 1 from public.vriendschappen where a = least(p_ik, p_vriend) and b = greatest(p_ik, p_vriend)) then return 'al'; end if;
  -- niet eindeloos: hooguit 200 vrienden
  if (select count(*) from public.vriendschappen where a = p_ik or b = p_ik) >= 200 then return 'vol'; end if;
  insert into public.vriendschappen (a, b) values (least(p_ik, p_vriend), greatest(p_ik, p_vriend))
  on conflict do nothing;
  return 'ok';
end $$;

create or replace function public.mijn_vrienden(p_ik text, p_sleutel text)
returns text[] language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return array[]::text[]; end if;
  return coalesce((
    select array_agg(distinct v) from (
      select case when a = p_ik then b else a end as v from public.vriendschappen where a = p_ik or b = p_ik
      union select nieuw from public.uitnodigingen where van = p_ik
      union select van from public.uitnodigingen where nieuw = p_ik
    ) x
    where v <> p_ik and v not in (select vriend from public.vriend_weg where ik = p_ik)
  ), array[]::text[]);
end $$;

create or replace function public.verwijder_vriend(p_ik text, p_sleutel text, p_vriend text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if p_vriend is null or p_vriend !~ '^[0-9A-Z]{8,40}$' then return 'fout'; end if;
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  delete from public.vriendschappen where a = least(p_ik, p_vriend) and b = greatest(p_ik, p_vriend);
  insert into public.vriend_weg (ik, vriend) values (p_ik, p_vriend) on conflict do nothing;
  return 'ok';
end $$;

revoke all on function public.voeg_vriend(text, text, text) from public;
revoke all on function public.mijn_vrienden(text, text) from public;
revoke all on function public.verwijder_vriend(text, text, text) from public;
grant execute on function public.voeg_vriend(text, text, text) to anon, authenticated;
grant execute on function public.mijn_vrienden(text, text) to anon, authenticated;
grant execute on function public.verwijder_vriend(text, text, text) to anon, authenticated;
