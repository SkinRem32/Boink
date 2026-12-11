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
