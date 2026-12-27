import { splitTerms, termNames } from './terms.js';
import { KB_VERB_NEXT } from './card-text.js';
import { renderTypeFace } from './type-face.js';
// Crtanje karte za editor karata: iz karte, predloška (data/card-frames/<predložak>/layout.json) i arta
// nacrta platno 1500×2100. Isti modul koriste preview u editoru, Objava (PNG) i provjere.
// Predložak je podatak: slojevi okvira (Card Engine exporti, bijeli, tintaju se bojom karte), prozor arta
// i kućice za tekst. Dok pravih slojeva nema, crta se privremeni okvir po boji (interim/<Boja>.png).

export const CARD_W = 1500;
export const CARD_H = 2100;

// Boje karata kao u Card Engineu (tinta okvira) i za oznake faza.
export const TINTS = { Cyan: '#00ffff', Yellow: '#ffff00', Purple: '#ff00ff', Red: '#ff0000', Blue: '#0000ff', Green: '#00ff00' };
// Knockback is the blue of the Hero cards: pure blue was too dark on black (Marko 2026-12-16).
export const STAT_TINTS = { pwr: '#ffff00', dmg: '#ff0000', kb: '#4f7cff', rng: '#00ffff', hp: '#00ff00' };
const LIGHT = new Set(['Cyan', 'Yellow', 'Green', 'None']);
// Boje oznaka faza (odluka 2026-11-05): svaka faza svoja boja, a ne boja karte; Start i End tihi (siva),
// PASSIVE bijel. Tekst crn na svijetloj oznaci, bijel na tamnoj.
export const PHASE_COLORS = { PASSIVE: '#f3efe7', START: '#80838b', PREROLL: '#9ee34a', ROLL: '#00ffff', POSTROLL: '#ff6fb1', BATTLE: '#ff0000', END: '#80838b' };
const darkInk = hex => { const n = parseInt(hex.slice(1), 16); return ((n >> 16) * 299 + ((n >> 8) & 255) * 587 + (n & 255) * 114) / 1000 > 150; };
// Colorless karta (color "None"): siv okvir; boje bonusa (bonusColors) su na rubu dijamanta i u traci bonusa.
export const CARD_TINTS = { ...TINTS, None: '#c4cad1' };
// Token (GDD 10, Marko 2026-11-14, mockup token-ghost.html "A + riječ"): the frame is always violet, whatever the
// card's colour (the colour still counts for the rules and the text); under the art an hourglass, TOKEN and the rule.
export const TOKEN_TINT = '#8f5cff';
export const TOKEN_INK = '#c9b3ff';
export const TOKEN_RULE = 'Disappears at the end of the turn';
// The hourglass, the token mark (24 × 24, as in the mockup).
export const HOURGLASS = 'M6 3h12M6 21h12M7 3c0 5 10 6 10 9s-10 4-10 9M17 3c0 5-10 6-10 9s10 4 10 9';
// Card types whose effects stay in play: an effect of theirs without a phase is PASSIVE.
export const PASSIVE_TYPES = ['Hero', 'Evolution', 'Equipment', 'Assist'];
export const BONUS_DOT = { Cyan: '#00ffff', Yellow: '#ffee00', Purple: '#b040ff', Red: '#ff2a1f', Blue: '#2a6bff', Green: '#00ff40' };
const COLOR_WORD = '(Cyan|Yellow|Purple|Red|Blue|Green)';
const STAT_WORDS = { power: 'pwr', dmg: 'dmg', hp: 'hp', range: 'rng', kb: 'kb', knockback: 'kb' };
// "Red Bonus:" ili "Cyan / Purple Bonus:" na početku retka: bonus za te boje.
export const BONUS_RE = new RegExp(`^${COLOR_WORD}(?:\\s*/\\s*${COLOR_WORD})?(?:\\s*/\\s*${COLOR_WORD})?\\s+Bonus\\s*:\\s*`, 'i');
// "{Flazzard} Bonus:" (Marko 2026-11-21): a bonus for the hero called that, or carrying that tag. Same chip, no dots.
const TAG_BONUS_RE = /^\{([^}]+)\}\s+Bonus\s*:\s*/i;

export const TITLE_FONT = '"Agency FB", "Barlow Condensed", "Arial Narrow", sans-serif';
const TEXT_FONT = '"Barlow Semi Condensed", "Barlow Condensed", "Arial Narrow", sans-serif';

const PHASE_RE = /^((?:Start|Preroll|Roll|Postroll|Battle|End)(?: Phase)?)(\s+Once Per Turn)?\s*:\s*/i;
const RANGE_RE = /^\[Range\]\s*/i;
const COND_RE = /^(If [^,]+,)\s*/;
// Ikone u tekstu: riječ stata iza broja ili iza more/less (kako je Card Engine crtao sprite: "heals 3 HP",
// "+2000 Power", "more HP", "1 Energy"; broj i ikona su spojeni, iza more/less/most/least ostaje razmak ("the most Power", Marko 2026-11-07); HP, DMG i Power su ikona i bez broja: "Set their Power to 0", 2026-11-20), stari tokeni [PWR]…, i {Trait} podebljano. Tekst karte ostaje u riječima (igra ih čita).
// "Range" velikim slovom je ikona i bez broja ("in Range", "Hero's Range"; Marko 2026-11-05), "range" malim ostaje riječ.
// Pojmovi pravila (Marko 2026-11-21): riječi s popisa (data/terms.json) crtaju se zlatno i podebljano. Popis postavi
// editor kad ga učita; bez popisa tekst je kao prije.
let TERM_NAMES = [];
export function setRuleTerms(terms) {
  TERM_NAMES = termNames(terms);
}
const TERM_INK = '#ffd36a';

// A stat word is an icon wherever it stands. "Knockback" too, except as the verb, when its target follows
// (KB_VERB_NEXT in card-text.js: "Knockback an Opponent's Hero").
const ICON_RE = new RegExp('\\[(PWR|DMG|HP|RNG|KB)\\]|\\{([^}]+)\\}'
  + '|(?:(?<=\\d)\\s?|(?<=\\b(?:more|less|most|least)\\s))(HP|DMG|Power|Range|Knockback|Energy)\\b'
  + `|\\b(HP|DMG|Energy|Range|Power|Knockback(?!\\s+(?:${KB_VERB_NEXT})\\b))\\b`, 'g');
const WORD_ICON = { HP: 'hp', DMG: 'dmg', Power: 'pwr', Range: 'rng', Knockback: 'kb', Energy: 'energy' };

// ---------- predložak ----------

// Predložak za kartu: zadan na karti (template) ili po tipu.
export function templateName(card) {
  return card.template ?? ({ Hero: 'hero', Evolution: 'evolution', Stage: 'stage', Core: 'core', Combo: 'combo' })[card.type] ?? 'action';
}

