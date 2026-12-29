-- ============================================================
--  BOINK! - ALLES IN EEN KEER
--  1. Zoek hieronder ZET-HIER-JE-CODE (Ctrl+F). Het staat er 1 keer in.
--     Verander het in je eigen geheime code, minstens 12 tekens.
--     Laat de ' ' eromheen staan. Schrijf je code ergens op!
--  2. Klik op Run. Je mag dit vaker draaien, er gaat niets kapot.
-- ============================================================

-- ################ ranking.sql ################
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

-- ################ profiel.sql ################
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

-- ################ toren.sql ################
-- ============================================================
--  BOINK! - Dagklassement voor de Dagelijkse Toren
--  Optioneel. Zonder dit werkt de Toren gewoon, alleen zie je
--  dan geen lijstje van de beste spelers van vandaag.
--
--  Plakken in Supabase -> SQL Editor -> Run.
--  Je gebruikt dezelfde tabel 'scores' als het gewone klassement;
--  de torenscores staan apart onder maand = 'toren-JJJJ-MM-DD'.
-- ============================================================

create or replace function public.submit_tower(
  p_device text,
  p_naam   text,
  p_score  integer,
  p_dag    text
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_naam text;
  v_dag  text;
begin
  -- naam opschonen: alleen gewone tekens, maximaal 16 lang
  v_naam := left(regexp_replace(coalesce(p_naam,''), '[^a-zA-Z0-9 _.-]', '', 'g'), 16);
  if v_naam = '' then
    raise exception 'lege naam';
  end if;

  -- datum moet er uitzien als 2026-11-30, en niet in de toekomst liggen
  if p_dag !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'ongeldige datum';
  end if;
  if p_dag::date > (now() at time zone 'utc')::date then
    raise exception 'datum ligt in de toekomst';
  end if;
  -- alleen vandaag en gisteren mogen nog ingestuurd worden
  if p_dag::date < (now() at time zone 'utc')::date - 1 then
    raise exception 'deze toren is gesloten';
  end if;

  if p_score < 0 or p_score > 1000000 then
    raise exception 'onmogelijke score';
  end if;

  v_dag := 'toren-' || p_dag;

  insert into public.scores (device_id, naam, score, maand)
  values (p_device, v_naam, p_score, v_dag)
  on conflict (device_id, maand)
  do update set score = greatest(public.scores.score, excluded.score),
                naam  = excluded.naam;
end;
$$;

grant execute on function public.submit_tower(text, text, integer, text) to anon, authenticated;

-- Klaar. Het spel vult de lijst vanzelf zodra je dit hebt gedraaid.

-- ============================================================
--  Recht om vergeten te worden
--  Hiermee kan een speler in het spel zelf zijn naam en score
--  van de ranglijst halen. De knop staat onder Ranking.
-- ============================================================

create or replace function public.delete_score(p_device text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_device is null or length(p_device) < 8 then
    raise exception 'ongeldige code';
  end if;
  delete from public.scores where device_id = p_device;
end;
$$;

grant execute on function public.delete_score(text) to anon, authenticated;

-- ################ cijfers.sql ################
-- ============================================================
--  BOINK! - Je eigen cijfers: hoeveel spelers, wie komt terug,
--  hoeveel potjes, reclames en aankopen.
--
--  Plakken in Supabase -> SQL Editor -> Run. Eén keer is genoeg.
--
--  STAP 1: verander hieronder ZET-HIER-JE-CODE (zie bovenaan) in een eigen code
--          (minstens 12 tekens, bijvoorbeeld drie woorden en een getal).
--          Met die code open je straks de cijferpagina.
--  STAP 2: klik op Run.
--
--  Wat er bewaard wordt: alleen de spelerscode (een willekeurige code),
--  de dag, aantallen (potjes, reclames, minuten), platform en versie.
--  Geen namen, geen e-mail, geen locatie.
-- ============================================================

create table if not exists public.beheer (
  id         int  primary key default 1 check (id = 1),
  code_hash  text not null
);

-- >>> HIER JE EIGEN CODE INVULLEN <<<
insert into public.beheer (id, code_hash)
values (1, encode(sha256(convert_to('boink:' || 'ZET-HIER-JE-CODE', 'UTF8')), 'hex'))
on conflict (id) do update set code_hash = excluded.code_hash;

create table if not exists public.spelers (
  speler    text    primary key,
  eerste    date    not null,
  laatst    date    not null,
  platform  text    not null default '',
  versie    text    not null default '',
  ingelogd  boolean not null default false,
  pro       boolean not null default false
);

create table if not exists public.bezoeken (
  speler    text not null,
  dag       date not null,
  potjes    int  not null default 0,
  reclames  int  not null default 0,
  minuten   int  not null default 0,
  primary key (speler, dag)
);

create table if not exists public.aankopen (
  id        text primary key,
  speler    text not null,
  product   text not null,
  dag       date not null,
  platform  text not null default '',
  tijd      timestamptz not null default now()
);

create index if not exists bezoeken_dag on public.bezoeken (dag);
create index if not exists spelers_eerste on public.spelers (eerste);
create index if not exists aankopen_dag on public.aankopen (dag);

-- Niemand mag rechtstreeks in deze tabellen, alleen via de functies.
alter table public.beheer   enable row level security;
alter table public.spelers  enable row level security;
alter table public.bezoeken enable row level security;
alter table public.aankopen enable row level security;
revoke all on public.beheer, public.spelers, public.bezoeken, public.aankopen from anon, authenticated;

-- ---------- Het spel meldt zich: "ik heb vandaag gespeeld" ----------
-- De aantallen zijn de stand van vandaag. Komt hij vaker binnen, dan
-- blijft het hoogste getal staan, dus dubbel tellen kan niet.
create or replace function public.tel_bezoek(
  p_speler   text,
  p_dag      date,
  p_eerste   date,
  p_potjes   int,
  p_reclames int,
  p_minuten  int,
  p_platform text,
  p_versie   text,
  p_ingelogd boolean,
  p_pro      boolean
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_platform text := left(regexp_replace(coalesce(p_platform,''), '[^a-z]', '', 'g'), 12);
  v_versie   text := left(regexp_replace(coalesce(p_versie,''), '[^a-zA-Z0-9.]', '', 'g'), 12);
  v_eerste   date;
begin
  if p_speler is null or p_speler !~ '^[0-9A-Z]{8,40}$' then
    raise exception 'ongeldige speler';
  end if;
  if p_dag is null or p_dag < current_date - 1 or p_dag > current_date + 1 then
    raise exception 'ongeldige dag';
  end if;
  v_eerste := least(coalesce(p_eerste, p_dag), p_dag);
  if v_eerste < date '2025-01-01' then
    v_eerste := p_dag;
  end if;

  insert into public.spelers (speler, eerste, laatst, platform, versie, ingelogd, pro)
  values (p_speler, v_eerste, p_dag, v_platform, v_versie, coalesce(p_ingelogd,false), coalesce(p_pro,false))
  on conflict (speler) do update set
    eerste   = least(spelers.eerste, excluded.eerste),
    laatst   = greatest(spelers.laatst, excluded.laatst),
    platform = excluded.platform,
    versie   = excluded.versie,
    ingelogd = excluded.ingelogd,
    pro      = excluded.pro;

  insert into public.bezoeken (speler, dag, potjes, reclames, minuten)
  values (p_speler, p_dag,
          least(greatest(coalesce(p_potjes,0),0),2000),
          least(greatest(coalesce(p_reclames,0),0),500),
          least(greatest(coalesce(p_minuten,0),0),1440))
  on conflict (speler, dag) do update set
    potjes   = greatest(bezoeken.potjes,   excluded.potjes),
    reclames = greatest(bezoeken.reclames, excluded.reclames),
    minuten  = greatest(bezoeken.minuten,  excluded.minuten);
end;
$$;

-- ---------- Een echte aankoop (met geld) ----------
create or replace function public.tel_aankoop(
  p_id       text,
  p_speler   text,
  p_product  text,
  p_dag      date,
  p_platform text
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_id is null or length(p_id) < 6 or length(p_id) > 300 then
    raise exception 'ongeldige aankoop';
  end if;
  if p_speler is null or p_speler !~ '^[0-9A-Z]{8,40}$' then
    raise exception 'ongeldige speler';
  end if;
  if p_product is null or p_product !~ '^[a-z0-9_]{3,40}$' then
    raise exception 'ongeldig product';
  end if;
  if p_dag is null or p_dag < current_date - 1 or p_dag > current_date + 1 then
    raise exception 'ongeldige dag';
  end if;
  insert into public.aankopen (id, speler, product, dag, platform)
  values (p_id, p_speler, p_product, p_dag,
          left(regexp_replace(coalesce(p_platform,''), '[^a-z]', '', 'g'), 12))
  on conflict (id) do nothing;
end;
$$;

-- ---------- "Mijn gegevens wissen" haalt ook je cijfers weg ----------
create or replace function public.wis_cijfers(p_speler text)
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.bezoeken where speler = p_speler;
  delete from public.aankopen where speler = p_speler;
  delete from public.spelers  where speler = p_speler;
$$;

-- ---------- Alles voor de cijferpagina (alleen met jouw code) ----------
create or replace function public.boink_cijfers(
  p_code   text,
  p_tot    date,
  p_dagen  int,
  p_negeer text[]
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dagen  int    := least(greatest(coalesce(p_dagen,30),7),365);
  v_tot    date   := least(greatest(coalesce(p_tot,current_date), current_date - 1), current_date + 1);
  v_van    date;
  v_negeer text[] := coalesce(p_negeer, '{}'::text[]);
  v_uit    jsonb;
begin
  if not exists (
    select 1 from public.beheer
    where id = 1 and code_hash = encode(sha256(convert_to('boink:' || coalesce(p_code,''), 'UTF8')), 'hex')
  ) then
    perform pg_sleep(1);
    raise exception 'verkeerde code';
  end if;
  v_van := v_tot - (v_dagen - 1);

  select jsonb_build_object(
    'tot', v_tot,
    'dagen', v_dagen,

    -- per dag: actieve spelers, nieuwe spelers, potjes, reclames, aankopen
    'reeks', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'dag', g.dag,
        'actief',   coalesce(b.actief,0),
        'nieuw',    coalesce(n.nieuw,0),
        'potjes',   coalesce(b.potjes,0),
        'reclames', coalesce(b.reclames,0),
        'minuten',  coalesce(b.minuten,0),
        'aankopen', coalesce(a.aantal,0)
      ) order by g.dag), '[]'::jsonb)
      from (select d::date as dag from generate_series(v_van, v_tot, interval '1 day') d) g
      left join (
        select dag, count(*) actief, sum(potjes) potjes, sum(reclames) reclames, sum(minuten) minuten
        from public.bezoeken where dag between v_van and v_tot and not (speler = any(v_negeer))
        group by dag) b on b.dag = g.dag
      left join (
        select eerste dag, count(*) nieuw
        from public.spelers where eerste between v_van and v_tot and not (speler = any(v_negeer))
        group by eerste) n on n.dag = g.dag
      left join (
        select dag, count(*) aantal
        from public.aankopen where dag between v_van and v_tot and not (speler = any(v_negeer))
        group by dag) a on a.dag = g.dag
    ),

    -- terugkomers: van de spelers die op dag X begonnen, hoeveel kwamen
    -- precies 1, 7 en 30 dagen later terug? Alleen startdagen die al lang
    -- genoeg geleden zijn tellen mee.
    'terug', (
      select jsonb_object_agg(r.n, jsonb_build_object('spelers', r.spelers, 'terug', r.terug))
      from (
        select k.n,
               count(s.speler) spelers,
               count(s.speler) filter (where exists (
                 select 1 from public.bezoeken b
                 where b.speler = s.speler and b.dag = s.eerste + k.n)) terug
        from (values (1),(3),(7),(14),(30)) k(n)
        left join public.spelers s
          on s.eerste between v_tot - k.n - (v_dagen - 1) and v_tot - k.n
         and not (s.speler = any(v_negeer))
        group by k.n
      ) r
    ),

    -- per startdag (laatste 14 dagen): hoeveel nieuw en hoeveel terug na 1 en 7 dagen
    'groepen', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'dag', g.dag,
        'nieuw', (select count(*) from public.spelers s where s.eerste = g.dag and not (s.speler = any(v_negeer))),
        'd1', case when g.dag + 1 <= v_tot then (
                select count(*) from public.spelers s
                where s.eerste = g.dag and not (s.speler = any(v_negeer))
                  and exists (select 1 from public.bezoeken b where b.speler = s.speler and b.dag = g.dag + 1)) end,
        'd7', case when g.dag + 7 <= v_tot then (
                select count(*) from public.spelers s
                where s.eerste = g.dag and not (s.speler = any(v_negeer))
                  and exists (select 1 from public.bezoeken b where b.speler = s.speler and b.dag = g.dag + 7)) end
      ) order by g.dag desc), '[]'::jsonb)
      from (select d::date as dag from generate_series(v_tot - 13, v_tot, interval '1 day') d) g
    ),

    'totaal', (
      select jsonb_build_object(
        'spelers',  count(*),
        'ingelogd', count(*) filter (where ingelogd),
        'pro',      count(*) filter (where pro),
        'week',     count(*) filter (where laatst > v_tot - 7),
        'maand',    count(*) filter (where laatst > v_tot - 30)
      )
      from public.spelers where not (speler = any(v_negeer))
    ),

    'platform', (
      select coalesce(jsonb_object_agg(platform, aantal), '{}'::jsonb) from (
        select coalesce(nullif(platform,''),'onbekend') platform, count(*) aantal
        from public.spelers where laatst > v_tot - 7 and not (speler = any(v_negeer))
        group by 1) x
    ),

    'versies', (
      select coalesce(jsonb_object_agg(versie, aantal), '{}'::jsonb) from (
        select coalesce(nullif(versie,''),'onbekend') versie, count(*) aantal
        from public.spelers where laatst > v_tot - 7 and not (speler = any(v_negeer))
        group by 1) x
    ),

    'producten', (
      select coalesce(jsonb_object_agg(product, aantal), '{}'::jsonb) from (
        select product, count(*) aantal
        from public.aankopen where dag between v_van and v_tot and not (speler = any(v_negeer))
        group by product) x
    ),

    'laatste_aankopen', (
      select coalesce(jsonb_agg(jsonb_build_object('dag', dag, 'product', product, 'platform', platform) order by tijd desc), '[]'::jsonb)
      from (select * from public.aankopen where not (speler = any(v_negeer)) order by tijd desc limit 15) x
    )
  ) into v_uit;

  return v_uit;
