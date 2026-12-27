// Dizajn paket za dizajnerski chat (Marko 2026-11-07): docs/private/dizajn-paket.md.
// Karte (po setu i heroju) i brojke za balans generiraju se iz objavljene baze (data/cards.json u
// zajedničkom folderu); sažetak pravila piše se ručno u samoj datoteci između oznaka RUCNO i ostaje
// pri svakom osvježavanju. Pravila i karte nikad ne idu u git: skripta ih samo čita i piše u docs/private.
// Pokreni nakon svake Objave i na kraju sesije: npm run design-pack
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { firstTag, GENERAL, HEROES, TRAIT, heroAliases, norm } from '../js/tags.js';
import { combosOf, isCombo } from '../js/combo.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const MANUAL_START = '<!-- RUCNO:POCETAK (ovaj dio piše se ručno; skripta ga ne dira) -->';
export const MANUAL_END = '<!-- RUCNO:KRAJ -->';
const STAT_KEYS = [['hp', 'HP'], ['dmg', 'DMG'], ['pwr', 'PWR'], ['rng', 'RNG'], ['kb', 'KB']];
const BONUS_NAMES = { pwr: 'Power', dmg: 'DMG', hp: 'HP', rng: 'Range', kb: 'Knockback' };

const colorOf = c => (c.color === 'None' ? `Colorless${c.bonusColors?.length ? ` (bonus: ${c.bonusColors.join(' / ')})` : ''}` : c.color);
const statLine = s => STAT_KEYS.map(([k, l]) => `${l} ${s?.[k] ?? '–'}`).join(' · ');
const bonusLine = b => Object.entries(b ?? {}).filter(([, v]) => v).map(([k, v]) => `${v > 0 ? '+' : ''}${v} ${BONUS_NAMES[k] ?? k}`).join(', ');
const setOf = c => String(c.id).split('-')[0];

// Tekst karte: ručni prijelomi unutar rečenice postaju razmak, novi efekt (iza . ili :) novi redak.
export function cardText(text) {
  const lines = String(text ?? '').split('\n').map(l => l.trim()).filter(Boolean);
  let out = '';
  for (const l of lines) out += !out ? l : /[.:!?]$/.test(out) ? `\n${l}` : ` ${l}`;
  return out;
}

export function cardBlock(c, cards = []) {
  const head = [`**${c.id} ${c.name}**`, c.type];
  if (c.token) head.push('Token');
  if (c.subtype) head.push(c.subtype);
  if (isCombo(c) && c.comboKind) head.push({ team: 'Team', table: 'Table' }[c.comboKind] ?? 'Solo');
  if (c.color) head.push(colorOf(c));
  if (c.type === 'Evolution') head.push(`razina ${c.evo ?? 1}`, `baza ${c.hero ?? '?'}`);
  if (c.tempTurns) head.push(`Temporary ${c.tempTurns}`);
  if (c.cost != null && c.type !== 'Hero') head.push(`cost ${c.cost}`);
  const rows = [`- ${head.join(' · ')}`];
  if (c.type === 'Hero' || c.type === 'Evolution') rows.push(`  Statsi: ${statLine(c.stats)}${c.wt ? ` · WT ${c.wt}` : ''}`);
  const bonus = bonusLine(c.bonus);
  if (bonus) rows.push(`  Bonus kvadratići: ${bonus}`);
  const tags = c.traits ?? [];
  if (tags.length) rows.push(`  Tagovi: ${tags.map((t, i) => (i === 0 ? `**${t}** (prvi)` : t)).join(' / ')}`);
  if (c.aliases?.length) rows.push(`  Aliasi: ${c.aliases.join(', ')}`);
  if (c.abilityNames?.filter(Boolean).length) rows.push(`  Ability: ${c.abilityNames.filter(Boolean).join(' · ')}`);
  if (c.terrain) rows.push(`  Teren: ${c.terrain}`);
  if (isCombo(c)) {
    const names = (c.ingredients ?? []).map(id => { const x = cards.find(k => k.id === id); return x ? `${x.name} (${id})` : id; });
    rows.push(`  Sastojci: ${names.join(' + ')} · ${c.comboKind === 'table' ? `cijena ${c.extraCost ?? 0}` : `dodatno +${c.extraCost ?? 0} energije`} · uvedeno u ${c.introducedIn || '?'}`);
  }
  const inCombos = combosOf(cards, c.id);
  if (inCombos.length) rows.push(`  Combo (iskra uz kod): ${inCombos.map(x => `${x.id} ${x.name}`).join(', ')}`);
  // A stage's terrain line is the Teren field above (the card prints it under the text).
  const text = cardText(c.type === 'Stage' ? String(c.text ?? '').replace(/^s*Terrain:.*$/gim, '') : c.text);
  if (text) rows.push(...text.split('\n').map((l, i) => `  ${i ? '' : 'Tekst: '}${l}`.replace(/^ {2}(?!Tekst)/, '        ')));
  return rows.join('\n');
}

