import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { cutOf, cutStyle, startPic, tidyFrame, portraitState, withPortrait, withoutPortrait, movePortraits, hasPortrait, mayFrame, emptyPortraits, frameOf, maxHeight, PLACES, ART_AREA, MAX_H, MIN_H,
  ASSIST_AREA, ASSIST_ASPECT, ASSIST_MIN_H, PIC_AREA, toPic, toCard } from '../js/portraits.js';

const hero = { id: 'OP1-001', type: 'Hero', art: 'art/OP1-001.aa.png' };

test('a frame keeps the slot\'s shape and never leaves the picture', () => {
  for (const f of [{ x: 0.2, y: 0.3, h: 0.4 }, { x: 0, y: 0, h: 0.9 }, { x: 0.44, y: 0.97, h: 0.2 }, { x: 0.23, y: 0.5, h: MAX_H }]) for (const a of [0.6, 0.77, 1, 1.1, 2, 3]) {
    const [x, y, w, h] = cutOf(2100, 1500, a, f);
    assert.ok(Math.abs(w / h - a) < 1e-9);
    assert.ok(x >= ART_AREA[0] * 2100 - 1e-6 && y >= ART_AREA[1] * 1500 - 1e-6);
    assert.ok(x + w <= (ART_AREA[0] + ART_AREA[2]) * 2100 + 1e-6 && y + h <= (ART_AREA[1] + ART_AREA[3]) * 1500 + 1e-6);
  }
});

test('the same numbers as the game (game/tests/test_card_db.gd)', () => {
  assert.deepEqual(cutOf(1000, 700, 1.1, { x: 0.2, y: 0.3, h: 0.4 }).map(v => Math.round(v * 100) / 100), [46, 70, 308, 280]);
  assert.deepEqual(cutOf(1000, 700, 0.8, { x: 0.2, y: 0.3, h: 0.4 }).map(v => Math.round(v * 100) / 100), [60, 35, 280, 350]);
  const gd = fs.readFileSync(new URL('../game/ui/hero_slice.gd', import.meta.url), 'utf8');
  assert.ok(gd.includes(`const ART_AREA := Rect2(${ART_AREA.join(', ')})`), 'the picture on the card is the same box in both');
});

test('a card asks for a look without a frame and after its art changes', () => {
  assert.equal(portraitState(hero, emptyPortraits()), 'none');
  const doc = withPortrait(null, hero, { x: 0.2, y: 0.3, h: 0.4 });
  assert.equal(portraitState(hero, doc), 'ok');
  assert.equal(portraitState({ ...hero, artCrop: { x: 0.5, y: 0.5, zoom: 1 } }, doc), 'ok', 'the default crop is no crop');
  assert.equal(portraitState({ ...hero, artCrop: { x: 0.4, y: 0.5, zoom: 1 } }, doc), 'old');
  assert.equal(portraitState({ ...hero, art: 'art/OP1-001.bb.png' }, doc), 'old');
  assert.equal(hasPortrait(hero), true);
  assert.equal(hasPortrait({ ...hero, art: undefined }), false);
  assert.equal(hasPortrait({ ...hero, type: 'Action' }), false);
});

test('a frame is kept inside the picture and the zoom limits', () => {
  assert.deepEqual(tidyFrame({ x: -1, y: 5, h: 9 }), { x: 0.016, y: 0.978, h: MAX_H });
  assert.equal(tidyFrame({ x: 0.2, y: 0.2, h: 0.01 }).h, MIN_H);
});

test('a card that moves to another code takes its frame and its art name along', () => {
  let doc = withPortrait(null, hero, { x: 0.2, y: 0.3, h: 0.4 });
  doc = withPortrait(doc, { ...hero, id: 'OP1-002', art: 'art/OP1-002.cc.png' }, { x: 0.1, y: 0.1, h: 0.3 });
  const out = movePortraits(doc, new Map([['OP1-001', 'OP1-002'], ['OP1-002', 'OP1-001']]), new Map([['art/OP1-001.aa.png', 'art/OP1-002.aa.png']]));
  assert.equal(out.cards['OP1-002'].h, 0.4);
  assert.equal(portraitState({ ...hero, id: 'OP1-002', art: 'art/OP1-002.aa.png' }, out), 'ok');
  assert.equal(out.cards['OP1-001'].h, 0.3);
});

