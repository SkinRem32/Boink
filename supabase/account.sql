-- ============================================================
--  BOINK! - Inloggen met Google: je voortgang veilig in de cloud.
--
--  Plakken in Supabase -> SQL Editor -> Run. Eén keer is genoeg.
--  Zonder dit werkt het spel gewoon, alleen zonder inloggen.
--
--  Er komt alleen in wat in het spel zelf staat (munten, poppetjes,
--  level enzovoort). Elke speler kan alleen zijn eigen voortgang
--  lezen en opslaan, nooit die van een ander.
-- ============================================================

create table if not exists public.cloud_saves (
  user_id     uuid        primary key references auth.users(id) on delete cascade,
  data        jsonb       not null,
  bijgewerkt  timestamptz not null default now()
);

-- Niemand mag rechtstreeks in de tabel, alleen via de functies hieronder.
alter table public.cloud_saves enable row level security;
revoke all on public.cloud_saves from anon, authenticated;

-- Je eigen voortgang ophalen (leeg als je nog niets bewaard hebt)
create or replace function public.haal_save()
returns table (data jsonb, bijgewerkt timestamptz)
language sql
security definer
set search_path = public
as $$
  select c.data, c.bijgewerkt
  from public.cloud_saves c
  where c.user_id = auth.uid();
$$;

-- Je eigen voortgang opslaan
create or replace function public.bewaar_save(p_data jsonb)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tijd timestamptz := now();
begin
  if auth.uid() is null then
    raise exception 'niet ingelogd';
  end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' or length(p_data::text) > 200000 then
    raise exception 'ongeldige gegevens';
  end if;

  insert into public.cloud_saves (user_id, data, bijgewerkt)
  values (auth.uid(), p_data, v_tijd)
  on conflict (user_id)
  do update set data = excluded.data, bijgewerkt = v_tijd;

  return v_tijd;
end;
$$;

-- "Account verwijderen" in het spel: haalt je voortgang en je account weg.
-- (Dit moet van Google Play: wie een account kan maken, moet hem ook
-- zelf kunnen verwijderen.)
create or replace function public.verwijder_account()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'niet ingelogd';
  end if;
  delete from public.cloud_saves where user_id = auth.uid();
  delete from auth.users where id = auth.uid();
end;
$$;

revoke execute on function public.haal_save() from public, anon;
revoke execute on function public.bewaar_save(jsonb) from public, anon;
revoke execute on function public.verwijder_account() from public, anon;
grant execute on function public.haal_save() to authenticated;
grant execute on function public.bewaar_save(jsonb) to authenticated;
grant execute on function public.verwijder_account() to authenticated;

-- Klaar. Zet daarna Google aan bij Authentication -> Sign In / Providers
-- (zie de README voor de stappen).
