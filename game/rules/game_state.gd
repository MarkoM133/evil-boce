class_name GameState
extends RefCounted
## The whole match as data: players, heroes, tokens, whose turn it is and what the engine is
## waiting for. Serialises to JSON (save/load, replay, network, scenario tests). No rules
## live here; RulesEngine changes it.

const PHASE_SETUP_STAGES: String = "setup_stages"
const PHASE_SETUP_CORES: String = "setup_cores"
## Spent cores with mines: the players plant their first mines in turn, after the cores lie.
const PHASE_SETUP_MINES: String = "setup_mines"
const PHASE_MULLIGAN: String = "mulligan"
## Start: draw, energy, then each player picks the hero to activate and Roll or Stay.
const PHASE_START: String = "start"
const PHASE_PREROLL: String = "preroll"
const PHASE_ROLL: String = "roll"
const PHASE_POSTROLL: String = "postroll"
const PHASE_BATTLE: String = "battle"
const PHASE_END: String = "end"
const PHASE_OVER: String = "over"

var settings: MatchSettings = MatchSettings.new()
var turn: int = 0
var phase: String = PHASE_SETUP_STAGES
## Slot that acts first this turn.
var initiative: int = 0
var players: Array[PlayerState] = []
var heroes: Array[HeroState] = []
var cores: Array[CoreState] = []
var stages: Array[StageState] = []
var walls: Array[WallState] = []
## Companions on the map (GDD 10, 2026-11-21), at most one per player.
var companions: Array[CompanionState] = []
var rng_seed: int = 0
var rng_state: int = 0

