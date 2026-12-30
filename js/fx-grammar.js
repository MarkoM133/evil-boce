// Gramatika fx redaka, ista kao u igri (game/rules/fx_effect.gd: WHENS, VERBS, parse_line, parse_action).
// Služi za provjeru prijedloga prije nego ih Card Studio ponudi: redak koji igra ne bi pročitala se ne nudi.
// Mijenja li se gramatika u igri, mijenja se i ovdje (test/fx-grammar.test.mjs drži primjere iz fx-keywords.md).

// PLAYED (DQ1, 2026-11-22): karta u igri reagira na svaku odigranu kartu; IF TAG … kaže na koju.
// WOULD_KO (JO1, 2026-11-30): a card in the hand that may be played as its hero would be KO'd.
// START (DQ2, 2026-12-09): a line of a card in play that fires as the Start phase begins.
// CORE_USED (2026-12-27): a line that fires each time a hero spends a Core or deactivates one.
export const WHENS = ['PLAY', 'START', 'PREROLL', 'ROLL', 'POSTROLL', 'BATTLE', 'END', 'PASSIVE', 'REVEAL', 'PLAYED', 'WOULD_KO', 'CORE_USED',
  // DQ3 (2026-12-28): a card in play that answers a discard, DMG its hero dealt, DMG its hero took.
  'DISCARDED', 'DEALT', 'HURT', 'CLAIMED', 'RINGED_OUT',
  // DQ4 (2026-12-29): an OPTIONAL ability with no phase of its own.
  'ANYTIME'];
export const CONDS = ['ACTIVATED', 'WIN', 'OPP_EQUIPPED', 'COPIES',
  // DQ1 (2026-11-22): uvjet smije imati više argumenata (GRAVE {Tag} 3), sve do dvotočke.
  'OPP_COUNT', 'OPP_PWR', 'GRAVE', 'GRAVE_MORE', 'OPP_PLAYED', 'PWR_TIED', 'LOW_HP', 'ON_STAGE', 'CLAIMED_LAST_TURN', 'WIN_ALLY', 'LOSE_BELOW', 'TAG',
  // JO1 (2026-11-30): LOSE waits for the battle like WIN; STAYS: the activated hero Stays this turn.
  'LOSE', 'STAYS',
  // DQ2 (2026-12-09): game/docs/fx-keywords.md, "Words that came with DQ2". WIN_HALF waits for the battle like WIN.
  'HAS_EVO', 'OPP_TAG', 'TWO_ON_ONE', 'NO_BATTLE', 'PUT_ENERGY', 'KO_LAST_TURN', 'IN_PLAY', 'ALLIES', 'GRAVE_CARD', 'WIN_HALF',
  // 2026-12-27: won, and the hit is not dealt yet.
  'WIN_FIRST',
  // DQ3 (2026-12-28): game/docs/fx-keywords.md, "Words that came with DQ3".
  'SAME_STAGE', 'FEWER_STAGES', 'QUIET_TURN', 'WEARS', 'FULL_HP', 'IN_START', 'WON_LAST_TURN', 'FALLEN', 'FOR', 'BY_OPP',
  // DQ4 (2026-12-29): game/docs/fx-keywords.md, "Words that came with DQ4".
  'LOSE_FIRST', 'ALONE', 'OPP_IN_RANGE', 'OPP_HALF', 'OPP_CLAIMED_LAST_TURN', 'HIT_WITHIN', 'FACE_OFF', 'IN_FORM', 'KO_BY_SELF',
  'OPP_LEADS'];
