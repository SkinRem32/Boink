-- ============================================================
--  BOINK! - Je eigen cijfers: hoeveel spelers, wie komt terug,
--  hoeveel potjes, reclames en aankopen.
--
--  Plakken in Supabase -> SQL Editor -> Run. Eén keer is genoeg.
--
--  STAP 1: verander hieronder JOUW-GEHEIME-CODE in een eigen code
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
values (1, encode(sha256(convert_to('boink:' || 'JOUW-GEHEIME-CODE', 'UTF8')), 'hex'))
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
