# Rules engine (`rules/`)

Pure logic, no scene, no physics. The GDD is the source of truth; this file says how the
engine is shaped and which gaps it had to fill on its own (see **Assumptions**).

## Shape

- `GameState` is the whole match as data (`to_dict`/`from_dict`): players, heroes, cores,
  stages, walls, the phase, whose turn it is in a card round, pending decisions, log.
  Ids follow `ids.md`.
- `RulesEngine.apply(state, move)` applies one `Move` and returns `""` or a reason for
  refusal (the state is untouched then). After every accepted move the engine runs all
  automatic steps until it needs input again.
- `RulesEngine.apply_roll(state, outcome)` feeds the physics result (`RollOutcome`) while
  `state.awaiting_roll` is true. Results whose `ball` is a hero id move that hero; anything
  else is ignored.
- `state.pending` lists decisions the engine waits for before anything else:
  `damage` (the loser answers `damage_to {target: a hero among targets, cards: [hand card ids]}`:
  at least `min_hero` = ⌈amount/2⌉ lands on the hero, each card takes 1 DMG of the rest) and `return_core`.
- Nothing in `rules/` touches Node, FileAccess or randomness outside `state.random_int()`
  (seeded, stored in the state, so replays and the host/client agree).

## Phases and moves

| Phase | Accepted moves | Ends when |
|---|---|---|
| `setup_stages` | `place_stage` by `setup_turn` | all stages placed |
| `setup_cores` | `place_core` by `setup_turn` (spent cores: none, the game lays them) | all cores placed (hands dealt) |
| `setup_mines` | `plant_mine {core, kind}` by `next_to_plant` (spent cores with mines only) | every player's two mines lie (hands dealt) |
| `mulligan` | `mulligan {keep}` | both decided → turn 1 |
| `start` | `select {hero, roll}` (`hero ""` only when none can be activated; `roll` false = Stay, refused for a hero in the start zone) | all selected; draw 1 and energy = min(turn, 8) happened on entering |
| `preroll` | `pass`, (`play_card`) | round passed |
| `roll` | `aim {dir, power}` (or `aim {skip: true}`: a missed roll, the hero stays put; or `aim {walk: [q, r]}`: a walk in place of the throw, for a hero a card lets walk), then the sim's `apply_roll`; then a `roll_offer` decision per player with a "Roll Phase:" option (`use_ability`, `play_card` or `pass`) | aims in, balls stopped, offers answered |
| `postroll` | `pass`, (`play_card`) | round passed |
| `battle` | per battle: `pass` round, then `damage_to` decisions | last battle done |
| `end` | — (automatic); a `stage_energy {split}` decision when a player's heroes stand on more than one open stage | claims (or energy into stages), status timers, win check, next turn |
| `over` | nothing | — |

`surrender` is accepted at any time. Card rounds alternate from the initiative player and end
when every player has passed in a row; playing a card hands the turn to the next player and
resets the passes.

## Stage claims: energy into the stage's ring

A stage is claimed with the energy left at the end of the turn (Marko 2026-11-02), put into one ring of
`stage_goal` (default 14) places that both sides share (2026-11-10, "The shared ring" below). It is the only rule
since 2026-12-28: the two before it are out of the game, Stay (`stage_claim = "stay"`: Stay on a stage twice in a
row, two heroes on it, or the battle fought there) and each side its own energy (`"energy"`). `MatchSettings`
still reads `stage_claim` from a record: one played with an old rule says so (`old_claims()`), can be watched (the
recorded states have the last word, docs/replay.md) and cannot be played on (`MatchRecord.play_on_error`: Continue
from here, the menu's Continue and the host's resume refuse or only watch). A match that starts is always the ring
(`start_match`).

- Energy is as always: +1 a turn up to `max_energy`, and
  what is left at the end of the turn does not carry over.
- End phase (`_bank_energy`, once a turn, `GameState.energy_banked`): each player's energy left
  goes into the unclaimed stage(s) one of its own heroes stands on (`energy_stages`). One stage
  takes it all; more than one gives a `stage_energy` decision `{"energy", "stages", "goal"}`,
  answered by `stage_energy {"split": {stage id: n}}` adding up to all of it.
- Contested (`contested`): heroes of two teams on a stage, so nobody's energy goes in
  (event `stage_contested`).
- Progress is per player and per stage (`StageState.progress`, slot -> the places it holds). A side holding
  the whole ring claims the stage at once (event `stage_claimed` with `energy`); energy over the goal is
  lost (`stage_energy.wasted`).
- A claimed stage remembers who took it: `StageState.claimed_heroes`, the heroes of the claiming
  side standing on it at the claim (also `heroes` in the `stage_claimed` event; empty when none
  stood there, as with a claim that was held back). Only the picture uses it: the logos on the
  stage's flag (scenario 70).
- Knocked off (`begin_move` / `end_move`): a hero that leaves an unclaimed stage through the
  other side's doing costs its player half the energy in that stage, rounded down (event
  `stage_knocked_off {hero, stage, player, lost, progress, goal, by_team}`). Leaving by its own
  roll costs nothing, and so does it while another of the player's heroes still stands there
  (`lost` 0): only the last one off halves it. Who did it: a battle knockback, the winners; a roll, the thrower whose
  ball touched it, directly or through other balls (`roll_causes`; without touches reported,
  another team that threw); a KO, whoever dealt the damage; a card's move or knockback, the
  card's player; a physics knockback, each knocked hero's own (a tie-break sends each side back
  by the other's), and a ball one of them touches the same. Only a hero's outermost move counts.
- Decided with Marko (2026-11-02; final and in the GDD since 2026-11-04): a KO by
  the other side on a stage counts as being knocked off; a card of the other side that moves or
  knocks the hero off counts too; energy may go into any unclaimed stage, whoever placed it; a
  "cannot claim" effect lets the energy go in but holds the claim back until a later End phase;
  energy over the goal is lost; the goal is 14 unless set.
- 2v2 is left for later (`pitanja.md`). For now only the player's own heroes count, and a
  teammate's hero does not contest.

### The shared ring (`stage_claim = "ring"`, the rule since 2026-11-10)

How energy goes into a stage (`_put_energy_ring`):

- A stage has one ring of `stage_goal` places for both sides; `ring_free` is what is empty.
- Energy fills the empty places first. With none left, each energy turns one place of another team
  into the player's own (from whoever holds the most; event `stage_energy` carries `taken`).
- A team holding the whole ring claims the stage (`stage_energy_of_team`); what is left over is lost.
- Knocked off stays: half the player's energy there goes, and those places are empty again.
- Decided (2026-11-10): energy left on a stage does not fade; a knock-off empties, it does
  not hand places to the other side; the goal stays 14; a place taken counts as energy invested for
  the tie-break; in 2v2 the ring is per team.
- The cards that touch claims, gone through under the ring (2026-11-13, scenarios 71 to 76; nothing had to change):
  - "can't claim" (`NO_CLAIM`, on heroes or on the player): the energy still goes in and may fill the ring; the claim
    is held back and looked at again in every later End phase. Until then the ring is open: the other side alone on
    the stage takes places with its energy before the claim is looked at (all energy goes in first, then claims), and
    a knock off halves it. A full ring claims whether or not its side still stands there.
  - a card that sends an enemy off its stage (`KNOCKBACK` away or towards) or knocks it out there costs that player
    half, as a battle's knockback does; a move or swap by its own side (`MOVE`, `SWAP`) costs nothing.
  - energy a card gives or takes before the End phase (`CHARGE`, `DISCHARGE`, up to `max_energy`) is what goes in.
- Scenarios 67 and 68.
- The move timer's safe move puts it all into the stage with the most energy already in it.
- **Tie-break** (Marko 2026-11-04): when every winning side reaches its stages in the same End phase, the side that put more energy into stages over the whole match wins (`PlayerState.energy_invested`: everything banked into stages, over the goal and later lost included; result `stages_energy`, event `tie_broken {by, totals, winner_team}`); equal totals, or a win by KO at the same time, stay a draw.

## Playing cards (`play_card {"card", "hero"?, "replace"?, "wearer"?, "trade"?}`)

- Costs energy (`PlayerState.energy`, refilled to min(turn, 8) every Draw).
- Played in the colour of the **context heroes**: outside a battle the activated hero; in a
  battle your heroes taking part in it. `hero` picks one when several fit. A colorless card
  (`color: "None"`, 2026-11-01) goes to a context hero of any colour; its price and its
  `BONUS` effects depend on that hero (`card_cost(s, p, card, hero)`; with no hero, the
  cheapest of the heroes it could go to, which is what the hand shows).
- **Equipment**: on a context hero, at most `equipment_limit` (3), the same card once per
  hero. Its `bonus` (`{"pwr": 1000, "hp": 2}` from the web app) counts while equipped.
- **Evolution**: on a context hero that is on the map, `hero` name must match, level
  `evo` must be the next one. Stats and abilities come from the evolution card alone (the
  ability of the card under it is off: `FxRuntime.sources` takes `stat_card`, scenario 66);
  damage carries over (new max − damage taken). `remove_evolution()` drops HP only down to the new max.
- **Assist**: at most `assist_limit` (3) per player, the same card once; a fourth needs
  `replace` (an assist in play that goes to the graveyard).
- **Action**: plays its bonus (lasting until the end of the phase, `HeroState.phase_bonus`) and its fx
  effects (docs/fx-keywords.md); a card with neither is refused ("card effects are not ready yet").
- `RulesEngine.stat()` = card (or top evolution) + equipment bonuses + bonuses of the cores in
  the hero's slots (`CardDef.bonus` of a Core; a Debuff core is a trap for whoever picks it
  up) + phase and turn bonuses + passive fx, never below 0. `DeckCode` decodes, encodes and checks deck codes exactly like the web app.
- Text effects run through the fx layer: format, parser, verbs and choices are in
  `fx-keywords.md`. Moves: `use_ability {hero, card, index}` for "may" abilities,
  `choose {value}` for a pending `choose` decision.
  The question of a `CHOOSE` line carries `effects`, one entry an option: what it changes for each side (energy, HP,
  cards; from, to), tried on a copy of the state, or why it cannot be done. The choice window shows that.

## Combo cards (decided 2026-11-07, built the same day)

- Data: `type: "Combo"` in `cards.json` with `ingredients: [id, id]` (Action or Assist cards: two, or two or three for a solo combo, Marko 2026-12-27),
  `extraCost` (X) and `introducedIn` (a set code). Combo cards are never in a deck, a pack or Draft
  (`DeckCode.DECK_TYPES` already leaves them out). The web app helpers are in `js/combo.js`.
