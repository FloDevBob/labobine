import { claimName, GuestError } from '../api'
import type { App } from '../app'
import { h, icon, tape } from '../dom'
import * as icons from '../icons'
import { header, infoCard } from './parts'

/** Choisir son nom de scène (maquette Main.dc.html). */
export function nameScreen(app: App) {
  let picked: string | null = null
  const grid = h('div', { class: 'names', role: 'radiogroup', 'aria-labelledby': 'names-title' })
  const cta = h('button', { type: 'button', class: 'cta', disabled: true }, 'C’est moi, en piste !', icon(icons.arrow))

  function render() {
    const cards = app.party.names.map(({ name, taken }, i) => {
      const selected = picked === name
      return h('button', {
        type: 'button',
        role: 'radio',
        class: 'name-card',
        style: `--tilt: ${i % 2 === 0 ? -1.4 : 1.2}deg`,
        'aria-label': taken ? `${name}, déjà pris` : name,
        'aria-checked': String(selected),
        'aria-disabled': taken ? 'true' : null,
        disabled: taken,
        onclick: () => {
          picked = name
          render()
          grid.querySelector<HTMLElement>('[aria-checked="true"]')?.focus()
        },
      },
      selected ? tape('tape-name') : null,
      h('span', { class: 'name-label' }, name),
      taken ? h('span', { class: 'taken' }, 'déjà pris') : null)
    })
    grid.replaceChildren(...cards)
    if (app.party.names.length === 0) {
      grid.replaceChildren(h('p', { class: 'lead' }, 'L’hôte n’a pas encore préparé de noms. Patiente un instant, puis recharge la page.'))
    }
    cta.disabled = picked === null
  }

  cta.addEventListener('click', async () => {
    if (!picked) return
    cta.disabled = true
    try {
      await claimName(app.code, picked)
      await app.refresh()
      app.go('text')
    } catch (error) {
      app.toast(error instanceof GuestError ? error.message : 'Oups, réessaie.')
      if (error instanceof GuestError && error.code === 'already_named') {
        await app.refresh()
        app.go('text')
        return
      }
      // Nom pris entre-temps : on relit la liste.
      picked = null
      await app.refresh().catch(() => {})
      render()
    }
  })

  render()
  return h('main', { class: 'screen screen-name' },
    header({ party: app.party.name }),
    infoCard(),
    h('div', { class: 'intro' },
      h('h1', { id: 'names-title', class: 'title' }, 'Choisis ton nom de scène'),
      h('p', { class: 'lead' }, 'Il signera chacun de tes envois. Premier arrivé, premier servi !'),
    ),
    grid,
    h('div', { class: 'bottom' }, cta),
  )
}
