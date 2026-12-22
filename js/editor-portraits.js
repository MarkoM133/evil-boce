// Card editor › Portraits (Marko 2026-12-22): every Hero and Evolution as the game shows it, those to check first; a
// click opens one in place. The same drawing serves Edit portrait on a card (editor.js).
import { cutOf, tidyFrame, hasPortrait, portraitState, START, MIN_H, MAX_H } from './portraits.js';

// The game's hero colours (game/ui/palette.gd).
const COLOURS = { Red: '#e3120b', Cyan: '#22c7dd', Blue: '#2f6bff', Green: '#23b14d', Purple: '#c43bd6', Yellow: '#e8c21a' };
const colourOf = card => COLOURS[card.color] ?? '#8a8f98';

const canvasOf = (w, h) => {
  const c = document.createElement('canvas');
  c.width = w * 2;
  c.height = h * 2;
  c.style.width = `${w}px`;
  c.style.height = `${h}px`;
  return c;
};

const slant = (g, x, y, w, h, s) => {
  g.moveTo(x + s, y);
  g.lineTo(x + w, y);
  g.lineTo(x + w - s, y + h);
  g.lineTo(x, y + h);
  g.closePath();
};

// A tile that is all picture (end screen, hero pick, the open one).
export function drawTile(c, pic, frame, line = '#000', lw = 2) {
  const g = c.getContext('2d');
  const [w, h] = [c.width / 2, c.height / 2];
  g.setTransform(2, 0, 0, 2, 0, 0);
  g.clearRect(0, 0, w, h);
  g.save();
  g.beginPath();
  slant(g, 1, 1, w - 2, h - 2, Math.min(16, h * 0.24));
  g.clip();
  g.imageSmoothingQuality = 'high';
  g.drawImage(pic, ...cutOf(pic.width, pic.height, w / h, frame), 0, 0, w, h);
  g.restore();
  g.beginPath();
  slant(g, 1, 1, w - 2, h - 2, Math.min(16, h * 0.24));
  g.lineWidth = lw;
  g.strokeStyle = line;
  g.stroke();
}

// The hero's panel in a match (game/ui/hero_slice.gd), small.
const PANEL = [212, 58];
export function drawPanel(c, pic, frame, card) {
  const g = c.getContext('2d');
  const [W, H] = PANEL;
  const cut = 8;
  const span = 64;
  g.setTransform(c.width / W, 0, 0, c.width / W, 0, 0);
  g.clearRect(0, 0, W, H);
  g.beginPath();
  slant(g, 0, 0, W, H, cut);
  g.fillStyle = '#161513';
  g.fill();
  g.save();
  g.beginPath();
  slant(g, 0, 0, span, H, cut);
  g.clip();
  g.imageSmoothingQuality = 'high';
  g.drawImage(pic, ...cutOf(pic.width, pic.height, span / H, frame), 0, 0, span, H);
  g.restore();
  g.fillStyle = colourOf(card);
  g.beginPath();
  g.moveTo(W - 4, 0);
  g.lineTo(W, 0);
  g.lineTo(W - cut, H);
  g.lineTo(W - cut - 4, H);
  g.fill();
  const x0 = span + 6;
  const x1 = W - 12;
  const hp = Number(card.stats?.hp) || 0;
  g.fillStyle = '#f3efe7';
  g.font = '700 14px "Barlow Condensed", "Agency FB", sans-serif';
  g.textAlign = 'right';
  if (hp) g.fillText(`${hp}/${hp}`, x1, 19);
  g.textAlign = 'left';
  let n = card.name ?? '';
  while (g.measureText(n).width > x1 - x0 - 38 && n.length > 3) n = n.slice(0, -1);
  g.fillText(n === card.name ? n : `${n.trim()}…`, x0, 19);
  g.fillStyle = '#23b14d';
  for (let i = 0; i < hp; i++) g.fillRect(x0 + (i * (x1 - x0)) / hp, 26, Math.max(1, (x1 - x0) / hp - 1.5), 4);
  g.strokeStyle = '#4a453e';
  g.lineWidth = 1.3;
  for (let i = 0; i < 3; i++) {
    g.beginPath();
    slant(g, x0 + i * 22, 37, 19, 9, 5);
    g.stroke();
  }
}

