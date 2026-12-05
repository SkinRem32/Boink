-- ============================================================
--  BOINK! - Vrienden uitnodigen met bonus.
--
--  Plakken in Supabase -> SQL Editor -> Run. Eén keer is genoeg.
--  Draai eerst cijfers.sql (die maakt de lijst met spelers).
--
--  Zo werkt het:
--  - Een nieuwe speler vult de code van een vriend in: hij krijgt
--    1.000 munten (dat doet het spel zelf).
--  - Haalt die nieuwe speler level 5, dan krijgt de vriend 1.500 munten.
--  - Koopt de nieuwe speler iets, dan krijgt de vriend 20% van die munten
--    (of 2.000 munten bij PRO).
--  - Alles in munten, nooit echt geld.
--
--  Elke telefoon heeft een geheime sleutel. Zo kan niemand anders met
--  jouw (openbare) vriendcode jouw bonus ophalen.
-- ============================================================

create table if not exists public.sleutels (
  speler        text primary key,
  sleutel_hash  text not null,
  gemaakt       timestamptz not null default now()
);

create table if not exists public.uitnodigingen (
  nieuw     text primary key,
  van       text not null,
  dag       date not null default current_date,
  level5    boolean not null default false,
  constraint niet_jezelf check (nieuw <> van)
);
create index if not exists uitnodigingen_van on public.uitnodigingen (van);

create table if not exists public.uitnodig_bonus (
  id         bigserial primary key,
  van        text not null,
  nieuw      text not null,
  soort      text not null,
  munten     int  not null,
  uniek      text not null unique,
  gemaakt    timestamptz not null default now(),
  opgehaald  boolean not null default false
);
create index if not exists uitnodig_bonus_van on public.uitnodig_bonus (van);

alter table public.sleutels       enable row level security;
alter table public.uitnodigingen  enable row level security;
alter table public.uitnodig_bonus enable row level security;
revoke all on public.sleutels, public.uitnodigingen, public.uitnodig_bonus from anon, authenticated;