end;
$$;

revoke execute on function public.tel_bezoek(text,date,date,int,int,int,text,text,boolean,boolean) from public;
revoke execute on function public.tel_aankoop(text,text,text,date,text) from public;
revoke execute on function public.wis_cijfers(text) from public;
revoke execute on function public.boink_cijfers(text,date,int,text[]) from public;
grant execute on function public.tel_bezoek(text,date,date,int,int,int,text,text,boolean,boolean) to anon, authenticated;
grant execute on function public.tel_aankoop(text,text,text,date,text) to anon, authenticated;
grant execute on function public.wis_cijfers(text) to anon, authenticated;
grant execute on function public.boink_cijfers(text,date,int,text[]) to anon, authenticated;

-- Klaar. Het spel stuurt de cijfers vanzelf. Open de cijferpagina
-- en vul je code in.

-- ################ uitnodigen.sql ################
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

-- ################ account.sql ################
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

-- ################ beveiliging.sql ################
-- ============================================================
--  BOINK! - BEVEILIGING (december 2026)
--
--  Probleem: je vriendcode is ook je spelerscode. Wie die code kende,
--  kon jouw score in de ranglijst veranderen of wissen.
--  Oplossing: scores en profielen gaan alleen nog mee met je geheime
--  sleutel. Die staat alleen op je eigen telefoon (en in je Google-account
--  als je inlogt). De vriendcode blijft gewoon deelbaar.
--
--  Je mag dit bestand vaker draaien, er gaat niets kapot.
-- ============================================================