// Predložak iz data/card-frames/<name>/: layout.json i sve slike koje traži (slojevi, privremeni okviri, ikone).
// load(path) vraća URL za datoteku u data/ ili null.
export async function loadTemplate(name, load) {
  const base = `card-frames/${name}`;
  const url = await load(`${base}/layout.json`);
  if (!url) throw new Error(`No data/${base}/layout.json (card frames are in the shared folder).`);
  const layout = await (await fetch(url)).json();
  const images = new Map();
  const get = async rel => {
    if (!images.has(rel)) {
      const u = await load(rel.startsWith('../') ? `card-frames/${rel.slice(3)}` : `${base}/${rel}`);
      images.set(rel, u ? await loadImage(u).catch(() => null) : null);
    }
    return images.get(rel);
  };
  const icons = {};
  for (const [k, rel] of Object.entries(layout.icons ?? {})) icons[k] = await get(rel);
  // Combo: crta se kodom, bez slika okvira (varijanta D, 2026-11-07).
  if (layout.kind === 'combo') return { name, layout, icons };
  // Core: slika, ili heksagon s efektom.
  if (layout.kind === 'image') return { name, layout, icons, hexagon: layout.hexagon ? await get(layout.hexagon) : null };
  // Heroj i evolucija: jedan gotov okvir po boji.
  if (layout.kind === 'hero') {
    const frames = {};
    for (const x of Object.values(FRAME_LETTER)) frames[x] = await get(layout.frame.replace('{letter}', x));
    return { name, layout, frames, icons };
  }
  // Pravi slojevi, ako su svi tu; inače privremeni okvir po boji.
  const layers = [];
  let real = true;
  for (const l of layout.layers) {
    if (l.art) { layers.push(l); continue; }
    const img = await get(l.src);
    if (!img) real = false;
    layers.push({ ...l, img });
  }
  const interim = {};
  if (!real) for (const c of Object.keys(TINTS)) interim[c] = await get(layout.interim.replace('{color}', c));
  return { name, layout, layers: real ? layers : null, interim, icons };
}

export function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error(`Image did not load: ${src}`));
    img.src = src;
  });
}

// Fontovi moraju biti učitani prije crtanja (canvas ne čeka). Agency FB je sistemski (Windows).
export async function fontsReady() {
  const want = [`106px ${TITLE_FONT}`, `bold 106px ${TITLE_FONT}`, `80px ${TEXT_FONT}`, `bold 80px ${TEXT_FONT}`, `600 80px ${TEXT_FONT}`];
  await Promise.all(want.map(f => document.fonts.load(f).catch(() => null)));
  return document.fonts.check('106px "Agency FB"');
}

// ---------- karta ----------

// Nacrta kartu na canvas (veličine CARD_W×CARD_H). art: učitana slika ili null.
// Vraća upozorenja za editor: tekst na najmanjem fontu, naslov smanjen do kraja, nema arta.
export function renderCard(canvas, card, tpl, art, emblem = null) {
  if (tpl.layout.kind === 'hero') return renderHero(canvas, card, tpl, art, emblem);
  if (tpl.layout.kind === 'image') return renderImage(canvas, card, tpl, art);
  if (tpl.layout.kind === 'combo') return renderCombo(canvas, card, tpl, art);
  canvas.width = CARD_W;
  canvas.height = CARD_H;
  const ctx = canvas.getContext('2d');
  ctx.clearRect(0, 0, CARD_W, CARD_H);
  if (tpl.layout.name === 'action') return renderTypeFace(ctx, card, tpl, art);
  return renderStage(ctx, card, tpl, art);
}

// Stage: its own grey frame, black name and text on a light box.
function renderStage(ctx, card, tpl, art) {
  const L = tpl.layout;
  const warnings = [];
  for (const l of tpl.layers ?? [{ art: true }]) {
    if (l.art) drawArt(ctx, art, card.artCrop, L, !!tpl.layers);
    else ctx.drawImage(tinted(l.img, l.tint || null), 0, 0, CARD_W, CARD_H);
  }
  if (!art) warnings.push('No art yet.');
  const ink = box => box?.color ?? '#ffffff';
  if (!fitLine(ctx, card.name ?? '', L.title, { font: TITLE_FONT, color: ink(L.title) })) warnings.push('The name is too long for the title bar.');
  fitLine(ctx, card.id ?? '', L.code, { font: TITLE_FONT, color: ink(L.code) });
  if (card.comboMark) drawComboMark(ctx, card.id ?? '', L.code);
  const t = drawEffect(ctx, card.text ?? '', 'None', L.effect, tpl.icons, '', false);
  if (t.atMin) warnings.push('The text only fits at the smallest size; shorten it.');
  return warnings;
}

// Art u kutiji arta (cover), s izrezom {x, y, zoom}: točka slike (x, y) u sredini kutije, zoom na cover.
// S pravim slojevima art pokriva cijelu kutiju (okvir iznad ga reže, kao u Card Engineu);
// uz privremeni okvir izrezan je na prozor (zaobljeni pravokutnik), da ne viri ispod prozirnih dijelova.
export function drawArt(ctx, art, crop, L, full = false) {
  const [wx, wy, ww, wh, wr] = full ? [...L.artBox, 0] : L.artWindow;
  ctx.save();
  roundRect(ctx, wx, wy, ww, wh, wr);
  ctx.clip();
  if (!art) {
    ctx.fillStyle = '#1b1b1f';
    ctx.fillRect(wx, wy, ww, wh);
    ctx.fillStyle = '#55555c';
    ctx.font = `bold 80px ${TITLE_FONT}`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('NO ART', wx + ww / 2, wy + wh / 2);
    ctx.restore();
    return;
  }
  // A zoomed-out picture leaves no hole in the card.
  ctx.fillStyle = '#101014';
  ctx.fillRect(wx, wy, ww, wh);
  const [bx, by, bw, bh] = L.artBox;
  const c = { x: 0.5, y: 0.5, zoom: 1, ...(crop ?? {}) };
  const s = Math.max(bw / art.width, bh / art.height) * Math.max(c.zoom, 0.05);
  const dw = art.width * s;
  const dh = art.height * s;
  ctx.drawImage(art, bx + bw / 2 - c.x * dw, by + bh / 2 - c.y * dh, dw, dh);
  ctx.restore();
}

// Bijeli sloj obojen bojom karte (kao Card Engine: množenje), na zasebnom platnu.
const tintCache = new Map();
export function tinted(img, color) {
  if (!color) return img;
  const key = img.src + color;
  if (tintCache.has(key)) return tintCache.get(key);
  const c = document.createElement('canvas');
  c.width = img.naturalWidth;
  c.height = img.naturalHeight;
  const x = c.getContext('2d');
  x.drawImage(img, 0, 0);
  x.globalCompositeOperation = 'multiply';
  x.fillStyle = color;
  x.fillRect(0, 0, c.width, c.height);
  x.globalCompositeOperation = 'destination-in';
  x.drawImage(img, 0, 0);
  tintCache.set(key, c);
  return c;
}

function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
}

// Jedan redak u kućici, smanjuje se dok ne stane; false kad ni najmanji ne stane.
export function fitLine(ctx, text, box, { font, color, bold = false }) {
  if (!box || !text) return true;
  const [x, y, w, h] = box.box;
  let size = box.size;
  const weight = bold || box.bold ? 'bold ' : '';
  ctx.font = `${weight}${size}px ${font}`;
  while (size > box.min && ctx.measureText(text).width > w) {
    size -= 2;
    ctx.font = `${weight}${size}px ${font}`;
  }
  ctx.fillStyle = color;
  ctx.textAlign = box.align ?? 'center';
  ctx.textBaseline = 'middle';
  const tx = ctx.textAlign === 'left' ? x : ctx.textAlign === 'right' ? x + w : x + w / 2;
  ctx.fillText(text, tx, y + h / 2 + size * 0.04);
  return ctx.measureText(text).width <= w;
}

// Retci "Yellow Bonus: +1 DMG." (samo broj na stat) izlaze iz teksta i idu u traku bonusa (type-face.js); ostali ostaju.
export function statBonusLines(text) {
  const chips = [];
  const rest = [];
  for (const raw of String(text ?? '').split('\n')) {
    const line = raw.trim();
    const b = line.match(BONUS_RE);
    const m = b && line.slice(b[0].length).match(/^([+-]\d+)\s*(Power|DMG|HP|Range|KB|Knockback)\.?$/i);
    if (m) chips.push({ stat: STAT_WORDS[m[2].toLowerCase()], value: Number(m[1]), colors: b.slice(1).filter(Boolean).map(w => w[0].toUpperCase() + w.slice(1).toLowerCase()) });
    else rest.push(raw);
  }
  // A phase line left with nothing under it ("Battle Phase:") still says when the card is played.
  return { rest: rest.join('\n'), chips };
}