// What only the battle's end decides: never after an AND.
export const BATTLE_END_CONDS = ['WIN', 'WIN_ALLY', 'LOSE_BELOW', 'LOSE', 'WIN_HALF', 'WIN_FIRST', 'LOSE_FIRST'];
export const COLORS = ['CYAN', 'YELLOW', 'PURPLE', 'RED', 'BLUE', 'GREEN'];
// Glagol -> [ima metu, najmanje dodatnih argumenata].
export const VERBS = {
  BUFF: [true, 2], DAMAGE: [true, 1], HEAL: [true, 1], MOVE: [true, 1], KNOCKBACK: [true, 1], STATUS: [true, 1],
  DAMAGE_MOD: [true, 1], REMOVE_EVO: [true, 0], WALL: [false, 0], REVEAL_CORE: [false, 0], ACTIVATE_CORE: [false, 0],
  DEACTIVATE_CORE: [true, 0], CHARGE: [true, 1], DISCHARGE: [true, 1], DRAW: [true, 1], DISCARD: [true, 1], COST: [true, 1],
  NO_CLAIM: [true, 0], ROLL_AGAIN: [false, 0], REVERSE_ROLL: [false, 0], COST_DAMAGE: [false, 1], OWN_COST: [false, 1],
  CHOOSE: [true, 0], RECYCLE: [true, 1], PICK_CORE: [false, 0], MOVE_CORE: [false, 1], TRAP_CORE: [false, 1],
  HOLD_HIT: [true, 0], FULL_HIT: [true, 0], NOOP: [false, 0], FREE_PLAY: [false, 1], SWAP: [true, 0], DUEL_TOP: [false, 2], MOVE_ID: [false, 2],
  TOKEN: [true, 1],
  // Pratilac (GDD 10, 2026-11-21): COMPANION na PLAY Assista, HIDE <domet> [energija], WANDER <n> na END.
  COMPANION: [false, 0], HIDE: [false, 1], WANDER: [false, 1],
  // DQ1 (2026-11-22): TERRAIN <ime terena> mijenja teren stagea na kojem heroj stoji.
  TERRAIN: [false, 1], REQUIRE: [false, 1],
  HEAL_MOD: [true, 1], NEXT_CARD: [false, 3], WEAKEN_CARD: [false, 1], BOTTOM: [true, 1],
  GAIN_TAG: [true, 1], PAY: [false, 1], PAY_HP: [true, 1], KO: [true, 0],
  PAY_HP_ASK: [false, 2], PICK_SELF: [false, 0], RECYCLE_PICK: [true, 1],
  SACRIFICE: [false, 0], SAVE_KO: [true, 0], SHIELD: [true, 1], PREVENT: [false, 2], HEAL_LATER: [true, 1], RING_OUT_DRAW: [false, 1],
  TELEPORT: [true, 1], TELEPORT_ID: [false, 2], APPROACH: [false, 1], RETURN_LATER: [true, 0], DRAIN_STAGE: [false, 1],
  REVEAL_STAGE: [false, 0], CURSE_STAGE: [false, 0], NEGATE_LAST: [false, 0], REMOVE_ASSIST: [true, 0], GAIN_ASSIST: [false, 0],
  EQUIP_OTHER: [false, 0], DUEL_HAND: [false, 2], SHOW_CARD: [false, 1], DUEL_SHOWN: [false, 2],
  // Team Bucciarati (JO1, 2026-11-30): game/docs/fx-keywords.md, "Words that came with JO1".
  ZIPPERS: [false, 1], ZIPPER_HEX: [false, 1], CLOUD: [false, 0], INFECT: [true, 0], SEE_AIMS: [false, 0], KICK: [true, 0], SLOW: [true, 0],
  REWIND: [true, 0], SWAP_BODIES: [false, 0], BODY: [false, 0], ARROW_CORE: [false, 0], LADYBUG: [false, 0],
  HIT_ALL: [false, 0], AIM_KNOCKBACK: [false, 0], KB_DIR: [false, 1], COPY_STATS: [true, 0], COPY_LAST: [false, 0], CLEANSE: [true, 0],
  KO_REACT: [false, 1], DISCARD_PICK: [true, 1], MIN_COST: [false, 1], CORE_LIMIT: [true, 1], JOIN: [true, 0], JOIN_HEX: [false, 1],
  DRAW_LATER: [true, 1], SOFT_WALL: [false, 0], SILENCE: [false, 0], KB_BONUS: [false, 1], KO_DRAW: [false, 1],
  // DQ2 (2026-12-09): game/docs/fx-keywords.md, "Words that came with DQ2".
  PERMANENT: [false, 0], REMOVE_EQUIP: [true, 1], UNEQUIP: [false, 2], REVIVE: [false, 1], DIG: [false, 2], SCRY: [false, 0],
  SET_HP_LATER: [true, 1], SET_COST: [true, 1], TALLY: [false, 1], LOCK_STAGE: [false, 1], MOVE_STAGE: [false, 1], COPY_ABILITY: [true, 0], TRADE_IN: [false, 2],
  MELT: [false, 1], TUCK: [false, 1], BATTLE_PRIZE: [false, 1], WALK: [true, 1], DISCARD_FOR_LAST: [false, 0],
  // The card rework of 2026-12-26: game/docs/fx-keywords.md, "Words that came with the card rework".
  SCATTER_CORES: [false, 0], SALVO: [false, 0], KEEP_TOKENS: [false, 2], DISCARD_PART: [false, 1],
  MEAL: [false, 1], MEAL_PICK: [false, 0], MEAL_HEX: [false, 0],
  SHOT: [false, 1], ANY_COLOR: [false, 1], BAN_TAG: [false, 1], STOP_MOVES: [false, 3],
  SWAY: [true, 0], LEAP: [false, 2], EXTRA_BALL: [false, 1],
  // DQ3 (2026-12-28): game/docs/fx-keywords.md, "Words that came with DQ3".
  COST_DISCARD: [false, 1], DISCARD_ANY: [false, 0], PAY_UPTO: [false, 1], SHUFFLE_THIS: [false, 0], DRAW_PLAY: [false, 2], DIG_TAKE: [false, 0],
  LAST_STAND: [false, 2], REBIRTH: [true, 0], HIT_BACK: [false, 1],
  SEARCH: [true, 1], ENERGY_NEEDS: [false, 1], TO_HAND: [false, 1],
  GO_HOME: [true, 0], WALL_LINE: [false, 1], GRAVE_EVO: [false, 1],
  SLEEP: [true, 2], MARK_HITTERS: [false, 3], GRUDGE: [true, 1], HAND_OVER: [false, 1], KEEP_GEAR: [false, 1], LET_CORE_GO: [false, 1],
  // DQ4 (2026-12-29): game/docs/fx-keywords.md, "Words that came with DQ4".
  DMG_CAP: [true, 1], SHOW_HAND: [true, 0], RETRIEVE: [false, 1], GRAVE_EQUIP: [false, 0], TAX: [true, 1], UNDONE_BONUS: [false, 1],
  TARGET_BUFF: [false, 2], CATCH_CORE: [false, 0], STEAL_CORE: [true, 0], TAKE_CORE: [false, 1], MELTED: [false, 3], CLEAR_ASSISTS: [false, 0], KO_SEARCH: [false, 1],
  UNLOCK_STAGE: [false, 0], MOVE_PAIR: [true, 1], PAIR_DIR: [false, 2], WALL_STAGE: [false, 0],
  BLADE: [false, 2], BLOOM: [false, 0], GO_TO_BLOOM: [false, 1], SEE_MINES: [false, 0],
  FORM_ON: [false, 2], BECOME_KOED: [false, 0],
  SAVE: [true, 1], HAND_FIRST: [true, 0], HAND_PAYS: [false, 1],
};
// TOKEN se ne stvara u End fazi (odmah bi nestao) ni pasivno (GDD 10, 2026-11-14).
export const NO_TOKEN_WHENS = ['END', 'PASSIVE'];
export const HERO_TARGETS = ['SELF', 'EQUIPPED', 'ENEMY', 'FRIENDLY', 'ALL_FRIENDLY', 'ALL_ENEMY', 'CARD_HERO', 'PAID', 'ALL_OTHER_IN_RANGE',
  'ALL_FRIENDLY_IN_RANGE', 'ALL_ENEMY_IN_RANGE', 'ALL_FRIENDLY_IN_BATTLE', 'ALL_HEROES', 'EACH_HERO', 'MOST_HP', 'MOST_PWR', 'MOST_ENERGY', 'MOST_ASSISTS', 'MOST_CARDS',
  // JO1 (2026-11-30).
  'OTHER', 'ALL_ENEMY_IN_BATTLE', 'ALL_OTHER_IN_BATTLE', 'SELF_OR_FRIENDLY', 'LAST', 'ALL_HIDDEN',
  // DQ4 (2026-12-29).
  'SELF_AND_FRIENDLY_IN_RANGE', 'ALL_ON_OPP_CLAIM', 'HITTER'];
