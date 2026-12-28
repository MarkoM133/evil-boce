class_name MatchSettings
extends RefCounted
## Everything a game mode can change. A mode is a saved combination of these.

var map_size: int = 17
var stages_to_win: int = 3
var deck_size: int = 40
var start_hand: int = 5
var max_energy: int = 8
var core_slots: int = 3
## How cores work. CORES_WORN (GDD 7.4, the game so far): the players bring core cards, a hero wears up to
## `core_slots` of them and has their bonus while it does. CORES_SPENT (GDD 10a, 2026-12-25): the game lays its
## own eight cores, a hero carries up to `core_carry` and each is spent once, in place of a card (docs/rules.md).
## Spent is the rule since 2026-12-27 (Marko), worn an option; `new()` keeps the worn ones (old saves and replays).
var core_rules: String = CORES_WORN
## Cores one hero carries with CORES_SPENT; 0 plays without cores.
var core_carry: int = 2
## With CORES_SPENT: Bochet throws a special core onto the table every BOCHET_EVERY turns (docs/rules.md).
var core_bochet: bool = true
## With CORES_SPENT: each player keeps MINES_EACH hidden mines under the cores on the table (docs/rules.md).
var core_mines: bool = true
var equipment_limit: int = 3
var assist_limit: int = 3
## "physics" (the game, 2026-10-26: a real hit) or "grid" (hex by hex: the engine on its
## own, as in the scenario tests). `new()` keeps the grid; `standard()` plays physics.
var knockback: String = "grid"
## Fewest empty hexes between stage edges, and between a core and other cores or stages.
var stage_gap: int = 3
## Stage gap on maps up to `small_map_max` wide (six stages do not fit the middle third of
## a 17 x 17 map at gap 3).
var stage_gap_small: int = 1
var small_map_max: int = 17
var core_gap: int = 3
## Core gap on maps up to `small_map_max` wide.
var core_gap_small: int = 2
## Stages, then cores, placed by the players in turn; false places them automatically.
var manual_setup: bool = true
var timer_seconds: int = 0
## Turns a locked (tied) battle may repeat before both sides are knocked back.
var max_tie_turns: int = 2
## Added to every hero's (and evolution's) printed range. A lowered range never drops below
## `range_min`, unless the card's own range is already lower.
var range_delta: int = 0
var range_min: int = 2
## Wins that take the series (Best of 3 = 2); 1 is a single game. See MatchSeries.
var series_wins: int = 1
## Who starts (a series: the loser of the last game); -1 draws lots.
var first_initiative: int = -1
## The game mode these settings came from ("standard", "fast", "chaos") or "custom".
var mode: String = "standard"
## How a stage is claimed. CLAIM_STAY (GDD 6): Stay on it twice in a row, two heroes on it
## without a battle, or win the battle fought on it. CLAIM_ENERGY (Marko 2026-11-02): in the
## End phase the energy left goes into the stage under your hero; `stage_goal` energy in one
## stage claims it. See docs/rules.md. `new()` keeps Stay (the scenario tests); Standard and
## every mode play Energy (Marko 2026-11-02: the default).
var stage_claim: String = CLAIM_STAY
## Energy that claims a stage with CLAIM_ENERGY.
var stage_goal: int = 14
## How the match is won. WIN_CLASSIC (GDD 10, the game until 2026-12-28): `stages_to_win` stages, or every hero of
## the other side knocked out. WIN_POINTS (Marko 2026-12-28): the first side to `points_to_win`; a stage is worth
## POINTS_STAGE, a KO POINTS_KO and a ring-out POINTS_RING_OUT, always to the other side of the hero's player, and a
## knocked-out hero comes back (docs/rules.md, "Points"). `new()` keeps the classic win (old saves and replays, the
## scenario tests); Standard plays for points.
var win_rule: String = WIN_CLASSIC
var points_to_win: int = 9
## Points: cards from the hand that buy off a ring-out's point (with fewer in the hand it cannot be bought off;
## 0: never).
var ring_out_cards: int = 3

