// The face of an Action, Equipment and Assist (Marko 2026-12-16): the frame, its colours, the picture and the tags are
// the old ones; new are Energy as a gold diamond top left, under it a flag whose shape and sign say the type, the type
// as a big word in the strip under the picture with the numbers on its right, and a band in the hero's colour for what
// a colour bonus gives.
import {
  CARD_W as W, CARD_H as H, BONUS_DOT, BONUS_RE, CARD_TINTS, HOURGLASS, PASSIVE_TYPES, STAT_TINTS, TITLE_FONT, TOKEN_INK, TOKEN_RULE, TOKEN_TINT,
  drawArt, drawBonus, drawComboMark, drawEffect, drawTags, fitLine, statBonusLines, tinted,
} from './render.js';

// Where things stand on the 1500 × 2100 card.
const TITLE = { box: [310, 64, 1060, 128], size: 106, min: 36 };
const STRIP = { left: 192, right: 1362, cy: 1207, size: 82, stat: 112 };
const TEXT = { x: 50, top: 1298, w: 1396, bottom: 1880 };
const ENERGY = { cx: 150, cy: 150, r: 142 };
const FLAG = { x0: 62, x1: 238, top: 150, end: 520 };
// The band is as wide as the picture's grey frame.
const BAND = { x: 88, w: 1322, foot: 1841, line: 8, inset: 9, pad: 24, text: 60, num: 1.27, fill: 0.2, rim: 0.74 };
// Boxes of the action layout.json that this face does not use: it has its own above. The text's font sizes are still the layout's.
export const OWN_BOXES = /^(title|cost|type|effect|bonus\.(pwr|dmg|hp))\b/;
// The frame's layers by place: the bar behind the name is cut and stretched to the right edge, the old Energy box is left out.
const NAME_BAR = 3;
const OLD_COST = 5;

// The card's colour as the flag, the type word and the band's edge use it: deeper than the frame's tint.
const RIM = { Purple: '#b800c4', Yellow: '#d0bf10', Red: '#d81410', Blue: '#2a3cf0', Green: '#12a532', Cyan: '#0fb3bd', None: '#9da3aa' };
const FILL = { Red: '#d8170d', Yellow: '#f0dc00', Cyan: '#00d5dc', Purple: '#8a2be2', Blue: '#2257e0', Green: '#00c437' };
const INK = { Cyan: '#000', Yellow: '#000', Green: '#000', Red: '#fff', Blue: '#fff', Purple: '#fff' };
const SUBTYPE_INK = '#f2b632';
// Range and Knockback keep their places at the bottom left, beside the tags; the rest stand in the strip.
const LOW = new Set(['rng', 'kb']);
const STAT_ORDER = ['hp', 'dmg', 'rng', 'kb', 'pwr'];

// Signs in a 24 × 24 box.
const SIGNS = {
  Action: { fill: 'M13.8 1.5 4.6 13.4h5.6L8.6 22.5 19.4 9.6h-6.2z' },
  Equipment: { fill: 'M1.5 6.5h5V5h16v3.2c-3.8.2-6.3 1.7-6.8 4.3 0 1.7 1 2.9 2.8 3.5V19h-11v-3c1.7-.6 2.6-1.6 2.6-3.2C5.5 12.7 2.2 10.7 1.5 6.5z' },
  Companion: {
    fill: 'M12 1.2a3.7 3.7 0 1 1 0 7.4 3.7 3.7 0 0 1 0-7.4zM5.8 18.3c0-5.8 2-8.7 6.2-8.7s6.2 2.9 6.2 8.7c-3.8 1.2-8.6 1.2-12.4 0z',
    stroke: 'M4.3 15.9C2.5 16.5 1.4 17.3 1.4 18.3c0 2.2 4.7 4 10.6 4s10.6-1.8 10.6-4c0-1-1.1-1.8-2.9-2.4', width: 1.8,
  },
};
const HEAD = [[0, -4.6], [4.1, -2.3], [4.1, 2.3], [0, 4.6], [-4.1, 2.3], [-4.1, -2.3]];
const SHOULDERS = [[-9, 5], [-9, 0.6], [-4.6, -3.6], [4.6, -3.6], [9, 0.6], [9, 5]];

// f < 1 darkens, f > 1 mixes in white.
function shade(hex, f) {
  const n = parseInt(hex.slice(1), 16);
  return `rgb(${[n >> 16, (n >> 8) & 255, n & 255].map(v => Math.round(f < 1 ? v * f : v + (255 - v) * (f - 1))).join()})`;
}

