// The columns of the deck builder on a computer while Claude is open (Marko 2026-12-27, mockup E1 with folding):
// cards | Claude | deck, with a line between them that is dragged. The cards and the deck fold into a strip when their
// line is pulled all the way. The widths are remembered in this browser. Sizes are px inside the zoomed app.
export const GAP = 26;
export const STRIP = 46;
export const DECK = { least: 280, usual: 340, most: 480 };
export const CLAUDE = { least: 300, usual: 430 };
const CARDS_LEAST = 230; // the Heroes and Cards tabs
const CARDS_TWO = 312; // two cards in a row: what Bigger leaves
const FOLD = 0.66; // pulled below this part of the least width, a column folds

const clamp = (n, lo, hi) => Math.max(lo, Math.min(Math.max(lo, hi), n));
const deckWidth = p => (p.deckFold ? STRIP : clamp(p.deck ?? DECK.usual, DECK.least, DECK.most));
const roomOf = (total, p) => total - deckWidth(p) - 2 * GAP;
const usualClaude = room => clamp(room - CARDS_TWO, CLAUDE.least, CLAUDE.usual);

// prefs: { claude, deck, cardsFold, deckFold }, every one of them optional.
export function layoutCols(total, prefs = {}) {
  // A small window: first the cards fold by themselves, then the deck too.
  const noDeck = !prefs.deckFold && roomOf(total, prefs) < STRIP + CLAUDE.least;
  if (noDeck) prefs = { ...prefs, deckFold: true };
  const deck = deckWidth(prefs);
  const room = roomOf(total, prefs);
  const noRoom = room < CARDS_LEAST + CLAUDE.least;
  const cardsFold = noRoom || !!prefs.cardsFold;
  const claude = cardsFold ? room - STRIP : clamp(prefs.claude ?? usualClaude(room), CLAUDE.least, room - CARDS_LEAST);
  return { cards: room - claude, claude, deck, cardsFold, deckFold: !!prefs.deckFold, noRoom, noDeck, big: cardsFold || claude > Math.max(CLAUDE.usual, room * 0.6) };
}

// The line between the cards and Claude, dx px from where the drag began.
export function dragCards(total, prefs, dx) {
  const at = layoutCols(total, prefs);
  if (at.noRoom) return prefs;
  const cards = at.cards + dx;
  if (cards < CARDS_LEAST * FOLD) return { ...prefs, cardsFold: true };
  return { ...prefs, cardsFold: false, claude: clamp(at.claude - dx, CLAUDE.least, at.cards + at.claude - CARDS_LEAST) };
}

// The line between Claude and the deck: what the deck loses, Claude gets.
export function dragDeck(total, prefs, dx) {
  const at = layoutCols(total, prefs);
  if (at.noDeck) return prefs;
  const deck = at.deck - dx;
  const next = deck < DECK.least * FOLD ? { ...prefs, deckFold: true } : { ...prefs, deckFold: false, deck: clamp(deck, DECK.least, DECK.most) };
  return at.cardsFold ? next : { ...next, claude: Math.max(CLAUDE.least, at.claude + at.deck - deckWidth(next)) };
}

// Bigger leaves two cards in a row; where that is no real gain, the cards fold.
export function makeBig(total, prefs) {
  const claude = roomOf(total, prefs) - CARDS_TWO;
  return claude < CLAUDE.usual + 120 ? { ...prefs, cardsFold: true } : { ...prefs, cardsFold: false, claude };
}
export const makeUsual = prefs => ({ ...prefs, cardsFold: false, claude: undefined });

// The cards come back from their strip with room for two in a row at least.
export function unfoldCards(total, prefs) {
  const most = Math.max(CLAUDE.least, roomOf(total, prefs) - CARDS_TWO);
  return { ...prefs, cardsFold: false, claude: prefs.claude > most ? most : prefs.claude };
}

export function cleanPrefs(raw) {
  const px = n => (Number.isFinite(n) && n > 0 && n < 6000 ? n : undefined);
  return { claude: px(raw?.claude), deck: px(raw?.deck), cardsFold: raw?.cardsFold === true, deckFold: raw?.deckFold === true };
}

const KEY = 'eb-deck-cols';
const load = () => { try { return cleanPrefs(JSON.parse(localStorage.getItem(KEY))); } catch { return cleanPrefs(null); } };

