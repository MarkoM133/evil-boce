import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createDeckWorker, costOf, readRequest, MODEL } from '../server/deck-claude.mjs';
import { cleanSwaps, trySwaps, legalSwaps, changeLabel, changedLabel } from '../js/deck-ask.js';

// Made-up cards: three red heroes, twelve red Actions any of them takes, one blue card none of them may.
const hero = n => ({ id: `T1-00${n}`, name: `Hero ${n}`, type: 'Hero', color: 'Red', stats: { hp: 10, dmg: 3, pwr: 2000, rng: 2, kb: 3 }, traits: ['General'], text: '' });
const card = (id, name, color = 'Red', type = 'Action') => ({ id, name, type, color, cost: 2, bonus: { pwr: 1000 }, traits: ['General'], text: 'Battle Phase:' });
const DB = { version: 1, cards: [hero(1), hero(2), hero(3), ...Array.from({ length: 12 }, (_, i) => card(`T1-1${String(i).padStart(2, '0')}`, `Card ${i}`)), card('T1-200', 'Blue Card', 'Blue'), card('T1-201', 'Helper', 'Red', 'Assist')] };
const HEROES = ['T1-001', 'T1-002', 'T1-003'];
const FULL = Object.fromEntries(Array.from({ length: 10 }, (_, i) => [`T1-1${String(i).padStart(2, '0')}`, 4]));
const deck = { heroes: HEROES, cards: FULL };
const swap = (out, into, why = 'better') => ({ title: '', out: out.map(([id, n]) => ({ id, n })), in: into.map(([id, n]) => ({ id, n })), why });

test('a change to a deck: what it makes, and what the deck rules do not allow', () => {
  const good = trySwaps(DB, deck, [swap([['T1-100', 2]], [['T1-110', 2]])]);
  assert.deepEqual(good.errors, []);
  assert.equal(good.after, 40);
  assert.equal(good.cards['T1-100'], 2);
  assert.equal(good.cards['T1-110'], 2);
  assert.equal(FULL['T1-100'], 4, 'the deck itself is not touched');
  assert.match(trySwaps(DB, deck, [swap([['T1-100', 2]], [['T1-200', 2]])]).errors[0], /Blue Card/);
  assert.match(trySwaps(DB, deck, [swap([['T1-100', 1]], [['T1-101', 1]])]).errors[0], /at most 4/);
  assert.match(trySwaps(DB, deck, [swap([], [['T1-110', 1]])]).errors[0], /41 cards/);
  assert.match(trySwaps(DB, deck, [swap([['T1-110', 1]], [])]).errors[0], /not in the deck any more/);
  // A deck that is still being built may stay short.
  assert.deepEqual(trySwaps(DB, { heroes: HEROES, cards: {} }, [swap([], [['T1-110', 2]])]).errors, []);
});

test('swaps from Claude are cleaned, and those that cannot go together are left out', () => {
  assert.deepEqual(cleanSwaps(DB, [swap([['T1-100', 1], ['T1-100', 1], ['nope', 3]], [['T1-110', 2.7]]), swap([['nope', 1]], []), null]),
    [swap([['T1-100', 2]], [['T1-110', 2]])]);
  const list = [swap([['T1-100', 2]], [['T1-110', 2]]), swap([['T1-101', 2]], [['T1-200', 2]]), swap([['T1-102', 1]], [['T1-111', 1]])];
  assert.deepEqual(legalSwaps(DB, deck, list), [list[0], list[2]]);
  assert.equal(changeLabel({ added: 3, removed: 3 }), 'Change 3 cards');
  assert.equal(changeLabel({ added: 1, removed: 0 }), 'Add 1 card');
  assert.equal(changeLabel({ added: 0, removed: 2 }), 'Remove 2 cards');
  assert.equal(changedLabel({ added: 1, removed: 1 }), '1 card changed');
  assert.equal(changedLabel({ added: 40, removed: 0 }), '40 cards added');
});

// A fake client: gives the answers one after another and keeps what it was asked.
function fakeClient(...answers) {
  const calls = [];
  return { calls, beta: { messages: { create: async p => {
    calls.push(structuredClone(p));
    const a = answers[Math.min(calls.length, answers.length) - 1];
    return { model: MODEL, stop_reason: 'end_turn', usage: { input_tokens: 1000, output_tokens: 1000 }, content: [{ type: 'text', text: JSON.stringify(a) }], ...a.msg };
  } } } };
}
const answer = (swaps = [], extra = {}) => ({ headline: 'Short.', text: '', swaps, points: [], ...extra });

const NOW = new Date('2026-12-27T12:00:00.000Z');
const FILE = 'abcdefgh12.json';
async function folder(req = {}, file = FILE) {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'eb-deck-'));
  for (const d of ['deck-requests', 'rules']) await fs.mkdir(path.join(dir, 'data', d), { recursive: true });
  await fs.writeFile(path.join(dir, 'data', 'cards.json'), JSON.stringify(DB));
  await fs.writeFile(path.join(dir, 'data', 'rules', 'rules.md'), 'Energy is claimed.');
  await fs.writeFile(path.join(dir, 'data', 'deck-requests', file), JSON.stringify({ q: 'What should I cut?', at: '2026-12-27T11:59:50.000Z', ...deck, turns: [], ...req }));
  return dir;
}
const read = async (dir, name = FILE) => JSON.parse(await fs.readFile(path.join(dir, 'data', 'deck-claude', name), 'utf8'));
const worker = (dir, client, extra = {}) => createDeckWorker({ drive: dir, client, log: () => {}, now: () => NOW, ...extra });

