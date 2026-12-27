// Special cores (Marko 2026-12-04): Cores a card puts on the table face up (Ladybug Core, Arrow Core, meals). They are not
// cards: no code, no deck, no Publish. Their text is the Words › Terms entry of the same name, and the fx word that
// places one says which cards make it. Card editor › Sets › Cores shows them in a band on top; the card that makes one
// links to it. The sign is the one the game draws on the chip (game/scenes/match/jo1_looks.gd, core_sign).
// No I/O, the same for the app and the tests.

export const SPECIAL_CORES = [
  { key: 'ladybug', name: 'Ladybug Core', fx: 'LADYBUG' },
  { key: 'arrow', name: 'Arrow Core', fx: 'ARROW_CORE' },
  // The three meals (Meat, Spicy Curry, Dessert) are one entry: one fx word and one term (2026-12-27).
  { key: 'meal', name: 'Meal', fx: 'MEAL' },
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

// A meal is no chip on the table but food on a plate (game/scenes/match/meal_looks.gd), so its picture is the three
// plates from above, in the game's colours: meat on a bone, curry with rice and a chilli, a pudding with a cherry.
function plates() {
  const plate = (x, y, food) => `<g transform="translate(${x} ${y})"><circle r=".56" cy=".05" fill="#000" opacity=".45"/><circle r=".56" fill="#2f6fd6"/><circle r=".52" fill="#f6f3ec"/><circle r=".42" fill="#e6e1d5"/><circle r=".4" fill="#f6f3ec"/>${food}</g>`;
  const bone = [[-0.36, -0.05], [-0.36, 0.06], [0.36, -0.06], [0.36, 0.05]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r=".07"/>`).join('');
  const meat = `<g transform="rotate(-28)"><g fill="#e3c88f" stroke="#7a5a2c" stroke-width=".05" stroke-linejoin="round">${bone}<rect x="-.34" y="-.05" width=".68" height=".1"/></g><g fill="#e3c88f">${bone}<rect x="-.34" y="-.05" width=".68" height=".1"/></g><ellipse rx=".26" ry=".21" fill="#a4481c"/><ellipse cx="-.03" cy="-.06" rx=".17" ry=".1" fill="#c4642a"/></g>`;
  const curry = '<circle r=".35" fill="#d8420f"/><circle cx=".17" cy=".14" r=".065" fill="#f0a02a"/><circle cx=".22" cy="-.09" r=".065" fill="#f0a02a"/><circle cx=".02" cy=".25" r=".065" fill="#f0a02a"/>'
    + '<circle cx="-.1" cy="-.04" r=".19" fill="#fffaf0"/><path d="M-.2 .06Q-.2 -.2 .02 -.27L.07 -.2Q-.08 -.12 -.2 .06Z" fill="#ef1c12"/><path d="M.03 -.24L.1 -.33" stroke="#2f9a3a" stroke-width=".05" stroke-linecap="round"/>';
  const dessert = '<circle r=".31" fill="#ffd75e"/><circle r=".23" fill="#7a3410"/><circle r=".15" fill="#fff"/><circle r=".09" fill="#e8103c"/><path d="M.02 -.05Q.08 -.17 .17 -.2" fill="none" stroke="#3f7d2a" stroke-width=".035" stroke-linecap="round"/>';
  return plate(0, -0.52, meat) + plate(-0.6, 0.48, curry) + plate(0.6, 0.48, dessert);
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
  if (key === 'meal') return `data:image/svg+xml;utf8,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="-1.25 -1.25 2.5 2.5">${plates()}</svg>`)}`;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-1.25 -1.25 2.5 2.5">${hex(1.12, '#101010')}${hex(1.04, '#ececec')}${hex(0.86, '#17282a')}<g transform="scale(.62)">${sign(key)}</g></svg>`;
  return `data:image/svg+xml;utf8,${encodeURIComponent(svg)}`;
}
