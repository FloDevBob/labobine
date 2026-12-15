import { submitPhoto, type Layout } from '../api'
import type { App, PhotoDraft } from '../app'
import { clock, h, icon, reducedMotion, tape } from '../dom'
import * as icons from '../icons'
import { halftone } from '../halftone'
import { preparePhoto } from '../photo'
import { handleSendError, ticketFoot, type Panel } from './parts'

const layouts: { id: Layout; label: string }[] = [
  { id: 'full', label: 'Pleine' },
  { id: 'comic', label: 'BD' },
  { id: 'points', label: 'Points' },
  { id: 'wanted', label: 'Recherché·e' },
]

/** Format de l'emplacement vide (paysage), avant qu'une photo soit choisie. */
const EMPTY_RATIO = 4 / 3

/**
 * Panneau « Photo » (maquette Web_Photo.dc.html, sans Polaroid).
 * La photo garde son format : le cadre prend la hauteur de la photo choisie, en douceur.
 * L'aperçu n'est qu'une approximation : le vrai rendu (trame, cadre…) est fait par l'iPhone.
 */
export function photoPanel(app: App, changed: () => void): Panel {
  const state = app.photo
  const name = app.party.my_name ?? ''

  const picture = h('div', { class: 'picture' })
  const box = h('div', { class: 'picture-box' }, picture)
  // Le cadre garde toujours le même élément : le retirer du document couperait l'animation de hauteur.
  const frame = h('div', { class: 'photo-frame' }, box)
  const wantedTitle = h('p', { class: 'wanted-title', 'aria-hidden': 'true' }, 'RECHERCHÉ·E')
  const caption = h('input', {
    id: 'legende', type: 'text', maxlength: 50, class: 'caption', enterkeyhint: 'done',
  })
  caption.value = state.caption
  caption.addEventListener('input', () => { state.caption = caption.value })
  const reward = h('p', { class: 'wanted-reward' }, 'Récompense : une part de gâteau')
  const time = h('span', {}, clock())
  const foot = ticketFoot(name, null)
  if (app.party.show_time) foot.append(time)
  const card = h('div', { class: 'ticket photo-ticket' },
    wantedTitle,
    frame,
    h('label', { for: 'legende', class: 'visually-hidden' }, 'Légende (optionnelle)'),
    caption,
    reward,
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
      const bitmap = await createImageBitmap(blob)
      const ratio = bitmap.width / Math.max(1, bitmap.height)
      bitmap.close()
      if (state.draft) {
        URL.revokeObjectURL(state.draft.url)
        if (state.draft.pointsUrl) URL.revokeObjectURL(state.draft.pointsUrl)
      }
      state.draft = { blob, url: URL.createObjectURL(blob), ratio }
    } catch {
      app.toast('Cette photo n’a pas pu être ouverte. Essaie avec une autre.')
    } finally {
      loading = false
      renderFrame()
      changed()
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

  /** Hauteur du cadre = largeur / format de la photo. Animée par CSS (transition sur `height`). */
  function fitHeight() {
    const ratio = state.draft?.ratio ?? EMPTY_RATIO
    const width = box.clientWidth
    if (width > 0) box.style.height = `${Math.round(width / ratio)}px`
  }
  // Seule la largeur compte : la hauteur change justement quand on anime le cadre.
  let lastWidth = 0
  const observer = new ResizeObserver(() => {
    const width = box.clientWidth
    if (width === lastWidth) return
    const first = lastWidth === 0
    lastWidth = width
    if (first) { fitHeight(); return }
    // Pendant un redimensionnement de la fenêtre, pas d'animation : le cadre suit directement.
    box.classList.add('no-anim')
    fitHeight()
    requestAnimationFrame(() => box.classList.remove('no-anim'))
  })
  observer.observe(frame)

  function renderFrame() {
    frame.dataset.layout = state.layout
    card.dataset.layout = state.layout
    caption.dataset.layout = state.layout
    caption.placeholder = state.layout === 'wanted' ? 'recherché·e pour… (optionnel)' : 'ta légende ici (optionnel)'
    const draft = state.draft
    if (draft) {
      const img = h('img', { src: draft.url, alt: 'Ta photo, en noir et blanc' })
      if (state.layout === 'points') {
        img.alt = 'Ta photo, en trame de points'
        img.style.visibility = 'hidden'
        void pointsUrl(draft).then((url) => { img.src = url; img.style.visibility = '' })
      }
      // La photo apparaît en fondu une fois le cadre à la bonne taille.
      if (!reducedMotion()) img.classList.add('fade-in')
      picture.replaceChildren(img)
    } else {
      picture.replaceChildren(h('span', { class: 'picture-empty' }, loading ? 'Préparation…' : 'Ta photo'))
    }
    box.querySelector('.comic-box')?.remove()
    if (state.layout === 'comic') box.append(h('span', { class: 'comic-box', 'aria-hidden': 'true' }, 'PENDANT CE TEMPS…'))
    fitHeight()
  }

  function renderLayouts() {
    layoutGroup.replaceChildren(...layouts.map(({ id, label }) =>
      h('button', {
        type: 'button', role: 'radio', class: 'chip chip-layout', 'aria-checked': String(state.layout === id),
        onclick: () => { state.layout = id; renderLayouts(); renderFrame() },
      }, icon(icons.layouts[id]), h('span', { class: 'chip-label' }, label))))
  }

  renderLayouts()
  renderFrame()
  const clockTimer = window.setInterval(() => { time.textContent = clock() }, 15_000)

  const el = h('section', { class: 'panel panel-photo' },
    h('div', { class: 'ticket-wrap photo-wrap' }, tape('tape-photo-a'), tape('tape-photo-b'), card),
    h('div', { class: 'pick-row' },
      h('button', { type: 'button', class: 'pick', onclick: () => takeInput.click() }, icon(icons.camera), 'Prendre'),
      h('button', { type: 'button', class: 'pick', onclick: () => pickInput.click() }, icon(icons.gallery), 'Pellicule'),
      takeInput, pickInput),
    layoutGroup,
  )

  return {
    el,
    ready: () => state.draft !== null && !loading,
    async send() {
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
    },
    shown: fitHeight,
    cleanup: () => { clearInterval(clockTimer); observer.disconnect() },
  }
}
