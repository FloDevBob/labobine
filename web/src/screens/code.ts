import { h, icon } from '../dom'
import * as icons from '../icons'
import { actionBar, header, infoCard } from './parts'

/** Sans `?e=` dans l'adresse : l'invité tape le code imprimé sur le ticket QR. */
export function codeScreen(options: { onCode: (code: string) => void; toast: (message: string) => void; initial?: string }) {
  const input = h('input', {
    id: 'code', name: 'code', type: 'text', required: true,
    autocomplete: 'off', autocapitalize: 'characters', spellcheck: 'false', enterkeyhint: 'go',
    maxlength: 16, placeholder: 'NOEL-26', value: options.initial ?? '',
  })
  const form = h('form', { class: 'code-form', novalidate: true },
    h('label', { for: 'code', class: 'field' },
      h('span', { class: 'field-label' }, 'Code de la soirée'),
      input),
    actionBar(h('button', { type: 'submit', class: 'cta' }, 'Entrer', icon(icons.arrow))),
  )
  form.addEventListener('submit', (event) => {
    event.preventDefault()
    const code = input.value.trim()
    if (!code) {
      options.toast('Tape le code écrit sur le ticket (ex. NOEL-26).')
      input.focus()
      return
    }
    options.onCode(code)
  })

  return h('main', { class: 'screen has-bar' },
    header({ party: 'Bienvenue' }),
    infoCard(),
    h('div', { class: 'intro' },
      h('h1', { class: 'title' }, 'Quel est le code de la soirée ?'),
      h('p', { class: 'lead' }, 'Il est imprimé sur le ticket, sous le QR code.'),
    ),
    form,
  )
}
