// Izvor podataka za app: Drive folder (File System Access, računalo) ili lokalni server (mobitel preko Tailscalea).
// Oba imaju isto sučelje za bazu karata, slike i deckove; uvoz i Objava postoje samo u folderu.
import { emptyDb, emptyChangelog, normalizeDb, thumbName, CHANGELOG_PATH } from './importer.js';
import * as fs from './fsdir.js';
import { RULES_PATH } from './rules.js';
import { TERMS_PATH } from './terms.js';
import { PORTRAITS_PATH, emptyPortraits } from './portraits.js';

export class ConflictError extends Error {
  constructor(current) {
    super('The deck was changed on another device in the meantime.');
    this.current = current;
  }
}

function summary(slug, d) {
  return {
    slug,
    name: d.name,
    heroes: d.heroes ?? [],
    cards: d.cards ?? {},
    count: Object.values(d.cards ?? {}).reduce((s, n) => s + n, 0),
    catalogVersion: d.catalogVersion ?? 0,
    rev: d.rev ?? 0,
    updated: d.updated ?? null,
  };
}

// Kako igra čita tekst karata (piše ga game/tools/fx_proposals.gd), za karticu Effect.
const FX_PROPOSALS_PATH = 'data/fx-proposals.json';
// Popis traitova za pravilo prvog taga (kartica Traits; igra ga čita isto).
export const TRAITS_PATH = 'data/traits.json';
export const emptyTraits = () => ({ version: 1, traits: [] });

// ---------- server ----------

export async function probeServer() {
  try {
    const r = await fetch('api/info', { cache: 'no-store' });
    if (!r.ok) return null;
    const info = await r.json();
    return typeof info.version === 'number' ? info : null;
  } catch {
    return null;
  }
}

async function json(r) {
  const body = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(body.error || `Server returned ${r.status}`);
  return body;
}

