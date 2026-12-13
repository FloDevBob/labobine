-- La Bobine : fonctions RPC des invités (security definer).
-- Les invités (session anonyme) ne lisent ni n'écrivent les tables : tout passe par ces trois fonctions.
--
-- Erreurs : le message est un code stable que le site traduit en français.
--   party_not_found  code inconnu
--   party_closed     soirée terminée
--   not_signed_in    pas de session (même anonyme)
--   name_unknown     ce nom ne fait pas partie de la liste
--   name_taken       quelqu'un l'a pris juste avant
--   already_named    cet invité a déjà un nom dans cette soirée
--   no_name          il faut choisir un nom avant d'envoyer
--   too_soon         délai minimum pas écoulé (DETAIL = secondes restantes)
--   invalid_payload  envoi mal formé (HINT = raison)

create function private.normalize_code(p_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select upper(btrim(coalesce(p_code, '')))
$$;

-- Soirée par son code, verrouillée si demandé. Lève party_not_found.
create function private.party_by_code(p_code text)
returns public.parties
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_party public.parties;
begin
  select * into v_party from public.parties where code = private.normalize_code(p_code);
  if not found then
    raise exception 'party_not_found' using errcode = 'P0001';
  end if;
  return v_party;
end;
$$;
revoke all on function private.party_by_code(text) from public;

create function private.require_uid()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_signed_in' using errcode = 'P0001';
  end if;
  return auth.uid();
end;
$$;

-- Date à partir de laquelle l'invité peut envoyer à nouveau.
create function private.next_allowed_at(p_party public.parties, p_uid uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    max(s.created_at) + make_interval(secs => coalesce((p_party.settings ->> 'min_delay_s')::int, 30)),
    now()
  )
  from public.submissions s
  where s.party_id = p_party.id and s.author = p_uid
$$;
revoke all on function private.next_allowed_at(public.parties, uuid) from public;

-- ---------------------------------------------------------------------------
-- join_party(code) : tout ce qu'il faut au site pour afficher la soirée.
-- ---------------------------------------------------------------------------
create function public.join_party(p_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_party public.parties := private.party_by_code(p_code);
  v_my_name text;
begin
  select n.name into v_my_name
  from public.party_names n
  where n.party_id = v_party.id and n.claimed_by = v_uid;

  return jsonb_build_object(
    'id', v_party.id, -- dossier des photos : <id>/<uid>/<uuid>.jpg
    'code', v_party.code,
    'name', v_party.name,
    'status', v_party.status,
    'my_name', v_my_name,
    -- Tous les noms, avec « pris » ou non (le site les grise), jamais qui les a pris.
    'names', coalesce((
      select jsonb_agg(jsonb_build_object('name', n.name, 'taken', n.claimed_by is not null) order by n.name)
      from public.party_names n
      where n.party_id = v_party.id
    ), '[]'::jsonb),
    'presets', coalesce((
      select jsonb_agg(p.text order by p.position, p.text)
      from public.party_presets p
      where p.party_id = v_party.id
    ), '[]'::jsonb),
    'min_delay_s', coalesce((v_party.settings ->> 'min_delay_s')::int, 30),
    'show_time', coalesce((v_party.settings ->> 'show_time')::boolean, true),
    'next_allowed_at', private.next_allowed_at(v_party, v_uid)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- claim_name(code, name) : réserve un nom, de façon atomique.
-- ---------------------------------------------------------------------------
create function public.claim_name(p_code text, p_name text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_party public.parties := private.party_by_code(p_code);
  v_current text;
  v_claimed text;
begin
  if v_party.status = 'closed' then
    raise exception 'party_closed' using errcode = 'P0001';
  end if;

  select n.name into v_current
  from public.party_names n
  where n.party_id = v_party.id and n.claimed_by = v_uid;

  if v_current is not null then
    if v_current = p_name then
      return jsonb_build_object('name', v_current); -- même nom : rien à faire (double toucher, réseau qui réessaie)
    end if;
    raise exception 'already_named' using errcode = 'P0001';
  end if;

  -- Un seul UPDATE conditionnel : deux invités qui visent le même nom, un seul gagne.
  begin
    update public.party_names n
    set claimed_by = v_uid, claimed_at = now()
    where n.party_id = v_party.id and n.name = p_name and n.claimed_by is null
    returning n.name into v_claimed;
  exception when unique_violation then
    -- Deux onglets du même invité en même temps : l'index « un nom par invité » tranche.
    raise exception 'already_named' using errcode = 'P0001';
  end;

  if v_claimed is null then
    if exists (select 1 from public.party_names n where n.party_id = v_party.id and n.name = p_name) then
      raise exception 'name_taken' using errcode = 'P0001';
    end if;
    raise exception 'name_unknown' using errcode = 'P0001';
  end if;

  return jsonb_build_object('name', v_claimed);
end;
$$;

-- ---------------------------------------------------------------------------
-- submit(code, payload) : vérifie puis met un envoi dans la file d'impression.
--
-- payload texte : {"kind": "text", "text": "...", "style": {"font": "hand", "size": "L", "marks": {"2": "circle"}}}
-- payload photo : {"kind": "photo", "photo_path": "<party_id>/<uid>/<uuid>.jpg", "layout": "polaroid", "caption": "..."}
-- ---------------------------------------------------------------------------
create function private.invalid(p_reason text)
returns void
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'invalid_payload' using errcode = 'P0001', hint = p_reason;
end;
$$;

create function private.check_style(p_style jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_font text := coalesce(p_style ->> 'font', 'hand');
  v_size text := coalesce(p_style ->> 'size', 'L');
  v_marks jsonb := coalesce(p_style -> 'marks', '{}'::jsonb);
  v_key text;
  v_value jsonb;
begin
  if p_style is not null and jsonb_typeof(p_style) <> 'object' then perform private.invalid('style'); end if;
  if v_font not in ('hand', 'sans', 'serif') then perform private.invalid('style.font'); end if;
  if v_size not in ('M', 'L', 'XL') then perform private.invalid('style.size'); end if;
  if jsonb_typeof(v_marks) <> 'object' then perform private.invalid('style.marks'); end if;
  for v_key, v_value in select * from jsonb_each(v_marks) loop
    if v_key !~ '^[0-9]{1,3}$' or v_value not in ('"circle"'::jsonb, '"under"'::jsonb) then
      perform private.invalid('style.marks');
    end if;
  end loop;
  -- Ne garde que les clés connues.
  return jsonb_build_object('font', v_font, 'size', v_size, 'marks', v_marks);
end;
$$;

create function public.submit(p_code text, p_payload jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_party public.parties := private.party_by_code(p_code);
  v_name text;
  v_next timestamptz;
  v_kind text := p_payload ->> 'kind';
  v_text text;
  v_caption text;
  v_path text;
  v_layout text;
  v_id uuid;
  v_delay int := coalesce((v_party.settings ->> 'min_delay_s')::int, 30);
begin
  if v_party.status = 'closed' then
    raise exception 'party_closed' using errcode = 'P0001';
  end if;

  select n.name into v_name
  from public.party_names n
  where n.party_id = v_party.id and n.claimed_by = v_uid;
  if v_name is null then
    raise exception 'no_name' using errcode = 'P0001';
  end if;

  -- Un envoi à la fois par invité : deux envois simultanés ne passent pas tous les deux le délai.
  perform pg_advisory_xact_lock(hashtextextended(v_party.id::text || '/' || v_uid::text, 0));

  v_next := private.next_allowed_at(v_party, v_uid);
  if v_next > now() then
    raise exception 'too_soon' using errcode = 'P0001',
      detail = ceil(extract(epoch from v_next - now()))::int::text;
  end if;

  if jsonb_typeof(p_payload) is distinct from 'object' then perform private.invalid('payload'); end if;

  if v_kind = 'text' then
    v_text := btrim(p_payload ->> 'text');
    if v_text is null or v_text = '' then perform private.invalid('text.empty'); end if;
    if char_length(v_text) > 280 then perform private.invalid('text.too_long'); end if;

    insert into public.submissions (party_id, author, author_name, kind, text, style)
    values (v_party.id, v_uid, v_name, 'text', v_text, private.check_style(p_payload -> 'style'))
    returning id into v_id;

  elsif v_kind = 'photo' then
    v_path := p_payload ->> 'photo_path';
    v_layout := coalesce(p_payload ->> 'layout', 'polaroid');
    v_caption := nullif(btrim(coalesce(p_payload ->> 'caption', '')), '');
    if v_layout not in ('polaroid', 'full', 'comic', 'points') then perform private.invalid('layout'); end if;
    if char_length(v_caption) > 80 then perform private.invalid('caption.too_long'); end if;
    -- La photo doit être dans le dossier de l'invité, pour cette soirée, et déjà déposée.
    if v_path is null or v_path !~ ('^' || v_party.id::text || '/' || v_uid::text || '/[A-Za-z0-9-]+\.jpg$') then
      perform private.invalid('photo_path');
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'photos' and o.name = v_path) then
      perform private.invalid('photo_missing');
    end if;
    if exists (select 1 from public.submissions s where s.photo_path = v_path) then
      perform private.invalid('photo_reused');
    end if;

    insert into public.submissions (party_id, author, author_name, kind, photo_path, layout, caption)
    values (v_party.id, v_uid, v_name, 'photo', v_path, v_layout, v_caption)
    returning id into v_id;

  else
    perform private.invalid('kind');
  end if;

  return jsonb_build_object(
    'id', v_id,
    'next_allowed_at', now() + make_interval(secs => v_delay)
  );
end;
$$;

-- Seuls les utilisateurs connectés (invités anonymes compris) appellent les RPC.
revoke all on function public.join_party(text) from public, anon;
revoke all on function public.claim_name(text, text) from public, anon;
revoke all on function public.submit(text, jsonb) from public, anon;
grant execute on function public.join_party(text) to authenticated;
grant execute on function public.claim_name(text, text) to authenticated;
grant execute on function public.submit(text, jsonb) to authenticated;
