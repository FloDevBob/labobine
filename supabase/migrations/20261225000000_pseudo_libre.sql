-- Pseudo libre (« Autre… » sur le site) et stickers de Noël.
--
-- - claim_custom_name(code, name) : l'invité écrit son propre pseudo ;
-- - un pseudo n'existe qu'une fois par soirée, sans tenir compte des majuscules, des accents ni de la
--   ponctuation (« dinde en cavale » = « Dinde en Cavale ! ») ;
-- - 17 stickers de Noël, repris du jeu du réveillon.
--
-- Nouveau code d'erreur : name_invalid (vide, trop court ou plus de 30 caractères).

-- Forme comparable d'un pseudo : sans accents, sans ponctuation, en minuscules.
create function private.name_key(p_name text)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    nullif(regexp_replace(
      replace(replace(lower(regexp_replace(normalize(coalesce(p_name, ''), NFKD), '[\u0300-\u036f]', '', 'g')), 'œ', 'oe'), 'æ', 'ae'),
      '[[:space:][:punct:]’‘“”«»…–—]+', '', 'g'), ''),
    lower(btrim(coalesce(p_name, '')))
  )
$$;
revoke all on function private.name_key(text) from public;

-- Un nom déjà présent sous une autre écriture n'est pas ajouté (par un invité comme par l'hôte).
-- Le verrou par soirée départage deux ajouts simultanés.
create function private.skip_duplicate_name()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(hashtextextended('names/' || new.party_id::text, 0));
  if exists (
    select 1 from public.party_names n
    where n.party_id = new.party_id and private.name_key(n.name) = private.name_key(new.name)
  ) then
    return null;
  end if;
  return new;
end;
$$;
revoke all on function private.skip_duplicate_name() from public;

create trigger party_names_skip_duplicate
  before insert on public.party_names
  for each row execute function private.skip_duplicate_name();

create function public.claim_custom_name(p_code text, p_name text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_party public.parties := private.party_by_code(p_code);
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '[[:space:][:cntrl:]]+', ' ', 'g'));
  v_current text;
  v_existing text;
  v_claimed text;
begin
  if v_party.status = 'closed' then
    raise exception 'party_closed' using errcode = 'P0001';
  end if;
  if char_length(v_name) not between 2 and 30 then
    raise exception 'name_invalid' using errcode = 'P0001';
  end if;

  select n.name into v_current
  from public.party_names n
  where n.party_id = v_party.id and n.claimed_by = v_uid;
  if v_current is not null then
    if private.name_key(v_current) = private.name_key(v_name) then
      return jsonb_build_object('name', v_current); -- double toucher, réseau qui réessaie
    end if;
    raise exception 'already_named' using errcode = 'P0001';
  end if;

  begin
    insert into public.party_names (party_id, name, claimed_by, claimed_at)
    values (v_party.id, v_name, v_uid, now())
    returning name into v_claimed;
  exception when unique_violation then
    raise exception 'already_named' using errcode = 'P0001'; -- deux onglets du même invité
  end;
  if v_claimed is not null then
    return jsonb_build_object('name', v_claimed);
  end if;

  -- Il existe déjà dans la soirée : encore libre, on le prend tel quel ; sinon claim_name lève name_taken.
  select n.name into v_existing
  from public.party_names n
  where n.party_id = v_party.id and private.name_key(n.name) = private.name_key(v_name)
  order by (n.claimed_by is null) desc
  limit 1;
  return public.claim_name(p_code, v_existing);
end;
$$;
revoke all on function public.claim_custom_name(text, text) from public, anon;
grant execute on function public.claim_custom_name(text, text) to authenticated;

-- Liste des stickers : la même que le site et l'iPhone.
create or replace function private.sticker_ids()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'hourra', 'mdr', 'love', 'wink', 'dance', 'dodo',
    'popper', 'cheers', 'disco', 'dinde', 'hat', 'vinyl',
    'saucisse', 'cornichon', 'raclette', 'flamant', 'dalida', 'moustache',
    'bobjoie', 'bobsurprise', 'bobrire', 'bobrepue', 'bobamour',
    'sapin', 'renne', 'bonhomme', 'buche', 'boule', 'papillote',
    'flocon', 'clementine', 'huitre', 'pull', 'guirlande', 'part'
  ]
$$;
