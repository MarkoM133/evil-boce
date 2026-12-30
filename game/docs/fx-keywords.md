# fx: card effects

Two layers (GDD 14): `FxTextParser` reads the card text written with the phrases from the
card text guide and writes fx lines; a hand-written `fx` field on the card (web app, tab
Effect) replaces that. The game runs the fx (`FxRuntime`). A card with a sentence nobody
understood (`CardDef.unparsed`) is **not ready** and cannot be played until it gets an fx.

## One line per effect

```
WHEN [ONCE] [OPTIONAL] [RANGE] [IF COND [ARG]]: ACTION; ACTION; ...

A `KNOCKBACK` is always a physical hit in the game (GDD 10, 2026-10-26); the card word
stays Knockback, there is no Launch keyword.

ACTION = VERB [TARGET] [ARGS...]
```

Examples: `POSTROLL ONCE OPTIONAL IF ACTIVATED: MOVE SELF 2` (Bucciarati, "If Bruno Bucciarati is activated, he may move up to 2 spaces"; an OPTIONAL ability is usable by the activated hero only, so IF ACTIVATED just says what the text says),
`POSTROLL IF ACTIVATED: DAMAGE ALL_OTHER_IN_RANGE 2` (Fugo),
`PASSIVE: BUFF EQUIPPED PWR 1000 PER TRAIT_EQUIPPED {Sword}` (Wado Ichimonji),
`BATTLE IF WIN: DISCARD OPP 1`, `POSTROLL RANGE: CHOOSE OPP [CHARGE ME 2; DISCHARGE OPP 2] [HEAL SELF 3; DAMAGE ENEMY 3]`.

### WHEN

| Word | Action card | Hero, equipment, evolution, assist | Stage |
|---|---|---|---|
| `PLAY` | runs as the card is played, in any card round | runs when the card enters play | – |
| `START` `PREROLL` `ROLL` `POSTROLL` `BATTLE` `END` | may only be played in that phase; runs as played | fires at the start of that phase (or, with `OPTIONAL`, may be used then) | `BATTLE` only: fires at the start of every battle fought on the stage (a hero of the battle stands on it), for the players in that battle (Elbaph, 2026-11-05) |
| `ANYTIME` | – | `ONCE OPTIONAL` only (DQ4, 2026-12-29): an ability whose text names no phase; usable in any phase its hero acts in, once for the turn as a whole | – |
| `PASSIVE` | – | counts while the card is in play (`BUFF`, `DAMAGE_MOD`, `COST`) | counts for heroes standing on the stage |
| `REVEAL` | – | – | runs when the stage is turned face up |
| `WOULD_KO` | may also be played, from the hand, as its hero would be KO'd (JO1) | on an Evolution: the same, a bare line | – |

A `ROLL` effect (an Action, or an `OPTIONAL` ability) is offered when the balls stop: the engine
asks each player with one (`roll_offer`), once per stop; the Roll phase has no card round. A stage's `PASSIVE` effect uses `EACH_HERO` = the heroes on it.

Stat boxes (the card's `bonus`, e.g. +2000 Power, +1 DMG, printed on the card, not in its text) are not fx: the
game gives them by itself, never write a BUFF for them. An Action's go to the hero it is played on until the end of
the phase; an Equipment's count while it is equipped. Only what the text adds is fx (a colour bonus such as
"Yellow Bonus: +1 DMG." is `PASSIVE BONUS: BUFF EQUIPPED DMG 1` on Equipment, on top of the boxes). An Action
whose text is only a phase ("Battle Phase:") is such a card: its fx is the WHEN alone (`BATTLE:`), which says
when it may be played. That bare line is only for a card with no effect at all: as soon as the text has an
effect, its line (`BATTLE IF WIN: FULL_HIT OPP`) already says when the card may be played, and a bare `BATTLE:`
beside it is never written.

### Flags and conditions

- `ONCE`: once per turn. `OPTIONAL`: "may"; the player uses it with the `use_ability` move,
  which counts as a turn in the card round. An Action needs no `OPTIONAL` and it changes nothing
  there: playing the card is the "may" (a "Roll Phase:" Action is played from the roll offer, or
  the offer is passed). `RANGE`: a condition on the targets, not on the whole effect (range rule B, Marko
  2026-11-05: the card text says it next to the target, "a friendly Hero in Range", "an Opponent's
  Hero in Range", "a Core in Range", "Place a Wall … in Range"; there is no RANGE chip and no "[Range]" at
  the start any more). With `RANGE` the chosen targets, walls and cores must be within SELF's range. On an
  effect that names a player, not a hero (`COST OPP …`, `DISCHARGE OPP …`, `CHOOSE OPP …`), the text says
  "If an Opponent's Hero is in Range, …" and `RANGE` means an enemy hero must be in range for the card to be
  played; the effect then covers the whole opponent (Observation Killing; Soul Pocus is not played without
  an enemy in range). A card whose first action targets `ALL_ENEMY_IN_RANGE` is not played either when no
  enemy hero is in range (Conqueror's Haki, Marko 2026-11-07); `RANGE` on such a line adds nothing. "an Opponent's Hero's Range" is the enemy's range, not SELF's (Intercept: a friendly
  hero an enemy reaches). `deactivate a Core` is a core on that hero (`DEACTIVATE_CORE SELF`); `activate a
  Core in Range` is a core on the field (`ACTIVATE_CORE` with `RANGE`). Targets are chosen by the player who
  plays the card unless the text says otherwise; a colour bonus looks at the hero the card is played for; a
  discount never takes a card's cost below 1. Card text wording (gain / lose Energy, names only on Hero and
  Evolution cards) is in the private text guide. Which hero a card may be played for is
  the card's first tag and colour, read by the game itself: no condition names the hero (`IF HERO` does not exist; a bonus for one hero is `BONUS {Tag}`).
- `IF ACTIVATED`: the hero is this turn's activated hero. `IF WIN`: the effect waits and runs
  only if the hero's side wins the current battle (after damage, before knockback).
  `IF OPP_EQUIPPED {Trait}`: an enemy (in a battle: an enemy in that battle) has equipment
  with that trait. `IF COPIES <n>`: this is at least the n-th copy of the card the player
  played in this phase.
- An assist's `BATTLE` effect runs at the start of every battle with SELF = its player's hero
  in that battle.
- `BONUS [Colour]` (colorless cards, 2026-11-01): the effect counts only when the hero the card
  is played for (SELF: the activated hero, the equipped hero, the hero an assist helps) is one
  of the card's `bonusColors`, or the colour named. A colorless card (`color: "None"`) is
  played for a hero of any colour; the first tag still counts.
- `BONUS {Tag}` (Marko 2026-11-21): the same, for a hero rather than a colour: the hero the card is played for
  is called that (its name or an alias), or the card it plays as now carries the tag, read as the first tag
  is. `BATTLE BONUS {Flazzard}: BUFF SELF DMG 2`. Card text: "{Flazzard} Bonus: +2 DMG." A tag with spaces
  stays one word in the head (`BONUS {Mage & Brave Hero}`).
- `INSTEAD`: the effect replaces the one right before it on the card when its BONUS and IF
  hold, and is skipped otherwise; it keeps the WHEN of the one before. `PREROLL RANGE: HEAL
  FRIENDLY 3` + `PREROLL RANGE INSTEAD BONUS: HEAL FRIENDLY 4` is "heals 4 HP instead".

Cards the parser cannot read get a hand-written line in `game/data/placeholders/card_fx.json`
until the web app's Effect tab writes `fx` into `cards.json`.

### TARGET

