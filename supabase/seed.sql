-- Jeu d'essai local (rejoué par `supabase db reset`). Ne jamais l'appliquer en production.
--
-- Organisateur : hote@labobine.test (connexion par lien magique ; les e-mails locaux
-- arrivent dans Inbucket/Mailpit, voir `supabase status`).
-- Soirée : NOEL-26 « Noël chez Flo », 12 noms, 5 messages prêts.

insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                        confirmation_token, recovery_token, email_change_token_new, email_change)
values ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-a000-000000000001', 'authenticated', 'authenticated',
        'hote@labobine.test', '', now(),
        '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', '');

insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
values (gen_random_uuid(), '00000000-0000-4000-a000-000000000001', '00000000-0000-4000-a000-000000000001',
        '{"sub": "00000000-0000-4000-a000-000000000001", "email": "hote@labobine.test", "email_verified": true}',
        'email', now(), now(), now());

insert into public.parties (id, code, name, owner)
values ('00000000-0000-4000-b000-000000000026', 'NOEL-26', 'Noël chez Flo', '00000000-0000-4000-a000-000000000001');

insert into public.party_names (party_id, name)
select '00000000-0000-4000-b000-000000000026', name
from unnest(array[
  'Capitaine Raclette', 'Duchesse Fondue', 'Baron Paillettes', 'Agent Mojito',
  'La Licorne Masquée', 'Professeur Guirlande', 'Mamie Turbo', 'Le Yéti Poli',
  'Comtesse Clémentine', 'Docteur Disco', 'Lord Marron', 'Miss Tartiflette'
]) as name;

insert into public.party_presets (party_id, text, position)
select '00000000-0000-4000-b000-000000000026', text, position
from unnest(array[
  'Santé à tous !', 'Qui a fini le fromage ?', 'Une chanson, vite !',
  'Meilleure soirée de l’année', 'Ce moment mérite une photo'
]) with ordinality as t(text, position);
