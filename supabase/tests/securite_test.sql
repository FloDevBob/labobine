-- Tests de sécurité (pgTAP) : `supabase test db`.
-- Critère du jalon M1 : un invité ne peut ni lire les autres envois, ni voler un nom, ni spammer.
--
-- Acteurs (le jeu d'essai crée l'hôte et la soirée NOEL-26) :
--   hôte  00000000-0000-4000-a000-000000000001  compte e-mail
--   Alice aaaaaaaa-0000-4000-a000-00000000000a  invitée anonyme
--   Bob   bbbbbbbb-0000-4000-a000-00000000000b  invité anonyme
-- Pour « se connecter » : request.jwt.claims + set local role authenticated ; « reset role » revient à postgres.

begin;
select plan(60);

insert into auth.users (instance_id, id, aud, role, is_anonymous, created_at, updated_at)
values ('00000000-0000-0000-0000-000000000000', 'aaaaaaaa-0000-4000-a000-00000000000a', 'authenticated', 'authenticated', true, now(), now()),
       ('00000000-0000-0000-0000-000000000000', 'bbbbbbbb-0000-4000-a000-00000000000b', 'authenticated', 'authenticated', true, now(), now());

-- ---------------------------------------------------------------------------
-- Visiteur sans session
-- ---------------------------------------------------------------------------
set local role anon;
select throws_ok($$ select public.join_party('NOEL-26') $$, '42501', null, 'Sans session : join_party refusé');
select throws_ok($$ select * from public.parties $$, '42501', null, 'Sans session : aucune lecture de table');
reset role;

-- ---------------------------------------------------------------------------
-- Alice rejoint la soirée et prend un nom
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub": "aaaaaaaa-0000-4000-a000-00000000000a", "role": "authenticated", "is_anonymous": true}', true);
set local role authenticated;

select throws_ok($$ select public.join_party('PAS-DE-FETE') $$, 'P0001', 'party_not_found', 'Code inconnu');
select is((public.join_party(' noel-26 ') ->> 'name'), 'Noël chez Flo', 'Code en minuscules, avec espaces : accepté');
select is(jsonb_array_length(public.join_party('NOEL-26') -> 'names'), 12, 'Les 12 noms sont proposés');
select is(jsonb_array_length(public.join_party('NOEL-26') -> 'presets'), 5, 'Les 5 messages prêts');
select is(public.join_party('NOEL-26') ->> 'my_name', null, 'Pas encore de nom');
select is(public.join_party('NOEL-26') ->> 'id', '00000000-0000-4000-b000-000000000026', 'join_party donne l''identifiant (dossier des photos)');

select is(public.claim_name('NOEL-26', 'Capitaine Raclette') ->> 'name', 'Capitaine Raclette', 'Alice prend « Capitaine Raclette »');
select is(public.claim_name('NOEL-26', 'Capitaine Raclette') ->> 'name', 'Capitaine Raclette', 'Redemander le même nom : sans effet');
select throws_ok($$ select public.claim_name('NOEL-26', 'Duchesse Fondue') $$, 'P0001', 'already_named', 'Un invité = un nom');
select throws_ok($$ select public.claim_name('NOEL-26', 'Père Noël') $$, 'P0001', 'already_named', 'Nom hors liste, mais déjà nommée');
select is(public.join_party('NOEL-26') ->> 'my_name', 'Capitaine Raclette', 'join_party rend son nom');

-- Aucun accès direct aux tables.
select is_empty($$ select * from public.parties $$, 'Invitée : ne voit pas les soirées');
select is_empty($$ select * from public.party_names $$, 'Invitée : ne voit pas qui a pris quel nom');
select throws_ok(
  $$ insert into public.parties (code, name, owner) values ('ARNAQUE', 'Fausse soirée', 'aaaaaaaa-0000-4000-a000-00000000000a') $$,
  '42501', null, 'Invitée anonyme : ne crée pas de soirée');
select throws_ok(
  $$ insert into public.submissions (party_id, author, author_name, kind, text)
     values ('00000000-0000-4000-b000-000000000026', 'aaaaaaaa-0000-4000-a000-00000000000a', 'Capitaine Raclette', 'text', 'Spam') $$,
  '42501', null, 'Invitée : n''écrit pas dans submissions sans passer par submit');

-- ---------------------------------------------------------------------------
-- Envois d'Alice et délai minimum
-- ---------------------------------------------------------------------------
select ok(public.submit('NOEL-26', '{"kind": "text", "text": "Santé à tous, et vive la bûche !", "style": {"font": "hand", "size": "L", "marks": {"2": "circle", "6": "under"}}}') ? 'id',
          'Alice envoie un texte');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "text", "text": "Encore moi !"}') $$,
                 'P0001', 'too_soon', 'Deuxième envoi immédiat : trop tôt');
select is_empty($$ select * from public.submissions $$, 'Invitée : ne relit même pas ses propres envois');
reset role;

