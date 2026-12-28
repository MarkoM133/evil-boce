# Build and run

Godot **4.5** (Jolt physics, GDScript). On Windows use `godot_console` for anything that
prints (tests, tools); `godot` opens the editor. Commands below run from the repo root.

## Data folder

The game reads cards, sprites and branding straight from the shared Syncthing folder
(the one that holds `data/cards.json`). Default:
`%USERPROFILE%\Documents\Other\TTS_Custom\EvilBoce`.

- Override for one run: `godot -- --data=D:/path/to/EvilBoce`
- Override for good: main menu → Settings → Shared folder, stored as `[data] path` (next to
  the display, sound and key settings) in
  `%APPDATA%\EvilBoce\settings.cfg`.

The main menu footer shows which folder and `cards.json` version it found.

## Run

- Editor: `godot -e --path game`
- Game: `godot --path game`

## Tests

```
godot_console --headless --path game --import        # first time, or after adding classes
godot_console --headless --path game -s addons/gut/gut_cmdln.gd
```

GUT settings are in `game/.gutconfig.json` (tests in `game/tests/`, `test_*.gd`). Rules
scenarios live in `game/tests/scenarios/*.json` (format in `rules.md`).

GUT does not report parse errors in scripts the tests never load (and warnings are errors in
this project), so after touching scene or tool scripts also run:

```
godot_console --headless --path game -s res://tools/check_scripts.gd
```

## Tools

- **Online smoke test** (headless; host, guest and the match scene in both roles over
  127.0.0.1): `godot_console --headless --path game -s res://tools/net_smoke.gd`
- **Online check of the Team Bucciarati mechanics** (headless, real time, so no `--fixed-fps`: a host with the real
  match scene and a guest over 127.0.0.1): `godot_console --headless --path game -s res://tools/net_jo1.gd -- --case=kick`
  (the guest sees the host's aim and aims last, holds its rolling ball, the host's table slows down, the ball is let
  go turned) or `--case=zipper` (the guest's ball goes through a pair of Zippers; the roll and the record carry the jump).
- **Replay check** (headless, read only): plays every replay on this computer, or the files named after `--`, through
  today's rules and says which phases come out as recorded: `godot_console --headless --path game -s res://tools/replay_check.gd`
- **Bot games** (headless, engine only: grid knockback and the analytic roll of `test_bot.gd`; random
  decks from the shared folder, `--fixtures` for the test cards). Counts hero damage by source, hand
  cards discarded for hits, KOs, how the matches ended, turns, cards played per turn and the energy
  they took, for weighing a rule change. A match is played for points (`--win=classic` for the win before 2026-12-28) and a stage's ring has 14 places
  (`--goal`); it also counts the energy put into stages, heroes knocked off a stage and what that cost, and
  contested stages. The same seed gives the same maps and decks under any rules:
  `godot_console --headless --path game -s res://tools/bot_games.gd -- --games=20 --seed=1 [--level=easy] [--win=classic] [--goal=10]`
  `--against=res://.shots/bot_old.gd` plays the project's bot against another version of it (a copy of an older `bot.gd`
  without its `class_name`), every match twice with the seats changed. Cores are hardly touched there (no balls roll).
- **Soak** (headless; Hard bots play both sides of the real match scene in every mode and
  it prints results, errors and stalls; exit code 1 on any problem):
  `godot_console --headless --fixed-fps 60 --path game -s res://tools/soak.gd -- --games=3`
  Options: `--modes=standard,fast,chaos,bo3,draft,grid`, `--seed=1`, `--max-minutes=40`,
  `--stall-minutes=3` (game time). A Standard game takes about 15 s.
  `--solid=1` puts walls down every turn that go again and looks for anything a ball can hit that is not there or not
  drawn (`tools/solid_audit.gd`): walls, balls, companions, glass, terrain. A game takes about a minute with it.

- **Throw ranges** (headless, prints a table):
  `godot_console --headless --path game --fixed-fps 120 -s res://tools/measure_throws.gd`
  Physics numbers live in `game/sim/physics_tuning.tres`.