// env: { h, icon, wide, claudeOpen, closeClaude, hold }; hold(fn) runs fn and keeps the first visible card in its place.
export function createDeckCols(env) {
  const { h } = env;
  let prefs = load();
  const cols = () => document.querySelector('.deck-cols');
  const zoom = () => parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--z')) || 1;
  const total = () => cols().getBoundingClientRect().width / zoom();
  const save = () => { try { localStorage.setItem(KEY, JSON.stringify(prefs)); } catch { /* only for this visit */ } };

  function apply() {
    const box = cols();
    if (!box) return;
    const on = env.wide.matches && env.claudeOpen();
    const at = on ? layoutCols(total(), prefs) : null;
    env.hold(() => {
      box.classList.toggle('with-claude', on);
      box.classList.toggle('cards-folded', !!at?.cardsFold);
      box.classList.toggle('deck-folded', !!at?.deckFold);
      box.style.gridTemplateColumns = on ? `${at.cardsFold ? `${STRIP}px` : 'minmax(0, 1fr)'} ${GAP}px ${at.cardsFold ? 'minmax(0, 1fr)' : `${at.claude}px`} ${GAP}px ${at.deck}px` : '';
    });
    if (!on) return;
    const size = box.querySelector('.claude-size');
    size.hidden = at.noRoom;
    size.classList.toggle('big', at.big);
    size.lastChild.textContent = at.big ? 'Smaller' : 'Bigger';
    box.querySelector('.col-line.cards').setAttribute('aria-valuenow', Math.round(at.cardsFold ? 0 : at.cards));
    box.querySelector('.col-line.deck').setAttribute('aria-valuenow', Math.round(at.deckFold ? 0 : at.deck));
  }
  const set = next => { prefs = next; apply(); save(); };

  function line(kind, label, drag, reset) {
    const el = h('div', { class: `col-line ${kind}`, role: 'separator', tabindex: '0', 'aria-orientation': 'vertical', 'aria-label': label, title: 'Drag to resize, double-click for the usual size' });
    el.addEventListener('pointerdown', e => {
      if (e.button) return;
      e.preventDefault();
      el.focus({ preventScroll: true });
      el.setPointerCapture(e.pointerId);
      const [from, width, z, x] = [prefs, total(), zoom(), e.clientX];
      let frame = 0;
      const move = ev => {
        const next = drag(width, from, (ev.clientX - x) / z);
        cancelAnimationFrame(frame);
        frame = requestAnimationFrame(() => { prefs = next; apply(); });
      };
      const up = ev => {
        cancelAnimationFrame(frame);
        el.classList.remove('held');
        el.removeEventListener('pointermove', move);
        el.removeEventListener('pointerup', up);
        el.removeEventListener('pointercancel', up);
        // A click without a drag changes nothing.
        if (ev.type === 'pointerup' && Math.abs(ev.clientX - x) > 2) set(drag(width, from, (ev.clientX - x) / z));
        else { prefs = from; apply(); }
      };
      el.classList.add('held');
      el.addEventListener('pointermove', move);
      el.addEventListener('pointerup', up);
      el.addEventListener('pointercancel', up);
    });
    el.addEventListener('dblclick', () => set(reset(prefs)));
    el.addEventListener('keydown', e => {
      const dx = { ArrowLeft: -32, ArrowRight: 32 }[e.key];
      if (!dx) return;
      e.preventDefault();
      set(drag(total(), prefs, dx));
    });
    return el;
  }

  const strip = (cls, label, onclick) => h('button', { type: 'button', class: `col-strip ${cls}`, title: `Show the ${label.toLowerCase()}`, 'aria-label': `Show the ${label.toLowerCase()}`, onclick }, env.icon('fold'), h('b', {}, label, h('span', { class: 'col-strip-n' })));

  return {
    apply,
    cardsLine: () => line('cards', 'Width of the cards', dragCards, makeUsual),
    deckLine: () => line('deck', 'Width of the deck', dragDeck, p => ({ ...p, deck: undefined, deckFold: false })),
    // In a small window there is no room for them beside Claude: the strip closes Claude.
    cardsStrip: () => strip('cards', 'Cards', () => (layoutCols(total(), prefs).noRoom ? env.closeClaude() : set(unfoldCards(total(), prefs)))),
    deckStrip: () => strip('deck', 'Deck', () => (layoutCols(total(), prefs).noDeck ? env.closeClaude() : set({ ...prefs, deckFold: false }))),
    sizeButton: () => h('button', { type: 'button', class: 'claude-size', onclick: () => set(layoutCols(total(), prefs).big ? makeUsual(prefs) : makeBig(total(), prefs)) }, env.icon('fold'), h('span', {}, 'Bigger')),
  };
}