function poly(ctx, pts) {
  ctx.beginPath();
  pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
  ctx.closePath();
}

function measure(ctx, text, font, spacing = 0) {
  ctx.save();
  ctx.font = font;
  ctx.letterSpacing = `${spacing}px`;
  const w = ctx.measureText(text).width;
  ctx.restore();
  return w;
}

// Draws the face; returns the warnings for the editor.
export function renderTypeFace(ctx, card, tpl, art) {
  const L = tpl.layout;
  const warnings = [];
  // A new card without a colour yet is drawn purple.
  if (!CARD_TINTS[card.color]) card = { ...card, color: 'Purple' };
  const rim = card.token ? TOKEN_TINT : RIM[card.color];
  drawFrame(ctx, card, tpl, art);
  if (!art) warnings.push('No art yet.');

  const band = planBand(ctx, card, tpl);
  if (band) drawBand(ctx, band, card, tpl, rim);

  if (!fitLine(ctx, card.name ?? '', TITLE, { font: TITLE_FONT, color: '#ffffff' })) warnings.push('The name is too long for the title bar.');
  drawStrip(ctx, card, tpl, rim);
  drawBonus(ctx, Object.fromEntries(stats(card).filter(([k]) => LOW.has(k))), L, tpl.icons);
  fitLine(ctx, card.id ?? '', L.code, { font: TITLE_FONT, color: '#ffffff' });
  if (card.comboMark) drawComboMark(ctx, card.id ?? '', L.code);
  if (L.tags && !drawTags(ctx, card.traits ?? [], L.tags)) warnings.push('The tags are too long for the tag bar.');

  const text = band ? band.rest : card.text ?? '';
  const bottom = band ? band.top - 12 : TEXT.bottom;
  const box = { ...L.effect, size: band?.size ?? L.effect.size, box: [TEXT.x, TEXT.top, TEXT.w, bottom - TEXT.top] };
  const t = text.trim() ? drawEffect(ctx, text, card.color, box, tpl.icons, '', PASSIVE_TYPES.includes(card.type)) : { atMin: false };
  if (t.atMin || band?.full) warnings.push('The text only fits at the smallest size; shorten it.');

  drawFlag(ctx, card, rim);
  drawEnergy(ctx, card);
  return warnings;
}

// ---------- frame ----------

function drawFrame(ctx, card, tpl, art) {
  const tint = card.token ? TOKEN_TINT : CARD_TINTS[card.color];
  if (!tpl.layers) {
    // The frame's pictures are missing: the stand-in frame of that colour.
    drawArt(ctx, art, card.artCrop, tpl.layout);
    const frame = tpl.interim?.[card.color === 'None' || card.token ? 'Purple' : card.color];
    if (frame) ctx.drawImage(frame, 0, 0, W, H);
    return;
  }
  tpl.layers.forEach((l, i) => {
    if (l.art) { drawArt(ctx, art, card.artCrop, tpl.layout, true); return; }
    if (i === OLD_COST) return;
    const img = tinted(l.img, l.tint ? tint : null);
    if (i === NAME_BAR) {
      // The bar without the old Energy box beside it: its left part as it is, the rest stretched to the edge.
      ctx.drawImage(img, 236, 0, 500, 300, 236, 0, 500, 300);
      ctx.drawImage(img, 736, 0, 524, 300, 736, 0, 658, 300);
    } else ctx.drawImage(img, 0, 0, W, H);
  });
  raiseStrip(ctx);
}

// The strip under the picture without its little type tab, its lower edge 50 px higher: a piece of the text box goes
// over the old edge and tab, then the strip's two edges are put back.
function raiseStrip(ctx) {
  const up = 50;
  const before = sheet();
  before.getContext('2d').drawImage(ctx.canvas, 0, 0);
  const patch = sheet();
  const q = patch.getContext('2d');
  q.drawImage(before, 130, 1440, 560, 380, 100, 1144, 1296, 330);
  q.globalCompositeOperation = 'destination-out';
  const fade = q.createLinearGradient(0, 1384, 0, 1474);
  fade.addColorStop(0, 'rgba(0,0,0,0)');
  fade.addColorStop(1, '#000');
  q.fillStyle = fade;
  q.fillRect(0, 1384, W, 100);
  ctx.drawImage(patch, 0, 0);
  ctx.drawImage(before, 100, 1142, 1296, 90, 100, 1142, 1296, 90);
  ctx.drawImage(before, 100, 1276, 1296, 58, 100, 1276 - up, 1296, 58);
}

