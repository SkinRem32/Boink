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