Heroes: `SELF` (the hero the card belongs to: the activated hero for an Action, your hero
in the battle, the hero with the ability, the equipped hero), `EQUIPPED` (same, for
equipment), `ENEMY` / `FRIENDLY` (the player picks one; one candidate is picked for them; `FRIENDLY` is
always another friendly hero, never SELF: "a friendly Hero" on Bon Apetit or Giorno is not the hero the card is
played for, Marko 2026-11-05; with `RANGE` it must be in SELF's range),
`ALL_FRIENDLY`, `ALL_ENEMY`, `ALL_OTHER_IN_RANGE`, `ALL_FRIENDLY_IN_RANGE`, `ALL_ENEMY_IN_RANGE` (every enemy in SELF's range, "Opponent's Heroes in Range"), `ALL_FRIENDLY_IN_BATTLE` (every hero of the card's player in the battle being fought, "Each of your Heroes in this Battle"; a combo, 2026-11-07), `ALL_HEROES`,
`EACH_HERO` (on a stage: those standing on it), `MOST_HP`, `MOST_PWR` (on a stage; nobody on a tie), `MOST_ENERGY`
(with `PICK` as the last argument of the action, one hero of the group picked by the owner of its heroes: `BUFF
MOST_ENERGY PWR 3000 PICK` = "the player with more Energy chooses one of their Heroes in this Battle"; a group
that spans players is picked by the card's player),
(the heroes of the player with the most Energy among the players in the battle, or with heroes on the stage; nobody
on a tie; Egghead "the Hero whose player has more Energy", 2026-11-05).
Players: `ME`, `OPP`.

Who a group holds: `ALL_FRIENDLY` and `ALL_ENEMY` are every hero of that side that is not KO, SELF
included in `ALL_FRIENDLY`. `ALL_OTHER_IN_RANGE` and `ALL_FRIENDLY_IN_RANGE` never include SELF ("other
friendly Heroes in range" is `ALL_FRIENDLY_IN_RANGE`). Under `PASSIVE` every group is read live: a hero that
moves into or out of range gains or loses the effect at once. A card whose first action names
`ALL_FRIENDLY_IN_RANGE` or `ALL_ENEMY_IN_RANGE` is not played with nobody in that group (2026-12-21).

### VERBS

| Verb | Args | What it does |
|---|---|---|
| `BUFF <t> <STAT> <n> [TURN] [PER <COUNTER> [arg]]` | STAT = PWR DMG KB RNG HP | +n to the stat until the end of the phase (`TURN`: the turn). Under `PASSIVE` it counts live. `PER` multiplies by a counter. |
| `DAMAGE <t> <n|DMG>` | | n damage (`DMG` = the source hero's DMG), through damage modifiers |
| `HEAL <t> <n>` | | up to max HP |
| `MOVE SELF <n>` | | the player picks a free hex up to n steps away (walls and heroes block). A group target moves each of its heroes in turn, and each may stay. A hero moved onto a Core's hex picks the Core up (2026-12-21; the hexes it passes do not count) |
| `KNOCKBACK <t> <n> [AWAY|TOWARDS]` | | grid knockback from the source hero (`TOWARDS` pulls: the pulled hero stops next to the source hero and never shoves it, 2026-12-21) |
| `STATUS <t> <NAME> [turns|TURN]` | IMMUNE_KB, STUN, … | status with a timer (`TURN` = this turn)  On a `PASSIVE` line the status holds while the card is in play (`RulesEngine.has_status`): `PASSIVE: STATUS SELF IMMUNE_KB` ("X is immune to Knockback"), `PASSIVE: STATUS SELF IGNORE_TERRAIN` ("X ignores Terrain, except Ramp": Ice, Mud and Wind do nothing to its roll and Fire does not burn it; a Ramp still does) |
| `DAMAGE_MOD <t> <n> [TURN]` | | "takes ±n DMG from all sources"; passive or this turn. Applied to every hit on its own (battle hits, walls, traps, cards, a damage cost); a reduction never brings a hit under 1 (Marko 2026-11-08); on a battle hit only to the part that lands on the hero, not to cards paid from the hand. `DAMAGE … TRUE` skips it |
| `REMOVE_EVO <t>` | | takes the top evolution off |
| `WALL [n]` | | the player picks a free hex (not on a stage) for a 1-hex wall |
| `REVEAL_CORE` / `ACTIVATE_CORE` | | pick a core on the field: turn it face up (spent cores: show the mines under it) / put it on SELF |
| `DEACTIVATE_CORE SELF [n]` | | pick n cores on SELF; they go to the inventory to be put back within SELF's range |
| `CHARGE <p> <n>` / `DISCHARGE <p> <n>` | | energy ±n (0 … max) |
| `DRAW <p> <n>` / `DISCARD <p> <n>` | | draw; the discarding player picks the card (a token is never discarded) |
| `TOKEN <p> <token card id> [n]` | | that player gets n (1) of that token card beside the hand (GDD 10, 2026-11-14), e.g. `PREROLL: TOKEN ME DQ1-010-1`. A token is a card with `"token": true`, an Action, whose id is its maker's with a number; everyone sees it; it is played like a card from the hand (colour, first tag, phase, cost) and then it is gone, not in the graveyard; unplayed, the end of the turn takes it. It is not a card in the hand: not counted, discarded, paid as damage, free-played or part of a combo. Never on an `END` or `PASSIVE` line (such a line is not read), and nothing is made in the End phase. Card text (Marko 2026-11-14): "Create a Spark Token." / "Create 2 Spark Tokens."; the parser writes the name (`TOKEN ME {Spark}`) and the catalog puts in the id of the token card with that name once every card is loaded (the maker's own token first); a name no token card has leaves the card not ready. A hand-written fx names the id. `TOKEN OPP` gives it to the opponent (no card text for it yet) |
| `COMPANION` | | on an Assist's `PLAY` line: the card puts its companion on a free hex next to the hero it was played for (the activated hero when it names none); the player picks the hex. With no free hex next to the hero it goes on the nearest free one, the player picking among the equally near (Marko 2026-11-22). A companion is a token, not a hero: no HP, no stage, no battle; it is there while its Assist is in play, one per player (a new one sends the old one and its Assist to the graveyard); balls push it and off the table it is gone with its Assist (GDD 10, 2026-11-21). Card text: "When you play this card, place Coco Jumbo next to your Hero." |
| `HIDE <reach> [energy]` | | on the same Assist, with `OPTIONAL` (`POSTROLL OPTIONAL: HIDE 1 1`): one hero of its player on the map within `reach` hexes of the companion, not locked in a tie, hides inside for that energy; with two near, the player picks. One hero at a time. A hidden hero is off the table (zone `shelter`): no target, in no battle, on no stage, its ability and equipment do nothing, no card is played for it; if it was the activated hero its player is down to Pass or an Assist for the turn. It comes out when it is activated (`select`, with `hex` to pick which of the free hexes nearest to the companion: next to it, or the nearest ring with one when there is no room; the first of them otherwise) and then rolls or stays. Card text: "A friendly Hero within 1 space may pay 1 Energy to hide inside." |
| `WANDER <n>` | | on the same Assist, `END`: the companion walks 1 to n hexes in a line, direction and length drawn by lot, until something is in the way; a direction with no free first step is skipped; never off the table; the hero inside goes along. Card text: "It moves up to 2 spaces in a random direction." |
| `TERRAIN <Ice|Mud|Ramp|Wind|Fire>` | | the stage SELF stands on (revealed, not claimed) gets that terrain in place of its own, for as long as a stage keeps a terrain; with no such stage under the hero the card is not played. Card text: "The Terrain of a Stage your Hero stands on becomes Fire." (2026-11-22) |
| `COST <p> <n> [{Trait}] [PHASE] [TURN]` | | cards of that player cost ±n (filter by trait or by the card's phase); passive, or this turn |
| `NO_CLAIM <p or hero group>` | | that player claims no stage this turn; on heroes (`NO_CLAIM ALL_ENEMY_IN_RANGE`, Conqueror's Haki): the heroes in range as the card is played get a "no_claim" status for the turn, and a stage claims for a player only if a hero of theirs on it is free (energy still goes in; the claim waits). `NO_CLAIM OPP` stays for the whole opponent |
| `ROLL_AGAIN` | | the activated hero rolls once more, right away (Roll phase, after the roll); the ball stopping again brings new offers |
| `REVERSE_ROLL` | | the activated hero goes back to where it stood as the Roll phase began; heroes it pushed, cores it picked up and stages it revealed stay ("reverse the roll", "return this hero to where it was before the roll") |
| `COST_DAMAGE <n>` | | additional cost: SELF takes n as the card is played (needs more than n HP). `COST_DAMAGE 0` under `INSTEAD BONUS` right after it takes the cost away for that hero ("{Flazzard} Bonus: Do not pay the additional cost."). On a Combo card each hero of the combo pays it |
| `OWN_COST <n>` | | this card costs ±n, read when its price is worked out (`PLAY BONUS: OWN_COST -1` = "This card costs 1 less to play" for a hero of a bonus colour); never below 1 |
| `CHOOSE <p> [A; B] [C; D]` | | that player picks a branch; its actions run |
| `RECYCLE <p> <n> [TOP|BOTTOM|SHUFFLE]` | | the top n of the graveyard go back into the deck |
| `PICK_CORE` | | pick a core on the field (in range with `RANGE`); `MOVE_CORE` / `TRAP_CORE` use it |
| `MOVE_CORE <n>` | | the picked core moves up to n hexes (free hex, not on a stage) |
| `TRAP_CORE <n>` | | an enemy hero that activates the picked core this turn takes n |
| `HOLD_HIT SELF` | | with `BATTLE IF WIN`: after winning, the owner may deal no DMG and double the Knockback |
| `FULL_HIT OPP` | | with `BATTLE IF WIN`, on a line of its own: if the card's hero wins this battle, its hit lands whole on the loser's hero, none of it on cards from the hand (the hit already only goes to a hero of this battle). The line arms as the card is played and counts only on a win |
| `NOOP` | | nothing (a "no" branch) |
| `FREE_PLAY <max cost> [{Trait}] [Type]` | | play a card from the hand on SELF without paying (colour rules do not apply); `Type` limits it to Action, Equipment or Assist |
| `SWAP FRIENDLY [ENGAGED]` | | SELF and a friendly hero trade hexes (`ENGAGED`: one that an enemy hero has in its range, "that is in an Opponent's Hero's Range"; with `RANGE` it must also be in SELF's range; Marko 2026-11-05) |
| `DUEL_TOP <STAT> <n> [PICK]` | | stage: the players show their top card (the cards stay on top); the higher cost gets +n for its heroes (on the stage under `REVEAL`, for the rest of the phase under `BATTLE`); `PICK`: the winner picks one of their heroes in the battle instead; a tie gives nothing |

Extra arguments: `DAMAGE … TRUE` ignores damage modifiers ("cannot be blocked");
`DEACTIVATE_CORE SELF <n> UPTO` lets the player pick how many (0 … n), and `PER COUNT` in a
later `BUFF` multiplies by that number. `MOVE` with a group target asks every hero in turn
(its own hex = stays). A stage's `REVEAL` bonus counts while the hero stays on that stage
and it is unclaimed (`GameState.stage_buffs`); once the hero leaves, it is gone.

Counters for `PER`: `TRAIT_EQUIPPED {Trait}` (equipment with the trait on the target, the card itself included),
`CORES` (cores on the target), `MISSING_HP <n>` (per n HP missing), `ENERGY` (the owner's
energy), `LOW_HP_FRIENDLY <n>` (the owner's heroes with ≤ n HP, the hero itself included, KO heroes not), `LOW_HP_OTHER_FRIENDLY <n>` (the same without the hero whose effect it is: "every other friendly Hero").

## Words that came with DQ1 (2026-11-22)

Tested in `tests/test_dq1_fx.gd` on small cards written as card text.

**A {Tag} may be several words** (`{Avan Style}`) anywhere in a line, and a tag joined by "&" on a card counts as
each of its parts (`CardDef.has_trait`: "Mage & Brave Hero" is a {Mage} card and a {Brave Hero} card).

**Conditions** (`IF <COND> [args…]`; the condition is the last thing in the head, every word after its name is
its argument):

| condition | holds when | card text |
|---|---|---|
| `OPP_COUNT <n>` | at least n opponent heroes are in SELF's battle | "If there are at least 2 Opponent's Heroes in this Battle, …" |
| `OPP_PWR <n>` | an opponent hero in SELF's battle has n Power or more. Asked while a power is being worked out it is false, so two such passives never chase each other | "… if an Opponent's Hero in this Battle has 8000 Power or more" |
| `GRAVE {Tag} <n>` | the player has at least n cards with the tag in the graveyard | (with REQUIRE) |
| `GRAVE_MORE {A} {B}` | more {A} than {B} cards in the player's graveyard; a tie is neither | "X gets +2 Knockback if you have more {A} than {B} cards in your graveyard, or +2 DMG if you have more {B} than {A}." (two lines) |
| `OPP_PLAYED <TURN|BATTLE> {Tag} [{Tag}…]` | an opponent played a card with one of the tags this turn, or in SELF's battle (`GameState.turn_plays`) | "… if your Opponent played a {Fire} or {Explosion} card in this Battle" |
| `PWR_TIED` | the player's side and an opposing side of SELF's battle have the same Power now (on an Action: after its stat box) | "If after playing this card you have the same Power as your Opponent, …" |
| `LOW_HP <n>` | SELF has n HP or less | |
| `ON_STAGE` | SELF stands on a revealed, unclaimed stage | (with REQUIRE) |
| `CLAIMED_LAST_TURN` | the player claimed a stage last turn | (with REQUIRE) |
| `WIN_ALLY` | waits for the battle like `WIN`: SELF's side won and another hero of that side was in it | "Whenever X wins a Battle with another friendly Hero in it, …" |
| `LOSE_BELOW <n>` | waits for the battle: SELF's side lost and SELF has less than n HP once the hits have landed (a KO counts) | "If you lose this Battle and your Hero falls below 4 HP, …" |

A "Battle Phase:" line with `OPP_PWR` or `OPP_PLAYED` on a card that stays in play (Hero, Evolution, Equipment,
Assist) is written as `PASSIVE`: the condition changes while the battle is fought, so it is asked all the time,
and it only holds in a battle.

**Counters** (`BUFF … PER <COUNTER>`): `OPP_IN_BATTLE` (opponent heroes in the hero's battle, "for each
Opponent's Hero in this Battle"), `HP` (the hero's HP now, "for each HP they have"), `MISSING_HP 1` ("for each HP
they are missing"), `GRAVE {Tag} [n]` (one for each n cards with the tag in the hero's player's graveyard, "for
each 3 {Strash Mastery} cards in your graveyard").

**Verbs**

| verb | effect |
|---|---|
| `REQUIRE <COND> [args]` | the card is played only while the condition holds; otherwise it stays in the hand and nothing is paid (`RulesEngine._requirement`). "Play this card only if you have at least 3 {Avan Style} cards in your graveyard." is `REQUIRE GRAVE {Avan Style} 3`; "… only while your Hero is on a Stage." `REQUIRE ON_STAGE`; "… only if you claimed a Stage last turn." `REQUIRE CLAIMED_LAST_TURN` |
| `RECYCLE <p> <n> <TOP|BOTTOM|SHUFFLE> {Tag}` | with a tag: the newest n cards with it, wherever they lie in the graveyard. "Put 3 of them on the bottom of your deck." after a REQUIRE GRAVE sentence takes that tag. With more such cards than asked for, the player says which, card by card (`RECYCLE_PICK`, Marko 2026-11-22); with exactly that many they all go |
| `OWN_COST` on a plain line | "This card costs 1 Energy less if your Opponent played a {Fire} card this turn." is `BATTLE IF OPP_PLAYED TURN {Fire}: OWN_COST -1` |

**INSTEAD after a bare phase line** replaces the card's stat box for the hero it holds for
(`FxRuntime.box_replaced`): "Battle Phase: / Yellow Bonus: Your Hero gets +1000 Power for each Opponent's Hero in
this Battle instead." gives a Yellow hero +1000 per opponent in place of the box, any other hero the box.

**Cards in play that watch cards being played** (`PLAYED`, a WHEN of its own). Each time a card is played, after
its own effects, every `PLAYED` line of the cards that were in play as it was played runs if its filter fits
(`FxRuntime.on_card_played`; a card never answers its own play, and a hero's own card still answers the Evolution
that takes its place). In such a line `SELF` is the hero whose card it is and `CARD_HERO` the hero the card was
played for. The filter is the condition `TAG`:

`PLAYED IF TAG <{Tag}|ANY> [ACTION|EQUIPMENT|EVOLUTION|ASSIST] [NTH n] [MAX n] [PHASE P] [FOR_SELF] [OPP] [IN_RANGE] [HP_BEFORE n]: …`

- without `OPP` it is about cards its own player plays; with it, cards an opponent plays;
- `NTH n`: the n-th such card that player plays this turn (in phase P when the line names one);
- `MAX n`: the line runs at most n times a turn ("This happens up to 3 times a turn.");
- `PHASE P`: only in that phase (the sentence opens with "Battle Phase:");
- `FOR_SELF`: the card is played for the hero whose card the line is on; `IN_RANGE`: for a hero in its range;
- `HP_BEFORE n`: the card's hero had n HP or less before the card.

| card text | fx |
|---|---|
| "Whenever you play an {Avan Style} card, draw 1 card, then put 1 card from your hand to the bottom of your deck." | `PLAYED IF TAG {Avan Style}: DRAW ME 1; BOTTOM ME 1` |
| "Battle Phase: Whenever you play a {Fire} card, X gets +1000 Power until the end of the turn. This happens up to 3 times a turn." | `PLAYED IF TAG {Fire} PHASE BATTLE MAX 3: BUFF SELF PWR 1000 TURN` |
| "Whenever you play your third {Mage} card in a turn, draw a card." | `PLAYED IF TAG {Mage} NTH 3: DRAW ME 1` |
| "Battle Phase: The first {Mage} card you play in a turn gets +2000 Power." | `PLAYED IF TAG {Mage} NTH 1 PHASE BATTLE: BUFF CARD_HERO PWR 2000` |
| "{Wind} cards played for the equipped Hero get +1000 Power." | `PLAYED IF TAG {Wind} FOR_SELF: BUFF CARD_HERO PWR 1000` |
| "Battle Phase: If an Opponent's Hero is in Range, your Opponent's cards give 2000 less Power." | `PLAYED IF TAG ANY OPP IN_RANGE PHASE BATTLE: WEAKEN_CARD 2000` |
| "... give 1000 less Power for each 4 {Dark Army} cards in your graveyard." | `PLAYED IF TAG ANY OPP IN_RANGE PHASE BATTLE: WEAKEN_CARD 1000 PER GRAVE {Dark Army} 4` |

A bonus a `PLAYED` line puts on `CARD_HERO` is kept with the card it went to (the battle's list of played cards), so
whatever takes that card back takes the bonus too.

| verb | effect |
|---|---|
| `NEXT_CARD {Tag} <STAT> <n>` | the next card with the tag the player plays this turn gives its hero that much more ("The next {Lightning} card you play this turn gets an additional +3000 Power.") |
| `WEAKEN_CARD <n> [PER <COUNTER> [arg]]` | in a `PLAYED` line: the card just played gives its hero up to n less Power, never less than nothing; with `PER` (as on `BUFF`) n for each counted thing, e.g. `PER GRAVE {Dark Army} 4` = for each 4 such cards in your graveyard |
| `BOTTOM <p> <n>` | that player puts a card from the hand on the bottom of the deck (their pick) |
| `HEAL_MOD <t> <n> [BY]` | passive: those heroes heal n more ("Whenever a Hero on this Stage is healed, they heal an additional 1 HP." is `HEAL_MOD EACH_HERO 1`); with `BY` it is about the healer: heals from cards played for the hero whose passive it is ("Cards played for X heal an additional 1 HP." is `HEAL_MOD SELF 1 BY`) |
| `HEAL <t> FULL` | to full HP ("When you play this Evolution, X heals to full HP." is `PLAY: HEAL SELF FULL`) |
| `COST <p> <n> …` filters | the words after the amount say which cards: {Tag}s (one of them is enough), a card type (`EQUIPMENT`, `EVOLUTION`, `ACTION`, `ASSIST`, `COMBO`: a combo's extra energy, which like a card never goes under 1 by a discount), `COSTS <n>` (printed cost n), `FOR_SELF` (cards played for the hero whose card it is). "Your Equipment cards cost 1 Energy less.", "Your combos cost 2 Energy less.", "{Mage} cards played for X cost 1 Energy less.", "Your {Fire} and {Explosion} cards that cost 3 cost 1 Energy less." On a card that stays in play a cost line is `PASSIVE` whatever phase the sentence opens with |

"If X has 5 or less HP, his Evolution cards cost 2 Energy less and heal him 3 HP." is two lines:
`PASSIVE IF LOW_HP 5: COST ME -2 EVOLUTION FOR_SELF` and `PLAYED IF TAG ANY EVOLUTION FOR_SELF HP_BEFORE 5: HEAL SELF 3`.

**Tags gained in the match.** `GAIN_TAG <t> {Tag} [TURN]`: on a `PASSIVE` line those heroes carry the tag while the
card is in play ("The equipped Hero gains {Mage}.", "Your Heroes gain {Brave Hero}."); with `TURN` for this turn
("… until the end of the turn"). A gained tag counts like one the hero carries (Marko 2026-11-22): for playing cards
(`FirstTag.play_verdict` takes `RulesEngine.gained_tags`) and for effects (`hero_has_tag`, `BONUS {Tag}`).

**Narrowing the heroes of an action.** `WITH {Tag}` after the arguments keeps the heroes called that or carrying
the tag (`hero_is`); `HP <n>` those with n HP or less. A group narrowed to nobody as an effect's first step means
the card is not played. A hero a card that is not a hero's own speaks of by name (its first tag: "Hyunckel gets +2
Knockback" on an Assist tagged Hyunckel) is written `ALL_FRIENDLY … WITH {Hyunckel}`. In an Assist's ability
"your Hero" is the player's hero acting now: the activated one, or its hero in the battle being fought; with two of its heroes in that battle the player picks (`PICK_SELF`, Marko 2026-11-22).

| verb | effect, and the card text the parser reads |
|---|---|
| `BUFF <group> … PICK WITH {Tag}` | "A friendly Hero with {Brave Hero} in this Battle gets +5000 Power." (`ALL_FRIENDLY_IN_BATTLE`, the player picks among those with the tag); without PICK all of them: "Your {Dark Army} Heroes in this Battle get +3000 Power." |
| `PAY <n>` | the player pays n Energy; an ability that starts with it is not offered without the Energy. "You may pay 2 Energy. If you do, …" |
| `PAY_HP <t> <n>` then `… PAID …` | each of those heroes with more than n HP is asked, one by one, whether it pays n (`PAY_HP_ASK`, an option for its player; Marko 2026-11-22; the HUD shows them all in one window and sends the answers one after another, `FxRuntime.pay_question`); `PAID` is the target for the ones that did. "Each of your {Dark Army} Heroes may pay 1 HP to get +2000 Power." (the heroes in the battle) |
| `KO <t> [HP <n>]` | the hero goes down (a hit for all its HP, so what saves from a KO still can). "KO an Opponent's Hero in Range with 1 HP." |
| `STATUS <t> STONE TURN` | no Power and no damage this turn. "Another friendly Hero in Range has 0 Power and cannot take DMG this turn." |
| `STATUS <t> DOOMED TURN` | the hero is KO'd as the End phase starts. "Your Hero is KO'd during the End Phase." |
| `STATUS <t> STUN <n> [LINKED]` | cannot be activated; n counts this turn, so "next turn" is 2 and "for 2 turns" 3. `LINKED`: it ends when the hero whose card it is is KO'd or ringed out ("… or until X is KO'd or ringed out") |
| `STATUS SELF NO_ROLL TURN` | the hero does not roll this turn ("They cannot roll this turn.") |
| `STATUS SELF FLEE TURN` | "Your Hero loses this Battle without taking DMG. After the Battle, they are ringed out.": its side cannot win the battle, no hit goes to it, and it is ringed out (a full ring-out) when the battle is done. Another hero of its side in the battle loses it with it and takes the hit (Marko 2026-11-23) |
| passive statuses | `BRITTLE` ("If X rolls, this Evolution goes to the graveyard."), `NO_CARDS` ("No cards can be played for X."), `KO_IF_REMOVED` ("If this Evolution is removed, X is KO'd.": a card took it off, not a roll) |
| `SACRIFICE` | the Assist whose line it is goes to the graveyard. "You may put this Assist into the graveyard. If you do, …" |
| `SAVE_KO <t>` | passive on an Assist: the first of those heroes that would be KO'd stays at 1 HP and the Assist goes to the graveyard. "The first time one of your Heroes would be KO'd, they stay at 1 HP instead. Then put this Assist into the graveyard." |
| `SHIELD <t> <n>` | passive on an Assist: before a battle hit of n or less is dealt to one of those heroes, its player is asked whether the Assist goes to the graveyard instead (`PREVENT <hero> <n>` then keeps that hit off). "If X would take 5 or less DMG, you may put this Assist into the graveyard instead." |
| `HEAL_LATER <t> <n>` | heals as the End phase starts. "… your Hero heals 1 HP at the end of the turn." |
| `RING_OUT_DRAW <n>` | if an opponent's hero is ringed out in this Battle phase the player draws n, once. Read after a SACRIFICE sentence |
| `TELEPORT <SELF|FRIENDLY> <n|STAGE>` | to a free hex up to n away, or (STAGE) a free hex of a stage in SELF's range; walls and balls in between do not matter. "Your Hero moves to an empty space up to 10 spaces away.", "Move another friendly Hero in Range to an empty space on a Stage in Range." |
| `APPROACH <n>` | SELF steps up to n hexes towards the nearest opponent hero of its battle, until next to it. "Your Hero moves 2 spaces towards the nearest Opponent's Hero." |
| `RETURN_LATER SELF` | as the End phase starts the hero goes back to where the Battle phase found it (`GameState.battle_snapshot`), also from its start zone; not when KO |
| `KNOCKBACK <t> <n> RANDOM` | each hero its own direction, drawn by lot. "When this Stage is revealed, Knockback each Hero on it 5 spaces in a random direction." |
| `BUFF MOST_ASSISTS … PICK` | like `MOST_ENERGY`, by Assists in play. "… the player with more Assists chooses one of their Heroes in this Battle. That Hero gets +3000 Power." |
| `DUEL_HAND <STAT> <n> PICK` | each player with a hero in the battle shows a card from the hand (their pick, it stays in the hand); the higher cost wins and picks one of their heroes for +n; a tie nobody, an empty hand shows 0 |
| `DRAIN_STAGE <n>` | n of the opponents' Energy leaves the stage SELF stands on (from whoever holds the most). "Remove 5 of your Opponent's Energy from that Stage." |
| `CURSE_STAGE` | for the rest of the match no Battle Phase cards for the other sides' heroes standing on the stage SELF stands on (`StageState.cursed_by`) |
| `REVEAL_STAGE` | a face-down stage of an opponent in SELF's range turns face up (its reveal effect runs for SELF) |
| `NEGATE_LAST [{Tag}] [RANGE <n>]` | the last Battle Phase card an opponent played in this battle is undone when it has the tag, or was played for a hero with n Range or more: it loses the stats it gave (`gave_phase` / `gave_turn` kept with the card) and its effects that still wait; what already happened stays. Otherwise the card is not played |
| `REMOVE_ASSIST OPP`, `GAIN_ASSIST` | one of the opponent's Assists goes to their graveyard (the card's player picks); the same turn GAIN_ASSIST brings it into play on that player's side |
| `EQUIP_OTHER [{Tag}]` | on an Equipment: it goes on another hero of the player in the range of the hero it is played for, one with the tag (the move's `wearer` names it when several fit), and it is played in the phase its sentence opens with |

`COST_DAMAGE` on an Evolution is paid as it goes on ("As an additional cost, X takes 3 DMG.").

## Words that came with JO1, Team Bucciarati (2026-11-30)

Tested in `tests/test_jo1_fx.gd` on small cards with an fx line each; the mechanics behind them are in
`docs/rules.md` ("What the Team Bucciarati set added to the engine"). The text parser does not read these
sentences: the cards carry their fx.

**A new WHEN: `WOULD_KO`.** A card in the hand with such a line may be played as the hero it is played for would
be KO'd, in any phase, paid at once; the colour and the first tag still have to fit. Its player is asked (let the
hero fall, or play one of the cards), and no hit reaches the hero meanwhile. On an Action the line's actions are
what the card does (`WOULD_KO: DISCARD_PICK OPP 1; DRAW ME 1`); the hero still falls. On an Evolution the line is
bare (`WOULD_KO:`). Either way the card is played at no other time (decided 2026-11-30: Borrowed Time is not put
on a healthy hero). It answers the DMG of a ring-out too: such an Evolution then goes on the hero in its start zone
(2026-12-21).

**Conditions:** `LOSE` waits for the battle like `WIN` ("If you lose this Battle, …"). `STAYS`: the hero is its
player's activated hero and Stays this turn; with REQUIRE it is "Play this card only if your Hero Stays this turn."

**Targets:** `OTHER` (one other hero the player picks, friend or foe: "another Hero in Range", "a Hero in
Range"), `SELF_OR_FRIENDLY` ("your Hero or a friendly Hero in Range": the range is for the others), `LAST` (the
hero the action before it picked: "They also heal 2 HP"), `ALL_ENEMY_IN_BATTLE` ("each Opponent's Hero in this
Battle"), `ALL_OTHER_IN_BATTLE` ("each other Hero in this Battle, friendly or not"), `ALL_HIDDEN` (the player's
heroes hidden in a companion).

`BONUS` as an action's last word: the action counts only for a hero of the card's bonus colour. It keeps a colour
bonus in the line of the action it adds to, so `LAST` still names the hero just picked:
`POSTROLL RANGE: CLEANSE SELF_OR_FRIENDLY; HEAL LAST 2 BONUS` ("Yellow Bonus: They also heal 2 HP.").

| verb | effect, and the card text |
|---|---|
| `ZIPPERS <n>` | a pair of Zippers on two empty hexes up to n from SELF, not on a stage; the player picks both. "Place a Zipper on each of 2 empty spaces up to 6 spaces from your Hero." |
| `CLOUD` | a Virus Cloud on an empty hex the player picks (with `RANGE`: one SELF reaches); it is SELF's cloud. "Place a Virus Cloud on an empty space in Range." |
| `INFECT <t>` | those heroes become Infected. "… each other Hero in this Battle becomes Infected, friendly or not." |
| `SEE_AIMS` | this turn the player sees where the opponent's heroes aim before launching |
| `KICK <t>` | this turn that hero's ball may be kicked once while it rolls |
| `SLOW <t>` | this turn those heroes' balls move at half speed. "Choose an Opponent's Hero in Range. This turn, their ball moves at half speed." |
| `REWIND <t>` | that hero goes back to where it was as this turn began; only a hero that can be is offered. "Put a Hero in Range back where they were at the start of this turn." (`REWIND OTHER`) |
| `SWAP_BODIES` | two heroes the player picks swap bodies (with `RANGE`: two in SELF's range, not SELF) |
| `ARROW_CORE` / `LADYBUG` | the Arrow Core on a hex drawn by lot far from every hero / a Ladybug Core on an empty hex the player picks (with `RANGE`: one SELF reaches) |
| `STATUS <t> NO_BATTLE TURN` | starts and joins no battle this turn. "Your Hero can't be in a Battle this turn." |
| `STATUS <t> NO_ENERGY TURN` | opens no stage for its player's energy this turn. "They can't put Energy into a Stage this turn." |
| `STATUS <t> NO_ROLL 2` | "can't Roll next turn": this turn and the next. Next turn the hero may be activated to Stay; in its start zone it cannot be activated |
| `STATUS <t> NO_KO TURN` | "can't be KO'd this turn; they stay at 1 HP instead" |
| `STATUS <t> NO_INFECT TURN` | "don't become Infected this turn" |
| `STATUS SELF SOFT_BODY TURN` | "Your Hero takes no DMG in this Battle. The knockback they take this Battle is doubled.": no hit lands while the battles are fought; it ends with the battle |
| `STATUS SELF DOUBLE_KB TURN` | with `BATTLE IF WIN`: the winner knocks twice as far (and still deals its DMG) |
| `STATUS SELF SPARE_FRIENDS TURN` | "This turn, your Hero's ability doesn't affect friendly Heroes.": the groups of the hero's own card leave its side out |
| `STATUS SELF UNDEAD` | passive, on a temporary Evolution with 0 HP: the hero stays at 0 HP, no hit moves it and it cannot heal; it falls when it loses a battle (not the one the form was played in, not while it has NO_KO), leaves the map, or the form ends |
| `HIT_ALL [NOT_DMG <n>]` | with `BATTLE IF WIN`, armed as the card is played like FULL_HIT: the winner's hit lands on every loser it reaches, one hit each; not while it has exactly n DMG. "… your Hero deals their DMG to each Opponent's Hero in this Battle they reach. If your Hero has exactly 4 DMG, this does nothing." |
| `AIM_KNOCKBACK` | with `BATTLE IF WIN`, armed as the card is played: before the knockbacks are dealt the card's player says which way each loser flies (an `option` choice: the usual way, or one of the six directions; the decision carries `hero`) |
| `DAMAGE <t> TAKEN` | what SELF took in its battle. "If you lose this Battle, each Opponent's Hero in this Battle takes the same DMG your Hero takes." is `BATTLE IF LOSE: DAMAGE ALL_ENEMY_IN_BATTLE TAKEN` |
| `COPY_STATS <t> TURN` | SELF has that hero's DMG, Power, Range and Knockback this turn (as they are now); HP and weight stay |
| `COPY_LAST` | the effects of the last Battle Phase card an opponent played in this battle run for SELF: no cost, no stat box, and its colour and first tag are not asked. Not played with nothing to copy |
| `NEGATE_LAST` | with no filter: "Put the last Battle Phase card your Opponent played into the graveyard." |
| `CLEANSE <t>` | the bad effects an opponent put on those heroes go: Infected, NO_ROLL, NO_CLAIM, NO_ENERGY, NO_BATTLE, STUN, DOOMED and half speed. What the hero's own side put on stays (each status remembers who put it on) |
| `DISCARD_PICK <p> <n>` | the card's player looks at that player's hand and picks the card that is discarded |
| `COST <p> <n> … TURN NEXT` | a turn's cost change for one card: the first card it fits uses it up. "The next Evolution you play this turn costs 2 Energy less." |
| `MIN_COST <n>` | on the card itself (`PLAY: MIN_COST 3`): it never costs less than n, whatever discounts say. "This Evolution can't cost less than 3 Energy." |
| `CORE_LIMIT <t> <n>` | passive: that hero's own `DEACTIVATE_CORE … UPTO` may take up to n. "The equipped Hero's ability can deactivate up to 3 Cores." |
| `HEAL_MOD <t> <n> ABILITY` | passive: heals done by that hero's own card heal n more. "The equipped Hero's ability heals 1 additional HP." |
| `SACRIFICE` | also on an Equipment: the card whose line it is goes from its hero to the graveyard. "You may put this card into the graveyard. If you do, …" |
| `JOIN FRIENDLY <n>` | SELF moves to a free hex next to a friendly hero (with `RANGE`: one in its range); when a battle starts this turn with both in it, each gets +n Power |
| `DRAW_LATER <p> <n> [NO_BATTLE]` | draws as the End phase starts; `NO_BATTLE`: only if SELF was in no battle this turn |
| `SOFT_WALL` | the player picks a wall (with `RANGE`: in reach) or an empty hex for a new one that lasts the turn; this turn a ball that hits it stops where it hit |

**Stage words** (on a Stage's `PASSIVE` line): `BUFF EACH_HERO … STAYS` (only a hero that Stays this turn), `COST ME
<n> <filters>` (cards played for a hero standing on the stage), `SILENCE` (in a battle the heroes on it have no
ability of their own; equipment still works), `KB_BONUS <n>` (a battle's knockback is n more when the loser or the
winner it flies from stands on it), `KO_DRAW <n>` (the player of a hero KO'd on it draws n). `REVEAL: DRAW ME 2`
draws for the player whose hero turned the stage face up.

Written by the runtime, never by hand: `ZIPPER_HEX`, `BODY`, `KB_DIR`, `KO_REACT`, `JOIN_HEX`.

## Words that came with DQ2 (2026-12-09)

`START` is a WHEN like the other phases: on a card in play the line fires as the Start phase begins
(`START: SCRY`).

**Conditions**

| condition | holds when |
|---|---|
| `HAS_EVO` | SELF has an Evolution on (a temporary one counts) |
| `OPP_TAG {Tag}` | an opponent's hero in SELF's battle carries the tag (or is called that) |
| `TWO_ON_ONE` | SELF's battle has another friendly hero in it and exactly one opponent's hero |
| `NO_BATTLE` | SELF was in no battle this turn (a battle the opponent started counts as one). `END IF NO_BATTLE: REMOVE_EVO SELF` |
| `PUT_ENERGY` | asked only as the player's Energy goes into the stage SELF stands on: `END IF PUT_ENERGY: HEAL SELF 1` runs then, once per stage, and never from the End phase by itself |
| `KO_LAST_TURN` | the player's side KO'd an opponent's hero last turn. A KO is a side's when its hero dealt it (a battle or a card) or when the DMG of a ring-out its ball or knockback caused took the hero; a trap's, a status's or the turn's end is nobody's |
| `IN_PLAY {Name} [{Name}…]` | every card named is in play on the player's side: an Assist, or an Equipment or Evolution on one of its heroes |
| `ALLIES {Tag} <n>` | at least n of the player's heroes with the tag are in the battle being fought |
| `GRAVE_CARD {Name}` | a card called that is in the player's graveyard. With REQUIRE on any card type: `PLAY: REQUIRE GRAVE_CARD {Name}` |
| `WIN_HALF` | waits for the battle like `WIN`: won, against an opponent's hero that had half its HP or less as the winner was named (before that battle's hits) |
| `WIN_FIRST` | "If you win this Battle, you may …": the winner is named and its hit is not dealt yet, so the line may still change that hit (`MELT` + `BUFF SELF DMG`). Asked once a battle, by a card in play (Assist, Equipment, a hero's own) or one played for the battle, and only when the win reaches somebody and the line can start. SELF is the card's own hero; for an Assist its player's activated hero if that one hits, else the first that does. A Core that falls off the loser falls before it |

`REQUIRE` is now asked for a card of any type, not only an Action. A battle-end condition (`WIN`, `LOSE`,
`WIN_HALF` …) on an Assist's `BATTLE` line waits for the battle its player's hero is in, as a hero's own line does.

**Narrowing a group** (after the action, like `WITH {Tag}`): `WEARS {Tag}` (only heroes with an Equipment that has
the tag), `HURT` (only heroes that took DMG in the battle being fought). `WITH` and `WEARS` also narrow a
`PASSIVE: BUFF`. `PICK BY_OPP`: the opponent of the card's player picks the one hero.

**Counters:** `PER HP <n>` (one for each n HP SELF has; without a number each HP), `PER OPP_HP <n>` (for each n HP
of the opponent's hero in the battle with the most HP).

**A stat:** `WGT`, only as `PASSIVE: BUFF EQUIPPED WGT <n>` on an Equipment, with no condition: the hero that wears
it weighs that much more (its ball, its mass and, from weight 4, its seven hexes follow).

| verb | effect |
|---|---|
| `PERMANENT [RING_OUT]` | passive, on an Equipment or Evolution: no card removes it from its hero (a KO still takes everything). `RING_OUT`: the Equipment also stays on through a ring-out |
| `REMOVE_EQUIP <t> {Tag} [ALL]` | one Equipment with the tag comes off that hero (the card's player picks which when there are several; `-` for any tag); `ALL`: every one. A card that cannot be removed is never offered. `UNEQUIP <hero id> {Tag}` is the step the runtime writes for the pick |
| `REVIVE <n>` | a KO'd hero of the player comes back in its start zone as the base hero with n HP; with several out, the player picks. Not played with nobody out |
| `DIG <n> {Tag}` | the player looks at the top n cards of the deck (only that player sees them) and may take one with the tag into the hand, shown to everyone; the rest go to the bottom in a random order |
| `SCRY` | the player looks at the top card of the deck and may put it on the bottom |
| `SET_HP_LATER <t> <n>` | as the End phase starts those heroes are at n HP |
| `SET_COST <ME\|OPP> <n> [filters] NEXT [LATER] [IF_KO]` | the next card it fits costs n when that is less than its price; `LATER`: the next turn's first such card instead; `IF_KO`: only if the player KO'd an opponent's hero this turn |
| `TALLY <n>` | counts on the card whose line it is (the count stays with the card while it is in play); the actions after it run on the n-th time only, and the count starts again |
| `LOCK_STAGE <turns>` | the stage SELF stands on is locked for that many turns, this one counted: heroes on it (also ones that come later) can't Roll and can't be in a battle, and no Energy goes into it. Needs a stage under SELF |
| `MOVE_STAGE <reach>` | the stage SELF stands on (a claimed one too, not a locked one) is moved: the player picks where its middle goes, up to that many hexes off, anywhere on the map as far from the other stages as the setup asks. Every hero and companion on it rides along, and the Energy in it, its claim, its terrain and its lock stay with it. Where it lands, walls break, a hero a rider lands on moves to the nearest free hex of the stage, and cores fly off to random free hexes nearby. Needs a stage under SELF |
| `COPY_ABILITY <t> [TURN]` | this turn SELF has that hero's ability (the card it plays as now) in place of its own; its numbers, tags and size stay its own |
| `TRADE_IN {Name} <n>` | on the card itself: a card called that may go from the hand or from the hero into the graveyard, then this card costs ±n. The play asks (`trade`: `hand`, `hero` or `none`); from the hero it makes room for an Equipment |
| `MELT {Tag} [{Tag}]` | any number of the player's equipped cards with the first tag go to the graveyard, one question each; a card with the second tag counts twice. `PER COUNT` after it is how much; with none put away the rest of the line does not happen. On an `IF WIN_FIRST` line the question also says what the hit is and what each card would add to it (`hit`, `adds`) |
| `TUCK <n>` | the Assist whose line it is goes into its player's deck as the n-th card from the top |
| `BATTLE_PRIZE <n> [filters]` | each player on the winning side of the next battle with a winner plays their next card that fits for ±n |
| `WALK <t> <n>` | a `ROLL` line of a card in play: that hero, if it Rolls this turn, may move up to n spaces instead of being thrown. Its player picks the walk in secret where the aim goes, and it is made as the throws go off. Walking is its Roll: it does not Stay; a hero that can't Roll, or is in its start zone, has no walk |
| `DISCARD_FOR_LAST` | the player discards half the printed cost, rounded up, of the last Battle Phase card an opponent played in this battle; not offered with too few cards in the hand. Followed by `NEGATE_LAST` |

**COST filters** (after the amount, with the others): `FOR {Name}` (cards played for a hero called that or
carrying the tag), `IN <PHASE>` (only while the game is in that phase), `NOT {Tag}` (cards without the tag),
`FIRST` (the first card each turn that the line fits). `ONCE` on a `PASSIVE` cost line: one card a turn gets it,
and the card that got it uses it up: `PASSIVE ONCE: COST ME -1 FOR {Name} IN BATTLE`.

**A discount for one card waits for a card it saves Energy on** (`FIRST`, `ONCE`, `NEXT`, `SET_COST`,
`BATTLE_PRIZE`): a card that already costs 1, or that the other discounts took to 1, does not use it up. With
several of them on one card, only as many as it takes are used; the one that lasts longest is kept. An ability that
only gives such a discount (`DEACTIVATE_CORE SELF 1; COST ME -3 {Tag} TURN NEXT`) is not offered while its player holds
no card it would save on that a hero acting now may be given.

**Words that changed:** `MOVE SELF <n> PER <counter> … MAY` (so many spaces for each counted thing; `MAY`: the
hero may stay, its own hex is an answer, and with nowhere to go nothing is asked). `TERRAIN <name> ENEMY [<turns>]`
(the stage an opponent's hero of this battle stands on, the player picks when there are several, with none the
card is still played; a number: for that many turns, this one counted, then the stage has its own ground again).
`STATUS <t> NO_CARDS <n>` (no card is played for that hero; CLEANSE takes it off) and `STATUS <t> WARDED TURN`
(outside the Battle phase the hero takes no DMG and no knockback: not from a hero, a card or a trap of the other
side, a ring-out the other side's ball caused, terrain or a status such as Infected. Only its own side's doing
reaches it: the DMG its own card costs, and a ring-out it rolled itself into), and `STATUS <t> GHOST TURN` (this turn the hero's ball, when it is thrown, passes
through the other balls and the walls and picks up no cores; it stops as any ball does, and on a taken hex or in
a wall it sits on the nearest free hex; a knockback moves it as usual. "This turn, when your Hero Rolls, their
ball passes through other balls and Walls and doesn't pick up Cores."). A `RANGE` line with `FRIENDLY` or
`SELF_OR_FRIENDLY` or `ENEMY` in the Battle phase reaches any such hero in range, in the battle or not ("an Ally in Range",
"an Enemy in Range"); without `RANGE` it is one in the battle.

## Words that came with the card rework (2026-12-26)

Tested in `tests/test_rework_fx.gd` on small cards with an fx line each. The text parser does not read these
sentences: the cards carry their fx.

**A new WHEN: `CORE_USED`.** The line fires each time a hero spends a Core or deactivates one (an ability, a
card's cost), with SELF = that hero: a stage's line for a hero standing on it, a line of a card on the hero for
that hero, an Assist's for its player's heroes. `ONCE` on such a line is once a turn for each player.
"Once Per Turn: When a Hero on this Stage spends or deactivates a Core, they get +2000 Power this turn." is
`CORE_USED ONCE: BUFF SELF PWR 2000 TURN`.

**An action that hangs on a count.** `IF_NONE` and `IF_COUNT <n>` as an action's last words: it runs only when
the count the actions before it left is 0, or at least n. The count is what `DEACTIVATE_CORE`, `MELT` and
`REVEAL_CORE` leave behind (the number `PER COUNT` reads). Such a step for a hero somebody picks is left out
when there is nobody to pick; what came before it has already happened.

| card text | fx |
|---|---|
| "Look for Mines under all Cores in Range. If you find none, draw 1 card." | `PREROLL RANGE: REVEAL_CORE; DRAW ME 1 IF_NONE` (with spent cores REVEAL_CORE counts the mines under the cores it looked at that the player did not know of: not its own, nor one it has seen before. With no core in range the card is not played) |
| "X may deactivate up to 2 Cores. If she deactivates 1, she heals 3 HP. If she deactivates 2, she heals 3 HP, an Opponent's Hero in Range takes 3 DMG, and both Cores land on random empty spaces." | `POSTROLL ONCE OPTIONAL RANGE: DEACTIVATE_CORE SELF 2 UPTO; HEAL SELF 3 IF_COUNT 1; DAMAGE ENEMY 3 IF_COUNT 2; SCATTER_CORES IF_COUNT 2` |

Such an ability is offered only when one of its steps would do something with the cores its hero has (one core at
full HP: not offered; two cores and an opponent in range: offered).

| verb or word | effect |
|---|---|
| `SCATTER_CORES` | the cores this effect deactivated do not wait to be put back by hand: each lands on a random empty hex, as a spent one does |
| `LADYBUG CORE` | "Turn a Core in Range into a Ladybug Core.": the player picks a plain core lying on the table (with `RANGE`: one SELF reaches; not one of Bochet's, not one in its crystal, not a special core). It is a Ladybug Core where it lies; the first hero to touch it is healed, and the core underneath is itself again and lands on a random empty hex. Mines under it stay under it |
| `IF OPP_EQUIPPED` with no tag (or `ANY`) | an opponent's hero (in a battle: one of that battle) has any Equipment. "If an Opponent's Hero in this Battle has an Equipment, your Hero gets +1000 Power." |
| `SALVO` | on a token card (`PLAY: SALVO`): "You may play any number of X Tokens at once." The move `play_card` takes `count`; that many go as one play (one turn of the card round), all or none |
| `KEEP_TOKENS {Token name} <n>` | passive: "Your X Tokens stay at the end of the turn. You can have up to n." The tokens called that are not taken by the end of the turn, and no more than n of them are made while the card is in play |
| `RECYCLE <p> 1 <TOP\|BOTTOM> PICK` | "you may put a card from your graveyard on top of your deck": the player picks any one card of that graveyard, or none (the first option) |

**More filters for a `PLAYED` line:** `HP_COST` (the card made its hero pay DMG as an additional cost),
`FOR {Name}` (it was played for a hero called that or carrying the tag: an Assist's line about one hero), and
`ONCE` in the head is `MAX 1`.

| card text | fx |
|---|---|
| "Battle Phase Once Per Turn: When X takes DMG from the additional cost of a card, she gets +1 DMG." (an Assist) | `PLAYED ONCE IF TAG ANY HP_COST FOR {X} PHASE BATTLE: BUFF CARD_HERO DMG 1` |
| "… you may put a card from your graveyard on top of your deck." | `PLAYED ONCE IF TAG ANY HP_COST FOR {X} PHASE BATTLE: RECYCLE ME 1 TOP PICK` |
| "Cards with an additional cost of DMG played for the equipped Hero get +1000 Power." | `PLAYED IF TAG ANY HP_COST FOR_SELF: BUFF CARD_HERO PWR 1000` |

A core an effect deactivates after a choice ("up to 2") is asked back as soon as the effect has nothing more to
ask, in the same phase.

### Table combos

A Combo card with `comboKind: "table"` is made of two or three cards already in play: Assists of the player and
Equipment, all of it on one hero. "You have every part on the table: pay and fire, once a turn." The move is
`table_combo {combo, hero?}` in any card round when the player is to act; it costs the combo's X and each combo
fires at most once a turn. `RulesEngine.table_combo_options(s, slot)` lists what could fire now.

SELF is the hero that wears the combo's Equipment (with no Equipment in it: always the
activated one). Its lines read in two ways:

- **`PLAY` lines run when it fires.** The cards stay on the table unless a line sends them away:
  `DISCARD_PART {Name} [{Name} …]` puts the player's cards in play called that into the graveyard.
  "A and B go to your graveyard. Each Opponent's Hero in X's Range takes 3 DMG." is
  `PLAY RANGE: DISCARD_PART {A} {B}; DAMAGE ALL_ENEMY_IN_RANGE 3`.
- **Any other line keeps the combo in play** on that hero (`PlayerState.table_combos`), as an Equipment's lines
  are: "X gets +1 Range while all three are equipped to him." is `PASSIVE: BUFF SELF RNG 1`. It ends the moment
  one of its cards leaves the table or the hero does (event `table_combo_lost`); having the cards again does not
  bring it back, the player pays again.

### A shot, colours, a banned tag, a stopped move

| verb | effect |
|---|---|
| `SHOT <n> [FROM {Name}]` | "Aim a shot in a straight line from X. The first Hero it hits takes 1 DMG, friendly or not.": the player picks a hero with nothing between it and the shooter on the straight line from one to the other (a wall, another hero or a companion is in the way), friend or foe; it takes n DMG. The shooter is SELF, or with `FROM {Name}` the player's hero called that (an Assist's line). Not offered when nobody is in line. `POSTROLL ONCE OPTIONAL: SHOT 1 FROM {X}` |
| `ANY_COLOR {Tag}` | passive, on a hero or a card on it: "X can play {Tag} cards of any color." The first tag rule still decides whether the card may go to that hero. Deck building knows it too: with the hero (or its Evolution with this line) in the deck, {Tag} cards of the other colours may go in |
| `BAN_TAG {Tag}` | passive, on a hero: "{Tag} cards can't be played in a Battle against this Hero." The other side plays no card with the tag in a battle this hero is in; its own side does |
| `STOP_MOVES {Name} <reach> <energy>` | passive, on an Assist: "When an Opponent's card or ability would move a Hero who is within <reach> spaces of X, you may pay <energy> Energy. If you do, it has no effect." Before the card's lines or the ability run, the game asks the Assist's player (decision `stop_offer`: `choose {value: true}` pays, `pass` lets it through). Paid: the card or ability does nothing, though it was played, paid for and used. Asked only when the player has the Energy and one of the heroes the card could move (every hero a moving action could be pointed at: KNOCKBACK, MOVE, SWAP, TELEPORT, REWIND, JOIN, REVERSE_ROLL, MOVE_STAGE) stands within reach of X, X included, where they stand before anything moves. A throw is no card: nothing stops it |

### The Roll phase

| verb | effect |
|---|---|
| `SWAY <target>` | "This turn, your Hero's ball sways as it rolls.": a turn mod the table reads (`RulesEngine.sways`, `BallBody.sway`): the ball's heading swings from side to side, so it snakes along the line it was sent on. `PREROLL: SWAY SELF; BUFF SELF PWR 3000 TURN; BUFF SELF KB 3 TURN` |
| `LEAP <reach> <knockback> [<dmg>]` | "Roll Phase: Instead of rolling, your Hero lands on an empty space up to n spaces away. Each Hero next to them takes d DMG. Knockback each Hero next to them k spaces, away from your Hero.": the card is picked where an aim goes (`aim {leap: hex, card: id}`, `RulesEngine.leap_options`), in secret like a walk, and is played and paid as the throws go off. The hero lands (a hex free of heroes, walls and companions; it picks up nothing, and a core it lands on flies `knockback` hexes in a random direction, into the hands of a hero in its way), every hero next to it there, its own side's too, takes the DMG (if any) and is then knocked back, and it is not thrown this turn. The card is not among those offered after the roll. `ROLL: LEAP 6 3 1; DAMAGE SELF 1` |
| `EXTRA_BALL <wt>` | "Roll Phase: After your Hero's roll, roll X from their space. He hits Heroes like any ball. When he stops, he leaves the map.": played from the offer after the roll; its player aims once more and the table throws a ball of that weight that is no hero (`GameState.extra_ball`, id `extra:<slot>`, the only entry of `pending_rolls`). It takes no cores, what it pushes is its player's doing, and it is gone when the roll is applied. **The table does not throw it yet**: until the match scene does, a card with this line must not be confirmed |
| `REVERSE_ROLL` | as before: "After your Hero's roll, return them to where they started this Roll Phase." is `ROLL: REVERSE_ROLL` |

### Meals

A meal is a special core a cook's card puts on the table (`CoreState.MEAT`, `CURRY`, `DESSERT`; `cook` is the
hero that made it). Whoever touches one first eats it, friend or foe, and it takes no room on the hero: Meat heals
that hero 2 HP, Spicy Curry gives it +1000 Power this turn, Dessert lets its player draw 1 card. A player has 2
meals on the table at most.

The cook does not eat its own meal, it serves it: when its ball touches one, the nearest friendly hero in its Range
gets it (`meal_served`, `meal_eaten`). With nobody that near the meal stays where it lies (`meal_left`), and when
the cook stops right on it the meal moves to a free hex beside the ball. During a roll the table tells who was
nearest as the ball touched the meal (`RulesEngine.core_touch` answers `serve` with the friends and the reach;
`CoreField` signals `served` or `left` and writes `to` into the roll's core touches); without a table the rules
judge by where the heroes lie, and of two as near the one with less HP eats.

| verb | effect |
|---|---|
| `MEAL <n>` | "Place n Meals of your choice on empty spaces in Range.": for each, the player picks the meal, then an empty hex SELF reaches. Only as many as fit under the cap of 2; with 2 lying already the card is not played |
| `MEAL RANDOM [FOR {Name}]` | a random meal on a random empty hex in the cook's Range; nothing when there is no room. `FOR {Name}`: the cook is the player's hero called that, and nothing happens while it is not on the map ("End Phase: If X is on the map, place a random Meal on a random empty space in his Range." on an Assist is `END: MEAL RANDOM FOR {X}`) |

## Words that came with DQ3 (2026-12-28)

**Conditions**

| condition | holds when |
|---|---|
| `SAME_STAGE <n> [ALL]` | at least n of the player's heroes stand on the same stage, one turned face up and not claimed (as `ON_STAGE`). `ALL`: every hero the player has, and at least n, so not while one of them is KO'd |
| `FEWER_STAGES` | an opponent has claimed more stages than the player |
| `OPP_LEADS <n>` | (2026-12-30) an opponent has at least n points more than the player; in CLASSIC, which has no points, every claimed stage counts 3 |
| `QUIET_TURN` | there was no battle this turn, anyone's |
| `WEARS {Tag}` | SELF wears an Equipment with the tag |
| `FULL_HP` | SELF is at full HP; on an Action that is read as the card is played |
| `IN_START` | SELF is in its start zone. `PREROLL: REQUIRE IN_START; …` |
| `WON_LAST_TURN {Tag}` | a hero of the player with the tag (or called that) won a battle last turn. The tag is the one it carries now. `PREROLL: REQUIRE WON_LAST_TURN {X}; …` |
| `FALLEN {Tag} <n>` | heroes of the player with the tag (or called that) were KO'd at least n times in this match; the same hero counts every time. The tag is the one it carried as it fell |

**Counts of the match**, kept on the hero (`HeroState.dealt`, `lost`, `taken_turn`; the first two outlive a KO and coming
back, the last starts again each turn):

| counter | is |
|---|---|
| `PER DEALT <n>` | one for each n DMG SELF dealt in this match. Only HP that really came off counts (a hit for 5 on a hero with 2 HP is 2), so not what was paid with cards from the hand; its own side's heroes count, itself does not |
| `PER LOST <n>` | one for each n HP SELF lost in this match, HP it paid too |
| `PER TAKEN_TURN [<n>]` | one for each (n) DMG SELF took this turn |
| `PER ALLY_IN_BATTLE` | one for each other friendly hero in SELF's battle |

`DRAW` reads `PER` too: `DRAW ME 1 PER TAKEN_TURN`.

**Narrowing a group:** `ALONE` (only a hero that is the only one of its side in the battle being fought):
`PASSIVE: BUFF ALL_FRIENDLY PWR 2000 WITH {X} ALONE`.

**Discarding, paying, drawing**

| verb | effect |
|---|---|
| `COST_DISCARD <n> [PHASE <P>]` | "As an additional cost, discard n (Battle Phase) cards.": without that many (the card itself does not count) it is not played; with more its player picks. Whoever copies the card (`COPY_LAST`) pays nothing. Cards discarded as a price never count as DMG |
| `DISCARD_ANY [{Tag}]` | the player discards 0 or more cards from the hand, only ones with the tag when it names one. `COUNT` is how many: `BATTLE: DISCARD_ANY; BUFF SELF PWR 2000 PER COUNT` |
| `PAY_UPTO <n>` | the player pays 0 to n Energy, no more than it has. `COUNT` is how much (`PER COUNT`, `IF_COUNT 4`). As an ability it is not offered without Energy; on a `BATTLE` line of a card in play it asks only a hero that is in a battle |
| `SHUFFLE_THIS` | "Then shuffle this card into your deck.": the card just played leaves the graveyard for the deck |
| `DRAW_PLAY {Tag} <n>` | "Draw 1 card. If it is a {Tag} card, you may play it for n Energy this turn.": only its player learns whether it fits (the mark is a `secret` turn mod, `NetProtocol.redact`) |
| `DIG <n> {Tag} SHOW_ANY` | "… You may reveal any number of {Tag} cards from them and add 1 of them to your hand.": `COUNT` is how many were shown. `DIG_TAKE` is the step the runtime writes for the one taken |
| `SET_COST ME <n> COMBO PART {Tag}` | under `PASSIVE`: "Your combos with an {Tag} card cost n Energy.": combos with such a card among the ones they are made of; never dearer than printed |

**Undoing a card:** `NEGATE_LAST` takes more words. `COSTS_UPTO <n>`: only when the last card's printed cost is n or less.
`TAKE`: "Your Hero gets its Power bonus.": the Power of the undone card's stat box goes to SELF until the end of the phase,
not what the card's text gave (event `power_taken`). `BATTLE: NEGATE_LAST {Haki} TAKE`. Only the very last card of the
opponent is ever looked at: one without the tag played after it covers it.

**Three WHENs that answer something that happened** (a card in play; `GameState.triggers`, `FxRuntime.fire_triggers`):

| WHEN | fires |
|---|---|
| `DISCARDED` | once for each card its player discards: by an effect, as a price, in place of DMG, to stop a ring-out's point. A card that is played is not discarded |
| `DEALT` | once for each hero SELF's hit took HP off, or KO'd. The line of SELF's own card, or of its player's Assist for each of its heroes (`IF FOR {Name}` for one). DMG paid with cards from the hand is none |
| `HURT` | once for each hit that took HP off SELF. `IF BY_OPP [PHASE <P>]`: only an opponent's doing (not a price it paid, its own side's hit, a mine, terrain), taken in that phase. A hero the hit KO'd has nothing in play to answer with |

They are collected while a move is resolved and answered after it, knockbacks included, before anything else happens; the
lines one at a time, the player with the initiative first. `ONCE` is once a turn for that card on that hero. `OPTIONAL`
("may") asks: a line that picks a hero offers SELF for "nobody" (`"none"` in the decision), a `MOVE SELF` its own hex, any
other line is a yes or no. `OTHER` on a `DEALT` line ("another Hero") is never the hero that hit was on. `QUIET` on a `DAMAGE` ("This DMG doesn't trigger Assists or Equipment"): that DMG sets off no
`DEALT` and no `HURT` line.

**A KO that does not come.** Only one thing answers it, in this order: what already holds this turn (`NO_KO`, `REBIRTH`, a
last stand under way), the hero's own Equipment, an Assist, then a `WOULD_KO` card from the hand.

| verb | effect |
|---|---|
| `SAVE_KO EQUIPPED` | on an Equipment: the hero stays at 1 HP, the Equipment goes to the graveyard |
| `LAST_STAND <reach> <n>` | on an Equipment, `PASSIVE`: the hero stays at 0 HP and plays on; DMG does nothing to it (healed above 0 it can be hit down to 0 again). In the End phase, before Energy goes into the stages, every other hero up to `reach` hexes away takes n DMG, friendly or not, as its doing, then it is KO'd (event `last_stand_blast`). It is armed for good: healing or losing the Equipment does not stop it. A hero that leaves the map before that is KO'd at once and nothing goes off. Several go off one by one, the player with the initiative first |
| `REBIRTH SELF` | `BATTLE`: while its side lost this battle the hero stays at 1 HP instead of being KO'd (its hits and its knockback) and is healed to full as the End phase starts |
| `HIT_BACK <n>` | `BATTLE`: an opponent's hero that deals SELF DMG in this battle takes n times as much, once the losers have flown. The whole hit that landed on the hero counts (not what was paid with cards), also what `NO_KO` kept from it. DMG given back is not given back again |

**What stays on a hero** (`GameState.lasting`, `HeroState.kept_tags` / `handed`); a KO ends all of it.

| verb | effect |
|---|---|
| `SLEEP <t> DRAW <n>` / `SLEEP <t> HEAL <n>` `[NOT_IN_START]` | its player draws n, or it heals n, as every End phase starts, this one too. "This effect ends if your Hero is activated, enters a Battle" and, with `NOT_IN_START`, "or is in the start zone". The same card twice on one hero counts once |
| `MARK_HITTERS <pwr> <dmg> <turns>` | `BATTLE`: an opponent's hero that deals SELF DMG in this battle has that much less until the end of the turns-th turn (1 is this one). Once a card, at once, also when the hit KO's SELF. A bad effect: `CLEANSE` takes it off |
| `GRUDGE ENEMY <n>` | names a hero of the opponent wherever it is (not one that is KO); SELF has +n Power in a battle with it this turn |
| `HAND_OVER {Name}` | every Core and Equipment of SELF goes to that hero of the player, who has to be on the map (else the card is not played) and is `LAST` for the actions after. It wears them whatever its card says; over the limit the player says which Equipment stays (`KEEP_GEAR`) and which Core goes (`LET_CORE_GO`) |
| `GAIN_TAG <t> {Tag} KEEP` | "gains {Tag} until he is KO'd" |
| `STATUS <t> NO_DMG TURN` | "can't take DMG this turn": it is still knocked back |

A card that is undone loses what still waits in its battle too: `REBIRTH`, `HIT_BACK`, `MARK_HITTERS`, `CATCH_CORE`.

**On the map.**

| words | effect |
|---|---|
| `<verb> ENEMY … WITHIN <r>` | the hero picked is up to r hexes away, in place of SELF's own range ("a Hero up to 5 spaces away") |
| `TELEPORT SELF BESIDE {Tag}` | to a free hex right next to another friendly hero on the map with the tag; from the start zone too (the `moved` event then says `from`). With `STATUS SELF NO_ROLL TURN` for a hero that came in this way |
| `GO_HOME SELF` | to its start zone. Not a ring-out: no point, no DMG, Equipment and Cores stay, no Energy leaves the stage (event `went_home`). A hero kept up at 0 HP falls as it leaves the map |
| `WALL_LINE <turns> PER COUNT` | after `DISCARD_ANY`: up to COUNT wall hexes, at least one, all connected (with `RANGE` all in SELF's range), never on a stage, until the end of the turns-th turn (1 is this one). They are one wall (one id) and are laid by one answer |
| `DRAIN_STAGE ALL` | all the opponents' Energy leaves every stage nobody has claimed, what waits in the glass too; the card is not played when there is none |
| `GRAVE_EVO {Name}` | that hero of the player on the map gets an Evolution from the graveyard that it could be given now (the next level, or a temporary one), free; its player picks when there are several, and nothing happens when there is none. It is not played: `PLAYED` does not see it |
| `DAMAGE_MOD <t> <n> BY_OPP` | passive: only DMG that is the opponent's doing |

**Stages and combos.**

| words | effect |
|---|---|
| `PASSIVE: KO_DRAW <n> EACH` | on a stage: when a hero on it is KO'd every player draws n (without `EACH` only the hero's player) |
| `PASSIVE: ENERGY_NEEDS <n>` | on a stage: a player puts Energy into it only while n of its heroes are on it. A claim that is due needs nobody there, as ever |
| `BATTLE: BUFF MOST_CARDS … PICK` | like `MOST_ENERGY`, by the cards in the hand; as many each: nobody |
| `CLAIMED: …` | on a stage: what it does for the player who claims it, as it is claimed (`ME` is that player) |
| `SEARCH ME <ANY\|{Tag}> [TYPE]` | "Search your deck for a … card, reveal it and put it into your hand": the player sees the different cards that fit, in the order of their ids, and takes one or none; everyone sees the one taken (`card_shown`), and the deck is shuffled (event `searched`). The others learn nothing else, not even how many would fit |
| `IF ALLIES ANY <n>` | n of the player's heroes are in the battle, whatever their tags, SELF among them ("If 2 other friendly Heroes are in this Battle" is 3) |
| `PASSIVE IF IN_PLAY {Name} …` on a Table combo | it lasts while those cards are in play, whatever becomes of its other cards and its hero (without it: while all its cards and its hero are there) |
| `PASSIVE: TO_HAND {Name} [{Name} …]` | those cards of the player go back to the hand when they would go from play to the graveyard: a KO, a ring-out, a card that takes them off (event `back_to_hand`). A card discarded from the hand goes to the graveyard |

"The player who wins this Battle KO's one of their Opponent's Heroes" is two lines: `BATTLE IF WIN: KO ENEMY` and
`BATTLE IF LOSE: KO ALL_FRIENDLY_IN_BATTLE PICK BY_OPP`.

## Words that came with DQ4 (2026-12-29)

**Several conditions in one head.** `IF <COND> [args] AND <COND> [args] …`: all of them have to hold. What only the
battle's end decides (`WIN`, `LOSE`, `WIN_FIRST` …) comes first, never after an `AND`; what stands after it is then asked
at that moment (`BATTLE IF WIN AND ALLIES {X}: …`). For "1 card, 2 with 8 of them in the graveyard" on such a line write
two lines, the second with `AND GRAVE {Tag} 8` for the one more: `INSTEAD` is worked out before the battle.

| condition | holds when |
|---|---|
| `OPP_COUNT <n> ONLY` | exactly n opposing heroes are in the battle (without `ONLY`: n or more) |
| `ALONE` | SELF is the only hero of its side in the battle |
| `OPP_IN_RANGE <n> [ONLY]` | n or more (exactly n) opposing heroes are in SELF's range. `BATTLE IF OPP_IN_RANGE 1 ONLY` on a card in play is asked as the Battle phase starts |
| `OPP_HALF` | an opposing hero in the battle has half its HP or less. `WIN_FIRST AND OPP_HALF` reads it before the hits |
| `OPP_CLAIMED_LAST_TURN` | an opponent claimed a stage last turn |
| `GRAVE_CARD {Name} <n>` | n copies of that card in the player's graveyard |
| `LOSE_FIRST` | like `WIN_FIRST`, for a loser: the winner is named, the hits are not dealt yet ("If X loses a Battle, before DMG is dealt, …"). Only when a hit is coming |

`WIN_FIRST` is for a winner whose own hit lands; when the line's first target is a whole side (`ALL_…`), any winner will do.

| counter | is |
|---|---|
| `PER OPP_DMG` | the DMG of all opposing heroes in the hero's battle, added up |
| `PER OPP_CORES` | the Cores on the opposing hero in the battle that has the most |
| `PER ALL_GRAVES <TYPE> <n>` | one for each n cards of that type in the graveyards of all players |
| `PER GRAVE …` on `OWN_COST` | the card costs that much less (or more) for each |

| words | effect |
|---|---|
| `DMG_CAP <t> <n>` | those heroes have n DMG at most until the end of the turn, whatever comes on top (event `dmg_capped`) |
| `DAMAGE_MOD <t> <n> BATTLE` | only for the hits of this battle |
| `STATUS <t> <NAME> PHASE` | until this phase ends, not the turn |
| `STATUS EQUIPPED NO_MINES` | passive: Mines under a Core this hero takes go with it and do nothing (event `mines_smashed`) |
| `HALF` after a group | only heroes with half their HP or less, as it stands when the action runs |
| `HEAL_MOD <t> <n> {Tag}` | passive: heals from that player's cards with the tag are n more, whoever is healed |
| `HEAL_LATER <t> <n> DRAW <k>` | and the player draws k for each of those heroes still in play then, healed or not |
| `FREE_PLAY <n> {Tag} {Tag}` | a card with any of the tags |
| `PLAYED IF TAG … NTH <n> FOR_SELF` | the n-th such card played for this hero. `ANY` counts Evolutions and Equipment too: "the second Battle Phase card" is `ANY ACTION NTH 2 PHASE BATTLE` |
| `BUFF <t> DMG <n> VS_HALF` | on a `WIN_FIRST` line: only for a hit on a hero with half its HP or less as the battle is won. When some of the losers it reaches are that low and some are not, the hit is n harder on the low ones alone: the damage decision then has `harder` `{hero: {amount, min_hero}}` beside `amount`, read through `RulesEngine.hit_amount` / `hit_min` |
| `SELF_AND_FRIENDLY_IN_RANGE` | SELF and every friendly hero in its range |
| `ALL_ON_OPP_CLAIM` | every hero, friend or foe, on a stage an opponent claimed last turn |

"The player who wins this Battle adds the DMG of all their Opponent's Heroes to one of their Heroes" is
`BATTLE IF WIN_FIRST: BUFF ALL_FRIENDLY_IN_BATTLE DMG 1 PER OPP_DMG PICK` and
`BATTLE IF LOSE_FIRST: BUFF ALL_ENEMY_IN_BATTLE DMG 1 PER OPP_DMG PICK`: the owner of the heroes picks.

**Cards, hands and what was played.**

| words | effect |
|---|---|
| `SEARCH ME … [OF {Hero}] [FREE]` | `OF {Hero}`: only Evolutions of that hero. `FREE`: this turn the card found is played without paying its cost (everything else about it is asked as ever, its colour too) |
| `KO_SEARCH <ANY\|{Tag}> [TYPE] [OF {Hero}] [BY {Hero}]` | if an opponent's hero is KO'd this turn, once (whoever's doing it was; with `BY {Hero}` only by that hero of the player's): a `SEARCH ME` with those words, asked when the hits and flights are over |
| `RETRIEVE {Name} [{Name} …]` | one card with one of those names goes from the player's graveyard to the hand. With none there the effect cannot be used |
| `GRAVE_EQUIP` | an Equipment from the player's graveyard goes on SELF without paying its cost. Its colour, first tag, the limit and an additional cost are asked (Marko 2026-12-29) |
| `SHOW_HAND OPP` | that player shows the hand to everybody (event `hand_shown {player, hero, cards}`) |
| `SHOW_HAND ENEMY` | names a hero wherever it is, the start zone too; its player shows the cards that could be played for that hero by colour and first tag |
| `NEXT_CARD ANY <STAT> <n> OTHER` | the next card played in this battle for another hero of the player than SELF gives that hero n more |
| `COST ME FREE NEXT OTHER [COSTS_UPTO <n>]` | the next card (that costs n or less, as printed) played in this battle for another hero of the player is played without paying its cost |
| `TAX <t> <n>` | the next Battle Phase card played for that hero this turn costs n more |
| `NEGATE_LAST … PICK` | not the last one: any card of the opponent in this battle that still counts, the player says which |
| `UNDONE_BONUS <n>` | if a card of the player in this battle was undone, SELF gets n times what it gave (the player picks when there are several); else nothing |
| `TARGET_BUFF <STAT> <n>` | passive: a friendly hero picked by a card played for SELF (`FRIENDLY`, `SELF_OR_FRIENDLY`, an Equipment it hands on) gets that much this turn, once for a card. A card that works on a whole group picks nobody |
| `CATCH_CORE` | `BATTLE`: if SELF's side wins this battle, the Core that falls off a loser (spent cores) goes to SELF instead of flying off, one of Bochet's cores too. Which Core falls is picked as ever, before the hit; a hero over the limit then lets one go. With no hit no Core falls and there is nothing to catch; with worn cores none ever falls (Marko 2026-12-29) |
| `STEAL_CORE ENEMY [MAY]` | one Core of that hero goes to SELF, the player says which; over the limit one is let go |
| `MELTED {Name} <STAT> <n>` | passive, Equipment: when the card called that `MELT`s this one, the hero it works for gets that much and that card goes to the graveyard (its `TUCK` then does nothing) |
| `CLEAR_ASSISTS` | every Assist in play goes to its player's graveyard |

What waits for a later card (`NEXT_CARD … OTHER`, `COST … OTHER`) goes when the card that set it is undone.

**A hero that would be KO'd.**

| words | effect |
|---|---|
| `WOULD_KO RANGE: [COST_DAMAGE <n>;] SAVE FRIENDLY <n>` | "When a friendly Hero in Range would be KO'd, you may play this card from your hand. That Hero stays at n HP instead." Played, in any phase, for another hero of the player that has the falling one in its range; that hero's colour and first tag count, and it pays the DMG. Two such heroes: the player says which. A hero that fell to a ring-out's DMG is in its start zone, so in nobody's range |
| `PASSIVE: SAVE_KO SELF` on an Evolution | "If X would be KO'd, remove this Evolution and he stays at 1 HP instead." |
| `PASSIVE: HAND_FIRST SELF` | "When X would take DMG, discard 1 card for each DMG instead. If you don't have enough cards, discard your hand and X is KO'd." The player picks the cards; DMG taken and dealt less or more is counted before. No HP is lost, so nothing that watches for DMG sees it. A KO by a card's own word (`KO`) is no DMG |
| `STATUS SELF NO_POINT TURN` next to `FLEE` | on points, the ring-out after the battle is no point for the other side |

**On the map.**

| words | effect |
|---|---|
| `UNLOCK_STAGE` | "Unlock a Stage." A face-up one the player picks, claimed or not: its whole glass breaks and the Energy in it is lost, a lock and a curse on it end, a terrain a card put there goes and its own is back, and what its card asks before Energy goes in (`ENERGY_NEEDS`) is off for the match. Its other text stays |
| `TERRAIN <T> PICK` | "The Terrain of a Stage becomes …": any face-up, unclaimed stage |
| `MOVE_PAIR ENEMY n` | "Your Hero and an Opponent's Hero in Range move n spaces in the same direction." The player picks the hero, then the direction (first option: straight away from its own hero). They go a hex at a time together; the one that has a wall, a hero or the map's edge before it stays there, and nobody falls off |
| `STATUS ENEMY HELD TURN` | "cards and abilities can't move them this turn": no move, swap, teleport or knockback by a card; the knockback of a battle still moves it. It cannot be picked by words that would move it |
| `BUFF SELF RNG n; … RANGE …` | "+n Range until the end of the Preroll Phase; an Opponent's Hero in Range …": whether the card may be played already counts the range the line itself gives |
| `BATTLE IF FACE_OFF: WALL_STAGE` | "If your Hero and exactly 1 Opponent's Hero are the only Heroes on the same Stage, place Walls all around that Stage. They stay until one of these Heroes is KO'd." The 12 hexes round the stage; one with a hero, a stage, a wall, a Core or a companion on it gets none |
| `RINGED_OUT: DAMAGE LAST n` | a card in play, "Whenever an Opponent's Hero is ringed out, they take n DMG." LAST is that hero; the DMG is on top of the ring-out's own |
| `HURT IF FOR {Name} AND BY_OPP AND HIT_WITHIN n: DAMAGE HITTER k` | "Whenever an Opponent's Hero up to n spaces away deals DMG to Name, that Hero takes k DMG." The distance is the one as the hit landed; HITTER is the hero that dealt it |
| `DAMAGE ENEMY n REACHED_BY {Name} MORE k GRAVE {Tag} m` | "an Opponent's Hero in Name's Range takes n DMG. If you have at least m {Tag} cards in your graveyard, they take n + k instead." |

**Hidden on the map.** `GameState.hidden`; the other seats get everything but the hex and the DMG (`NetProtocol.redact`).

| words | effect |
|---|---|
| `BLADE n k` | "place a (hidden blade) on an empty space": no hero, companion, wall, Core or stage there, and none of the player's own hidden things. The first ball that touches it, whoever's, takes n DMG as if from the hero that put it there and rolls on; then it is gone. It counts for a throw, a knockback and a hero a card puts on the hex; a ghost ball touches it only where it stops. The player's k+1st takes its oldest away. The DMG is dealt when every ball lies still, after the Mines. Neither a Core nor a Mine |
| `BLOOM` | "place a (hidden mark) on an empty space", one per player; balls don't touch it. In the Preroll phase the hero that put it there, activated and about to roll, may move to it instead of the throw (an ability with index -1, `GO_TO_BLOOM`), and it is gone. Not while the hero Stays, can't Roll, is held, or something stands there |
| `PASSIVE: SEE_MINES` | "While the equipped Hero is activated, you see all Mines on the map." |

**Forms and copies.**

| words | effect |
|---|---|
| `PLAY: REQUIRE IN_FORM {X, Iron King}; FORM_ON {X, Iron King} <id>` | "Play this Evolution only if one of your Heroes is X, Iron King. He becomes X, Last Form." IN_FORM looks at the card the hero is now. The Evolution that goes on by itself is a token (`token: true`, code of the card that puts it on with a number): in no deck, and it goes to no graveyard |
| `DEALT IF KO_BY_SELF: BECOME_KOED {Tag} {Tag}` | "If X KO's an Opponent's Hero, he becomes a copy of that Hero for the rest of the match, but his only tags are …": its name, stats, ability and weight as it was KO'd (its Evolution too), without its Cores, Equipment and bonuses. The DMG X has taken stays, but the change never KO's him. His own ability is gone with it, so it happens once; a KO ends it. Cards for the hero's own name may still be played for him |
| `PLAYED IF TAG ANY COMBO FOR_SELF: …` | "Whenever you activate a combo with X, he gets …": any combo a card of which was played for him, or a table combo that is for him. Outside a battle a bonus lasts for the turn, as the combo's own does |


## Choices

When an effect needs a decision, the engine pushes `{"type": "choose", "player", "kind":
"hero"|"hex"|"hexes"|"core"|"card"|"cards"|"number"|"option", "options": [...], "prompt", "resume": {...}}` onto
`state.pending` and waits for `choose {"value": ...}` from that player (an index for `option`; a list for
`cards`, from `min` to `max` of the options, and the others in the match are not told how many; a list for `hexes` as well, `connected` when they have to be in one piece, and
the others see neither the options nor what is being laid until the answer; a number for `number`).
The effect continues from where it stopped; the state can be saved in between.

## What the parser reads today

Phase prefixes, `Once Per Turn`, `may`, `If <hero> is activated`, `While <hero> / the equipped Hero is
activated`, `If the equipped Hero is activated, …`, `If you win this Battle`, `If the Opponent's Hero in this
Battle has a {Sword} equipped, …` (`IF OPP_EQUIPPED`), `When this Stage is revealed`, `Terrain:` lines (data,
not an effect). Range (rule B, 2026-11-05) next to its target: `an Opponent's Hero in Range`, `a friendly Hero in
Range`, `a Core in Range`, `a Wall … in Range` set `RANGE` and read on; `If an Opponent's Hero is in Range, …`
too; `Opponent's Heroes in Range can't claim a Stage this turn` is `NO_CLAIM ALL_ENEMY_IN_RANGE`; the old
`[Range]` head still reads. The hero's first name alone is SELF (`Giorno may …`). Stat bonuses with `for every /
each …` and `until the end of the turn`; `takes N DMG`, `takes ±N DMG from all sources`, `takes 1 less DMG from
each source`; heals; `move up to N spaces`; `Knockback an Opponent's Hero N spaces, away from your Hero` /
`Knock … back N spaces`; `Choose an Opponent's Hero in Range.` names the target of the next sentence (`Knock them
back 3 spaces.`); `move N spaces towards you / your Hero`; `Swap your Hero with another friendly Hero that is in
an Opponent's Hero's Range` (`SWAP FRIENDLY ENGAGED`); `immune to Knockback`; `Place a Wall (on an empty space)`;
`When you play this card, place <name> next to your Hero` (`PLAY: COMPANION`), `A friendly Hero within N space(s) may (pay N Energy to) hide inside` (`HIDE`), `It moves (up to) N spaces in a random direction` (`WANDER`);
`Reveal / activate / deactivate a Core`; `Move a Core up to N spaces` and after it `If an Opponent's Hero activates
that Core this turn, they take N DMG` (`TRAP_CORE`); `If he does, …` / `If you do, …` adds to the sentence before;
`gain / lose N Energy` (`they lose …` is the opponent; charge / discharge still read); `for each Energy their
player has`; cost changes (`{Haki} cards cost 1 Energy less`, `This card costs 1 Energy less`, `your Opponent's cards cost 2
Energy more`, `… Battle Phase cards cost 2 Energy more this turn`); stat bonuses with `gets` (the text standard: gets
for stats, gain / lose for Energy, for each, Knockback; Marko 2026-11-05 evening); `play a {Sword} Equipment with a
cost of 3 or less without paying its cost` (`FREE_PLAY`); `roll … again`;
`discard a card`; `remove an Evolution`; `cannot take a Stage`; `the Opponent's Hero in this Battle takes all
of the damage` (`FULL_HIT`; a sentence `Your Opponent can't discard cards to reduce it` after it is skipped); `As an additional cost, take
N DMG` (or `…, your Hero takes N DMG`: `COST_DAMAGE`); `Your Opponent chooses:` with two dashed lines. Clauses joined by "and" are read one by
one. Colour bonus lines of colorless cards (`Red Bonus: …`, `Cyan / Purple Bonus: …`): `This
card costs N less to play` (`OWN_COST`), `+N STAT` (a buff on the card's hero), `It also …` /
`You also …` and `… gets / gains / heals / takes an additional …` (an extra effect with the WHEN
and the condition of the sentence before), `It … N … instead` (the
sentence before with its number swapped, `INSTEAD`). Everything else lands in `unparsed`;
`tests/test_fx_parser.gd` lists the exact phrases.
