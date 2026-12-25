import { secondsToWait, type App, type LastSent } from '../app'
import { clock, h, icon, reducedMotion, spaced } from '../dom'
import * as icons from '../icons'
import { stickerById } from '../stickers'
import { actionBar, header } from './parts'
import { words } from './text'

/**
 * « Ça déroule ! » (maquette Web_Envoye.dc.html), joué une seule fois :
 * l'imprimante vibre, le ticket sort par à-coups, se balance, puis une copie est arrachée et s'envole.
 */
export function sentScreen(app: App) {
  const sent = app.lastSent
  const name = app.party.my_name ?? ''

  // Contenu du ticket, en deux exemplaires : celui qui sort de la fente et la copie arrachée.
  const ticketBody = () => h('div', { class: 'mini-body' },
    sent ? miniContent(sent) : null,
    h('span', { class: 'mini-foot' }, h('span', {}, `— ${name}`), app.party.show_time && sent ? h('span', {}, clock(sent.at)) : null))

  const emerging = h('div', { class: 'emerge' }, h('div', { class: 'tick-top mini' }, ticketBody()))
  const torn = h('div', { class: 'tear', 'aria-hidden': 'true' }, h('div', { class: 'tick-top' }, h('div', { class: 'ticket mini' }, ticketBody())))

  const printer = h('div', { class: 'printer-scene', 'aria-hidden': 'true' },
    h('div', { class: 'printer buzz' },
      h('span', { class: 'slot' }), h('span', { class: 'slot-shine' }),
      h('span', { class: 'printer-row' },
        h('span', { class: 'printer-status' }, h('span', { class: 'led pulse' }), h('span', {}, 'EN COURS…')),
        h('span', { class: 'printer-knob' }))),
    h('div', { class: 'slot-window' }, emerging, h('span', { class: 'slot-shadow' })),
    torn,
    h('span', { class: 'slot-lip buzz' }),
  )

  const confetti = ['#FF5B3A', '#D4F24A', '#7DE8C1', '#A38BFF', '#FF8AD4'].map((color, i) =>
    h('span', { class: 'bit', 'aria-hidden': 'true', style: `left: ${12 + i * 19}%; background: ${color}; animation-delay: ${3.3 + i * 0.2}s` }))

  // Compte à rebours avant le prochain envoi.
  const total = Math.max(1, secondsToWait(app))
  const ringLabel = h('span', { class: 'ring-label' })
  const ring = h('div', { class: 'cooldown' })
  ring.append(icon(`<svg width="40" height="40" viewBox="0 0 40 40" aria-hidden="true"><circle cx="20" cy="20" r="18" fill="none" stroke="rgba(34,32,28,.15)" stroke-width="4"/><circle class="ring" cx="20" cy="20" r="18" fill="none" stroke="#FF5B3A" stroke-width="4" stroke-linecap="round" stroke-dasharray="113" transform="rotate(-90 20 20)" style="animation-duration: ${total}s"/></svg>`), ringLabel)
  const again = h('button', { type: 'button', class: 'cta', onclick: () => app.go(sent?.kind ?? 'text') },
    sent?.kind === 'photo' ? 'Encore une photo !' : sent?.kind === 'sticker' ? 'Encore un sticker !' : 'Encore un ticket !')
  const other = h('button', { type: 'button', class: 'link', onclick: () => app.go(sent?.kind === 'text' || !sent ? 'photo' : 'text') },
    sent?.kind === 'text' || !sent ? 'Plutôt une photo' : 'Plutôt un mot')

  const update = () => {
    const wait = secondsToWait(app)
    ringLabel.textContent = wait > 0 ? `Prochain envoi possible dans ${wait} s` : 'Tu peux renvoyer un ticket !'
    ring.classList.toggle('done', wait === 0)
  }
  update()
  const timer = window.setInterval(update, 1000)

  const screen = h('main', { class: 'screen screen-sent has-bar has-bar-2' },
    confetti,
    header({ guest: name }),
    printer,
    h('div', { class: 'sent-text' },
      h('h1', { class: 'sent-title' }, 'Ça déroule !'),
      h('p', { class: 'lead' }, sent?.kind === 'photo'
        ? 'Ta photo sort de la bobine dans un instant. File voir l’imprimante !'
        : sent?.kind === 'sticker'
          ? 'Ton sticker sort de la bobine en ce moment. File voir l’imprimante !'
          : 'Ton message sort de la bobine en ce moment. File voir l’imprimante !')),
    ring,
    actionBar(again, other),
  ) as HTMLElement & { cleanup?: () => void }

  // La hauteur de sortie dépend de la longueur du ticket : mesurée une fois affiché.
  requestAnimationFrame(() => {
    const height = emerging.getBoundingClientRect().height
    // Le ticket sort de toute sa hauteur, dans la limite de la fenêtre au-dessus de la fente (222 px).
    const rise = Math.min(Math.max(height, 90), 222)
    screen.style.setProperty('--rise', `${rise}px`)
    // La copie arrachée a le bas au ras de la fente, comme le ticket qu'elle remplace.
    torn.style.top = `${225 - torn.getBoundingClientRect().height + 4}px`
    if (reducedMotion()) emerging.style.transform = `translateY(-${rise}px)`
  })
  screen.cleanup = () => clearInterval(timer)
  return screen
}

function miniContent(sent: LastSent): HTMLElement {
  if (sent.kind === 'sticker') {
    const sticker = stickerById(sent.sticker)
    return h('span', { class: 'mini-sticker' },
      sticker ? icon(sticker.svg) : null,
      sent.caption ? h('span', { class: 'mini-sticker-caption' }, sent.caption) : null)
  }
  if (sent.kind === 'photo') {
    return h('span', { class: 'mini-photo', 'data-layout': sent.layout },
      h('img', { src: sent.url, alt: '' }),
      sent.caption ? h('span', { class: 'mini-caption' }, sent.caption) : null)
  }
  return h('span', { class: 'mini-text', 'data-font': sent.style.font },
    spaced(words(sent.text).map((word, i) => {
      const mark = sent.style.marks[i]
      return h('span', { class: 'word' }, word,
        mark === 'circle' ? icon(icons.circleMark) : null,
        mark === 'under' ? icon(icons.underMark) : null)
    })))
}