- The battle being fought remembers what its card round played (`battles[i].played`: player, card, hero,
  the stat bonus it put on the hero, used). A played Assist has no hero.
- A combo is a bonus on top of its two cards, not a replacement (Marko 2026-11-21; until then it replaced
  them). When: in a battle's card round, `play_card` of the second card of a combo's pair. The card is played
  and resolves as ever; then, when the first card was played this battle by the same player, is not in a
  combo yet, and the player can pay X, the move puts `combo_offer {player, card, hero, combos: [{id, with,
  with_hero, extra}]}` on `pending`, behind the choices the card itself asked for.
- The pair, by the Combo card's kind (`comboKind`, Marko 2026-11-22; `CardDef.combo_kind`): a **team** combo is two cards played for two different heroes of the player, who has two or more heroes in the battle
  (an Assist pairs with any); a **solo** combo (the default: a Combo card without the team mark) is all of its two or three cards played for the same hero, in any order; the offer comes with the last of them and lists all three in `cards`. The same holds when the
  pair is two copies of one card (`ingredients: [id, id]`). A solo combo so works for one hero, a team combo for
  both.
- `choose {value: combo id}` accepts: X is paid, both records are marked used, event `combo`, and the Combo
  card comes on top: its stat boxes go on both heroes the cards were played for (one hero, when it played
  both), and its `BATTLE:` lines run like an Action's. A line that speaks of "your Hero" (target SELF,
  COST_DAMAGE, a BONUS, IF ACTIVATED) runs once for each of those heroes, so each pays the additional cost
  and each is checked for the bonus; a line with targets of its own (ALL_FRIENDLY_IN_BATTLE, ENEMY…) runs
  once, for the second card's hero. A combo whose additional cost a hero cannot pay (COST_DAMAGE needs more
  HP than it takes) is not offered. `choose {value: ""}` or `pass` declines: nothing changes.
- Same combo again: any time the condition holds. A card may be in several combos; all that fit are offered.
- `ALL_FRIENDLY_IN_BATTLE`: every hero of the card's player in the battle the context names, else the one
  being fought. Scenarios 57, 58, 87 (a solo combo: two copies, one hero, tag bonus) and 88 (a team combo: both heroes) and 101 (a solo combo of three cards); the bot takes the first combo on offer.
- Match scene (no rules): the offer dialog shows the combo card above its buttons. Event `combo` shows the
  combo card over the screen (`MatchHud._combo_show`, queued with the bands; a click or Enter skips it).
  The pause menu's right side has tabs MATCH LOG and COMBO LIST (when there are combos); COMBO LIST shows the
  pictures of each combo and its cards, and the combos this screen's deck can make, or every combo (ALL); it reads
  the deck from the match record, or the deck an online guest sent (`NetClient.my_deck`), never the
  opponent's.

## Token cards (decided and built 2026-11-14)

- Data: a card with `"token": true` (`CardDef.token`), an Action only (another type is not ready). Its id is its
  maker's with a number (`DQ1-010-1`). `FirstTag.deck_verdict` refuses it, so no deck, sideboard, random deck or
  Draft pack holds one (`js/tags.js` has the same line).
- Made by fx `TOKEN <ME|OPP> <id> [n]` (`RulesEngine.make_token`, event `token {player, card, amount}`): the cards
  go to `PlayerState.tokens`, beside the hand. A `TOKEN` on an `END` or `PASSIVE` line is not read (the card is
  not ready), and nothing is made while the phase is End.
- Played with `play_card` like a card from the hand: the same colour, first tag, phase and cost rules; a roll
  offer lists a `ROLL` token; `PlayerState.playable_cards()` is the hand plus the tokens (the bot and auto-pass
  use it). Played, it is gone: event `action` carries `"token": true` and nothing goes to the graveyard.
- It is not a card in the hand: `hand` and every count of it leave tokens out, a `DISCARD` does not see them, a
  lost battle or a ring-out cannot be paid with one (a hand of tokens only is an empty hand), `FREE_PLAY` does not
  offer them, and a combo that lists one is never offered.
- Everyone sees them: `NetProtocol.redact` leaves `tokens` as they are (the hand stays a count).
- The end of the turn (`_end_phase`, before `turn_end`) removes what nobody played: event `tokens_gone {player,
  cards}`.
- Records: `MatchRecorder._used_cards` adds the tokens the match's cards can make (`CardDef.tokens_made`), so a
  match carried on from its record knows them.
- Card text: "Create a Spark Token." / "Create 2 Spark Tokens." (`FxTextParser`, the name kept aside before the
  card's own name becomes SELF); `CardCatalog.resolve_tokens` then swaps the name for the token card's id
  (`token_named`: the maker's own token first, one card of that name otherwise). No such card, or a line the fx
  language refuses (a token in the End phase), leaves the card not ready.
- Decided by Marko 2026-11-14: a free play from the hand (`FREE_PLAY`) never plays a token; `TOKEN OPP` stays in
  the language.
- Scenarios 81 and 82, `tests/test_tokens.gd`.
- Match scene (no rules): your tokens stand right of your hand, a little apart, in a drifting violet mist with a
  glow (`ui/token_mist.gdshader`; still on low quality or fast animations); a new one comes out of the mist, a
  played or ended one dissolves into it. The other side's tokens are violet chips under its counts (a click shows
  the card); the hand count leaves them out. A token is never picked to pay damage. Screenshot helpers
  `demo_tokens`, `demo_tokens_gone` (after `demo_battle`, `demo_hand_stand`).
- Card Studio: New token on the maker's page (id = maker + number), violet frame and the hourglass mark from the
  renderer, tokens follow their card in a code move, never a combo ingredient.

## Fire terrain, terrain from a card, ignoring terrain (decided and built 2026-11-22)

- **Fire** is a fifth terrain (`Terrain.Type.FIRE`). It leaves the roll alone. As the End phase starts (`_set_phase`, before
  the End effects, the energy claims and the win check) each hero standing on it takes `FIRE_DAMAGE` (1), through
  `hero_damage` with `by: "fire"`, after a `burn` event.
- A card can put a terrain on a stage (`TERRAIN <name>`): `StageState.terrain_override` replaces the stage card's own
  terrain in `terrain()` (`stage_terrain`). It fades after a claim like any terrain.
- A hero that **ignores terrain** (`PASSIVE: STATUS SELF IGNORE_TERRAIN`, `ignores_terrain`): Fire does not burn it and
  the sim rolls its ball as on plain ground (`BallBody.ignores_terrain`, set by the match from the state; the bot's
  `TerrainPhysics.roll_path` takes the same flag). A Ramp still moves it.
- A status on a `PASSIVE` line holds while its card is in play: the engine asks `has_status(s, h, name)` (the hero's own
  statuses, then `FxRuntime.passive_status`), so "X is immune to Knockback" on an Evolution now works.
- Tests: `tests/test_dq1_fx.gd` (the DQ1 words are tested there on small cards written as card text).

## What the DQ1 set added to the engine (built 2026-11-22)

The fx words are in `docs/fx-keywords.md` ("Words that came with DQ1"); the open readings in `docs/pitanja.md`. In
the engine:

- **State.** `GameState.turn_plays` (every card played this turn: player, card, hero, phase, battle),
  `GameState.battle_snapshot` (where every hero stood as the Battle phase began), `StageState.terrain_override` and
  `cursed_by`, `HeroState.stun_by`. A battle's `played` entries carry `gave_phase` / `gave_turn` (the bonuses the card
  put on its hero) and `negated`. All of it is in the save and the net state.
- **As the End phase starts** (`_set_phase`, in this order, before the End effects and the claims): Fire burns
  (`_burn`), doomed heroes go down (`_doom`), heals put off till then land (`_late_heals`), heroes go back to where the
  Battle phase found them (`_returns`).
- **Playing a card** (`_play`): a REQUIRE line is checked first (`_requirement`); a line that is only a cost is
  followed by a check that the next line can start (`_play_blocker`, `_only_costs`); no cards for a hero with the
  passive status NO_CARDS; no Battle Phase cards for a hero on a stage cursed by another side; an Evolution or an
  Equipment with COST_DAMAGE takes it as it goes on; an Equipment with EQUIP_OTHER goes on another hero (the move's
  `wearer`); a bonus line that says "instead" after a bare phase line replaces the stat box (`FxRuntime.box_replaced`);
  after the card's own effects the cards that were in play as it was played get `FxRuntime.on_card_played`.
- **Costs** (`card_cost`): `FxRuntime.cost_mod` takes the hero the card is for; a combo's extra energy goes through
  `combo_cost`.
- **Damage** (`hero_damage`): none for a hero of stone; a hit bought off (`prevent`) does nothing; a hero that would
  go down asks `FxRuntime.save_from_ko` first. `ko_hero` is a KO by a card, as a hit for all the HP.
- **Battles**: before a hit is offered to the loser, `FxRuntime.offer_shields`; a side with a FLEE hero cannot win, its
  hero is not hit and is ringed out in `_finish_battle`; effects that wait for the battle (`FxEffect.waits_for_battle`:
  WIN, WIN_ALLY, LOSE_BELOW) are settled in `FxRuntime.on_battle_done`.
- **Tags**: `gained_tags`, `hero_has_tag`, `hero_is`; `CardDef.has_trait` reads each part of a tag joined by "&".
- **Rolling**: a hero with NO_ROLL is left out of `_rollers`; a thrown hero with the passive status BRITTLE loses its
  Evolution in `apply_roll`.
- **Deck check**: a card whose first tag no hero of the deck carries may still go in when the deck holds a card that
  gives that tag in the match (`FirstTag.tags_given`, read by `deck_verdict` from the cards `evolutions_in` returns; the
  refusal names the cards that would let it in).
- **An action that needs several answers** hands the rest of its effect on to an effect of its own
  (`FxRuntime._hand_on`): which cards go back (RECYCLE with a tag), which heroes pay (PAY_HP).
- **Not built**: the HUD's own words for the new events (`burn`, `terrain`,
  `stunned`, `saved`, `card_undone`, `stage_cursed`, `stage_drained`, `assist_gone`, `card_shown` …) and a way to
  name the `wearer` when several heroes fit.
- `tools/bot_games.gd --drafts[=<id prefix>]` plays the Card Studio drafts too, so a set can be run through whole
  matches before it is published.

## Scenario tests

`tests/test_scenarios.gd` runs every `tests/scenarios/*.json` against the fixture catalog
`tests/fixtures/cards.json`. A scenario is `{"name": ..., "steps": [...]}`; each step is one of:

- `{"setup": {"seed": 1, "decks": [...], "settings": {...}}}` – `decks` and `settings` are
  optional (defaults: two fixture decks, automatic placement).
- `{"set": {"heroes.p0:TA-001.hex": [4, 8], ...}}` – rewrites state fields by path.
- `{"move": {...}}` – must be accepted; add `"error": "substring"` when it must be refused.
- `{"roll": {RollOutcome dict}}`
- `{"pass_round": true}` – everyone passes until the round is over.
- `{"expect": {"path": value, "list": {"$size": n}, "list": {"$has": x}}}`.

Paths use the JSON form of the state: `players.p0.hand`, `heroes.<id>.hp`, `cores.<id>.place`,
`stages.<id>.claimed_by`, `pending.0.type`, `battles.0.winner_team`.

## Decided with Marko (now in the GDD)

- Knockback: the highest KB on the winning side, from the nearest winner that reaches the
  loser, rounded to one of the six hex directions; off the map is a ring-out. Only losers
  that some winner reaches are hit and knocked back.
- Stage gap is 1 on maps up to 17 wide and 3 on 23×23 (`MatchSettings.effective_stage_gap`);
  core gap is 2 on maps up to 17 wide and 3 on 23×23 (`effective_core_gap`).
- Cores off a ringed-out hero are thrown by the game onto random free hexes (not on a
  stage), keeping their face state. Cores off a KO'd hero go to the core owner's inventory
  and come back anywhere free in the owner's own half.
- Damage reduction (`DAMAGE_MOD` with a negative number) never brings a hit under 1
  (`RulesEngine.MIN_HIT`; Marko 2026-11-08: Kaido's -1 made a ring-out free). Extra
  damage taken adds as before, and `DAMAGE … TRUE` still skips the modifier. Scenario 64.
- An activated hero that leaves the map mid-turn (KO or ring-out) leaves its player with Pass
  or an Assist (`RulesEngine.pass_only`, from `GameState.only_pass` and `only_pass_battle`;
  Marko 2026-11-13): no Action, Equipment or Evolution and no ability. Outside the
  Battle phase that holds until the turn ends; in the Battle phase only in the battle it fell
  in, and in the battles after it the player's other heroes play as ever (all of them when it
  fell before the Battle phase). An Assist is played in the colour of the activated hero, gone
  or not. No Roll Phase offer either (Marko 2026-11-08: a ringed-out hero rolled back in with
  its own ROLL_AGAIN ability). Scenarios 63 and 80, `test_pass_only.gd`.
- Ring-out (Marko 2026-11-07, in place of the wall damage, which is gone with its MATCH RULES
  setting): every ring-out costs the hero 1 DMG (`RulesEngine.RING_OUT_DAMAGE`; a hero at 1 HP
  is knocked out by it), whoever caused it, the strips included. With a card in the hand the
  player gets the usual damage decision (`damage` with `ring_out: true`, `by: "ring_out"`,
  `min_hero` 0) and may discard one card instead; with none it lands at once. The hit's
  `damage` / `hand_damage` events carry `by: "ring_out"`.

## Counts of the match (2026-12-28)

`RulesEngine._count_damage` is the one place a hit is counted: `HeroState.dealt` of the hero that dealt it, `lost` and
`taken_turn` of the one it landed on, only the HP that came off. HP paid (`PAY_HP`) and HP set lower at the end of a turn
(`SET_HP_LATER`) add to `lost` alone. `GameState.kos` keeps the tags a hero carried as it fell (`fallen_count`), and
`GameState.wins` the winners of this turn's and last turn's battles. A save without them reads as zero. Scenario 118,
`test_dq3_fx.gd`.

## Weight of an evolved hero (2026-11-29)

An Evolution card may name a weight (`wt` in cards.json; `CardDef.wt_set` says whether it does; a hero always
has one, 2 when it says nothing). `RulesEngine.weight(h)` is the hero's weight now: that of the top card over it
that names one, a temporary evolution first, then the evolutions from the top down, else its own card's. The
match scene sets the ball's size and mass from it at every sync, the bot aims with it, and `big` (seven hexes,
from `BIG_WT` = 4) follows it whenever the evolutions change (`_resize`: an evolution goes on or off, a
temporary one ends, a KO).

Growing to seven hexes (Marko 2026-11-29, `_resize`): a wall or the table's edge in the hero's ring makes the hero
itself move, to the nearest hex where its seven hexes are on the table and clear of walls (`moved`, `by: "size"`,
then `arrive`); of the hexes of that ring the one with the fewest pieces to push. Heroes that then stand in its
seven hexes, friend or foe, are knocked back out of them (`_push_out_of`): a real knockback straight away from
it, as many hexes as it takes to stand clear (1; 2 for a big hero right beside it), the grown hero's team's doing.
It goes the way of every knockback: through the sim in the game (the entry in `pending_knockbacks` carries
`grown`), where the ball may hit others and leave the table (a ring-out as any other); hex by hex on the grid. A
hero no knockback takes out of the seven hexes is put on the nearest free hex instead (`_put_clear`: `moved`,
`by: "pushed"`, `from`): one immune to Knockback, one on the grown hero's own hex, one the grid stopped short,
and after the sim whoever still stands there (`apply_knockback`). The match scene gives the ball its new body
only when those knockbacks are over, so it does not shove its neighbours itself. Shrinking never moves anyone.
Growing picks up no core (Marko 2026-11-29): the cores in its seven hexes stay on the table until the ball moves
and touches them, as for any hero (thrown, knocked back, or hit by another ball), so an Evolution to WT 4 is not a
way to take the cores round a hero at once. A companion in the way is knocked back like a hero (Marko 2026-12-01,
`knock_companion`): in the game its ball is hit through the sim (an entry in `pending_knockbacks` under
`companion`, event `companion_knocked`) and may leave the table, gone with its Assist then; on the grid it goes
hex by hex (`companion_moved`, `why: "knockback"`), stopped by a wall, a hero, a core or another companion, and
taken by the table's edge. One on the grown hero's own hex, one the grid stopped short and one the sim left in the
seven hexes is put on the nearest free hex (`_companion_clear`: `companion_moved`, `why: "pushed"`).

A record says with `evolution_weights` that its Evolutions' `wt` are weights named: older records wrote
"wt": 2 on every Evolution, and `MatchRecord.catalog()` drops those.

## What the Team Bucciarati set added to the engine (built 2026-11-30)

Nine mechanics, as engine functions and table physics with tests (`test_jo1_mechanics.gd`, `test_mirror_terrain.gd`,
`test_zipper.gd`). **No card reaches them yet:** the fx words that call them come with the cards' fx. Each says
what it adds to the state; an older record or save simply has none of it.

- **Special cores** (`CoreState.special`: `ladybug` | `arrow`; ids `special:<n>`): a core with no card, face up,
  that takes no slot and never goes to the inventory. `pick_core` uses it and removes it (a roll over it, or
  ACTIVATE_CORE): a Ladybug Core heals whoever picked it up 2 HP, the Arrow Core ends every body swap.
  `place_special_core(s, kind, hex)` wants an empty hex off the stages; `place_arrow_core(s)` draws a hex at
  least 4 from every hero (else as far from all of them as there is); one Arrow Core at a time, so one that lies
  there already is taken off first (decided 2026-11-30).
- **Swap bodies** (`HeroState.swap_with`, `body_card`, `body_wt`): `swap_bodies(s, a, b)` gives each hero the
  HP, DMG, Power, Range, Knockback (`body_card`) and weight of the other's current card; abilities, traits,
  equipment, evolutions and cores stay with the hero, and so do their bonuses. Damage stays with the body, and the
  swap never takes the last HP. When one of the two is knocked out the other is back in its own numbers with the
  damage it carried (decided 2026-11-30). Not for a hero in a temporary evolution or one already swapped. `end_swap` puts
  both back (each body with what it took meanwhile); it is called before any change of evolution on a swapped
  hero, by the Arrow Core (`end_all_swaps`) and when one of the two is knocked out.
- **Rewind** (`GameState.turn_snapshot`, taken as the Start phase begins): `rewind(s, h, by_team)` puts a hero back
  on the hex it had then. A hero standing there now moves to the nearest free hex; a hero that began the turn in
  its start zone goes back there, which is no ring-out.
- **Infected** (status `infected`, 2 turns): 1 DMG as the End phase starts, this turn and the next (`_infection`,
  after the Fire burn), a hero hidden in a companion too (Marko 2026-12-01: whatever is on a hero when it hides
  still works inside and runs out as usual; nothing new reaches it). `infect` refuses a hero that has it already, or one kept from it by a turn mod
  `{"kind": "no_infect", "hero"}`. `heal` takes it off.
- **Virus Cloud** (`GameState.clouds`: player, hero, hex, until): seven hexes until the end of the next turn, one
  per player. A hero that stops in it (`arrive`, after a roll, a knockback or a move) takes 2 DMG for each cloud
  it stands in, friendly or not; a hero already there when it is placed, or a ball nobody threw that lies where
  it lay, takes nothing; a knocked hero has moved even when a wall kept it on its hex (decided 2026-11-30). While a hero's own cloud is on the map its card is no source of effects
  (`ability_off`, read by `FxRuntime.sources`).
- **Mirror** (`Terrain.Type.MIRROR`; decided 2026-12-26, in place of the side that sent balls back): the whole
  stage is a sheet of glass.
  - The first hero to stop on it (as a rule the one that reveals it) stands on the glass: `StageState.glass_hero`
    (`_step_on_glass`, from `arrive`). Under a hero that ignores terrain it breaks at once, for nobody (`why`: `ignored`).
  - A ball that rolls into that hero in the Roll goes straight back the way it came, as fast as it came, and the
    hero stays where it is (`BallBody.glass`, `BallWorld.glass_ahead`). That breaks the glass, so a second ball in
    the same roll hits as usual. Any ball counts, one of the hero's own side too; one that ignores terrain does not
    turn back. The sim only reports it: `RollOutcome.glass_hits` ({hero, ball}), `apply_roll` breaks the glass.
  - While the hero holds the glass, what energy goes in at the End phase waits in it (`glass_energy`, event of the
    same name) instead of the stage's ring. An opponent beside the hero keeps new energy out as on any stage; what
    waits stays.
  - The glass gives way by itself at the end of the turn after the hero stepped on it, once that turn's energy is in:
    all of it goes into the ring (`_glass_gives_way`, event `glass_gone`). A locked stage puts that off.
  - It breaks before that, and what waits in it is lost (`break_glass`, event `glass_broken` with `why`), by a ball
    (`hit`), a battle the hero loses that reaches it (`lost`), the hero leaving the stage or a KO (`left`), and
    another terrain laid over the stage (`terrain`). A new Mirror terrain is a new sheet.
  - A stage whose glass is gone is plain ground from then on; so is a claimed one. With claims by standing (no
    energy) nobody claims the stage while the glass is held.