export function serverStore(info) {
  return {
    kind: 'server',
    name: info.folder,
    canImport: false,
    // Server koji smije spremati (mobitel, 2026-11-05): editor piše kroz njega; Publish i Import ostaju na računalu.
    root: info.writable ? fs.remoteRoot(info.folder) : undefined,
    async readDb() {
      const r = await fetch('data/cards.json', { cache: 'no-store' });
      if (r.status === 404) return emptyDb();
      return normalizeDb(await json(r));
    },
    async readChangelog() {
      const r = await fetch(CHANGELOG_PATH, { cache: 'no-store' });
      return r.ok ? r.json() : emptyChangelog();
    },
    // Izvještaj igre o efektima karata; null ako ga nema.
    async readFxProposals() {
      const r = await fetch(FX_PROPOSALS_PATH, { cache: 'no-store' });
      return r.ok ? r.json() : null;
    },
    // The players' rules (Rules page); null when the folder has none.
    async readRules() {
      const r = await fetch(RULES_PATH, { cache: 'no-store' }).catch(() => null);
      return r?.ok ? r.text() : null;
    },
    async readTraits() {
      const r = await fetch(TRAITS_PATH, { cache: 'no-store' }).catch(() => null);
      return r?.ok ? r.json() : emptyTraits();
    },
    // Words › Terms (the rule terms); null while there is none.
    async readTerms() {
      const r = await fetch(TERMS_PATH, { cache: 'no-store' }).catch(() => null);
      return r?.ok ? r.json().catch(() => null) : null;
    },
    // The heroes' portrait frames (Card editor › Portraits), for the row at the top and the deck list.
    async readPortraits() {
      const r = await fetch(PORTRAITS_PATH, { cache: 'no-store' }).catch(() => null);
      return r?.ok ? r.json() : emptyPortraits();
    },
    // Datoteka iz data/ (npr. sprites/OP1-001.1a2b3c4d.png).
    async dataUrl(path) {
      return `data/${path}`;
    },
    // thumb: URL sličice; ako je nema na serveru, pozivatelj padne na punu sliku (onerror).
    async imageUrl(card, { thumb = false, large = false } = {}) {
      if (!card.image) return null;
      return thumb || large ? `data/${thumb ? 'thumbs' : 'large'}/${thumbName(card)}` : `data/${card.image}`;
    },
    async listDecks() {
      return json(await fetch('api/decks', { cache: 'no-store' }));
    },
    // Sažeci odigranih partija iz stats/ (kartica Balance).
    async listStats() {
      return json(await fetch('api/stats', { cache: 'no-store' }));
    },
    async readDeck(slug) {
      return json(await fetch(`api/decks/${slug}`, { cache: 'no-store' }));
    },
    async saveDeck(slug, deck, baseRev) {
      const r = await fetch(`api/decks/${slug}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json', 'If-Match': String(baseRev) },
        body: JSON.stringify(deck),
      });
      if (r.status === 409) throw new ConflictError((await r.json()).current);
      return json(r);
    },
    async deleteDeck(slug, baseRev) {
      const r = await fetch(`api/decks/${slug}`, { method: 'DELETE', headers: { 'If-Match': String(baseRev) } });
      if (r.status === 409) throw new ConflictError((await r.json()).current);
      return json(r);
    },
  };
}

// ---------- Drive folder ----------

export function folderStore(root) {
  const urls = new Map();
  const readJson = async p => {
    const t = await fs.readText(root, p);
    return t ? JSON.parse(t) : null;
  };
  return {
    kind: 'folder',
    name: root.name,
    canImport: true,
    root,
    async readDb() {
      return normalizeDb((await readJson('data/cards.json')) ?? emptyDb());
    },
    async readChangelog() {
      return (await readJson(CHANGELOG_PATH)) ?? emptyChangelog();
    },
    async readFxProposals() {
      return readJson(FX_PROPOSALS_PATH);
    },
    async readRules() {
      return (await fs.readText(root, RULES_PATH)) || null;
    },
    async readTraits() {
      return (await readJson(TRAITS_PATH)) ?? emptyTraits();
    },
    async readTerms() {
      return (await readJson(TERMS_PATH).catch(() => null)) ?? null;
    },
    async readPortraits() {
      return (await readJson(PORTRAITS_PATH)) ?? emptyPortraits();
    },
    async dataUrl(path) {
      const full = `data/${path}`;
      // Samo nađene datoteke se pamte: ona koju Syncthing donese kasnije se vidi pri idućem pozivu.
      if (!urls.get(full)) {
        const f = await fs.getFile(root, full);
        urls.set(full, f ? URL.createObjectURL(f) : null);
      }
      return urls.get(full);
    },
    // thumb: sličica ako postoji, inače null (pozivatelj uzme punu sliku).
    async imageUrl(card, { thumb = false, large = false } = {}) {
      if (!card.image) return null;
      const path = thumb || large ? `data/${thumb ? 'thumbs' : 'large'}/${thumbName(card)}` : `data/${card.image}`;
      if (!urls.has(path)) {
        const f = await fs.getFile(root, path);
        urls.set(path, f ? URL.createObjectURL(f) : null);
      }
      return urls.get(path);
    },
    dropImageUrls() {
      for (const u of urls.values()) if (u) URL.revokeObjectURL(u);
      urls.clear();
    },
    async listStats() {
      const out = [];
      for (const n of await fs.listFileNames(root, 'stats')) {
        if (!n.endsWith('.json')) continue;
        try {
          const m = await readJson(`stats/${n}`);
          if (m) out.push(m);
        } catch {
          // pokvarena datoteka se preskače
        }
      }
      return out;
    },
    async listDecks() {
      const out = [];
      for (const n of await fs.listFileNames(root, 'decks')) {
        if (!n.endsWith('.json')) continue;
        const slug = n.slice(0, -5);
        try {
          out.push(summary(slug, await readJson(`decks/${n}`)));
        } catch {
          out.push({ slug, name: slug, broken: true });
        }
      }
      return out.sort((a, b) => String(b.updated).localeCompare(String(a.updated)));
    },
    async readDeck(slug) {
      const d = await readJson(`decks/${slug}.json`);
      if (!d) throw new Error('No such deck.');
      return { slug, ...d };
    },
    async saveDeck(slug, deck, baseRev) {
      const current = await readJson(`decks/${slug}.json`);
      if ((current?.rev ?? 0) !== baseRev) throw new ConflictError(current && { slug, ...current });
      const next = {
        name: deck.name.trim(),
        heroes: deck.heroes,
        cards: Object.fromEntries(Object.entries(deck.cards).filter(([, n]) => n > 0)),
        catalogVersion: deck.catalogVersion ?? 0,
        rev: (current?.rev ?? 0) + 1,
        updated: new Date().toISOString(),
      };
      await fs.writeFile(root, `decks/${slug}.json`, JSON.stringify(next, null, 2) + '\n');
      return { slug, ...next };
    },
    async deleteDeck(slug, baseRev) {
      const current = await readJson(`decks/${slug}.json`);
      if (current && (current.rev ?? 0) !== baseRev) throw new ConflictError({ slug, ...current });
      await fs.removeFile(root, `decks/${slug}.json`);
      return { ok: true };
    },
  };
}