// Grupe jednog seta: heroji (s evolucijama i kartama čiji ih prvi tag imenuje), pa karte s tagom heroja, pa General.
export function groupSet(db, setCards) {
  const heroes = setCards.filter(c => c.type === 'Hero').sort((a, b) => a.id.localeCompare(b.id));
  const used = new Set();
  const groups = [];
  for (const h of heroes) {
    const own = [h];
    used.add(h.id);
    for (const e of db.cards.filter(c => c.type === 'Evolution' && !c.deleted && norm(c.hero) === norm(h.name))) { own.push(e); used.add(e.id); }
    for (const c of setCards) {
      if (used.has(c.id) || c.type === 'Hero' || c.type === 'Evolution') continue;
      const k = firstTag(db, c);
      if (k.kind === HEROES && k.heroes[0] === h.name) { own.push(c); used.add(c.id); }
    }
    groups.push({ title: `${h.name} (${h.color})`, cards: own });
  }
  const rest = setCards.filter(c => !used.has(c.id));
  const byKey = new Map();
  for (const c of rest) {
    const k = firstTag(db, c);
    const key = k.kind === TRAIT ? `Tag ${k.trait}` : k.kind === GENERAL ? 'General' : k.kind === HEROES ? `${k.heroes.join(' & ')}` : `Nevažeći prvi tag (${k.tag || 'bez taga'})`;
    if (!byKey.has(key)) byKey.set(key, []);
    byKey.get(key).push(c);
  }
  for (const [title, cards] of [...byKey.entries()].sort((a, b) => a[0].localeCompare(b[0]))) groups.push({ title, cards });
  return groups;
}

const avg = xs => (xs.length ? xs.reduce((s, x) => s + x, 0) / xs.length : 0);
const fmt = x => (Number.isInteger(x) ? String(x) : x.toFixed(1));

