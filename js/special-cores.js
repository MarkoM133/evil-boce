// Special cores (Marko 2026-12-04): Cores a card puts on the table face up (Ladybug Core, Arrow Core). They are not
// cards: no code, no deck, no Publish. Their text is the Words › Terms entry of the same name, and the fx word that
// places one says which cards make it. Card editor › Sets › Cores shows them in a band on top; the card that makes one
// links to it. The sign is the one the game draws on the chip (game/scenes/match/jo1_looks.gd, core_sign).
// No I/O, the same for the app and the tests.

export const SPECIAL_CORES = [
  { key: 'ladybug', name: 'Ladybug Core', fx: 'LADYBUG' },
  { key: 'arrow', name: 'Arrow Core', fx: 'ARROW_CORE' },
];

const fxWords = fx => new Set(String(fx ?? '').toUpperCase().match(/[A-Z_]+/g) ?? []);

// The special cores a card's fx puts on the table.
export function coresMadeBy(card) {
  const words = fxWords(card?.fx);
  return SPECIAL_CORES.filter(s => words.has(s.fx));
}

// The cards that put this special core on the table, by code.
export function makersOf(core, cards) {
  return (cards ?? []).filter(c => !c.deleted && fxWords(c.fx).has(core.fx))
    .sort((a, b) => a.id.localeCompare(b.id, undefined, { numeric: true }));
}

// Its explanation from Words › Terms ('' while the term has none).
export function coreText(core, terms) {
  const t = (terms ?? []).find(x => String(x?.name ?? '').trim().toLowerCase() === core.name.toLowerCase());
  return String(t?.text ?? '').trim();
}

const f = n => n.toFixed(3);

function sign(key) {
  if (key === 'ladybug') {
    const r = 0.74;
    let b = `<g transform="translate(0 .05)"><circle r="${f(r)}" fill="#d8322a" stroke="#1b1b1b" stroke-width="${f(r * 0.12)}"/>`;
    b += `<path d="M${f(-r * 0.55)} ${f(-r * 0.62)}A${f(r * 0.62)} ${f(r * 0.5)} 0 0 1 ${f(r * 0.55)} ${f(-r * 0.62)}" fill="#1b1b1b"/>`;
    b += `<line x1="0" y1="${f(-r * 0.55)}" x2="0" y2="${f(r * 0.95)}" stroke="#1b1b1b" stroke-width="${f(r * 0.1)}"/>`;
    for (const [x, y] of [[-0.45, -0.05], [0.45, -0.05], [-0.38, 0.45], [0.38, 0.45]]) b += `<circle cx="${f(x * r)}" cy="${f(y * r)}" r="${f(r * 0.16)}" fill="#1b1b1b"/>`;
    return `${b}</g>`;
  }
  const r = 0.72;
  const pts = [[0, -1], [0.5, -0.05], [0.22, -0.12], [0.3, 0.55], [0, 0.9], [-0.3, 0.55], [-0.22, -0.12], [-0.5, -0.05]];
  return `<g transform="rotate(-18)"><path d="M${pts.map(([x, y]) => `${f(x * r)} ${f(y * r)}`).join('L')}Z" fill="#e8b53a" stroke="#3a2a06" stroke-width="${f(r * 0.08)}" stroke-linejoin="round"/>`
    + `<line x1="0" y1="${f(-r * 0.8)}" x2="0" y2="${f(r * 0.7)}" stroke="#fff2c4" stroke-width="${f(r * 0.07)}"/><ellipse cy="${f(r * 0.3)}" rx="${f(r * 0.14)}" ry="${f(r * 0.2)}" fill="#2f6b3a"/></g>`;
}

function hex(R, fill) {
  const p = [];
  for (let i = 0; i < 6; i++) {
    const a = Math.PI / 180 * (60 * i - 90);
    p.push(`${f(R * Math.cos(a))},${f(R * Math.sin(a))}`);
  }
  return `<polygon points="${p.join(' ')}" fill="${fill}"/>`;
}

// The chip as it lies on the table, in the hexagon the Cores page draws for every Core: an SVG data URL.
export function corePicture(key) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-1.25 -1.25 2.5 2.5">${hex(1.12, '#101010')}${hex(1.04, '#ececec')}${hex(0.86, '#17282a')}<g transform="scale(.62)">${sign(key)}</g></svg>`;
  return `data:image/svg+xml;utf8,${encodeURIComponent(svg)}`;
}
