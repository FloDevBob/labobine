import type { Layout, Party, TextStyle } from './api'

/** Onglets de l'écran d'envoi. */
export type Tab = 'text' | 'photo' | 'sticker'

export type Screen = 'code' | 'loading' | 'name' | Tab | 'sent' | 'closed' | 'offline'

/** Ce qui vient de partir, pour l'animation « Ça déroule ! ». */
export type LastSent =
  | { kind: 'text'; text: string; style: TextStyle; at: Date }
  | { kind: 'photo'; url: string; layout: Layout; caption: string; at: Date }
  | { kind: 'sticker'; sticker: string; caption: string; at: Date }

export interface PhotoDraft {
  blob: Blob
  url: string
  /** Largeur / hauteur : la photo garde son format, jamais recadrée. */
  ratio: number
  /** Aperçu de la trame « Points », calculé à la demande. */
  pointsUrl?: string
}

/** État partagé par les écrans. Pas d'historique : rien n'est gardé au-delà de la session de l'onglet. */
export interface App {
  code: string
  party: Party
  /** Brouillon du texte, gardé quand on passe d'un onglet à l'autre. */
  text: { value: string; style: TextStyle }
  photo: { draft: PhotoDraft | null; layout: Layout; caption: string }
  sticker: { id: string | null; caption: string }
  /** Prochain envoi autorisé par le serveur (délai minimum). */
  nextAllowedAt: Date
  lastSent: LastSent | null
  go(screen: Screen): void
  /** Message d'erreur passager, lu par les lecteurs d'écran. */
  toast(message: string): void
  /** Relit la soirée (noms pris, messages prêts, délai). */
  refresh(): Promise<void>
}

/** Secondes avant le prochain envoi (0 si c'est possible tout de suite). */
export function secondsToWait(app: App): number {
  return Math.max(0, Math.ceil((app.nextAllowedAt.getTime() - Date.now()) / 1000))
}
