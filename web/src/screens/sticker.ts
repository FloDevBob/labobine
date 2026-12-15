import { submitSticker } from '../api'
import type { App } from '../app'
import { clock, h, icon, tape } from '../dom'
import { stickerById, stickerGroups } from '../stickers'
import { handleSendError, ticketFoot, type Panel } from './parts'

/** Panneau « Sticker » : on choisit un dessin, on peut ajouter un petit mot, on envoie. */
export function stickerPanel(app: App, changed: () => void): Panel {
  const state = app.sticker
  const name = app.party.my_name ?? ''

  const art = h('div', { class: 'sticker-preview' })
  const caption = h('input', {
    id: 'petit-mot', type: 'text', maxlength: 40, class: 'sticker-caption', enterkeyhint: 'done',
    placeholder: 'un petit mot ? (optionnel)',
  })
  caption.value = state.caption
  caption.addEventListener('input', () => { state.caption = caption.value })
  const time = h('span', {}, clock())
  const foot = ticketFoot(name, null)
  if (app.party.show_time) foot.append(time)

  const buttons = new Map<string, HTMLButtonElement>()
  const groups = stickerGroups.map((group) =>
    h('div', { class: 'sticker-group' },
      h('p', { class: 'sticker-group-title', id: `stickers-${group.title}` }, group.title),
      h('div', { class: 'sticker-grid', role: 'radiogroup', 'aria-labelledby': `stickers-${group.title}` },
        group.items.map((sticker) => {
          const button = h('button', {
            type: 'button', role: 'radio', class: 'sticker-choice', 'aria-label': sticker.label,
            onclick: () => { state.id = sticker.id; render(); changed() },
          }, icon(sticker.svg))
          buttons.set(sticker.id, button)
          return button
        }))))

  function render() {
    const sticker = state.id ? stickerById(state.id) : undefined
    if (sticker) {
      const svg = icon(sticker.svg)
      svg.classList.add('pop')
      art.replaceChildren(svg)
    } else {
      art.replaceChildren(h('span', { class: 'sticker-empty' }, 'Choisis un sticker'))
    }
    for (const [id, button] of buttons) button.setAttribute('aria-checked', String(id === state.id))
  }

  render()
  const clockTimer = window.setInterval(() => { time.textContent = clock() }, 15_000)

  const el = h('section', { class: 'panel panel-sticker' },
    h('div', { class: 'ticket-wrap sticker-ticket' },
      tape('tape-sticker'),
      h('div', { class: 'ticket' },
        art,
        h('label', { for: 'petit-mot', class: 'visually-hidden' }, 'Petit mot (optionnel)'),
        caption,
        foot)),
    groups,
  )

  return {
    el,
    ready: () => state.id !== null,
    async send() {
      const id = state.id
      if (!id) return
      try {
        const text = state.caption.trim()
        const sent = await submitSticker(app.code, id, text)
        app.nextAllowedAt = new Date(sent.next_allowed_at)
        app.lastSent = { kind: 'sticker', sticker: id, caption: text, at: new Date() }
        state.caption = ''
        app.go('sent')
      } catch (error) {
        await handleSendError(app, error)
      }
    },
    cleanup: () => clearInterval(clockTimer),
  }
}
