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