function sheet() {
  const c = document.createElement('canvas');
  c.width = W;
  c.height = H;
  return c;
}

// ---------- Energy and the flag ----------

// A gold diamond; on a colourless card its edge carries the bonus colours, left to right.
function drawEnergy(ctx, card) {
  if (card.cost == null) return;
  const { cx, cy, r } = ENERGY;
  const diamond = k => poly(ctx, [[cx, cy - r * k], [cx + r * k, cy], [cx, cy + r * k], [cx - r * k, cy]]);
  ctx.save();
  ctx.lineJoin = 'round';
  diamond(1.06);
  ctx.fillStyle = '#000';
  ctx.fill();
  ctx.lineWidth = 20;
  ctx.strokeStyle = '#000';
  ctx.stroke();
  const cols = (card.color === 'None' ? card.bonusColors ?? [] : []).filter(c => BONUS_DOT[c]).slice(0, 3);
  const part = r * 2.4 / cols.length;
  cols.forEach((c, i) => {
    ctx.save();
    ctx.beginPath();
    ctx.rect(cx - r * 1.2 + part * i, 0, part, cy + r * 1.3);
    ctx.clip();
    diamond(1.02);
    ctx.fillStyle = BONUS_DOT[c];
    ctx.fill();
    ctx.restore();
  });
  const gold = ctx.createLinearGradient(0, cy - r, 0, cy + r);
  gold.addColorStop(0, '#ffd35c');
  gold.addColorStop(1, '#e49a10');
  diamond(cols.length ? 0.86 : 0.98);
  ctx.fillStyle = gold;
  ctx.fill();
  ctx.font = `bold ${r * 1.16}px ${TITLE_FONT}`;
  ctx.fillStyle = '#000';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(String(card.cost), cx, cy + r * 0.05);
  ctx.restore();
}

// Action: a jagged end and a bolt. Equipment: cut corners and an anvil. Assist: a point and two figures (a Companion:
// the same flag with its own sign).
function drawFlag(ctx, card, rim) {
  const { x0, x1, top, end } = FLAG;
  const mid = (x0 + x1) / 2;
  const bar = shade(rim, 0.78);
  const ends = {
    Action: [[x1, end - 70], [x0 + 92, end - 34], [x0 + 110, end + 6], [x0, end + 40]],
    Equipment: [[x1, end - 40], [x1 - 44, end], [x0 + 44, end], [x0, end - 40]],
    Assist: [[x1, end - 44], [mid, end + 44], [x0, end - 44]],
  };
  ctx.save();
  ctx.lineJoin = 'round';
  poly(ctx, [[x0, top], [x1, top], ...(ends[card.type] ?? ends.Action)]);
  ctx.lineWidth = 26;
  ctx.strokeStyle = '#000';
  ctx.stroke();
  const g = ctx.createLinearGradient(0, top, 0, end);
  g.addColorStop(0, shade(rim, 0.42));
  g.addColorStop(1, bar);
  ctx.fillStyle = g;
  ctx.fill();
  if (card.type === 'Assist' && card.subtype === 'Companion') drawSign(ctx, SIGNS.Companion, mid, end - 128, 124);
  else if (card.type === 'Assist') {
    drawFigure(ctx, mid + 34, end - 150, 112, shade('#ffffff', 0.8));
    drawFigure(ctx, mid - 18, end - 126, 134, '#ffffff', bar);
  } else drawSign(ctx, SIGNS[card.type] ?? SIGNS.Action, mid, end - 158, 136);
  ctx.restore();
}

function drawSign(ctx, sign, cx, cy, size) {
  ctx.save();
  ctx.translate(cx - size / 2, cy - size / 2);
  ctx.scale(size / 24, size / 24);
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.fillStyle = '#ffffff';
  ctx.strokeStyle = '#ffffff';
  if (sign.stroke) { ctx.lineWidth = sign.width; ctx.stroke(new Path2D(sign.stroke)); }
  ctx.fill(new Path2D(sign.fill));
  ctx.restore();
}