-- 1. Nieuwe versies die je sleutel controleren
create or replace function public.submit_score(p_device text, p_naam text, p_score integer, p_sleutel text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_device, p_sleutel) then raise exception 'sleutel klopt niet' using errcode = '28000'; end if;
  perform public.submit_score(p_device, p_naam, p_score);
end $$;

create or replace function public.delete_score(p_device text, p_sleutel text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_device, p_sleutel) then raise exception 'sleutel klopt niet' using errcode = '28000'; end if;
  perform public.delete_score(p_device);
end $$;

create or replace function public.submit_profiel(p_device text, p_naam text, p_data jsonb, p_sleutel text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_device, p_sleutel) then raise exception 'sleutel klopt niet' using errcode = '28000'; end if;
  perform public.submit_profiel(p_device, p_naam, p_data);
end $$;

create or replace function public.delete_profiel(p_device text, p_sleutel text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_device, p_sleutel) then raise exception 'sleutel klopt niet' using errcode = '28000'; end if;
  perform public.delete_profiel(p_device);
end $$;

create or replace function public.submit_tower(p_device text, p_naam text, p_score integer, p_dag text, p_sleutel text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_device, p_sleutel) then raise exception 'sleutel klopt niet' using errcode = '28000'; end if;
  perform public.submit_tower(p_device, p_naam, p_score, p_dag);
end $$;

-- 2. De oude versies (zonder sleutel) mag niemand van buiten meer aanroepen
revoke execute on function public.submit_score(text, text, integer)        from public, anon, authenticated;
revoke execute on function public.delete_score(text)                       from public, anon, authenticated;
revoke execute on function public.submit_profiel(text, text, jsonb)        from public, anon, authenticated;
revoke execute on function public.delete_profiel(text)                     from public, anon, authenticated;
revoke execute on function public.submit_tower(text, text, integer, text)  from public, anon, authenticated;

revoke execute on function public.submit_score(text, text, integer, text)        from public;
revoke execute on function public.delete_score(text, text)                       from public;
revoke execute on function public.submit_profiel(text, text, jsonb, text)        from public;
revoke execute on function public.delete_profiel(text, text)                     from public;
revoke execute on function public.submit_tower(text, text, integer, text, text)  from public;
grant execute on function public.submit_score(text, text, integer, text)        to anon, authenticated;
grant execute on function public.delete_score(text, text)                       to anon, authenticated;
grant execute on function public.submit_profiel(text, text, jsonb, text)        to anon, authenticated;
grant execute on function public.delete_profiel(text, text)                     to anon, authenticated;
grant execute on function public.submit_tower(text, text, integer, text, text)  to anon, authenticated;

-- 3. Rechtstreeks schrijven in de tabellen kan niet (alleen via de functies hierboven)
revoke insert, update, delete on public.scores, public.profielen from anon, authenticated;

-- 4. De ranglijst leest met de rechten van de lezer (niet van de maker)
alter view public.ranglijst set (security_invoker = true);

-- 5. Wie heeft mijn code ingevuld? (zodat je elkaar allebei in je vriendenlijst ziet)
create or replace function public.mijn_uitgenodigden(p_van text, p_sleutel text)
returns text[] language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_van, p_sleutel) then return array[]::text[]; end if;
  return coalesce((select array_agg(nieuw order by dag desc) from public.uitnodigingen where van = p_van), array[]::text[]);