const CORES_WORN: String = "worn"
const CORES_SPENT: String = "spent"
## With CORES_SPENT: what one core of each kind gives when it is spent.
const CORE_KINDS: Array[String] = ["pwr", "dmg", "kb", "en"]
const CORE_GIVES: Dictionary[String, int] = {"pwr": 3000, "dmg": 3, "kb": 3, "en": 2}
## With CORES_SPENT: rows in front of each start zone the game leaves empty, and the fewest empty hexes between
## a core and a stage (the stages' own gap of 3 leaves no room for eight cores).
## Mines: 2 DMG to whoever takes the core; the ball stops; the ball bounces back; the core vanishes and comes up
## elsewhere, taken by nobody. The large ones: 2 DMG to every ball near the core; every ball near it flies away.
const MINE_KINDS: Array[String] = ["spikes", "glue", "spring", "gulp", "bomb", "blast"]
const BIG_MINES: Array[String] = ["bomb", "blast"]
## Mines a player keeps on the table; they differ in kind, and one of them at most is a large one.
const MINES_EACH: int = 2
const MINE_DAMAGE: int = 2
## A large mine reaches the balls within MINE_REACH hexes of the core; the blast throws them MINE_PUSH hexes.
const MINE_REACH: int = 2
const MINE_PUSH: int = 3
## On turn 3, 6, 9 ... every player plants mines again until it has MINES_EACH, all at the same time (Marko 2026-12-25).
const MINES_EVERY: int = 3
## Bochet's cores: another throw, a giant ball for one throw, a shockwave, Bochet's hand.
const BOCHET_KINDS: Array[String] = ["again", "giant", "wave", "hand"]
## One flies out as turn 3, 6, 9 ... begins and lies locked until the next turn begins.
const BOCHET_EVERY: int = 3
## It lands within this many hexes of the middle of the table (farther only when nothing there is free).
const BOCHET_SPREAD: int = 3
## The shockwave: every other ball within WAVE_REACH hexes flies WAVE_PUSH hexes away. The hand: up to HAND_REACH.
const WAVE_REACH: int = 2
const WAVE_PUSH: int = 3
const HAND_REACH: int = 3
const CORE_FREE_ROWS: int = 4
const CORE_STAGE_GAP: int = 2
## The small maps hold the eight cores only closer together (Marko 2026-12-25): one empty hex from a stage, and
## three empty rows in front of a start zone up to 17 x 17, two up to 15 x 15.
const CORE_STAGE_GAP_SMALL: int = 1
const CORE_FREE_ROWS_17: int = 3
const CORE_FREE_ROWS_15: int = 2

const WIN_CLASSIC: String = "classic"
const WIN_POINTS: String = "points"
const POINTS_STAGE: int = 3
const POINTS_KO: int = 2
const POINTS_RING_OUT: int = 1

const CLAIM_STAY: String = "stay"
const CLAIM_ENERGY: String = "energy"
## The shared ring (Marko 2026-11-10; Standard's rule since that day, until they have
## played it and say otherwise): energy claims with one ring of `stage_goal` places per stage for
## both sides. Energy fills the empty places first; once none is left, each
## energy turns one of the other side's places into yours. The whole ring claims the stage.
const CLAIM_RING: String = "ring"


## True when cores are spent, not worn (CORES_SPENT).
func spent_cores() -> bool:
	return core_rules == CORES_SPENT


## True when the players mine the cores (spent cores, the switch on, cores in the match).
func mines_on() -> bool:
	return spent_cores() and core_mines and core_cap() > 0


## Cores one hero holds: the slots it wears them in, or how many it carries to spend. 0: a match without cores.
func core_cap() -> int:
	return core_carry if spent_cores() else core_slots


## True when the match is played for points (WIN_POINTS).
func points() -> bool:
	return win_rule == WIN_POINTS


## True with the energy variant of stage claims.
func energy_claims() -> bool:
	return stage_claim == CLAIM_ENERGY or stage_claim == CLAIM_RING


## True with the shared ring (CLAIM_RING), a kind of energy claim.
func shared_ring() -> bool:
	return stage_claim == CLAIM_RING


## The Standard mode (GDD 13). `new()` keeps the cards as printed, which the scenario tests use.
## The cards carry the lower hero ranges since 2026-10-26 (cards v11), so Standard plays them as
## printed.
static func standard() -> MatchSettings:
	var s := MatchSettings.new()
	s.map_size = 23
	s.knockback = "physics"
	# The shared ring is the rule since 2026-11-10 (Marko); separate energy and Stay are options.
	s.stage_claim = CLAIM_RING
	# Spent cores are the rule since 2026-12-27 (Marko); the worn ones of the decks are an option.
	s.core_rules = CORES_SPENT
	# Points are the rule since 2026-12-28 (Marko); the classic win is an option.
	s.win_rule = WIN_POINTS
	return s