-- De eerste keer wordt de sleutel van een speler onthouden. Daarna moet hij kloppen.
create or replace function public.sleutel_ok(p_speler text, p_sleutel text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hash text;
begin
  if p_speler is null or p_speler !~ '^[0-9A-Z]{8,40}$' then return false; end if;
  if p_sleutel is null or length(p_sleutel) < 16 or length(p_sleutel) > 80 then return false; end if;
  v_hash := encode(sha256(convert_to('boinksleutel:' || p_sleutel, 'UTF8')), 'hex');
  insert into public.sleutels (speler, sleutel_hash) values (p_speler, v_hash)
  on conflict (speler) do nothing;
  return exists (select 1 from public.sleutels where speler = p_speler and sleutel_hash = v_hash);
end;
$$;

-- Het spel meldt zijn sleutel meteen bij de eerste keer opstarten, nog voordat
-- iemand jouw vriendcode kent. Daarna kan niemand anders hem meer zetten.
create or replace function public.meld_sleutel(p_speler text, p_sleutel text)
returns boolean
language sql
security definer
set search_path = public
as $$ select public.sleutel_ok(p_speler, p_sleutel) $$;

-- Een nieuwe speler vult de code van zijn vriend in.
-- Antwoord: ok, sleutel, onbekend, al, te_laat, vol of fout
create or replace function public.meld_uitnodiging(p_nieuw text, p_sleutel text, p_van text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_eerste date;
begin
  if p_van is null or p_van !~ '^[0-9A-Z]{8,40}$' or p_nieuw = p_van then return 'fout'; end if;
  if not public.sleutel_ok(p_nieuw, p_sleutel) then return 'sleutel'; end if;
  if exists (select 1 from public.uitnodigingen where nieuw = p_nieuw) then return 'al'; end if;
  if not exists (select 1 from public.spelers where speler = p_van)
     and not exists (select 1 from public.sleutels where speler = p_van) then return 'onbekend'; end if;
  -- alleen voor nieuwe spelers: binnen 7 dagen na je eerste potje
  select eerste into v_eerste from public.spelers where speler = p_nieuw;
  if v_eerste is not null and v_eerste < current_date - 7 then return 'te_laat'; end if;
  -- niet eindeloos: hooguit 30 nieuwe vrienden per 30 dagen
  if (select count(*) from public.uitnodigingen where van = p_van and dag > current_date - 30) >= 30 then return 'vol'; end if;
  -- je kunt niet de vriend uitnodigen die jou zelf uitnodigde
  if exists (select 1 from public.uitnodigingen where nieuw = p_van and van = p_nieuw) then return 'fout'; end if;
  insert into public.uitnodigingen (nieuw, van) values (p_nieuw, p_van);
  return 'ok';
end;
$$;

-- De nieuwe speler haalt level 5 of koopt iets: zet een bonus klaar voor zijn vriend.
create or replace function public.meld_mijlpaal(p_nieuw text, p_sleutel text, p_soort text, p_product text, p_id text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_van text; v_dag date; v_munten int;
begin
  if not public.sleutel_ok(p_nieuw, p_sleutel) then return 'sleutel'; end if;
  select van, dag into v_van, v_dag from public.uitnodigingen where nieuw = p_nieuw;
  if v_van is null then return 'geen'; end if;

  if p_soort = 'level5' then
    update public.uitnodigingen set level5 = true where nieuw = p_nieuw;
    insert into public.uitnodig_bonus (van, nieuw, soort, munten, uniek)
    values (v_van, p_nieuw, 'level5', 1500, 'l5:' || p_nieuw)
    on conflict (uniek) do nothing;
    return 'ok';
  end if;

  if p_soort = 'koop' then
    if v_dag < current_date - 365 then return 'te_laat'; end if;
    if p_id is null or length(p_id) < 6 or length(p_id) > 300 then return 'fout'; end if;
    v_munten := case p_product
      when 'munten_2000'  then 400
      when 'munten_6500'  then 1300
      when 'munten_14000' then 2800
      when 'munten_32000' then 6400
      when 'boink_pro'    then 2000
      else 0 end;
    if v_munten = 0 then return 'fout'; end if;
    -- hooguit 20.000 aan aankoop-bonus per vriend per maand
    if coalesce((select sum(munten) from public.uitnodig_bonus
                 where van = v_van and soort = 'koop' and gemaakt > now() - interval '30 days'), 0) + v_munten > 20000 then
      return 'vol';
    end if;
    insert into public.uitnodig_bonus (van, nieuw, soort, munten, uniek)
    values (v_van, p_nieuw, 'koop', v_munten, 'k:' || p_id)
    on conflict (uniek) do nothing;
    return 'ok';
  end if;
  return 'fout';
end;
$$;

-- De uitnodiger haalt zijn bonus op (en ziet hoeveel vrienden hij heeft).
create or replace function public.haal_uitnodig_bonus(p_van text, p_sleutel text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_munten int; v_lijst jsonb;
begin
  if not public.sleutel_ok(p_van, p_sleutel) then
    return jsonb_build_object('fout', 'sleutel');
  end if;
  with op as (
    update public.uitnodig_bonus set opgehaald = true
    where van = p_van and not opgehaald
    returning soort, munten
  )
  select coalesce(sum(munten),0), coalesce(jsonb_agg(jsonb_build_object('soort', soort, 'munten', munten)), '[]'::jsonb)
  into v_munten, v_lijst from op;
  return jsonb_build_object(
    'munten',   v_munten,
    'lijst',    v_lijst,
    'vrienden', (select count(*) from public.uitnodigingen where van = p_van),
    'level5',   (select count(*) from public.uitnodigingen where van = p_van and level5),
    'verdiend', (select coalesce(sum(munten),0) from public.uitnodig_bonus where van = p_van)
  );
end;
$$;

-- "Mijn gegevens wissen" in het spel haalt dit ook weg
create or replace function public.wis_uitnodigen(p_speler text, p_sleutel text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.sleutel_ok(p_speler, p_sleutel) then return; end if;
  delete from public.uitnodig_bonus where van = p_speler;
  delete from public.uitnodigingen where nieuw = p_speler;
  delete from public.sleutels where speler = p_speler;
end;
$$;

revoke execute on function public.sleutel_ok(text,text) from public, anon, authenticated;
revoke execute on function public.meld_uitnodiging(text,text,text) from public;
revoke execute on function public.meld_mijlpaal(text,text,text,text,text) from public;
revoke execute on function public.haal_uitnodig_bonus(text,text) from public;
revoke execute on function public.meld_sleutel(text,text) from public;
grant execute on function public.meld_sleutel(text,text) to anon, authenticated;
grant execute on function public.meld_uitnodiging(text,text,text) to anon, authenticated;
grant execute on function public.meld_mijlpaal(text,text,text,text,text) to anon, authenticated;
grant execute on function public.haal_uitnodig_bonus(text,text) to anon, authenticated;
revoke execute on function public.wis_uitnodigen(text,text) from public;
grant execute on function public.wis_uitnodigen(text,text) to anon, authenticated;