end $$;
revoke execute on function public.mijn_uitgenodigden(text, text) from public;
grant execute on function public.mijn_uitgenodigden(text, text) to anon, authenticated;


-- ===== vrienden.sql =====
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


-- ===== blokkeren.sql =====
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


-- ===== overzetten.sql =====
-- Voortgang overzetten naar een ander toestel (v20.7)
-- Op toestel 1 maak je een code. Op toestel 2 vul je die in. De code werkt
-- maar 1 keer en maar 15 minuten. Zo neem je je voortgang mee van Safari
-- naar de app op je beginscherm, of van je oude naar je nieuwe telefoon.

create table if not exists public.overzet (
  code text primary key,
  speler text not null,
  data jsonb not null,
  verloopt timestamptz not null
);
create index if not exists overzet_speler on public.overzet (speler);
alter table public.overzet enable row level security;
revoke all on public.overzet from anon, authenticated;

create or replace function public.maak_overzet(p_speler text, p_sleutel text, p_data jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_tekens text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_code text;
  v_b bytea;
  i int;
begin
  if not public.sleutel_ok(p_speler, p_sleutel) then return 'sleutel'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' or length(p_data::text) > 300000 then return 'fout'; end if;
  delete from public.overzet where verloopt < now() or speler = p_speler;
  loop
    v_code := '';
    v_b := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');   -- echt toeval
    for i in 0..7 loop
      v_code := v_code || substr(v_tekens, 1 + (get_byte(v_b, i) % 32), 1);
    end loop;
    exit when not exists (select 1 from public.overzet where code = v_code);
  end loop;
  insert into public.overzet (code, speler, data, verloopt) values (v_code, p_speler, p_data, now() + interval '15 minutes');
  return v_code;
end $$;

create or replace function public.haal_overzet(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  delete from public.overzet where verloopt < now();
  if p_code is null or upper(p_code) !~ '^[A-Z0-9]{8}$' then return null; end if;
  delete from public.overzet where code = upper(p_code) returning data into v;
  return v;
end $$;

-- staat mijn code er nog? (dan weet toestel 1 wanneer hij is opgehaald)
create or replace function public.overzet_staat(p_speler text, p_sleutel text, p_code text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_speler, p_sleutel) then return 'sleutel'; end if;
  if exists (select 1 from public.overzet where code = upper(p_code) and speler = p_speler and verloopt > now()) then return 'wacht'; end if;
  return 'weg';
end $$;

revoke all on function public.maak_overzet(text, text, jsonb) from public;
revoke all on function public.haal_overzet(text) from public;
revoke all on function public.overzet_staat(text, text, text) from public;
grant execute on function public.maak_overzet(text, text, jsonb) to anon, authenticated;
grant execute on function public.haal_overzet(text) to anon, authenticated;
grant execute on function public.overzet_staat(text, text, text) to anon, authenticated;


-- ===== trechter.sql =====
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


-- ===== clubs.sql =====
-- Clubs (v21.0)
-- Samen met vrienden een club. Elke meter die je klimt telt mee voor je club.
-- Elke week begint de telling opnieuw. Na afloop krijgt iedereen in de club
-- munten, hoe hoger de club kwam, hoe meer.

create table if not exists public.clubs (
  code    text primary key,
  naam    text not null,
  maker   text not null,
  gemaakt date not null default current_date
);
create table if not exists public.club_leden (
  speler text primary key,
  club   text not null references public.clubs(code) on delete cascade,
  sinds  date not null default current_date
);
create index if not exists club_leden_club on public.club_leden (club);
create table if not exists public.club_punten (
  club   text not null,
  week   text not null,
  speler text not null,
  meters int  not null default 0,
  primary key (club, week, speler)
);
create index if not exists club_punten_week on public.club_punten (week, club);
create table if not exists public.club_beloningen (
  speler text not null,
  week   text not null,
  munten int  not null,
  primary key (speler, week)
);
alter table public.clubs enable row level security;
alter table public.club_leden enable row level security;
alter table public.club_punten enable row level security;
alter table public.club_beloningen enable row level security;
revoke all on public.clubs, public.club_leden, public.club_punten, public.club_beloningen from anon, authenticated;

create or replace function public.club_week(d date default current_date)
returns text language sql stable as $$ select to_char(d, 'IYYY-"W"IW') $$;

-- beloning voor een club met zoveel meters in een week
-- (de bonus voor plek 1, 2 en 3 telt alleen als er minstens 3 leden meeklommen)
create or replace function public.club_munten(p_meters bigint, p_plek int)
returns int language sql immutable as $$
  select (case when p_meters >= 150000 then 1000 when p_meters >= 50000 then 500 when p_meters >= 10000 then 200 when p_meters >= 2000 then 80 else 0 end)
       + (case when p_plek = 1 then 1000 when p_plek = 2 then 600 when p_plek = 3 then 300 else 0 end)
$$;

create or replace function public.club_maak(p_ik text, p_sleutel text, p_naam text)
returns text language plpgsql security definer set search_path = public as $$
declare v_naam text := btrim(regexp_replace(regexp_replace(coalesce(p_naam, ''), '[^a-zA-Z0-9 _.-]', '', 'g'), '\s+', ' ', 'g'));
        v_tekens text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; v_code text; v_b bytea; i int;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if length(v_naam) < 3 or length(v_naam) > 20 then return 'naam'; end if;
  if exists (select 1 from public.club_leden where speler = p_ik) then return 'al'; end if;
  if (select count(*) from public.clubs where maker = p_ik and gemaakt > current_date - 1) >= 3 then return 'vol'; end if;
  loop
    v_code := ''; v_b := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    for i in 0..5 loop v_code := v_code || substr(v_tekens, 1 + (get_byte(v_b, i) % 32), 1); end loop;
    exit when not exists (select 1 from public.clubs where code = v_code);
  end loop;
  insert into public.clubs (code, naam, maker) values (v_code, v_naam, p_ik);
  insert into public.club_leden (speler, club) values (p_ik, v_code);
  return v_code;
end $$;

create or replace function public.club_join(p_ik text, p_sleutel text, p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if not exists (select 1 from public.clubs where code = v_code) then return 'onbekend'; end if;
  if exists (select 1 from public.club_leden where speler = p_ik) then return 'al'; end if;
  if (select count(*) from public.club_leden where club = v_code) >= 30 then return 'vol'; end if;
  insert into public.club_leden (speler, club) values (p_ik, v_code);
  return 'ok';
end $$;

create or replace function public.club_verlaat(p_ik text, p_sleutel text)
returns text language plpgsql security definer set search_path = public as $$
declare v_club text;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  delete from public.club_leden where speler = p_ik returning club into v_club;
  -- lege club opruimen
  if v_club is not null and not exists (select 1 from public.club_leden where club = v_club) then
    delete from public.clubs where code = v_club;
  end if;
  return 'ok';
end $$;

-- na een potje: je meters tellen mee voor je club (deze week)
create or replace function public.club_punten_erbij(p_ik text, p_sleutel text, p_meters int)
returns void language plpgsql security definer set search_path = public as $$
declare v_club text;
begin
  if p_meters is null or p_meters <= 0 then return; end if;
  if not public.sleutel_ok(p_ik, p_sleutel) then return; end if;
  select club into v_club from public.club_leden where speler = p_ik;
  if v_club is null then return; end if;
  insert into public.club_punten (club, week, speler, meters)
  values (v_club, public.club_week(), p_ik, least(p_meters, 30000))
  on conflict (club, week, speler) do update
    set meters = least(public.club_punten.meters + excluded.meters, 2000000);
end $$;

-- alles voor het clubscherm
create or replace function public.club_info(p_ik text, p_sleutel text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_club text; v_week text := public.club_week(); v_vorig text := public.club_week(current_date - 7); v_uit jsonb;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return null; end if;
  select club into v_club from public.club_leden where speler = p_ik;
  with totalen as (
    select club, sum(meters)::bigint m from public.club_punten where week = v_week group by club
  ), top as (
    select t.club, c.naam, t.m, rank() over (order by t.m desc) plek
    from totalen t join public.clubs c on c.code = t.club
  )
  select jsonb_build_object(
    'week', v_week,
    'club', case when v_club is null then null else (select jsonb_build_object('code', c.code, 'naam', c.naam, 'maker', c.maker = p_ik) from public.clubs c where c.code = v_club) end,
    'leden', case when v_club is null then '[]'::jsonb else coalesce((
        select jsonb_agg(jsonb_build_object(
          'ik', l.speler = p_ik,
          'naam', coalesce((select p.naam from public.profielen p where p.device_id = l.speler), (select s.naam from public.scores s where s.device_id = l.speler limit 1), 'Speler'),
          'meters', coalesce((select cp.meters from public.club_punten cp where cp.club = v_club and cp.week = v_week and cp.speler = l.speler), 0))
          order by coalesce((select cp.meters from public.club_punten cp where cp.club = v_club and cp.week = v_week and cp.speler = l.speler), 0) desc)
        from public.club_leden l where l.club = v_club), '[]'::jsonb) end,
    'totaal', coalesce((select m from totalen where club = v_club), 0),
    'plek', (select plek from top where club = v_club),
    'top', coalesce((select jsonb_agg(jsonb_build_object('naam', naam, 'm', m, 'plek', plek, 'mijn', club = v_club) order by plek) from (select * from top order by plek limit 20) x), '[]'::jsonb),
    'beloning', case when v_club is null or exists (select 1 from public.club_beloningen b where b.speler = p_ik and b.week = v_vorig) then 0 else (
        select coalesce(public.club_munten(x.m, case when x.n >= 3 then x.plek else 0 end), 0) from (
          select club, sum(meters)::bigint m, count(*) filter (where meters > 0) n, rank() over (order by sum(meters) desc)::int plek
          from public.club_punten where week = v_vorig group by club) x
        where x.club = v_club and exists (select 1 from public.club_punten q where q.club = v_club and q.week = v_vorig and q.speler = p_ik and q.meters > 0)) end
  ) into v_uit;
  return v_uit;
end $$;

-- beloning van vorige week ophalen (1 keer)
create or replace function public.club_beloning_halen(p_ik text, p_sleutel text)
returns int language plpgsql security definer set search_path = public as $$
declare v_vorig text := public.club_week(current_date - 7); v_club text; v_munten int;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 0; end if;
  if exists (select 1 from public.club_beloningen where speler = p_ik and week = v_vorig) then return 0; end if;
  -- je moest vorige week zelf meegeklommen hebben in die club
  select club into v_club from public.club_punten where week = v_vorig and speler = p_ik and meters > 0 order by meters desc limit 1;
  if v_club is null then return 0; end if;
  select coalesce(public.club_munten(x.m, case when x.n >= 3 then x.plek else 0 end), 0) into v_munten from (
    select club, sum(meters)::bigint m, count(*) filter (where meters > 0) n, rank() over (order by sum(meters) desc)::int plek
    from public.club_punten where week = v_vorig group by club) x where x.club = v_club;
  if coalesce(v_munten, 0) <= 0 then return 0; end if;
  insert into public.club_beloningen (speler, week, munten) values (p_ik, v_vorig, v_munten) on conflict do nothing
  returning munten into v_munten;
  return coalesce(v_munten, 0);
end $$;

revoke all on function public.club_maak(text, text, text) from public;
revoke all on function public.club_join(text, text, text) from public;
revoke all on function public.club_verlaat(text, text) from public;
revoke all on function public.club_punten_erbij(text, text, int) from public;
revoke all on function public.club_info(text, text) from public;
revoke all on function public.club_beloning_halen(text, text) from public;
grant execute on function public.club_maak(text, text, text) to anon, authenticated;
grant execute on function public.club_join(text, text, text) to anon, authenticated;
grant execute on function public.club_verlaat(text, text) to anon, authenticated;
grant execute on function public.club_punten_erbij(text, text, int) to anon, authenticated;
grant execute on function public.club_info(text, text) to anon, authenticated;
grant execute on function public.club_beloning_halen(text, text) to anon, authenticated;

-- ################ veiligheid.sql ################
-- ============================================================
--  BOINK! - Veiligheid en "alles wissen".
--  1. wis_alles: een speler wist ALLES wat de server over hem weet.
--     Alleen met zijn eigen geheime sleutel.
--  2. wis_cijfers zonder sleutel mag niet meer van buitenaf.
--  3. Rechten die niet nodig zijn, gaan weg.
-- ============================================================

create or replace function public.wis_alles(p_speler text, p_sleutel text)
returns text language plpgsql security definer set search_path = public as $$
declare v_club text;
begin
  if not public.sleutel_ok(p_speler, p_sleutel) then return 'sleutel'; end if;
  delete from public.scores          where device_id = p_speler;
  delete from public.profielen       where device_id = p_speler;
  delete from public.bezoeken        where speler = p_speler;
  delete from public.aankopen        where speler = p_speler;
  delete from public.spelers         where speler = p_speler;
  delete from public.stappen         where speler = p_speler;
  delete from public.vriendschappen  where a = p_speler or b = p_speler;
  delete from public.vriend_weg      where ik = p_speler or vriend = p_speler;
  delete from public.blokkades       where ik = p_speler or wie = p_speler;
  delete from public.uitnodigingen   where nieuw = p_speler or van = p_speler;
  delete from public.uitnodig_bonus  where nieuw = p_speler or van = p_speler;
  delete from public.overzet         where speler = p_speler;
  delete from public.club_punten     where speler = p_speler;
  delete from public.club_beloningen where speler = p_speler;
  delete from public.club_leden      where speler = p_speler returning club into v_club;
  if v_club is not null and not exists (select 1 from public.club_leden where club = v_club) then
    delete from public.clubs where code = v_club;
  end if;
  delete from public.sleutels        where speler = p_speler;
  return 'ok';
end $$;
revoke all on function public.wis_alles(text, text) from public;
grant execute on function public.wis_alles(text, text) to anon, authenticated;

-- Oude wis_cijfers had geen sleutel: iedereen kon andermans cijfers wissen.
revoke execute on function public.wis_cijfers(text) from public, anon, authenticated;

-- rls_auto_enable is een hulpje van de database zelf, niet om aan te roepen.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;

-- Vaste search_path voor de club-rekenhulpjes.
alter function public.club_week(date) set search_path = '';
alter function public.club_munten(bigint, int) set search_path = '';

-- Alleen lezen voor de openbare tabellen, verder niks.
revoke truncate, trigger, references on public.scores, public.profielen from anon, authenticated;
revoke insert, update, delete, truncate, trigger, references on public.ranglijst from anon, authenticated;


-- ============================================================
--  BOINK! - Uitbreiding (v22)
--  1. Clubs: bekijken, aanvragen, de eigenaar keurt goed of af
--  2. Geesten: je beste potje, zodat vrienden tegen jouw geest spelen
--  3. Maandprijzen: echt uitdelen aan het begin van de nieuwe maand
--  Alles alleen via functies, met je geheime sleutel. Tabellen dicht.
-- ============================================================

-- ---------- 1. CLUBS ----------
create table if not exists public.club_verzoeken (
  club   text not null references public.clubs(code) on delete cascade,
  speler text not null,
  dag    date not null default current_date,
  primary key (club, speler)
);
alter table public.club_verzoeken enable row level security;
revoke all on public.club_verzoeken from anon, authenticated;

-- naam van een speler (voor lijstjes)
create or replace function public.speler_naam(p text)
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select naam from public.profielen where device_id = p),
                  (select naam from public.scores where device_id = p order by score desc limit 1), 'Speler')
$$;
revoke all on function public.speler_naam(text) from public, anon, authenticated;

-- een club bekijken: naam, leden en hun meters van deze week. Iedereen mag kijken.
create or replace function public.club_bekijk(p_ik text, p_code text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); v_week text := public.club_week(); v_uit jsonb;
begin
  if not exists (select 1 from public.clubs where code = v_code) then return null; end if;
  select jsonb_build_object(
    'code', c.code, 'naam', c.naam,
    'eigenaar', public.speler_naam(c.maker),
    'aantal', (select count(*) from public.club_leden where club = c.code),
    'totaal', coalesce((select sum(meters) from public.club_punten where club = c.code and week = v_week), 0),
    'leden', coalesce((select jsonb_agg(jsonb_build_object('naam', public.speler_naam(l.speler), 'meters',
                 coalesce((select cp.meters from public.club_punten cp where cp.club = c.code and cp.week = v_week and cp.speler = l.speler), 0),
                 'eigenaar', l.speler = c.maker)
               order by coalesce((select cp.meters from public.club_punten cp where cp.club = c.code and cp.week = v_week and cp.speler = l.speler), 0) desc)
               from public.club_leden l where l.club = c.code), '[]'::jsonb),
    'gevraagd', exists (select 1 from public.club_verzoeken v where v.club = c.code and v.speler = p_ik),
    'lid', exists (select 1 from public.club_leden l where l.club = c.code and l.speler = p_ik)
  ) into v_uit from public.clubs c where c.code = v_code;
  return v_uit;
end $$;

-- vragen om erbij te komen
create or replace function public.club_vraag(p_ik text, p_sleutel text, p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if not exists (select 1 from public.clubs where code = v_code) then return 'onbekend'; end if;
  if exists (select 1 from public.club_leden where speler = p_ik) then return 'al'; end if;
  if (select count(*) from public.club_leden where club = v_code) >= 30 then return 'vol'; end if;
  if exists (select 1 from public.club_verzoeken where club = v_code and speler = p_ik) then return 'gevraagd'; end if;
  if (select count(*) from public.club_verzoeken where speler = p_ik) >= 3 then return 'teveel'; end if;
  insert into public.club_verzoeken (club, speler) values (v_code, p_ik);
  return 'ok';
end $$;

-- je aanvraag weer intrekken
create or replace function public.club_vraag_weg(p_ik text, p_sleutel text, p_code text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  delete from public.club_verzoeken where speler = p_ik and club = upper(coalesce(p_code, ''));
  return 'ok';
end $$;

-- de eigenaar: wie wil erbij?
create or replace function public.club_aanvragen(p_ik text, p_sleutel text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_club text;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return '[]'::jsonb; end if;
  select code into v_club from public.clubs where maker = p_ik and code = (select club from public.club_leden where speler = p_ik);
  if v_club is null then return '[]'::jsonb; end if;
  delete from public.club_verzoeken where club = v_club and dag < current_date - 14;   -- oude aanvragen weg
  return coalesce((select jsonb_agg(jsonb_build_object('code', v.speler, 'naam', public.speler_naam(v.speler),
           'record', coalesce((select score from public.scores s where s.device_id = v.speler and s.maand = 'alltime'), 0)) order by v.dag)
         from public.club_verzoeken v where v.club = v_club), '[]'::jsonb);
end $$;

-- de eigenaar zegt ja of nee
create or replace function public.club_antwoord(p_ik text, p_sleutel text, p_wie text, p_ja boolean)
returns text language plpgsql security definer set search_path = public as $$
declare v_club text;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  select code into v_club from public.clubs where maker = p_ik and code = (select club from public.club_leden where speler = p_ik);
  if v_club is null then return 'geen'; end if;
  if not exists (select 1 from public.club_verzoeken where club = v_club and speler = p_wie) then return 'weg'; end if;
  delete from public.club_verzoeken where club = v_club and speler = p_wie;
  if not p_ja then return 'nee'; end if;
  if exists (select 1 from public.club_leden where speler = p_wie) then return 'al'; end if;
  if (select count(*) from public.club_leden where club = v_club) >= 30 then return 'vol'; end if;
  insert into public.club_leden (speler, club) values (p_wie, v_club);
  delete from public.club_verzoeken where speler = p_wie;   -- andere aanvragen van hem zijn nu klaar
  return 'ok';
end $$;

-- club verlaten: gaat de eigenaar weg, dan wordt het langste lid de nieuwe eigenaar
create or replace function public.club_verlaat(p_ik text, p_sleutel text)
returns text language plpgsql security definer set search_path = public as $$
declare v_club text; v_nieuw text;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  delete from public.club_leden where speler = p_ik returning club into v_club;
  if v_club is null then return 'ok'; end if;
  if not exists (select 1 from public.club_leden where club = v_club) then
    delete from public.clubs where code = v_club;
  elsif (select maker from public.clubs where code = v_club) = p_ik then
    select speler into v_nieuw from public.club_leden where club = v_club order by sinds, speler limit 1;
    update public.clubs set maker = v_nieuw where code = v_club;
  end if;
  return 'ok';
end $$;

-- club_info: nu ook met de code van elke club in de top, en hoeveel aanvragen er zijn
create or replace function public.club_info(p_ik text, p_sleutel text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_club text; v_week text := public.club_week(); v_vorig text := public.club_week(current_date - 7); v_uit jsonb;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return null; end if;
  select club into v_club from public.club_leden where speler = p_ik;
  with totalen as (
    select club, sum(meters)::bigint m from public.club_punten where week = v_week group by club
  ), top as (
    select t.club, c.naam, t.m, rank() over (order by t.m desc) plek,
           (select count(*) from public.club_leden l where l.club = t.club) aantal
    from totalen t join public.clubs c on c.code = t.club
  )
  select jsonb_build_object(
    'week', v_week,
    'club', case when v_club is null then null else (select jsonb_build_object('code', c.code, 'naam', c.naam, 'maker', c.maker = p_ik) from public.clubs c where c.code = v_club) end,
    'leden', case when v_club is null then '[]'::jsonb else coalesce((
        select jsonb_agg(jsonb_build_object(
          'ik', l.speler = p_ik,
          'naam', public.speler_naam(l.speler),
          'eigenaar', l.speler = (select maker from public.clubs where code = v_club),
          'meters', coalesce((select cp.meters from public.club_punten cp where cp.club = v_club and cp.week = v_week and cp.speler = l.speler), 0))
          order by coalesce((select cp.meters from public.club_punten cp where cp.club = v_club and cp.week = v_week and cp.speler = l.speler), 0) desc)
        from public.club_leden l where l.club = v_club), '[]'::jsonb) end,
    'totaal', coalesce((select m from totalen where club = v_club), 0),
    'plek', (select plek from top where club = v_club),
    'top', coalesce((select jsonb_agg(jsonb_build_object('code', club, 'naam', naam, 'm', m, 'plek', plek, 'aantal', aantal, 'mijn', club = v_club) order by plek) from (select * from top order by plek limit 20) x), '[]'::jsonb),
    'aanvragen', case when v_club is null then 0 else (select count(*) from public.club_verzoeken v join public.clubs c on c.code = v.club where v.club = v_club and c.maker = p_ik) end,
    'gevraagd', coalesce((select jsonb_agg(v.club) from public.club_verzoeken v where v.speler = p_ik), '[]'::jsonb),
    'beloning', case when v_club is null or exists (select 1 from public.club_beloningen b where b.speler = p_ik and b.week = v_vorig) then 0 else (
        select coalesce(public.club_munten(x.m, case when x.n >= 3 then x.plek else 0 end), 0) from (
          select club, sum(meters)::bigint m, count(*) filter (where meters > 0) n, rank() over (order by sum(meters) desc)::int plek
          from public.club_punten where week = v_vorig group by club) x
        where x.club = v_club and exists (select 1 from public.club_punten q where q.club = v_club and q.week = v_vorig and q.speler = p_ik and q.meters > 0)) end
  ) into v_uit;
  return v_uit;
end $$;

-- ---------- 2. GEESTEN ----------
create table if not exists public.geesten (
  speler text primary key,
  h      int    not null,
  seed   bigint not null,
  data   text   not null,
  dag    date   not null default current_date
);
alter table public.geesten enable row level security;
revoke all on public.geesten from anon, authenticated;

-- je beste potje bewaren (alleen als het beter is dan je vorige geest, en niet te groot)
create or replace function public.bewaar_geest(p_ik text, p_sleutel text, p_h int, p_seed bigint, p_data text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if p_h is null or p_h < 50 or p_h > 200000 or p_data is null or length(p_data) > 60000 or p_data !~ '^[0-9,;-]+$' then return 'fout'; end if;
  insert into public.geesten (speler, h, seed, data) values (p_ik, p_h, p_seed, p_data)
  on conflict (speler) do update set h = excluded.h, seed = excluded.seed, data = excluded.data, dag = current_date
    where public.geesten.h < excluded.h;
  return 'ok';
end $$;

-- PRO: de kleur van je geest (wat je vrienden zien)
create table if not exists public.geest_kleuren (
  speler text primary key,
  kleur  text not null check (kleur ~ '^#[0-9a-f]{6}$')
);
alter table public.geest_kleuren enable row level security;
revoke all on public.geest_kleuren from anon, authenticated;

create or replace function public.geest_kleur(p_ik text, p_sleutel text, p_kleur text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return 'sleutel'; end if;
  if p_kleur is null or p_kleur = '' then delete from public.geest_kleuren where speler = p_ik; return 'ok'; end if;
  if lower(p_kleur) !~ '^#[0-9a-f]{6}$' then return 'fout'; end if;
  insert into public.geest_kleuren (speler, kleur) values (p_ik, lower(p_kleur))
  on conflict (speler) do update set kleur = excluded.kleur;
  return 'ok';
end $$;

-- de geest van een vriend ophalen (met zijn gekozen kleur)
create or replace function public.haal_geest(p_code text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('h', g.h, 'seed', g.seed, 'data', g.data, 'kleur', k.kleur)
  from public.geesten g left join public.geest_kleuren k on k.speler = g.speler where g.speler = p_code
$$;

-- ---------- 3. MAANDPRIJZEN ----------
create table if not exists public.maand_prijzen (
  speler text not null,
  maand  text not null,
  plek   int  not null,
  munten int  not null,
  primary key (speler, maand)
);
alter table public.maand_prijzen enable row level security;
revoke all on public.maand_prijzen from anon, authenticated;

create or replace function public.maand_munten(p_plek int)
returns int language sql immutable set search_path = '' as $$
  select case when p_plek = 1 then 5000 when p_plek <= 3 then 2500 when p_plek <= 10 then 1000 when p_plek <= 100 then 300 else 0 end
$$;

-- hoe deed je het vorige maand? (plek, prijs en of je hem al hebt opgehaald)
create or replace function public.maand_uitslag(p_ik text, p_sleutel text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_maand text := to_char(now() - interval '1 month', 'YYYY-MM'); v_plek int; v_score int;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return null; end if;
  select plek, score into v_plek, v_score from (
    select device_id, score, rank() over (order by score desc)::int plek from public.scores where maand = v_maand and score > 0) x
  where device_id = p_ik;
  return jsonb_build_object('maand', v_maand, 'plek', v_plek, 'score', v_score, 'munten', coalesce(public.maand_munten(v_plek), 0),
    'al', exists (select 1 from public.maand_prijzen where speler = p_ik and maand = v_maand),
    'top', coalesce((select jsonb_agg(jsonb_build_object('naam', naam, 'score', score, 'plek', plek) order by plek) from (
       select naam, score, rank() over (order by score desc)::int plek from public.scores where maand = v_maand and score > 0 order by score desc limit 3) t), '[]'::jsonb));
end $$;

-- je prijs ophalen (1 keer per maand)
create or replace function public.maand_prijs_halen(p_ik text, p_sleutel text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_maand text := to_char(now() - interval '1 month', 'YYYY-MM'); v_plek int; v_m int; v_n int;
begin
  if not public.sleutel_ok(p_ik, p_sleutel) then return null; end if;
  select plek into v_plek from (
    select device_id, rank() over (order by score desc)::int plek from public.scores where maand = v_maand and score > 0) x
  where device_id = p_ik;
  v_m := coalesce(public.maand_munten(v_plek), 0);
  if v_m <= 0 then return jsonb_build_object('munten', 0); end if;
  insert into public.maand_prijzen (speler, maand, plek, munten) values (p_ik, v_maand, v_plek, v_m)
  on conflict do nothing returning munten into v_n;
  return jsonb_build_object('munten', coalesce(v_n, 0), 'plek', v_plek, 'maand', v_maand);
end $$;

-- kronen: de top 3 van vorige maand (voor een kroontje bij hun naam)
create or replace function public.maand_kronen()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('d', device_id, 'plek', plek)), '[]'::jsonb) from (
    select device_id, rank() over (order by score desc)::int plek from public.scores
    where maand = to_char(now() - interval '1 month', 'YYYY-MM') and score > 0 order by score desc limit 3) t
$$;

-- ---------- rechten ----------
revoke all on function public.club_bekijk(text, text) from public;
revoke all on function public.club_vraag(text, text, text) from public;
revoke all on function public.club_vraag_weg(text, text, text) from public;
revoke all on function public.club_aanvragen(text, text) from public;
revoke all on function public.club_antwoord(text, text, text, boolean) from public;
revoke all on function public.bewaar_geest(text, text, int, bigint, text) from public;
revoke all on function public.haal_geest(text) from public;
revoke all on function public.geest_kleur(text, text, text) from public;
revoke all on function public.maand_uitslag(text, text) from public;
revoke all on function public.maand_prijs_halen(text, text) from public;
revoke all on function public.maand_kronen() from public;
grant execute on function public.club_bekijk(text, text) to anon, authenticated;
grant execute on function public.club_vraag(text, text, text) to anon, authenticated;
grant execute on function public.club_vraag_weg(text, text, text) to anon, authenticated;
grant execute on function public.club_aanvragen(text, text) to anon, authenticated;
grant execute on function public.club_antwoord(text, text, text, boolean) to anon, authenticated;
grant execute on function public.bewaar_geest(text, text, int, bigint, text) to anon, authenticated;
grant execute on function public.haal_geest(text) to anon, authenticated;
grant execute on function public.geest_kleur(text, text, text) to anon, authenticated;
grant execute on function public.maand_uitslag(text, text) to anon, authenticated;
grant execute on function public.maand_prijs_halen(text, text) to anon, authenticated;
grant execute on function public.maand_kronen() to anon, authenticated;

-- alles wissen: ook geest, aanvragen en maandprijzen
create or replace function public.wis_alles(p_speler text, p_sleutel text)
returns text language plpgsql security definer set search_path = public as $$
declare v_club text;
begin
  if not public.sleutel_ok(p_speler, p_sleutel) then return 'sleutel'; end if;
  delete from public.scores          where device_id = p_speler;
  delete from public.profielen       where device_id = p_speler;
  delete from public.bezoeken        where speler = p_speler;
  delete from public.aankopen        where speler = p_speler;
  delete from public.spelers         where speler = p_speler;
  delete from public.stappen         where speler = p_speler;
  delete from public.vriendschappen  where a = p_speler or b = p_speler;
  delete from public.vriend_weg      where ik = p_speler or vriend = p_speler;
  delete from public.blokkades       where ik = p_speler or wie = p_speler;
  delete from public.uitnodigingen   where nieuw = p_speler or van = p_speler;
  delete from public.uitnodig_bonus  where nieuw = p_speler or van = p_speler;
  delete from public.overzet         where speler = p_speler;
  delete from public.club_punten     where speler = p_speler;
  delete from public.club_beloningen where speler = p_speler;
  delete from public.club_verzoeken  where speler = p_speler;
  delete from public.geesten         where speler = p_speler;
  delete from public.geest_kleuren   where speler = p_speler;
  delete from public.maand_prijzen   where speler = p_speler;
  delete from public.club_leden      where speler = p_speler returning club into v_club;
  if v_club is not null then
    if not exists (select 1 from public.club_leden where club = v_club) then
      delete from public.clubs where code = v_club;
    elsif (select maker from public.clubs where code = v_club) = p_speler then
      update public.clubs set maker = (select speler from public.club_leden where club = v_club order by sinds, speler limit 1) where code = v_club;
    end if;
  end if;
  delete from public.sleutels        where speler = p_speler;
  return 'ok';
end $$;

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