## The game modes (GDD 13) as presets of these settings; "custom" is any other mix. The mode
## name travels with the settings (lobby, record) and the map is not part of it: a preset
## brings its map, changing the map afterwards keeps the name.
const MODES: Array[String] = ["standard", "fast", "chaos", "bo3", "draft", "custom"]
## Modes shown but not offered for now (Marko 2026-11-11): Standard is the one being made; the others come back one
## by one (docs/private/backlog.md).
const LOCKED_MODES: Array[String] = ["fast", "chaos", "bo3", "draft"]
const LOCKED_LINE: String = "Not yet: this mode comes back later. Standard is the one being made now."
const MODE_LINES: Dictionary[String, String] = {
	"standard": "A 23 × 23 map, first to 9 points: a stage 3, a KO 2, a ring-out 1. No timer.",
	"fast": "30 seconds a move, 20 cards, two stages to win, a 17 × 17 map.",
	"chaos": "Random heroes and decks, random stages and cores dropped on a random map.",
	"bo3": "Best of 3: first to two wins. The loser starts the next game; stages are picked again.",
	"draft": "Draft: heroes in turn, then four packs of cards picked one by one; decks of 20.",
	"custom": "Your own mix of rules.",
}
## Map size 0 stands for "drawn when the match starts" (resolve_map).
const MAP_RANDOM: int = 0


static func preset(name: String) -> MatchSettings:
	var s: MatchSettings = standard()
	match name:
		"fast":
			s.timer_seconds = 30
			s.deck_size = 20
			s.stages_to_win = 2
			s.map_size = 17
		"chaos":
			s.manual_setup = false
			s.map_size = MAP_RANDOM
		"bo3":
			s.series_wins = 2
		"draft":
			s.deck_size = 20
	s.mode = name if MODES.has(name) else "custom"
	return s


## The preset these settings match (the map and the name aside), else "custom".
func mode_of() -> String:
	var mine: Dictionary = to_dict()
	for name: String in ["standard", "fast", "chaos", "bo3", "draft"]:
		var p: Dictionary = preset(name).to_dict()
		var same: bool = true
		for k: Variant in mine:
			if k != "map_size" and k != "mode" and k != "first_initiative" and mine[k] != p.get(k):
				same = false
				break
		if same:
			return name
	return "custom"


## A random map picked for MAP_RANDOM, out of `sizes`; done once, just before the match.
func resolve_map(rng: RandomNumberGenerator, sizes: Array[int]) -> void:
	if map_size == MAP_RANDOM and not sizes.is_empty():
		map_size = sizes[rng.randi_range(0, sizes.size() - 1)]


## A hero card's range after `range_delta`.
func adjust_rng(printed: int) -> int:
	if range_delta >= 0:
		return printed + range_delta
	return maxi(printed + range_delta, mini(printed, range_min))


## Stage gap for this map size.
func effective_stage_gap() -> int:
	return stage_gap_small if map_size <= small_map_max else stage_gap


## Core gap for this map size.
## Spent cores: rows in front of each start zone the game lays no core in, and the empty hexes it keeps from a stage.
func core_free_rows() -> int:
	if map_size <= 15:
		return CORE_FREE_ROWS_15
	return CORE_FREE_ROWS_17 if map_size <= 17 else CORE_FREE_ROWS


func core_stage_gap() -> int:
	return CORE_STAGE_GAP_SMALL if map_size <= 17 else CORE_STAGE_GAP


func effective_core_gap() -> int:
	return core_gap_small if map_size <= small_map_max else core_gap


