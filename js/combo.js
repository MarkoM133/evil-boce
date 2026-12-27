// Combo karte (Marko 2026-11-07): dvije karte koje rade i same, a odigrane za dva tvoja heroja u istom battleu
// mogu se za dodatnu energiju pretvoriti u Combo kartu. Combo je vrsta karte u istoj bazi (kod CB-001…):
// { type: 'Combo', ingredients: [id, id], extraCost: X, introducedIn: 'OP1' }. Ne ide u deck ni u pakete
// (deck i Draft primaju samo DECK_TYPES). Bez I/O, isto za app, renderer i testove.

export const COMBO = 'Combo';
export const COMBO_SET = 'CB';
export const isCombo = c => c?.type === COMBO;

// Kombinacije koje može tvoriti karta: Action, i Assist kad se igra u battleu (Equipment i ability nisu dio para).
export const INGREDIENT_TYPES = ['Action', 'Assist'];
// Table combo (Marko 2026-12-26): two or three cards that already lie on the table, Assists and the Equipment of one
// hero. With all of them there its player pays X and fires it, once per turn. X is its whole price, not an extra.
export const TABLE = 'table';
export const TABLE_TYPES = ['Assist', 'Equipment'];
export const isTable = c => isCombo(c) && c.comboKind === TABLE;
export const ingredientTypes = kind => (kind === TABLE ? TABLE_TYPES : INGREDIENT_TYPES);

// A solo or a table combo may name a third card (solo: Marko 2026-12-27); a team combo is always two.
export const takesThird = kind => kind !== 'team';

// The cards of a combo as the form keeps them: always two places, the third just when it is filled.
export function ingredientList(list, kind) {
  const [a, b, c] = list ?? [];
  return takesThird(kind) && c ? [a ?? '', b ?? '', c] : [a ?? '', b ?? ''];
}

// Combo karte koje imaju ovu kartu za sastojak.
export function combosOf(cards, id) {
  return cards.filter(c => isCombo(c) && !c.deleted && (c.ingredients ?? []).includes(id));
}

// Je li karta sastojak nekog comboa (za ikonu Combo, iskru uz kod). Izračunato, nikad ručno.
export const isIngredient = (cards, id) => combosOf(cards, id).length > 0;

// Boje comboa: boje karata sastojaka (bez colorless), redom, najviše dvije; obje iste = jedna.
// Colorless sastojci daju sivu kad nijedan nema boju.
export function comboColors(cards, combo) {
  const out = [];
  for (const id of combo.ingredients ?? []) {
    const c = cards.find(x => x.id === id);
    if (c && c.color && c.color !== 'None' && !out.includes(c.color)) out.push(c.color);
  }
  return out.length ? out.slice(0, 2) : ['None'];
}

// Karta spremna za crtanje: Combo dobiva boje i imena sastojaka, sastojak dobiva oznaku za iskru.
export function decorate(card, cards) {
  if (!card) return card;
  if (isCombo(card)) {
    // Ime s kodom (Marko 2026-11-07): dvije karte smiju imati isto ime, a kod ih razlikuje na karti.
    const names = (card.ingredients ?? []).map(id => { const x = cards.find(k => k.id === id); return x ? x.name + " (" + id + ")" : id; });
    return { ...card, comboColors: comboColors(cards, card), ingredientNames: names };
  }
  return isIngredient(cards, card.id) ? { ...card, comboMark: true } : card;
}

// Karte čija se slika mijenja kad se combo promijeni: stari i novi sastojci (iskra se pojavi ili nestane).
export function touchedIngredients(before, after) {
  return [...new Set([...(before?.ingredients ?? []), ...(after?.ingredients ?? [])])];
}

// Iduci kod u setu comboa: CB-001, CB-002…
export function nextComboId(cards) {
  const n = cards.filter(isCombo).map(c => Number(String(c.id).split('-')[1]) || 0);
  return `${COMBO_SET}-${String((n.length ? Math.max(...n) : 0) + 1).padStart(3, '0')}`;
}

// The most Energy a player has in a turn (GDD, game/rules/match_settings.gd max_energy).
export const MAX_ENERGY = 8;

// Table combo: two or three different cards, Assists and Equipment.
// Problemi comboa za Checks: dva sastojka (solo smije tri; smiju biti dvije iste karte, Marko 2026-11-21), Action ili Assist, X barem 0.
export function comboProblems(cards, combo) {
  const out = [];
  const ing = combo.ingredients ?? [];
  const table = combo.comboKind === TABLE;
  if (table) {
    if (ing.length < 2 || ing.length > 3 || ing.some(id => !id)) out.push('A table combo needs two or three cards');
    // Two copies of one card cannot both be asked for: the game looks for each card by its code.
    if (new Set(ing.filter(Boolean)).size < ing.filter(Boolean).length) out.push('A table combo needs different cards');
  } else if (takesThird(combo.comboKind)) {
    if (ing.length < 2 || ing.length > 3 || ing.some(id => !id)) out.push('A solo combo needs two or three cards');
  } else if (ing.length !== 2 || !ing[0] || !ing[1]) out.push('A team combo needs exactly two cards');
  for (const id of [...new Set(ing.filter(Boolean))]) {
    const c = cards.find(x => x.id === id);
    if (!c) out.push(`${id} is not a card`);
    else if (c.deleted) out.push(`${c.name} (${id}) is retired: the combo can't be made`);
    else if (!ingredientTypes(combo.comboKind).includes(c.type)) out.push(`${c.name} is ${c.type}: only ${ingredientTypes(combo.comboKind).join(' and ')} cards make a ${table ? 'table combo' : 'combo'}`);
    else if (c.token) out.push(`${c.name} is a token: a token is never part of a combo`);
  }
  if (!(Number(combo.extraCost) >= 0)) out.push(table ? 'No cost (X)' : 'No extra cost (X)');
  // Solo and Team pay for every card and X in one battle; a Table combo pays X alone (2026-12-27). An energy core
  // goes over the maximum and some cards cost less, so it is a warning, not a mistake for certain.
  if (!table) {
    const used = ing.map(id => cards.find(c => c.id === id)).filter(Boolean);
    const costs = [...used.map(c => Number(c.cost) || 0), Math.max(0, Number(combo.extraCost) || 0)];
    const sum = costs.reduce((a, b) => a + b, 0);
    if (sum > MAX_ENERGY) out.push(`Costs ${sum} Energy together (${costs.join(' + ')}), a full turn has ${MAX_ENERGY}: ${used.every(c => TABLE_TYPES.includes(c.type)) ? 'is it a Table combo?' : 'only with a Core or a discount'}`);
  }
  return out;
}