- **Screenshot** (needs a window; saves to `game/.shots/`; `--audio-driver Dummy` keeps it silent):
  `godot_console --audio-driver Dummy --path game -s res://tools/screenshot.gd -- --scene=res://scenes/sandbox/sandbox.tscn --call=demo_setup,demo_closeup --out=closeup.png`
  Sandbox helpers for `--call`: `demo_setup`, `demo_closeup`, `demo_aim`, `demo_throw`,
  `demo_ringout`, `demo_strip`, `demo_big`, `debug_dump`. Use `--wait=240` or more after a
  throw so the roll has finished before the next call.
  `--then=demo_a+demo_b:second.png` saves one more image of the same run after those calls (a
  before and after of one match, which is random per run); it may be given several times.
  Match helpers (`--scene=res://scenes/match/match.tscn`, random decks, bot as player 2):
  `demo_step` (one local move as if clicked; at the aim it draws the slingshot and stops),
  `demo_banners`, `demo_merged_banner` (the bands in the middle; one moment merged into one band),
  `demo_choose_hero` (a heal asking for a hero: beams on the heroes it may take, the rest see-through),
  `demo_choose_core`, `demo_choose_card` (a core on the field, a card from the hand),
  `demo_ability_asks` (a hero's ability asks for a card: the gold line above the question names the hero and the ability),
  `demo_grow_setup` (or `demo_grow_edge_setup`), `demo_grow_companion` (optional: a companion stands in the ring too), `demo_grow`, `demo_grow_report` with `--wait=240` (a hero grows to WT 4 beside two others: they are knocked back, off the table from its edge; the report prints where everyone stands),
  `demo_jo1_table` (the Team Bucciarati table looks Marko picked: a Mirror stage under its glass, a Ladybug and an Arrow Core, a Virus Cloud, a pair of Zippers and a soft wall),
  `demo_aim_peek` (player 1 sees player 2's aim: the eye and the short arrow), `demo_battle,demo_kb_wheel` (the wheel for which way a loser flies), `demo_jo1_statuses` (five lasting effects under a panel: three chips and +2),
  `demo_crowded` after `demo_until_cards` (the HUD at its fullest: a hand of 10, three Assists a side, equipment, cores, tokens; fold the stage boxes with `--setting=display/stage_strip:false,display/stage_strip_other:false`), `demo_grave_zoom` (the graveyard open, its latest card big over it), `demo_status_arc` (five lasting effects on a hovered hero: the arc of icons over its closed ball; `EB_STATUS_BATTLE=1` in a battle, over the open ball's figure; `EB_STATUS_HOVER=0` not hovered, so no arc),
  `demo_assists` (two Assists in play on each side as figures at the ends of the start zones), then `demo_assist_play` (Evil Bochet sets a third down), `demo_assist_fire` (the first one acts: jump, flash, spark), `demo_assist_knock` (a ball rolls through it) or `demo_assist_gone` (Bochet crushes it with one finger), with `--wait=130`,
  `demo_battle,demo_ko_hold` with `--wait=200` (Bucciarati would be KO'd with Borrowed Time from the drafts in the hand: the announcement stops on the question; `EB_DEMO_KO=play` or `fall` answers 2.5 s later; `EB_DEMO_PICS` may name a folder with `large/JO1-017.png` and `thumbs/JO1-017.png`, since a draft has no picture),
  `demo_kick_setup`, `demo_kick_hold`, `demo_kick_go`, `demo_kick_report` with `--wait=70` (a ball thrown up the table is held, turned 25 degrees and let go; the report prints what the roll's result says),
  `demo_ability_fires` (Avan answers an Avan Style card with the real cards: the tag out of his panel, the question and the log line; add `demo_pause` for the log) and `demo_ability_fires_theirs` (the same on the other side),
  `demo_banner_shot` with `--banner=` start, preroll, roll, postroll, battle_phase, battle, win, win_team,
  damage, deck, ringout, ko, combo (the combo card over the screen), equip, assist (the other side's card in, then to its place), stage, triggered, tie, tie_again, merged,
  merged_many (one band per run), `demo_battle,demo_combo_three` (the combo window with three cards; then `demo_combo_three_played`), `demo_combo_list` (the pause menu with the combo list), `demo_drop` (the drop screen and the ping), `demo_boards` (both stage boxes with energy, the assist boxes), `demo_boards_states` (claimed, energy just in, face down), `demo_panel_hover` (the mouse on a hero panel), `demo_defeat` (the end screen, lost), `demo_end_moment` (the table moment before it), `demo_ring_out_damage` (the ring-out's 1 DMG or a card),
  `demo_pay_hp` (Legions of the Dark Army asks for 1 HP: `EB_PAY_HEROES` 1 to 3 heroes, `EB_PAY_PICKS=10` the picks as clicked, `EB_PAY_CONFIRM=1` sends them and prints what the heroes have; `--frames=330`),
  `demo_undone` after `demo_battle` (a card beside each hero of the battle, the first one undone: grey, stamped UNDONE), `demo_ghost_ball` (a ball that passes through the others this turn, beside a usual one; wait for the phase banner to go: `--frames=285`), `demo_chip_hover` after `demo_jo1_statuses` (the mouse on an effect chip under a hero panel, its box open),
  `demo_companion` (Coco Jumbo from the drafts played next to the activated hero; `EB_DEMO_MODEL` may name a .glb to stand on its token; then `demo_companion_ring`, `demo_companion_hide`, `demo_companion_wander`, `demo_companion_push` (a ball thrown into it, the roll only printed), `demo_companion_eat` / `demo_companion_eat_side` (Evil Bochet takes it; needs turn 1, which demo_companion sets), `demo_companion_last` after `demo_companion_hide` (the hidden hero is the only one left: the Start card says why it comes out)),
  `demo_dq1_wearer` (an Equipment handed to another hero asks who takes it), `demo_dq1_grave_pick` (cards picked from the graveyard come as buttons),
  `demo_autoplay` (bots play both sides; give it `--wait=3600` for about a minute),
  `debug_dump` (turn, phase, heroes, last log lines).

## Match

Main menu → Play → Local play, Online play or Practice (the sandbox). Local play
(`scenes/match/match_setup.gd`): each side picks a deck (saved decks from `decks/` in the
shared folder, or random), stages and cores; player 2 is a bot (Easy / Hard) or a second
player here. Under them the map (a picker with the three maps) and MATCH RULES (a panel with
every rule a match can change, `ui/match_rules.gd`; the game modes Standard / Fast / Chaos are
presets at its top, GDD 13); both are remembered per play mode (local, online). The Draft mode
opens `scenes/match/draft.tscn` (heroes, then packs) before the match, online too. The match
scene (`scenes/match/`) only draws the `GameState`, turns clicks into moves and runs the
physics for the Roll phase; the rules are in `rules/` (see `rules.md`). `bot/bot.gd` is the
bot. Online play opens the lobby (`scenes/net/`): host on port 7777 or join a Tailscale
address; it looks like Local play, with the other player's picks shown read-only. Protocol and
roles in `net.md`.

## Windows build

```
powershell -File game/tools/export_windows.ps1            # release
powershell -File game/tools/export_windows.ps1 -Debug     # with console wrapper
powershell -File game/tools/export_windows.ps1 -Publish   # also hand it out through Syncthing
```

Godot comes from `$env:GODOT` if set, else `godot_console` / `godot` on PATH.

`-Publish` copies the exe to `<shared folder>/game/<version>/EvilBoce.exe` (version =
`config/version` in `project.godot`) and rewrites `<shared folder>/game/Evil Boce.cmd`, which
starts that version with the shared folder it sits in (`-- --data=...`), so the other player
needs no settings. An existing version folder is kept unless `-Force`; raise the version
instead, because online play refuses a guest whose game version differs from the host's.
It keeps the new build and the one before it; older version folders under
`<shared folder>/game/` go to the Recycle Bin, so Syncthing removes them for everyone.

Output: `game/build/EvilBoce.exe` (one file, data stays in the shared folder). The script
copies `data/branding/evil-boce.ico` into `game/.branding/` for the exe icon; both
folders are git-ignored. Export templates 4.5.2 must be installed
(Editor → Manage Export Templates).

## fx report for the web app

After every Publish of cards, refresh the report the web app's Effect tab reads:

```
godot_console --headless --path game -s res://tools/fx_proposals.gd
```

It writes `data/fx-proposals.json` into the shared folder: per card, what the game reads from the
text, the sentences it does not understand, a proposed fx (the line from
`game/data/placeholders/card_fx.json` when there is one) and errors in an existing `fx`.
Cards whose fx Marko confirmed carry it in `cards.json`; the placeholder line is then ignored.