-- Délai à zéro pour tester la validation des envois.
update public.parties set settings = settings || '{"min_delay_s": 0}' where code = 'NOEL-26';

set local role authenticated;
select throws_ok($$ select public.submit('NOEL-26', jsonb_build_object('kind', 'text', 'text', repeat('a', 281))) $$,
                 'P0001', 'invalid_payload', 'Texte de plus de 280 caractères');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "text", "text": "   "}') $$,
                 'P0001', 'invalid_payload', 'Texte vide');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "text", "text": "Coucou", "style": {"font": "comic-sans"}}') $$,
                 'P0001', 'invalid_payload', 'Police inconnue');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "text", "text": "Coucou", "style": {"marks": {"1": "<script>"}}}') $$,
                 'P0001', 'invalid_payload', 'Marque inconnue');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "video"}') $$,
                 'P0001', 'invalid_payload', 'Type d''envoi inconnu');

-- Stickers et police machine à écrire.
select ok(public.submit('NOEL-26', '{"kind": "sticker", "sticker": "saucisse", "caption": "Ça va ?"}') ? 'id',
          'Alice envoie un sticker avec un petit mot');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "sticker", "sticker": "licorne"}') $$,
                 'P0001', 'invalid_payload', 'Sticker inconnu');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "sticker"}') $$,
                 'P0001', 'invalid_payload', 'Sticker manquant');
select ok(public.submit('NOEL-26', '{"kind": "text", "text": "Joyeux Noël", "style": {"font": "type", "size": "XL"}}') ? 'id',
          'Police machine à écrire acceptée');
select ok(public.submit('NOEL-26', '{"kind": "text", "text": "Ancien site", "style": {"font": "serif"}}') ? 'id',
          'Ancien site : serif est encore accepté (converti en machine)');
select ok(public.submit('NOEL-26', jsonb_build_object('kind', 'text', 'text', repeat('a', 280))) ? 'id',
          'Un message de 280 caractères passe');
select ok(public.submit('NOEL-26', jsonb_build_object('kind', 'text', 'text', repeat('b', 41), 'style', jsonb_build_object('size', 'XL'))) ? 'id',
          'Un long message en XL est accepté (et ramené en L, vérifié par l''hôte plus bas)');

-- ---------------------------------------------------------------------------
-- Photos
-- ---------------------------------------------------------------------------
select lives_ok(
  $$ insert into storage.objects (bucket_id, name, owner_id)
     values ('photos', '00000000-0000-4000-b000-000000000026/aaaaaaaa-0000-4000-a000-00000000000a/0b1c2d3e.jpg', 'aaaaaaaa-0000-4000-a000-00000000000a') $$,
  'Alice dépose une photo dans son dossier');
select throws_ok(
  $$ insert into storage.objects (bucket_id, name, owner_id)
     values ('photos', '00000000-0000-4000-b000-000000000026/bbbbbbbb-0000-4000-a000-00000000000b/intrus.jpg', 'aaaaaaaa-0000-4000-a000-00000000000a') $$,
  '42501', null, 'Alice ne dépose rien dans le dossier de Bob');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "photo", "photo_path": "00000000-0000-4000-b000-000000000026/aaaaaaaa-0000-4000-a000-00000000000a/absente.jpg", "layout": "full"}') $$,
                 'P0001', 'invalid_payload', 'Photo jamais déposée');
select ok(public.submit('NOEL-26', '{"kind": "photo", "photo_path": "00000000-0000-4000-b000-000000000026/aaaaaaaa-0000-4000-a000-00000000000a/0b1c2d3e.jpg", "layout": "points", "caption": "la bûche avant le massacre"}') ? 'id',
          'Alice envoie sa photo');
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "photo", "photo_path": "00000000-0000-4000-b000-000000000026/aaaaaaaa-0000-4000-a000-00000000000a/0b1c2d3e.jpg", "layout": "points"}') $$,
                 'P0001', 'invalid_payload', 'La même photo ne s''imprime pas deux fois');
select is_empty($$ select * from storage.objects where bucket_id = 'photos' $$, 'Alice ne relit pas les photos');
reset role;

-- ---------------------------------------------------------------------------
-- Bob : pas de nom, nom déjà pris, tentative de vol
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub": "bbbbbbbb-0000-4000-a000-00000000000b", "role": "authenticated", "is_anonymous": true}', true);
set local role authenticated;

select throws_ok($$ select public.submit('NOEL-26', '{"kind": "text", "text": "Coucou"}') $$,
                 'P0001', 'no_name', 'Bob doit choisir un nom avant d''envoyer');
select throws_ok($$ select public.claim_name('NOEL-26', 'Capitaine Raclette') $$, 'P0001', 'name_taken', 'Bob ne prend pas le nom d''Alice');
select throws_ok($$ select public.claim_name('NOEL-26', 'Père Noël') $$, 'P0001', 'name_unknown', 'Nom hors liste');
-- Pseudo libre : unique dans la soirée, quelle que soit l'écriture.
select throws_ok($$ select public.claim_custom_name('NOEL-26', '  capitaine RACLETTE ! ') $$, 'P0001', 'name_taken',
                 'Pseudo libre : celui d''Alice est refusé même écrit autrement');