export function balanceSection(db, sets = []) {
  const live = db.cards.filter(c => !c.deleted);
  const order = c => { const i = sets.findIndex(x => x.code === setOf(c)); return i < 0 ? 99 : i; };
  const out = [];
  const heroes = live.filter(c => c.type === 'Hero');
  const statTable = (list, extra = []) => {
    const rows = ['| Karta | ' + [...extra.map(e => e[0]), ...STAT_KEYS.map(s => s[1]), 'WT'].join(' | ') + ' |', '|' + '---|'.repeat(extra.length + STAT_KEYS.length + 2)];
    for (const c of list) rows.push(`| ${c.name} | ${[...extra.map(e => e[1](c)), ...STAT_KEYS.map(([k]) => c.stats?.[k] ?? '–'), c.wt ?? '–'].join(' | ')} |`);
    const nums = k => list.map(c => Number(c.stats?.[k])).filter(Number.isFinite);
    rows.push(`| *raspon (prosjek)* | ${[...extra.map(() => ''), ...STAT_KEYS.map(([k]) => { const n = nums(k); return n.length ? `${Math.min(...n)}–${Math.max(...n)} (${fmt(avg(n))})` : '–'; }), ''].join(' | ')} |`);
    return rows.join('\n');
  };
  out.push('### Heroji', '', statTable(heroes.sort((a, b) => order(a) - order(b) || a.id.localeCompare(b.id, undefined, { numeric: true })), [['Boja', c => c.color]]), '');
  const evos = live.filter(c => c.type === 'Evolution');
  if (evos.length) out.push('### Evolucije', '', statTable(evos, [['Baza', c => c.hero ?? '?'], ['Razina', c => c.evo ?? 1], ['Cost', c => c.cost ?? '–']]), '');
  // Koliko karata ima koji heroj (prvi tag ga imenuje); cilj je 8 po heroju.
  out.push('### Karte po heroju (prvi tag imenuje heroja; cilj 8)', '', '| Heroj | Boja | Svoje karte | Evolucije |', '|---|---|---|---|');
  for (const h of heroes) {
    const own = live.filter(c => !['Hero', 'Evolution', 'Stage', 'Core'].includes(c.type) && firstTag(db, c).kind === HEROES && firstTag(db, c).heroes.includes(h.name)).length;
    const ev = evos.filter(e => norm(e.hero) === norm(h.name)).length;
    out.push(`| ${h.name} | ${h.color} | ${own} | ${ev} |`);
  }
  out.push('');
  // Cost i bonus kvadratići po tipu.
  const playable = live.filter(c => ['Action', 'Equipment', 'Assist'].includes(c.type));
  out.push('### Cost po tipu (Action, Equipment, Assist)', '', '| Tip | Cost 0 | 1 | 2 | 3 | 4 | 5+ | Ukupno |', '|---|---|---|---|---|---|---|---|');
  for (const t of ['Action', 'Equipment', 'Assist']) {
    const list = playable.filter(c => c.type === t);
    const at = n => list.filter(c => (n === 5 ? (c.cost ?? 0) >= 5 : (c.cost ?? 0) === n)).length;
    out.push(`| ${t} | ${[0, 1, 2, 3, 4, 5].map(at).join(' | ')} | ${list.length} |`);
  }
  out.push('', '### Bonus kvadratići po costu (karte koje ih imaju)', '', '| Cost | Karte | Prosjek Power | Prosjek DMG | Prosjek KB |', '|---|---|---|---|---|');
  const boxed = playable.filter(c => Object.values(c.bonus ?? {}).some(Boolean));
  for (const cost of [...new Set(boxed.map(c => c.cost ?? 0))].sort((a, b) => a - b)) {
    const list = boxed.filter(c => (c.cost ?? 0) === cost);
    const a = k => fmt(avg(list.map(c => Number(c.bonus?.[k] ?? 0))));
    out.push(`| ${cost} | ${list.map(c => c.name).join(', ')} | ${a('pwr')} | ${a('dmg')} | ${a('kb')} |`);
  }
  out.push('', '### Karte po boji', '', '| Boja | Action | Equipment | Assist | Evolution |', '|---|---|---|---|---|');
  for (const col of [...new Set(live.filter(c => !['Stage', 'Core', 'Hero', 'Combo'].includes(c.type)).map(c => c.color))].sort()) {
    const n = t => live.filter(c => c.type === t && c.color === col).length;
    out.push(`| ${col === 'None' ? 'Colorless' : col} | ${n('Action')} | ${n('Equipment')} | ${n('Assist')} | ${n('Evolution')} |`);
  }
  return out.join('\n');
}

// Nacrti iz Card Studija (Marko 2026-11-30): karte koje još nisu objavljene, da ih dizajnerski chat vidi prije Objave.
// Vraća bazu s nacrtima preko objavljenih karata, nove karte i objavljene karte kojima nacrt mijenja nešto za igru.
const DRAFT_SHOWN = ['name', 'type', 'token', 'subtype', 'color', 'bonusColors', 'cost', 'stats', 'bonus', 'evo', 'hero', 'tempTurns', 'wt', 'traits', 'aliases', 'abilityNames', 'text', 'terrain', 'ingredients', 'extraCost', 'comboKind'];
const DRAFT_META = ['who', 'updated', 'status', 'new'];
export function draftView(db, drafts = {}) {
  const over = (c, d) => { const n = { ...c }; for (const [k, v] of Object.entries(d)) { if (DRAFT_META.includes(k)) continue; if (v == null) delete n[k]; else n[k] = v; } return n; };
  const same = (a, b) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
  const ready = d => d?.status === 'done';
  const fresh = [];
  const changed = [];
  const cards = db.cards.map(c => {
    const d = drafts[c.id];
    if (!d || c.deleted) return c;
    const n = over(c, d);
    const fields = DRAFT_SHOWN.filter(k => !same(n[k], c[k]));
    if (n.deleted && !c.deleted) fields.push('deleted');
    if (fields.length) changed.push({ card: n, fields, ready: ready(d) });
    return n;
  });
  const ids = new Set(db.cards.map(c => c.id));
  for (const [id, d] of Object.entries(drafts)) {
    if (ids.has(id) || d.deleted) continue;
    const n = over({ id }, d);
    fresh.push({ card: n, ready: ready(d) });
    cards.push(n);
  }
  return { db: { ...db, cards }, fresh, changed };
}