test('a question gets its answer, with the cards and rules cached and the cost of the month kept', async () => {
  const dir = await folder();
  const client = fakeClient(answer([swap([['T1-100', 2]], [['T1-110', 2]])]));
  await worker(dir, client).tick();
  const res = await read(dir);
  assert.equal(res.askedAt, '2026-12-27T11:59:50.000Z');
  assert.equal(res.working, undefined);
  assert.equal(res.swaps.length, 1);
  assert.deepEqual(res.month, { usd: 0.012, limit: 10 });
  const [p] = client.calls;
  assert.equal(p.model, 'claude-sonnet-5-6');
  assert.equal(p.system[0].cache_control.type, 'ephemeral');
  assert.match(p.system[0].text, /Energy is claimed/);
  assert.match(p.system[0].text, /T1-100 Card 0 \| Action, Red, cost 2 \| \+1000 Power/);
  assert.match(p.messages[0].content, /T1-110 Card 10/);
  assert.doesNotMatch(p.messages[0].content, /Blue Card/, 'a card these heroes may not take is not offered');
  assert.match(p.messages[0].content, /40 of 40 cards/);
  assert.deepEqual(await fs.readdir(path.join(dir, 'data', 'deck-requests')), []);
});

test('a proposal the rules do not allow goes back once; what still is not legal is left out', async () => {
  const bad = answer([swap([['T1-100', 2]], [['T1-110', 2]]), swap([['T1-101', 2]], [['T1-200', 2]])]);
  let dir = await folder();
  let client = fakeClient(bad, answer([swap([['T1-101', 2]], [['T1-111', 2]])]));
  await worker(dir, client).tick();
  assert.equal(client.calls.length, 2);
  assert.match(client.calls[1].messages.at(-1).content, /Blue Card/);
  assert.equal((await read(dir)).swaps[0].in[0].id, 'T1-111');

  dir = await folder();
  client = fakeClient(bad);
  await worker(dir, client).tick();
  assert.equal(client.calls.length, 2, 'never asked a third time');
  const res = await read(dir);
  assert.equal(res.swaps.length, 1);
  assert.equal(res.leftOut, 1);
});

test('a full deck that would fall short of 40 goes back too', async () => {
  const dir = await folder();
  const client = fakeClient(answer([swap([['T1-100', 2]], [['T1-110', 1]])]), answer([swap([['T1-100', 2]], [['T1-110', 2]])]));
  await worker(dir, client).tick();
  assert.match(client.calls[1].messages.at(-1).content, /39 cards, not 40/);
  assert.equal((await read(dir)).swaps[0].in[0].n, 2);
});

test('the conversation goes along, with what the player did with the changes', async () => {
  const dir = await folder({ q: 'And now?', turns: [{ q: 'What should I cut?', a: answer([swap([['T1-100', 2]], [['T1-110', 2]])]), done: 'changed' }] });
  const client = fakeClient(answer());
  await worker(dir, client).tick();
  const { messages } = client.calls[0];
  assert.deepEqual(messages.map(m => m.role), ['user', 'assistant', 'user']);
  assert.match(messages[0].content, /What should I cut\?/);
  assert.match(messages[2].content, /made the changes[\s\S]*And now\?/);
});

test('over the monthly limit nothing is asked; a new month starts from zero', async () => {
  const dir = await folder();
  await fs.mkdir(path.join(dir, 'data', 'deck-claude'), { recursive: true });
  const usage = path.join(dir, 'data', 'deck-claude', 'usage.json');
  await fs.writeFile(usage, JSON.stringify({ month: '2026-12', usd: 10 }));
  const client = fakeClient(answer());
  await worker(dir, client).tick();
  assert.equal(client.calls.length, 0);
  assert.match((await read(dir)).error, /used up/);
  const next = await folder();
  await fs.mkdir(path.join(next, 'data', 'deck-claude'), { recursive: true });
  await fs.writeFile(path.join(next, 'data', 'deck-claude', 'usage.json'), JSON.stringify({ month: '2026-11', usd: 10 }));
  await worker(next, client).tick();
  assert.equal((await read(next)).month.usd, 0.012);
});

test('a refusal is answered with an error; an answer out of form is asked once more', async () => {
  let dir = await folder();
  await worker(dir, fakeClient(answer([], { msg: { stop_reason: 'refusal', content: [] } }))).tick();
  assert.match((await read(dir)).error, /declined/);
  dir = await folder();
  const client = fakeClient(answer([], { msg: { stop_reason: 'schema_enforcement_failed', content: [] } }), answer());
  await worker(dir, client).tick();
  assert.equal((await read(dir)).headline, 'Short.');
});

test('old, broken and foreign questions are dropped without asking', async () => {
  const client = fakeClient(answer());
  for (const [req, file] of [[{ at: '2026-12-27T11:00:00.000Z' }, FILE], [{ heroes: ['T1-001'] }, FILE], [{ q: '  ' }, FILE], [{}, 'usage.json']]) {
    const dir = await folder(req, file);
    await worker(dir, client).tick();
    assert.deepEqual(await fs.readdir(path.join(dir, 'data', 'deck-requests')), []);
    await assert.rejects(fs.access(path.join(dir, 'data', 'deck-claude')));
  }
  assert.equal(client.calls.length, 0);
  assert.equal(readRequest(DB, { q: 'x'.repeat(5000), at: 'x', ...deck }).q.length, 600);
});

test('what an answer costs', () => {
  assert.equal(costOf('claude-sonnet-5-6', { input_tokens: 1e6, output_tokens: 1e6, cache_creation_input_tokens: 1e6, cache_read_input_tokens: 1e6 }), 14.6);
  assert.equal(costOf('claude-opus-5-5', { output_tokens: 1e6 }), 20);
});
