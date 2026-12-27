// The Claude tab of the deck builder (Marko 2026-12-27, mockup A): a question about the deck, the answer with its
// proposed swaps as cards, and the button that makes them. The question goes through the shared folder to the server
// on Marko's computer (server/deck-claude.mjs); the conversation lives with the open deck and is not saved.
import { cleanSwaps, trySwaps, changeLabel, changedLabel, MAX_QUESTION, MAX_TURNS } from './deck-ask.js';
import { cardCount, DECK_SIZE } from './deck.js';
import * as fs from './fsdir.js';

const REQ = id => `data/deck-requests/${id}.json`;
const RES = id => `data/deck-claude/${id}.json`;
const USAGE = 'data/deck-claude/usage.json';
const POLL_MS = 1500;
// How long until the computer must have taken the question (through Syncthing it takes longer), and then to answer it.
const TAKEN_MS = { server: 20_000, folder: 75_000 };
const ANSWER_MS = 6 * 60_000;

const ASK_FULL = ['What should I cut?', 'Which combos are in here?', 'How do I play this?', 'What is its weak spot?', 'Build me an aggressive deck'];
const ASK_EMPTY = ['Build me an aggressive deck', 'Build me a deck that lasts', 'Build me a deck around combos'];

// One file per browser: the answer to the next question replaces the last one.
function deviceId() {
  const KEY = 'eb-deck-claude';
  let id = null;
  try { id = localStorage.getItem(KEY); } catch { /* storage is off */ }
  if (!/^[a-z0-9]{8,40}$/.test(id ?? '')) {
    id = [...crypto.getRandomValues(new Uint8Array(10))].map(b => b.toString(36).padStart(2, '0')).join('');
    try { localStorage.setItem(KEY, id); } catch { /* a new one next time */ }
  }
  return id;
}

