-- La Bobine : tables, sécurité au niveau des lignes (RLS), bucket des photos.
-- Voir docs/PLAN.md § 2.
--
-- Deux sortes d'utilisateurs :
-- - l'organisateur, connecté par lien magique (compte e-mail) : il possède ses soirées et lit tout ce qui les concerne ;
-- - les invités, en session anonyme (`signInAnonymously`) : ils ne touchent jamais aux tables directement,
--   seulement aux fonctions RPC de la migration suivante (join_party, claim_name, submit).

-- Fonctions internes, non exposées par l'API (PostgREST n'expose que `public`).
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

-- Vrai si l'utilisateur courant est connecté avec un vrai compte (pas un invité anonyme).
create function private.is_host()
returns boolean
language sql
stable
set search_path = ''
as $$
  select auth.uid() is not null
     and coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false
$$;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.parties (
  id          uuid primary key default gen_random_uuid(),
  -- Code saisi par les invités, toujours en capitales : NOEL-26.
  code        text not null unique check (code ~ '^[A-Z0-9][A-Z0-9-]{2,15}$'),
  name        text not null check (char_length(btrim(name)) between 1 and 60),
  owner       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  status      text not null default 'open' check (status in ('open', 'paused', 'closed')),
  settings    jsonb not null default '{"min_delay_s": 30, "show_time": true, "separator": "stars", "require_validation": false}'
              check (jsonb_typeof(settings) = 'object'),
  created_at  timestamptz not null default now()
);
comment on column public.parties.status is
  'open : envois acceptés et imprimés ; paused : envois acceptés, impression en pause ; closed : plus d''envois.';

create index parties_owner_idx on public.parties (owner);

-- Noms « incroyables » : chaque invité en réserve un, un nom pris n'est plus proposé.
create table public.party_names (
  party_id    uuid not null references public.parties (id) on delete cascade,
  name        text not null check (char_length(btrim(name)) between 1 and 40),
  claimed_by  uuid references auth.users (id) on delete set null,
  claimed_at  timestamptz,
  primary key (party_id, name),
  check ((claimed_by is null) = (claimed_at is null))
);
-- Un invité = un nom par soirée.
create unique index party_names_one_per_guest on public.party_names (party_id, claimed_by) where claimed_by is not null;

-- Messages prêts proposés aux invités.
create table public.party_presets (
  id          uuid primary key default gen_random_uuid(),
  party_id    uuid not null references public.parties (id) on delete cascade,
  text        text not null check (char_length(btrim(text)) between 1 and 120),
  position    integer not null default 0
);
create index party_presets_party_idx on public.party_presets (party_id, position);

create table public.submissions (
  id           uuid primary key default gen_random_uuid(),
  party_id     uuid not null references public.parties (id) on delete cascade,
  author       uuid not null references auth.users (id) on delete cascade,
  author_name  text not null,
  kind         text not null check (kind in ('text', 'photo')),
  text         text check (char_length(text) <= 280),
  -- {"font": "hand|sans|serif", "size": "M|L|XL", "marks": {"2": "circle", "6": "under"}}
  style        jsonb,
  -- Chemin dans le bucket `photos` : <party_id>/<uid>/<uuid>.jpg
  photo_path   text,
  layout       text check (layout in ('polaroid', 'full', 'comic', 'points')),
  caption      text check (char_length(caption) <= 80),
  status       text not null default 'queued' check (status in ('queued', 'printing', 'printed', 'removed')),
  created_at   timestamptz not null default now(),
  printed_at   timestamptz,
  check (
    (kind = 'text' and text is not null and photo_path is null)
    or (kind = 'photo' and photo_path is not null and layout is not null)
  )
);
create index submissions_party_idx on public.submissions (party_id, created_at);
-- Délai minimum entre deux envois : dernier envoi d'un invité dans une soirée.
create index submissions_author_idx on public.submissions (party_id, author, created_at desc);