// Bonusi statova (Action/Equipment: "+2000 Power"): ikona u boji stata i broj, na mjestima iz predloška.
export function drawBonus(ctx, bonus, L, icons) {
  for (const [k, slot] of Object.entries(L.bonus ?? {})) {
    const v = bonus[k];
    if (!v) continue;
    const icon = icons[`stat-${k}`];
    if (icon) {
      const [ix, iy, iw, ih] = slot.icon;
      // A little inside its box, as Card Engine draws it.
      const s = Math.min(iw / icon.width, ih / icon.height) * 0.72;
      ctx.drawImage(tinted(icon, STAT_TINTS[k]), ix + (iw - icon.width * s) / 2, iy + (ih - icon.height * s) / 2, icon.width * s, icon.height * s);
    }
    fitLine(ctx, `${v > 0 ? '+' : ''}${v}`, { box: slot.value, size: slot.size ?? 106, min: 40 }, { font: TITLE_FONT, color: '#ffffff' });
  }
}

// Tagovi: prvi bijel i podebljan, ostali prigušeni, odvojeni točkom; do dva reda, uz smanjivanje.
export function drawTags(ctx, tags, box) {
  if (!tags.length) return true;
  const [x, y, w, h] = box.box;
  const sep = '  ·  ';
  for (let size = box.size; size >= box.min; size -= 2) {
    const parts = tags.map((t, i) => ({ text: t, bold: i === 0, color: i === 0 ? '#ffffff' : 'rgba(255,255,255,0.62)' }));
    const lines = wrapRuns(ctx, parts, sep, w, size, TITLE_FONT);
    if (lines.length <= 2 && lines.length * size * 1.05 <= h + 8) {
      const lh = size * 1.05;
      let ly = y + h / 2 - (lines.length * lh) / 2 + lh / 2;
      for (const line of lines) {
        drawRunLine(ctx, line, x + w / 2, ly, size, TITLE_FONT);
        ly += lh;
      }
      return true;
    }
  }
  const parts = tags.map((t, i) => ({ text: t, bold: i === 0, color: i === 0 ? '#ffffff' : 'rgba(255,255,255,0.62)' }));
  drawRunLine(ctx, wrapRuns(ctx, parts, sep, Infinity, box.min, TITLE_FONT)[0], x + w / 2, y + h / 2, box.min, TITLE_FONT);
  return false;
}

// Tagovi kao "riječi" s razmakom-točkom; vraća retke (nizove dijelova).
function wrapRuns(ctx, parts, sep, maxW, size, font) {
  const lines = [[]];
  let lineW = 0;
  for (const p of parts) {
    ctx.font = `${p.bold ? 'bold ' : ''}${size}px ${font}`;
    const pw = ctx.measureText(p.text).width;
    ctx.font = `${size}px ${font}`;
    const sw = lines.at(-1).length ? ctx.measureText(sep).width : 0;
    if (lines.at(-1).length && lineW + sw + pw > maxW) {
      lines.push([]);
      lineW = 0;
    }
    if (lines.at(-1).length) {
      lines.at(-1).push({ text: sep, color: 'rgba(255,255,255,0.45)', w: ctx.measureText(sep).width });
      lineW += ctx.measureText(sep).width;
    }
    lines.at(-1).push({ ...p, w: pw });
    lineW += pw;
  }
  return lines;
}

function drawRunLine(ctx, line, cx, cy, size, font) {
  const total = line.reduce((s, p) => s + p.w, 0);
  let x = cx - total / 2;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  for (const p of line) {
    ctx.font = `${p.bold ? 'bold ' : ''}${size}px ${font}`;
    ctx.fillStyle = p.color;
    ctx.fillText(p.text, x, cy);
    x += p.w;
  }
}

// ---------- tekst efekta ----------

// Rastavi tekst: [Range], faza (+ Once Per Turn), uvjet na početku, zatim tekst s ikonama i natuknicama.
// Karta može imati više efekata: svaki redak koji počinje fazom ili [Range] počinje novi efekt
// (s natuknicama ispod sebe). Tekst prije prvog takvog retka je prvi efekt (trajni, bez oznake).
export function parseEffects(text) {
  const blocks = [];
  let cur = [];
  for (const raw of (text ?? '').split('\n')) {
    const line = raw.trim();
    if (!line) continue;
    if ((RANGE_RE.test(line) || PHASE_RE.test(line) || BONUS_RE.test(line) || TAG_BONUS_RE.test(line)) && cur.length) { blocks.push(cur.join('\n')); cur = []; }
    cur.push(line);
  }
  if (cur.length) blocks.push(cur.join('\n'));
  return blocks.map(parseEffect);
}

export function parseEffect(text) {
  let t = (text ?? '').trim();
  const out = { range: false, phase: null, once: false, cond: null, bonus: null, bonusTag: null, lines: [] };
  const tb = t.match(TAG_BONUS_RE);
  if (tb) {
    out.bonusTag = tb[1].trim();
    t = t.slice(tb[0].length);
  }
  const b = t.match(BONUS_RE);
  if (b) {
    const cap = w => w[0].toUpperCase() + w.slice(1).toLowerCase();
    out.bonus = b.slice(1).filter(Boolean).map(cap);
    t = t.slice(b[0].length);
  }
  if (RANGE_RE.test(t)) { out.range = true; t = t.replace(RANGE_RE, ''); }
  const m = t.match(PHASE_RE);
  if (m) {
    out.phase = m[1].replace(/ Phase$/i, '').toUpperCase() + ' PHASE';
    out.once = !!m[2];
    t = t.slice(m[0].length);
  }
  const c = t.match(COND_RE);
  if (c) { out.cond = c[1]; t = t.slice(c[0].length); }
  // A bullet is "•" or "- " at the start; "-1 KB" is a negative number, not a bullet (2026-11-03).
  const BULLET = /^(?:•\s*|-\s+(?!\d))/;
  out.lines = t.split('\n').map(s => s.trim()).filter(Boolean).map(s => ({ bullet: BULLET.test(s), text: s.replace(BULLET, '') }));
  return out;
}

