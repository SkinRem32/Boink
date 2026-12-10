-- Blokkeren en spelers uit de ranglijst toevoegen (v20.6)
-- Wie jij blokkeert, kan jou niet meer als vriend toevoegen. Jullie zien
-- elkaar niet meer in de vriendenlijst. Jij ziet hem ook niet in de ranglijst.

create table if not exists public.blokkades (
  ik text not null,
  wie text not null,
  sinds date not null default current_date,
  primary key (ik, wie)
);
create index if not exists blokkades_wie on public.blokkades (wie);
alter table public.blokkades enable row level security;
revoke all on public.blokkades from anon, authenticated;

create or replace function public.blokkeer(p_ik text, p_sleutel text, p_wie text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if p_wie is null or p_wie !~ '^[0-9A-Z]{8,40}$' or p_wie = p_ik then return 'fout'; end if;
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if (select count(*) from public.blokkades where ik = p_ik) >= 500 then return 'vol'; end if;
  insert into public.blokkades (ik, wie) values (p_ik, p_wie) on conflict do nothing;
  delete from public.vriendschappen where a = least(p_ik, p_wie) and b = greatest(p_ik, p_wie);
  insert into public.vriend_weg (ik, vriend) values (p_ik, p_wie) on conflict do nothing;
  return 'ok';
end $$;

create or replace function public.deblokkeer(p_ik text, p_sleutel text, p_wie text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if p_wie is null or p_wie !~ '^[0-9A-Z]{8,40}$' then return 'fout'; end if;
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  delete from public.blokkades where ik = p_ik and wie = p_wie;
  return 'ok';
end $$;

-- toevoegen: niet als de ander jou blokkeerde; zelf toevoegen heft jouw blokkade op
create or replace function public.voeg_vriend(p_ik text, p_sleutel text, p_vriend text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if p_vriend is null or p_vriend !~ '^[0-9A-Z]{8,40}$' or p_vriend = p_ik then return 'fout'; end if;
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if not public.speler_bekend(p_vriend) then return 'onbekend'; end if;
  if exists (select 1 from public.blokkades where ik = p_vriend and wie = p_ik) then return 'onbekend'; end if;
  delete from public.blokkades where ik = p_ik and wie = p_vriend;
  delete from public.vriend_weg where ik = p_ik and vriend = p_vriend;
  if exists (select 1 from public.vriendschappen where a = least(p_ik, p_vriend) and b = greatest(p_ik, p_vriend)) then return 'al'; end if;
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
    where v <> p_ik
      and v not in (select vriend from public.vriend_weg where ik = p_ik)
      and v not in (select wie from public.blokkades where ik = p_ik)
      and v not in (select ik from public.blokkades where wie = p_ik)
  ), array[]::text[]);
end $$;

revoke all on function public.blokkeer(text, text, text) from public;
revoke all on function public.deblokkeer(text, text, text) from public;
grant execute on function public.blokkeer(text, text, text) to anon, authenticated;
grant execute on function public.deblokkeer(text, text, text) to anon, authenticated;
revoke all on function public.voeg_vriend(text, text, text) from public;
revoke all on function public.mijn_vrienden(text, text) from public;
grant execute on function public.voeg_vriend(text, text, text) to anon, authenticated;
grant execute on function public.mijn_vrienden(text, text) to anon, authenticated;

-- de ranglijst laat ook de spelerscode zien (die stond al open in scores),
-- zodat je iemand uit de ranglijst als vriend kunt toevoegen
create or replace view public.ranglijst with (security_invoker = true) as
 select s.naam, s.score, s.maand,
    (coalesce((p.data ->> 'pro'), '0') = any (array['1', 'true'])) as pro,
    s.device_id
   from public.scores s
   left join public.profielen p on p.device_id = s.device_id;