func to_dict() -> Dictionary:
	return {
		"map_size": map_size,
		"stages_to_win": stages_to_win,
		"deck_size": deck_size,
		"start_hand": start_hand,
		"max_energy": max_energy,
		"core_slots": core_slots,
		"core_rules": core_rules,
		"core_carry": core_carry,
		"core_bochet": core_bochet,
		"core_mines": core_mines,
		"equipment_limit": equipment_limit,
		"assist_limit": assist_limit,
		"knockback": knockback,
		"stage_gap": stage_gap,
		"stage_gap_small": stage_gap_small,
		"small_map_max": small_map_max,
		"core_gap": core_gap,
		"core_gap_small": core_gap_small,
		"manual_setup": manual_setup,
		"timer_seconds": timer_seconds,
		"max_tie_turns": max_tie_turns,
		"range_delta": range_delta,
		"range_min": range_min,
		"series_wins": series_wins,
		"first_initiative": first_initiative,
		"mode": mode,
		"stage_claim": stage_claim,
		"stage_goal": stage_goal,
		"win_rule": win_rule,
		"points_to_win": points_to_win,
		"ring_out_cards": ring_out_cards,
	}


static func from_dict(d: Dictionary) -> MatchSettings:
	var s := MatchSettings.new()
	s.map_size = JsonUtil.as_int(d.get("map_size", s.map_size), s.map_size)
	s.stages_to_win = JsonUtil.as_int(d.get("stages_to_win", s.stages_to_win), s.stages_to_win)
	s.deck_size = JsonUtil.as_int(d.get("deck_size", s.deck_size), s.deck_size)
	s.start_hand = JsonUtil.as_int(d.get("start_hand", s.start_hand), s.start_hand)
	s.max_energy = JsonUtil.as_int(d.get("max_energy", s.max_energy), s.max_energy)
	s.core_slots = JsonUtil.as_int(d.get("core_slots", s.core_slots), s.core_slots)
	s.core_rules = str(d.get("core_rules", s.core_rules))
	s.core_carry = JsonUtil.as_int(d.get("core_carry", s.core_carry), s.core_carry)
	s.core_bochet = JsonUtil.as_bool(d.get("core_bochet", s.core_bochet), s.core_bochet)
	s.core_mines = JsonUtil.as_bool(d.get("core_mines", s.core_mines), s.core_mines)
	s.equipment_limit = JsonUtil.as_int(d.get("equipment_limit", s.equipment_limit), s.equipment_limit)
	s.assist_limit = JsonUtil.as_int(d.get("assist_limit", s.assist_limit), s.assist_limit)
	s.knockback = str(d.get("knockback", s.knockback))
	s.stage_gap = JsonUtil.as_int(d.get("stage_gap", s.stage_gap), s.stage_gap)
	s.stage_gap_small = JsonUtil.as_int(d.get("stage_gap_small", s.stage_gap_small), s.stage_gap_small)
	s.small_map_max = JsonUtil.as_int(d.get("small_map_max", s.small_map_max), s.small_map_max)
	s.core_gap = JsonUtil.as_int(d.get("core_gap", s.core_gap), s.core_gap)
	s.core_gap_small = JsonUtil.as_int(d.get("core_gap_small", s.core_gap_small), s.core_gap_small)
	s.manual_setup = JsonUtil.as_bool(d.get("manual_setup", s.manual_setup), s.manual_setup)
	s.timer_seconds = JsonUtil.as_int(d.get("timer_seconds", s.timer_seconds), s.timer_seconds)
	s.max_tie_turns = JsonUtil.as_int(d.get("max_tie_turns", s.max_tie_turns), s.max_tie_turns)
	s.range_delta = JsonUtil.as_int(d.get("range_delta", s.range_delta), s.range_delta)
	s.range_min = JsonUtil.as_int(d.get("range_min", s.range_min), s.range_min)
	s.series_wins = JsonUtil.as_int(d.get("series_wins", s.series_wins), s.series_wins)
	s.first_initiative = JsonUtil.as_int(d.get("first_initiative", s.first_initiative), s.first_initiative)
	s.mode = str(d.get("mode", s.mode))
	s.stage_claim = str(d.get("stage_claim", s.stage_claim))
	s.stage_goal = JsonUtil.as_int(d.get("stage_goal", s.stage_goal), s.stage_goal)
	s.win_rule = str(d.get("win_rule", s.win_rule))
	s.points_to_win = JsonUtil.as_int(d.get("points_to_win", s.points_to_win), s.points_to_win)
	s.ring_out_cards = JsonUtil.as_int(d.get("ring_out_cards", s.ring_out_cards), s.ring_out_cards)
	return s
