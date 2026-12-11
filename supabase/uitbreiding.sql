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
