-- Longueur des messages : jusqu'à 280 caractères (déjà la limite de la table et de submit),
-- mais la taille XL est réservée aux messages courts (40 caractères) : au-delà, un ticket XL
-- déroulerait des dizaines de centimètres de papier. Le site empêche déjà ce choix ;
-- ce garde-fou couvre un ancien site encore ouvert chez un invité : le texte passe en L.

create function private.fit_text_size()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.kind = 'text' and new.style ->> 'size' = 'XL' and char_length(new.text) > 40 then
    new.style := jsonb_set(new.style, '{size}', '"L"');
  end if;
  return new;
end;
$$;

create trigger submissions_fit_text_size
  before insert on public.submissions
  for each row execute function private.fit_text_size();
