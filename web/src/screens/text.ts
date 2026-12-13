import { submitText, type Font, type Mark, type Size } from '../api'
import type { App } from '../app'
import { clock, h, icon, spaced, tape } from '../dom'
import * as icons from '../icons'
import { handleSendError, header, sendButton, tabs, ticketFoot } from './parts'

const fonts: { id: Font; label: string }[] = [
  { id: 'hand', label: 'Manuscrit' },
  { id: 'sans', label: 'Sans' },
  { id: 'serif', label: 'Serif' },
]
const sizes: Size[] = ['M', 'L', 'XL']
/** 1er toucher : entouré ; 2e : souligné ; 3e : rien. */
const nextMark: Record<string, Mark | undefined> = { none: 'circle', circle: 'under', under: undefined }

/** Les mots, découpés comme le fera l'iPhone à l'impression (espaces), pour que les index des marques correspondent. */
export function words(text: string): string[] {
  return text.split(/\s+/).filter(Boolean)
}

/** Écrire un message (maquette Web_Texte.dc.html). */
export function textScreen(app: App) {
  const draft = app.text
  const name = app.party.my_name ?? ''

  const textarea = h('textarea', {
    id: 'message', rows: 2, maxlength: 120, placeholder: 'Écris ici…', enterkeyhint: 'done',
  })
  textarea.value = draft.value
  const line = h('div', { class: 'ticket-text' })
  const time = h('span', {}, clock())
  const foot = ticketFoot(name, null)
  if (app.party.show_time) foot.append(time)
  const fontGroup = h('div', { class: 'chips chips-3', role: 'radiogroup', 'aria-label': 'Police' })
  const sizeGroup = h('div', { class: 'chips chips-3', role: 'radiogroup', 'aria-label': 'Taille' })

  function renderPreview() {
    line.dataset.font = draft.style.font
    line.dataset.size = draft.style.size
    const list = words(draft.value)
    if (list.length === 0) {
      line.replaceChildren(h('span', { class: 'ticket-placeholder' }, 'Ton message apparaîtra ici'))
      return
    }
    line.replaceChildren(...spaced(list.map((word, i) => {
      const mark = draft.style.marks[i]
      const label = mark === 'circle' ? `${word}, entouré` : mark === 'under' ? `${word}, souligné` : word
      return h('span', { class: 'word' },
        h('button', {
          type: 'button',
          'aria-label': `${label}. Toucher pour changer la marque.`,
          onclick: () => {
            const next = nextMark[mark ?? 'none']
            if (next) draft.style.marks[i] = next
            else delete draft.style.marks[i]
            renderPreview()
            line.querySelectorAll<HTMLButtonElement>('.word button')[i]?.focus()
          },
        }, word),
        mark === 'circle' ? icon(icons.circleMark) : null,
        mark === 'under' ? icon(icons.underMark) : null,
      )
    })))
  }

  function renderChips() {
    fontGroup.replaceChildren(...fonts.map(({ id, label }) =>
      h('button', {
        type: 'button', role: 'radio', class: 'chip', 'aria-checked': String(draft.style.font === id), 'aria-label': label,
        onclick: () => { draft.style.font = id; renderChips(); renderPreview() },
      }, h('span', { class: `sample sample-${id}`, 'aria-hidden': 'true' }, 'Aa'), h('span', { class: 'chip-label' }, label))))
    sizeGroup.replaceChildren(...sizes.map((size) =>
      h('button', {
        type: 'button', role: 'radio', class: 'chip', 'aria-checked': String(draft.style.size === size),
        'aria-label': `Taille ${size}`,
        onclick: () => { draft.style.size = size; renderChips(); renderPreview() },
      }, h('span', { class: 'chip-size' }, size))))
  }

  textarea.addEventListener('input', () => {
    draft.value = textarea.value
    draft.style.marks = {} // les mots ont changé : les marques ne correspondent plus
    renderPreview()
    send.update()
  })

  const presets = h('div', { class: 'presets', 'aria-label': 'Messages prêts' },
    app.party.presets.map((text) => h('button', {
      type: 'button', class: 'preset',
      onclick: () => {
        draft.value = text
        draft.style.marks = {}
        textarea.value = text
        renderPreview()
        send.update()
      },
    }, text)))

  const send = sendButton(app, () => draft.value.trim().length > 0, async () => {
    try {
      const text = draft.value.trim()
      const style = { ...draft.style, marks: { ...draft.style.marks } }
      const sent = await submitText(app.code, text, style)
      app.nextAllowedAt = new Date(sent.next_allowed_at)
      app.lastSent = { kind: 'text', text, style, at: new Date() }
      draft.value = ''
      draft.style.marks = {}
      app.go('sent')
    } catch (error) {
      await handleSendError(app, error)
    }
  })

  renderChips()
  renderPreview()
  const clockTimer = window.setInterval(() => { time.textContent = clock() }, 15_000)

  const screen = h('main', { class: 'screen screen-text' },
    header({ guest: name }),
    tabs(app, 'text'),
    h('h1', { class: 'visually-hidden' }, 'Écrire un message'),
    h('label', { for: 'message', class: 'field' }, h('span', { class: 'field-label' }, 'Ton message'), textarea),
    h('div', { class: 'ticket-wrap text-ticket' },
      tape('tape-ticket'),
      h('div', { class: 'ticket' }, line, foot)),
    h('p', { class: 'hint marker' }, 'touche un mot pour l’entourer ou le souligner'),
    h('div', { class: 'style-row' }, fontGroup, sizeGroup),
    app.party.presets.length ? presets : null,
    h('div', { class: 'bottom' }, send.button),
  ) as HTMLElement & { cleanup?: () => void }
  screen.cleanup = () => { send.stop(); clearInterval(clockTimer) }
  return screen
}
