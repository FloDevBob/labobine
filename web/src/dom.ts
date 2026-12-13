// Mini-outil pour construire le DOM sans framework.

type Child = Node | string | number | false | null | undefined
type Attrs = Record<string, string | number | boolean | EventListener | undefined | null>

export function h<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Attrs = {}, ...children: (Child | Child[])[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) {
    if (value == null || value === false) continue
    if (name.startsWith('on') && typeof value === 'function') {
      el.addEventListener(name.slice(2).toLowerCase(), value)
    } else if (name === 'class') {
      el.className = String(value)
    } else if (name === 'style') {
      el.setAttribute('style', String(value))
    } else if (value === true) {
      el.setAttribute(name, '')
    } else {
      el.setAttribute(name, String(value))
    }
  }
  append(el, children)
  return el
}

export function append(parent: Node, children: (Child | Child[])[]): void {
  for (const child of children.flat()) {
    if (child == null || child === false) continue
    parent.appendChild(child instanceof Node ? child : document.createTextNode(String(child)))
  }
}

/** Icône SVG statique (chaînes écrites dans icons.ts, jamais de données d'utilisateur). */
export function icon(svg: string): Element {
  const template = document.createElement('template')
  template.innerHTML = svg.trim()
  return template.content.firstElementChild!
}

/** Bout de scotch décoratif. */
export function tape(className: string): HTMLSpanElement {
  return h('span', { class: `tape ${className}`, 'aria-hidden': 'true' })
}

export function clock(date = new Date()): string {
  return date.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' })
}

export const reducedMotion = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches

/** Intercale une espace entre les mots : ils restent des éléments séparés mais forment une vraie ligne de texte. */
export function spaced(nodes: Node[]): Node[] {
  return nodes.flatMap((node, i) => (i === 0 ? [node] : [document.createTextNode(' '), node]))
}