# --- this turn ---------------------------------------------------------------
## Slot -> activated hero id ("" = none).
var active: Dictionary[int, String] = {}
## Slot -> true for Roll, false for Stay.
var choices: Dictionary[int, bool] = {}
## Slot -> {"dir": [x, z], "power": p}.
var aims: Dictionary[int, Dictionary] = {}
## True while the engine waits for the sim to deliver the RollOutcome; `rolled` once it came.
var awaiting_roll: bool = false
var rolled: bool = false
## Whose turn it is in the current card round, and who has passed in a row.
var to_act: int = 0
var passed: PackedInt32Array = PackedInt32Array()
var round_over: bool = false
## Battles of this turn, in order: {"heroes": [...], "resolved": bool, "winner_team": int, "tie": bool}.
var battles: Array[Dictionary] = []
var battle_index: int = -1
## Decisions the engine waits for: {"type": ..., "player": slot, ...}.
var pending: Array[Dictionary] = []
## Slots that may only Pass until the end of the turn.
var only_pass: PackedInt32Array = PackedInt32Array()
## Of those, the ones whose hero fell in a battle: slot -> that battle's index (RulesEngine.pass_only).
var only_pass_battle: Dictionary[int, int] = {}
## Hero ids the sim has to throw next (all rollers at first, one hero after ROLL_AGAIN).
var pending_rolls: PackedStringArray = PackedStringArray()
## Where every hero stood as the Roll phase began (REVERSE_ROLL puts one back there):
## hero id -> {"zone", "hex"}.
var roll_snapshot: Dictionary[String, Dictionary] = {}
## The "Roll Phase:" offers after this roll went out already (once per stop).
var roll_offered: bool = false
## Where every hero stood as the Battle phase began ({"zone", "hex"} by hero id), for "return your Hero to where
## they were at the start of the Battle Phase".
var battle_snapshot: Dictionary = {}
## Every card played this turn, in order: {"player", "card", "hero" ("" for an Assist), "phase"}. Conditions and
## triggers count them ("your Opponent played a {Fire} card this turn", "your third {Mage} card in a turn").
var turn_plays: Array[Dictionary] = []
## A ball that is no hero, about to be thrown from a hero's space by a card (RulesEngine.roll_extra_ball): {"id":
## the ball's id in the roll, "player", "hero": where it starts, "wt", "card"}. Empty when there is none. It hits
## heroes like any ball, takes no cores, and is gone when it stops.
var extra_ball: Dictionary = {}
## Knockbacks waiting for the physics (knockback "physics"), [{hero,
## dir, steps}]: the engine stops until apply_knockback brings the sim's outcome (GDD 10).
var pending_knockbacks: Array[Dictionary] = []
## "hero|card|index" of once-per-turn abilities already used this turn.
var abilities_used: PackedStringArray = PackedStringArray()
## Effects waiting for a battle win: {"player", "hero", "fx", "ctx"}.
var deferred: Array[Dictionary] = []
## Things that last until the end of the turn: {"kind": "cost"|"no_claim"|"dmg_taken", ...}.
var turn_mods: Array[Dictionary] = []
## Special cores made so far (their ids: "special:1", ...).
var specials_made: int = 0
## With spent cores (MatchSettings.CORES_SPENT): the game has laid its cores, once, after the stages.
var cores_laid: bool = false
## Bochet's cores made so far (their ids: "bochet:1", ...) and the kind of the last one: never the same twice running.
var bochet_made: int = 0
var bochet_last: String = ""
## Mines under the cores on the table: {"id": "mine:<n>", "owner": slot, "kind": MatchSettings.MINE_KINDS, "core": core
## id, "shown": bool, "seen_by"?: [seats that looked]}. A mine goes where its core goes. Hidden from the other seats (NetProtocol.redact).
var mines: Array[Dictionary] = []
var mines_made: int = 0
## Hidden things on the map (DQ4): {"id": "hidden:<n>", "kind": "blade" / "bloom", "owner": slot, "hero": who put it there,
## "card": card id, "hex": [q, r], "dmg"?: what a blade costs}. The other seats learn that one lies there, not where nor
## by which hero's reach (NetProtocol.redact); neither a core nor a mine, and nothing about the hex says it is taken.
var hidden: Array[Dictionary] = []
var hidden_made: int = 0
## Where every hero was as this turn began: hero id -> {"zone", "hex"} (Rewind, GDD 10, JO1).
var turn_snapshot: Dictionary[String, Dictionary] = {}
## Players who played "you see where your Opponent's Heroes aim" this turn (GDD 10, JO1); RulesEngine.sees_aims says
## who really does (two opposing ones cancel).
var aim_peek: PackedInt32Array = PackedInt32Array()
## Zipper pairs on the map: {"player": slot, "hero": who placed them, "a": hex, "b": hex} (GDD 10, JO1).
var zippers: Array[Dictionary] = []
## Virus Clouds on the map: {"player": slot, "hero": who placed it, "hex": centre, "until": last turn} (GDD 10, JO1).
var clouds: Array[Dictionary] = []
## Stage reveal bonuses: {"stage", "hero", "stat", "amount"}; they count while the hero stays
## on that stage and it is not claimed, and go away once it leaves.
var stage_buffs: Array[Dictionary] = []
## Every KO of the match: {"turn", "hero", "team": the team whose doing it was, -1 when nobody's, "tags": what the
## hero carried as it fell} ("if you KO'd an Opponent's Hero last turn", DQ2; "if one of your {X} Heroes was KO'd
## during this match").
var kos: Array[Dictionary] = []
## Heroes that won a battle this turn or last turn: {"turn", "hero"} ("if one of your {X} Heroes won a Battle last turn").
var wins: Array[Dictionary] = []
## What happened and the cards in play may still answer ("Whenever …"), oldest first, each {"when": DISCARDED | DEALT |
## HURT, "phase", "done": the lines that answered already} and for a hit {"by", "to", "team": whose doing it was, -1
## nobody's}, for a discard {"player", "card"}. HIT_BACK {"by", "to", "amount", "card"}: DMG `to` gives back to `by`.
## Empty whenever nothing is being resolved.
var triggers: Array[Dictionary] = []
## The team whose doing each hero's last ring-out was, by hero id (a ball of theirs or a knockback pushed it out);
## no entry when it was nobody's. The DMG a ring-out costs, and a KO by it, are that team's.
var ring_out_by: Dictionary = {}
## Points (MatchSettings.WIN_POINTS): every point scored, in the order they came: {"turn", "team": who got them,
## "amount", "by": "stage" | "ko" | "ring_out", "hero" or "stage": what they were scored for}.
var points: Array[Dictionary] = []
## Counts kept on cards in play, by "slot|card id" (TALLY, DQ2: so many lost battles); gone with the card.
var counters: Dictionary = {}
## Things that outlive the turn (DQ2): {"kind": "cost", "player", "amount" or "set", "args", "turn": the only turn it
## counts in (-1: until used)} and {"kind": "battle_prize", "amount", "args"} (the winner of the next battle). On a hero:
## {"kind": "sleep", "hero", "card", "what": "draw" | "heal", "amount", "not_in_start"} and {"kind": "mark", "hero", "by": slot,
## "card", "pwr", "dmg", "until": its last turn}.
var lasting: Array[Dictionary] = []
## This turn's End phase already put the energy into the stages.
var energy_banked: bool = false
## Slot placing the next stage or core during setup.
var setup_turn: int = 0

