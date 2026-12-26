# Match record: replay, save, continue from here

One format for three things (GDD 2): a **replay** (step through the phases, roll paths come from
the record, the physics never runs again), a **save** (resume from the last phase) and
**"continue from here"** (start a new match from any phase of a replay). The network host (step
3) sends the same frames, so a shared replay view and a reconnect use this too.

## Shape (`MatchRecord`, `format: 1`)

```json
{
  "format": 1, "game_version": "0.1.0", "cards_version": 7, "created": "2026-10-25T13:40:00Z",
  "settings": { MatchSettings dict },
  "players": [{"slot": 0, "name": "Marko", "team": 0, "bot": false, "deck_name": "...", "heroes": [...], "stages": [...]}],
  "decks": [ the engine deck dicts the match started with ],
  "seed": 123,
  "cards": { "OP1-001": { cards.json record }, ... },
  "evolution_weights": true,
  "frames": [
    {"index": 0, "turn": 0, "phase": "mulligan", "state": { GameState dict }, "moves": [ Move dicts ], "rolls": [ RollOutcome dicts ]},
    ...
  ],
  "finished": true, "winner": 0, "result": "stages"
}
```

- **A frame per phase the engine waits in.** `state` is the state at the *start* of that phase (the
  first moment the engine waits for input there, after its own triggers ran); `moves` and `rolls`
  are what happened during it, in order. Phases nobody acts in (end) fold into the next
  frame; their events are in the state's log. Every frame can be resumed as it is, without
  re-running any trigger.
- **Cards travel with the record** (`cards`: every card the decks, stages and cores use, as
  cards.json records, hand-written `fx` included). `MatchRecord.catalog()` rebuilds a
  `CardCatalog` from them, so an old replay plays with the cards as they were. A Combo is in no
  deck: every combo whose two cards are in the match goes along (since 2026-11-13; a record from
  before has none, so a match carried on from it offers no combo).
- **The heroes' order** is part of every state (`hero_order`, the ids as dealt: each player's as in
  the deck). A dictionary does not keep it through JSON, and the order says where a hero waits on its
  start strip and which battle comes first. A state without it (before 2026-11-13) loads by id.
- **Roll paths**: each `RollOutcome` keeps the sampled path of every ball; the replay view
  draws those instead of throwing.
- Moves refused by the engine are not recorded.
- **`rng_state` is a string** (2026-12-17): it is a 64-bit number and JSON reads numbers as floats, which lose its
  last digits, so a phase played again drew other cards. Older files hold the bare number; read a record with
  `JsonUtil.parse_record`, which keeps it exact.

Since 2026-11-30 a roll result may also say `mirrors` (times a Mirror stage sent the ball back), `zips` (times it went through a Zipper: the two ends are neighbouring points of the path, far apart, and are played as a jump) and `kicked` / `kick_deg`. The state may hold `clouds`, `zippers`, `aim_peek`, `turn_snapshot` and `specials_made`, a core `special`, a hero `swap_with` / `body_card` / `body_wt`. Older records have none of these and read as before. Since 2026-12-25 a roll result may say `start_at`, the seconds from the start of the roll until that ball moved (a ball another one or a mine set in motion): its path is played from then. Since 2026-12-26 the outcome says `glass_hits` ({hero, ball}: a ball that ran into the hero on a Mirror stage's glass and went straight back), and a stage in the state may have `glass` (hero, until, broken, energy). A record from before that keeps its recorded paths, but its Mirror stages follow the new rule when it is applied again. With spent cores the outcome also has `core_touches` and `cores_moved` (docs/rules.md); the replay works out what the balls take and push from the paths again (`sim/core_field.gd`).

## Writing it (`MatchRecorder`)

`MatchRecorder.start(engine, settings, decks, seed, players)` runs `RulesEngine.start_match`
and opens frame 0. `apply(move)` / `apply_roll(outcome)` go through the engine and, when
accepted, into the current frame; a phase or turn change opens the next frame with a snapshot.
When the match ends, `record.finished / winner / result` are set.

`MatchRecorder.resume(engine, record, index)` continues from frame `index` (default: the last):
the record is branched there (`MatchRecord.branch_at`), the moves of that frame are dropped
(the player makes them again), and recording goes on from that state. The original record is
untouched.

## Watching it (`ReplaySteps`, since 2026-12-17)

The match scene plays a phase move by move: `ReplaySteps.of(engine, record, frame)` puts the recorded moves through
the rules one at a time (`next()`, `advance()`) and the throws from their recorded paths. The next step waits until the
table is done with the last one (balls, bands, KOs, cards). **The recorded state has the last word:** at the end of a
phase the next frame's state is shown, and a move today's rules refuse (`refused`) skips the rest of the phase's moves,
so a replay from an older version may leave some moves out but never goes wrong for good.

- Pause stops the whole clock (`Engine.time_scale` 0), also in the middle of a throw, a battle or a KO; the speed is
  the speed of that clock. F8 over a replay stops it the same way until the box closes.
- Next: from a pause at the start of a phase it plays that phase and stops; otherwise it jumps to the next phase.
  Back: to the start of this phase, from its start to the one before. A jump has no animation and leaves nothing of
  what was being shown.
- The left and right arrows go from phase to phase and do not move the camera (up, down and WASD do).
- Balls are puppets there (`BallBody.puppet`): they go where the record says and the physics never moves them.

`tools/replay_check.gd` plays every replay on this computer through the rules and says which phases come out as they
were recorded (read only).

## Files (`ReplayStore`)

| What | Where | Notes |
|---|---|---|
| Replays | `user://replays/<created>_<players>.json` | local, one per match; `list_replays()` gives headers only |
| Replay headers | `user://replay_headers.json` | each replay's header, kept while the file's time and size are the same, so a list does not parse every replay (2 MB each) again; safe to delete |
| Match in progress | `user://saves/current.json` | written after every move; cleared when the match ends |
| Stats | `<shared>/stats/<created>_<players>.json` | `MatchRecord.summary()`: players, heroes, decks, winner, turns, battles, KOs, ring-outs, claims, cards played |

`user://` is `%APPDATA%\EvilBoce\` (project setting `custom_user_dir_name`). Replays stay on the
player's machine; only the summary goes into the shared folder (GDD 2).

`evolution_weights` (2026-11-29): an Evolution's `wt` in `cards` is a weight the card names (docs/rules.md,
"Weight of an evolved hero"). Records without it wrote "wt": 2 on every Evolution, which named nothing, so
`MatchRecord.catalog()` drops an Evolution's `wt` when the flag is missing or false.
