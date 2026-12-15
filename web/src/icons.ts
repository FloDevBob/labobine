// Icônes reprises des maquettes (docs/maquettes/Web_*.dc.html).

export const logo = `<svg width="38" height="32" viewBox="0 0 48 40" fill="none" stroke="#1E1F24" stroke-width="2" stroke-linejoin="round" aria-hidden="true"><path d="M7 4h33a4 6.5 0 0 1 0 13H7a4 6.5 0 0 1 0-13z" fill="#D4F24A"/><path d="M10 13h27v19l-2.25 2.5l-2.25-2.5l-2.25 2.5l-2.25-2.5l-2.25 2.5l-2.25-2.5l-2.25 2.5l-2.25-2.5l-2.25 2.5l-2.25-2.5l-2.25 2.5l-2.25-2.5V13z" fill="#fff"/><path d="M15 20h17M15 25h11" stroke-width="1.5" stroke-linecap="round"/><ellipse cx="40" cy="10.5" rx="4" ry="6.5" fill="#FF5B3A"/><ellipse cx="40" cy="10.5" rx="1.1" ry="1.9" fill="#1E1F24"/></svg>`

export const pen = `<svg width="18" height="18" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M4 16l2.5-.6L15 7l-2-2-8.4 8.5z"/></svg>`

export const camera = `<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" aria-hidden="true"><path d="M3 7h3l1.5-2h5L14 7h3v9H3z"/><circle cx="10" cy="11.5" r="2.8"/></svg>`

export const gallery = `<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="14" height="12" rx="2"/><path d="M3 13l4-4 3 3 2-2 5 5"/></svg>`

export const arrow = `<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><path d="M4 10h11M11 5l5 5-5 5"/></svg>`

/** Demi-ticket cranté du bouton « Hop, dans la bobine ! ». */
export const ticket = `<svg class="send-ticket" width="30" height="33" viewBox="0 0 24 26" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round" aria-hidden="true"><path d="M5 2h14v16l-1.75 2.2l-1.75-2.2l-1.75 2.2l-1.75-2.2l-1.75 2.2l-1.75-2.2l-1.75 2.2l-1.75-2.2z" fill="#fff"/><path d="M8.5 7h7M8.5 11h4.5" stroke-linecap="round"/></svg>`

/** Mot entouré : ellipse irrégulière. */
export const circleMark = `<svg class="mark-circle" aria-hidden="true" viewBox="0 0 100 40" preserveAspectRatio="none"><path d="M8 22C6 9 40 3 66 5s30 10 28 19-30 14-56 12S4 30 14 16" fill="none" stroke="#1E1F24" stroke-width="2.4" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>`

/** Mot souligné : trait ondulé. */
export const underMark = `<svg class="mark-under" aria-hidden="true" viewBox="0 0 100 10" preserveAspectRatio="none"><path d="M2 6C25 2 50 8 98 3" fill="none" stroke="#1E1F24" stroke-width="2.6" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>`

/** Flèche dessinée du Polaroid, avec liseré blanc. */
export const polaroidArrow = `<svg class="polaroid-arrow" width="64" height="56" viewBox="0 0 60 50" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 46C10 30 16 16 30 6M19 8l11-3-1 11" stroke="#fff" stroke-width="7"/><path d="M14 46C10 30 16 16 30 6M19 8l11-3-1 11" stroke="#1E1F24" stroke-width="3"/></svg>`

function dots(): string {
  // Petite trame : rayon plus grand au centre, comme la mise en page « Points ».
  let d = ''
  for (let row = 0; row < 5; row++) {
    for (let col = 0; col < 6; col++) {
      const x = 3 + col * 4 + (row % 2) * 2
      const y = 3 + row * 4
      const r = 0.8 + 0.9 * Math.max(0, 1 - Math.hypot(x - 13, y - 11) / 12)
      d += `<circle cx="${x}" cy="${y}" r="${r.toFixed(2)}"/>`
    }
  }
  return `<svg width="26" height="22" viewBox="0 0 26 22" fill="#1E1F24" aria-hidden="true">${d}</svg>`
}

export const layouts: Record<'full' | 'comic' | 'points' | 'wanted', string> = {
  full: `<svg width="26" height="22" viewBox="0 0 26 22" fill="none" stroke="#1E1F24" stroke-width="1.8" stroke-linejoin="round" aria-hidden="true"><path d="M2 4a3 3 0 0 1 3-3h16a3 3 0 0 1 3 3v11a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3zM5 21h10"/></svg>`,
  comic: `<svg width="26" height="22" viewBox="0 0 26 22" fill="none" stroke="#1E1F24" stroke-width="1.8" stroke-linejoin="round" aria-hidden="true"><path d="M2 2h22v18H2zM4 4h9v4H4zM15 12h7v5h-5l-2 2z"/></svg>`,
  points: dots(),
  wanted: `<svg width="26" height="22" viewBox="0 0 26 22" fill="none" stroke="#1E1F24" stroke-width="1.8" stroke-linejoin="round" aria-hidden="true"><path d="M5 1h16v20H5zM8 3.5h10M9 6h8v8H9zM8 17h10M8 19h6"/></svg>`,
}

/** Onglet Sticker : petit visage. */
export const smile = `<svg width="18" height="18" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="10" cy="10" r="7.5"/><path d="M7.2 8.2v.4M12.8 8.2v.4M6.8 12q3.2 3 6.4 0"/></svg>`