- **Zipper** (`GameState.zippers`: player, hero, a, b): `place_zippers` wants two empty hexes off the stages; one
  pair per player; they go when their hero is knocked out. On the table a rolling ball whose centre comes onto
  one is moved to the same spot of the other in that physics step, velocity untouched (`BallWorld.zipper_exit`).
  A ball that starts to move on a Zipper goes through at once, whichever way it is thrown or hit, and a move by
  hexes (`FxRuntime._move_options`) that steps onto a Zipper steps out of the other one (both decided 2026-11-30). A ball standing at the other end is pushed (decided 2026-11-30): the one coming
  through lands just behind it, as far back along its own way as it takes to touch (`BallWorld.zipper_landing`),
  and the hit that follows is an ordinary one. A grid knockback does the same in hexes (Marko 2026-12-01,
  `_push_through`): each hero standing where the knocked one comes out is knocked 1 hex on the same way (one
  standing on the Zipper itself comes out of the other end first, as every hero knocked on a Zipper does), and the
  knocked hero stops where it came out; with a wall or the table's edge there, a hero that cannot be knocked, or
  no room made, the knockback ends on this side. Both ends of the jump are
  points of the roll's path, and the replay and the guest draw two points more than 2.5 hexes apart as a jump.
- **Half speed** (turn mod `{"kind": "half_speed", "hero"}`; `pace(s, h)`): the match scene hands the pace to the
  ball. A ball at pace 0.5 is thrown at half the speed, starts at half the speed when a hit wakes it, and slows
  down half as fast, so it goes half as far in about the same time; a grid knockback takes half the steps.
- **Seeing the aim** (`GameState.aim_peek`): `sees_aims(s, slot)` is true for a player that played it when no
  player of another team did (two opposing ones cancel). Such a player's AIM is refused while a hero of another
  team still has to aim (`aim_wait`); `must_aim` is what the scene, the HUD and the bot ask. `NetProtocol.redact`
  leaves the other aims in that seat's state.
- **Kick** (turn mod `{"kind": "kick", "hero"}`): the rules only say who may (`can_kick`) and that it was used:
  `apply_roll` reads `RollResult.kicked` and takes the mod off. The kick itself is the table's: `BallBody.kick(deg)`
  turns a rolling ball in its next physics step, once a roll, at the speed it has. The match scene holds the ball
  while the left button is down (time scale 0.1, three seconds of real time at most) and clamps the turn to
  `KICK_MAX_DEG`. Decided 2026-11-30: the whole table slows down on every screen, and holding the ball uses the
  kick up even when it is let go unturned.

The same evening the cards got their words (`docs/fx-keywords.md`, "Words that came with JO1"; tests in
`test_jo1_fx.gd`). What that added to the rules beyond the nine mechanics:

- **A KO may be answered** (`settle_fall`, `ko_reactions`, `play_reaction`, `fall`): a hero at 0 HP whose player
  holds a `WOULD_KO` card playable for it is "dying" (status; no hit reaches it, the hits still waiting drop it)
  until its player answers the `KO_REACT` choice. A card played that way skips the phase lock, not the colour, the
  first tag or the price.
- **A form that keeps its hero at 0 HP** (`STATUS SELF UNDEAD` on a temporary Evolution with 0 HP): `hero_damage`
  and `heal` do nothing to it; `_finish_battle` fells a loser that has it (not one in the battle's `spared`, not
  one with `no_ko`), `ring_out` fells it, and `_drop_temp_evolution` fells it when the form goes. No other
  Evolution goes on meanwhile.