export const PLAYER_TARGETS = ['ME', 'OPP'];
// WGT (DQ2): the weight an Equipment adds to the hero that wears it (PASSIVE: BUFF EQUIPPED WGT 1).
export const STATS = ['PWR', 'DMG', 'KB', 'RNG', 'HP', 'WGT'];

// Dijeli na `sep` izvan [...] zagrada.
function splitTop(text, sep) {
  const out = [];
  let depth = 0;
  let cur = '';
  for (const ch of text) {
    if (ch === '[') depth++;
    else if (ch === ']') depth--;
    if (ch === sep && depth === 0) { out.push(cur); cur = ''; } else cur += ch;
  }
  if (cur.trim()) out.push(cur);
  return out;
}

// Riječi odvojene razmakom; [...] i {...} ostaju cijeli.
function tokens(text) {
  const out = [];
  let cur = '';
  let depth = 0;
  for (const ch of text) {
    if (ch === '[' || ch === '{') depth++;
    else if (ch === ']' || ch === '}') depth--;
    if (ch === ' ' && depth === 0) { if (cur) out.push(cur); cur = ''; } else cur += ch;
  }
  if (cur) out.push(cur);
  return out;
}

// Jedna akcija: '' kad je ispravna, inače zašto nije.
export function actionProblem(text) {
  const t = tokens(text);
  if (!t.length) return 'an empty action';
  const verb = t[0].toUpperCase();
  if (!(verb in VERBS)) return `"${t[0]}" is not a verb the game knows`;
  const [takesTarget, minArgs] = VERBS[verb];
  let i = 1;
  if (takesTarget) {
    const target = (t[i] ?? '').toUpperCase();
    if (!HERO_TARGETS.includes(target) && !PLAYER_TARGETS.includes(target)) return `${verb} needs a target (SELF, ENEMY, ME, OPP…), not "${t[i] ?? ''}"`;
    i++;
  }
  const args = [];
  let branches = 0;
  for (; i < t.length; i++) {
    const tok = t[i];
    if (tok.startsWith('[')) {
      for (const part of splitTop(tok.slice(1, -1), ';')) {
        const p = actionProblem(part.trim());
        if (p) return p;
      }
      branches++;
    } else args.push(tok.startsWith('{') || tok.includes(':') ? tok : tok.toUpperCase());
  }
  if (args.length < minArgs) return `${verb} needs ${minArgs} more argument${minArgs === 1 ? '' : 's'}`;
  if (verb === 'CHOOSE' && branches < 2) return 'CHOOSE needs two [ ... ] branches';
  if (verb === 'BUFF' && (!STATS.includes(args[0]) || !/^[+-]?\d+$/.test(args[1]))) return 'BUFF needs a stat (PWR, DMG, KB, RNG, HP, WGT) and a number';
  if (verb === 'TOKEN') {
    if (!PLAYER_TARGETS.includes(t[1].toUpperCase())) return 'TOKEN needs the player who gets it: ME or OPP';
    if (args.length > 1 && !/^[1-9]\d*$/.test(args[1])) return 'TOKEN takes the token card id, then how many (1 or more)';
  }
  return '';
}