// The three places in the game, drawn again with each change: { el, draw(pic, frame) }.
export function createPreviews(h, card) {
  const panel = canvasOf(...PANEL);
  const end = canvasOf(78, 101);
  const pick = canvasOf(112, 66);
  const cell = (label, c) => h('div', { class: 'ce-face-cell' }, h('span', { class: 'ce-face-label' }, label), c);
  return {
    el: h('div', { class: 'ce-face-previews' }, cell('In a match', panel), cell('End screen', end), cell('Hero pick', pick)),
    draw(pic, frame) {
      drawPanel(panel, pic, frame, card);
      drawTile(end, pic, frame);
      drawTile(pick, pic, frame);
    },
  };
}

// The card with the frame on it, the rest darkened.
export function drawFrameOn(c, pic, frame) {
  const g = c.getContext('2d');
  g.setTransform(1, 0, 0, 1, 0, 0);
  const [W, H] = [c.width, c.height];
  g.drawImage(pic, 0, 0, W, H);
  const [x, y, w, h] = cutOf(W, H, FRAME_ASPECT, frame);
  g.beginPath();
  g.rect(0, 0, W, H);
  slant(g, x, y, w, h, h * 0.14);
  g.fillStyle = 'rgba(0, 0, 0, .6)';
  g.fill('evenodd');
  g.beginPath();
  slant(g, x, y, w, h, h * 0.14);
  g.lineWidth = W / 220;
  g.strokeStyle = '#f4b62c';
  g.stroke();
}
export const FRAME_ASPECT = 64 / 58;

// Drag moves the frame, the wheel zooms. `follow`: the frame follows the pointer (on the card), else the picture does
// (in a tile). get() → frame, set(frame), pic() → the picture, aspect: the shown part's.
export function hookFrame(c, { get, set, pic, aspect, follow }) {
  let from = null;
  c.addEventListener('pointerdown', e => { from = { x: e.clientX, y: e.clientY, f: get() }; c.setPointerCapture(e.pointerId); });
  c.addEventListener('pointermove', e => {
    if (!from || !pic()) return;
    const box = c.getBoundingClientRect();
    const [, , w, h] = follow ? [0, 0, 1, 1] : cutOf(pic().width, pic().height, aspect, from.f).map((v, i) => v / (i % 2 ? pic().height : pic().width));
    const k = follow ? 1 : -1;
    set(inside({ ...from.f, x: from.f.x + (k * (e.clientX - from.x) * w) / box.width, y: from.f.y + (k * (e.clientY - from.y) * h) / box.height }, pic(), aspect));
  });
  const up = () => { from = null; };
  c.addEventListener('pointerup', up);
  c.addEventListener('pointercancel', up);
  c.addEventListener('wheel', e => { e.preventDefault(); set(tidyFrame({ ...get(), h: get().h * (e.deltaY < 0 ? 1 / 1.05 : 1.05) })); }, { passive: false });
}

// The middle stays where the shown part really is, so dragging back from an edge answers at once.
function inside(f, pic, aspect) {
  const [x, y, w, h] = cutOf(pic.width, pic.height, aspect, f);
  return { ...f, x: (x + w / 2) / pic.width, y: (y + h / 2) / pic.height };
}

export const zoomInput = (h, get, set) => h('input', { type: 'range', 'aria-label': 'Zoom', min: 0, max: 1, step: 0.005, value: (MAX_H - get().h) / (MAX_H - MIN_H),
  oninput: e => set(tidyFrame({ ...get(), h: MAX_H - Number(e.target.value) * (MAX_H - MIN_H) })) });
export const zoomValue = f => (MAX_H - f.h) / (MAX_H - MIN_H);

