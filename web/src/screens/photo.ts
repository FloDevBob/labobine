import { submitPhoto, type Layout } from '../api'
import type { App, PhotoDraft } from '../app'
import { append, clock, h, icon, tape } from '../dom'
import * as icons from '../icons'
import { halftone } from '../halftone'
import { preparePhoto } from '../photo'
import { handleSendError, header, sendButton, tabs, ticketFoot } from './parts'

const layouts: { id: Layout; label: string }[] = [
  { id: 'polaroid', label: 'Polaroid' },
  { id: 'full', label: 'Pleine' },
  { id: 'comic', label: 'BD' },
  { id: 'points', label: 'Points' },
]

/**
 * Envoyer une photo (maquette Web_Photo.dc.html).
 * L'aperçu n'est qu'une approximation CSS : le vrai rendu (trame, cadre…) est fait par l'iPhone.
 */
export function photoScreen(app: App) {
  const state = app.photo
  const name = app.party.my_name ?? ''

  const picture = h('div', { class: 'picture' })
  const frame = h('div', { class: 'photo-frame' })
  const caption = h('input', {
    id: 'legende', type: 'text', maxlength: 50, class: 'caption', enterkeyhint: 'done',
    placeholder: 'ta légende (optionnel)',
  })
  caption.value = state.caption
  caption.addEventListener('input', () => { state.caption = caption.value })
  const time = h('span', {}, clock())
  const foot = ticketFoot(name, null)
  if (app.party.show_time) foot.append(time)
  const card = h('div', { class: 'ticket photo-ticket' },
    frame,
    h('label', { for: 'legende', class: 'visually-hidden' }, 'Légende (optionnelle)'),
    caption,
    foot)
  const layoutGroup = h('div', { class: 'chips chips-4', role: 'radiogroup', 'aria-label': 'Mise en page de la photo' })

  // Deux champs fichier : « Prendre » ouvre l'appareil photo, « Pellicule » la galerie.
  const takeInput = h('input', { type: 'file', accept: 'image/*', capture: 'environment', class: 'visually-hidden', tabindex: -1, 'aria-hidden': 'true' })
  const pickInput = h('input', { type: 'file', accept: 'image/*', class: 'visually-hidden', tabindex: -1, 'aria-hidden': 'true' })
  let loading = false

  async function onFile(input: HTMLInputElement) {
    const file = input.files?.[0]
    input.value = ''
    if (!file) return
    loading = true
    renderFrame()
    try {
      const blob = await preparePhoto(file)
      if (state.draft) {
        URL.revokeObjectURL(state.draft.url)
        if (state.draft.pointsUrl) URL.revokeObjectURL(state.draft.pointsUrl)
      }
      state.draft = { blob, url: URL.createObjectURL(blob) }
    } catch {
      app.toast('Cette photo n’a pas pu être ouverte. Essaie avec une autre.')
    } finally {
      loading = false
      renderFrame()
      send.update()
    }
  }
  takeInput.addEventListener('change', () => onFile(takeInput))
  pickInput.addEventListener('change', () => onFile(pickInput))

  /** Trame « Points » calculée une fois par photo (quelques dizaines de ms). */
  async function pointsUrl(draft: PhotoDraft): Promise<string> {
    if (!draft.pointsUrl) {
      const bitmap = await createImageBitmap(draft.blob)
      const canvas = halftone(bitmap)
      bitmap.close()
      const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/png'))
      draft.pointsUrl = blob ? URL.createObjectURL(blob) : draft.url
    }
    return draft.pointsUrl
  }

  function renderFrame() {
    frame.dataset.layout = state.layout
    caption.dataset.layout = state.layout
    const draft = state.draft
    if (draft) {
      const img = h('img', { src: draft.url, alt: 'Ta photo, en noir et blanc' })
      if (state.layout === 'points') {
        img.alt = 'Ta photo, en trame de points'
        img.style.visibility = 'hidden'
        void pointsUrl(draft).then((url) => { img.src = url; img.style.visibility = '' })
      }
      picture.replaceChildren(img)
    } else {
      picture.replaceChildren(h('span', { class: 'picture-empty' }, loading ? 'Préparation…' : 'Ta photo'))
    }
    frame.replaceChildren()
    append(frame, [
      state.layout === 'polaroid' ? h('span', { class: 'polaroid-tape', 'aria-hidden': 'true' }) : null,
      h('div', { class: 'picture-box' },
        picture,
        state.layout === 'comic' ? h('span', { class: 'comic-box', 'aria-hidden': 'true' }, 'PENDANT CE TEMPS…') : null),
      state.layout === 'polaroid' ? icon(icons.polaroidArrow) : null,
    ])
  }

  function renderLayouts() {
    layoutGroup.replaceChildren(...layouts.map(({ id, label }) =>
      h('button', {
        type: 'button', role: 'radio', class: 'chip chip-layout', 'aria-checked': String(state.layout === id),
        onclick: () => { state.layout = id; renderLayouts(); renderFrame() },
      }, icon(icons.layouts[id]), h('span', { class: 'chip-label' }, label))))
  }

  const send = sendButton(app, () => state.draft !== null && !loading, async () => {
    const draft = state.draft
    if (!draft) return
    try {
      const sent = await submitPhoto(app.code, app.party.id, draft.blob, state.layout, state.caption.trim())
      app.nextAllowedAt = new Date(sent.next_allowed_at)
      const url = state.layout === 'points' && draft.pointsUrl ? draft.pointsUrl : draft.url
      app.lastSent = { kind: 'photo', url, layout: state.layout, caption: state.caption.trim(), at: new Date() }
      state.draft = null // l'URL reste valide pour l'animation
      state.caption = ''
      app.go('sent')
    } catch (error) {
      await handleSendError(app, error)
    }
  })

  renderLayouts()
  renderFrame()
  const clockTimer = window.setInterval(() => { time.textContent = clock() }, 15_000)

  const screen = h('main', { class: 'screen screen-photo' },
    header({ guest: name }),
    tabs(app, 'photo'),
    h('h1', { class: 'visually-hidden' }, 'Envoyer une photo'),
    h('div', { class: 'ticket-wrap photo-wrap' }, tape('tape-photo-a'), tape('tape-photo-b'), card),
    h('div', { class: 'pick-row' },
      h('button', { type: 'button', class: 'pick', onclick: () => takeInput.click() }, icon(icons.camera), 'Prendre'),
      h('button', { type: 'button', class: 'pick', onclick: () => pickInput.click() }, icon(icons.gallery), 'Pellicule'),
      takeInput, pickInput),
    layoutGroup,
    h('div', { class: 'bottom' }, send.button),
  ) as HTMLElement & { cleanup?: () => void }
  screen.cleanup = () => { send.stop(); clearInterval(clockTimer) }
  return screen
}
