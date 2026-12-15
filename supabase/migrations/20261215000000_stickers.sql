-- Évolutions validées sur le canevas « La Bobine — évolutions du site invités » :
-- - envoi « sticker » (un dessin choisi dans une liste fixe, petit mot facultatif) ;
-- - police « type » (machine à écrire, Courier Prime) à la place de « serif » ;
-- - mise en page photo « wanted » (avis de recherche) ; « polaroid » n'est plus proposé.
-- Les anciennes valeurs restent valides dans la table (envois déjà faits) ; submit convertit
-- celles qu'enverrait encore un ancien site (serif → type, polaroid → full).

alter table public.submissions
  drop constraint submissions_kind_check,
  drop constraint submissions_layout_check,
  drop constraint submissions_check;

alter table public.submissions
  add column sticker text check (sticker ~ '^[a-z]{2,20}$'),
  add constraint submissions_kind_check check (kind in ('text', 'photo', 'sticker')),
  add constraint submissions_layout_check check (layout in ('polaroid', 'full', 'comic', 'points', 'wanted')),
  add constraint submissions_check check (
    (kind = 'text' and text is not null and photo_path is null and sticker is null)
    or (kind = 'photo' and photo_path is not null and layout is not null and sticker is null)
    or (kind = 'sticker' and sticker is not null and photo_path is null and text is null)
  );

comment on column public.submissions.sticker is
  'Identifiant du sticker (liste dans private.sticker_ids, dessins dans web/src/stickers.ts et BobineRender).';

-- Liste des stickers : la même que le site et l'iPhone.
create function private.sticker_ids()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'hourra', 'mdr', 'love', 'wink', 'dance', 'dodo',
    'popper', 'cheers', 'disco', 'dinde', 'hat', 'vinyl',
    'saucisse', 'cornichon', 'raclette', 'flamant', 'dalida', 'moustache'
  ]
$$;

create or replace function private.check_style(p_style jsonb)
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
  if v_font = 'serif' then v_font := 'type'; end if;
  if v_font not in ('hand', 'sans', 'type') then perform private.invalid('style.font'); end if;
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

-- payload sticker : {"kind": "sticker", "sticker": "saucisse", "caption": "..."}
create or replace function public.submit(p_code text, p_payload jsonb)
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
  v_caption text := nullif(btrim(coalesce(p_payload ->> 'caption', '')), '');
  v_path text;
  v_layout text;
  v_sticker text;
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
  if char_length(v_caption) > 80 then perform private.invalid('caption.too_long'); end if;

  if v_kind = 'text' then
    v_text := btrim(p_payload ->> 'text');
    if v_text is null or v_text = '' then perform private.invalid('text.empty'); end if;
    if char_length(v_text) > 280 then perform private.invalid('text.too_long'); end if;

    insert into public.submissions (party_id, author, author_name, kind, text, style)
    values (v_party.id, v_uid, v_name, 'text', v_text, private.check_style(p_payload -> 'style'))
    returning id into v_id;

  elsif v_kind = 'photo' then
    v_path := p_payload ->> 'photo_path';
    v_layout := coalesce(p_payload ->> 'layout', 'full');
    if v_layout = 'polaroid' then v_layout := 'full'; end if;
    if v_layout not in ('full', 'comic', 'points', 'wanted') then perform private.invalid('layout'); end if;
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

  elsif v_kind = 'sticker' then
    v_sticker := p_payload ->> 'sticker';
    if v_sticker is null or not (v_sticker = any (private.sticker_ids())) then perform private.invalid('sticker'); end if;

    insert into public.submissions (party_id, author, author_name, kind, sticker, caption)
    values (v_party.id, v_uid, v_name, 'sticker', v_sticker, v_caption)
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

revoke all on function public.submit(text, jsonb) from public, anon;
grant execute on function public.submit(text, jsonb) to authenticated;
revoke all on function private.sticker_ids() from public;