// Jedan redak: '' kad ga igra pročita, inače zašto ne.
export function lineProblem(line) {
  const colon = line.indexOf(':');
  if (colon < 0) return 'no ":" between the head and the actions';
  // A {Tag} in the head (BONUS {Mage & Brave Hero}) is one word, spaces and all.
  const head = line.slice(0, colon).trim().toUpperCase().replace(/\{[^}]*\}/g, m => m.replace(/\s+/g, '_')).split(/\s+/).filter(Boolean);
  if (!head.length || !WHENS.includes(head[0])) return `"${head[0] ?? ''}" is not a WHEN (${WHENS.join(', ')})`;
  for (let i = 1; i < head.length; i++) {
    const w = head[i];
    if (['ONCE', 'OPTIONAL', 'RANGE', 'INSTEAD'].includes(w)) continue;
    if (w === 'BONUS') { if (COLORS.includes(head[i + 1]) || /^\{.+\}$/.test(head[i + 1] ?? '')) i++; continue; }
    if (w === 'IF') {
      if (!CONDS.includes(head[i + 1])) return `IF needs one of ${CONDS.join(', ')}`;
      // Uvjet je zadnji u glavi: sve iza njegova imena su njegovi argumenti, do AND, koji otvara još jedan.
      for (let k = i + 2; k < head.length; k++) {
        if (head[k] === 'AND' && (!CONDS.includes(head[k + 1]) || BATTLE_END_CONDS.includes(head[k + 1]))) return 'AND needs another condition after it, not one the battle\'s end decides';
      }
      i = head.length;
      continue;
    }
    return `"${w}" is not a flag the game knows`;
  }
  const body = line.slice(colon + 1).trim();
  for (const part of splitTop(body, ';')) {
    const p = actionProblem(part.trim());
    if (p) return p;
  }
  if (head[0] === 'ANYTIME' && !head.includes('OPTIONAL')) return 'ANYTIME is only for an OPTIONAL ability';
  if (NO_TOKEN_WHENS.includes(head[0]) && tokenIds(line).length) return `a token is never made in ${head[0] === 'END' ? 'the End phase (it would be gone at once)' : 'a PASSIVE effect'}`;
  return '';
}

// Kodovi token karata koje fx stvara (TOKEN <ME|OPP> <kod> [n]), i unutar CHOOSE grana.
export function tokenIds(fx) {
  const out = [];
  for (const m of String(fx ?? '').matchAll(/(?:^|[\s;:\[])TOKEN\s+(?:ME|OPP)\s+([^\s;\]]+)/gi)) {
    const id = m[1].toUpperCase();
    if (!out.includes(id)) out.push(id);
  }
  return out;
}

// Svi problemi fx teksta (prazni retci se preskaču): [{ line, problem }].
export function fxProblems(fx) {
  return String(fx ?? '').split('\n').map(l => l.trim()).filter(Boolean)
    .map(line => ({ line, problem: lineProblem(line) })).filter(p => p.problem);
}