export function createDeckHelp(env) {
  const { h } = env;
  let usage; // { usd, limit } of this month; undefined until read
  const id = deviceId();

  const helpOf = deck => (deck.help ??= { turns: [], draft: '' });
  const last = help => help.turns[help.turns.length - 1];
  const busy = help => ['waiting', 'working'].includes(last(help)?.state);
  const monthNow = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`; };

  async function readJson(path) {
    const t = await fs.readText(env.root(), path).catch(() => null);
    try { return t ? JSON.parse(t) : null; } catch { return null; }
  }

  async function readUsage() {
    if (usage !== undefined || !env.root()) return;
    usage = null;
    const u = await readJson(USAGE);
    if (u?.month === monthNow() && u.usd >= 0 && u.limit > 0) { usage = { usd: u.usd, limit: u.limit }; env.redraw(); }
  }

  async function ask(deck, q) {
    const help = helpOf(deck);
    q = q.trim().slice(0, MAX_QUESTION);
    if (!q || busy(help) || deck.heroes.length !== 3) return;
    const at = new Date().toISOString();
    // A question that got no answer is asked again in its own place.
    help.turns = help.turns.filter(t => t.state === 'done');
    const turns = help.turns.slice(-MAX_TURNS).map(t => ({ q: t.q, a: t.a, done: changed(deck, t) ? 'changed' : t.kept ? 'kept' : undefined }));
    const turn = { q, at, state: 'waiting' };
    help.turns.push(turn);
    help.draft = '';
    env.redraw({ toLast: true });
    try {
      if (!env.root()) throw new Error('no folder');
      await fs.writeFile(env.root(), REQ(id), JSON.stringify({ q, at, heroes: deck.heroes, cards: deck.cards, turns }, null, 2) + '\n');
    } catch {
      turn.state = 'late';
      return env.redraw({ toLast: true });
    }
    poll(deck, turn, Date.now());
  }

  async function poll(deck, turn, since) {
    if (!['waiting', 'working'].includes(turn.state)) return;
    const res = await readJson(RES(id));
    if (!['waiting', 'working'].includes(turn.state)) return;
    if (res?.askedAt === turn.at) {
      if (!res.working) {
        if (res.month?.limit > 0) usage = { usd: res.month.usd, limit: res.month.limit };
        if (res.error) Object.assign(turn, { state: 'error', error: res.error });
        else {
          const a = { headline: res.headline ?? '', text: res.text ?? '', swaps: cleanSwaps(env.db(), res.swaps), points: Array.isArray(res.points) ? res.points : [] };
          Object.assign(turn, { state: 'done', a, leftOut: res.leftOut ?? 0, picked: a.swaps.map(() => true) });
        }
        return env.redraw({ toLast: true });
      }
      turn.state = 'working';
    }
    const waited = Date.now() - since;
    if (waited > (turn.state === 'working' ? ANSWER_MS : TAKEN_MS[env.root()?.remote ? 'server' : 'folder'])) {
      turn.state = 'late';
      drop();
      return env.redraw({ toLast: true });
    }
    setTimeout(() => poll(deck, turn, since), POLL_MS);
  }

  // A question nobody waits for: taken back, so it is not answered (and paid for) later.
  const drop = () => { if (env.root()) fs.removeFile(env.root(), REQ(id)).catch(() => {}); };

  function stop(help) {
    const t = last(help);
    help.draft ||= t.q;
    t.state = 'stopped';
    help.turns.pop();
    drop();
    env.redraw();
  }

  // Made, and not undone since.
  const changed = (deck, t) => t.undoAt != null && (deck.undo?.length ?? 0) >= t.undoAt;

  // ---------- drawing ----------

  const thumbs = (list, all) => list.map(({ id: cid, n, sign }) => {
    const c = env.cardById(cid);
    if (!c) return null;
    return h('button', { type: 'button', class: `ask-card${c.landscape ? ' lying' : ''}${sign ? (sign === '+' ? ' in' : ' out') : ''}`, title: c.name, 'aria-label': `Enlarge: ${c.name}`, onclick: () => env.openViewer(all.map(x => ({ card: x })), all.indexOf(c)) },
      env.cardImg(c, { alt: '' }), sign ? h('b', {}, `${sign}${n}`) : null);
  });
  const known = ids => ids.map(env.cardById).filter(Boolean);
  const names = list => list.map(x => env.cardById(x.id)?.name ?? x.id).join(', ');

  function swapRow(t, i, open) {
    const s = t.a.swaps[i];
    const all = known([...s.out, ...s.in].map(x => x.id));
    const wide = s.out.length > 2 || s.in.length > 1;
    const out = s.out.length ? h('div', { class: `ask-side${!wide && s.out.length === 2 ? ' two' : ''}` }, thumbs(s.out.map(x => ({ ...x, sign: '−' })), all)) : null;
    const into = s.in.length ? h('div', { class: 'ask-side' }, thumbs(s.in.map(x => ({ ...x, sign: '+' })), all)) : null;
    const title = wide && s.title ? [s.title] : [out ? h('span', { class: 'muted' }, `${names(s.out)}${into ? ' › ' : ''}`) : null, into ? names(s.in) : null];
    return h('div', { class: `ask-swap${wide ? ' wide' : ''}${t.picked[i] ? '' : ' off'}` },
      h('div', { class: 'ask-cards' }, out, out && into ? h('span', { class: 'ask-arrow', 'aria-hidden': 'true' }, '›') : null, into),
      h('div', { class: 'ask-why' }, h('strong', {}, title), h('span', {}, s.why)),
      open ? h('input', { type: 'checkbox', class: 'ask-tick', checked: t.picked[i], 'aria-label': `Take this change: ${names([...s.out, ...s.in])}`, onchange: e => { t.picked[i] = e.target.checked; env.redraw(); } }) : null);
  }

  function swapActions(deck, t) {
    const picked = t.a.swaps.filter((_, i) => t.picked[i]);
    const r = trySwaps(env.db(), deck, picked);
    const label = picked.length ? changeLabel(r) : 'Change 0 cards';
    return h('div', { class: 'ask-actions ask-stick' },
      h('button', { type: 'button', class: 'publish', disabled: !picked.length || r.errors.length > 0, onclick: () => {
        env.change(r.cards);
        t.undoAt = deck.undo.length;
        t.changedText = changedLabel(r);
        env.redraw();
      } }, label),
      h('button', { type: 'button', class: 'ghost', onclick: () => { t.kept = true; env.redraw(); } }, 'Keep my deck'),
      r.errors.length ? h('span', { class: 'warn' }, `Not possible now. ${r.errors[0]}.`)
        : h('span', { class: 'muted' }, `${r.before === r.after ? 'Stays' : 'Makes it'} ${r.after} of ${DECK_SIZE}. Undo brings it back.`));
  }

  function answerOf(deck, t, isLast) {
    const { a } = t;
    const done = changed(deck, t);
    const open = isLast && !done && !t.kept;
    return [
      h('div', { class: 'ask-say' }, h('h3', {}, a.headline), a.text ? h('p', {}, a.text) : null),
      a.swaps.length ? h('div', { class: 'ask-swaps' }, a.swaps.map((_, i) => swapRow(t, i, open))) : null,
      t.leftOut ? h('p', { class: 'muted small' }, `${t.leftOut} more ${t.leftOut === 1 ? 'change was' : 'changes were'} left out: the deck rules do not allow ${t.leftOut === 1 ? 'it' : 'them'}.`) : null,
      a.points.length ? h('div', { class: 'ask-points' }, a.points.map(p => {
        const list = known(Array.isArray(p.cards) ? p.cards : []);
        return h('div', { class: 'ask-point' }, h('div', { class: 'ask-side' }, thumbs(list.map(c => ({ id: c.id })), list)),
          h('div', { class: 'ask-why' }, h('strong', {}, p.title), h('span', {}, p.text)));
      })) : null,
      !a.swaps.length ? null : open ? swapActions(deck, t)
        : done ? h('p', { class: 'ask-done ask-stick' }, `Done: ${t.changedText}. Undo brings the old deck back, Save keeps the new one.`)
          : t.kept ? h('p', { class: 'muted' }, 'You kept your deck.') : null,
    ];
  }

  function turnView(deck, t, isLast) {
    const said = h('p', { class: 'ask-q' }, t.q);
    if (t.state === 'done') return h('div', { class: 'ask-turn' }, said, answerOf(deck, t, isLast));
    if (t.state === 'late') return h('div', { class: 'ask-turn' }, said, h('div', { class: 'ask-say' },
      h('h3', {}, 'Claude is not available now'),
      h('p', {}, env.root() ? 'It works while Marko\'s computer is on. Random fill works without it.' : 'It needs the shared folder, or Card Studio through Marko\'s computer. Random fill works without it.')),
      h('div', { class: 'ask-actions' }, h('button', { type: 'button', class: 'ghost', onclick: () => ask(deck, t.q) }, 'Try again')));
    if (t.state === 'error') return h('div', { class: 'ask-turn' }, said, h('div', { class: 'ask-say' }, h('h3', {}, 'No answer this time'), h('p', {}, t.error)),
      h('div', { class: 'ask-actions' }, h('button', { type: 'button', class: 'ghost', onclick: () => ask(deck, t.q) }, 'Try again')));
    return h('div', { class: 'ask-turn' }, said, h('div', { class: 'ask-say' },
      h('h3', { role: 'status' }, 'Reading your deck…'), h('div', { class: 'ask-wait', 'aria-hidden': 'true' }, h('span')),
      h('p', { class: 'muted' }, 'You can keep building. The answer waits here.')),
      h('div', { class: 'ask-actions' }, h('button', { type: 'button', class: 'ghost', onclick: () => stop(helpOf(deck)) }, 'Stop')));
  }

  function start(deck) {
    if (deck.heroes.length !== 3) return h('div', { class: 'ask-start' }, h('h3', {}, 'Pick your three heroes first'), h('p', {}, 'Then Claude knows which cards it may use.'));
    return h('div', { class: 'ask-start' },
      h('h3', {}, 'What should this deck do?'),
      h('p', {}, 'Claude reads your three heroes, every card they may take and the rules. Ask in any language.'),
      h('div', { class: 'ask-chips' }, (cardCount(deck) ? ASK_FULL : ASK_EMPTY).map(q => h('button', { type: 'button', onclick: () => ask(deck, q) }, q))));
  }

  // The answers, in the place of the cards.
  function render(box, deck) {
    readUsage();
    const { turns } = helpOf(deck);
    box.replaceChildren(h('div', { class: 'ask' }, turns.length ? turns.map((t, i) => turnView(deck, t, i === turns.length - 1)) : start(deck)));
  }

  // The line to write in, below them. It stays the same element while the answers are drawn again, so typing is never cut.
  function renderBar(bar, deck, shown) {
    const help = helpOf(deck);
    bar.hidden = !shown || last(help)?.state === 'late' || deck.heroes.length !== 3;
    if (!bar.firstChild) {
      const input = h('input', { type: 'text', maxLength: MAX_QUESTION, placeholder: 'Ask about this deck…', 'aria-label': 'Ask about this deck', autocomplete: 'off',
        oninput: e => { helpOf(env.deck()).draft = e.target.value; } });
      bar.append(h('form', { onsubmit: e => { e.preventDefault(); ask(env.deck(), input.value); } }, input, h('button', { type: 'submit', class: 'primary' }, 'Ask')),
        h('p', {}, h('span', {}, 'Every change is checked against the deck rules.'), h('span', { class: 'ask-month' })));
    }
    const input = bar.querySelector('input');
    if (input.value !== help.draft) input.value = help.draft;
    bar.querySelector('button').disabled = busy(help);
    bar.querySelector('.ask-month').textContent = usage ? `This month $${usage.usd.toFixed(2)} of $${usage.limit}` : '';
  }

  return { render, renderBar };
}
