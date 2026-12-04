-- ============================================================
--  BOINK! - Openbaar profiel, zodat vrienden je stats kunnen zien
--  (level, poppetje, werelden, eindbazen, potjes, bekers).
--
--  Plakken in Supabase -> SQL Editor -> Run. Eén keer is genoeg.
--  Zonder dit werkt het spel gewoon. Vrienden zien dan alleen je
--  record, je score van deze maand en je toren van vandaag.
-- ============================================================

create table if not exists public.profielen (
  device_id   text        primary key,
  naam        text        not null,
  data        jsonb       not null default '{}'::jsonb,
  bijgewerkt  timestamptz not null default now()
);

alter table public.profielen enable row level security;

-- iedereen mag profielen lezen (net als de ranglijst)
drop policy if exists "profielen lezen" on public.profielen;
create policy "profielen lezen" on public.profielen
  for select to anon, authenticated using (true);

-- schrijven kan alleen via deze functie, met controles
create or replace function public.submit_profiel(
  p_device text,
  p_naam   text,
  p_data   jsonb
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_naam text;
begin
  if p_device is null or length(p_device) < 8 or length(p_device) > 40 then
    raise exception 'ongeldig apparaat';
  end if;
  v_naam := left(regexp_replace(coalesce(p_naam,''), '[^a-zA-Z0-9 _.-]', '', 'g'), 16);
  if v_naam = '' then
    raise exception 'lege naam';
  end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' or length(p_data::text) > 1500 then
    raise exception 'ongeldige gegevens';
  end if;

  insert into public.profielen (device_id, naam, data, bijgewerkt)
  values (p_device, v_naam, p_data, now())
  on conflict (device_id)
  do update set naam = excluded.naam, data = excluded.data, bijgewerkt = now();
end;
$$;

-- "Mijn gegevens wissen" in het spel haalt ook het profiel weg
create or replace function public.delete_profiel(p_device text)
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.profielen where device_id = p_device;
$$;

grant execute on function public.submit_profiel(text, text, jsonb) to anon, authenticated;
grant execute on function public.delete_profiel(text) to anon, authenticated;

-- De ranglijst met een PRO-vlag, zodat PRO-spelers een gouden naam krijgen.
-- Er staat geen apparaatcode in, alleen naam, score, maand en of je PRO hebt.
create or replace view public.ranglijst
with (security_invoker = false) as
  select s.naam, s.score, s.maand,
         coalesce(p.data->>'pro', '0') in ('1', 'true') as pro
  from public.scores s
  left join public.profielen p on p.device_id = s.device_id;

grant select on public.ranglijst to anon, authenticated;

-- Klaar. Het spel stuurt je profiel vanzelf na elk potje.