// Efekti jedan ispod drugog: svaki ima svoj red oznaka (faza i Once per turn jedna oznaka u dva dijela, RANGE)
// i svoj tekst. Font se smanjuje od najvećeg do najmanjeg dok sve ne stane; cijeli blok je okomito centriran.
// passive: the card type keeps its effects in play (Hero, Evolution, Equipment, Assist), so an effect without a phase
// gets a PASSIVE chip, like a phase chip (Marko 2026-11-05).
export function drawEffect(ctx, text, color, box, icons, heading = '', passive = false) {
  const blocks = parseEffects(text);
  const [x, y, w, h] = box.box;
  const chipFull = box.chip ?? 64;
  const toParas = e => {
    const paras = [];
    // Uvjet ("If …,") je podebljan, ali kroz ista pravila kao ostatak: tag je pločica, stat ikona (Mihawk, 2026-11-05).
    if (e.cond) paras.push({ bullet: false, runs: richRuns(e.cond).map(r => (r.icon || r.tag ? r : { ...r, bold: true })) });
    for (const l of e.lines) paras.push({ bullet: l.bullet, runs: /^Terrain:/i.test(l.text) ? [{ text: l.text, bold: true }] : richRuns(l.text) });
    return paras;
  };
  const groups = blocks.map(e => {
    const chips = [];
    if (e.bonus) chips.push({ kind: 'bonus', text: `${e.bonus.join(' / ').toUpperCase()} BONUS`, colors: e.bonus });
    if (e.bonusTag) chips.push({ kind: 'bonus', text: `${e.bonusTag.toUpperCase()} BONUS`, colors: [] });
    if (e.phase) chips.push({ kind: 'phase', text: e.phase, once: e.once });
    else if (passive && !e.bonus && !e.bonusTag && e.lines.some(l => !/^Terrain:/i.test(l.text))) chips.push({ kind: 'phase', text: 'PASSIVE', once: e.once });
    // Nema oznake RANGE (pravilo B, Marko 2026-11-05): range se piše u tekstu uz metu ("in [RNG]"),
    // oznake na vrhu su samo za vrijeme. Stari "[Range] " na početku retka se i dalje čita, ali se ne crta.
    return { chips, paras: toParas(e) };
  });
  // Naziv sposobnosti heroja: podebljan i podvučen, iznad svih efekata.
  const head = heading ? [{ bullet: false, runs: [{ text: heading, bold: true, underline: true }] }] : [];
  const layout = size => {
    const chipH = Math.min(chipFull, Math.round(size * 1.05));
    const gap = Math.round(size * 0.22);
    const between = Math.round(size * 0.45);
    const top = head.length ? layoutParas(ctx, head, w - 56, size, icons) : null;
    let total = top ? top.height + between : 0;
    const laid = groups.map((g, i) => {
      const t = g.paras.length ? layoutParas(ctx, g.paras, w - 56, size, icons) : { lines: [], height: 0 };
      const hgt = (g.chips.length ? chipH + (t.height ? gap : 0) : 0) + t.height;
      total += hgt + (i ? between : 0);
      return { ...g, t, hgt };
    });
    return { top, laid, total, chipH, gap, between };
  };
  let size = box.size;
  let L = layout(size);
  for (; size > box.min && L.total > h - 16; size -= 2) L = layout(size);
  const atMin = L.total > h - 16;
  let cy = y + (h - L.total) / 2;
  const ink = box.color ?? '#ffffff';
  const drawLines = lines => {
    for (const line of lines) {
      drawRich(ctx, line, x + w / 2, cy + line.h / 2, size, icons, ink);
      cy += line.h;
    }
  };
  if (L.top) { drawLines(L.top.lines); cy += L.between; }
  L.laid.forEach((g, i) => {
    if (i) cy += L.between;
    if (g.chips.length) {
      drawChips(ctx, g.chips, x + w / 2, cy, L.chipH, color, icons);
      cy += L.chipH + (g.t.height ? L.gap : 0);
    }
    drawLines(g.t.lines);
  });
  return { atMin };
}

// "{Sword}" je tag (crta se kao pločica), "3 HP" i [PWR]… ikone statova; ostalo običan tekst.
export function richRuns(s) {
  if (!TERM_NAMES.length) return richRunsPlain(s);
  const out = [];
  for (const part of splitTerms(s, TERM_NAMES)) {
    if (part.term) out.push({ text: part.text, bold: true, term: true });
    else out.push(...richRunsPlain(part.text));
  }
  return out;
}

function richRunsPlain(s) {
  const runs = [];
  let last = 0;
  for (const m of s.matchAll(ICON_RE)) {
    if (m.index > last) runs.push({ text: s.slice(last, m.index) });
    if (m[1]) runs.push({ icon: m[1].toLowerCase() });
    else if (m[3] || m[4]) runs.push({ icon: WORD_ICON[m[3] || m[4]] });
    else runs.push({ text: m[2], bold: true, tag: true });
    last = m.index + m[0].length;
  }
  if (last < s.length) runs.push({ text: s.slice(last) });
  return runs;
}

// Prelamanje po riječima uz ikone (ikona ostaje u retku sa svojim brojem: "3[DMG]" je jedna riječ).
function layoutParas(ctx, paras, maxW, size, icons) {
  const lines = [];
  const lh = size * 1.18;
  for (const p of paras) {
    const words = [];
    for (const r of p.runs) {
      if (r.icon) {
        const prev = words.at(-1);
        const iw = size * (r.icon === 'energy' ? 0.7 : 0.95);
        if (prev && !prev.space) prev.parts.push({ icon: r.icon, w: iw });
        else words.push({ parts: [{ icon: r.icon, w: iw }] });
        continue;
      }
      if (r.tag) {
        const st = tagLook(size);
        ctx.font = st.font;
        const prev = words.at(-1);
        const part = { text: r.text, tag: true, w: ctx.measureText(r.text).width + st.pad * 2 };
        if (prev && !prev.space) prev.parts.push(part);
        else words.push({ parts: [part] });
        continue;
      }
      const bits = r.text.split(/(\s+)/);
      for (const b of bits) {
        if (!b) continue;
        if (/^\s+$/.test(b)) { words.push({ space: true }); continue; }
        ctx.font = `${r.bold ? 'bold' : '500'} ${size}px ${TEXT_FONT}`;
        const prev = words.at(-1);
        const part = { text: b, bold: !!r.bold, underline: !!r.underline, term: !!r.term, w: ctx.measureText(b).width };
        if (prev && !prev.space) prev.parts.push(part);
        else words.push({ parts: [part] });
      }
    }
    ctx.font = `500 ${size}px ${TEXT_FONT}`;
    const spaceW = ctx.measureText(' ').width;
    const bulletW = p.bullet ? size * 0.9 : 0;
    let line = { parts: p.bullet ? [{ text: '•', bold: true, w: bulletW }] : [], w: bulletW, h: lh };
    let pendingSpace = false;
    for (const wd of words) {
      if (wd.space) { pendingSpace = line.parts.length > (p.bullet ? 1 : 0); continue; }
      const ww = wd.parts.reduce((s, q) => s + q.w, 0);
      const add = (pendingSpace ? spaceW : 0) + ww;
      if (line.parts.length > (p.bullet ? 1 : 0) && line.w + add > maxW) {
        lines.push(line);
        line = { parts: p.bullet ? [{ text: '', w: bulletW }] : [], w: bulletW, h: lh };
        pendingSpace = false;
      }
      // The space between two underlined words is underlined too, so an ability name has one line (2026-11-05).
      if (pendingSpace) { line.parts.push({ text: ' ', w: spaceW, underline: !!(line.parts.at(-1)?.underline && wd.parts[0]?.underline) }); line.w += spaceW; }
      line.parts.push(...wd.parts);
      line.w += ww;
      pendingSpace = false;
    }
    if (line.parts.length) lines.push(line);
  }
  return { lines, height: lines.reduce((s, l) => s + l.h, 0) };
}

// Energija u tekstu (Marko 2026-11-05): zlatni dijamant kao brojač energije u igri (EnergyDial, Palette.GOLD).
function drawEnergyGlyph(ctx, x, y, size) {
  const d = size * 0.56;
  ctx.save();
  ctx.beginPath();
  ctx.moveTo(x, y - d); ctx.lineTo(x + d * 0.62, y); ctx.lineTo(x, y + d); ctx.lineTo(x - d * 0.62, y);
  ctx.closePath();
  ctx.fillStyle = '#f4b62a';
  ctx.fill();
  ctx.lineJoin = 'round';
  ctx.lineWidth = Math.max(2, size * 0.08);
  ctx.strokeStyle = '#000000';
  ctx.stroke();
  ctx.restore();
}

// Tag u tekstu ({Sword}) je pločica kao tagovi na dnu karte (Marko 2026-11-05): tamni okvir, font pločice tagova.
function tagLook(size) {
  return { font: `bold ${Math.round(size * 0.9)}px ${TITLE_FONT}`, pad: size * 0.26, plate: true };
}

