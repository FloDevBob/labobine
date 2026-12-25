import { createClient, type PostgrestError } from '@supabase/supabase-js'

// Accès à Supabase pour les invités : une session anonyme (gardée par le navigateur),
// puis uniquement les fonctions RPC (voir supabase/migrations/…_guest_rpc.sql).

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined
const key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined
if (!url || !key) throw new Error('VITE_SUPABASE_URL et VITE_SUPABASE_ANON_KEY manquent (voir web/.env.example).')

const supabase = createClient(url, key, {
  auth: { persistSession: true, autoRefreshToken: true, storageKey: 'la-bobine-session' },
})

export type Font = 'hand' | 'sans' | 'type'
export type Size = 'M' | 'L' | 'XL'
export type Mark = 'circle' | 'under'
export type Layout = 'full' | 'comic' | 'points' | 'wanted'

export interface TextStyle {
  font: Font
  size: Size
  /** Index du mot (0 = premier) → marque. */
  marks: Record<number, Mark>
}

export interface Party {
  id: string
  code: string
  name: string
  status: 'open' | 'paused' | 'closed'
  my_name: string | null
  names: { name: string; taken: boolean }[]
  presets: string[]
  min_delay_s: number
  show_time: boolean
  next_allowed_at: string
}

export interface Sent {
  id: string
  next_allowed_at: string
}

/** Erreur à montrer telle quelle à l'invité (en français). */
export class GuestError extends Error {
  constructor(
    message: string,
    readonly code: string,
    /** Secondes restantes, pour `too_soon`. */
    readonly wait?: number,
  ) {
    super(message)
  }
}

const messages: Record<string, string> = {
  party_not_found: 'Ce code ne correspond à aucune soirée. Vérifie-le sur le ticket.',
  party_closed: 'La soirée est terminée : la bobine est déjà enroulée !',
  not_signed_in: 'Session perdue. Recharge la page.',
  name_unknown: 'Ce pseudo ne fait pas partie de la liste.',
  name_taken: 'Trop tard, quelqu’un vient de prendre ce pseudo ! Choisis-en un autre.',
  name_invalid: 'Ton pseudo doit faire entre 2 et 30 caractères.',
  already_named: 'Tu as déjà un pseudo pour cette soirée.',
  no_name: 'Choisis d’abord ton pseudo.',
  too_soon: 'Doucement ! Attends un peu avant le prochain envoi.',
  invalid_payload: 'Cet envoi n’a pas pu être accepté.',
  offline: 'Pas de réseau pour l’instant. Vérifie ta connexion et réessaie.',
  upload_failed: 'La photo n’est pas partie. Réessaie.',
}

function guestError(error: PostgrestError | Error | { message: string; details?: string | null }): GuestError {
  const code = error.message in messages ? error.message : isOffline(error) ? 'offline' : 'unknown'
  if (code === 'too_soon') {
    const wait = Number((error as PostgrestError).details) || 30
    return new GuestError(`Doucement ! Prochain envoi possible dans ${wait} s.`, code, wait)
  }
  return new GuestError(messages[code] ?? 'Oups, quelque chose s’est mal passé. Réessaie.', code)
}

function isOffline(error: { message: string }): boolean {
  return !navigator.onLine || /fetch|network|load failed/i.test(error.message)
}

/** Ouvre (ou reprend) la session anonyme de cet appareil. */
export async function ensureSession(): Promise<string> {
  const { data } = await supabase.auth.getSession()
  if (data.session) return data.session.user.id
  const { data: signed, error } = await supabase.auth.signInAnonymously()
  if (error || !signed.user) throw guestError(error ?? new Error('not_signed_in'))
  return signed.user.id
}

async function rpc<T>(name: string, args: Record<string, unknown>): Promise<T> {
  let result
  try {
    result = await supabase.rpc(name, args)
  } catch (error) {
    throw guestError(error as Error)
  }
  if (result.error) throw guestError(result.error)
  return result.data as T
}

export const joinParty = (code: string) => rpc<Party>('join_party', { p_code: code })

export const claimName = (code: string, name: string) =>
  rpc<{ name: string }>('claim_name', { p_code: code, p_name: name })

/** Pseudo inventé par l'invité ; refusé (`name_taken`) s'il est déjà pris dans la soirée, même écrit autrement. */
export const claimCustomName = (code: string, name: string) =>
  rpc<{ name: string }>('claim_custom_name', { p_code: code, p_name: name })

export const submitText = (code: string, text: string, style: TextStyle) =>
  rpc<Sent>('submit', { p_code: code, p_payload: { kind: 'text', text, style } })

/** Dépose la photo (déjà préparée) dans le dossier de l'invité, puis l'envoie. */
export async function submitPhoto(code: string, partyId: string, photo: Blob, layout: Layout, caption: string): Promise<Sent> {
  const uid = await ensureSession()
  const path = `${partyId}/${uid}/${crypto.randomUUID()}.jpg`
  let upload
  try {
    upload = await supabase.storage.from('photos').upload(path, photo, { contentType: 'image/jpeg', upsert: false })
  } catch (error) {
    throw guestError(error as Error)
  }
  if (upload.error) throw isOffline(upload.error) ? guestError(upload.error) : new GuestError(messages.upload_failed!, 'upload_failed')
  return rpc<Sent>('submit', { p_code: code, p_payload: { kind: 'photo', photo_path: path, layout, caption } })
}

/** Sticker choisi dans la liste (stickers.ts), avec un petit mot facultatif. */
export const submitSticker = (code: string, sticker: string, caption: string) =>
  rpc<Sent>('submit', { p_code: code, p_payload: { kind: 'sticker', sticker, caption } })
