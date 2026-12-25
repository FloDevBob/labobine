import { claimCustomName, claimName, GuestError } from '../api'
import type { App } from '../app'
import { h, icon, tape } from '../dom'
import * as icons from '../icons'
import { actionBar, header, infoCard } from './parts'

const NAME_MAX = 30

/** Forme comparable d'un pseudo, comme `private.name_key` dans la base : sans accents ni ponctuation, en minuscules. */
function nameKey(name: string): string {
  const plain = name.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/œ/g, 'oe').replace(/æ/g, 'ae')
  return plain.replace(/[\s\p{P}]+/gu, '') || name.trim().toLowerCase()
}

/** Choisir son pseudo (maquette Main.dc.html) : dans la liste, ou le sien (« Autre… »). */
export function nameScreen(app: App) {
  let picked: string | null = null
  /** L'invité écrit son propre pseudo plutôt que d'en choisir un. */
  let custom = false
  const grid = h('div', { class: 'names', role: 'radiogroup', 'aria-labelledby': 'names-title' })
  const cta = h('button', { type: 'submit', form: 'pseudo-form', class: 'cta', disabled: true }, 'J’assume ce pseudo', icon(icons.arrow))

  const input = h('input', {
    id: 'pseudo', type: 'text', maxlength: NAME_MAX, autocomplete: 'off', autocapitalize: 'words', spellcheck: 'false',
    enterkeyhint: 'go', placeholder: 'Invente le tien', 'aria-describedby': 'pseudo-aide',
  })
  const hint = h('span', { id: 'pseudo-aide', class: 'field-hint', 'aria-live': 'polite' })
  const other = h('label', { for: 'pseudo', class: 'field name-other' },
    h('span', { class: 'field-label' }, 'Autre…'), input, hint)

  /** Pseudo de la soirée identique à celui qui est écrit, aux accents et majuscules près. */
  const same = () => app.party.names.find(({ name }) => nameKey(name) === nameKey(input.value))

  function useCustom() {
    custom = true
    picked = null
    render()
  }
  input.addEventListener('focus', () => { if (input.value.trim()) useCustom() })
  input.addEventListener('input', useCustom)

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
          custom = false
          render()
          grid.querySelector<HTMLElement>('[aria-checked="true"]')?.focus({ preventScroll: true })
        },
      },
      selected ? tape('tape-name') : null,
      h('span', { class: 'name-label' }, name),
      taken ? h('span', { class: 'taken' }, 'déjà pris') : null)
    })
    grid.replaceChildren(...cards)

    const value = input.value.trim()
    const taken = custom && value !== '' && same()?.taken === true
    other.classList.toggle('chosen', custom && value !== '')
    other.classList.toggle('refused', taken)
    input.setAttribute('aria-invalid', String(taken))
    hint.textContent = taken ? 'Déjà pris ce soir. Trouve encore mieux\u00a0!' : ''
    cta.disabled = custom ? value.length < 2 || taken : picked === null
  }

  async function claim(event: Event) {
    event.preventDefault()
    if (cta.disabled) return
    const name = custom ? input.value.trim() : picked
    if (!name) return
    cta.disabled = true
    try {
      await (custom ? claimCustomName(app.code, name) : claimName(app.code, name))
      await app.refresh()
      app.go('text')
    } catch (error) {
      app.toast(error instanceof GuestError ? error.message : 'Oups, réessaie.')
      if (error instanceof GuestError && error.code === 'already_named') {
        await app.refresh().catch(() => {})
        app.go('text')
        return
      }
      // Pseudo pris entre-temps : on relit la liste (celui qui est écrit reste dans le champ).
      picked = null
      await app.refresh().catch(() => {})
      render()
    }
  }

  render()
  return h('main', { class: 'screen screen-name has-bar' },
    header({ party: app.party.name }),
    infoCard(),
    h('div', { class: 'intro' },
      h('h1', { id: 'names-title', class: 'title' }, 'Choisis ton pseudo'),
      h('p', { class: 'lead' }, 'Il signera tes envois. Aux autres de deviner qui se cache derrière. Premier arrivé, premier servi\u00a0!'),
    ),
    h('form', { id: 'pseudo-form', novalidate: true, onsubmit: claim }, other),
    grid,
    actionBar(cta),
  )
}