// ctx: { h, cards(), doc(), pictureOf(card) → canvas or image, canWrite, save(card, frame), refresh(), go(id), guard, render }
export function createPortraitsView(ctx) {
  const { h } = ctx;
  const v = { open: null, frame: null, order: null };

  const waiting = () => ctx.cards().filter(c => hasPortrait(c) && portraitState(c, ctx.doc()) !== 'ok').length;

  function openTile(card) {
    const saved = ctx.doc()?.cards?.[card.id];
    v.frame ??= tidyFrame(saved ?? START);
    let pic = null;
    const big = canvasOf(270, 245);
    big.classList.add('ce-face-drag');
    const previews = createPreviews(h, card);
    const draw = () => {
      if (!pic) return;
      drawTile(big, pic, v.frame, '#f4b62c', 3);
      previews.draw(pic, v.frame);
    };
    const set = f => { v.frame = f; zoom.value = zoomValue(f); draw(); };
    const zoom = zoomInput(h, () => v.frame, set);
    hookFrame(big, { get: () => v.frame, set, pic: () => pic, aspect: 270 / 245, follow: false });
    ctx.pictureOf(card).then(p => { pic = p; draw(); }).catch(e => console.error(e));
    const close = () => { v.open = null; v.frame = null; ctx.render(); };
    return h('div', { class: 'ce-face-open' },
      h('div', { class: 'ce-face-side' }, big, h('div', { class: 'ce-zoom' }, h('span', {}, 'ZOOM'), zoom)),
      h('div', { class: 'ce-face-side' },
        h('strong', {}, card.name), h('span', { class: 'small muted' }, `${card.id} · drag the picture, scroll to zoom`),
        previews.el,
        h('div', { class: 'ce-face-actions' },
          h('button', { class: 'primary', type: 'button', disabled: !ctx.canWrite(), onclick: () => ctx.guard(async () => { await ctx.save(card, v.frame); close(); }) }, 'Save'),
          h('button', { class: 'ghost', type: 'button', onclick: close }, 'Cancel'),
          h('button', { class: 'link', type: 'button', onclick: () => { v.open = v.frame = null; ctx.go(card.id); } }, 'Open card'))));
  }

  function row(card) {
    if (v.open === card.id) return openTile(card);
    const state = portraitState(card, ctx.doc());
    const c = canvasOf(...PANEL.map(x => x * 1.25));
    ctx.pictureOf(card).then(p => drawPanel(c, p, ctx.doc()?.cards?.[card.id], card)).catch(e => console.error(e));
    return h('button', { class: 'ce-face-row', type: 'button', title: `${card.name}: move its picture`, onclick: () => { v.open = card.id; v.frame = null; ctx.render(); } },
      c, h('span', { class: 'small' }, card.id, ' ',
        state === 'ok' ? h('span', { class: 'ce-face-ok' }, '✓') : h('b', { class: 'ce-face-check' }, state === 'old' ? 'CHECK: new art' : 'CHECK')));
  }

  function render() {
    // The order stays while the page is open: a saved one does not jump away.
    const list = ctx.cards().filter(hasPortrait);
    const bad = c => portraitState(c, ctx.doc()) !== 'ok';
    if (!v.order || list.some(c => !v.order.has(c.id))) {
      const by = (a, b) => a.id.localeCompare(b.id, undefined, { numeric: true });
      v.order = new Map([...list.filter(bad).sort(by), ...list.filter(c => !bad(c)).sort(by)].map((c, i) => [c.id, i]));
      ctx.refresh();
    }
    list.sort((a, b) => v.order.get(a.id) - v.order.get(b.id));
    const n = waiting();
    return h('section', { class: 'ce-portraits' },
      h('div', { class: 'ce-face-head' }, h('h2', {}, 'Portraits'), n ? h('span', { class: 'ce-face-count' }, `${n} to check`) : null),
      h('p', { class: 'muted small' }, 'Every Hero and Evolution as the game shows it. Click one to move its picture. The game takes a saved portrait at its next start, without Publish.'),
      h('div', { class: 'ce-face-grid' }, list.map(row)));
  }

  return { render, waiting, reset: () => { v.order = null; v.open = null; v.frame = null; } };
}