select throws_ok($$ select public.claim_custom_name('NOEL-26', ' x ') $$, 'P0001', 'name_invalid', 'Pseudo libre trop court');
select throws_ok($$ select public.claim_custom_name('NOEL-26', repeat('a', 31)) $$, 'P0001', 'name_invalid', 'Pseudo libre trop long');
select is(public.claim_custom_name('NOEL-26', '  Bûche   de Bob ') ->> 'name', 'Bûche de Bob', 'Bob invente son pseudo (espaces nettoyés)');
select is(public.claim_custom_name('NOEL-26', 'buche de bob') ->> 'name', 'Bûche de Bob', 'Redemander le même : sans effet');
select throws_ok($$ select public.claim_custom_name('NOEL-26', 'Encore Bob') $$, 'P0001', 'already_named', 'Pseudo libre : toujours un seul par invité');
select is(jsonb_array_length(public.join_party('NOEL-26') -> 'names'), 13, 'Le pseudo de Bob rejoint la liste');
select ok(public.submit('NOEL-26', '{"kind": "sticker", "sticker": "sapin"}') ? 'id', 'Sticker de Noël accepté');
update public.party_names set claimed_by = 'bbbbbbbb-0000-4000-a000-00000000000b', claimed_at = now() where name = 'Capitaine Raclette';
reset role;

select is((select claimed_by from public.party_names where name = 'Capitaine Raclette'),
          'aaaaaaaa-0000-4000-a000-00000000000a'::uuid, 'Le UPDATE direct de Bob n''a rien volé');

-- Carole : un pseudo libre qui tombe sur un nom proposé encore libre prend ce nom, sans doublon.
insert into auth.users (instance_id, id, aud, role, is_anonymous, created_at, updated_at)
values ('00000000-0000-0000-0000-000000000000', 'cccccccc-0000-4000-a000-00000000000c', 'authenticated', 'authenticated', true, now(), now());
set local role anon;
select throws_ok($$ select public.claim_custom_name('NOEL-26', 'Sans session') $$, '42501', null, 'Sans session : pas de pseudo libre');
reset role;
select set_config('request.jwt.claims', '{"sub": "cccccccc-0000-4000-a000-00000000000c", "role": "authenticated", "is_anonymous": true}', true);
set local role authenticated;
select throws_ok($$ select public.claim_custom_name('NOEL-26', 'BUCHE DE BOB') $$, 'P0001', 'name_taken', 'Le pseudo inventé par Bob est pris');
select is(public.claim_custom_name('NOEL-26', 'docteur disco') ->> 'name', 'Docteur Disco', 'Nom proposé encore libre : pris tel quel');
reset role;

-- ---------------------------------------------------------------------------
-- Hôte : voit ses envois, crée une soirée
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub": "00000000-0000-4000-a000-000000000001", "role": "authenticated", "is_anonymous": false}', true);
set local role authenticated;

select is((select count(*) from public.submissions where author = 'aaaaaaaa-0000-4000-a000-00000000000a')::int, 7, 'L''hôte voit les 7 envois d''Alice (textes, sticker, photo)');
select is((select style ->> 'size' from public.submissions where text = repeat('b', 41)), 'L',
          'Plus de 40 caractères : la taille XL est ramenée en L');
select is((select count(*) from storage.objects where bucket_id = 'photos' and name like '%/aaaaaaaa-0000-4000-a000-00000000000a/%')::int, 1, 'L''hôte voit la photo d''Alice');
select lives_ok($$ insert into public.party_names (party_id, name) values
  ('00000000-0000-4000-b000-000000000026', 'mamie turbo'), ('00000000-0000-4000-b000-000000000026', 'Elfe Service') $$,
  'L''hôte ajoute des noms en cours de soirée');
select is((select count(*) from public.party_names where party_id = '00000000-0000-4000-b000-000000000026')::int, 14,
          'Le doublon « mamie turbo » est ignoré, « Elfe Service » ajouté');
select lives_ok($$ insert into public.parties (code, name) values ('ANNIV-27', 'Anniversaire') $$, 'L''hôte crée une soirée');
reset role;

-- ---------------------------------------------------------------------------
-- Soirée close
-- ---------------------------------------------------------------------------
update public.parties set status = 'closed' where code = 'NOEL-26';
select set_config('request.jwt.claims', '{"sub": "aaaaaaaa-0000-4000-a000-00000000000a", "role": "authenticated", "is_anonymous": true}', true);
set local role authenticated;
select throws_ok($$ select public.submit('NOEL-26', '{"kind": "text", "text": "Trop tard ?"}') $$,
                 'P0001', 'party_closed', 'Soirée close : plus d''envois');
reset role;

select * from finish();
rollback;