function drawRich(ctx, line, cx, cy, size, icons, ink = '#ffffff') {
  let x = cx - line.w / 2;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  for (const p of line.parts) {
    if (p.icon === 'energy') {
      drawEnergyGlyph(ctx, x + p.w / 2, cy, size * 0.9);
    } else if (p.icon) {
      const img = icons[`text-${p.icon}`];
      if (img) {
        const s = (size * 0.9) / Math.max(img.width, img.height);
        const put = (color, dx = 0, dy = 0) => ctx.drawImage(tinted(img, color), x + (p.w - img.width * s) / 2 + dx, cy - (img.height * s) / 2 + dy, img.width * s, img.height * s);
        // On a light box (Stage, black text) yellow and cyan fade into the paper: a thin dark edge (Marko 2026-12-16).
        if (/^#000/.test(ink)) for (let i = 0; i < 16; i++) put('#15120c', Math.cos(i * Math.PI / 8) * size * 0.05, Math.sin(i * Math.PI / 8) * size * 0.05);
        put(STAT_TINTS[p.icon]);
      }
    } else if (p.tag) {
      const st = tagLook(size);
      const hh = size * 0.98;
      ctx.save();
      ctx.beginPath();
      ctx.roundRect(x + size * 0.04, cy - hh / 2, p.w - size * 0.08, hh, size * 0.16);
      ctx.fillStyle = 'rgba(0,0,0,0.62)';
      ctx.fill();
      ctx.lineWidth = Math.max(1.5, size * 0.035);
      ctx.strokeStyle = 'rgba(255,255,255,0.45)';
      ctx.stroke();
      ctx.restore();
      ctx.font = st.font;
      ctx.fillStyle = '#ffffff';
      ctx.fillText(p.text, x + st.pad, cy + size * 0.04);
    } else {
      ctx.font = `${p.bold ? 'bold' : '500'} ${size}px ${TEXT_FONT}`;
      // A term is gold on the dark text box; on a light one (Stage) it stays the text colour, bold.
      ctx.fillStyle = p.term && /^(#[def]|white)/i.test(ink) ? TERM_INK : ink;
      ctx.fillText(p.text, x, cy + size * 0.03);
      if (p.underline) ctx.fillRect(x, cy + size * 0.42, p.w, Math.max(2, size * 0.06));
    }
    x += p.w;
  }
}

// Oznake: faza (puna boja karte, desno obrub s ONCE PER TURN) i RANGE (tamna, ikona u boji rangea).
function drawChips(ctx, chips, cx, top, h, color, icons) {
  const size = Math.round(h * 0.62);
  const pad = h * 0.42;
  ctx.font = `bold ${size}px ${TITLE_FONT}`;
  const widths = chips.map(c => {
    if (c.kind === 'phase') {
      const a = ctx.measureText(c.text).width + pad * 2;
      const b = c.once ? ctx.measureText('ONCE PER TURN').width + pad * 2 : 0;
      return { a, b, w: a + b };
    }
    if (c.kind === 'bonus') {
      const dot = h * 0.4;
      // A tag bonus has no colour dots: only its text (2026-11-21).
      const dots = c.colors.length ? c.colors.length * dot + (c.colors.length - 1) * dot * 0.3 + 12 : 0;
      return { w: ctx.measureText(c.text).width + pad * 2 + dots, dot, dots };
    }
    const iw = h * 0.7;
    return { w: ctx.measureText(c.text).width + pad * 2 + iw + 10, iw };
  });
  const gap = 20;
  const total = widths.reduce((s, x) => s + x.w, 0) + gap * (chips.length - 1);
  let x = cx - total / 2;
  ctx.textBaseline = 'middle';
  ctx.textAlign = 'center';
  chips.forEach((c, i) => {
    const m = widths[i];
    if (c.kind === 'phase') {
      const own = PHASE_COLORS[c.text.split(' ')[0]];
      ctx.fillStyle = own ?? CARD_TINTS[color];
      roundRect(ctx, x, top, m.a + (m.b ? 12 : 0), h, m.b ? [12, 0, 0, 12] : 12);
      ctx.fill();
      ctx.fillStyle = own ? (darkInk(own) ? '#000000' : '#ffffff') : LIGHT.has(color) ? '#000000' : '#ffffff';
      ctx.fillText(c.text, x + m.a / 2, top + h / 2 + 1);
      if (m.b) {
        ctx.strokeStyle = own ?? CARD_TINTS[color];
        ctx.lineWidth = 4;
        roundRect(ctx, x + m.a, top + 2, m.b - 2, h - 4, [0, 12, 12, 0]);
        ctx.fillStyle = 'rgba(0,0,0,0.55)';
        ctx.fill();
        ctx.stroke();
        ctx.fillStyle = '#ffffff';
        ctx.fillText('ONCE PER TURN', x + m.a + m.b / 2, top + h / 2 + 1);
      }
    } else if (c.kind === 'bonus') {
      // Tamna oznaka s bijelim rubom, točkice u bojama bonusa, pa tekst.
      roundRect(ctx, x, top, m.w, h, 12);
      ctx.fillStyle = 'rgba(0,0,0,0.7)';
      ctx.fill();
      ctx.strokeStyle = '#ffffff';
      ctx.lineWidth = 4;
      ctx.stroke();
      c.colors.forEach((col, k) => {
        const dx = x + pad * 0.7 + m.dot / 2 + k * m.dot * 1.3;
        ctx.beginPath();
        ctx.arc(dx, top + h / 2, m.dot / 2, 0, Math.PI * 2);
        ctx.fillStyle = BONUS_DOT[col] ?? '#ffffff';
        ctx.fill();
        ctx.lineWidth = 3;
        ctx.strokeStyle = '#ffffff';
        ctx.stroke();
      });
      ctx.fillStyle = '#ffffff';
      const lead = m.dots ? pad * 0.7 + m.dots : 0;
      ctx.fillText(c.text, x + lead + (m.w - lead) / 2, top + h / 2 + 1);
    } else {
      ctx.fillStyle = 'rgba(0,0,0,0.78)';
      roundRect(ctx, x, top, m.w, h, 12);
      ctx.fill();
      const img = icons['text-rng'];
      if (img) {
        const s = m.iw / Math.max(img.width, img.height);
        ctx.drawImage(tinted(img, STAT_TINTS.rng), x + pad * 0.7, top + (h - img.height * s) / 2, img.width * s, img.height * s);
      }
      ctx.fillStyle = '#ffffff';
      ctx.fillText(c.text, x + pad * 0.7 + m.iw + 10 + (m.w - pad * 0.7 - m.iw - 10) / 2, top + h / 2 + 1);
    }
    x += m.w + gap;
  });
}


// Core: gotova slika (hexagon na prozirnom), cijela u karti.
// Core: uploadana slika (coreImage 'upload'), ili heksagon s bonusom ("+2000" i ikona stata), kao u Card Engineu.
// Bez izbora: uploadana ako je ima.
export const coreMode = card => card.coreImage ?? (card.art ? 'upload' : 'effect');

function renderImage(canvas, card, tpl, art) {
  const L = tpl.layout;
  const [W, H] = L.size;
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext('2d');
  ctx.clearRect(0, 0, W, H);
  if (coreMode(card) === 'upload') {
    if (!art) return ['No image yet.'];
    const s = Math.min(W / art.width, H / art.height);
    ctx.drawImage(art, (W - art.width * s) / 2, (H - art.height * s) / 2, art.width * s, art.height * s);
    return [];
  }
  if (tpl.hexagon) ctx.drawImage(tpl.hexagon, 0, 0, W, H);
  const entries = Object.entries(card.bonus ?? {}).filter(([, v]) => v);
  if (!entries.length) return ['No effect yet: write the bonus, e.g. +2000[PWR].'];
  const [k, v] = entries[0];
  const [x, y, w, bh] = L.effect.box;
  const num = `${v > 0 ? '+' : ''}${v}`;
  const icon = tpl.icons[`text-${k}`];
  let size = L.effect.size;
  ctx.font = `bold ${size}px ${TITLE_FONT}`;
  while (size > L.effect.min && ctx.measureText(num).width + size * 1.05 > w) ctx.font = `bold ${(size -= 4)}px ${TITLE_FONT}`;
  const tw = ctx.measureText(num).width;
  const iw = size * 0.85;
  const left = x + (w - tw - iw - size * 0.08) / 2;
  ctx.fillStyle = '#ffffff';
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillText(num, left, y + bh / 2 + size * 0.04);
  if (icon) {
    const s = iw / Math.max(icon.width, icon.height);
    ctx.drawImage(tinted(icon, STAT_TINTS[k]), left + tw + size * 0.08, y + bh / 2 - (icon.height * s) / 2, icon.width * s, icon.height * s);
  }
  return entries.length > 1 ? ['A Core shows one bonus; only the first is drawn.'] : [];
}

// ---------- heroji i evolucije (položene karte) ----------

// Slovo okvira po boji karte (Card Engine: Hero_templates_hero_frame_<X>).
export const FRAME_LETTER = { Cyan: 'C', Yellow: 'Y', Purple: 'M', Red: 'R', Blue: 'B', Green: 'G' };
const ROMAN = ['', 'I', 'II', 'III', 'IV', 'V'];

// A temporary evolution (GDD 10, 2026-11-15): the card says how long it lasts, written from its tempTurns
// (the turn it is played in counted). The game reads the field, not this line.
export function tempEvolutionLine(n) {
  const t = Number(n) || 0;
  if (t <= 0) return '';
  if (t === 1) return 'Temporary: lasts until the end of this turn.';
  if (t === 2) return 'Temporary: lasts until the end of the next turn.';
  return `Temporary: lasts ${t} turns, this one counted.`;
}

// Heroj ili evolucija: boja pozadine i art u prozoru, okvir u boji heroja, pločica s amblemom, oznakom
// (HERO, ili EVOLUTION i razina) i nazivom, statsi u kućicama, naziv sposobnosti i tekst, RNG/KB,
// tagovi, kod. Evolucija ima i cost u pločici.
// ---------- combo ----------

// Ikona Combo (Marko 2026-11-07, iskra 3): velika iskra i mala gore desno, zlatno, lijevo od koda karte.
// Karta koja je sastojak nekog comboa dobiva card.comboMark (js/combo.js, decorate).
export const COMBO_GOLD = '#f4b62a';
function sparkle(ctx, cx, cy, r) {
  const k = r * 0.18;
  ctx.beginPath();
  ctx.moveTo(cx, cy - r);
  ctx.quadraticCurveTo(cx + k, cy - k, cx + r, cy);
  ctx.quadraticCurveTo(cx + k, cy + k, cx, cy + r);
  ctx.quadraticCurveTo(cx - k, cy + k, cx - r, cy);
  ctx.quadraticCurveTo(cx - k, cy - k, cx, cy - r);
  ctx.closePath();
  ctx.fill();
}
export function drawComboSpark(ctx, cx, cy, s, color = COMBO_GOLD) {
  ctx.save();
  ctx.fillStyle = color;
  sparkle(ctx, cx - s * 0.08, cy + s * 0.06, s * 0.42);
  sparkle(ctx, cx + s * 0.32, cy - s * 0.3, s * 0.18);
  ctx.restore();
}
// Iskra odmah lijevo od teksta koda (kod je centriran u kućici; ista veličina kao fitLine).
export function drawComboMark(ctx, code, box) {
  if (!box || !code) return;
  const [x, y, w, h] = box.box;
  let size = box.size;
  ctx.font = `${size}px ${TITLE_FONT}`;
  while (size > box.min && ctx.measureText(code).width > w) { size -= 2; ctx.font = `${size}px ${TITLE_FONT}`; }
  const tw = ctx.measureText(code).width;
  const align = box.align ?? 'center';
  const left = align === 'left' ? x : align === 'right' ? x + w - tw : x + w / 2 - tw / 2;
  const s = size * 0.95;
  drawComboSpark(ctx, left - size * 0.24 - s / 2, y + h / 2, s);
}

const COMBO_RIM = { ...TINTS, Blue: '#2f6bff', None: '#c4cad1' };
function comboGradient(ctx, colors, x0, y0, x1, y1) {
  const [a, b] = [colors[0], colors[1] ?? colors[0]].map(c => COMBO_RIM[c] ?? COMBO_RIM.None);
  const g = ctx.createLinearGradient(x0, y0, x1, y1);
  g.addColorStop(0, a);
  g.addColorStop(0.46, a);
  g.addColorStop(0.54, b);
  g.addColorStop(1, b);
  return g;
}

// Black or white letters, whichever reads better on the worse of two colours; white when it is close.
export function inkOn(a, b) {
  const light = hex => {
    const [r, g, bl] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255).map(v => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
    return 0.2126 * r + 0.7152 * g + 0.0722 * bl;
  };
  const both = [light(a), light(b)];
  const white = Math.min(...both.map(l => 1.05 / (l + 0.05)));
  const black = Math.min(...both.map(l => (l + 0.05) / 0.053));
  return black > white * 1.25 ? '#0d0b0e' : '#ffffff';
}

// The cost of an Evolution and a Combo (Marko 2026-12-16): the shape of Energy, small and dark, edged in the card's own look.
function drawCostDiamond(ctx, text, { x, y, r, edge, line, size, nudge = 0 }, rim) {
  ctx.save();
  ctx.lineJoin = 'round';
  ctx.beginPath();
  ctx.moveTo(x, y - r);
  ctx.lineTo(x + r, y);
  ctx.lineTo(x, y + r);
  ctx.lineTo(x - r, y);
  ctx.closePath();
  ctx.lineWidth = edge;
  ctx.strokeStyle = '#000000';
  ctx.stroke();
  ctx.fillStyle = '#0d0b0e';
  ctx.fill();
  ctx.lineWidth = line;
  ctx.strokeStyle = rim;
  ctx.stroke();
  ctx.font = `bold ${size}px ${TITLE_FONT}`;
  ctx.fillStyle = '#ffffff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, x + nudge, y + size * 0.05);
  ctx.restore();
}

// The Evolution frame has a black circle for the cost drawn into it: its place is filled with the plate around it, row
// by row from the colour at its left to the one at its right.
function clearCostCircle(ctx) {
  const [x0, y0, w, h] = [1846, 88, 145, 146];
  const part = ctx.getImageData(x0, y0, w, h);
  const d = part.data;
  for (let y = 0; y < h; y++) {
    const left = y * w * 4;
    const right = left + (w - 1) * 4;
    for (let x = 1; x < w - 1; x++) {
      const t = x / (w - 1);
      for (let c = 0; c < 3; c++) d[left + x * 4 + c] = d[left + c] * (1 - t) + d[right + c] * t;
    }
  }
  ctx.putImageData(part, x0, y0);
}

// Oznaka Team comba: tamna pločica s bijelim rubom i dvije figure (glava i ramena) u bojama dviju karata.
function drawTeamMark(ctx, x, y, h, cols) {
  const w = Math.round(h * 1.75);
  roundRect(ctx, x, y, w, h, Math.round(h * 0.18));
  ctx.fillStyle = 'rgba(8,8,10,.86)';
  ctx.fill();
  ctx.lineWidth = Math.max(3, Math.round(h * 0.05));
  ctx.strokeStyle = 'rgba(255,255,255,.9)';
  ctx.stroke();
  const light = c => (!c || c === COMBO_RIM.None ? '#ffffff' : c);
  for (let i = 0; i < 2; i++) {
    const cx = x + w / 2 + (i - 0.5) * h * 0.72;
    const cy = y + h / 2;
    ctx.fillStyle = light(cols[i] ?? cols[0]);
    ctx.beginPath();
    ctx.arc(cx, cy - h * 0.16, h * 0.15, 0, Math.PI * 2);
    ctx.fill();
    ctx.beginPath();
    ctx.arc(cx, cy + h * 0.34, h * 0.27, Math.PI, 0);
    ctx.closePath();
    ctx.fill();
  }
}

// Combo karta (varijanta D): art preko cijele karte, tamni prijelaz gore (ime) i dolje (tekst), rub u bojama
// heroja sastojaka, +X za dodatnu energiju, oznaka COMBO iznad teksta, sastojci dolje desno, kod dolje lijevo.
function renderCombo(canvas, card, tpl, art) {
  const L = tpl.layout;
  const [W, H] = L.size;
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext('2d');
  const warnings = [];
  ctx.clearRect(0, 0, W, H);
  const colors = card.comboColors?.length ? card.comboColors : ['None'];
  const R = L.radius ?? 60;
  const rim = L.rim ?? 22;
  // Art, prijelazi i sve ostalo režu se po VANJSKOM rubu ruba (uvučen 3 px, radijus R); rub se crta zadnji,
  // pa art nigdje ne viri ispod njega (Marko 2026-11-07: u kutovima je virio).
  const inset = 3;
  ctx.save();
  roundRect(ctx, inset, inset, W - inset * 2, H - inset * 2, R);
  ctx.clip();
  ctx.fillStyle = '#101014';
  ctx.fillRect(0, 0, W, H);
  if (art) {
    const [bx, by, bw, bh] = L.artBox;
    const c = { x: 0.5, y: 0.5, zoom: 1, ...(card.artCrop ?? {}) };
    // The picture is the whole card, so it always covers it: no zoom below 1 and no edge pulled inside.
    const sc = Math.max(bw / art.width, bh / art.height) * Math.max(c.zoom, 1);
    const hx = bw / 2 / (art.width * sc);
    const hy = bh / 2 / (art.height * sc);
    c.x = Math.min(1 - hx, Math.max(hx, c.x));
    c.y = Math.min(1 - hy, Math.max(hy, c.y));
    ctx.drawImage(art, bx + bw / 2 - c.x * art.width * sc, by + bh / 2 - c.y * art.height * sc, art.width * sc, art.height * sc);
  } else warnings.push('No art yet.');
  // A text that would get small has a taller box, and the dark field behind it starts higher (Marko 2026-12-16).
  const textColor = colors[0] === 'None' ? 'Purple' : colors[0];
  const probe = document.createElement('canvas').getContext('2d');
  const tall = drawEffect(probe, card.text ?? '', textColor, { ...L.effect, min: 60 }, tpl.icons).atMin;
  const up = tall ? 0.1 : 0;
  let gr = ctx.createLinearGradient(0, 0, 0, H * 0.2);
  gr.addColorStop(0, 'rgba(0,0,0,.72)');
  gr.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = gr;
  ctx.fillRect(0, 0, W, H * 0.2);
  gr = ctx.createLinearGradient(0, H * (0.55 - up), 0, H * (0.75 - up));
  gr.addColorStop(0, 'rgba(0,0,0,0)');
  gr.addColorStop(1, 'rgba(0,0,0,.84)');
  ctx.fillStyle = gr;
  ctx.fillRect(0, H * (0.55 - up), W, H * 0.2);
  ctx.fillStyle = 'rgba(0,0,0,.84)';
  ctx.fillRect(0, H * (0.75 - up), W, H * (0.25 + up));
  ctx.restore();
  // Rub u bojama sastojaka, lijevo → desno.
  roundRect(ctx, inset + rim / 2, inset + rim / 2, W - inset * 2 - rim, H - inset * 2 - rim, R - rim / 2);
  ctx.lineWidth = rim;
  ctx.strokeStyle = comboGradient(ctx, colors, 0, 0, W, 0);
  ctx.stroke();
  // Ime, sa sjenom da se čita preko arta.
  ctx.save();
  ctx.shadowColor = 'rgba(0,0,0,.85)';
  ctx.shadowBlur = 18;
  if (!fitLine(ctx, card.name ?? '', L.title, { font: TITLE_FONT, color: '#ffffff', bold: true })) warnings.push('The name is too long for the title.');
  ctx.restore();
  // +X: the extra Energy, in a small dark diamond edged in the same colours.
  if (L.cost) {
    const [bx, by, bw, bh] = L.cost.box;
    const [x, y, r] = [bx + bw / 2 + 8, by + bh / 2, 78];
    // A table combo is paid for on its own, so its number has no plus.
    drawCostDiamond(ctx, `${card.comboKind === 'table' ? '' : '+'}${card.extraCost ?? 0}`, { x, y, r, edge: 16, line: 9, size: 74, nudge: -3 }, comboGradient(ctx, colors, x - r, y - r, x + r, y + r));
  }
  // Oznaka COMBO kao u Card Studiju (Marko 2026-11-07): gladak prijelaz boja sastojaka, podebljana slova, crna ili bijela
  // prema boji (Marko 2026-12-16).
  if (L.tag) {
    const table = card.comboKind === 'table';
    const [tx, ty, , th] = L.tag.box;
    const tw = Math.round(L.tag.box[2] * (table ? 1.75 : 1));
    roundRect(ctx, tx, ty, tw, th, Math.round(th * 0.18));
    const [ca, cb] = [colors[0], colors[1] ?? colors[0]].map(c => COMBO_RIM[c] ?? COMBO_RIM.None);
    const g = ctx.createLinearGradient(tx, ty, tx + tw, ty);
    g.addColorStop(0, ca);
    g.addColorStop(1, cb);
    ctx.fillStyle = g;
    ctx.fill();
    ctx.save();
    ctx.letterSpacing = `${Math.round(th * 0.04)}px`;
    fitLine(ctx, table ? 'TABLE COMBO' : 'COMBO', { box: [tx, ty, tw, th], size: L.tag.size ?? 48, min: 24 }, { font: TEXT_FONT, color: inkOn(ca, cb), bold: true });
    ctx.restore();
    // Team (Marko 2026-11-22, mockup B4): beside COMBO a dark pill with two figures in the colours of the two cards (a
    // colourless card gives a white one). A solo combo, one hero playing both cards, has no mark.
    if (card.comboKind === 'team') drawTeamMark(ctx, tx + tw + Math.round(th * 0.18), ty, th, [ca, cb]);
  }
  const t = drawEffect(ctx, card.text ?? '', textColor, tall ? { ...L.effect, box: [70, 870, 1960, 474] } : L.effect, tpl.icons);
  if (t.atMin) warnings.push('The text only fits at the smallest size; shorten it.');
  const names = card.ingredientNames?.length ? card.ingredientNames : (card.ingredients ?? []);
  if (names.length) fitLine(ctx, names.join('  +  '), L.ingredients, { font: TITLE_FONT, color: '#ffffff', bold: true });
  else warnings.push('Pick the cards that make the combo.');
  fitLine(ctx, card.id ?? '', L.code, { font: TITLE_FONT, color: '#ffffff', bold: true });
  return warnings;
}

// The hero's weight above the bottom line, left (Marko 2026-12-20, mockup N): "WT" and four dots in the frame's metal,
// the filled ones are the weight. An Evolution shows it only when it sets one (else the hero keeps its own), its last dot
// green. Null when the card has no weight written.
export function weightMark(card) {
  const wt = Math.round(Number(card?.wt));
  if (card?.wt == null || card.wt === '' || !Number.isFinite(wt) || wt < 1) return null;
  return { wt, filled: Math.min(wt, 4), dots: 4, changes: card.type === 'Evolution' };
}

function drawWeight(ctx, { filled, dots, changes }, evo, L) {
  const metal = evo ? '#cfd4dc' : '#d9b45a';
  const [x0, y, label, r, gap] = L.weight ?? [996, 1180, 50, 20, 52];
  const lw = label * 1.5;
  ctx.save();
  ctx.letterSpacing = '2px';
  fitLine(ctx, 'WT', { box: [x0, y - label * 0.62, lw, label * 1.24], size: label, min: 16, align: 'left' }, { font: TITLE_FONT, color: metal, bold: true });
  ctx.restore();
  ctx.save();
  for (let i = 0; i < dots; i++) {
    ctx.beginPath();
    ctx.arc(x0 + lw + 14 + r + i * gap, y, r, 0, Math.PI * 2);
    if (i < filled) {
      ctx.fillStyle = changes && i === filled - 1 ? '#3ddc6e' : metal;
      ctx.fill();
    } else {
      ctx.lineWidth = Math.max(3, r * 0.18);
      ctx.strokeStyle = metal;
      ctx.globalAlpha = 0.7;
      ctx.stroke();
      ctx.globalAlpha = 1;
    }
  }
  ctx.restore();
}

function renderHero(canvas, card, tpl, art, emblem) {
  const L = tpl.layout;
  const [W, H] = L.size;
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext('2d');
  const warnings = [];
  ctx.clearRect(0, 0, W, H);
  const color = FRAME_LETTER[card.color] ? card.color : 'Purple';
  const evo = L.name === 'evolution';
  const [wx, wy, ww, wh, wr] = L.artWindow;
  ctx.save();
  roundRect(ctx, wx, wy, ww, wh, wr);
  ctx.clip();
  // Behind the art: always the frame's own colour for the card's colour (Marko 2026-11-16: no background field).
  ctx.fillStyle = L.bg[color];
  ctx.fillRect(wx, wy, ww, wh);
  if (art) {
    const [bx, by, bw, bh] = L.artBox;
    const c = { x: 0.5, y: 0.5, zoom: 1, ...(card.artCrop ?? {}) };
    const s = Math.max(bw / art.width, bh / art.height) * Math.max(c.zoom, 0.05);
    ctx.drawImage(art, bx + bw / 2 - c.x * art.width * s, by + bh / 2 - c.y * art.height * s, art.width * s, art.height * s);
  } else warnings.push('No art yet.');
  ctx.restore();
  const frame = tpl.frames?.[FRAME_LETTER[color]];
  if (frame) ctx.drawImage(frame, 0, 0, W, H);
  if (emblem) {
    const [ex, ey, ew, eh] = L.emblem;
    const s = Math.min(ew / emblem.width, eh / emblem.height);
    ctx.drawImage(emblem, ex + (ew - emblem.width * s) / 2, ey + (eh - emblem.height * s) / 2, emblem.width * s, emblem.height * s);
  }
  const plate = L.plateColor;
  const plateText = plate;
  ctx.save();
  ctx.letterSpacing = `${L.label.spacing ?? 0}px`;
  // Gore između strelica: HERO, ili EVOLUTION i razina rimskim brojem (kao Card Engine). Privremena evolucija
  // (2026-11-15) ide na bilo koju razinu: piše samo EVOLUTION, a strelice okvira postanu pješčani satovi (Marko).
  const temp = evo && Number(card.tempTurns) > 0;
  if (temp) {
    fitLine(ctx, 'EVOLUTION', L.label, { font: TITLE_FONT, color: plateText, bold: true });
    ctx.restore();
    ctx.save();
    // The frame's two arrows (where they sit in the 2100 × 1500 frame): covered with the plate just left of each,
    // then an hourglass in the plate's ink.
    // Left the hourglass, right how many turns it lasts (Marko 2026-11-16).
    const marks = L.labelMarks ?? [[1272, 100], [1733, 100]];
    for (const [cx, cy] of marks) {
      const half = 22;
      // The sheen runs diagonally: the patch comes from down-left along it, clear of the arrow, a little taller than it.
      ctx.drawImage(ctx.canvas, cx - half - 50, cy - 28 + 50, 2 * half, 50, cx - half, cy - 28, 2 * half, 50);
    }
    // Left an hourglass (it is temporary); right "2⧗": how many turns, the number before a smaller hourglass
    // (Marko 2026-11-16, mockup G2).
    const glass = (cx, cy, icon) => {
      ctx.save();
      ctx.translate(cx - icon / 2, cy - icon / 2);
      ctx.scale(icon / 24, icon / 24);
      ctx.strokeStyle = plateText;
      ctx.lineWidth = 2.6;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.stroke(new Path2D(HOURGLASS));
      ctx.stroke(new Path2D('M9.5 18.5h5'));
      ctx.restore();
    };
    glass(marks[0][0], marks[0][1], 38);
    const [rx, ry] = marks[1];
    fitLine(ctx, String(Number(card.tempTurns)), { box: [rx - 64, ry - 24, 54, 48], size: 40, min: 28, align: 'right' }, { font: TITLE_FONT, color: plateText, bold: true });
    glass(rx + 12, ry, 34);
  } else fitLine(ctx, evo ? `EVOLUTION ${ROMAN[card.evo ?? 1] ?? card.evo}` : 'HERO', L.label, { font: TITLE_FONT, color: plateText, bold: true });
  ctx.restore();
  // Naslov je puno ime karte ("Luffy, Gear Second").
  if (!fitLine(ctx, card.name ?? '', L.title, { font: TITLE_FONT, color: plateText, bold: true })) warnings.push('The name is too long for the plate.');
  if (evo && card.cost != null) {
    clearCostCircle(ctx);
    const silver = ctx.createLinearGradient(1852, 90, 1992, 230);
    silver.addColorStop(0, '#ffffff');
    silver.addColorStop(0.5, '#9aa2ad');
    silver.addColorStop(1, '#e6e9ee');
    drawCostDiamond(ctx, String(card.cost), { x: 1922, y: 160, r: 70, edge: 14, line: 7, size: 80 }, silver);
  }
  const tints = { ...STAT_TINTS, ...(L.statTints ?? {}) };
  for (const [k, slot] of Object.entries(L.stats)) {
    const v = card.stats?.[k];
    if (v == null) continue;
    const icon = tpl.icons[`stat-${k}`];
    if (icon) {
      const [ix, iy, iw, ih] = slot.icon;
      const s = Math.min(iw / icon.width, ih / icon.height) * 0.8;
      ctx.drawImage(tinted(icon, tints[k]), ix + (iw - icon.width * s) / 2, iy + (ih - icon.height * s) / 2, icon.width * s, icon.height * s);
    }
    fitLine(ctx, String(v), { box: slot.value, size: L.statSize ?? 84, min: 40 }, { font: TITLE_FONT, color: '#ffffff' });
  }
  const ability = card.ability ?? card.abilityNames?.[0] ?? '';
  // A temporary evolution's last line says how long it lasts (from the field, never typed).
  const body = temp ? [String(card.text ?? '').trim(), tempEvolutionLine(card.tempTurns)].filter(Boolean).join('\n') : card.text ?? '';
  const t = drawEffect(ctx, body, color, L.effect, tpl.icons, ability, PASSIVE_TYPES.includes(card.type));
  if (t.atMin) warnings.push('The text only fits at the smallest size; shorten it.');
  if (!drawTags(ctx, card.traits ?? [], L.tags)) warnings.push('The tags are too long for the tag box.');
  const weight = weightMark(card);
  if (weight) drawWeight(ctx, weight, evo, L);
  else if (!evo) warnings.push('No weight (WT) yet: the card shows none.');
  fitLine(ctx, card.id ?? '', L.code, { font: TITLE_FONT, color: plate, bold: true });
  return warnings;
}
