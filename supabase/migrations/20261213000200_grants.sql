-- Droits explicites sur les tables.
--
-- Les projets Supabase récents ne donnent plus automatiquement les droits sur les nouvelles tables
-- aux rôles de l'API (en local, si : d'où un « permission denied for table parties » seulement en ligne).
-- On les donne ici, au plus juste. La RLS (migration du schéma) filtre ensuite ligne par ligne :
-- l'organisateur ne voit que ses soirées, les invités (anonymes, rôle authenticated) ne voient rien
-- et passent par les fonctions RPC.

revoke all on public.parties, public.party_names, public.party_presets, public.submissions from anon, authenticated;

grant select, insert, update, delete on public.parties to authenticated;
grant select, insert, update, delete on public.party_names to authenticated;
grant select, insert, update, delete on public.party_presets to authenticated;
-- Les envois sont créés uniquement par la fonction `submit` (security definer) : pas d'INSERT direct.
grant select, update, delete on public.submissions to authenticated;
