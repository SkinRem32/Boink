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
