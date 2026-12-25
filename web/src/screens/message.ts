import { h } from '../dom'
import { actionBar, header } from './parts'

/** Écran simple : chargement, soirée terminée, pas de réseau. */
export function messageScreen(options: { title: string; text?: string; busy?: boolean; action?: { label: string; run: () => void } }) {
  return h('main', { class: options.action ? 'screen has-bar' : 'screen', 'aria-busy': options.busy ? 'true' : null },
    header({ party: 'La Bobine' }),
    h('div', { class: 'message' },
      options.busy ? h('div', { class: 'spinner', 'aria-hidden': 'true' }) : null,
      h('h1', { class: 'title' }, options.title),
      options.text ? h('p', { class: 'lead' }, options.text) : null,
    ),
    options.action ? actionBar(h('button', { type: 'button', class: 'cta', onclick: options.action.run }, options.action.label)) : null,
  )
}
