import type { App, Tab } from '../app'
import { h, icon, reducedMotion } from '../dom'
import * as icons from '../icons'
import { header, sendButton, type Panel } from './parts'
import { photoPanel } from './photo'
import { stickerPanel } from './sticker'
import { textPanel } from './text'

const tabs: { id: Tab; label: string; svg: string }[] = [
  { id: 'text', label: 'Écrire', svg: icons.pen },
  { id: 'photo', label: 'Photo', svg: icons.camera },
  { id: 'sticker', label: 'Sticker', svg: icons.smile },
]

/**
 * Écran d'envoi : trois onglets dans un seul écran. La pastille glisse d'un onglet à l'autre
 * et les panneaux défilent de côté ; chaque panneau défile en hauteur sous le bouton
 * « Hop, dans la bobine ! », toujours visible en bas.
 */
export function composeScreen(app: App, initial: Tab) {
  const name = app.party.my_name ?? ''
  let current = Math.max(0, tabs.findIndex((tab) => tab.id === initial))

  const changed = () => send.update()
  const panels: Panel[] = [textPanel(app, changed), photoPanel(app, changed), stickerPanel(app, changed)]
  const send = sendButton(app, () => panels[current]!.ready(), () => panels[current]!.send())

  const buttons = tabs.map((tab, i) => h('button', {
    type: 'button', class: 'tab', role: 'tab', id: `tab-${tab.id}`, 'aria-controls': `panel-${tab.id}`,
    onclick: () => select(i),
  }, icon(tab.svg), tab.label))
  const nav = h('div', { class: 'tabs', role: 'tablist', 'aria-label': 'Que veux-tu envoyer ?' },
    h('span', { class: 'tab-pill', 'aria-hidden': 'true' }), buttons)
  // Flèches gauche / droite entre les onglets (motif « tablist »).
  nav.addEventListener('keydown', (event) => {
    const step = event.key === 'ArrowRight' ? 1 : event.key === 'ArrowLeft' ? -1 : 0
    if (!step) return
    event.preventDefault()
    select((current + step + tabs.length) % tabs.length)
    buttons[current]!.focus()
  })

  panels.forEach((panel, i) => {
    panel.el.id = `panel-${tabs[i]!.id}`
    panel.el.setAttribute('role', 'tabpanel')
    panel.el.setAttribute('aria-labelledby', `tab-${tabs[i]!.id}`)
  })
  const track = h('div', { class: 'track' }, panels.map((panel) => panel.el))

  // La piste prend la hauteur du panneau affiché : la page défile juste ce qu'il faut.
  const fitTrack = () => { track.style.height = `${panels[current]!.el.offsetHeight}px` }
  const observer = new ResizeObserver(fitTrack)
  panels.forEach((panel) => observer.observe(panel.el))

  function select(index: number, first = false) {
    const changedTab = index !== current
    current = index
    nav.style.setProperty('--tab', String(index))
    track.style.setProperty('--tab', String(index))
    buttons.forEach((button, i) => {
      button.setAttribute('aria-selected', String(i === index))
      button.tabIndex = i === index ? 0 : -1
    })
    // Les panneaux cachés sortent du parcours au clavier et des lecteurs d'écran.
    panels.forEach((panel, i) => { panel.el.inert = i !== index })
    panels[index]!.shown?.()
    fitTrack()
    // Nouvel onglet : on remonte en haut de la page (sans à-coup si le mouvement est réduit).
    if (!first && changedTab && window.scrollY > 0) {
      window.scrollTo({ top: 0, behavior: reducedMotion() ? 'auto' : 'smooth' })
    }
    send.update()
  }
  select(current, true)

  const screen = h('main', { class: 'screen screen-compose' },
    header({ guest: name }),
    h('h1', { class: 'visually-hidden' }, 'Envoyer dans la bobine'),
    nav,
    h('div', { class: 'viewport' }, track),
    h('div', { class: 'send-bar' }, send.button),
  ) as HTMLElement & { cleanup?: () => void }
  screen.cleanup = () => {
    observer.disconnect()
    send.stop()
    panels.forEach((panel) => panel.cleanup?.())
  }
  return screen
}
