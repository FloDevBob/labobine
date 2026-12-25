import { GuestError } from '../api'
import { secondsToWait, type App } from '../app'
import { h, icon, tape } from '../dom'
import * as icons from '../icons'

/** En-tête : logo, puis l'étiquette de la soirée (accueil) ou le nom de l'invité. */
export function header(tag: { party: string } | { guest: string }): HTMLElement {
  const right = 'party' in tag
    ? h('span', { class: 'party-tag' }, tag.party.toUpperCase())
    : h('span', { class: 'guest-tag' }, tape('tape-guest'), tag.guest)
  return h('header', { class: 'top' }, h('span', { class: 'brand' }, icon(icons.logo), 'La Bobine'), right)
}

export function infoCard(): HTMLElement {
  return h('section', { class: 'info-card', 'aria-labelledby': 'info-title' },
    tape('tape-info'),
    h('h2', { id: 'info-title', class: 'marker' }, 'C’est quoi, La Bobine ?'),
    h('p', {}, 'Une petite imprimante tourne dans la soirée : tes mots et tes photos sortent sur un long ruban de papier. À la fin, on déroule tout et on relit la soirée !'),
  )
}

/** Barre d'action : toujours visible en bas de l'écran, le contenu défile dessous (l'écran porte la classe `has-bar`). */
export function actionBar(...actions: HTMLElement[]): HTMLElement {
  return h('div', { class: 'send-bar' }, actions)
}

/** Un onglet de l'écran d'envoi (Écrire, Photo, Sticker). */
export interface Panel {
  el: HTMLElement
  /** Le contenu est-il prêt à partir (texte non vide, photo ou sticker choisi) ? */
  ready(): boolean
  send(): Promise<void>
  /** Appelé quand l'onglet devient visible. */
  shown?(): void
  cleanup?(): void
}

/**
 * Bouton « Hop, dans la bobine ! ». Affiche le compte à rebours tant que le délai minimum court.
 * `ready()` dit si le contenu est prêt (texte non vide, photo choisie).
 */
export function sendButton(app: App, ready: () => boolean, send: () => Promise<void>) {
  const label = h('span', {}, 'Hop, dans la bobine !')
  const button = h('button', { type: 'button', class: 'cta send' }, icon(icons.ticket), label)
  let busy = false

  const update = () => {
    const wait = secondsToWait(app)
    label.textContent = busy ? 'Ça part…' : wait > 0 ? `Prochain envoi dans ${wait} s` : 'Hop, dans la bobine !'
    button.disabled = busy || wait > 0 || !ready()
    button.setAttribute('aria-busy', String(busy))
  }
  button.addEventListener('click', async () => {
    if (button.disabled) return
    busy = true
    update()
    try {
      await send()
    } finally {
      busy = false
      if (button.isConnected) update()
    }
  })
  update()
  const timer = window.setInterval(update, 1000)
  return { button, update, stop: () => clearInterval(timer) }
}

/** Pied du ticket : « — Nom » et l'heure. */
export function ticketFoot(name: string, time: string | null): HTMLElement {
  return h('div', { class: 'ticket-foot' }, h('span', {}, `— ${name}`), time ? h('span', {}, time) : null)
}

/** Erreur à l'envoi : délai, soirée close, réseau… Le brouillon est gardé pour réessayer. */
export async function handleSendError(app: App, error: unknown): Promise<void> {
  if (!(error instanceof GuestError)) {
    app.toast('Oups, quelque chose s’est mal passé. Réessaie.')
    return
  }
  app.toast(error.message)
  if (error.code === 'too_soon' && error.wait) {
    app.nextAllowedAt = new Date(Date.now() + error.wait * 1000)
  } else if (error.code === 'party_closed') {
    await app.refresh().catch(() => {})
    app.go('closed')
  } else if (error.code === 'no_name') {
    await app.refresh().catch(() => {})
    app.go('name')
  }
}