var winner: int = -1
## "ko", "stages", "points", "surrender", "draw" ("deckout" only in replays from before 2026-11-02).
var result: String = ""
var log: Array[Dictionary] = []

var _map: HexMap


# --- lookups ------------------------------------------------------------------

func map() -> HexMap:
	if _map == null or _map.size != settings.map_size:
		_map = HexMap.new(settings.map_size)
	return _map


func player(slot: int) -> PlayerState:
	return players[slot] if slot >= 0 and slot < players.size() else null


func hero(id: String) -> HeroState:
	for h: HeroState in heroes:
		if h.id == id:
			return h
	return null


func core(id: String) -> CoreState:
	for c: CoreState in cores:
		if c.id == id:
			return c
	return null


func stage(id: String) -> StageState:
	for s: StageState in stages:
		if s.id == id:
			return s
	return null


func heroes_of(slot: int) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for h: HeroState in heroes:
		if h.owner == slot:
			out.append(h)
	return out


func team_of(slot: int) -> int:
	var p: PlayerState = player(slot)
	return p.team if p != null else slot


## Points `team` has scored (MatchSettings.WIN_POINTS).
func points_of(team: int) -> int:
	var total: int = 0
	for x: Dictionary in points:
		if JsonUtil.as_int(x.get("team", -1), -1) == team:
			total += JsonUtil.as_int(x.get("amount", 0))
	return total


func same_team(a: HeroState, b: HeroState) -> bool:
	return team_of(a.owner) == team_of(b.owner)


func footprint(h: HeroState) -> Array[Vector2i]:
	return Hex.spiral(h.hex, 1 if h.big else 0)


## Hero on the map whose footprint covers `a`.
func hero_at(a: Vector2i, except: HeroState = null) -> HeroState:
	for h: HeroState in heroes:
		if h == except or not h.is_on_map():
			continue
		if Hex.distance(a, h.hex) <= (1 if h.big else 0):
			return h
	return null


func stage_at(a: Vector2i) -> StageState:
	for s: StageState in stages:
		if s.covers(a):
			return s
	return null


func wall_at(a: Vector2i) -> bool:
	for w: WallState in walls:
		if w.covers(a):
			return true
	return false


func companion(id: String) -> CompanionState:
	for c: CompanionState in companions:
		if c.id == id:
			return c
	return null


func companion_of(slot: int) -> CompanionState:
	for c: CompanionState in companions:
		if c.owner == slot:
			return c
	return null


func companion_at(a: Vector2i) -> CompanionState:
	for c: CompanionState in companions:
		if c.hex == a:
			return c
	return null


## The companion a hero hides in, or null.
func shelter_of(hero_id: String) -> CompanionState:
	for c: CompanionState in companions:
		if not hero_id.is_empty() and c.inside == hero_id:
			return c
	return null


func core_at(a: Vector2i) -> CoreState:
	for c: CoreState in cores:
		if c.place == CoreState.ON_FIELD and c.hex == a:
			return c
	return null


## A hero of that size could rest centred on `a`: on the map, no wall, other hero or companion there.
func is_free(a: Vector2i, big: bool, except: HeroState = null) -> bool:
	for cell: Vector2i in Hex.spiral(a, 1 if big else 0):
		if not map().contains(cell) or wall_at(cell) or hero_at(cell, except) != null or companion_at(cell) != null:
			return false
	return true


## Row of the hex in the N x N offset layout: 0 is the far edge (team 1), N-1 the near (team 0).
func row_of(a: Vector2i) -> int:
	return Hex.axial_to_offset(a).y


## Half of the map in front of a team's strip; the middle row of an odd map is nobody's.
func in_half_of_team(a: Vector2i, team: int) -> bool:
	var n: int = settings.map_size
	var row: int = row_of(a)
	var mid: float = (n - 1) * 0.5
	return float(row) > mid if team == 0 else float(row) < mid


@warning_ignore("integer_division")
func in_middle_third(a: Vector2i) -> bool:
	var n: int = settings.map_size
	var row: int = row_of(a)
	return row >= n / 3 and row < n - n / 3


## Heroes whose centre is on this stage.
func heroes_on_stage(s: StageState) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for h: HeroState in heroes:
		if h.is_on_map() and s.covers(h.hex):
			out.append(h)
	return out


func slots() -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: PlayerState in players:
		out.append(p.slot)
	return out


