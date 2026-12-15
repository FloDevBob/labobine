import '@fontsource-variable/bricolage-grotesque/opsz.css'
import '@fontsource/caveat/700.css'
import '@fontsource/courier-prime/700.css'
import '@fontsource/permanent-marker'
import '@fontsource/special-elite'
import '@fontsource/bangers'
import './style.css'

import { ensureSession, GuestError, joinParty } from './api'
import type { App, Screen } from './app'
import { h } from './dom'
import { codeScreen } from './screens/code'
import { composeScreen } from './screens/compose'
import { messageScreen } from './screens/message'
import { nameScreen } from './screens/name'
import { sentScreen } from './screens/sent'

const root = document.getElementById('app')!
// Chaque écran commence en haut, même après un rechargement.
history.scrollRestoration = 'manual'
const CODE_KEY = 'la-bobine-code'

let app: App | null = null
/** Nettoyage de l'écran courant (minuteurs…). */
let cleanup: (() => void) | undefined

function show(screen: HTMLElement & { cleanup?: () => void }) {
  cleanup?.()
  cleanup = screen.cleanup
  root.replaceChildren(screen, toastRegion)
  // Le titre de l'écran prend le focus : les lecteurs d'écran annoncent le changement.
  const heading = screen.querySelector<HTMLElement>('h1')
  if (heading) {
    heading.tabIndex = -1
    heading.focus({ preventScroll: true })
  }
  window.scrollTo(0, 0)
}

const toastRegion = h('div', { class: 'toast', role: 'alert', 'aria-live': 'assertive' })
let toastTimer: number | undefined
function toast(message: string) {
  toastRegion.textContent = message
  toastRegion.classList.add('visible')
  clearTimeout(toastTimer)
  toastTimer = window.setTimeout(() => toastRegion.classList.remove('visible'), 5000)
}

function go(screen: Screen) {
  if (!app) {
    if (screen === 'code') show(codeScreen({ onCode: start, toast }))
    return
  }
  switch (screen) {
    case 'code': show(codeScreen({ onCode: start, toast })); break
    case 'loading': show(messageScreen({ title: 'Ça charge…', busy: true })); break
    case 'name': show(nameScreen(app)); break
    case 'text':
    case 'photo':
    case 'sticker': show(composeScreen(app, screen)); break
    case 'sent': show(sentScreen(app)); break
    case 'closed': show(closedScreen(app.party.name)); break
    case 'offline': show(offlineScreen(app.code)); break
  }
}

function closedScreen(partyName: string) {
  return messageScreen({
    title: 'La bobine est enroulée !',
    text: `La soirée « ${partyName} » est terminée. Merci pour tes mots et tes photos.`,
  })
}

function offlineScreen(code: string) {
  return messageScreen({
    title: 'Pas de réseau',
    text: 'Impossible de joindre la bobine. Vérifie ta connexion (4G ou Wi-Fi), puis réessaie.',
    action: { label: 'Réessayer', run: () => start(code) },
  })
}

/** Rejoint la soirée `code` : session anonyme, puis join_party. */
async function start(rawCode: string) {
  const code = rawCode.trim().toUpperCase()
  show(messageScreen({ title: 'Ça charge…', busy: true }))
  try {
    await ensureSession()
    const party = await joinParty(code)
    localStorage.setItem(CODE_KEY, party.code)
    const url = new URL(location.href)
    url.searchParams.set('e', party.code)
    history.replaceState(null, '', url)

    app = {
      code: party.code,
      party,
      text: { value: '', style: { font: 'hand', size: 'L', marks: {} } },
      photo: { draft: null, layout: 'full', caption: '' },
      sticker: { id: null, caption: '' },
      nextAllowedAt: new Date(party.next_allowed_at),
      lastSent: null,
      go,
      toast,
      async refresh() {
        if (!app) return
        app.party = await joinParty(app.code)
        app.nextAllowedAt = new Date(app.party.next_allowed_at)
      },
    }
    document.title = `${party.name} · La Bobine`
    if (party.status === 'closed') go('closed')
    else go(party.my_name ? 'text' : 'name')
  } catch (error) {
    const guest = error instanceof GuestError ? error : null
    if (guest?.code === 'offline') {
      show(offlineScreen(code))
    } else if (guest?.code === 'party_closed') {
      show(closedScreen(code))
    } else {
      localStorage.removeItem(CODE_KEY)
      show(codeScreen({ onCode: start, toast, initial: code }))
      toast(guest?.message ?? 'Oups, quelque chose s’est mal passé. Réessaie.')
    }
  }
}

const fromUrl = new URLSearchParams(location.search).get('e')
const initial = fromUrl ?? localStorage.getItem(CODE_KEY)
if (initial) void start(initial)
else go('code')