test('a place may have a frame of its own; the others show the common one', () => {
  const doc = withPortrait(null, hero, { x: 0.2, y: 0.3, h: 0.4 }, { end: { x: 0.25, y: 0.4, h: 0.55 }, pick: undefined, other: { x: 0, y: 0, h: 1 } });
  const e = doc.cards['OP1-001'];
  assert.deepEqual(Object.keys(e).sort(), ['art', 'end', 'h', 'x', 'y']);
  assert.deepEqual(frameOf(e, 'end'), { x: 0.25, y: 0.4, h: 0.55 });
  assert.equal(frameOf(e, 'match').h, 0.4);
  assert.equal(frameOf(undefined, 'match'), null);
  assert.equal(portraitState(hero, doc), 'ok');
  const moved = movePortraits(doc, new Map([['OP1-001', 'OP1-009']]));
  assert.deepEqual(moved.cards['OP1-009'].end, e.end, 'it goes along with a new code');
  assert.equal(withPortrait(doc, hero, e).cards['OP1-001'].end, undefined, 'Reset takes it off');
});

test('zooming out stops where the picture stops changing', () => {
  for (const { aspect } of Object.values(PLACES)) {
    const at = h => cutOf(2100, 1500, aspect, { x: 0.2, y: 0.5, h })[3];
    const max = maxHeight(2100, 1500, aspect);
    assert.ok(Math.abs(at(max) - at(1)) < 1e-6 && at(max * 0.95) < at(max));
  }
});

const assist = { id: 'OP1-040', type: 'Assist', art: 'art/OP1-040.aa.png' };

test('an Assist\'s frame stays in its picture and has the box\'s shape; the same numbers as the game', () => {
  assert.deepEqual(cutOf(750, 1050, ASSIST_ASPECT, { x: 0.5, y: 0.3, h: 0.18 }, ASSIST_AREA).map(v => Math.round(v * 100) / 100), [161.35, 220.5, 427.3, 189]);
  for (const f of [{ x: 0.1, y: 0.1, h: 0.4 }, { x: 0.99, y: 0.6, h: 0.1 }, { x: 0.5, y: 0.3, h: ASSIST_MIN_H }]) {
    const [x, y, w, h] = cutOf(750, 1050, ASSIST_ASPECT, f, ASSIST_AREA);
    assert.ok(Math.abs(w / h - ASSIST_ASPECT) < 1e-9);
    assert.ok(x >= ASSIST_AREA[0] * 750 - 1e-6 && y >= ASSIST_AREA[1] * 1050 - 1e-6);
    assert.ok(x + w <= (ASSIST_AREA[0] + ASSIST_AREA[2]) * 750 + 1e-6 && y + h <= (ASSIST_AREA[1] + ASSIST_AREA[3]) * 1050 + 1e-6);
  }
  const gd = fs.readFileSync(new URL('../game/ui/hero_slice.gd', import.meta.url), 'utf8');
  assert.ok(gd.includes(`const ASSIST_AREA := Rect2(${ASSIST_AREA.join(', ')})`), 'the picture on an Assist card is the same box in both');
});

test('an Assist\'s frame is on its art: the same numbers as the game, and any part of the art', () => {
  assert.deepEqual(cutOf(1920, 1080, ASSIST_ASPECT, { x: 0.25, y: 0.5, h: 0.4 }, PIC_AREA).map(v => Math.round(v * 100) / 100), [0, 324, 976.7, 432]);
  const [x, , w] = cutOf(1920, 1080, ASSIST_ASPECT, { x: 0.5, y: 0.5, h: 1 }, PIC_AREA);
  assert.ok(Math.abs(x) < 1e-6 && Math.abs(w - 1920) < 1e-6, 'zoomed out it is as wide as the art');
  const doc = withPortrait(null, assist, { x: 0.5, y: 0.3, h: 0.18 }, {}, { x: 0.25, y: 0.5, h: 0.4 });
  assert.deepEqual(doc.cards['OP1-040'], { x: 0.5, y: 0.3, h: 0.18, art: 'art/OP1-040.aa.png|0.5,0.5,1', pic: { x: 0.25, y: 0.5, h: 0.4 } }, 'an older game still finds a frame on the card');
  assert.equal(portraitState({ ...assist, artCrop: { x: 0.3, y: 0.5, zoom: 2 } }, doc), 'ok', 'the crop of the card is no matter');
  assert.equal(portraitState({ ...assist, art: 'art/OP1-040.bb.png' }, doc), 'old');
  assert.equal(withPortrait(null, hero, { x: 0.2, y: 0.3, h: 0.4 }, {}, { x: 0.5, y: 0.5, h: 0.5 }).cards['OP1-001'].pic, undefined, 'a hero has none');
});