func active_hero(slot: int) -> HeroState:
	return hero(str(active.get(slot, "")))


static func _int_keys(d: Dictionary[int, int]) -> Dictionary:
	var out: Dictionary = {}
	for k: int in d:
		out[str(k)] = d[k]
	return out


func is_over() -> bool:
	return phase == PHASE_OVER


func event(type: String, fields: Dictionary = {}) -> void:
	var e: Dictionary = {"turn": turn, "phase": phase, "type": type}
	for k: Variant in fields:
		e[k] = fields[k]
	log.append(e)


## Deterministic random integer in [0, n), advancing the stored RNG state.
func random_int(n: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	rng.state = rng_state
	var v: int = rng.randi_range(0, n - 1) if n > 1 else 0
	rng_state = rng.state
	return v


func reset_turn_data() -> void:
	active.clear()
	choices.clear()
	aims.clear()
	awaiting_roll = false
	rolled = false
	passed = PackedInt32Array()
	round_over = false
	battles.clear()
	battle_index = -1
	pending.clear()
	only_pass = PackedInt32Array()
	only_pass_battle.clear()
	pending_rolls = PackedStringArray()
	extra_ball.clear()
	roll_snapshot.clear()
	roll_offered = false
	pending_knockbacks.clear()
	triggers.clear()
	abilities_used = PackedStringArray()
	deferred.clear()
	turn_mods.clear()
	aim_peek = PackedInt32Array()
	turn_plays.clear()
	energy_banked = false


# --- serialisation ----------------------------------------------------------------

func to_dict() -> Dictionary:
	var ps: Dictionary = {}
	for p: PlayerState in players:
		ps["p%d" % p.slot] = p.to_dict()
	var hs: Dictionary = {}
	# The heroes' order (each player's as in the deck) is part of the state: it says where a hero waits on its
	# start strip and which battle comes first. A dictionary does not keep it through JSON (code review
	# 2026-11-13: a guest and a match carried on had the heroes by id, the host as dealt).
	var order: Array = []
	for h: HeroState in heroes:
		hs[h.id] = h.to_dict()
		order.append(h.id)
	var cs: Dictionary = {}
	for c: CoreState in cores:
		cs[c.id] = c.to_dict()
	var ss: Dictionary = {}
	for s: StageState in stages:
		ss[s.id] = s.to_dict()
	var ws: Array = []
	for w: WallState in walls:
		ws.append(w.to_dict())
	var act: Dictionary = {}
	for k: int in active:
		act[str(k)] = active[k]
	var ch: Dictionary = {}
	for k: int in choices:
		ch[str(k)] = choices[k]
	var am: Dictionary = {}
	for k: int in aims:
		am[str(k)] = aims[k]
	var comps: Array = []
	for c: CompanionState in companions:
		comps.append(c.to_dict())
	return {
		"settings": settings.to_dict(),
		"turn": turn,
		"phase": phase,
		"initiative": initiative,
		"players": ps,
		"heroes": hs,
		"hero_order": order,
		"cores": cs,
		"stages": ss,
		"walls": ws,
		"companions": comps,
		"rng_seed": rng_seed,
		# Words, not a number: JSON reads numbers as floats, which do not hold 64 bits.
		"rng_state": str(rng_state),
		"active": act,
		"choices": ch,
		"aims": am,
		"awaiting_roll": awaiting_roll,
		"rolled": rolled,
		"to_act": to_act,
		"passed": Array(passed),
		"round_over": round_over,
		"battles": battles.duplicate(true),
		"battle_index": battle_index,
		"pending": pending.duplicate(true),
		"only_pass": Array(only_pass),
		"only_pass_battle": _int_keys(only_pass_battle),
		"pending_rolls": Array(pending_rolls),
		"roll_snapshot": roll_snapshot.duplicate(true),
		"roll_offered": roll_offered,
		"extra_ball": extra_ball.duplicate(true),
		"turn_plays": turn_plays.duplicate(true),
		"battle_snapshot": battle_snapshot.duplicate(true),
		"pending_knockbacks": pending_knockbacks.duplicate(true),
		"abilities_used": Array(abilities_used),
		"deferred": deferred.duplicate(true),
		"turn_mods": turn_mods.duplicate(true),
		"specials_made": specials_made,
		"cores_laid": cores_laid,
		"bochet_made": bochet_made,
		"bochet_last": bochet_last,
		"mines": mines.duplicate(true),
		"mines_made": mines_made,
		"hidden": hidden.duplicate(true),
		"hidden_made": hidden_made,
		"turn_snapshot": turn_snapshot.duplicate(true),
		"clouds": clouds.duplicate(true),
		"zippers": zippers.duplicate(true),
		"aim_peek": Array(aim_peek),
		"stage_buffs": stage_buffs.duplicate(true),
		"kos": kos.duplicate(true),
		"wins": wins.duplicate(true),
		"triggers": triggers.duplicate(true),
		"ring_out_by": ring_out_by.duplicate(true),
		"points": points.duplicate(true),
		"counters": counters.duplicate(true),
		"lasting": lasting.duplicate(true),
		"energy_banked": energy_banked,
		"setup_turn": setup_turn,
		"winner": winner,
		"result": result,
		"log": log.duplicate(true),
	}


static func from_dict(d: Dictionary) -> GameState:
	var s := GameState.new()
	s.settings = MatchSettings.from_dict(JsonUtil.as_dict(d.get("settings", {})))
	s.turn = JsonUtil.as_int(d.get("turn", 0))
	s.phase = str(d.get("phase", PHASE_SETUP_STAGES))
	# Saves from before 2026-10-26 had Draw and Select phases: they resume at Start, picking
	# heroes again (their choices came later then).
	var old_phases: bool = s.phase == "draw" or s.phase == "select"
	if old_phases:
		s.phase = PHASE_START
	s.initiative = JsonUtil.as_int(d.get("initiative", 0))
	var ps: Dictionary = JsonUtil.as_dict(d.get("players", {}))
	for k: Variant in ps:
		s.players.append(PlayerState.from_dict(JsonUtil.as_dict(ps[k])))
	s.players.sort_custom(func(a: PlayerState, b: PlayerState) -> bool: return a.slot < b.slot)
	var hs: Dictionary = JsonUtil.as_dict(d.get("heroes", {}))
	# In the order the state was written with ("hero_order"); a state from before that, and any hero the list
	# does not name, by id as they come.
	var seen: Dictionary[String, bool] = {}
	for id: String in JsonUtil.as_strings(d.get("hero_order", [])):
		if hs.has(id) and not seen.has(id):
			seen[id] = true
			s.heroes.append(HeroState.from_dict(JsonUtil.as_dict(hs[id])))
	for k: Variant in hs:
		if not seen.has(str(k)):
			s.heroes.append(HeroState.from_dict(JsonUtil.as_dict(hs[k])))
	var cs: Dictionary = JsonUtil.as_dict(d.get("cores", {}))
	for k: Variant in cs:
		s.cores.append(CoreState.from_dict(JsonUtil.as_dict(cs[k])))
	var ss: Dictionary = JsonUtil.as_dict(d.get("stages", {}))
	for k: Variant in ss:
		s.stages.append(StageState.from_dict(JsonUtil.as_dict(ss[k])))
	for w: Variant in JsonUtil.as_array(d.get("walls", [])):
		s.walls.append(WallState.from_dict(JsonUtil.as_dict(w)))
	for c: Variant in JsonUtil.as_array(d.get("companions", [])):
		s.companions.append(CompanionState.from_dict(JsonUtil.as_dict(c)))
	s.rng_seed = JsonUtil.as_int(d.get("rng_seed", 0))
	s.rng_state = JsonUtil.as_int(d.get("rng_state", 0))
	var act: Dictionary = JsonUtil.as_dict(d.get("active", {})) if not old_phases else {}
	for k: Variant in act:
		s.active[str(k).to_int()] = str(act[k])
	var ch: Dictionary = JsonUtil.as_dict(d.get("choices", {}))
	for k: Variant in ch:
		s.choices[str(k).to_int()] = JsonUtil.as_bool(ch[k])
	var am: Dictionary = JsonUtil.as_dict(d.get("aims", {}))
	for k: Variant in am:
		s.aims[str(k).to_int()] = JsonUtil.as_dict(am[k])
	s.awaiting_roll = JsonUtil.as_bool(d.get("awaiting_roll", false))
	s.rolled = JsonUtil.as_bool(d.get("rolled", false))
	s.to_act = JsonUtil.as_int(d.get("to_act", 0))
	for v: Variant in JsonUtil.as_array(d.get("passed", [])):
		s.passed.append(JsonUtil.as_int(v))
	s.round_over = JsonUtil.as_bool(d.get("round_over", false))
	for b: Variant in JsonUtil.as_array(d.get("battles", [])):
		s.battles.append(JsonUtil.as_dict(b))
	s.battle_index = JsonUtil.as_int(d.get("battle_index", -1), -1)
	for p: Variant in JsonUtil.as_array(d.get("pending", [])):
		s.pending.append(JsonUtil.as_dict(p))
	for v: Variant in JsonUtil.as_array(d.get("only_pass", [])):
		s.only_pass.append(JsonUtil.as_int(v))
	var fell: Dictionary = JsonUtil.as_dict(d.get("only_pass_battle", {}))
	for k: Variant in fell:
		s.only_pass_battle[str(k).to_int()] = JsonUtil.as_int(fell[k], -1)
	s.pending_rolls = JsonUtil.as_strings(d.get("pending_rolls", []))
	var snap: Dictionary = JsonUtil.as_dict(d.get("roll_snapshot", {}))
	for k: Variant in snap:
		s.roll_snapshot[str(k)] = JsonUtil.as_dict(snap[k])
	s.roll_offered = JsonUtil.as_bool(d.get("roll_offered", false))
	s.extra_ball = JsonUtil.as_dict(d.get("extra_ball", {})).duplicate(true)
	s.battle_snapshot = JsonUtil.as_dict(d.get("battle_snapshot", {})).duplicate(true)
	for x: Variant in JsonUtil.as_array(d.get("turn_plays", [])):
		s.turn_plays.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("pending_knockbacks", [])):
		s.pending_knockbacks.append(JsonUtil.as_dict(x))
	s.abilities_used = JsonUtil.as_strings(d.get("abilities_used", []))
	for x: Variant in JsonUtil.as_array(d.get("deferred", [])):
		s.deferred.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("turn_mods", [])):
		s.turn_mods.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("stage_buffs", [])):
		s.stage_buffs.append(JsonUtil.as_dict(x))
	s.specials_made = JsonUtil.as_int(d.get("specials_made", 0))
	s.cores_laid = JsonUtil.as_bool(d.get("cores_laid", false))
	s.bochet_made = JsonUtil.as_int(d.get("bochet_made", 0))
	s.bochet_last = str(d.get("bochet_last", ""))
	for x: Variant in JsonUtil.as_array(d.get("mines", [])):
		var mine: Dictionary = JsonUtil.as_dict(x)
		if mine.has("owner"):
			mine["owner"] = JsonUtil.as_int(mine["owner"], -1)
		s.mines.append(mine)
	s.mines_made = JsonUtil.as_int(d.get("mines_made", 0))
	for x: Variant in JsonUtil.as_array(d.get("hidden", [])):
		var thing: Dictionary = JsonUtil.as_dict(x)
		thing["owner"] = JsonUtil.as_int(thing.get("owner", -1), -1)
		s.hidden.append(thing)
	s.hidden_made = JsonUtil.as_int(d.get("hidden_made", 0))
	var began: Dictionary = JsonUtil.as_dict(d.get("turn_snapshot", {}))
	for k: Variant in began:
		s.turn_snapshot[str(k)] = JsonUtil.as_dict(began[k])
	for x: Variant in JsonUtil.as_array(d.get("clouds", [])):
		s.clouds.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("zippers", [])):
		s.zippers.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("aim_peek", [])):
		s.aim_peek.append(JsonUtil.as_int(x))
	for x: Variant in JsonUtil.as_array(d.get("kos", [])):
		s.kos.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("wins", [])):
		s.wins.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("triggers", [])):
		s.triggers.append(JsonUtil.as_dict(x))
	for x: Variant in JsonUtil.as_array(d.get("points", [])):
		s.points.append(JsonUtil.as_dict(x))
	var outs: Dictionary = JsonUtil.as_dict(d.get("ring_out_by", {}))
	for k: Variant in outs:
		s.ring_out_by[str(k)] = JsonUtil.as_int(outs[k])
	var counts: Dictionary = JsonUtil.as_dict(d.get("counters", {}))
	for k: Variant in counts:
		s.counters[str(k)] = JsonUtil.as_int(counts[k])
	for x: Variant in JsonUtil.as_array(d.get("lasting", [])):
		s.lasting.append(JsonUtil.as_dict(x))
	s.energy_banked = JsonUtil.as_bool(d.get("energy_banked", false))
	s.setup_turn = JsonUtil.as_int(d.get("setup_turn", 0))
	s.winner = JsonUtil.as_int(d.get("winner", -1), -1)
	s.result = str(d.get("result", ""))
	for e: Variant in JsonUtil.as_array(d.get("log", [])):
		s.log.append(JsonUtil.as_dict(e))
	return s
