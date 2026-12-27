// Card editor › Sets › Order codes (Marko 2026-12-27, mockup order-codes, variant A): the set's unpublished cards as a
// board of groups. Cards and whole groups are dragged; nothing is written until Apply. The rule is in card-order.js.
import { suggestOrder, keepOrder, openOrder, savedOrder, moveCards, moveGroup, sameOrder, newCodes, orderPlan } from './card-order.js';

// ctx: { h, cards(), sets(), orderable(set) → { ids, published, tokens }, saved(set), apply({ set, ids, plan, saved }),
//        thumbInto, guard, toast, canPublish(), close() }
export function createOrderView(ctx) {
  const { h } = ctx;
  const boards = new Map(); // set → its board, kept while the page is open, so leaving it loses nothing
  let onScreen = null;

  function board(set) {
    const suggestion = () => suggestOrder({ set, cards: ctx.cards(), sets: ctx.sets(), ids: ctx.orderable(set).ids });
    const b = { ...openOrder(ctx.saved(set), suggestion()), past: [], sel: new Set(), last: null, tiles: new Map(), busy: false };
    const root = h('div', { class: 'ce-order' });
    const area = h('div', { class: 'ce-order-board' });
    const sum = h('p', { class: 'muted' });
    const dock = h('div', { class: 'ce-order-dock', hidden: true });
    const undo = h('button', { type: 'button', class: 'ghost', onclick: () => { const p = b.past.pop(); if (p) { Object.assign(b, p); draw(); } } }, 'Undo');
    const back = h('button', { type: 'button', class: 'ghost', title: 'Forget what was moved by hand and show the order the rule gives',
      onclick: () => { remember(); b.groups = suggestion(); b.hand = new Set(); b.sel.clear(); draw(); } }, 'Back to the suggestion');
    const apply = h('button', { type: 'button', class: 'primary', onclick: () => ask() }, 'Apply');
    root.append(
      h('header', { class: 'ce-page-head' },
        h('div', {}, h('p', { class: 'muted small' }, `Card editor / Sets / ${set}`), h('h1', {}, 'Order codes'), sum),
        h('div', { class: 'ce-page-actions' }, h('button', { type: 'button', class: 'ghost', title: 'Back to the set; what you moved stays on the board until the page is closed', onclick: () => ctx.close() }, 'Close'), undo, back, apply)),
      h('p', { class: 'muted small ce-order-hint' }, 'Drag a card, or a whole group by its name. Shift + click picks a run of cards, Ctrl + click one more. A yellow dot marks what was moved by hand: it stays there when the set is ordered again.'),
      area, dock);

    const flat = () => b.groups.flatMap(g => g.ids);
    const remember = () => b.past.push({ groups: b.groups, hand: new Set(b.hand) });
    const change = (groups, moved = []) => {
      if (sameOrder(groups, b.groups)) return;
      remember();
      b.groups = groups;
      b.hand = new Set([...b.hand, ...moved]);
    };
    const num = code => code.slice(set.length + 1);

    // A tile is made once and only moved after that, so the pictures don't blink while cards are dragged.
    function tile(card, code) {
      const key = JSON.stringify([card.art, card.artCrop, card.name, card.text, card.color, card.cost, card.traits, card.type]);
      let t = b.tiles.get(card.id);
      if (!t || t.key !== key) {
        const canvas = h('canvas', {});
        const el = h('button', { type: 'button', class: 'ce-order-card', title: `${card.name || 'New card'} · ${card.type}${card.traits?.[0] ? ` · ${card.traits[0]}` : ''}`,
          'data-id': card.id }, canvas, h('span', { class: 'ce-order-code' }));
        ctx.thumbInto(canvas, card, ['Hero', 'Evolution'].includes(card.type) ? 140 : 72);
        t = { key, el };
        b.tiles.set(card.id, t);
      }
      t.el.classList.toggle('on', b.sel.has(card.id));
      t.el.classList.toggle('hand', b.hand.has(card.id));
      t.el.classList.remove('drag');
      t.el.setAttribute('aria-pressed', String(b.sel.has(card.id)));
      t.el.lastChild.replaceChildren(...(code === card.id ? [num(code)] : [h('span', { class: 'was' }, `${num(card.id)} → `), h('strong', {}, num(code))]));
      return t.el;
    }

    function draw() {
      // The set may have changed since (a card added, a tag edited, a draft that came from the other computer).
      b.groups = keepOrder(b.groups, b.hand, suggestion());
      const { published } = ctx.orderable(set);
      const byId = new Map(ctx.cards().map(c => [c.id, c]));
      const codes = newCodes({ set, groups: b.groups, published });
      const ids = flat();
      for (const x of [b.sel, b.hand]) for (const id of [...x]) if (!codes.has(id)) x.delete(id);
      const n = ids.filter(id => codes.get(id) !== id).length;
      area.replaceChildren(...b.groups.map(g => h('section', { class: 'ce-order-group', 'data-key': g.key },
        h('div', { class: 'ce-order-name', title: 'Drag the whole group' }, h('i', { 'aria-hidden': 'true' }), h('h3', {}, g.name), h('span', { class: 'muted' }, String(g.ids.length))),
        h('div', { class: 'ce-order-cards' }, g.ids.map(id => tile(byId.get(id), codes.get(id)))))));
      const fixed = ctx.orderable(set).fixed;
      sum.textContent = `${ids.length} cards · ${n ? `${n} get a new code` : 'every code is in order'}${b.hand.size ? ` · ${b.hand.size} moved by hand` : ''}${fixed ? ` · ${fixed} published, not shown: their codes stay` : ''}`;
      undo.disabled = b.busy || !b.past.length;
      back.disabled = b.busy || sameOrder(b.groups, suggestion()) && !b.hand.size;
      apply.disabled = b.busy || !n || !ctx.canPublish();
      apply.textContent = b.busy ? 'Changing the codes…' : 'Apply';
      drawDock(byId);
    }

    // The picked cards can also be sent without dragging.
    function drawDock(byId) {
      dock.hidden = !b.sel.size;
      if (!b.sel.size) return;
      const first = [...b.sel][0];
      const label = id => byId.get(id)?.name || id;
      const group = h('select', { 'aria-label': 'Group', onchange: () => places() }, b.groups.map(g => h('option', { value: g.key, selected: g.ids.includes(first) }, g.name)));
      const place = h('select', { 'aria-label': 'Place in the group' });
      const target = () => b.groups.find(g => g.key === group.value);
      const places = () => {
        const rest = target().ids.filter(id => !b.sel.has(id));
        place.replaceChildren(h('option', { value: '' }, 'the start'), ...rest.map(id => h('option', { value: id }, label(id))));
        place.selectedIndex = place.options.length - 1;
      };
      places();
      dock.replaceChildren(h('strong', {}, b.sel.size === 1 ? label(first) : `${b.sel.size} cards picked`),
        h('label', {}, 'Move to', group), h('label', {}, 'after', place),
        h('button', { type: 'button', onclick: () => {
          const rest = target().ids.filter(id => !b.sel.has(id));
          put([...b.sel], group.value, rest[place.value ? rest.indexOf(place.value) + 1 : 0] ?? null);
        } }, 'Move'),
        h('button', { type: 'button', class: 'ghost', onclick: () => { b.sel.clear(); draw(); } }, 'Clear'));
    }

    function put(ids, key, before) {
      change(moveCards(b.groups, ids, key, before), ids);
      b.sel.clear();
      draw();
    }

    // ---------- dragging ----------
    // The marker and the card under the pointer lie in the body: the app itself is zoomed, they are placed in window pixels.
    const bar = h('div', { class: 'ce-order-bar', hidden: true });
    const ghost = h('div', { class: 'ce-order-ghost', hidden: true });
    let d = null;
    let justDropped = false;
    const nearest = (list, x, y) => {
      let best = null;
      let min = Infinity;
      for (const el of list) {
        const r = el.getBoundingClientRect();
        const far = Math.max(r.left - x, 0, x - r.right) + 3 * Math.max(r.top - y, 0, y - r.bottom);
        if (far < min) { min = far; best = el; }
      }
      return best;
    };
    const line = (x, y, height) => { Object.assign(bar.style, { left: `${x - 2}px`, top: `${y}px`, height: `${height}px` }); bar.hidden = false; };

    function aim() {
      ghost.style.left = `${d.x + 14}px`;
      ghost.style.top = `${d.y + 10}px`;
      const el = nearest(area.children, d.x, d.y);
      if (!el) return;
      const box = el.getBoundingClientRect();
      if (d.key) {
        const after = d.x > box.left + box.width / 2;
        d.to = [...area.children].indexOf(el) + (after ? 1 : 0);
        line(after ? box.right + 5 : box.left - 5, box.top, box.height);
        return;
      }
      const tiles = [...el.querySelectorAll('.ce-order-card')];
      const t = nearest(tiles, d.x, d.y);
      const r = t.getBoundingClientRect();
      const after = d.x > r.left + r.width / 2;
      d.to = { key: el.dataset.key, before: tiles[tiles.indexOf(t) + (after ? 1 : 0)]?.dataset.id ?? null };
      line(after ? r.right + 3 : r.left - 3, r.top - 2, r.height + 4);
    }

    function lift() {
      d.on = true;
      document.body.append(bar, ghost);
      if (d.id) {
        d.ids = b.sel.has(d.id) ? [...b.sel] : [d.id];
        const from = b.tiles.get(d.id).el.querySelector('canvas');
        const pic = h('canvas', { width: from.width, height: from.height });
        pic.getContext('2d').drawImage(from, 0, 0);
        ghost.replaceChildren(pic, d.ids.length > 1 ? h('b', {}, String(d.ids.length)) : '');
        for (const id of d.ids) b.tiles.get(id).el.classList.add('drag');
      } else {
        const g = b.groups.find(x => x.key === d.key);
        ghost.replaceChildren(h('span', {}, `${g.name} · ${g.ids.length}`));
        for (const el of area.children) if (el.dataset.key === d.key) el.classList.add('drag');
      }
      ghost.hidden = false;
      document.body.classList.add('ce-ordering');
      roll();
    }

    // Near the top or the bottom of the window the page scrolls while a card is held.
    function roll() {
      if (!d?.on) return;
      const edge = 70;
      const by = d.y < edge ? d.y - edge : d.y > innerHeight - edge ? d.y - innerHeight + edge : 0;
      if (by) { scrollBy(0, by / 4); aim(); }
      requestAnimationFrame(roll);
    }

    const onMove = e => {
      if (!d) return;
      if (!d.on && Math.hypot(e.clientX - d.x0, e.clientY - d.y0) < 6) return;
      d.x = e.clientX;
      d.y = e.clientY;
      if (!d.on) lift();
      aim();
    };
    const drop = commit => {
      const was = d;
      d = null;
      bar.remove();
      ghost.remove();
      bar.hidden = ghost.hidden = true;
      document.body.classList.remove('ce-ordering');
      for (const [type, fn] of LISTEN) removeEventListener(type, fn, true);
      if (!was?.on) return;
      justDropped = true;
      setTimeout(() => { justDropped = false; }, 0);
      if (commit && was.to != null) {
        if (was.key) change(moveGroup(b.groups, was.key, was.to));
        else { put(was.ids, was.to.key, was.to.before); return; }
      }
      draw();
    };
    const LISTEN = [['pointermove', onMove], ['pointerup', () => drop(true)], ['pointercancel', () => drop(false)],
      ['keydown', e => { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); drop(false); } }]];

    area.addEventListener('pointerdown', e => {
      if (e.button || b.busy || d) return;
      const card = e.target.closest('.ce-order-card');
      const name = e.target.closest('.ce-order-name');
      // A finger on a card scrolls the page; the card is moved with Move to… under the board.
      if ((!card && !name) || (e.pointerType === 'touch' && card)) return;
      if (name) e.preventDefault();
      d = { x0: e.clientX, y0: e.clientY, x: e.clientX, y: e.clientY, id: card?.dataset.id, key: name?.parentNode.dataset.key, on: false };
      for (const [type, fn] of LISTEN) addEventListener(type, fn, true);
    });
    area.addEventListener('click', e => {
      const id = e.target.closest('.ce-order-card')?.dataset.id;
      if (!id || justDropped || b.busy) return;
      if (e.shiftKey && b.last && flat().includes(b.last)) {
        const all = flat();
        const [from, to] = [all.indexOf(b.last), all.indexOf(id)].sort((x, y) => x - y);
        for (const x of all.slice(from, to + 1)) b.sel.add(x);
      } else if (e.ctrlKey || e.metaKey || e.pointerType === 'touch') {
        if (!b.sel.delete(id)) b.sel.add(id);
      } else {
        const only = b.sel.size === 1 && b.sel.has(id);
        b.sel.clear();
        if (!only) b.sel.add(id);
      }
      b.last = id;
      draw();
    });

    // ---------- Apply ----------
    function ask() {
      const { ids, published, tokens } = ctx.orderable(set);
      const plan = orderPlan({ set, groups: b.groups, published, tokens });
      const byId = new Map(ctx.cards().map(c => [c.id, c]));
      const close = () => { document.removeEventListener('keydown', onKey, true); veil.remove(); };
      const onKey = e => { if (e.key === 'Escape') { e.preventDefault(); close(); } };
      const go = h('button', { type: 'button', class: 'primary', onclick: () => { close(); ctx.guard(() => run(ids, plan)); } }, 'Change the codes');
      const veil = h('div', { class: 'ce-maketoken-veil', onclick: e => { if (e.target === veil) close(); } },
        h('div', { class: 'ce-maketoken ce-order-ask', role: 'dialog', 'aria-label': 'Change the codes' },
          h('h3', {}, `${plan.size} ${plan.size === 1 ? 'card gets a new code' : 'cards get a new code'}`),
          h('p', { class: 'small muted' }, 'Art, sprites, notes, history, combos and fx go along. Published cards keep their codes.'),
          h('ul', { class: 'ce-order-list' }, [...plan].map(([a, c]) => h('li', {}, h('span', { class: 'muted' }, `${a} → `), `${num(c)} ${byId.get(a)?.name ?? ''}`))),
          h('div', { class: 'ce-maketoken-btns' }, go, h('button', { type: 'button', class: 'ghost', onclick: close }, 'Cancel'))));
      document.body.append(veil);
      document.addEventListener('keydown', onKey, true);
      go.focus();
    }

    async function run(ids, plan) {
      b.busy = true;
      draw();
      try {
        await ctx.apply({ set, ids, plan, saved: savedOrder(b.groups, b.hand, plan) });
        boards.delete(set); // drawn anew from what was saved
      } finally {
        b.busy = false;
        if (boards.has(set)) draw();
      }
      ctx.toast(`${set} is in order: ${plan.size} ${plan.size === 1 ? 'card has a new code' : 'cards have a new code'}.`);
    }

    return { root, draw, undo: () => { if (!undo.disabled) undo.click(); } };
  }

  // Ctrl + Z while the board is on screen (not while typing somewhere).
  document.addEventListener('keydown', e => {
    if (!(e.ctrlKey || e.metaKey) || e.key.toLowerCase() !== 'z' || !onScreen?.root.isConnected || e.target.closest?.('input, textarea')) return;
    e.preventDefault();
    onScreen.undo();
  });

  return {
    render(set) {
      if (!boards.has(set)) boards.set(set, board(set));
      onScreen = boards.get(set);
      onScreen.draw();
      return onScreen.root;
    },
  };
}