// A head and shoulders with the frame's cut corners; `gap` draws an edge that parts it from the one behind.
function drawFigure(ctx, cx, cy, size, ink, gap = null) {
  const s = size / 24;
  for (const [pts, dy] of [[HEAD, -5.6], [SHOULDERS, 6]]) {
    poly(ctx, pts.map(([x, y]) => [cx + x * s, cy + dy * s + y * s]));
    if (gap) { ctx.lineWidth = size * 0.1; ctx.strokeStyle = gap; ctx.stroke(); }
    ctx.fillStyle = ink;
    ctx.fill();
  }
}

// ---------- the strip under the picture ----------

const stats = card => STAT_ORDER.filter(k => card.bonus?.[k]).map(k => [k, card.bonus[k]]);
const signed = v => `${v > 0 ? '+' : ''}${v}`;

// Left the type, COMPANION in gold and the token's mark; right the numbers.
function drawStrip(ctx, card, tpl, rim) {
  const { cy, size } = STRIP;
  const font = `bold ${size}px ${TITLE_FONT}`;
  const high = stats(card).filter(([k]) => !LOW.has(k));
  const word = (text, x, ink) => {
    ctx.save();
    ctx.font = font;
    ctx.letterSpacing = '7px';
    ctx.fillStyle = ink;
    ctx.textAlign = 'left';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, x, cy);
    ctx.restore();
    return x + measure(ctx, text, font, 7);
  };
  let left = word(String(card.type ?? '').toUpperCase(), STRIP.left, shade(rim, 1.5));
  if (card.subtype) left = word(card.subtype.toUpperCase(), left + 34, SUBTYPE_INK);
  if (card.token) {
    const s = 78;
    const x = left + 30;
    ctx.save();
    ctx.translate(x, cy - s / 2 - 2);
    ctx.scale(s / 24, s / 24);
    ctx.strokeStyle = TOKEN_INK;
    ctx.lineWidth = 2.3;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.stroke(new Path2D(HOURGLASS));
    ctx.restore();
    left = word('TOKEN', x + s + 14, '#e6dbff');
    // The rule only where no number stands.
    const small = `500 46px ${TITLE_FONT}`;
    if (!high.length && left + 30 + measure(ctx, TOKEN_RULE, small) < STRIP.right) {
      ctx.save();
      ctx.font = small;
      ctx.fillStyle = '#b7a8d8';
      ctx.textAlign = 'right';
      ctx.textBaseline = 'middle';
      ctx.fillText(TOKEN_RULE, STRIP.right, cy + 4);
      ctx.restore();
    }
  }
  if (high.length) drawStatRow(ctx, tpl, high, STRIP.right, cy, fitStatRow(ctx, high, STRIP.right - left - 50, STRIP.stat, 0.5), 0.5);
}

// A row of "icon and number", `gap` (of the size) between them.
const statWidth = (ctx, v, size) => size + measure(ctx, signed(v), `${size}px ${TITLE_FONT}`);
const rowWidth = (ctx, list, size, gap) => list.reduce((sum, [, v]) => sum + statWidth(ctx, v, size), 0) + gap * size * (list.length - 1);

function fitStatRow(ctx, list, max, size, gap) {
  while (size > 40 && rowWidth(ctx, list, size, gap) > max) size -= 2;
  return size;
}

function drawStatRow(ctx, tpl, list, right, cy, size, gap) {
  let x = right - rowWidth(ctx, list, size, gap);
  for (const [k, v] of list) {
    const icon = tpl.icons[`stat-${k}`];
    ctx.save();
    if (icon) {
      const s = Math.min(size * 0.82 / icon.width, size * 0.82 / icon.height);
      ctx.drawImage(tinted(icon, STAT_TINTS[k]), x, cy - icon.height * s / 2, icon.width * s, icon.height * s);
    }
    ctx.font = `${size}px ${TITLE_FONT}`;
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';
    ctx.fillStyle = '#fff';
    ctx.strokeStyle = 'rgba(0,0,0,.85)';
    ctx.lineWidth = size * 0.1;
    ctx.lineJoin = 'round';
    ctx.strokeText(signed(v), x + size, cy + size * 0.05);
    ctx.fillText(signed(v), x + size, cy + size * 0.05);
    ctx.restore();
    x += statWidth(ctx, v, size) + gap * size;
  }
}

// ---------- the colour bonus band ----------