- **Statuses read by the rules:** `no_battle` (`_find_battles`, `_joiners`), `no_energy` (`energy_stages`),
  `no_roll` at the Start phase (`activation_error`, `_apply_start`), `no_ko` and `soft_body` (`hero_damage`),
  `double_kb` and `soft_body` (`_finish_battle`), `spare_friends` (the runtime's groups). `HeroState.status_from`
  says who put each status on; `cleanse` takes off the bad ones an opponent put on.
- **The end of a battle is two steps** (`_finish_battle`, the battle's `after`): what waited for it runs, then a
  winner that says which way the losers fly is asked, one loser at a time (`kb_dirs`), and only then the
  knockbacks are dealt. The battle also keeps what each hero took (`took`), and a winner with `hit_all` armed
  gets one damage decision for every loser it reaches.
- **Walls** may end with a turn (`WallState.until_turn`) and be soft for a turn (`soften_wall`, `soft_walls`):
  the match scene marks the wall body, and a ball that hits a marked body stops in its next physics step.
  `WallState.kind` says what it is made of for the table to draw ("" stone, "line" the flames of a WALL_LINE).
- **Choices of more things at once** (`kind: "cards"` or `"hexes"`, answered with a list) and `"number"` have their
  windows in `MatchHud` (`_discard_dialog`, `_cards_dialog`, `_lay_prompt`, `_number_dialog`). What is picked so far
  lives only on that screen; nothing is sent before the button. `FxRuntime.gain_per_count` tells the window what each
  card or Energy gives.
- **Small ones:** `stays`, `in_a_battle`, `_late_draws`, `_pair_bonus`, `stage_word` (SILENCE, KB_BONUS, KO_DRAW
  on the card of the stage a hero stands on), a card's own cost floor (`FxRuntime.min_cost`), and a turn's cost
  change marked NEXT being used up by the first card it fits.

## What the second quest set added to the engine (built 2026-12-09)

The fx words are in `fx-keywords.md` ("Words that came with DQ2"); tests in `tests/test_dq2_fx.gd` and scenarios
91–94. What they needed from the engine:

- **Who KO'd whom** (`GameState.kos`: turn, hero, the team whose doing it was; `RulesEngine.ko_count`), for
  "if you KO'd an Opponent's Hero last turn". A side's KO is one its hero dealt (a battle or a card) or one by the
  DMG of a ring-out its ball or knockback caused (`GameState.ring_out_by`, set by `ring_out`; Marko 2026-12-09).
  A trap's, a status's, the turn's end and a hero that rolled itself out are nobody's.
- **Counts on cards in play** (`GameState.counters`, by `"slot|card id"`), for TALLY.
- **Things that outlive the turn** (`GameState.lasting`): a price set for next turn (moved into `turn_mods` as that
  turn begins, `_start_lasting`), and a battle prize, which `_resolve_battle` hands to the winning side as a
  one-card discount that waits until it is used.
- **What a card's price used up**: `FxRuntime.cost_uses` lists every change that counts for a play (passives, the
  turn's changes, lasting ones); `_play` spends the one-card ones (`spend_cost_uses`). `card_cost` takes a set price
  (SET_COST) when it is the lower one, never under 1. A one-card discount that takes nothing off the card played
  (it costs 1 already, or the others got it there) is not spent (`_uses_kept`, Marko 2026-12-09); a `FIRST` line
  left waiting is noted on the play (`turn_plays[].waived`), so the card is not its first.
- **Cards that stay on** (`RulesEngine.permanent`): REMOVE_EVO and REMOVE_EQUIP never offer or take them; a ring-out
  keeps an Equipment marked `RING_OUT`; a KO takes everything as before.
- **REQUIRE on any card type**: asked in `_play` before the card's own branch (an Action's is asked with what its
  effect needs, as before).
- **A trade with the play** (TRADE_IN): `play_card` takes `trade` (`hand`, `hero`, `none`); without it the engine
  answers `say what to trade: …`, the same way it asks who takes an Equipment. The HUD and the bot answer it.
- **The ability a hero has now** (`RulesEngine.ability_card`): its own card's, or this turn one copied over it
  (COPY_ABILITY, a turn mod). `FxRuntime.sources` reads it; stats, tags and size still come from `stat_card`.
- **A locked stage** (`StageState.locked_until`): `no_roll` and `no_battle` ask it for every hero standing there,
  and `energy_stages` leaves the stage out. **A terrain for some turns** (`terrain_override_until`), taken off in
  `_end_phase`.
- **Revive** (`RulesEngine.revive`): the hero is back in its start zone with the HP named; the match scene brings
  its ball back the way a replay stepping back over a KO does.
- **Weight from Equipment** (`_worn_weight`, read by `weight`): only an Equipment's own unconditional
  `PASSIVE: BUFF EQUIPPED WGT n`; `_resize` runs as Equipment goes on and off.
- **Walking instead of a throw** (WALK; secret since Marko's ruling of 2026-12-09): nothing is asked. The hero's
  player sends the walk where an aim goes, `aim {walk: [q, r]}`, one of `RulesEngine.walk_options(s, slot)` (the
  free hexes within the card's reach; none for a hero that Stays, cannot Roll or is in its start zone). It sits in
  `GameState.aims` like a throw, so no other seat reads it (`NetProtocol.redact`; a seat that sees aims sees it).
  When every aim is in, `_reveal_walks` makes the walks, the initiative player's first (events `walked {hero, from,
  to, steps}` and `moved {by: "walk"}`): the hero gets `no_roll` for the turn, its aim becomes `{skip: true,
  walked: true}` so the table throws nothing for it, and whoever is left is thrown; with nobody left the phase goes
  on to Postroll. A hex another walk took first puts the hero on the free hex nearest to it, of those the one
  closest to where it stood (`_walk_end`, Marko 2026-12-11; `walk_blocked` when that is its own hex); it is still
  not thrown. The bot walks when the best hex it can walk to scores within `Bot.WALK_SURE` of its best throw
  (a walk cannot miss).
- **A stage that is moved** (MOVE_STAGE, Marko 2026-12-11; `stage_move_options`, `move_stage`): a hex choice of
  where its middle goes (the decision carries `stage`). Only `center` changes on the stage, so all that is its own
  goes with it. Heroes and companions whose hex it covers ride (`moved` with `by: "stage"`, no claim is lost:
  nobody left the stage). Walls under it lose those hexes (`wall_broken`, then `wall_gone` for an empty one); a
  hero under a rider goes to the free hex of the stage nearest to it (`by: "stage_push"`); cores under it go to a
  random free hex in rings 2 to 4 round the new middle (`GameState.random_int`, so replays and guests agree).
  Marko 2026-12-11: a wall of several hexes loses only the hexes under the stage; a hero the stage has no free hex for
  goes to the nearest free hex beside it; a destination that would put a rider's ball off the map is not offered.
- **A look at the deck** (DIG, SCRY) is a decision marked `private`: the network host blanks its options, cards and
  prompt for every other seat. In the Start phase such a look holds nobody else's hero pick
  (`only_looks_of_others`, 2026-12-21): the other players' `select` is taken meanwhile, and the phase waits for the look. The card a DIG takes is a `card_shown` event with `found`. A DIG also says where in `cards` the ones that may be taken stand (`fits`, in the
  order of the options after "Take none") and which `tag` it asks for; the HUD lays the cards out by it.
- **Before a won hit** (`BATTLE IF WIN_FIRST`, 2026-12-27): the battle is decided and its event is out, the hits wait
  (`hits_due` on the battle) until every such line is answered; then they are worked out from the stats of that moment.
- **Battle-end lines of an Assist** (`BATTLE IF WIN/LOSE/WIN_HALF`) now wait for the battle (`fire_battle` defers
  them); `_resolve_battle` keeps the HP of every hero as the winner is named (`hp_then`).
- **Put on in the battle** (`FxRuntime.arm_worn`, 2026-12-30): the battle-end lines of heroes, forms and Equipment are armed as
  the Battle phase begins (`fire_phase`); an Equipment or an Evolution that goes on later in it arms its own then, and what the
  replaced ability still waited for is dropped.
- **The rulings of 2026-12-09**: a ward (`warded_from`) lets through only what is the hero's own side's doing, by
  the team behind the hit (`_team_behind`): its own card's cost and a ring-out it rolled itself into; terrain and
  statuses do nothing to it either (Marko 2026-12-11). The winner's knockback is settled as its hits land (`battle["kb_from"]`: who
  knocks each loser back and which way), before the lines that waited for the battle's end run, so a loser's
  "knock the Opponent's Hero back" does not carry the winner out of reach of its own knockback.
- **A ghost ball** (`STATUS <t> GHOST TURN`, `RulesEngine.ghost_roll`; built 2026-12-11): the match scene gives it
  to the ball (`BallBody.ghost`). While a throw of it lasts the ball is on a layer of its own (`LAYER_GHOST`) and
  its mask names only the ground, so it passes through the other balls and the walls (walls moved to
  `LAYER_WALLS` for that) and the scene counts no core for it; a knock moves it as any ball. It stops as ever and
  the usual snap puts it on the nearest free hex. `apply_roll` puts a thrown ghost down last, ignores cores the
  result names, and moves an end hex that is taken or in a wall to `nearest_free` (ring by ring), so an outcome
  from anywhere else is safe too.
- **Not built**: a
  mark on the table for a locked stage, a copied ability or a walk on offer (the log says them).

## Spent cores (`MatchSettings.core_rules = "spent"`; decided 2026-12-23/25, rules built 2026-12-25; the rule of Standard since 2026-12-27)

The cores as they were (core cards the players bring, worn in slots for a lasting bonus) are `core_rules = "worn"`,
an option since 2026-12-27 and still what `MatchSettings.new()` and settings saved without the key mean. With
`core_rules = "spent"`:

- **The game's own cores.** No core card enters the match (`PlayerState.core_cards` is kept but unused) and nobody
  places a core: when the stages lie, `_lay_cores` puts eight on the table and the `setup_cores` phase passes by
  itself (`GameState.cores_laid`, event `cores_laid {cores: [{core, kind, hex}]}`). A core has a `kind`
  (`pwr`, `dmg`, `kb`, `en`), no card, owner -1, id `core:<n>`, and always lies face up. Two of each kind:
  one in the near half and its image across the middle row (same column, row N-1-row, same kind). The
  rows in front of each start zone stay empty (`core_free_rows()`: 4; 3 on 17×17, 2 on 15×15), none lies on the
  middle row, cores keep the core gap from each other and `core_stage_gap()` empty hexes from a stage (2; 1 up to
  17×17). Each pair of gaps gets
  `CORE_LAYOUT_TRIES` random tries; then both gaps shrink by one (`setup_gap_relaxed {cores, gap, stage_gap}`).
  With these numbers the eight have fitted on every map size measured.
- **Carrying.** `pick_core` → `_carry_core`: a hero carries up to `core_carry` (2; `core_cap()` gives the number
  for either rule, 0 plays without cores). Event `core_activated {core, hero, kind}`, as for a worn core, so the
  cards that speak of activating a core (ACTIVATE_CORE, TRAP_CORE, the `CORES` counter) work on carried ones. A
  carried core adds nothing to `stat()`. A hero that carries all it can leaves the core on the table; one that
  comes to rest on it pushes it to a free hex beside the ball (`_push_cores_from_under`, event
  `core_pushed {core, from, hex, hero}`). Nothing goes to an inventory.
- **Spending** (`spend_core {hero, core}`, `spend_core_error`, `spendable_cores`): in a card round, when it is the
  player's turn to act, in place of a card; it resets the passes and hands the turn on like a card. Only the hero
  the player's cards go to may spend (`card_context_heroes`: the activated hero; in a battle, a hero of the
  player in it), not a player left with Pass or an Assist, and in a battle one core a side
  (`battles[i].cores_spent {team: kind}`). `pwr` +3000, `dmg` +3, `kb` +3 go into `phase_bonus` (to the end of
  the phase; in the Battle phase that is the hero's battle), `en` gives 2 energy with no cap. Event
  `core_spent {core, kind, hero, player, amount}`. A core spent in a battle that ties is spent.
- **Back onto the table** (`fling_core`): a spent core, and every core off a ringed-out or knocked-out hero
  (`_shed_cores`), lands on a random free hex off the stages that touches no ball (`touches_a_ball`: no ball on
  the hex or beside it; 2 hexes from the centre of a seven-hex ball). Event
  `core_scattered {core, hex, why}`, `why`: `spent` | `ring_out` | `ko` | `edge` | `knocked` | `loose`.
- **What the screen is told**: the `battle` event also says how it ended: `winner` (a team; -1 a tie, -2 nobody, when every
  side gave up), `hits` (the DMG of each winner that reaches a loser), `far` (none does), `cores` (`[{core, kind, hero}]`
  that may fall) and `by` (the slot that picks); older replays lack them. `ko` carries `cores`, the kinds the hero held.
- **A lost battle** (`_offer_core_drop`, `_knock_core_off`): when the battle has a winner and a winner reaches a
  loser, one core falls off a loser that a winner reaches, before the hits. With more than one core to pick from
  the winner picks: decision `drop_core {player, battle, options}`, answered with `choose {value: core id}`; the clock's
  safe move is a random one. The core flies from its hero in a random hex direction, 2 to 4 hexes (event
  `core_knocked_off {core, kind, hero, by, from, dir, steps, path}`, `path` the hexes it flew over): the first other
  hero in its way takes it; a wall, or a hero that carries all it can, throws it back the way it came; off the
  table it comes back like a spent core (`why: "edge"`); else it lies where the flight ends, or on the nearest
  free hex when that is a stage, a wall or another core (`why: "knocked"`). `CoreState.fell_from` names the hero
  it fell from until the next battle starts: that hero cannot pick it up while this battle's knockbacks land.
- **Ability cores.** `deactivate_core` is unchanged: the core goes to the inventory of the hero's player, who puts
  it back within that hero's range (`return_core`). With the hero off the map there is no range, and the core is
  thrown like a spent one (`why: "loose"`).
- Ring-outs that wait together (`pending` damage decisions marked `ring_out`) are asked in turn order, the
  player with the initiative first. This holds for the worn cores too.

### Bochet's cores (`MatchSettings.core_bochet`, on by default with spent cores)

- **When.** `_bochet_turn` runs as every turn begins, after the draw and before the Start phase. On turn 3, 6,
  9 ... (`BOCHET_EVERY`) a core `bochet:<n>` falls on a random free hex off the stages within `BOCHET_SPREAD` (3)
  of the middle of the table (wider only when nothing there is free), `locked`; event
  `bochet_core {core, kind, hex}`. Its kind is one of `BOCHET_KINDS` (`again`, `giant`, `wave`, `hand`), never
  the one before it (`GameState.bochet_last`). One still lying from before is removed first
  (`core_gone {core, kind, why: "replaced"}`); one a hero carries is left alone.
- **Locked.** While `CoreState.locked` nobody takes it and a ball may lie over it. As the next turn begins it is
  unlocked (`bochet_core_unlocked {core, kind, hex, hero}`): a hero whose ball covers its hex and that has room
  carries it at once; of two, the one whose centre is nearer, then the earlier in turn order. With nobody to take
  it, it is a core on the table like any other (a ball at rest on it pushes it out).
- **Carried** like any core: it takes one of the hero's two places and shows to everyone.
- **Used once and gone** (`core_spent`, then `core_gone {why: "spent"}`), each kind at its own moment
  (`_core_use_error`):
  - `giant`: in Preroll, by a hero that Rolls. The hero gets the status `giant`, `weight()` is 4 at least and it
    covers seven hexes (`_resize`: growing on the map pushes its neighbours out, as an evolution to WT 4 does).
    When the throw's result is applied, or when Postroll starts without a throw, it is its own size again
    (`_end_giants`, event `giant_over`); a KO or a ring-out ends it too.
  - `again`: when the balls have stopped. The roll offer of a hero that rolled lists it (`cores`), and
    `spend_core` answers the offer: `roll_again`, as the cards that say so.
  - `wave`: in Preroll or Postroll, by a hero on the map. Every other hero within `WAVE_REACH` (2) hexes of it,
    its own side's too, is knocked back `WAVE_PUSH` (3) straight away from it, the farthest first
    (`bochet_wave {hero, hit}`). A knockback like any other, the doing of the spender's team: the sim moves the
    balls in the game, a hero that cannot be knocked back stays, a ring-out costs what it costs.
  - `hand`: in Preroll or Postroll, by a hero on the map; `spend_core` also carries `target` and `hex`.
    `hand_options(s, hero)` lists them: any hero on the map (its own too, not one warded from the other side),
    onto any hex up to `HAND_REACH` (3) away where its ball has room. The move
    (`bochet_hand {hero, target, from, hex}`, then `moved {by: "hand"}`) turns a stage face up and takes the core
    lying there, as a card's move does.
- **Lost for good.** A ring-out, a KO, an ability that deactivates it, or the winner of a battle picking it
  (`core_knocked_off` with `steps: 0`): the core is removed (`core_gone`), it never flies back onto the table.

Assumptions (mine, until Marko says otherwise; the questions are in `pitanja.md`):

1. A stat core lasts like a card without a duration. (It may be spent in any card round, also where it does nothing:
   Marko 2026-12-25.)
2. With winners of two players, the one whose reaching hero has the most Power picks.
3. A single core among the losers falls without a question.
4. The flight is a straight line of hexes; bounced on both sides (a wall and a full hero), the core falls where it is.
5. "Touching a ball" is the ball's hex or one beside it.
6. Bochet's cores: the landing hexes (within 3 of the middle), a place taken among the two (Marko 2026-12-25),
   "touching" at the unlock being the ball's own hexes, the giant ball only for the hero about to be thrown, the
   hand lifting a ball over anything in between, and only one on the map (Marko 2026-12-25). The wave and a mine's blast
   throw companions too, whichever card they come from (Marko 2026-12-25, `_throw_from`).
7. Not built yet: the sim's facts for a pushed core (the engine alone moves it only from under a ball at rest)
   and for a ball rolling over a locked core, the bot's use of cores, the table and its MATCH RULES switches.

### Mines (`MatchSettings.core_mines`, on by default with spent cores)

- **State**: `GameState.mines`, a list of `{id: "mine:<n>", owner, kind, core, shown}`. A mine belongs to a core, not
  to a hex: it goes wherever its core is pushed. Kinds (`MatchSettings.MINE_KINDS`): `spikes`, `glue`, `spring`,
  `gulp`, and the large `bomb` and `blast` (`BIG_MINES`). `MINES_EACH = 2`, `MINE_DAMAGE = 2`, `MINE_REACH = 2`,
  `MINE_PUSH = 3`.
- **Planting** (`plant_mine {core, kind}`, `plant_mine_error`, `mine_choices`): under one of the eight cores lying
  on the table (never Bochet's, never one a hero carries). A player's two mines differ in kind, lie under two cores
  and one at most is large; both players may mine the same core. The first two are planted in the `setup_mines`
  phase, after the cores lie and before the hands are dealt, in turn and one by one from the initiative
  (`next_to_plant`); without `manual_setup` the game plants them at random. The log says only `mine_planted
  {player}`.
- **The bot's mines**: a Hard bot picks among its best plantings (`Bot._plant`, `_mine_value`: cores the other side will go for,
  not its own way), takes a mine it knows of off a throw over that core (`MINE_COST`), and never looks at a mine it may
  not see. An Easy bot plants at random.
- **Going off** (`_set_off`, from `_carry_core`): when a hero takes the core, every mine under it goes off, whoever
  planted it (event `mines_set_off {core, hex, hero, mines: [{id, owner, kind}], touch}`). The hero still has the
  core, except with a `gulp`: the core comes up on a random free hex (`fling_core`, why `gulp`) and nobody has it.
  A hero that cannot take the core (two already, or it fell from that hero this battle) sets nothing off.
  - **At the touch** (Marko 2026-12-25). The table asks `core_touch(s, core, hero, taken)` as a ball touches a core:
    `what` is `take`, `push` (no room: the ball pushes the core) or `over`; with `take`, `ball` is the one push the
    mines give (`mine_push`: `blast` over `bounce` over `stop`), `gone` says the core vanishes. The table moves the
    balls there and then (`blast_moves`: not one immune to knockback) and reports `RollOutcome.core_touches
    [{core, ball, near}]` in the order it happened, and `cores_moved {core: hex | []}` for pushed cores.
  - The damage follows when the outcome is applied (`_mine_hold`, `_fired`, `_resolve_mines`): `spikes` to the hero
    that took the core, `bomb` to every ball in `near` (event `mine_blast {kinds, hex, hit}`), `MINE_DAMAGE` each.
    Without the table's facts (a card put a ball on the core, the grid) who is near is judged where the balls lie,
    and a blast is a knockback of `MINE_PUSH` straight away from the core, the farthest first.
  - Two mines under one core do not add up: a hero takes `MINE_DAMAGE` at most, only the strongest push moves the
    ball, a gulp always takes the core. Both are spent. Damage and knockback of a mine are nobody's doing.
  - Taken from afar (`pick_core(s, h, c, false)`, a card that activates a core): spikes and gulp work, glue and
    spring do nothing, a large mine goes off round the core and not round the hero.
- **New ones** (Marko 2026-12-25): on turn 3, 6, 9 ... (`MINES_EVERY`, `_mines_turn`) every player gets one decision
  `plant_mine {player}` for each mine it is short of `MINES_EACH`. They wait together (`plant_index`), each player
  answers its own in any order, and they block only its own hero pick (`only_looks_of_others`). Out of time: a
  random legal mine (`MatchClock`), in the setup phase too.
- **Hidden**: `NetProtocol.redact` leaves a seat the others' mines as `{id, owner, shown: false}` until `shown`.
  With spent cores "reveal a Core" (`REVEAL_CORE`, decided 2026-12-26) looks under every core in Range at once, and
  only the player who looked learns what lies there: `look_for_mines` adds the seat to each mine's `seen_by`
  (`mine_known`), and the log says just where it looked (event `mines_looked {player, cores}`).
- A core in its crystal is out of every card's reach; a hero that carries all it can is offered no core to take
  (ACTIVATE_CORE).
- Scenarios 107 and 108, `tests/test_core_mines.gd`.

## Points (`MatchSettings.win_rule = "points"`; decided and built 2026-12-28; the rule of Standard)

`MatchSettings.new()` keeps the classic win (`win_rule = "classic"`: `stages_to_win` stages, or every hero of the other
side knocked out), so old saves, replays and the scenario tests play as they did; `standard()` plays for points. In a
match on points `_check_win` does nothing and `_check_points` decides.

- **What scores.** A claimed stage `POINTS_STAGE` (3), a KO `POINTS_KO` (2), a ring-out `POINTS_RING_OUT` (1). The
  points always go to the other side of the stage's claimer or of the hero's player, whoever's doing the KO or the
  ring-out was (its own card's, a mine's, its own team's ball). They are kept in `GameState.points`
  (`{turn, team, amount, by, hero | stage}`), counted by `points_of(team)` and never taken back. Event
  `points {team, amount, by, total, hero | stage}`.
- **The end.** A side with `points_to_win` (9) or more and more than every other side wins: result `"points"`. It is
  looked at when nothing more is asked (`_continue`, and as the End phase ends), so everything one move set going
  counts as one moment: both sides over the line and level, the match goes on until one leads. Nothing is decided
  while a ring-out's point may still be bought off.
- **A KO** takes the hero's evolutions, Equipment and cores as ever; the hero is out (`ZONE_KO`) for the rest of the
  turn and comes back as the turn ends (`_return_fallen`, the last thing of the End phase): in its start zone, the base
  hero with all its HP. Event `revived {hero, hp, returned: true}`. It may be activated in the turn that follows. No
  side is ever out of the match for having every hero down.
- **A ring-out costs no DMG.** The hero's player gets the decision `ring_out {player, hero, cards, team}`
  (`RulesEngine.DECISION_RING_OUT`), answered with `choose {value: [card ids]}`: exactly `ring_out_cards` (3) cards
  from the hand stop the point (events `hand_damage {by: "ring_out"}`, `point_stopped {player, hero, cards}`); none
  lets it go. With fewer cards in the hand the player is asked all the same and can only let it go. With
  `ring_out_cards = 0` nobody is asked and the point counts at once. The move timer lets the point go. Ring-outs
  waiting together are answered in turn order, as before.
- **A miss.** A hero thrown in the roll being applied (`RollResult.thrown`) that leaves the map before that roll is
  over missed, whatever sent it out: its own throw, another thrown ball, a mine it set off. The `ring_out` event says
  `miss: true`, nobody scores, and it costs what a ring-out always cost: 1 DMG or a card (`damage` decision with
  `ring_out: true`). Paid with the last HP it is a KO, and that scores. A hero that was not thrown in that roll is
  never a miss, not even its own side's second hero pushed out by its own ball.
- **Ring-out and KO at once** are the KO alone: a hero kept at 0 HP by its form that leaves the map is knocked out
  with no ring-out asked, and a KO that reaches a hero whose ring-out is still being asked about (a mine's DMG in
  the same roll) drops that decision.
- **Cards that bring a KO'd hero back** (`REVIVE`) are not played in a match on points (`first_error`): the hero
  comes back by itself. They wait for a new effect.
- The bot lets a ring-out's point go unless it would lose it the match (Hard: or the table looks better without
  the cards); `evaluate` counts a point as a third of a claimed stage.
- Tests: scenarios 112 to 117, `tests/test_points.gd`.

Read this way where the rule says nothing else:

- The miss is about the roll, not the turn: a thrown hero that loses a battle later in the same turn and is knocked
  off the map is an ordinary ring-out, a point for the other side.
- A blast the table did not throw itself (a mine set off outside the table's own run of the roll, with physics
  knockback) flies after the roll is over: a thrown hero it sends out then is an ordinary ring-out.
- A hero that falls in the End phase (fire, a hero marked to go down) comes back in that same End phase.

## The card rework of 2026-12-26 (built 2026-12-27)

The words are in `fx-keywords.md` ("Words that came with the card rework"), the tests in `tests/test_rework_fx.gd`,
`tests/test_ball_sway.gd`, `tests/test_core_field.gd` and `tests/scenarios/100_table_combo.json`.

- **Table combos**: the move `table_combo {combo, hero?}` in any card round; state `PlayerState.table_combos` for
  the ones that stay; events `table_combo`, `table_combo_lost`. `RulesEngine.table_combo_options` is what the HUD
  shows as cards with a price.
- **Meals**: special cores with a cook (`CoreState.cook`); `RulesEngine.place_meal`, `random_meal`, `meal_guest`;
  events `meal_placed`, `meal_served`, `meal_eaten`, `meal_left`. `CoreField` serves during a roll with spent cores;
  with worn cores the match scene has to do the same when the cook's ball touches its meal.
- **A stopped move**: decision `stop_offer` (`RulesEngine.DECISION_STOP`), event `card_stopped`.
- **The Roll phase**: `aim {leap, card}`, `RulesEngine.leap_options`, `sways`, `GameState.extra_ball`.
- **Tokens**: `play_card` takes `count` (SALVO); `RulesEngine.token_cap` (KEEP_TOKENS).
- A core an effect deactivates after a choice is asked back in the same phase.

The match scene and the HUD show all of it (2026-12-27): `CoreHand` and `CoreCells` the table combos, `MealFx` and
`MealLooks` the plates, `RoundDrum` and `RoundsFx` the rounds, `MatchHud._stop_dialog` and `_grave_pick` the two
windows, `_leap`, `_draw_shot_lines` and `_sync_extra` in `match.gd` the rest. The extra ball is a body of its own
(id `GameState.extra_ball.id`) that never touches the hero it starts from.

Assumptions (mine, until Marko says otherwise; the questions are in `pitanja.md`):

1. "Once Per Turn" on a stage line that answers a core being used is once a turn for each player.
2. Looking for mines "finds" only mines the player did not know of: not its own, nor one it has looked at before (Marko 2026-12-27).
3. A core turned into a Ladybug is never one of Bochet's, and comes back on a random empty hex.
4. Each table combo fires at most once a turn; two different ones may both fire in a turn.
5. A table combo with no Equipment in it is always for the activated hero (Marko 2026-12-27).
6. Of two friendly heroes as near to the cook, the one with less HP eats (without a table to say who was nearer).
7. A third meal is not made: `MEAL 2` with one lying makes one, with two lying the card is not played.
8. A shot is stopped by a wall, a hero or a companion on the straight line of hexes; it has no range.
9. A stopped card loses every line of its text; its stat box and its price stay as played.
10. The guard is asked when any hero the card could move stands within reach, whoever's hero that is.
11. The hero that leaps picks up nothing. A core it lands on flies as far as the heroes beside it, in a random direction,
    by the rules of a core knocked off in a battle (`_core_flight`); a core in its crystal, a meal and a Ladybug are
    not landed on (Marko 2026-12-27). DMG of the landing hits every hero beside it, its own side's too, before the
    knockback; the leaping hero's own DMG is a line of its own on the card (Marko 2026-12-27).
12. A trap on a meal (`TRAP_CORE`) springs on the hero that gets the meal: one its cook serves is hurt, the cook is not.

## What the DQ4 set added to the engine (built 2026-12-29)

The words are in `fx-keywords.md`, "Words that came with DQ4". What is state or shape:

- **Hidden things** (`GameState.hidden`, `hidden_made`): `{id "hidden:n", kind "blade" | "bloom", owner, hero, card, hex, dmg?}`,
  put by `RulesEngine.hide_thing`. The log says that one was hidden (`hidden_put`), never where. `BladeField` (sim) watches
  the rolling balls; what they touched is `RollOutcome.blade_touches` (`[{id, ball, hex}]`), in the order it happened,
  and the engine cuts from that (`blade_cut`). A hero a card puts on such a hex is cut by the engine itself.
- **Walls round a stage** are a `WallState` of kind `"ring"`; `until_ko` names the two heroes whose KO takes it away.
- **A copy** (`HeroState.copy_card`, `copy_wt`, `copy_tags`): the hero keeps its id and whose hero it is; what it is comes
  from the copied card. A token Evolution goes to no graveyard.
- **A hero that would be KO'd** is asked about in `WOULD_KO` order: what the hero has on itself first, then a card in hand.
- **Heroes at `HAND_FIRST`** take no DMG while the hand can pay; a hand too small is discarded and the hero is KO'd. DMG as a card's cost
  is paid from the hand too: it needs that many other cards, whatever the HP (Marko 2026-12-29).
- **A hero that can't take DMG can't pay with it** (`_cannot_pay_dmg`, Marko 2026-12-29): a card, a combo or an ability whose cost
  is DMG to it is not played at all. So with `NO_DMG`, `STONE` and, in the Battle phase, `soft_body`.
- **Other answers of 2026-12-29:** an ability whose text names no phase is `ANYTIME` (once for the turn as a whole);
  `UNDONE_BONUS` lets the player pick among several undone cards; `GRAVE_EQUIP` asks the colour; `KO_SEARCH … BY {Hero}`
  counts only that hero's KO.

## Assumptions

Things the GDD does not spell out; each is one line to confirm or veto.

1. **Hits:** (confirmed 2026-10-26) every winner that reaches a loser hits once with its own DMG; the owner of the
   first reachable loser chooses which reachable hero takes it. A winner that reaches no loser deals nothing; the engine logs
   `out_of_reach {hero, losers}` so the win does not look like a skipped step (playtest 2026-11-06). Its card's "If you win
   this Battle" effects on an enemy of the battle miss too (`fx_missed {hero, card}`, Marko 2026-12-30): the reach is that of
   the card's hero, for a Combo or an Assist that of any winner. (Marko, 2026-11-02:)
   at least half of the hit, rounded up, lands on that hero; for the rest the loser may discard
   cards from the hand, 1 card per DMG (the player picks which), or take it on the hero too. With
   no cards in the hand it all lands on the hero. The deck never takes damage and there is no
   deck-out win any more (an empty deck only means no draw). A hit that knocks the hero out takes
   it out of the hits still waiting; a hit with nobody left to take it is wasted (`hit_wasted
   {hero, targets}`; online playtest 2026-11-07). Scenario 60. A ring-out's own cost is not such a
   hit: its hero is on its strip by then, and the choice waits until it is made or the hero is
   knocked out (two ring-outs in one roll both pay, scenario 69). Damage from cards ("take 3 DMG")
   is not a battle hit and goes where the card says. Event `hand_damage` {player, cards, amount,
   hand, by}; `deck_damage` / `deck_out` / result `deckout` live on only in old replays.
2. **Battle order:** (confirmed 2026-10-26) locked (tied) groups first, then the battle with the initiative player's
   activated hero, the other activated hero, then the rest in initiative order.
3. **Second tie:** (confirmed 2026-10-26) each hero flies straight towards its own strip (team 0 → +z, team 1 → −z)
   for the other side's highest KB.
4. **Setup** (confirmed 2026-10-26) places stages then cores alternately, starting with the initiative player,
   which is rolled before setup. `manual_setup = false` places everything at random with the
   same constraints (cores in the opponent's half, ≥ 3 from other cores and stage edges,
   never on a stage). If something still does not fit, the gap shrinks for the rest and the
   log says `setup_gap_relaxed`.
   Placing by hand looks ahead (Marko 2026-11-13: the sixth stage had no legal hex and the bot stood still):
   a spot after which the stages (or the cores of that half) still to come would not all fit is refused
   ("no room would be left for the stages still to come"), so every piece always gets out. `SetupFit` does the
   search; `stage_placement_error` / `core_placement_error` with no gap given are that rule, and what the
   table lights, the bot and the timer use. When the map cannot hold them at the match's gap at all (odd custom
   rules), nothing is looked ahead and a piece with no spot is placed at the widest smaller gap that has one
   (`stage_setup_gap`, `setup_gap_relaxed` in the log). Random placement is unchanged.
5. **Overflow cores** (confirmed 2026-10-26) (a hero already holding three) come back within that hero's range, or
   anywhere in the owner's half if the hero is gone. Inventory cores are queued at the next
   phase change; until they are placed the owner can do nothing else. A core an ability or a card
   deactivates is asked for at once, in the same phase, right after that effect's own choices
   (Marko 2026-11-07: Zoro's core waited for a Battle phase with no battle; scenario 61).
6. **Core pick-up order** (confirmed 2026-10-26) within one roll follows the order of results in the outcome
   (thrower first); the sim will stamp exact times later if that ever matters.
7. **Stage reveal** (confirmed 2026-10-26) happens when a hero's centre hex ends inside the stage's 7 hexes.
   Terrain applies from then until the turn after a claim.
8. **"Two heroes on a stage, no battle"** (confirmed 2026-10-26) means no battle this turn involved any hero
   standing on that stage.
9. (2026-10-26) The turn has six phases: Start (draw + hero + Roll/Stay in one `select` move, all
   revealed together), Preroll (cards), Roll (aims and throws only; "Roll Phase:" cards and
   abilities come as one `roll_offer` per player whose hero rolled (a hero that stayed has
   nothing to roll again, Marko 2026-11-02) and stop, options or none, so nobody can
   read "has a Roll Phase card" off who is asked; the offers of one stop are answered in any
   order; a roll again brings a new stop and new offers), Postroll, Battle, End. Declining an
   empty offer after a fixed wait is the client's job (auto-pass), not a rule. A hero's own
   non-optional effect that fires (a Hero or Evolution card) logs `triggered` {hero, card, index}
   first, so the HUD can show the ability's name. So does a card in play that answers a played
   card (`PLAYED`: {hero, player, card, index, cause}, cause = the card played; hero is "" for an
   Assist) and an effect that waited for the battle when it fires after it ({hero, player, card,
   index, after: "battle"}). The HUD says these two small, as a tag out of the hero's panel; the band
   is for an ability of the hero's own phase. A choice an effect asks carries its card in `resume.ctx.card`, and the HUD names it
   above the question. An offer lists
   only cards the first tag lets the activated hero play, and carries `at` (the log size at the
   stop) so a clock keyed on it is not restarted by the other player's answer. The decisions
   an answer asks for (a choice) go to the front of `pending`, before the other offers of the
   stop, so the answering player is not kept waiting.
9b. (2026-10-26) The move timer is not a rule: `MatchClock` (rules/) only says whom the game waits
   for, what for (`wait_key`) and the safe move when the time runs out (pass, keep, the marked
   or a random hero that stays when it may, a missed roll, a random legal placement, all the
   damage on the first hero offered, the gentlest choice). The match scene keeps the clocks locally and as the host;
   guests only show them. `timer_seconds` 0 = off.
   `deck_size` below the deck's cards (the Fast mode, GDD 13) plays the first that many of the
   shuffled deck: a random draw with the same copies and limits.
9c. (2026-10-26) Knockback mode `knockback`: "physics" (the game, 2026-10-26: every
   knockback is a real hit; the word on the cards stays Knockback) or "grid" (hex by hex, as
   above: the engine on its own, as in the scenario tests; not offered in MATCH RULES). A physics knockback is not applied by the
   engine: it waits in `GameState.pending_knockbacks` ({hero, dir, steps}), `_continue` stops
   and every move is refused with "waiting for the knockback" until the scene runs the sim
   (hit along the hex direction, power = steps / full-power hexes of the WT) and brings the
   `RollOutcome` to `apply_knockback`. The outcome lands every moved ball as a roll does
   (cores, stages, ring-outs); the balls and walls it hit are counted (`knockback.hits`) but cost
   nothing (Marko 2026-11-07: no wall damage any more; a ring-out costs 1 DMG, see below).
9d. (2026-10-26) `series_wins` > 1 is a series (`MatchSeries`, not a rule: the scene and the host
   keep it); `first_initiative` names who starts (the last loser), -1 draws lots as before.
   A seat may bring a sideboard (up to 10 cards its heroes may take, each under its limit;
   `MatchSeries.sideboard_error`) and swap up to 5 cards a break between games
   (`swap_error` / `set_cards`: only the break's deck and sideboard, the deck still legal);
   the swaps stay. Online the deck carries `sideboard`; the host checks swaps in `_series_deck`.
9e. (2026-10-26) The Draft mode is `DraftState` (rules/), pure: heroes A B B A A B with none shared,
   four packs of ten from the copy pool of both players' colours (evolutions only of drafted
   heroes), picks in turn, the rest to the other, no card of the other's colour or over its
   limit, a player with nothing legal skips, every deck filled to `deck_size` (20) at the end.
9f. (2026-10-26) The first tag rule (`FirstTag`, shared with the web app through
   tests/fixtures/first_tag_cases.json) locks a card to who may play it: General (any hero of
   its colour), a hero alias (the name follows the hero through evolutions; a name after "&"
   that is no hero yet is skipped, so "Shanks & Roger" is Shanks's until Roger comes) or a trait read off
   the hero's current card (the last evolution, else the base). (2026-11-16) A trait is any tag some
   Hero or Evolution card of the catalog carries, of any colour: no list names it (data/traits.json
   only describes tags now, and `CardCatalog.trait_names` is not read by the rule). A tag nobody
   carries is invalid. The spelling in messages is the one on the first card that carries it. `_play` refuses the others
   ("only for X", "Requires T"); equipment whose tag the hero no longer fits falls into the
   graveyard when an evolution comes or goes (`_drop_unfit_equipment`). A record still carries
   the list of described tags, which no longer changes how it replays (its own heroes and
   evolutions carry the tags its cards were played by). `{Sword}` effects count equipment cards, never a hero's trait.
   (2026-12-27) A line "X can play {Tag} cards of any color" (ANY_COLOR) on a hero, or on its Evolution in the deck,
   lets {Tag} cards of the other colours into the deck; the first tag must still fit that hero.
   (2026-11-15) "&" joins traits too, and heroes with traits: each part is a hero first, else a
   trait, and any one of them is enough ("Mage & Brave Hero", "Dai & Mage"). `kind_of` gives
   `heroes`, `traits` and `unknown` for every tag; the kinds are heroes (only heroes), trait (only
   traits, one or more), mixed (both). A part that is neither is skipped while another counts.
   Refusals: "only for X", "Requires T or U", "only for X, or Requires T" in play; in a deck
   "needs a Red hero with T or U", "only for X, or a Red hero with T".
9i. (2026-11-21) Companions (`CompanionState`, `GameState.companions`, at most one per player; the first is
   Coco Jumbo): a token on a hex, not a hero. Its Assist's fx puts it down (`PLAY: COMPANION`, a free hex
   next to the hero, never on a core, wall, hero or another companion; with no room next to it, the nearest
   ring that has a free hex, and the player picks among those: `companion_spots`, Marko 2026-11-22) and it lives while that Assist is in
   play (`_sync_companions` on every step of `_continue`); replaced or fallen, its Assist goes to the
   graveyard. Its hex is taken for heroes (`GameState.is_free`), cores and walls. The sim reports a pushed
   companion as a `RollResult` under the companion's id (`companion:<slot>`): it rests on `end_hex`, and off
   the map, into a strip or out it falls (`companion_falls`). Without such a result (the analytic roll, grid
   knockback) it stays, and a hero that stopped on its hex pushes it to the nearest free one
   (`_unstack_companions`). Hiding (`HIDE`): the hero's zone becomes `shelter`: `is_on_map()` is false, so
   range, battles, stages and targets leave it out; `FxRuntime.sources` skips it and its equipment; the
   groups ALL_FRIENDLY / ALL_ENEMY skip it; `_lost_active` puts its player on Pass or an Assist when it was
   the activated hero. It leaves a stage as by its own doing (no energy lost). Activating it (`select`)
   puts it on one of its exits first (`leave_shelter`): the free hexes nearest to the companion
   (`shelter_exits`: next to it when there is room, else the nearest ring that has one; Marko 2026-11-22). The
   move's `hex` picks which and must be one of them; without it, the first. Fallen with a hero inside:
   `ring_out(hero, "companion")`, the usual 1 DMG or a card, back to the start zone. Its Assist gone any
   other way: the hero comes out on the companion's hex, unhurt. `WANDER` runs with the Assist's END effects,
   before the turn ends. Events: `companion`, `companion_moved` (why: wander | pushed | knockback), `companion_knocked`, `companion_gone`
   (why: assist | replaced | fell), `companion_fell`, `sheltered`, `left_shelter`.
   Assumptions: a hero locked in a tie cannot hide; a hidden hero keeps its cores, equipment, evolutions and
   statuses (they tick as ever) and cannot be damaged or healed by cards (it is no target); the companion
   never rests on a core's hex; grid knockback treats a companion's hex as taken (the hero stops before it).
9g. (2026-11-01) Colorless cards: `color: "None"` passes the colour check in `deck_verdict`
   and `_play` (the first tag still counts), and `bonusColors` on the card drive the fx
   `BONUS` / `INSTEAD` effects and `OWN_COST` (docs/fx-keywords.md). The Draft counts a
   colorless card as a card of any colour.
g. (2026-10-26) A grid knockback stopped by a wall or a hero just stops (no damage since
   2026-11-07). A Wind stage draws its direction (`StageState.wind_dir`, one of six) when it is
   revealed; `terrain()` blows that way and the state and the replay keep it.
9h. (2026-11-15) Temporary evolutions: an Evolution card with `tempTurns` n (`CardDef.temp_turns`) is not a
   level. It sits in `HeroState.temp_evo` over whatever `evolutions` holds, with `temp_until` = the turn at whose
   end it goes (played in turn t: t + n − 1, so 1 = this turn). `stat_card` reads it first, so stats, ability and
   traits are its own while it lasts. Playing: any level of its hero (no level check); a new temporary one
   replaces the old; an evolution that stays takes the temporary one off and goes on the level under it
   (`evolutions.size() + 1`, counted without it). `remove_evolution` (the REMOVE_EVO verb) takes the temporary
   one first. `_end_phase` drops those whose turn is up (`_expire_temp_evolutions`, before the tokens go); a KO
   sends it to the graveyard. HP (Marko 2026-11-15): the damage is remembered both ways (new max − damage when it
   comes and when it goes, so 10/12 → 6/8 → 10/12), and the change itself never kills (1 HP at least).
   Equipment (Marko 2026-11-15): while the form lasts nothing falls; equipment whose first tag the form does
   not satisfy stays on but does not work (`equipment_works`: no stat bonus, not a source of effects), and
   `_drop_unfit_equipment` looks again when the form is gone. Such equipment still counts as equipped (the
   limit of 3, TRAIT_EQUIPPED and the like; Marko 2026-11-16). Events: `evolved` with
   `temporary: true, until`; `evolution_removed` with `temporary: true, why` (expired, replaced, evolved, removed).
   Scenarios 83 and 84, tests/test_temp_evolution.gd.
10. (confirmed 2026-11-11) `REVERSE_ROLL` puts the activated hero back where it stood when the Roll phase began
   (`GameState.roll_snapshot`); pushed heroes, picked cores and revealed stages stay.
11. (confirmed 2026-11-11) A hero in the start zone can be activated at any time, and a stunned or locked hero
   cannot; `select ""` is only legal when nothing can be activated.
12. (2026-10-26, confirmed 2026-11-11) A hero in its start zone reaches no hex (`reaches_hex` false, as `in_range`):
   a [Range] effect from there has no target. An Action whose first effect has nothing to work
   on (no hex for a wall, no core or hero in reach) is not played: it stays in the hand, costs
   nothing, and the hand shows why (`_play_blocker`).
13. (2026-10-26, confirmed 2026-11-11) A face-down stage turns face up whenever a hero stops on it: a roll, a
   knockback, an effect's move or a swap (`RulesEngine.arrive`).
14. (2026-10-30, playtest; confirmed 2026-11-11) A hero's optional ability ("may", Once Per Turn or not) is used only
   by a hero that acts: the activated hero, or in the Battle phase a hero in the battle being
   fought. Between battles nobody plays cards. A Battle Phase effect aimed at a hero picks among
   that battle's heroes; Remove Evolution only offers heroes with one.
15. (2026-10-30, playtest; confirmed 2026-11-11) A [Range] effect that names the opponent rather than a hero
   (`NO_CLAIM OPP`, `COST OPP`, `CHOOSE OPP`) needs an enemy hero in range. A chosen branch is
   checked in full before its first step runs, so a choice never half happens. FREE_PLAY offers
   only cards that could really go on the hero (`free_play_error`).
16. (2026-10-30, playtest; confirmed 2026-11-11) Battle members: the seed (or the locked group) and the enemies in
   range with it are the starters; then every hero in range with a starter of the other team
   joins, the seed's allies too (`_joiners`). (Marko 2026-11-06, playtest: the opponent's
   activated Zoro stood next to Luffy, a joiner, and was left out.) Then **one chain step**: every
   free hero in range (either way) with an enemy already in the battle joins, once; those pull
   nobody further. Scenario 41.
   A tied (locked) battle keeps only the locked heroes with an enemy of the group in range, either way
   (`_settle_locks`, Marko 2026-12-19): the others leave the lock and are free heroes, joining by the rules above;
   a group with nobody left ends with no battle and no tie counted (event `battle_lock_left {heroes, ended}`). A
   second tie of what is left is still the second. Scenarios 98 and 99.
- JO1-011 "3 copies at once": the third copy of the card played by the same player in the
  same phase also gives +5 DMG (`IF COPIES 3`).
- Stage reveal bonuses last while the hero stays on that stage and it is unclaimed.
- Stage-002 (Elbaph): "players in combat" are the players with a hero on the stage when it is
  revealed; the higher top-card cost gives their heroes there +2000 Power.
- Standard (`MatchSettings.standard()`): map 23×23, physics knockback, cards as printed
  (`range_delta` 0; it was -1 until the cards carried the lower ranges, 2026-10-26).
  `MatchSettings.new()` keeps the cards as printed (map 17) for the scenario tests. Throw distances at full power are
  22 / 18 / 15 / 11 hexes for WT 1–4.

## Decks the game builds itself

`DeckCode.random_deck` and `fill_deck` (random decks, decks topped up to a bigger size) ask `DeckSense` which of the
legal cards are worth holding with these heroes (Marko 2026-12-27). It reads the fx: a line that asks for tags, heroes
or card types counts only as far as the deck has them, and a card with too few working lines stays out. A card that
hands out a tag never opens that tag's cards; an Evolution does. Dear, narrow and general cards come in ones and twos,
the rest in twos to fours. No card is named there, so a new set needs no change; a new fx word that asks for the
player's own cards goes into `NEED`. When what makes sense runs out, any legal card fills the deck.