// Odjeljak s nacrtima: nove karte po setu (Stage i Combo po setu u kojem su uvedeni), pa izmjene objavljenih.
export function draftSection(db, drafts, sets = []) {
  const v = draftView(db, drafts);
  if (!v.fresh.length && !v.changed.length) return '';
  const all = v.db.cards.filter(c => !c.deleted);
  const setName = code => sets.find(s => s.code === code)?.name ?? code;
  const home = c => (['Stage', 'Combo'].includes(c.type) ? (c.introducedIn || setOf(c)) : setOf(c));
  const byId = (a, b) => a.card.id.localeCompare(b.card.id, undefined, { numeric: true });
  const mark = x => (x.ready ? ' · *Ready*' : '');
  const out = ['## 2a. Nacrti u Card Studiju (nisu objavljeni)', '', 'Karte i izmjene koje čekaju Objavu: nisu u igri i mogu se još mijenjati. Bez oznake su Not ready; *Ready* znači da ih je Marko potvrdio za iduću Objavu. Brojke za balans (odjeljak 3) ih ne broje.', ''];
  const codes = [...new Set(v.fresh.map(x => home(x.card)))].sort((a, b) => (sets.findIndex(s => s.code === a) - sets.findIndex(s => s.code === b)) || a.localeCompare(b));
  for (const code of codes) {
    const list = v.fresh.filter(x => home(x.card) === code).sort(byId);
    out.push(`### Novo u setu ${code}: ${setName(code)} (${list.length})`, '', ...list.map(x => cardBlock(x.card, all).replace(/^(- .*)$/m, `$1${mark(x)}`)), '');
  }
  if (v.changed.length) {
    out.push(`### Izmjene objavljenih karata (${v.changed.length})`, '', 'Karta kakva bi bila nakon Objave; redak Mijenja kaže koja se polja razlikuju od objavljene.', '');
    for (const x of v.changed.sort(byId)) out.push(x.fields.includes('deleted') ? `- **${x.card.id} ${x.card.name}** · briše se${mark(x)}` : `${cardBlock(x.card, all).replace(/^(- .*)$/m, `$1${mark(x)}`)}\n  Mijenja: ${x.fields.join(', ')}`);
    out.push('');
  }
  return out.join('\n');
}

