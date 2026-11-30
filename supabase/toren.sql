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