// The "Yellow Bonus: …" lines by colour: { cols, lines, text, stats } where stats are the numbers when the bonus is
// nothing else, and null when it is a sentence. `rest` is the text without them.
export function bonusGroups(text) {
  const rest = [];
  const groups = [];
  for (const raw of String(text ?? '').replace(/(Bonus\s*:)\s*\n\s*/gi, '$1 ').split('\n')) {
    const line = raw.trim();
    const m = line.match(BONUS_RE);
    if (!m) { rest.push(raw); continue; }
    const cols = m.slice(1).filter(Boolean).map(w => w[0].toUpperCase() + w.slice(1).toLowerCase());
    let g = groups.find(x => x.cols.join() === cols.join());
    if (!g) groups.push(g = { cols, lines: [] });
    g.lines.push(line.slice(m[0].length));
  }
  for (const g of groups) {
    const each = g.lines.map(l => statBonusLines(`Red Bonus: ${l}`).chips);
    g.stats = each.every(c => c.length) ? each.flat().map(c => [c.stat, c.value]) : null;
    g.text = g.lines.join('\n');
  }
  return { rest: rest.join('\n').trim(), groups };
}

const bandLabel = g => g.cols.map(c => c.toUpperCase()).join(' / ');

// One part of a row: where it stands, the label's letters and its width.
function bandPart(ctx, row, i, textSize) {
  const w = BAND.w / row.length;
  const g = row[i];
  const max = w * (g.stats ? 0.46 : 0.31) - 56;
  let size = Math.min(72, textSize * 1.1);
  while (size - 2 > 34 && measure(ctx, bandLabel(g), `bold ${size}px ${TITLE_FONT}`, 5) > max) size -= 2;
  const own = measure(ctx, bandLabel(g), `bold ${size}px ${TITLE_FONT}`, 5) + 62;
  return { x: BAND.x + i * w, w, size, label: Math.max(row.length === 1 ? 196 : 0, own) };
}

// How tall the band is and how big the card's text stays above it: the biggest text at which both fit. Numbers share
// a row (two, or three when there are three), a sentence has a row of its own. Null for a card without a colour bonus.
export function planBand(ctx, card, tpl) {
  const { rest, groups } = bonusGroups(card.text);
  if (!groups.length) return null;
  const off = document.createElement('canvas').getContext('2d');
  const base = tpl.layout.effect;
  const numbers = groups.filter(g => g.stats);
  const per = numbers.length === 3 ? 3 : 2;
  const rows = [];
  for (let i = 0; i < numbers.length; i += per) rows.push(numbers.slice(i, i + per));
  for (const g of groups) if (!g.stats) rows.push([g]);
  const fits = (text, size, w, h, passive = false) => !drawEffect(off, text, card.color, { ...base, size, min: size, box: [0, 0, w, h] }, tpl.icons, '', passive).atMin;

  let plan;
  for (let size = 80; size >= 44; size -= 2) {
    const textSize = Math.min(BAND.text, Math.max(size * 0.8, Math.min(size, 50)));
    const plain = Math.round(textSize * 1.5 + BAND.pad);
    const laid = rows.map(row => {
      if (row[0].stats) return { row, h: plain, size: textSize };
      const part = bandPart(ctx, row, 0, textSize);
      const need = s => {
        let h = plain;
        while (h < 560 && !fits(row[0].text, s, part.w - part.label - 20, h + 14 - BAND.pad)) h += 6;
        return h;
      };
      let h = need(textSize);
      let own = textSize;
      // A little smaller when that saves a whole line.
      for (let s = textSize - 2; s >= Math.max(54, textSize - 12); s -= 2) {
        const k = need(s);
        if (k < h - s * 0.85) { h = k; own = s; break; }
      }
      return { row, h, size: own };
    });
    const top = BAND.foot - laid.reduce((sum, r) => sum + r.h, 0);
    plan = { rest, rows: laid, size, textSize, top, full: false };
    if (!rest || fits(rest, size, TEXT.w, top - 18 - TEXT.top, PASSIVE_TYPES.includes(card.type))) break;
    plan.full = size === 44;
  }
  return plan;
}