export function buildPack({ db, sets, gameVersion, manual, drafts = null, now = new Date() }) {
  const live = db.cards.filter(c => !c.deleted);
  const setName = code => sets.find(s => s.code === code)?.name ?? code;
  const parts = [
    '# Evil Boće – dizajn paket',
    '',
    `Generirano ${now.toISOString().slice(0, 10)} iz objavljene baze: karte verzija ${db.version}, ${live.length} karata, igra ${gameVersion}. Karte i brojke osvježava Claude Code (\`npm run design-pack\`) nakon svake Objave i na kraju sesije; sažetak pravila je ručni.`,
    '',
    '## 1. Pravila igre (sažetak)',
    '',
    MANUAL_START,
    manual?.trim() ? manual.trim() : '_(Sažetak pravila još nije upisan.)_',
    MANUAL_END,
    '',
    '## 2. Karte',
    '',
    'Po setu, unutar seta po heroju: heroj, njegove evolucije i karte čiji ga prvi tag imenuje; zatim karte kojima je prvi tag tag heroja (Tag …) ili General. **Podebljan tag** je prvi tag (tko kartu smije igrati). Statsi heroja su HP · DMG · PWR · RNG · KB (+ WT, težina kuglice). Bonus kvadratići su statsi koje Action daje sam od sebe kad se odigra.',
    '',
  ];
  const codes = [...new Set(live.filter(c => !['Stage', 'Core', 'Combo'].includes(c.type)).map(setOf))].sort((a, b) => (sets.findIndex(s => s.code === a) - sets.findIndex(s => s.code === b)) || a.localeCompare(b));
  for (const code of codes) {
    const setCards = live.filter(c => setOf(c) === code && !['Stage', 'Core', 'Combo'].includes(c.type)).sort((a, b) => a.id.localeCompare(b.id, undefined, { numeric: true }));
    parts.push(`### Set ${code}: ${setName(code)} (${setCards.length} karata)`, '');
    for (const g of groupSet(db, setCards)) parts.push(`#### ${g.title}`, '', ...g.cards.map(c => cardBlock(c, live)), '');
  }
  const stages = live.filter(c => c.type === 'Stage').sort((a, b) => a.id.localeCompare(b.id, undefined, { numeric: true }));
  parts.push(`### Stageovi (${stages.length})`, '', ...stages.map(c => cardBlock(c, live)), '');
  const combos = live.filter(isCombo).sort((a, b) => a.id.localeCompare(b.id, undefined, { numeric: true }));
  if (combos.length) parts.push(`### Combo karte (${combos.length})`, '', 'Dvije karte (Action ili Assist) odigrane za dva tvoja heroja u istom battleu (dvije iste karte smije i jedan heroj): obje se razriješe, pa igrač smije platiti dodatnu energiju (+X) i Combo karta dođe povrh njih, za oba heroja. Ne idu u deck ni u pakete.', '', ...combos.map(c => cardBlock(c, live)), '');
  const cores = live.filter(c => c.type === 'Core').sort((a, b) => a.id.localeCompare(b.id, undefined, { numeric: true }));
  parts.push(`### Coreovi (${cores.length})`, '', ...cores.map(c => `- **${c.id} ${c.name}** · ${c.traits?.[0] ?? '?'}${bonusLine(c.bonus) ? ` · ${bonusLine(c.bonus)}` : ''}`), '');
  const waiting = drafts ? draftSection(db, drafts, sets) : '';
  if (waiting) parts.push(waiting);
  parts.push('## 3. Brojke za balans', '', balanceSection(db, sets), '');
  return parts.join('\n');
}

// Ručni dio postojeće datoteke (između oznaka), ili prazno.
export function manualPart(existing) {
  const a = existing.indexOf(MANUAL_START);
  const z = existing.indexOf(MANUAL_END);
  return a >= 0 && z > a ? existing.slice(a + MANUAL_START.length, z) : '';
}

function main() {
  const cfg = JSON.parse(fs.readFileSync(path.join(ROOT, 'server', 'config.local.json'), 'utf8'));
  const drive = cfg.driveFolder ?? cfg.drive;
  const read = (p, fb) => { try { return JSON.parse(fs.readFileSync(path.join(drive, p), 'utf8')); } catch { return fb; } };
  const db = read('data/cards.json', null);
  if (!db) throw new Error(`No data/cards.json in ${drive}`);
  const sets = read('data/sets/sets.json', { sets: [] }).sets ?? [];
  const godot = fs.readFileSync(path.join(ROOT, 'game', 'project.godot'), 'utf8');
  const gameVersion = /config\/version="([^"]+)"/.exec(godot)?.[1] ?? '?';
  const out = path.join(ROOT, 'docs', 'private', 'dizajn-paket.md');
  const manual = fs.existsSync(out) ? manualPart(fs.readFileSync(out, 'utf8')) : '';
  const drafts = read('data/editor/drafts.json', { cards: {} }).cards ?? {};
  fs.writeFileSync(out, buildPack({ db, sets, gameVersion, manual, drafts }));
  console.log(`${path.relative(ROOT, out)}: cards v${db.version}, ${db.cards.filter(c => !c.deleted).length} cards, game ${gameVersion}`);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