-- ---------------------------------------------------------------------------
-- RLS : l'organisateur voit et gère ses soirées ; les invités n'ont aucun accès direct.
-- ---------------------------------------------------------------------------

alter table public.parties enable row level security;
alter table public.party_names enable row level security;
alter table public.party_presets enable row level security;
alter table public.submissions enable row level security;

-- Les visiteurs non connectés n'ont rien à faire dans les tables.
revoke all on public.parties, public.party_names, public.party_presets, public.submissions from anon;

-- Vrai si l'utilisateur courant organise cette soirée (security definer : évite de dépendre de la RLS de `parties`).
create function private.owns_party(p_party_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.parties p
    where p.id = p_party_id and p.owner = auth.uid()
  )
$$;
revoke all on function private.owns_party(uuid) from public;
grant execute on function private.owns_party(uuid) to authenticated;

create policy "L'organisateur lit ses soirées"
  on public.parties for select to authenticated
  using (owner = auth.uid());

create policy "Un compte (non anonyme) crée une soirée à son nom"
  on public.parties for insert to authenticated
  with check (owner = auth.uid() and private.is_host());

create policy "L'organisateur modifie ses soirées"
  on public.parties for update to authenticated
  using (owner = auth.uid())
  with check (owner = auth.uid());

create policy "L'organisateur supprime ses soirées"
  on public.parties for delete to authenticated
  using (owner = auth.uid());

create policy "L'organisateur gère les noms"
  on public.party_names for all to authenticated
  using (private.owns_party(party_id))
  with check (private.owns_party(party_id));

create policy "L'organisateur gère les messages prêts"
  on public.party_presets for all to authenticated
  using (private.owns_party(party_id))
  with check (private.owns_party(party_id));

-- Les invités écrivent par la fonction `submit`, jamais directement.
create policy "L'organisateur lit les envois"
  on public.submissions for select to authenticated
  using (private.owns_party(party_id));

create policy "L'organisateur change l'état des envois"
  on public.submissions for update to authenticated
  using (private.owns_party(party_id))
  with check (private.owns_party(party_id));

create policy "L'organisateur supprime les envois"
  on public.submissions for delete to authenticated
  using (private.owns_party(party_id));

-- Temps réel : l'app s'abonne aux insertions (la RLS ci-dessus filtre : seul l'organisateur les reçoit).
alter publication supabase_realtime add table public.submissions;

-- ---------------------------------------------------------------------------
-- Photos : bucket privé, 1,5 Mo max, JPEG.
-- Chemin : <party_id>/<uid>/<uuid>.jpg — un invité n'écrit que dans son propre dossier.
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 1572864, array['image/jpeg'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Vrai si l'invité courant peut déposer une photo à ce chemin :
-- son propre dossier, dans une soirée non close où il a réservé un nom.
create function private.can_upload_photo(p_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
     and (storage.foldername(p_path))[2] = auth.uid()::text
     and array_length(storage.foldername(p_path), 1) = 2
     and exists (
       select 1
       from public.parties p
       join public.party_names n on n.party_id = p.id
       where p.id::text = (storage.foldername(p_path))[1]
         and p.status <> 'closed'
         and n.claimed_by = auth.uid()
     )
$$;
revoke all on function private.can_upload_photo(text) from public;
grant execute on function private.can_upload_photo(text) to authenticated;

-- Vrai si l'utilisateur courant organise la soirée du dossier de ce chemin.
create function private.owns_photo(p_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.parties p
    where p.id::text = (storage.foldername(p_path))[1]
      and p.owner = auth.uid()
  )
$$;
revoke all on function private.owns_photo(text) from public;
grant execute on function private.owns_photo(text) to authenticated;

create policy "Un invité dépose une photo dans son dossier"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and private.can_upload_photo(name));

create policy "L'organisateur lit les photos de ses soirées"
  on storage.objects for select to authenticated
  using (bucket_id = 'photos' and private.owns_photo(name));

create policy "L'organisateur efface les photos de ses soirées"
  on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and private.owns_photo(name));