test('a frame on the card goes to the same place on the art and back', () => {
  const [size, art, box] = [[1500, 2100], { width: 1920, height: 1080 }, [120, 190, 1260, 920]];
  for (const crop of [undefined, { x: 0.45, y: 0.55, zoom: 1.2 }]) {
    const f = { x: 0.5, y: 0.3, h: 0.18 };
    const back = toCard(toPic(f, size, art, crop, box), size, art, crop, box);
    for (const k of ['x', 'y', 'h']) assert.ok(Math.abs(back[k] - f[k]) < 0.002, `${k}: ${back[k]}`);
  }
});

test('an Assist may have a frame and needs none', () => {
  assert.equal(mayFrame(assist), true);
  assert.equal(mayFrame({ ...assist, art: undefined }), false);
  assert.equal(mayFrame(hero), false);
  assert.equal(hasPortrait(assist), false, 'it is not asked for one');
  const near = (W, H) => Object.values(startPic(W, H)).map(v => Math.round(v * 1e4) / 1e4);
  assert.deepEqual(near(1920, 1080), [0.5, 0.4252, 0.7863], 'without a frame: the width of the art near its top, as the game does');
  assert.deepEqual(near(1000, 400), [0.5, 0.5, 1]);
  const doc = withPortrait(null, assist, { x: 0.5, y: 0.9, h: 0.9 }, { end: { x: 0.2, y: 0.5, h: 0.2 } });
  assert.deepEqual(doc.cards['OP1-040'], { x: 0.5, y: 0.526, h: 0.434, art: 'art/OP1-040.aa.png|0.5,0.5,1' }, 'kept inside its picture, and no places');
  assert.equal(portraitState(assist, doc), 'ok');
  assert.equal(portraitState({ ...assist, art: 'art/OP1-040.bb.png' }, doc), 'old');
  assert.equal(maxHeight(750, 1050, ASSIST_ASPECT, ASSIST_AREA) <= ASSIST_AREA[3], true);
  assert.deepEqual(withoutPortrait(withPortrait(doc, hero, { x: 0.2, y: 0.3, h: 0.4 }), 'OP1-040').cards, { 'OP1-001': { x: 0.2, y: 0.3, h: 0.4, art: 'art/OP1-001.aa.png|0.5,0.5,1' } });
});

test('the cut as a CSS background shows the same part of the card', () => {
  for (const a of [0.6, 1.58]) for (const f of [{ x: 0.2, y: 0.3, h: 0.4 }, { x: 0.4, y: 0.9, h: 0.2 }, null]) {
    const [x, y, w, h] = cutOf(700, 500, a, f);
    const s = cutStyle(700, 500, a, f);
    const [size, px, py] = [s.backgroundSize, ...s.backgroundPosition.split(' ')].map(v => parseFloat(v) / 100);
    // A box 100 wide: the picture is size × 100 wide, and a position of p% hides p% of what does not fit.
    const [bw, bh] = [100, 100 / a];
    const k = (size * bw) / 700;
    assert.ok(Math.abs(k * w - bw) < 0.05);
    assert.ok(Math.abs((700 * k - bw) * px - x * k) < 0.05);
    assert.ok(Math.abs((500 * k - bh) * py - y * k) < 0.05);
    assert.ok(Math.abs(k * h - bh) < 0.05);
  }
});
