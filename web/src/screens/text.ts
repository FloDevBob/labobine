import { submitText, type Font, type Mark, type Size } from '../api'
import type { App } from '../app'
import { clock, h, icon, spaced, tape } from '../dom'
import * as icons from '../icons'
import { handleSendError, ticketFoot, type Panel } from './parts'

const fonts: { id: Font; label: string }[] = [
  { id: 'hand', label: 'Manuscrit' },
  { id: 'sans', label: 'Sans' },
  { id: 'type', label: 'Machine' },
]
const sizes: Size[] = ['M', 'L', 'XL']
/** Longueur maximale d'un message (la base accepte la même). */
export const TEXT_MAX = 280
/** En XL, seuls les messages courts : au-delà, le ticket déroulerait des dizaines de centimètres. */
export const XL_MAX = 40
/** Le compteur apparaît à l'approche de la limite. */
const COUNTER_FROM = 200
/** 1er toucher : entouré ; 2e : souligné ; 3e : rien. */
const nextMark: Record<string, Mark | undefined> = { none: 'circle', circle: 'under', under: undefined }

/** Les mots, découpés comme le fera l'iPhone à l'impression (espaces), pour que les index des marques correspondent. */
export function words(text: string): string[] {
  return text.split(/\s+/).filter(Boolean)
}

/** Panneau « Écrire » (maquette Web_Texte.dc.html). `changed` prévient le bouton d'envoi. */
export function textPanel(app: App, changed: () => void): Panel {
  const draft = app.text
  const name = app.party.my_name ?? ''

  const textarea = h('textarea', {
    id: 'message', rows: 2, maxlength: TEXT_MAX, placeholder: 'Écris ici…', enterkeyhint: 'done',
    'aria-describedby': 'message-count',
  })
  const counter = h('span', { id: 'message-count', class: 'counter', 'aria-live': 'polite' })
  const sizeNote = h('p', { class: 'size-note', id: 'size-note' })
  const length = () => draft.value.trim().length
  /** Texte trop long pour XL : on repasse en L. */
  function fitSize() {
    if (draft.style.size === 'XL' && length() > XL_MAX) draft.style.size = 'L'
  }
  function renderCounter() {
    const n = draft.value.length
    counter.textContent = n >= COUNTER_FROM ? `${n} / ${TEXT_MAX}` : ''
    counter.classList.toggle('full', n >= TEXT_MAX)
  }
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
    const xlBlocked = length() > XL_MAX
    sizeGroup.replaceChildren(...sizes.map((size) => {
      const blocked = size === 'XL' && xlBlocked
      return h('button', {
        type: 'button', role: 'radio', class: 'chip', 'aria-checked': String(draft.style.size === size),
        'aria-label': blocked ? `Taille ${size}, pour les messages de ${XL_MAX} caractères maximum` : `Taille ${size}`,
        'aria-disabled': blocked ? 'true' : null,
        'aria-describedby': blocked ? 'size-note' : null,
        onclick: () => {
          if (blocked) { sizeNote.classList.remove('shake'); void sizeNote.offsetWidth; sizeNote.classList.add('shake'); return }
          draft.style.size = size; renderChips(); renderPreview()
        },
      }, h('span', { class: 'chip-size' }, size))
    }))
    sizeNote.textContent = xlBlocked ? `XL : pour les messages courts (${XL_MAX} caractères max).` : ''
  }

  textarea.addEventListener('input', () => {
    draft.value = textarea.value
    draft.style.marks = {} // les mots ont changé : les marques ne correspondent plus
    fitSize()
    renderChips()
    renderCounter()
    renderPreview()
    changed()
  })

  const presets = h('div', { class: 'presets', 'aria-label': 'Messages prêts' },
    app.party.presets.map((text) => h('button', {
      type: 'button', class: 'preset',
      onclick: () => {
        draft.value = text
        draft.style.marks = {}
        textarea.value = text
        fitSize()
        renderChips()
        renderCounter()
        renderPreview()
        changed()
      },
    }, text)))

  fitSize()
  renderChips()
  renderCounter()
  renderPreview()
  const clockTimer = window.setInterval(() => { time.textContent = clock() }, 15_000)

  const el = h('section', { class: 'panel panel-text' },
    h('label', { for: 'message', class: 'field' },
      h('span', { class: 'field-head' }, h('span', { class: 'field-label' }, 'Ton message'), counter), textarea),
    h('div', { class: 'ticket-wrap text-ticket' },
      tape('tape-ticket'),
      h('div', { class: 'ticket' }, line, foot)),
    h('p', { class: 'hint marker' }, 'touche un mot pour l’entourer ou le souligner'),
    h('div', { class: 'style-row' }, fontGroup, sizeGroup),
    sizeNote,
    app.party.presets.length ? presets : null,
  )

  return {
    el,
    ready: () => draft.value.trim().length > 0,
    async send() {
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
    },
    cleanup: () => clearInterval(clockTimer),
  }
}