function drawBand(ctx, plan, card, tpl, rim) {
  const { x: X, w: WW, inset: b } = BAND;
  const bottom = BAND.foot - 1;
  ctx.save();
  ctx.beginPath();
  ctx.roundRect(X, plan.top, WW, bottom - plan.top, 28);
  ctx.fillStyle = '#121316';
  ctx.fill();
  ctx.restore();
  let y = plan.top;
  plan.rows.forEach(({ row, h, size }, ri) => {
    row.forEach((g, gi) => {
      const p = bandPart(ctx, row, gi, plan.textSize);
      let ix = p.x + b;
      let iy = y + b;
      let iw = p.w - 2 * b;
      let ih = h - 2 * b;
      // Parts of one band stand closer together than to its edge.
      if (gi) { ix -= b / 2 + 2; iw += b / 2 + 2; }
      if (gi < row.length - 1) iw += b / 2 - 4;
      if (ri) { iy -= b - 5; ih += b - 5; }
      if (ri < plan.rows.length - 1) ih += b - 5;
      drawBandField(ctx, g, ix, iy, iw, ih, p.label);
      const cy = iy + ih / 2;
      const many = g.cols.length > 1;
      ctx.save();
      ctx.font = `bold ${p.size}px ${TITLE_FONT}`;
      ctx.letterSpacing = '5px';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      if (many) {
        ctx.lineJoin = 'round';
        ctx.lineWidth = 10;
        ctx.strokeStyle = 'rgba(0,0,0,.75)';
        ctx.strokeText(bandLabel(g), ix + p.label / 2 + 8, cy + 3);
      }
      ctx.fillStyle = many ? '#fff' : INK[g.cols[0]];
      ctx.fillText(bandLabel(g), ix + p.label / 2 + 8, cy + 3);
      ctx.restore();
      const bx = ix + p.label + 30;
      const bw = ix + iw - bx - 12;
      if (g.stats) {
        const z = fitStatRow(ctx, g.stats, bw - 10, Math.min(98, plan.textSize * BAND.num), 0.4);
        drawStatRow(ctx, tpl, g.stats, bx + bw / 2 + rowWidth(ctx, g.stats, z, 0.4) / 2, cy, z, 0.4);
      } else {
        const th = h + 14 - BAND.pad;
        drawEffect(ctx, g.text, card.color, { ...tpl.layout.effect, size, min: 38, box: [bx - 20, cy - th / 2, bw + 40, th] }, tpl.icons, '', false);
      }
    });
    y += h;
  });
  // The edge in the card's own colour, as the frame round the picture.
  const edge = () => { ctx.beginPath(); ctx.roundRect(X, plan.top, WW, bottom - plan.top, 30); };
  ctx.save();
  ctx.lineJoin = 'round';
  edge();
  ctx.lineWidth = BAND.line + 8;
  ctx.strokeStyle = 'rgba(0,0,0,.55)';
  ctx.stroke();
  edge();
  const g = ctx.createLinearGradient(0, 0, W, 0);
  g.addColorStop(0, shade(rim, 0.82 * BAND.rim));
  g.addColorStop(1, shade(rim, 0.74 * BAND.rim));
  ctx.lineWidth = BAND.line;
  ctx.strokeStyle = g;
  ctx.stroke();
  ctx.restore();
}

// The dark field in the bonus colours and the label's solid colour with a slanted end.
function drawBandField(ctx, g, x, y, w, h, label) {
  const down = (...stops) => {
    const v = ctx.createLinearGradient(0, y, 0, y + h);
    for (const [at, color] of stops) v.addColorStop(at, color);
    return v;
  };
  ctx.save();
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, 16);
  ctx.clip();
  const across = ctx.createLinearGradient(x, 0, x + w, 0);
  const n = g.cols.length;
  g.cols.forEach((c, i) => across.addColorStop(n > 1 ? i / (n - 1) : 0, shade(FILL[c], BAND.fill)));
  ctx.fillStyle = across;
  ctx.fillRect(x, y, w, h);
  ctx.fillStyle = down([0, 'rgba(0,0,0,.5)'], [0.3, 'rgba(0,0,0,.12)'], [1, 'rgba(0,0,0,.28)']);
  ctx.fillRect(x, y, w, h);
  for (let i = n - 1; i >= 0; i--) {
    const e = x + label * (i + 1) / n;
    poly(ctx, [[x, y], [e + 26, y], [e, y + h], [x, y + h]]);
    if (i === n - 1) { ctx.lineWidth = 12; ctx.strokeStyle = 'rgba(0,0,0,.7)'; ctx.stroke(); }
    ctx.fillStyle = down([0, shade(FILL[g.cols[i]], 0.72)], [1, shade(FILL[g.cols[i]], 1)]);
    ctx.fill();
  }
  ctx.restore();
}
