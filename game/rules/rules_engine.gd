class_name RulesEngine
extends RefCounted
## Applies moves and roll outcomes to a GameState. Pure logic: no scene, no physics, no
## randomness outside the state's own RNG. Every public call returns "" or an error message
## and never changes the state when it fails. Assumptions the GDD leaves open are listed in
## docs/rules.md.

const DECISION_DAMAGE: String = "damage"
## What a ring-out costs (Marko 2026-11-07): 1 DMG, or a card from the hand instead.
const RING_OUT_DAMAGE: int = 1
## Fire terrain: what a hero standing on it takes as the End phase starts.
const FIRE_DAMAGE: int = 1
## The least a hit lands as after damage reduction (Marko 2026-11-08).
const MIN_HIT: int = 1
const DECISION_RETURN_CORE: String = "return_core"
## After the roll: a player with a "Roll Phase:" card or ability may use one (or pass).
const DECISION_ROLL_OFFER: String = "roll_offer"
## End phase: the player splits the energy left between the stages its
## heroes stand on: {"energy": n, "stages": [ids], "goal": n}.
const DECISION_STAGE_ENERGY: String = "stage_energy"
## Combo (2026-11-07; on top of the two cards since 2026-11-21): the second card of a pair was played in a battle; its
## player may pay more to add the combo to them.
const DECISION_COMBO: String = "combo_offer"
## Spent cores (GDD 10a): the winner of a battle says which core falls off the losing side:
## {"battle": index, "options": [core ids]}; answered with `choose {value: core id}`.
const DECISION_DROP_CORE: String = "drop_core"
## Mines: turn 3, 6, 9 ..., the player has fewer than its two and plants one now: answered with `plant_mine {core, kind}`.
const DECISION_PLANT_MINE: String = "plant_mine"
## An opponent's card or ability would move a hero near a hero this player's card guards (STOP_MOVES): {"card": what
## was played, "by": who played it, "guard": the guarding card, "cost": Energy}. Answered with `choose {value: true}`
## to pay and stop it, or `pass`.
const DECISION_STOP: String = "stop_offer"
## Points (MatchSettings.WIN_POINTS): a hero was rung out and its player may buy the point off: {"hero", "cards": how
## many it costs, "team": who would score}. Answered with `choose {value: [card ids]}`: that many cards from the hand,
## or none to let the point go.
const DECISION_RING_OUT: String = "ring_out"


## Points: whether the player asked about a ring-out's point (`d`, a DECISION_RING_OUT) holds the cards it costs.
func ring_out_can_pay(s: GameState, d: Dictionary) -> bool:
	var p: PlayerState = s.player(JsonUtil.as_int(d.get("player", -1), -1))
	return p != null and p.hand.size() >= JsonUtil.as_int(d.get("cards", 0)) and JsonUtil.as_int(d.get("cards", 0)) > 0

var catalog: CardCatalog
## Card effects (docs/fx-keywords.md).
var fx: FxRuntime
## Moves in progress, hero id -> depth (begin_move / end_move): only a hero's outermost move may
## cost energy in a stage, so a knockback's wall damage is part of the knockback. Per hero: a
## stage's reveal effect that knocks another hero back is still that hero's own, outermost, move.
var _moving: Dictionary[String, int] = {}
## What the setup look-ahead worked out for a layout (_setup_plan), by the layout's key.
var _setup_plans: Dictionary[String, SetupPlan] = {}
## Mines set off while the results of one roll or knockback are being applied wait here until every ball lies where
## it stopped (_resolve_mines): {"hero", "hex", "mines": [...], "touched"}. Never outlives one call of the engine.
var _fired: Array[Dictionary] = []
var _mine_hold: int = 0
## While true, DMG sets off no DEALT or HURT line (QUIET).
var quiet: bool = false
## While true, the DMG being dealt is one given back (HIT_BACK).
var _returning: bool = false
## While true, the hero is KO'd by a card's own word (KO), not by DMG.
var _outright: bool = false
## The hero that would be KO'd while a card that answers it is being played (SAVE).
var falling: String = ""
## The hero an Equipment being played was handed on to (EQUIP_OTHER), until the play is noted.
var _aimed: String = ""
## Meals their cook touched in the roll being applied: core id -> [the hero the table saw get it].
var _served: Dictionary = {}
## The heroes thrown in the roll being applied. One of them that leaves the map before the roll is over missed: its
## ring-out is its own player's doing whatever pushed it (ring_out). Never outlives one call of the engine.
var _thrown: PackedStringArray = PackedStringArray()


func _init(catalog_: CardCatalog) -> void:
	catalog = catalog_
	fx = FxRuntime.new(self)


# =====================================================================================
# Match setup
# =====================================================================================

## `decks[i]` for slot i: {"name": String, "heroes": [3 ids], "cards": {id: count},
## "stages": [3 ids], "cores": [6 ids]}. Hero ids follow docs/ids.md.
func start_match(settings: MatchSettings, decks: Array, seed: int) -> GameState:
	var s := GameState.new()
	# A match that starts now is played with the shared ring, whatever remembered rules say (MatchSettings.stage_claim).
	settings.stage_claim = MatchSettings.CLAIM_RING
	s.settings = settings
	s.rng_seed = seed
	s.rng_state = seed
	s.turn = 0
	for i: int in decks.size():
		var d: Dictionary = JsonUtil.as_dict(decks[i])
		var p := PlayerState.new()
		p.slot = i
		p.team = JsonUtil.as_int(d.get("team", i), i)
		p.name = str(d.get("name", "Player %d" % (i + 1)))
		for hid: String in JsonUtil.as_strings(d.get("heroes", [])):
			var card: CardDef = catalog.get_card(hid)
			if card == null or not card.is_hero():
				continue
			var h := HeroState.new()
			h.id = "p%d:%s" % [i, hid]
			h.owner = i
			h.card_id = hid
			h.big = card.wt >= BIG_WT
			h.hp = card.hp
			s.heroes.append(h)
		var cards: Dictionary = JsonUtil.as_dict(d.get("cards", {}))
		var keys: Array = cards.keys()
		keys.sort()
		for k: Variant in keys:
			for _n: int in JsonUtil.as_int(cards[k]):
				p.deck.append(str(k))
		p.stage_cards = JsonUtil.as_strings(d.get("stages", []))
		p.core_cards = JsonUtil.as_strings(d.get("cores", []))
		s.players.append(p)
		var n: int = 0
		for sid: String in p.stage_cards:
			n += 1
			var st := StageState.new()
			st.id = "stage:p%d:%d" % [i, n]
			st.card_id = sid
			st.owner = i
			s.stages.append(st)
		n = 0
		# 0 cores per hero is a match without cores: none go on the table (Marko 2026-10-30). Spent cores are the
		# game's own (_lay_cores): the core cards a deck brings stay out of the match.
		for cid: String in (p.core_cards if s.settings.core_slots > 0 and not s.settings.spent_cores() else PackedStringArray()):
			n += 1
			var c := CoreState.new()
			c.id = "core:p%d:%d" % [i, n]
			c.card_id = cid
			c.owner = i
			s.cores.append(c)
	for p: PlayerState in s.players:
		_shuffle(s, p.deck)
		# A smaller deck (the Fast mode, GDD 13): the first `deck_size` of the shuffled cards,
		# a random draw from the full deck with the same copies and limits.
		if settings.deck_size > 0 and p.deck.size() > settings.deck_size:
			p.deck = p.deck.slice(0, settings.deck_size)
	# A series hands the first move to the last loser (MatchSeries); otherwise lots are drawn.
	var first: int = settings.first_initiative
	s.initiative = first if first >= 0 and first < s.players.size() else s.random_int(s.players.size())
	s.setup_turn = s.initiative
	s.event("match_start", {"initiative": s.initiative})
	s.phase = GameState.PHASE_SETUP_STAGES
	if not settings.manual_setup:
		_auto_place(s)
	_continue(s)
	return s


func _shuffle(s: GameState, arr: PackedStringArray) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = s.random_int(i + 1)
		var t: String = arr[i]
		arr[i] = arr[j]
		arr[j] = t


## Random placement with the setup rules. When the map cannot hold everything at the
## configured gap (six stages do not fit the middle third of a 17 x 17 map at gap 3), the gap
## shrinks for the items that are left and the log says so. See docs/pitanja.md.
func _auto_place(s: GameState) -> void:
	var cells: Array[Vector2i] = s.map().cells()
	# Placing one by one can box itself in; a few fresh tries usually find a full layout.
	for _attempt: int in 64:
		if _try_place_stages(s, cells):
			break
	for st: StageState in s.stages:
		if st.placed:
			continue
		for gap: int in range(s.settings.effective_stage_gap(), -1, -1):
			var options: Array[Vector2i] = []
			for a: Vector2i in cells:
				if _stage_spot_error(s, st, a, gap).is_empty():
					options.append(a)
			if options.is_empty():
				continue
			if gap < s.settings.effective_stage_gap():
				s.event("setup_gap_relaxed", {"stage": st.id, "gap": gap})
			st.center = options[s.random_int(options.size())]
			st.placed = true
			break
	for c: CoreState in s.cores:
		for gap: int in range(s.settings.effective_core_gap(), -1, -1):
			var options: Array[Vector2i] = []
			for a: Vector2i in cells:
				if _core_setup_error(s, c, a, gap).is_empty():
					options.append(a)
			if options.is_empty():
				continue
			if gap < s.settings.effective_core_gap():
				s.event("setup_gap_relaxed", {"core": c.id, "gap": gap})
			c.hex = options[s.random_int(options.size())]
			c.place = CoreState.ON_FIELD
			c.face_up = false
			break


## Spent cores (GDD 10a): the game lays two cores of each kind, face up, one of each in either half, the far half
## the mirror image of the near one across the middle row. The rows in front of the start zones stay empty
## (MatchSettings.core_free_rows), no core lies on the middle row (it would be its own image), and cores keep the
## core gap from each other and core_stage_gap from a stage; the small maps have smaller numbers for both. A random
## pick can box itself in, so each pair of gaps gets a few fresh tries; should a map have no such layout after all,
## both gaps shrink by one and the log says so.
func _lay_cores(s: GameState) -> void:
	s.cores_laid = true
	if s.settings.core_cap() <= 0:
		return
	var near: Array[Vector2i] = []
	for a: Vector2i in s.map().cells():
		if s.in_half_of_team(a, 0) and s.row_of(a) < s.settings.map_size - s.settings.core_free_rows():
			near.append(a)
	var kinds: Array[String] = MatchSettings.CORE_KINDS
	var spots: Array[Vector2i] = []
	# Where the stages leave no room for it, a pair may lie in the middle column; then the stages' gap shrinks, the cores'
	# own a step behind it.
	for less: int in range(0, maxi(s.settings.effective_core_gap(), s.settings.core_stage_gap()) + 3):
		var gap: int = maxi(s.settings.effective_core_gap() - maxi(less - 1, 0), -1)
		var stage_gap: int = maxi(s.settings.core_stage_gap() - less, -1)
		for attempt: int in CORE_LAYOUT_TRIES * 2:
			spots = core_layout(s, near, kinds.size(), gap, stage_gap, attempt >= CORE_LAYOUT_TRIES)
			if spots.size() == kinds.size():
				break
		if spots.size() == kinds.size():
			if less > 0:
				s.event("setup_gap_relaxed", {"cores": true, "gap": gap, "stage_gap": stage_gap})
			break
	var laid: Array = []
	for i: int in spots.size():
		for spot: Vector2i in [spots[i], mirror_hex(s, spots[i])]:
			var c := CoreState.new()
			c.id = "core:%d" % (s.cores.size() + 1)
			c.kind = kinds[i]
			c.owner = -1
			c.hex = spot
			c.place = CoreState.ON_FIELD
			c.face_up = true
			s.cores.append(c)
			laid.append({"core": c.id, "kind": c.kind, "hex": Hex.to_json(c.hex)})
	s.event("cores_laid", {"cores": laid})


## Random fresh tries at a core layout before the gaps shrink.
const CORE_LAYOUT_TRIES: int = 24


## One random try at `pairs` core spots in the near half (`near`: the hexes allowed there), each with its image
## across the middle row, at those gaps. Half of the pairs lie left of the middle column and half right of it (Marko,
## 2026-12-30: with the stages on one side every core could land on the other); with `middle` some may lie in it. As many as it found: fewer than
## `pairs` when it boxed itself in.
func core_layout(s: GameState, near: Array[Vector2i], pairs: int, gap: int, stage_gap: int, middle: bool = false) -> Array[Vector2i]:
	var open: Array[Vector2i] = []
	for a: Vector2i in near:
		var b: Vector2i = mirror_hex(s, a)
		if gap >= 0 and Hex.distance(a, b) <= gap:
			continue
		if not middle and side_of(s, a) == 0:
			continue
		if _laid_core_error(s, a, stage_gap).is_empty() and _laid_core_error(s, b, stage_gap).is_empty():
			open.append(a)
	var out: Array[Vector2i] = []
	while out.size() < pairs and not open.is_empty():
		var at: Vector2i = open[s.random_int(open.size())]
		out.append(at)
		var twin: Vector2i = mirror_hex(s, at)
		var side: int = side_of(s, at)
		var full: bool = side != 0 and out.filter(func(a: Vector2i) -> bool: return side_of(s, a) == side).size() * 2 >= pairs
		open = open.filter(func(a: Vector2i) -> bool:
			if full and side_of(s, a) == side:
				return false
			var b: Vector2i = mirror_hex(s, a)
			for taken: Vector2i in [at, twin]:
				if Hex.distance(a, taken) <= maxi(gap, 0) or Hex.distance(b, taken) <= maxi(gap, 0):
					return false
			return true)
	return out


## Which side of the middle column `a` is on: -1 left, 1 right, 0 in it.
func side_of(s: GameState, a: Vector2i) -> int:
	return signi(Hex.axial_to_offset(a).x * 2 - (s.settings.map_size - 1))


## The hex across the middle row from `a`: same column, row N-1-row.
func mirror_hex(s: GameState, a: Vector2i) -> Vector2i:
	var o: Vector2i = Hex.axial_to_offset(a)
	return Hex.offset_to_axial(o.x, s.settings.map_size - 1 - o.y)


## "" when a core of the game's own layout may lie on `a`: on the map, on nothing, and `stage_gap` empty hexes or
## more from every stage (-1: only off them).
func _laid_core_error(s: GameState, a: Vector2i, stage_gap: int) -> String:
	if not s.map().contains(a):
		return "not on the map"
	var err: String = _core_spot_error(s, null, a, -1)
	if not err.is_empty():
		return err
	if stage_gap >= 0:
		for st: StageState in s.stages:
			if st.placed and Hex.distance(a, st.center) <= stage_gap + 1:
				return "too close to a stage"
	return ""


## One random pass over all stages at the full gap; on a dead end it clears them and says false.
func _try_place_stages(s: GameState, cells: Array[Vector2i]) -> bool:
	for st: StageState in s.stages:
		st.placed = false
	for st: StageState in s.stages:
		var options: Array[Vector2i] = []
		for a: Vector2i in cells:
			if _stage_spot_error(s, st, a, s.settings.effective_stage_gap()).is_empty():
				options.append(a)
		if options.is_empty():
			for other: StageState in s.stages:
				other.placed = false
			return false
		st.center = options[s.random_int(options.size())]
		st.placed = true
	return true


## "" when stage `st` may be placed centred on `a`. `gap` is the fewest empty hexes between stage edges; -1 is
## the setup's own rule: the match's gap, and no spot that would leave the stages still to come without room
## (Marko 2026-11-13: six stages must always get out). When the map cannot hold them at that gap at all, the gap
## shrinks as far as it must (stage_setup_gap) and nothing is looked ahead.
func stage_placement_error(s: GameState, st: StageState, a: Vector2i, gap: int = -1) -> String:
	if gap >= 0:
		return _stage_spot_error(s, st, a, gap)
	var plan: SetupPlan = _stage_plan(s, st)
	var err: String = _stage_spot_error(s, st, a, plan.gap)
	if err.is_empty() and plan.ahead and not plan.ok.has(a):
		return "no room would be left for the stages still to come"
	return err


## The gap stage `st` is placed with now: the match's, or the widest smaller one that still has a spot.
func stage_setup_gap(s: GameState, st: StageState) -> int:
	return _stage_plan(s, st).gap


func _stage_spot_error(s: GameState, st: StageState, a: Vector2i, gap: int) -> String:
	for cell: Vector2i in Hex.spiral(a, 1):
		if not s.map().contains(cell):
			return "stage must be fully on the map"
	if not s.in_middle_third(a):
		return "stage must be in the middle third"
	for other: StageState in s.stages:
		if other == st or not other.placed:
			continue
		# `gap` empty hexes between the edges: centres are 1 + gap + 1 + 1 apart or more.
		if Hex.distance(a, other.center) < gap + 3:
			return "too close to another stage"
	return ""


## "" when core `c` may be put on `a` during setup; `gap` -1 is the setup's own rule, as for a stage.
func core_placement_error(s: GameState, c: CoreState, a: Vector2i, gap: int = -1) -> String:
	if gap >= 0:
		return _core_setup_error(s, c, a, gap)
	var plan: SetupPlan = _core_plan(s, c)
	var err: String = _core_setup_error(s, c, a, plan.gap)
	if err.is_empty() and plan.ahead and not plan.ok.has(a):
		return "no room would be left for the cores still to come"
	return err


func core_setup_gap(s: GameState, c: CoreState) -> int:
	return _core_plan(s, c).gap


func _core_setup_error(s: GameState, c: CoreState, a: Vector2i, gap: int) -> String:
	if not s.map().contains(a):
		return "not on the map"
	if not s.in_half_of_team(a, 1 - s.team_of(c.owner)):
		return "core goes into the opponent's half"
	return _core_spot_error(s, c, a, gap)


## What the setup allows for the next piece of a layout: the gap in force, whether spots are checked for the
## pieces still to come, and the spots that pass.
class SetupPlan extends RefCounted:
	var gap: int = 0
	var ahead: bool = false
	var ok: Dictionary[Vector2i, bool] = {}


func _stage_plan(s: GameState, st: StageState) -> SetupPlan:
	var full: int = s.settings.effective_stage_gap()
	var rest: int = 0
	var key: String = "S|%d|%d" % [s.settings.map_size, full]
	for other: StageState in s.stages:
		if other.placed:
			key += "|%d,%d" % [other.center.x, other.center.y]
		elif other != st:
			rest += 1
	key += "|%d" % rest
	if _setup_plans.has(key):
		return _setup_plans[key]
	var plan := SetupPlan.new()
	var free: Array[Vector2i] = []
	for gap: int in range(full, -1, -1):
		free = _sweep(s.map().cells().filter(func(a: Vector2i) -> bool: return _stage_spot_error(s, st, a, gap).is_empty()))
		plan.gap = gap
		if not free.is_empty():
			break
	_look_ahead(plan, free, rest, full + 3, plan.gap == full)
	_keep_plan(key, plan)
	return plan


func _core_plan(s: GameState, c: CoreState) -> SetupPlan:
	var full: int = s.settings.effective_core_gap()
	var team: int = s.team_of(c.owner)
	var rest: int = 0
	var key: String = "C|%d|%d|%d" % [s.settings.map_size, full, team]
	for other: CoreState in s.cores:
		if other.place == CoreState.ON_FIELD:
			key += "|%d,%d" % [other.hex.x, other.hex.y]
		elif other != c and other.place == CoreState.UNPLACED and s.team_of(other.owner) == team:
			rest += 1
	for st: StageState in s.stages:
		if st.placed:
			key += "|s%d,%d" % [st.center.x, st.center.y]
	key += "|%d" % rest
	if _setup_plans.has(key):
		return _setup_plans[key]
	var plan := SetupPlan.new()
	var free: Array[Vector2i] = []
	for gap: int in range(full, -1, -1):
		free = _sweep(s.map().cells().filter(func(a: Vector2i) -> bool: return _core_setup_error(s, c, a, gap).is_empty()))
		plan.gap = gap
		if not free.is_empty():
			break
	_look_ahead(plan, free, rest, full + 1, plan.gap == full)
	_keep_plan(key, plan)
	return plan


## Marks the spots of `free` after which `rest` more pieces still fit. No look-ahead when the gap is relaxed, when
## nothing more is to come, or when they would not all fit even now (then any spot the gap allows will do).
func _look_ahead(plan: SetupPlan, free: Array[Vector2i], rest: int, min_dist: int, full_gap: bool) -> void:
	if not full_gap or rest <= 0 or not SetupFit.fits(free, rest + 1, min_dist):
		return
	for a: Vector2i in free:
		if SetupFit.fits(SetupFit.without(free, a, min_dist), rest, min_dist):
			plan.ok[a] = true
	plan.ahead = not plan.ok.is_empty()


## Hexes in the order the look-ahead packs them: column by column across the map.
func _sweep(cells: Array[Vector2i]) -> Array[Vector2i]:
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var oa: Vector2i = Hex.axial_to_offset(a)
		var ob: Vector2i = Hex.axial_to_offset(b)
		return oa.x < ob.x or (oa.x == ob.x and oa.y < ob.y))
	return cells


func _keep_plan(key: String, plan: SetupPlan) -> void:
	if _setup_plans.size() > 64:
		_setup_plans.clear()
	_setup_plans[key] = plan


## `gap` < 0 skips the distance rules (returning a core from the inventory).
func _core_spot_error(s: GameState, c: CoreState, a: Vector2i, gap: int) -> String:
	if s.wall_at(a) or s.hero_at(a) != null or s.companion_at(a) != null:
		return "hex is taken"
	if s.stage_at(a) != null:
		return "not on a stage"
	for other: CoreState in s.cores:
		if other == c or other.place != CoreState.ON_FIELD:
			continue
		if other.hex == a:
			return "hex is taken"
		if gap >= 0 and Hex.distance(a, other.hex) <= gap:
			return "too close to another core"
	if gap >= 0:
		for st: StageState in s.stages:
			if st.placed and Hex.distance(a, st.center) <= gap + 1:
				return "too close to a stage"
	return ""


# =====================================================================================
# Moves
# =====================================================================================

## Applies one move. Returns "" or why it was refused (state untouched then).
func apply(s: GameState, m: Move) -> String:
	if s.is_over():
		return "the match is over"
	var p: PlayerState = s.player(m.player)
	if p == null:
		return "no such player"
	if p.surrendered:
		return "player has surrendered"
	if m.type == Move.SURRENDER:
		p.surrendered = true
		s.event("surrender", {"player": m.player})
		_end_match(s, other_slot(s, m.player), "surrender")
		return ""
	if not s.pending_knockbacks.is_empty():
		return "waiting for the knockback"
	# Decisions the engine is waiting for come before anything else.
	if not s.pending.is_empty():
		# But a look at one's own deck as the turn starts holds nobody else's hero pick (Marko 2026-12-21, online: the
		# host's pick was refused again and again while the other player looked at their top card). The phase
		# still waits for the look.
		if s.phase == GameState.PHASE_START and m.type == Move.SELECT and only_looks_of_others(s, m.player):
			var start_err: String = _apply_start(s, m)
			if start_err.is_empty():
				_continue(s)
			return start_err
		var answered: String = _apply_decision(s, m)
		_prune_table_combos(s)
		return answered
	var err: String = ""
	match s.phase:
		GameState.PHASE_SETUP_STAGES:
			err = _apply_setup_stage(s, m)
		GameState.PHASE_SETUP_CORES:
			err = _apply_setup_core(s, m)
		GameState.PHASE_SETUP_MINES:
			err = _apply_setup_mine(s, m)
		GameState.PHASE_MULLIGAN:
			err = _apply_mulligan(s, m)
		GameState.PHASE_START:
			err = _apply_start(s, m)
		GameState.PHASE_ROLL:
			err = _apply_roll_phase(s, m)
		GameState.PHASE_PREROLL, GameState.PHASE_POSTROLL, GameState.PHASE_BATTLE:
			err = _apply_card_round_move(s, m)
		_:
			err = "no moves in phase %s" % s.phase
	if err.is_empty():
		_continue(s)
	_prune_table_combos(s)
	return err


func _apply_setup_stage(s: GameState, m: Move) -> String:
	if m.type != Move.PLACE_STAGE:
		return "place a stage"
	if m.player != s.setup_turn:
		return "not your turn to place"
	var st: StageState = s.stage(m.str_arg("stage"))
	if st == null or st.owner != m.player:
		return "not your stage"
	if st.placed:
		return "stage already placed"
	var a: Vector2i = m.hex_arg("hex")
	var err: String = stage_placement_error(s, st, a)
	if not err.is_empty():
		return err
	var gap: int = stage_setup_gap(s, st)
	if gap < s.settings.effective_stage_gap():
		s.event("setup_gap_relaxed", {"stage": st.id, "gap": gap})
	st.center = a
	st.placed = true
	s.event("stage_placed", {"stage": st.id, "hex": Hex.to_json(a)})
	s.setup_turn = _next_slot(s, s.setup_turn)
	return ""


func _apply_setup_core(s: GameState, m: Move) -> String:
	if m.type != Move.PLACE_CORE:
		return "place a core"
	if m.player != s.setup_turn:
		return "not your turn to place"
	var c: CoreState = s.core(m.str_arg("core"))
	if c == null or c.owner != m.player:
		return "not your core"
	if c.place != CoreState.UNPLACED:
		return "core already placed"
	var a: Vector2i = m.hex_arg("hex")
	var err: String = core_placement_error(s, c, a)
	if not err.is_empty():
		return err
	var gap: int = core_setup_gap(s, c)
	if gap < s.settings.effective_core_gap():
		s.event("setup_gap_relaxed", {"core": c.id, "gap": gap})
	c.hex = a
	c.place = CoreState.ON_FIELD
	c.face_up = false
	s.event("core_placed", {"core": c.id, "hex": Hex.to_json(a)})
	s.setup_turn = _next_slot(s, s.setup_turn)
	return ""


func _apply_mulligan(s: GameState, m: Move) -> String:
	if m.type != Move.MULLIGAN:
		return "decide on the mulligan"
	var p: PlayerState = s.player(m.player)
	if p.mulligan_done:
		return "already decided"
	if not m.bool_arg("keep", true):
		var back: PackedStringArray = p.hand.duplicate()
		p.hand = PackedStringArray()
		p.deck.append_array(back)
		_shuffle(s, p.deck)
		draw(s, p, s.settings.start_hand)
		s.event("mulligan", {"player": p.slot})
	p.mulligan_done = true
	return ""


## Start (GDD 8, 2026-10-26): one move picks the hero to activate and whether it rolls
## (`roll`, default true). A hero in the start zone must roll.
func _apply_start(s: GameState, m: Move) -> String:
	if m.type != Move.SELECT:
		return "select a hero"
	if s.active.has(m.player):
		return "already selected"
	var hid: String = m.str_arg("hero")
	var roll: bool = m.bool_arg("roll", true)
	if hid.is_empty():
		if not selectable_heroes(s, m.player).is_empty():
			return "you have a hero that can be activated"
	else:
		var h: HeroState = s.hero(hid)
		if h == null or h.owner != m.player:
			return "not your hero"
		var why: String = activation_error(s, h)
		if not why.is_empty():
			return why
		if not roll and h.zone == HeroState.ZONE_STRIP:
			return "a hero in the start zone must roll"
		if roll and no_roll(s, h):
			return "this hero cannot Roll this turn: it may Stay"
		# A hero hidden in a companion comes out as it is activated (GDD 10, 2026-11-21): onto a free hex next to
		# it (`hex` picks which; the first free one otherwise), and from there it rolls or stays like any hero.
		if h.is_hidden():
			var out_err: String = leave_shelter(s, h, m.data.get("hex", null))
			if not out_err.is_empty():
				return out_err
	s.active[m.player] = hid
	if not hid.is_empty():
		wake(s, s.hero(hid))
		s.choices[m.player] = roll
	return ""


func selectable_heroes(s: GameState, slot: int) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for h: HeroState in s.heroes_of(slot):
		if activation_error(s, h).is_empty():
			out.append(h)
	return out


func activation_error(s: GameState, h: HeroState) -> String:
	if h.is_ko():
		return "hero is KO"
	if h.has_status("stun"):
		return "hero is stunned"
	if h.tie_turns > 0:
		return "hero is locked in a battle"
	# "Can't Roll next turn": it may be activated to Stay, and a hero in its start zone has to Roll.
	if no_roll(s, h) and h.zone == HeroState.ZONE_STRIP:
		return "hero cannot Roll this turn, and from the start zone it has to"
	return ""


## Roll: only aims. The phase has no card round; "Roll Phase:" cards and abilities come as a
## roll_offer decision when the balls stop.
func _apply_roll_phase(s: GameState, m: Move) -> String:
	if m.type == Move.AIM:
		if s.awaiting_roll:
			return "waiting for the roll"
		if not s.choices.get(m.player, false) or s.active_hero(m.player) == null:
			return "you are not rolling"
		# A hero that is not thrown this turn (it walked instead, or a card moved it) takes no aim.
		if not _rollers(s).has(s.active_hero(m.player)):
			return "your hero is not thrown this turn"
		if s.aims.has(m.player):
			return "already aimed"
		# A player that sees the others' aims aims after them.
		if aim_wait(s, m.player):
			return "the opponent aims first"
		# A walk in place of the throw (WALK, DQ2; Marko 2026-12-09): picked in secret where the others aim, an aim
		# like any other until the throws go off.
		# A leap in place of the throw: a card of the hand, picked in secret the same way and played as the throws go.
		if m.data.has("leap"):
			var land: Variant = Hex.to_json(JsonUtil.as_hex(m.data["leap"]))
			for o: Dictionary in leap_options(s, m.player):
				if str(o["card"]) == m.str_arg("card") and JsonUtil.as_array(o["hexes"]).has(land):
					s.aims[m.player] = {"leap": land, "card": m.str_arg("card")}
					return ""
			return "your hero cannot leap there"
		if m.data.has("walk"):
			var to: Vector2i = JsonUtil.as_hex(m.data["walk"])
			if not walk_options(s, m.player).has(to):
				return "your hero cannot walk there"
			s.aims[m.player] = {"walk": Hex.to_json(to)}
			return ""
		# A missed roll (the timer ran out, GDD 8): the hero is not thrown and stays where it is.
		if JsonUtil.as_bool(m.data.get("skip", false)):
			s.aims[m.player] = {"skip": true}
			s.event("roll_missed", {"player": m.player})
			return ""
		var dir: Array = JsonUtil.as_array(m.data.get("dir", []))
		if dir.size() != 2:
			return "dir must be [x, z]"
		var power: float = JsonUtil.as_float(m.data.get("power", 1.0), 1.0)
		if power < 0.0 or power > 1.0:
			return "power must be 0..1"
		s.aims[m.player] = {"dir": [JsonUtil.as_float(dir[0]), JsonUtil.as_float(dir[1])], "power": power}
		return ""
	return "aim first; the Roll phase has no card round"


## Pass or play a card, in turn. Playing cards arrives in step 2b.
func _apply_card_round_move(s: GameState, m: Move) -> String:
	if s.round_over:
		return "the card round is over"
	if m.player != s.to_act:
		return "not your turn"
	if m.type == Move.PASS:
		if not s.passed.has(m.player):
			s.passed.append(m.player)
		s.to_act = _next_slot(s, s.to_act)
		if s.passed.size() >= _active_slots(s).size():
			s.round_over = true
		return ""
	if m.type == Move.PLAY_CARD:
		if pass_only(s, m.player):
			var asked: CardDef = catalog.get_card(m.str_arg("card"))
			if asked == null or asked.type != "Assist":
				return PASS_ONLY_WHY
		# Several of one token as one play ("You may play any number of them at once."): tried on a copy first, so
		# either all of them go or none.
		var volley: int = JsonUtil.as_int(m.data.get("count", 1), 1)
		if volley > 1:
			var bad: String = salvo_error(s, m.player, m.str_arg("card"), volley)
			if bad.is_empty():
				var copy: GameState = GameState.from_dict(s.to_dict())
				for _i: int in volley:
					if bad.is_empty():
						bad = _play_card(copy, m)
			if not bad.is_empty():
				return bad
			s.event("salvo", {"player": m.player, "card": m.str_arg("card"), "hero": m.str_arg("hero"), "count": volley})
			for _i: int in volley - 1:
				_play_card(s, m)
		var err: String = _play_card(s, m)
		if not err.is_empty():
			return err
		# Combo (2026-11-07; Marko 2026-11-21: on top of the cards): the card is played and resolved; when it is
		# the second of a combo's pair in this battle, its player is then asked whether to pay for the combo too.
		# The offer waits behind the choices the card itself asked for.
		var offer: Dictionary = _combo_offer(s, m.player, m.str_arg("card"))
		if not offer.is_empty():
			s.pending.append(offer)
		s.passed = PackedInt32Array()
		s.to_act = _next_slot(s, s.to_act)
		return ""
	if m.type == Move.USE_ABILITY:
		if pass_only(s, m.player):
			return PASS_ONLY_WHY
		var err: String = fx.use_ability(s, m.player, m.str_arg("hero"), m.str_arg("card"), JsonUtil.as_int(m.data.get("index", 0)))
		if not err.is_empty():
			return err
		# A core the ability took off comes back now, after the ability's own choices.
		_queue_core_returns(s)
		s.passed = PackedInt32Array()
		s.to_act = _next_slot(s, s.to_act)
		return ""
	if m.type == Move.TABLE_COMBO:
		if pass_only(s, m.player):
			return PASS_ONLY_WHY
		var err: String = table_combo_error(s, m.player, m.str_arg("combo"), m.str_arg("hero"))
		if not err.is_empty():
			return err
		_fire_table_combo(s, m.player, catalog.get_card(m.str_arg("combo")), table_combo_hero(s, m.player, catalog.get_card(m.str_arg("combo")), m.str_arg("hero")))
		s.passed = PackedInt32Array()
		s.to_act = _next_slot(s, s.to_act)
		return ""
	if m.type == Move.SPEND_CORE:
		var err: String = spend_core_error(s, m.player, m.str_arg("hero"), m.str_arg("core"), m.data)
		if not err.is_empty():
			return err
		_spend_core(s, s.hero(m.str_arg("hero")), s.core(m.str_arg("core")), m.data)
		s.passed = PackedInt32Array()
		s.to_act = _next_slot(s, s.to_act)
		return ""
	return "pass, play a card or use an ability"


## Is everything the engine waits for a look at cards of their own deck by players other than `slot` (the choices
## marked private: Scry, a search)? Such a look changes nothing `slot` could see or act on.
func only_looks_of_others(s: GameState, slot: int) -> bool:
	for d: Dictionary in s.pending:
		if JsonUtil.as_int(d.get("player", -1), -1) == slot:
			return false
		# Another player planting its new mine holds nobody's hero pick either: where it goes is its secret.
		if str(d.get("type", "")) == DECISION_PLANT_MINE:
			continue
		if str(d.get("type", "")) != FxRuntime.DECISION_CHOOSE or not JsonUtil.as_bool(d.get("private", false)):
			return false
	return not s.pending.is_empty()


func _apply_decision(s: GameState, m: Move) -> String:
	var d: Dictionary = s.pending[0]
	var who: int = JsonUtil.as_int(d.get("player", -1), -1)
	# The roll offers of one stop wait together: each player answers its own, in any order.
	var offer: int = roll_offer_index(s, m.player) if str(d.get("type", "")) == DECISION_ROLL_OFFER else -1
	# So do the mines everyone plants on the same turn.
	if str(d.get("type", "")) == DECISION_PLANT_MINE:
		offer = plant_index(s, m.player)
	if offer >= 0:
		d = s.pending[offer]
		who = m.player
	if m.player != who:
		return "waiting for player %d" % who
	match str(d.get("type", "")):
		DECISION_DAMAGE:
			if m.type != Move.DAMAGE_TO:
				return "choose who takes the damage"
			var target: String = m.str_arg("target")
			var amount: int = hit_amount(d, target)
			var targets: PackedStringArray = JsonUtil.as_strings(d.get("targets", []))
			var winner: String = str(d.get("winner", ""))
			var min_hero: int = hit_min(d, target)
			if target == "deck":
				return "the deck takes no damage: pick a hero, and cards from your hand for the rest"
			if not targets.has(target):
				return "target must be one of %s" % ", ".join(targets)
			var cards: PackedStringArray = JsonUtil.as_strings(m.data.get("cards", []))
			if cards.size() > amount - min_hero:
				return "at least %d DMG must go to the hero: at most %d cards from the hand" % [min_hero, amount - min_hero]
			var p: PlayerState = s.player(who)
			var left: PackedStringArray = p.hand.duplicate()
			for cid: String in cards:
				var at: int = left.find(cid)
				if at < 0:
					return "%s is not in your hand" % cid
				left.remove_at(at)
			s.pending.pop_front()
			var by: String = str(d.get("by", winner))
			hand_damage(s, p, cards, by)
			var hit: HeroState = s.hero(target)
			var hp_before: int = hit.hp if hit != null else 0
			hero_damage(s, hit, amount - cards.size(), false, by)
			# What each hero took in its battle ("takes the same DMG your Hero takes").
			if hit != null and not winner.is_empty() and s.battle_index >= 0 and s.battle_index < s.battles.size():
				var took: Dictionary = JsonUtil.as_dict(s.battles[s.battle_index].get("took", {}))
				took[hit.id] = JsonUtil.as_int(took.get(hit.id, 0)) + maxi(hp_before - maxi(hit.hp, 0), 0)
				s.battles[s.battle_index]["took"] = took
			_drop_dead_targets(s)
		DECISION_RETURN_CORE:
			if m.type != Move.RETURN_CORE:
				return "put a core back first"
			var c: CoreState = s.core(m.str_arg("core"))
			var index: int = -1
			for i: int in s.pending.size():
				var q: Dictionary = s.pending[i]
				if str(q.get("type", "")) == DECISION_RETURN_CORE and JsonUtil.as_int(q.get("player", -1), -1) == who \
						and c != null and str(q.get("core", "")) == c.id:
					index = i
					break
			if index < 0:
				return "that core is not waiting in your inventory"
			var a: Vector2i = m.hex_arg("hex")
			var err: String = core_return_error(s, c, a)
			if not err.is_empty():
				return err
			s.pending.remove_at(index)
			var p: PlayerState = s.player(who)
			p.inventory.remove_at(p.inventory.find(c.id))
			c.place = CoreState.ON_FIELD
			c.hex = a
			c.picked_by = ""
			s.event("core_returned", {"core": c.id, "hex": Hex.to_json(a)})
		FxRuntime.DECISION_CHOOSE:
			if m.type != Move.CHOOSE:
				return str(d.get("prompt", "make your choice"))
			var trial: Array[Dictionary] = s.pending.duplicate()
			s.pending.pop_front()
			var err: String = fx.resume(s, d, m.data.get("value", null))
			if not err.is_empty():
				s.pending = trial
				return err
			# A core the effect took off after its choice ("deactivate up to 2 Cores") is asked back as soon as the
			# effect has nothing more to ask, not at the next phase.
			if not s.pending.any(func(x: Dictionary) -> bool: return str(x.get("type", "")) == FxRuntime.DECISION_CHOOSE):
				_queue_core_returns(s)
		DECISION_STOP:
			if m.type != Move.CHOOSE and m.type != Move.PASS:
				return "pay to stop it, or pass"
			var pays: bool = m.type == Move.CHOOSE and JsonUtil.as_bool(m.data.get("value", false))
			var price: int = JsonUtil.as_int(d.get("cost", 0))
			if pays and s.player(who).energy < price:
				return "not enough energy (%d, costs %d)" % [s.player(who).energy, price]
			s.pending.pop_front()
			var by: int = JsonUtil.as_int(d.get("by", -1), -1)
			if pays:
				s.player(who).energy -= price
				s.event("card_stopped", {"card": d.get("card", ""), "by": by, "guard": d.get("guard", ""), "player": who, "cost": price, "what": d.get("what", "card")})
			elif str(d.get("what", "")) == "ability":
				var again: FxEffect = FxEffect.parse_line(str(d.get("fx", "")))
				if again != null:
					var failed: String = fx.run(s, JsonUtil.as_dict(d.get("ctx", {})), again)
					if not failed.is_empty():
						s.event("fx_skipped", {"card": d.get("card", ""), "why": failed})
				_queue_core_returns(s)
			else:
				_run_play_effects(s, by, s.hero(str(d.get("hero", ""))), catalog.get_card(str(d.get("card", ""))), JsonUtil.as_int(d.get("battle", -1), -1), true)
		DECISION_ROLL_OFFER:
			var err: String = _answer_roll_offer(s, offer, m)
			if not err.is_empty():
				return err
		DECISION_PLANT_MINE:
			if m.type != Move.PLANT_MINE:
				return "plant your new mine"
			var err: String = plant_mine_error(s, who, m.str_arg("core"), m.str_arg("kind"))
			if not err.is_empty():
				return err
			s.pending.remove_at(offer)
			_plant_mine(s, who, m.str_arg("core"), m.str_arg("kind"))
		DECISION_RING_OUT:
			var need: int = JsonUtil.as_int(d.get("cards", 0))
			if m.type != Move.CHOOSE:
				return "discard %d cards to stop the point, or none" % need
			var cards: PackedStringArray = JsonUtil.as_strings(m.data.get("value", []))
			if not cards.is_empty() and cards.size() != need:
				return "it takes %d cards to stop the point (got %d): discard that many, or none" % [need, cards.size()]
			var p: PlayerState = s.player(who)
			var left: PackedStringArray = p.hand.duplicate()
			for cid: String in cards:
				var at: int = left.find(cid)
				if at < 0:
					return "%s is not in your hand" % cid
				left.remove_at(at)
			s.pending.pop_front()
			if cards.is_empty():
				_score(s, JsonUtil.as_int(d.get("team", -1), -1), MatchSettings.POINTS_RING_OUT, "ring_out", {"hero": str(d.get("hero", ""))})
			else:
				hand_damage(s, p, cards, "ring_out")
				s.event("point_stopped", {"player": who, "hero": str(d.get("hero", "")), "cards": cards.size()})
		DECISION_DROP_CORE:
			if m.type != Move.CHOOSE:
				return "choose the core that falls off"
			var cid: String = str(m.data.get("value", ""))
			if not JsonUtil.as_strings(d.get("options", [])).has(cid):
				return "pick one of the cores the losing side carries"
			s.pending.pop_front()
			_knock_core_off(s, JsonUtil.as_int(d.get("battle", s.battle_index)), cid, who)
		DECISION_COMBO:
			var picked: String = ""
			if m.type == Move.CHOOSE:
				picked = str(m.data.get("value", ""))
			elif m.type != Move.PASS:
				return "choose the combo, or pass to go without it"
			var option: Dictionary = {}
			for o: Variant in JsonUtil.as_array(d.get("combos", [])):
				if str(JsonUtil.as_dict(o).get("id", "")) == picked:
					option = JsonUtil.as_dict(o)
			if not picked.is_empty() and option.is_empty():
				return "that combo is not on offer"
			if option.is_empty():
				# Declined: the two cards stay as they were played.
				s.pending.pop_front()
			else:
				var err: String = _accept_combo(s, who, d, option)
				if not err.is_empty():
					return err
				s.pending.pop_front()
		DECISION_STAGE_ENERGY:
			if m.type != Move.STAGE_ENERGY:
				return "put your energy into the stages first"
			var energy: int = JsonUtil.as_int(d.get("energy", 0))
			var ids: PackedStringArray = JsonUtil.as_strings(d.get("stages", []))
			var split: Dictionary = JsonUtil.as_dict(m.data.get("split", {}))
			var total: int = 0
			for k: Variant in split:
				if not ids.has(str(k)):
					return "%s is not a stage your energy can go into" % str(k)
				var n: int = JsonUtil.as_int(split[k])
				if n < 0:
					return "energy cannot be negative"
				total += n
			if total != energy:
				return "all %d energy goes into the stages (got %d)" % [energy, total]
			s.pending.pop_front()
			for id: String in ids:
				_put_energy(s, who, s.stage(id), JsonUtil.as_int(split.get(id, 0)))
			s.player(who).energy = 0
			var more: bool = false
			for other: Dictionary in s.pending:
				if str(other.get("type", "")) == DECISION_STAGE_ENERGY:
					more = true
			if not more:
				_claim_by_energy(s)
		_:
			return "unknown decision"
	_continue(s)
	return ""


## Where the pending roll offer of `slot` sits, -1 when it has none (answered, or not asked).
func roll_offer_index(s: GameState, slot: int) -> int:
	for i: int in s.pending.size():
		var q: Dictionary = s.pending[i]
		if str(q.get("type", "")) == DECISION_ROLL_OFFER and JsonUtil.as_int(q.get("player", -1), -1) == slot:
			return i
	return -1


## The roll_offer decision at `index`: `pass` declines; `use_ability` or `play_card` takes one
## of the offered options (one per stop). The offer leaves the queue before the effect runs,
## so a choice the effect asks for comes next.
func _answer_roll_offer(s: GameState, index: int, m: Move) -> String:
	var d: Dictionary = s.pending[index]
	if m.type == Move.PASS:
		s.pending.remove_at(index)
		s.event("roll_offer_declined", {"player": m.player})
		return ""
	# The offer was made before the hero went off (its own roll rang it out): Pass only now.
	if s.only_pass.has(m.player):
		return PASS_ONLY_WHY
	if m.type == Move.USE_ABILITY:
		var key: String = "%s|%s|%d" % [m.str_arg("hero"), m.str_arg("card"), JsonUtil.as_int(m.data.get("index", 0))]
		if not JsonUtil.as_strings(d.get("abilities", [])).has(key):
			return "that ability is not on offer"
		var trial: Array[Dictionary] = s.pending.duplicate()
		s.pending.remove_at(index)
		var err: String = fx.use_ability(s, m.player, m.str_arg("hero"), m.str_arg("card"), JsonUtil.as_int(m.data.get("index", 0)))
		if not err.is_empty():
			s.pending = trial
		else:
			_queue_core_returns(s)
			_decisions_first(s, trial.size() - 1)
		return err
	if m.type == Move.PLAY_CARD:
		if not JsonUtil.as_strings(d.get("cards", [])).has(m.str_arg("card")):
			return "that card is not on offer"
		var trial: Array[Dictionary] = s.pending.duplicate()
		s.pending.remove_at(index)
		var err: String = _play_card(s, m)
		if not err.is_empty():
			s.pending = trial
		else:
			_decisions_first(s, trial.size() - 1)
		return err
	if m.type == Move.SPEND_CORE:
		var c: CoreState = s.core(m.str_arg("core"))
		var h: HeroState = s.hero(str(d.get("hero", "")))
		if c == null or h == null or m.str_arg("hero") != h.id or not h.cores.has(c.id) \
				or not JsonUtil.as_strings(d.get("cores", [])).has(c.id):
			return "that core is not on offer"
		var trial: Array[Dictionary] = s.pending.duplicate()
		s.pending.remove_at(index)
		var err: String = roll_again(s, m.player)
		if not err.is_empty():
			s.pending = trial
			return err
		h.cores.remove_at(h.cores.find(c.id))
		s.event("core_spent", {"core": c.id, "kind": c.kind, "hero": h.id, "player": h.owner, "amount": 0})
		_remove_core(s, c, "spent")
		return ""
	return "use a Roll Phase card or ability, or pass, or spend the core for another throw"


## The decisions an answered offer added (past the `kept` older ones) go to the front, so the
## player who answered gets its choice now instead of behind the other offers of the stop.
func _decisions_first(s: GameState, kept: int) -> void:
	if s.pending.size() <= kept:
		return
	var added: Array[Dictionary] = s.pending.slice(kept)
	var rest: Array[Dictionary] = s.pending.slice(0, kept)
	s.pending = added + rest


## After the balls stop: one roll_offer per active player (initiative first) with the "Roll
## Phase:" abilities it may use now and the "Roll Phase:" Actions it can pay for the activated
## hero. Every player gets one, options or none, so nobody can read "has a Roll Phase card" off
## who is asked (GDD 8, 2026-10-26); the offers of one stop are answered in any order.
func _offer_roll_effects(s: GameState) -> void:
	var slot: int = s.initiative
	for _n: int in s.players.size():
		var p: PlayerState = s.player(slot)
		var h: HeroState = s.active_hero(slot)
		# Only a hero that rolled gets the offer: one that stayed has nothing to roll again
		# (Marko 2026-11-02). Roll or Stay is public, so no offer gives nothing away.
		# A player whose activated hero left the map this turn is down to Pass (Marko 2026-11-08: a
		# ringed-out Luffy rolled back in with Gear Second Soru): no offer, not even its abilities.
		if p != null and not p.surrendered and h != null and not h.is_ko() and s.choices.get(slot, false) 				and not s.only_pass.has(slot):
			var abilities := PackedStringArray()
			for a: Dictionary in fx.usable_abilities(s, slot):
				abilities.append(str(a["key"]))
			var cards := PackedStringArray()
			var hero_card: CardDef = catalog.get_card(h.card_id)
			for cid: String in p.playable_cards():
				var card: CardDef = catalog.get_card(cid)
				if card == null or not card.is_ready() or _play_phase(card) != "ROLL":
					continue
				# A leap is taken in place of the throw, never after it.
				if not _leap_of(card).is_empty():
					continue
				if hero_card != null and not plays_for(s, card, h):
					continue
				if hero_card != null and not JsonUtil.as_bool(FirstTag.play_verdict(catalog, card, hero_card, stat_card(h), gained_tags(s, h))["ok"]):
					continue
				if card_cost(s, p, card, h) <= p.energy:
					cards.append(cid)
			# "Another throw", one of Bochet's cores, is spent now, when the ball has stopped.
			var again: Array = []
			for cid: String in h.cores:
				var core: CoreState = s.core(cid)
				if core != null and core.kind == "again":
					again.append(cid)
			s.pending.append({"type": DECISION_ROLL_OFFER, "player": slot, "hero": h.id, "at": s.log.size(),
				"abilities": Array(abilities), "cards": Array(cards), "cores": again})
		slot = _next_slot(s, slot)


## REVERSE_ROLL (GDD 10): the activated hero goes back to where it stood as the Roll phase
## began. Only that hero moves back; heroes it pushed, cores it picked up and stages it
## revealed stay as they are.
func reverse_roll(s: GameState, slot: int) -> String:
	if s.phase != GameState.PHASE_ROLL or not s.rolled:
		return "reverse roll only works in the Roll phase after the roll"
	var h: HeroState = s.active_hero(slot)
	if h == null or h.is_ko():
		return "no activated hero to put back"
	if not s.roll_snapshot.has(h.id):
		return "nothing to go back to"
	var before: Dictionary = s.roll_snapshot[h.id]
	h.zone = str(before.get("zone", h.zone))
	h.hex = JsonUtil.as_hex(before.get("hex", Hex.to_json(h.hex)))
	s.event("reverse_roll", {"hero": h.id, "hex": Hex.to_json(h.hex), "zone": h.zone})
	return ""


## The hero's name as the player sees it (its current card).
func hero_name(h: HeroState) -> String:
	var c: CardDef = stat_card(h)
	return c.name if c != null else h.id


## "" when an inventory core may go back onto `a`.
func core_return_error(s: GameState, c: CoreState, a: Vector2i) -> String:
	if not s.map().contains(a):
		return "not on the map"
	var err: String = _core_spot_error(s, c, a, -1)
	if not err.is_empty():
		return err
	var picker: HeroState = s.hero(c.picked_by)
	if picker != null and picker.is_on_map():
		if not reaches_hex(s, picker, a):
			return "must be within the range of %s" % hero_name(picker)
	elif not s.in_half_of_team(a, s.team_of(c.owner)):
		return "must be in your half"
	return ""


# =====================================================================================
# Roll outcome from the sim
# =====================================================================================

## Feeds the physics result of the pending knockbacks (GDD 10, 2026-10-26): every ball the sim
## moved lands where it stopped, with cores picked, stages revealed and ring-outs as in a roll;
## a hit costs nothing (Marko 2026-11-07: no wall damage; a ring-out costs 1 DMG). Then the match goes on.
func apply_knockback(s: GameState, o: RollOutcome) -> String:
	if s.pending_knockbacks.is_empty():
		return "no knockback waiting"
	var asked: Dictionary = {}
	# Whose doing each knockback is (a tie-break sends each side back by the other's); a ball
	# a knocked hero touched, directly or through others, is the same team's doing.
	var movers: Dictionary[String, int] = {}
	# Heroes that grew to seven hexes and knocked their neighbours out of them (_push_out_of).
	var grown := PackedStringArray()
	for k: Dictionary in s.pending_knockbacks:
		# A knocked companion (knock_companion) is a ball of the sim too: whose doing its hits are is kept; where
		# it stopped comes with the results below.
		if not str(k.get("companion", "")).is_empty():
			movers[str(k["companion"])] = JsonUtil.as_int(k.get("by_team", -1), -1)
		else:
			asked[str(k.get("hero", ""))] = JsonUtil.as_int(k.get("steps", 0))
			movers[str(k.get("hero", ""))] = JsonUtil.as_int(k.get("by_team", -1), -1)
		if not str(k.get("grown", "")).is_empty() and not grown.has(str(k["grown"])):
			grown.append(str(k["grown"]))
	s.pending_knockbacks.clear()
	var causes: Dictionary[String, int] = _causes(s, o, movers)
	var landed: Dictionary[String, bool] = {}
	_note_served(o)
	_mine_hold += 1
	for r: RollResult in o.results:
		_apply_companion_result(s, r)
		var h: HeroState = s.hero(r.ball_id)
		if h == null or h.is_ko():
			continue
		landed[h.id] = true
		var from: Vector2i = h.hex
		var by_team: int = causes.get(r.ball_id, -1)
		var was: StageState = begin_move(s, h)
		_apply_result(s, h, r, -1, asked.has(h.id))
		if asked.has(h.id):
			s.event("knockback", {"hero": h.id, "from": Hex.to_json(from), "to": Hex.to_json(h.hex),
				"steps": asked[h.id], "physics": true, "hits": r.collisions.size() + r.walls_hit})
		end_move(s, h, was, by_team)
	_mine_hold -= 1
	_apply_cores_moved(s, o)
	_resolve_mines(s, o.core_touches)
	_resolve_blades(s, o)
	# A knocked hero the table did not report at all (it never stirred) has still been knocked: a Virus Cloud it
	# stands in hurts it.
	for id: Variant in asked:
		var still: HeroState = s.hero(str(id))
		if still != null and not landed.has(still.id) and still.is_on_map():
			_enter_clouds(s, still)
	# The sim stopped someone short of a grown hero's edge (a wall behind it, another ball): it is put clear.
	for gid: String in grown:
		var g: HeroState = s.hero(gid)
		if g == null or not g.big or not g.is_on_map():
			continue
		for other: HeroState in s.heroes:
			if other != g and other.is_on_map() and not _clear_of(other, g):
				_put_clear(s, g, other)
		for c: CompanionState in s.companions:
			if Hex.distance(c.hex, g.hex) <= 1:
				_companion_clear(s, g, c)
	_unstack_companions(s)
	s.event("knockback_done", {"heroes": asked.keys()})
	_check_win(s)
	_continue(s)
	return ""


## Feeds the physics result for this turn's throws. Every result whose ball id is a hero id
## moves that hero; others are ignored.
func apply_roll(s: GameState, o: RollOutcome) -> String:
	if s.phase != GameState.PHASE_ROLL or not s.awaiting_roll:
		return "not waiting for a roll"
	var causes: Dictionary[String, int] = roll_causes(s, o)
	_note_kicks(s, o)
	_thrown = PackedStringArray()
	for r: RollResult in o.results:
		if r.thrown:
			_thrown.append(r.ball_id)
	for x: Dictionary in o.glass_hits:
		var on_glass: StageState = glass_under(s, s.hero(str(x.get("hero", ""))))
		if on_glass != null:
			break_glass(s, on_glass, "hit", str(x.get("ball", "")))
	# A thrown ball that passes through everything this turn (GHOST) is put down last, when the others lie where
	# they stopped: on a taken hex or in a wall it sits on the nearest free hex (Marko 2026-12-09).
	var ghosts: Array[RollResult] = []
	_note_served(o)
	# Mines the balls set off wait until every ball lies where it stopped.
	_mine_hold += 1
	for r: RollResult in o.results:
		_apply_companion_result(s, r)
		var h: HeroState = s.hero(r.ball_id)
		if h == null or h.is_ko():
			continue
		if r.thrown and ghost_roll(s, h):
			ghosts.append(r)
			continue
		var by_team: int = causes.get(r.ball_id, -1)
		_apply_result(s, h, r, by_team)
		# "If X rolls, this Evolution goes to the graveyard."
		if r.thrown and not h.is_ko() and has_status(s, h, "brittle"):
			remove_evolution(s, h, true)
	for r: RollResult in ghosts:
		var h: HeroState = s.hero(r.ball_id)
		if h.is_ko():
			continue
		var lands: RollResult = r
		if not r.ring_out and r.strip_entered < 0 and r.end_area == BallWorld.Area.MAP and not s.is_free(r.end_hex, h.big, h):
			lands = RollResult.from_dict(r.to_dict())
			lands.end_hex = nearest_free(s, r.end_hex, h)
		var ghost_team: int = causes.get(r.ball_id, -1)
		_apply_result(s, h, lands, ghost_team)
		if not h.is_ko() and has_status(s, h, "brittle"):
			remove_evolution(s, h, true)
	_mine_hold -= 1
	_apply_cores_moved(s, o)
	_resolve_mines(s, o.core_touches)
	_resolve_blades(s, o)
	_thrown = PackedStringArray()
	_unstack_companions(s)
	# A thrown hero that never left its start strip (too weak a throw) throws again, as if
	# nothing happened (Marko 2026-10-26): it may not stay there. The others keep where they
	# stopped and are not thrown again.
	var stuck: Array[HeroState] = []
	for r: RollResult in o.results:
		var h: HeroState = s.hero(r.ball_id)
		if h != null and r.thrown and not h.is_ko() and r.end_area == BallWorld.Area.STRIP and not r.ring_out \
				and r.strip_entered < 0 and h.zone == HeroState.ZONE_STRIP and s.active.get(h.owner, "") == h.id:
			stuck.append(h)
	if not stuck.is_empty():
		for slot: int in s.aims.keys():
			s.aims[slot] = {"skip": true}
		for h: HeroState in stuck:
			s.aims.erase(h.owner)
			s.event("roll_retry", {"hero": h.id})
		s.awaiting_roll = false
		s.pending_rolls = PackedStringArray()
		_continue(s)
		return ""
	s.awaiting_roll = false
	s.rolled = true
	s.pending_rolls = PackedStringArray()
	s.roll_offered = false
	# The ball a card threw has stopped: it leaves the map.
	if not s.extra_ball.is_empty():
		s.event("extra_ball_gone", {"ball": s.extra_ball.get("id", ""), "player": s.extra_ball.get("player", -1)})
		s.extra_ball = {}
	# The giant ball was for this throw: it is its own size again as it stops.
	_end_giants(s)
	s.event("rolled", {"moved": Array(o.moved_ids())})
	_continue(s)
	return ""


## A hero stopped on a hex (a roll, a knockback, an effect's move or swap): a face-down stage
## under it turns face up (GDD 6; Marko 2026-10-26: not only after a roll).
func arrive(s: GameState, h: HeroState, moved: bool = true) -> void:
	if h == null or not h.is_on_map():
		return
	var st: StageState = s.stage_at(h.hex)
	if st != null and st.placed and not st.revealed:
		reveal_stage(s, st, h)
	_step_on_glass(s, h)
	if moved:
		_enter_clouds(s, h)


## Why the Evolution may not go on that hero now ("" when it may), its price and where the hero stands aside.
func evolve_error(s: GameState, target: HeroState, card: CardDef) -> String:
	var hero_card: CardDef = catalog.get_card(target.card_id)
	if hero_card == null or hero_card.name != card.hero:
		return "this evolution is for %s" % card.hero
	# A hero kept at 0 HP by its form falls when that form ends: no other Evolution goes on meanwhile.
	if has_status(s, target, "undead"):
		return "this hero is held at 0 HP by its form"
	# A temporary evolution goes on any level (GDD 10, 2026-11-15); one that stays goes level by level,
	# counted without the temporary one that may sit on top.
	if card.temp_turns <= 0 and card.evo != target.evolutions.size() + 1:
		return "needs evolution level %d first" % (card.evo - 1)
	return ""


## Puts the Evolution on the hero; the card has left the hand (or the graveyard) already.
func _evolve(s: GameState, target: HeroState, card: CardDef) -> void:
	var before: CardDef = ability_card(s, target)
	# Any change of evolution on a swapped hero ends the swap first; then the evolution goes on.
	end_swap(s, target, "evolution")
	var damage: int = max_hp(s, target) - target.hp
	# Either kind takes the temporary one off first: a new temporary replaces it, an evolution that
	# stays goes on the level under it.
	if not target.temp_evo.is_empty():
		var old: String = target.temp_evo
		target.temp_evo = ""
		target.temp_until = 0
		to_grave(s, target.owner, old)
		s.event("evolution_removed", {"card": old, "hero": target.id, "temporary": true, "why": "replaced" if card.temp_turns > 0 else "evolved"})
	if card.temp_turns > 0:
		target.temp_evo = card.id
		target.temp_until = s.turn + card.temp_turns - 1
		# The form itself never kills: 1 HP at least. A form with 0 HP (Borrowed Time) keeps the hero at 0.
		target.hp = maxi(max_hp(s, target) - damage, 1 if max_hp(s, target) > 0 else 0)
		s.event("evolved", {"card": card.id, "hero": target.id, "level": target.evolutions.size(), "temporary": true, "until": target.temp_until})
		# Played in the battle the hero has just lost, it saves it from that one: the next lost battle counts.
		if has_status(s, target, "undead") and s.phase == GameState.PHASE_BATTLE and s.battle_index >= 0 and s.battle_index < s.battles.size():
			var spared: Array = JsonUtil.as_array(s.battles[s.battle_index].get("spared", []))
			spared.append(target.id)
			s.battles[s.battle_index]["spared"] = spared
	else:
		target.evolutions.append(card.id)
		target.hp = maxi(max_hp(s, target) - damage, 0)
		s.event("evolved", {"card": card.id, "hero": target.id, "level": card.evo})
	_resize(s, target)
	_drop_unfit_equipment(s, target)
	fx.arm_worn(s, target, card, before if before != ability_card(s, target) else null)


## GRAVE_EQUIP: an Equipment out of its player's graveyard goes on the hero without paying its cost ("" when it did).
func equip_from_grave(s: GameState, h: HeroState, cid: String) -> String:
	var p: PlayerState = s.player(h.owner)
	var at: int = p.graveyard.rfind(cid)
	if at < 0:
		return "that card is not in your graveyard"
	# Its colour is asked too: only what the hero could be given from the hand (Marko 2026-12-29).
	if not plays_for(s, catalog.get_card(cid), h):
		return "that hero cannot take that colour"
	# As a card played for nothing: through the hand, so all that is asked of an Equipment is asked here too.
	p.graveyard.remove_at(at)
	p.hand.append(cid)
	var err: String = play_free(s, h.owner, cid, h)
	if not err.is_empty():
		p.hand.remove_at(p.hand.rfind(cid))
		p.graveyard.insert(at, cid)
	return err


## GRAVE_EVO: an Evolution out of the graveyard goes on the hero. It is not played: nothing is paid, and nothing that
## waits for a card being played sees it.
func evolve_from_grave(s: GameState, h: HeroState, cid: String) -> void:
	var card: CardDef = catalog.get_card(cid)
	if h == null or card == null:
		return
	var grave: PackedStringArray = s.player(h.owner).graveyard
	var at: int = grave.rfind(cid)
	if at < 0 or not evolve_error(s, h, card).is_empty():
		return
	grave.remove_at(at)
	s.player(h.owner).graveyard = grave
	_evolve(s, h, card)


## GO_HOME: "Your Hero moves to your start zone. This is not a ring-out." It keeps what it has, and nobody scores. A hero
## that is only kept up while it is on the map falls (`_falls_off_map`).
func go_home(s: GameState, h: HeroState, team: int) -> void:
	if h == null or not h.is_on_map():
		return
	var was: StageState = begin_move(s, h)
	if not _falls_off_map(s, h, "home", -1):
		h.zone = HeroState.ZONE_STRIP
		h.tie_turns = 0
		h.locked_with = PackedStringArray()
		s.event("went_home", {"hero": h.id})
	end_move(s, h, was, team)


## GHOST (DQ2): this turn the hero's ball, when it is thrown, passes through the other balls and the walls and picks
## up no cores. The match scene gives it to the ball (BallBody.ghost). A knockback moves it as any other ball.
func ghost_roll(s: GameState, h: HeroState) -> bool:
	return h != null and has_status(s, h, "ghost")


## The free hex nearest to `a` for hero `h` (`a` itself when it is free): ring by ring, the first free one in a
## ring's order; `a` when the map has none.
func nearest_free(s: GameState, a: Vector2i, h: HeroState) -> Vector2i:
	if s.is_free(a, h.big, h):
		return a
	for k: int in range(1, s.settings.map_size * 2):
		for cell: Vector2i in Hex.ring(a, k):
			if s.is_free(cell, h.big, h):
				return cell
	return a


## Who moved each ball of a roll, as a team: a thrown ball its own; a ball it did not throw the
## team of a thrower whose ball touched it (directly or through other balls), another team's
## first; with no touches reported (the analytic roll) another team that threw, else its own.
func roll_causes(s: GameState, o: RollOutcome) -> Dictionary[String, int]:
	var thrown: Dictionary[String, int] = {}
	for r: RollResult in o.results:
		var h: HeroState = s.hero(r.ball_id)
		if h != null and r.thrown:
			thrown[r.ball_id] = s.team_of(h.owner)
		# A ball a card threw is its player's doing.
		elif r.thrown and r.ball_id == str(s.extra_ball.get("id", "")):
			thrown[r.ball_id] = s.team_of(JsonUtil.as_int(s.extra_ball.get("player", -1), -1))
	return _causes(s, o, thrown)


## Who moved each ball of an outcome, as a team. `movers`: the balls set going and whose doing
## each was (a thrown ball its thrower's own team, a knocked-back one the team that knocked it).
## A mover keeps its entry; any other ball takes a mover's that touched it, directly or through
## other balls, another team's first; a ball no touch leads to a mover from (none reported) takes
## another team's among all the movers, else its own.
func _causes(s: GameState, o: RollOutcome, movers: Dictionary[String, int]) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	var touch: Dictionary[String, PackedStringArray] = {}
	for r: RollResult in o.results:
		for other: String in r.collisions:
			if not touch.has(r.ball_id):
				touch[r.ball_id] = PackedStringArray()
			if not touch.has(other):
				touch[other] = PackedStringArray()
			touch[r.ball_id].append(other)
			touch[other].append(r.ball_id)
	for r: RollResult in o.results:
		var h: HeroState = s.hero(r.ball_id)
		if h == null:
			continue
		var own: int = s.team_of(h.owner)
		if movers.has(r.ball_id):
			out[r.ball_id] = movers[r.ball_id]
			continue
		var teams: Dictionary[int, bool] = {}
		var seen: Dictionary[String, bool] = {r.ball_id: true}
		var queue: PackedStringArray = PackedStringArray([r.ball_id])
		while not queue.is_empty():
			var id: String = queue[queue.size() - 1]
			queue.remove_at(queue.size() - 1)
			if movers.has(id):
				teams[movers[id]] = true
			for next: String in touch.get(id, PackedStringArray()):
				if not seen.has(next):
					seen[next] = true
					queue.append(next)
		if teams.is_empty():
			for t: int in movers.values():
				teams[t] = true
		var by: int = own
		for t: int in teams:
			if t != own:
				by = t
				break
		out[r.ball_id] = by
	return out


## One ball's stop applied to its hero; `by_team` moved it (see end_move).
func _apply_result(s: GameState, h: HeroState, r: RollResult, by_team: int = -1, knocked: bool = false) -> void:
	var was: StageState = begin_move(s, h)
	_place_result(s, h, r, knocked, by_team)
	end_move(s, h, was, by_team)


## `knocked`: the hero was knocked back; that is a move even when something stopped it where it stood.
func _place_result(s: GameState, h: HeroState, r: RollResult, knocked: bool = false, by_team: int = -1) -> void:
	# "… their ball … doesn't pick up Cores": a thrown ghost ball leaves what it rolled over where it lies.
	for cid: String in (PackedStringArray() if r.thrown and ghost_roll(s, h) else r.cores_picked):
		var c: CoreState = s.core(cid)
		if c != null and c.place == CoreState.ON_FIELD:
			pick_core(s, h, c)
		# A trap on the core knocked it out (code review 2026-11-13): it picks up nothing more and does not land.
		# It used to be put back on the map, or rung out into its start zone, with 0 HP.
		if h.is_ko():
			return
	if r.ring_out or r.strip_entered >= 0:
		ring_out(s, h, "edge" if r.ring_out else "strip", by_team)
		return
	if r.end_area == BallWorld.Area.MAP:
		# A ball nobody threw that lies where it lay has not stopped anywhere new (a Virus Cloud leaves it alone).
		# A knocked hero has moved even when a wall or a ball kept it on its hex (Marko 2026-11-30).
		var moved: bool = knocked or r.thrown or h.zone != HeroState.ZONE_MAP or h.hex != r.end_hex
		h.zone = HeroState.ZONE_MAP
		h.hex = r.end_hex
		s.event("moved", {"hero": h.id, "hex": Hex.to_json(h.hex)})
		arrive(s, h, moved)
		# Spent cores: a core it could not take (two carried already) does not stay under the ball.
		_push_cores_from_under(s, h)
	# end_area STRIP without entering the map: a weak throw, the hero stays in its zone.


## A hero that a card or an ability moved picks up the Core lying where it stopped (Marko 2026-12-21: Bruno's own
## move ended on a Core and left it there; a roll picks Cores up by touch, in the sim). Only where it stops: the
## hexes it passed are not touched. With every slot full the Core goes to the inventory and is put back at once.
func land_on_cores(s: GameState, h: HeroState) -> void:
	if h == null or not h.is_on_map():
		return
	touch_blades(s, h)
	if h.is_ko() or not h.is_on_map():
		return
	for a: Vector2i in s.footprint(h):
		var c: CoreState = s.core_at(a)
		if c != null:
			pick_core(s, h, c)
			if c.place == CoreState.IN_INVENTORY:
				_queue_core_returns(s)
		if h.is_ko() or not h.is_on_map():
			return
	_push_cores_from_under(s, h)


## `touched`: the hero's ball lies on the core or rolled over it; false when it takes it from afar (a card): the mines
## that work on the ball then do nothing, and a large one goes off round the core, not round the hero.
func pick_core(s: GameState, h: HeroState, c: CoreState, touched: bool = true) -> void:
	if not c.special.is_empty():
		_use_special_core(s, h, c)
		return
	if s.settings.spent_cores():
		_carry_core(s, h, c, touched)
		return
	var p: PlayerState = s.player(h.owner)
	if h.cores.size() < s.settings.core_slots:
		h.cores.append(c.id)
		c.place = CoreState.ON_HERO
		c.holder = h.id
		c.face_up = true
		s.event("core_activated", {"core": c.id, "hero": h.id})
		_spring_core_traps(s, h, c)
	else:
		p.inventory.append(c.id)
		c.place = CoreState.IN_INVENTORY
		c.holder = ""
		c.picked_by = h.id
		s.event("core_to_inventory", {"core": c.id, "hero": h.id})


# --- Rewind (GDD 10, JO1, 2026-11-30) ----------------------------------------------------

## "" when `h` may be put back where it was as this turn began: it was on the table then (the map or its start
## zone), it is not KO or hidden now, and it is somewhere else.
func rewind_error(s: GameState, h: HeroState) -> String:
	if h == null or h.is_ko():
		return "no hero to put back"
	if held(s, h):
		return "no card or ability can move it this turn"
	if h.is_hidden():
		return "the hero is hidden"
	var was: Dictionary = s.turn_snapshot.get(h.id, {})
	var zone: String = str(was.get("zone", ""))
	if zone != HeroState.ZONE_MAP and zone != HeroState.ZONE_STRIP:
		return "it was not on the table as the turn began"
	if zone == h.zone and (zone == HeroState.ZONE_STRIP or JsonUtil.as_hex(was.get("hex", null)) == h.hex):
		return "it has not moved this turn"
	return ""


## Puts `h` back where it was as this turn began; team `by_team` did it. On the map: on its hex, and a hero that
## stands there now makes room, on the nearest free hex (Marko 2026-11-30); only a wall put there since sends `h`
## itself to the nearest free hex. In its start zone: back there, which is not a ring-out (nothing is lost or paid).
func rewind(s: GameState, h: HeroState, by_team: int = -1) -> String:
	var err: String = rewind_error(s, h)
	if not err.is_empty():
		return err
	var was: Dictionary = s.turn_snapshot[h.id]
	var from: StageState = begin_move(s, h)
	if str(was.get("zone", "")) == HeroState.ZONE_STRIP:
		h.zone = HeroState.ZONE_STRIP
		s.event("rewound", {"hero": h.id, "zone": HeroState.ZONE_STRIP})
		end_move(s, h, from, by_team)
		return ""
	var to: Vector2i = JsonUtil.as_hex(was.get("hex", null))
	var walled: bool = false
	for cell: Vector2i in Hex.spiral(to, 1 if h.big else 0):
		if s.wall_at(cell):
			walled = true
	h.zone = HeroState.ZONE_MAP
	if walled:
		var spots: Array[Vector2i] = _nearest_free(s, to, h)
		h.hex = spots[0] if not spots.is_empty() else h.hex
	else:
		h.hex = to
		for o: HeroState in s.heroes:
			if o == h or not o.is_on_map() or not _overlap(o, h):
				continue
			var stood: StageState = begin_move(s, o)
			_make_room(s, h, o)
			end_move(s, o, stood, by_team)
	s.event("rewound", {"hero": h.id, "zone": HeroState.ZONE_MAP, "hex": Hex.to_json(h.hex)})
	_unstack_companions(s)
	arrive(s, h)
	end_move(s, h, from, by_team)
	return ""


## Whether the hexes of two heroes on the map overlap (each fills one hex, or seven when big).
func _overlap(a: HeroState, b: HeroState) -> bool:
	return Hex.distance(a.hex, b.hex) <= (1 if a.big else 0) + (1 if b.big else 0)


## `o` stands where `h` has just been put: it goes to the nearest hex free for it.
func _make_room(s: GameState, h: HeroState, o: HeroState) -> void:
	var spots: Array[Vector2i] = _nearest_free(s, o.hex, o)
	if spots.is_empty():
		return
	o.hex = _farthest(spots, h.hex, o.hex)
	s.event("moved", {"hero": o.id, "hex": Hex.to_json(o.hex), "by": "pushed", "from": h.id})
	arrive(s, o)


# --- Infected (GDD 10, JO1, 2026-11-30) --------------------------------------------------

const INFECTED: String = "infected"
## In the End phase of this turn and of the next.
const INFECTED_TURNS: int = 2
const INFECTED_DAMAGE: int = 1


## The hero becomes Infected. False when it cannot: KO, Infected already (never twice at the same time), or kept
## from it this turn ("don't become Infected this turn": a turn mod {"kind": "no_infect", "hero"}).
func infect(s: GameState, h: HeroState, by: int = -1) -> bool:
	if h == null or h.is_ko() or h.statuses.has(INFECTED) or h.statuses.has("no_infect"):
		return false
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "no_infect" and str(m.get("hero", "")) == h.id:
			return false
	h.statuses[INFECTED] = INFECTED_TURNS
	h.status_from[INFECTED] = by
	s.event("infected", {"hero": h.id})
	return true


## As the End phase starts, each Infected hero takes 1 DMG; a hero hidden in a companion takes none.
func _infection(s: GameState) -> void:
	for h: HeroState in s.heroes:
		# It hurts a hero hidden in a companion too (Marko 2026-12-01).
		if h.is_ko() or not h.statuses.has(INFECTED):
			continue
		s.event("infection", {"hero": h.id})
		hero_damage(s, h, INFECTED_DAMAGE, false, INFECTED)


# --- Stay, late draws, pairs, soft walls and stage words (GDD 10, JO1, 2026-11-30) -------

## Whether `h` is its player's activated hero and Stays this turn.
func stays(s: GameState, h: HeroState) -> bool:
	return h != null and s.active.get(h.owner, "") == h.id and s.choices.has(h.owner) and not s.choices[h.owner]


## Whether `h` is, or was, in a battle this turn (the battles the Battle phase found).
func in_a_battle(s: GameState, h: HeroState, unresolved_only: bool = false) -> bool:
	for b: Dictionary in s.battles:
		if unresolved_only and JsonUtil.as_bool(b.get("resolved", false)):
			continue
		if JsonUtil.as_strings(b.get("heroes", [])).has(h.id):
			return true
	return false


## As the End phase starts: the draws that were put off till then ("In the End Phase, if they weren't in a Battle,
## draw 2 cards": a turn mod {"kind": "late_draw", "player", "amount", "hero"}; "hero" names the one that must have
## been in no battle).
func _late_draws(s: GameState) -> void:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "late_draw":
			continue
		var must: HeroState = s.hero(str(m.get("hero", "")))
		if must != null and in_a_battle(s, must):
			continue
		draw(s, s.player(JsonUtil.as_int(m.get("player", 0))), JsonUtil.as_int(m.get("amount", 0)))


## As a battle starts: two heroes that moved together this turn (JOIN) and are both in it get the Power the card
## named, each of them.
func _pair_bonus(s: GameState, index: int) -> void:
	if index < 0 or index >= s.battles.size():
		return
	var ids: PackedStringArray = JsonUtil.as_strings(s.battles[index].get("heroes", []))
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "pair" or JsonUtil.as_bool(m.get("used", false)):
			continue
		if not ids.has(str(m.get("a", ""))) or not ids.has(str(m.get("b", ""))):
			continue
		m["used"] = true
		for id: String in [str(m.get("a", "")), str(m.get("b", ""))]:
			var h: HeroState = s.hero(id)
			if h != null and not h.is_ko():
				h.add_bonus(h.phase_bonus, "pwr", JsonUtil.as_int(m.get("pwr", 0)))
		s.event("pair_bonus", {"heroes": [m.get("a", ""), m.get("b", "")], "pwr": m.get("pwr", 0)})


## Soft Wall: the wall on `a` (or a new one put there until the end of the turn) takes the hit this turn: a ball
## that hits it stops there instead of bouncing.
func soften_wall(s: GameState, a: Vector2i) -> String:
	if not s.wall_at(a):
		if not s.map().contains(a) or s.stage_at(a) != null or not s.is_free(a, false) or s.core_at(a) != null:
			return "no wall there and no room for one"
		var w := WallState.new()
		w.id = free_wall_id(s)
		w.hexes.append(a)
		w.until_turn = s.turn
		s.walls.append(w)
		s.event("wall", {"id": w.id, "hex": Hex.to_json(a), "until": s.turn})
	s.turn_mods.append({"kind": "soft_wall", "hex": Hex.to_json(a)})
	s.event("wall_soft", {"hex": Hex.to_json(a)})
	return ""


## The id for a wall that is put down: one no wall on the map has. (The count of walls gave the same id twice once an
## earlier wall had gone, and a ball that hit both took them for one wall: one hit instead of two.)
func free_wall_id(s: GameState) -> String:
	var last: int = 0
	for w: WallState in s.walls:
		last = maxi(last, w.id.get_slice(":", 1).to_int())
	return "wall:%d" % (last + 1)


## The wall hexes that are soft this turn.
func soft_walls(s: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "soft_wall":
			out.append(JsonUtil.as_hex(m.get("hex", null)))
	return out


## Walls put down until the end of this turn are gone.
func _expire_walls(s: GameState) -> void:
	for i: int in range(s.walls.size() - 1, -1, -1):
		var w: WallState = s.walls[i]
		if w.until_turn >= 0 and s.turn >= w.until_turn:
			s.event("wall_gone", {"id": w.id})
			s.walls.remove_at(i)


## What a stage's card says with one of the stage words (SILENCE, KB_BONUS, KO_DRAW) for a hero standing on it:
## the number it names, 1 for a word without one, 0 when the hero is on no such stage.
func stage_word(s: GameState, h: HeroState, verb: String) -> int:
	var st: StageState = stage_under(s, h)
	var card: CardDef = catalog.get_card(st.card_id) if st != null else null
	var e: FxEffect = _effect_with(card, verb) if card != null else null
	if e == null:
		return 0
	for a: Dictionary in e.actions:
		if str(a["verb"]) == verb:
			var args: PackedStringArray = a["args"]
			return args[0].to_int() if not args.is_empty() else 1
	return 0


## Whether that stage word has the extra word `word` (KO_DRAW 3 EACH).
func stage_says(s: GameState, h: HeroState, verb: String, word: String) -> bool:
	var st: StageState = stage_under(s, h)
	var card: CardDef = catalog.get_card(st.card_id) if st != null else null
	var e: FxEffect = _effect_with(card, verb) if card != null else null
	return e != null and e.actions.any(func(a: Dictionary) -> bool: return str(a["verb"]) == verb and JsonUtil.as_strings(a["args"]).has(word))


# --- bad effects (GDD 10, JO1, 2026-11-30) -----------------------------------------------

## Statuses that are bad effects when an opponent put them on: they hurt or limit a hero over time.
const BAD_STATUSES: Array[String] = ["infected", "no_roll", "held", "no_claim", "no_energy", "no_battle", "stun", "doomed", "no_cards"]


## Takes every bad effect an opponent's card or ability put on `h` off: the statuses above and half speed. What its
## own side put on stays (Zipper Hideout's "can't put Energy into a Stage" is the card's price), and so do things on
## the map (walls, Zippers, Virus Clouds). Returns what went.
func cleanse(s: GameState, h: HeroState) -> PackedStringArray:
	var gone := PackedStringArray()
	if h == null or h.is_ko():
		return gone
	var mine: int = s.team_of(h.owner)
	for name: String in BAD_STATUSES:
		if not h.statuses.has(name):
			continue
		var by: int = h.status_from.get(name, -1)
		if by >= 0 and s.team_of(by) == mine:
			continue
		h.statuses.erase(name)
		h.status_from.erase(name)
		if name == "stun":
			h.stun_by = ""
		gone.append(name)
	for i: int in range(s.turn_mods.size() - 1, -1, -1):
		var m: Dictionary = s.turn_mods[i]
		if str(m.get("kind", "")) != "half_speed" or str(m.get("hero", "")) != h.id:
			continue
		var slowed_by: int = JsonUtil.as_int(m.get("by", -1), -1)
		if slowed_by >= 0 and s.team_of(slowed_by) == mine:
			continue
		s.turn_mods.remove_at(i)
		gone.append("half_speed")
	for i: int in range(s.lasting.size() - 1, -1, -1):
		var mark: Dictionary = s.lasting[i]
		if str(mark.get("kind", "")) == "mark" and str(mark.get("hero", "")) == h.id and s.team_of(JsonUtil.as_int(mark.get("by", 0))) != mine:
			s.lasting.remove_at(i)
			gone.append("mark")
	s.event("cleansed", {"hero": h.id, "gone": Array(gone)})
	return gone


# --- Virus Cloud (GDD 10, JO1, 2026-11-30) -----------------------------------------------

const CLOUD_DAMAGE: int = 2


## "" when a Virus Cloud may be put with its centre on `a`: an empty hex of the map.
func cloud_spot_error(s: GameState, a: Vector2i) -> String:
	if not s.map().contains(a):
		return "not on the map"
	if not s.is_free(a, false) or s.core_at(a) != null:
		return "hex is taken"
	return ""


## Player `slot`'s Virus Cloud, placed by hero `hero_id`: the hex and the six round it, until the end of the next
## turn. One per player: a new one takes the old one off. Heroes already standing in it take nothing until they
## move (Marko 2026-11-30).
func place_cloud(s: GameState, slot: int, a: Vector2i, hero_id: String = "") -> String:
	var err: String = cloud_spot_error(s, a)
	if not err.is_empty():
		return err
	for i: int in range(s.clouds.size() - 1, -1, -1):
		if JsonUtil.as_int(s.clouds[i].get("player", -1)) == slot:
			s.event("cloud_gone", {"player": slot, "hex": s.clouds[i].get("hex", null), "why": "replaced"})
			s.clouds.remove_at(i)
	s.clouds.append({"player": slot, "hero": hero_id, "hex": Hex.to_json(a), "until": s.turn + 1})
	s.event("cloud_placed", {"player": slot, "hero": hero_id, "hex": Hex.to_json(a), "until": s.turn + 1})
	return ""


## The hexes of every Virus Cloud on the map (a hex under two clouds is there twice).
func cloud_cells(s: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Dictionary in s.clouds:
		out.append_array(Hex.spiral(JsonUtil.as_hex(c.get("hex", null)), 1))
	return out


## How many Virus Clouds `h` stands in (any of its hexes in the cloud's seven).
func clouds_over(s: GameState, h: HeroState) -> int:
	if h == null or not h.is_on_map():
		return 0
	var n: int = 0
	for c: Dictionary in s.clouds:
		if Hex.distance(JsonUtil.as_hex(c.get("hex", null)), h.hex) <= (2 if h.big else 1):
			n += 1
	return n


## A hero that stopped (after a roll, a knockback or a move) in a Virus Cloud takes 2 DMG for each, friendly or not.
func _enter_clouds(s: GameState, h: HeroState) -> void:
	for _i: int in clouds_over(s, h):
		if h.is_ko():
			return
		s.event("cloud_hit", {"hero": h.id})
		hero_damage(s, h, CLOUD_DAMAGE, false, "cloud")


## While a hero's own Virus Cloud is on the map, that hero's ability does not work ("While Fugo's Virus Cloud is on
## the map, his ability doesn't work"): its card is no source of effects meanwhile (FxRuntime.sources).
func ability_off(s: GameState, h: HeroState) -> bool:
	for c: Dictionary in s.clouds:
		if str(c.get("hero", "")) == h.id:
			return true
	# "In a Battle on this Stage, Heroes' abilities don't work" (SILENCE on the stage's card).
	if s.phase == GameState.PHASE_BATTLE and h.is_on_map() and in_a_battle(s, h, true) and stage_word(s, h, "SILENCE") > 0:
		return true
	return false


## Clouds whose last turn this was are gone.
func _expire_clouds(s: GameState) -> void:
	for i: int in range(s.clouds.size() - 1, -1, -1):
		if s.turn >= JsonUtil.as_int(s.clouds[i].get("until", 0)):
			s.event("cloud_gone", {"player": s.clouds[i].get("player", -1), "hex": s.clouds[i].get("hex", null), "why": "expired"})
			s.clouds.remove_at(i)


# --- Kick (GDD 10, JO1, 2026-11-30) --------------------------------------------------------

## The most a kick turns a rolling ball, either way, in degrees.
const KICK_MAX_DEG: float = 30.0


## This turn hero `h`'s ball may be kicked once while it rolls: held, turned by up to KICK_MAX_DEG and let go, at the
## speed it has. A turn mod {"kind": "kick", "hero"}; the table (the match scene on the host) does the kick, and
## the roll's result says it happened.
func allow_kick(s: GameState, h: HeroState) -> void:
	if h == null or h.is_ko() or can_kick(s, h):
		return
	s.turn_mods.append({"kind": "kick", "hero": h.id})
	s.event("kick_ready", {"hero": h.id})


func can_kick(s: GameState, h: HeroState) -> bool:
	if h == null:
		return false
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "kick" and str(m.get("hero", "")) == h.id:
			return true
	return false


## The roll's results say whose ball was kicked: that hero's kick is used up.
func _note_kicks(s: GameState, o: RollOutcome) -> void:
	for r: RollResult in o.results:
		if not r.kicked:
			continue
		for i: int in s.turn_mods.size():
			var m: Dictionary = s.turn_mods[i]
			if str(m.get("kind", "")) == "kick" and str(m.get("hero", "")) == r.ball_id:
				s.turn_mods.remove_at(i)
				s.event("kicked", {"hero": r.ball_id, "deg": snappedf(r.kick_deg, 0.1)})
				break


# --- Seeing the aim (GDD 10, JO1, 2026-11-30) --------------------------------------------

## This turn player `slot` sees where the opponent's heroes aim before launching.
func reveal_aims(s: GameState, slot: int) -> void:
	if s.aim_peek.has(slot):
		return
	s.aim_peek.append(slot)
	s.event("aims_peek", {"player": slot, "cancelled": not sees_aims(s, slot)})


## Whether player `slot` sees the other side's aims this turn: it played the card, and nobody on another team did.
## Two opposing ones cancel and nobody sees anything (Marko 2026-11-30).
func sees_aims(s: GameState, slot: int) -> bool:
	if not s.aim_peek.has(slot):
		return false
	for other: int in s.aim_peek:
		if s.team_of(other) != s.team_of(slot):
			return false
	return true


## A player that sees the aims aims last: true while a hero of another team still has to aim.
func aim_wait(s: GameState, slot: int) -> bool:
	if not sees_aims(s, slot):
		return false
	for h: HeroState in _rollers(s):
		if s.team_of(h.owner) != s.team_of(slot) and not s.aims.has(h.owner):
			return true
	return false


## Whether player `slot` has to aim now: its hero rolls, it has not aimed, and it is not waiting for the others' aims
## nor for a choice (a hero that may walk instead, DQ2).
func must_aim(s: GameState, slot: int) -> bool:
	return s.phase == GameState.PHASE_ROLL and s.choices.get(slot, false) and not s.aims.has(slot) \
			and s.active_hero(slot) != null and not aim_wait(s, slot) and s.pending.is_empty() and _rollers(s).has(s.active_hero(slot))


# --- Half speed (GDD 10, JO1, 2026-11-30) ------------------------------------------------

## "Their ball moves at half speed": at half the speed and half the slow-down it goes half as far.
const HALF_PACE: float = 0.5


## This turn hero `h`'s ball moves at half speed: every move of it, a roll and a knockback alike, goes half as far
## (Marko 2026-11-30). A turn mod {"kind": "half_speed", "hero"}; once is enough.
func slow_hero(s: GameState, h: HeroState, by: int = -1) -> void:
	if h == null or h.is_ko() or pace(s, h) < 1.0:
		return
	s.turn_mods.append({"kind": "half_speed", "hero": h.id, "by": by})
	s.event("slowed", {"hero": h.id})


## The pace of a hero's ball this turn: 1, or HALF_PACE while it moves at half speed. The match scene gives it to
## the ball (BallBody.pace) and the bot previews its throws with it.
func pace(s: GameState, h: HeroState) -> float:
	if h == null:
		return 1.0
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "half_speed" and str(m.get("hero", "")) == h.id:
			return HALF_PACE
	return 1.0


## This turn hero `h`'s ball sways as it rolls ("This turn, your Hero's ball sways as it rolls."). A turn mod
## {"kind": "sway", "hero"}; the match scene gives it to the ball (BallBody.sway).
func sway_hero(s: GameState, h: HeroState, by: int = -1) -> void:
	if h == null or h.is_ko() or sways(s, h):
		return
	s.turn_mods.append({"kind": "sway", "hero": h.id, "by": by})
	s.event("swaying", {"hero": h.id})


func sways(s: GameState, h: HeroState) -> bool:
	if h == null:
		return false
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "sway" and str(m.get("hero", "")) == h.id:
			return true
	return false


## "After your Hero's roll, roll X from their space." The player throws one more ball, of weight `wt`, from where its
## activated hero lies: it aims as for a throw, and the table rolls a ball with the id in GameState.extra_ball. Only
## that ball is thrown; it is no hero, so it takes no cores and nothing is applied to it, and it is gone as it stops.
func roll_extra_ball(s: GameState, slot: int, wt: int, card: String) -> String:
	if s.phase != GameState.PHASE_ROLL or not s.rolled:
		return "only in the Roll phase after the roll"
	var h: HeroState = s.active_hero(slot)
	if h == null or not h.is_on_map():
		return "needs a hero on the map"
	s.rolled = false
	for other: int in s.aims.keys():
		s.aims[other] = {"skip": true}
	s.aims.erase(slot)
	s.choices[slot] = true
	s.extra_ball = {"id": "extra:%d" % slot, "player": slot, "hero": h.id, "wt": wt, "card": card}
	s.pending_rolls = PackedStringArray([str(s.extra_ball["id"])])
	# The other offers of this stop fall away; everyone gets a new one when the ball stops.
	s.pending = s.pending.filter(func(d: Dictionary) -> bool: return str(d.get("type", "")) != DECISION_ROLL_OFFER)
	s.roll_offered = false
	s.event("extra_ball", {"hero": h.id, "player": slot, "wt": wt, "card": card})
	return ""


# --- a leap in place of the throw (the card rework of 2026-12-26) ----------------------------------------
# "Roll Phase: Instead of rolling, your Hero lands on an empty space up to n spaces away." The card is picked where
# an aim goes, in secret like a walk (aim {leap: hex, card: id}), and is played and paid as the throws go off.

## The card's LEAP line ("" args when it has none): [reach, knockback] and, when it hurts, the DMG.
func _leap_of(card: CardDef) -> PackedStringArray:
	if card != null:
		for e: FxEffect in card.effects_when("ROLL"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) == "LEAP":
					return a["args"]
	return PackedStringArray()


## The hexes `h` may land on with a leap of `reach`: free of heroes, walls and companions. A core there is sent
## flying (leap); one in its crystal, a meal and a Ladybug are not landed on.
func leap_hexes(s: GameState, h: HeroState, reach: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if h == null or not h.is_on_map():
		return out
	for a: Vector2i in s.map().cells():
		var far: int = Hex.distance(a, h.hex)
		if far >= 1 and far <= reach and s.is_free(a, h.big, h):
			if not Hex.spiral(a, 1 if h.big else 0).any(func(x: Vector2i) -> bool: return s.core_at(x) != null and (s.core_at(x).locked or not s.core_at(x).special.is_empty())):
				out.append(a)
	return out


## The leaps the player may take in place of its hero's throw now: [{"card": id, "hexes": [...]}], one for each
## card in its hand that says so, fits the activated hero and can be paid.
func leap_options(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: PlayerState = s.player(slot)
	var h: HeroState = s.active_hero(slot)
	if p == null or h == null or s.phase != GameState.PHASE_ROLL or s.rolled or s.awaiting_roll or not s.choices.get(slot, false) or not s.extra_ball.is_empty() \
			or not _rollers(s).has(h) or s.only_pass.has(slot):
		return out
	var seen: PackedStringArray = PackedStringArray()
	for cid: String in p.playable_cards():
		var card: CardDef = catalog.get_card(cid)
		var leap: PackedStringArray = _leap_of(card)
		if leap.is_empty() or seen.has(cid) or not card.is_ready() or not playable_heroes(s, slot, card).has(h) or card_cost(s, p, card, h) > p.energy:
			continue
		seen.append(cid)
		var hexes: Array[Vector2i] = leap_hexes(s, h, leap[0].to_int())
		if not hexes.is_empty():
			out.append({"card": cid, "kb": leap[1].to_int(), "dmg": leap[2].to_int() if leap.size() > 2 else 0, "hexes": hexes.map(func(a: Vector2i) -> Variant: return Hex.to_json(a))})
	return out


## Hero `h` lands on `to` (the nearest free hex when it was taken meanwhile); every hero next to it there, its own
## side's too, takes `dmg` DMG and is knocked back `kb` hexes, away from it (one the hit KOs is not). It picks up nothing: a core it lands on flies `kb` hexes in a
## random direction (Marko 2026-12-27), as one knocked off a hero does.
func leap(s: GameState, h: HeroState, to: Vector2i, kb: int, by_team: int, dmg: int = 0, card: String = "") -> void:
	to = _walk_end(s, h, to)
	if to != h.hex:
		var from: StageState = begin_move(s, h)
		s.event("leapt", {"hero": h.id, "from": Hex.to_json(h.hex), "to": Hex.to_json(to)})
		h.hex = to
		s.event("moved", {"hero": h.id, "hex": Hex.to_json(to), "by": "leap"})
		for a: Vector2i in s.footprint(h):
			_kick_core(s, h, s.core_at(a), kb)
		arrive(s, h)
		end_move(s, h, from, by_team)
	if h.is_ko() or not h.is_on_map():
		return
	var near: Array[HeroState] = []
	for o: HeroState in s.heroes:
		if o != h and o.is_on_map() and not o.is_hidden() and Hex.distance(o.hex, h.hex) - (1 if o.big else 0) - (1 if h.big else 0) <= 1:
			near.append(o)
	for o: HeroState in near:
		hero_damage(s, o, dmg, false, h.id, card, by_team)
	for o: HeroState in near:
		knockback(s, o, Hex.direction_towards(h.hex, o.hex), kb, by_team)


## Core `c` under hero `h`, which has just landed on it, flies `steps` hexes in a random direction.
func _kick_core(s: GameState, h: HeroState, c: CoreState, steps: int) -> void:
	if c == null or c.locked or not c.special.is_empty():
		return
	var up: bool = c.face_up
	var f: Dictionary = _core_flight(s, h, c.hex, s.random_int(6), steps, s.settings.spent_cores())
	s.event("core_kicked", {"core": c.id, "hero": h.id, "path": f["path"]})
	_core_comes_down(s, c, f, "leap")
	# A worn core lies face down until it is taken.
	if not s.settings.spent_cores():
		c.face_up = up


# --- Zipper (GDD 10, JO1, 2026-11-30) ----------------------------------------------------

## "" when a Zipper may be put on `a`: an empty hex of the map (the start zones are not part of it), not on a stage.
func zipper_spot_error(s: GameState, a: Vector2i) -> String:
	if not s.map().contains(a):
		return "not on the map"
	if not s.is_free(a, false) or s.core_at(a) != null:
		return "hex is taken"
	if s.stage_at(a) != null:
		return "not on a stage"
	return ""


## Player `slot`'s pair of Zippers, placed by hero `hero_id` on `a` and `b`: a ball that enters one comes out of the
## other, keeping its speed and direction. One pair per player: a new pair takes the old one off. They stay until
## the hero that placed them is KO'd.
func place_zippers(s: GameState, slot: int, hero_id: String, a: Vector2i, b: Vector2i) -> String:
	if a == b:
		return "needs two hexes"
	for x: Vector2i in [a, b]:
		var err: String = zipper_spot_error(s, x)
		if not err.is_empty():
			return err
	for i: int in range(s.zippers.size() - 1, -1, -1):
		if JsonUtil.as_int(s.zippers[i].get("player", -1)) == slot:
			s.event("zippers_gone", {"player": slot, "why": "replaced"})
			s.zippers.remove_at(i)
	s.zippers.append({"player": slot, "hero": hero_id, "a": Hex.to_json(a), "b": Hex.to_json(b)})
	s.event("zippers_placed", {"player": slot, "hero": hero_id, "a": Hex.to_json(a), "b": Hex.to_json(b)})
	return ""


## Every Zipper hex and the hex its ball comes out of.
func zipper_links(s: GameState) -> Dictionary[Vector2i, Vector2i]:
	var out: Dictionary[Vector2i, Vector2i] = {}
	for z: Dictionary in s.zippers:
		var a: Vector2i = JsonUtil.as_hex(z.get("a", null))
		var b: Vector2i = JsonUtil.as_hex(z.get("b", null))
		out[a] = b
		out[b] = a
	return out


## The Zippers of a hero that was KO'd go with it.
func _drop_zippers_of(s: GameState, h: HeroState) -> void:
	for i: int in range(s.zippers.size() - 1, -1, -1):
		if str(s.zippers[i].get("hero", "")) == h.id:
			s.event("zippers_gone", {"player": s.zippers[i].get("player", -1), "why": "ko"})
			s.zippers.remove_at(i)


# --- special cores (GDD 10, JO1, 2026-11-30) -------------------------------------------

## Heal of a Ladybug Core.
const LADYBUG_HEAL: int = 2
## An Arrow Core lands at least this far from every hero.
const ARROW_GAP: int = 4


## "" when a special core may be put on `a`: an empty hex of the map, not on a stage.
func special_core_spot_error(s: GameState, a: Vector2i) -> String:
	if not s.map().contains(a):
		return "not on the map"
	return _core_spot_error(s, null, a, -1)


## Puts a special core (CoreState.LADYBUG or ARROW) on `a`, face up. Returns it, or null when the hex will not do.
func place_special_core(s: GameState, kind: String, a: Vector2i) -> CoreState:
	if kind != CoreState.LADYBUG and kind != CoreState.ARROW:
		return null
	if not special_core_spot_error(s, a).is_empty():
		return null
	s.specials_made += 1
	var c := CoreState.new()
	c.id = "special:%d" % s.specials_made
	c.special = kind
	c.owner = -1
	c.place = CoreState.ON_FIELD
	c.hex = a
	c.face_up = true
	s.cores.append(c)
	s.event("special_core_placed", {"core": c.id, "kind": kind, "hex": Hex.to_json(a)})
	return c


## The Arrow Core's hex: a random empty hex at least ARROW_GAP from every hero, not on a stage (the start zones
## are not part of the map); with none that far, one of those farthest from all heroes. Null position: (-1, -1)
## as "found" false.
func arrow_core_spot(s: GameState) -> Dictionary:
	var far: Array[Vector2i] = []
	var best: Array[Vector2i] = []
	var best_d: int = -1
	for a: Vector2i in s.map().cells():
		if not special_core_spot_error(s, a).is_empty():
			continue
		var d: int = 1 << 20
		for h: HeroState in s.heroes:
			if h.is_on_map():
				d = mini(d, Hex.distance(a, h.hex) - (1 if h.big else 0))
		if d >= ARROW_GAP:
			far.append(a)
		if d > best_d:
			best_d = d
			best = [a]
		elif d == best_d:
			best.append(a)
	var pool: Array[Vector2i] = far if not far.is_empty() else best
	if pool.is_empty():
		return {"found": false}
	return {"found": true, "hex": pool[s.random_int(pool.size())]}


## Places the Arrow Core (Silver Chariot Requiem). One at a time on the table: one that lies there already is taken
## off, and the new one lands on a hex drawn anew (Marko 2026-11-30). Returns it, or null with no free hex.
func place_arrow_core(s: GameState) -> CoreState:
	for i: int in range(s.cores.size() - 1, -1, -1):
		var old: CoreState = s.cores[i]
		if old.special == CoreState.ARROW and old.place == CoreState.ON_FIELD:
			s.cores.remove_at(i)
			old.place = CoreState.UNPLACED
			s.event("special_core_gone", {"core": old.id, "kind": old.special, "hex": Hex.to_json(old.hex), "why": "replaced"})
	var spot: Dictionary = arrow_core_spot(s)
	if not JsonUtil.as_bool(spot.get("found", false)):
		return null
	var at: Vector2i = spot["hex"]
	return place_special_core(s, CoreState.ARROW, at)


# --- meals (GDD 10, 2026-12-26) -------------------------------------------------------------------------
# A cook's cards put meals on the table: special cores. Whoever touches one first eats it, friend or foe. The cook
# does not eat: when it touches a meal, the nearest friendly hero in its Range gets it; with nobody near the meal
# stays where it is. A player has MEAL_CAP meals on the table at most.

const MEAL_CAP: int = 2
const MEAL_HEAL: int = 2
const MEAL_POWER: int = 1000


## What the table saw of meals in this roll: who got each meal its cook touched ("to" of a core touch).
func _note_served(o: RollOutcome) -> void:
	_served.clear()
	for t: Dictionary in o.core_touches:
		if t.has("to"):
			_served[str(t.get("core", ""))] = [str(t["to"])]


## The meals on the table that heroes of `slot` cooked.
func meals_of(s: GameState, slot: int) -> Array[CoreState]:
	var out: Array[CoreState] = []
	for c: CoreState in s.cores:
		if c.is_meal() and c.place == CoreState.ON_FIELD and c.owner == slot:
			out.append(c)
	return out


## The empty hexes in the cook's Range a meal may be put on.
func meal_spots(s: GameState, cook: HeroState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if cook == null or not cook.is_on_map():
		return out
	for a: Vector2i in s.map().cells():
		if special_core_spot_error(s, a).is_empty() and reaches_hex(s, cook, a):
			out.append(a)
	return out


## Puts a meal of `kind` on `a`. Null when the hex will not do or its player has MEAL_CAP meals lying already.
func place_meal(s: GameState, cook: HeroState, kind: String, a: Vector2i) -> CoreState:
	if cook == null or not CoreState.MEALS.has(kind) or meals_of(s, cook.owner).size() >= MEAL_CAP or not meal_spots(s, cook).has(a):
		return null
	s.specials_made += 1
	var c := CoreState.new()
	c.id = "special:%d" % s.specials_made
	c.special = kind
	c.owner = cook.owner
	c.cook = cook.id
	c.place = CoreState.ON_FIELD
	c.hex = a
	c.face_up = true
	s.cores.append(c)
	s.event("meal_placed", {"core": c.id, "kind": kind, "hex": Hex.to_json(a), "cook": cook.id, "player": cook.owner})
	return c


## A random meal on a random empty hex in the cook's Range (null: no room for one).
func random_meal(s: GameState, cook: HeroState) -> CoreState:
	var spots: Array[Vector2i] = meal_spots(s, cook)
	if spots.is_empty() or meals_of(s, cook.owner).size() >= MEAL_CAP:
		return null
	var kind: String = CoreState.MEALS[s.random_int(CoreState.MEALS.size())]
	return place_meal(s, cook, kind, spots[s.random_int(spots.size())])


## Who gets the meal its cook has just touched: the nearest friendly hero in the cook's Range, null when there is
## none. `near`: what the table saw as the ball touched it (the friendly balls in Range, nearest first); without it
## the heroes are judged where they lie now, and of two as near the one with less HP eats.
func meal_guest(s: GameState, cook: HeroState, near: Array = []) -> HeroState:
	for id: Variant in near:
		var seen: HeroState = s.hero(str(id))
		if seen != null and seen != cook and seen.owner == cook.owner and not seen.is_ko():
			return seen
	if not near.is_empty() or not cook.is_on_map():
		return null
	var best: HeroState = null
	for h: HeroState in s.heroes_of(cook.owner):
		if h == cook or not h.is_on_map() or h.is_hidden() or not in_range(s, cook, h):
			continue
		if best == null or Hex.distance(cook.hex, h.hex) < Hex.distance(cook.hex, best.hex) \
				or (Hex.distance(cook.hex, h.hex) == Hex.distance(cook.hex, best.hex) and h.hp < best.hp):
			best = h
	return best


## The friendly heroes a cook could serve and how far it reaches, for the table (it knows where the balls are as
## the cook's ball touches the meal): {"friends": [hero ids], "reach": hexes}.
func meal_service(s: GameState, cook: HeroState) -> Dictionary:
	var friends: Array = []
	for h: HeroState in s.heroes_of(cook.owner):
		if h != cook and h.is_on_map() and not h.is_hidden():
			friends.append(h.id)
	return {"friends": friends, "reach": stat(s, cook, "rng")}


## Hero `h` touched meal `c`. Its cook serves it (false when nobody is near: the meal stays); anyone else eats it.
func _take_meal(s: GameState, h: HeroState, c: CoreState) -> bool:
	var eater: HeroState = h
	if c.cook == h.id:
		eater = meal_guest(s, h, JsonUtil.as_array(_served.get(c.id, [])))
		if eater == null:
			s.event("meal_left", {"core": c.id, "kind": c.special, "cook": h.id, "hex": Hex.to_json(c.hex)})
			return false
		s.event("meal_served", {"core": c.id, "kind": c.special, "cook": h.id, "hero": eater.id})
	s.cores.erase(c)
	c.place = CoreState.UNPLACED
	s.event("meal_eaten", {"core": c.id, "kind": c.special, "hero": eater.id, "cook": c.cook, "hex": Hex.to_json(c.hex), "served": eater != h})
	match c.special:
		CoreState.MEAT:
			var had: int = eater.hp
			heal(s, eater, MEAL_HEAL)
			note_heal(s, eater, had, {"by": "meal"})
		CoreState.CURRY:
			eater.add_bonus(eater.turn_bonus, "pwr", MEAL_POWER)
			s.event("buff", {"hero": eater.id, "stat": "pwr", "amount": MEAL_POWER, "by": "meal"})
		CoreState.DESSERT:
			draw(s, s.player(eater.owner), 1)
	# A trap on it springs on the hero that got the meal, as on any core.
	_spring_core_traps(s, eater, c)
	return true


## A hero picked up (or an effect activated) a special core: it does its one thing and is removed. It takes no slot
## and never goes to the inventory. A trap on it (Life Giver) springs like on any core.
func _use_special_core(s: GameState, h: HeroState, c: CoreState) -> void:
	if c.is_meal():
		_take_meal(s, h, c)
		return
	var was: String = c.special
	s.event("special_core_used", {"core": c.id, "kind": was, "hero": h.id, "hex": Hex.to_json(c.hex), "turned": c.turned})
	if c.turned:
		# A core of the table that a card turned into this one: it is itself again and lands somewhere, as a spent one.
		c.special = ""
		c.turned = false
		fling_core(s, c, "turned_back")
	else:
		s.cores.erase(c)
		c.place = CoreState.UNPLACED
	match was:
		CoreState.LADYBUG:
			var had: int = h.hp
			heal(s, h, LADYBUG_HEAL)
			note_heal(s, h, had, {"by": "ladybug"})
		CoreState.ARROW:
			end_all_swaps(s, "arrow")
	_spring_core_traps(s, h, c)


## "" when a card may turn core `c` into a special one: an ordinary core lying free on the table (not one of
## Bochet's, not a special one already, not in its crystal).
func turn_core_error(c: CoreState) -> String:
	if c == null or c.place != CoreState.ON_FIELD or c.locked or not c.special.is_empty() or c.is_bochet():
		return "that core cannot be turned"
	return ""


## Core `c` becomes a special core of `kind` where it lies. The first hero to touch it uses it; the core underneath
## then comes back onto the table. Mines under it stay under it.
func turn_core(s: GameState, c: CoreState, kind: String) -> String:
	var err: String = turn_core_error(c)
	if not err.is_empty():
		return err
	c.special = kind
	c.turned = true
	c.face_up = true
	s.event("core_turned", {"core": c.id, "kind": kind, "hex": Hex.to_json(c.hex)})
	return ""


# --- swap bodies (GDD 10, JO1, 2026-11-30) ----------------------------------------------

## "" when `a` and `b` may swap bodies: two different heroes on the map, neither in a temporary evolution, and
## neither already in a swapped body (no chains, Marko 2026-11-30).
func swap_bodies_error(_s: GameState, a: HeroState, b: HeroState) -> String:
	if a == null or b == null or a == b:
		return "needs two heroes"
	for h: HeroState in [a, b]:
		if not h.is_on_map():
			return "hero is not on the map"
		if not h.temp_evo.is_empty():
			return "a hero in a temporary evolution cannot swap"
		if not h.swap_with.is_empty():
			return "that hero is already in a swapped body"
	return ""


## The two heroes swap HP, DMG, Power, Range, Knockback and weight: each has the numbers of the other's card (its
## top evolution's, when it has one). Abilities, traits, equipment, evolutions and cores stay with the hero, and so
## do the bonuses they give. Damage stays with the body: a body that had taken 3 has taken 3 for whoever is in it.
## The swap itself never takes the last HP. Lasts until the Arrow Core is picked up, or until an evolution of
## either hero changes.
func swap_bodies(s: GameState, a: HeroState, b: HeroState) -> String:
	var err: String = swap_bodies_error(s, a, b)
	if not err.is_empty():
		return err
	var hurt_a: int = max_hp(s, a) - a.hp
	var hurt_b: int = max_hp(s, b) - b.hp
	var card_a: CardDef = stat_card(a)
	var card_b: CardDef = stat_card(b)
	var wt_a: int = weight(a)
	var wt_b: int = weight(b)
	a.swap_with = b.id
	a.body_card = card_b.id if card_b != null else ""
	a.body_wt = wt_b
	b.swap_with = a.id
	b.body_card = card_a.id if card_a != null else ""
	b.body_wt = wt_a
	a.hp = clampi(max_hp(s, a) - hurt_b, 1, max_hp(s, a))
	b.hp = clampi(max_hp(s, b) - hurt_a, 1, max_hp(s, b))
	s.event("bodies_swapped", {"a": a.id, "b": b.id, "hp_a": a.hp, "hp_b": b.hp})
	_resize(s, a)
	_resize(s, b)
	return ""


## Ends `h`'s body swap: both heroes are back in their own bodies, each body with the damage it had taken while the
## other wore it (1 HP at least). When the other hero is KO, `h` goes back to its own numbers with the damage it
## carries (an assumption: nothing was agreed for a swap one hero does not live through). `why`: arrow | evolution | ko.
func end_swap(s: GameState, h: HeroState, why: String) -> void:
	if h == null or h.swap_with.is_empty():
		return
	var o: HeroState = s.hero(h.swap_with)
	var hurt_h: int = max_hp(s, h) - h.hp
	var hurt_o: int = max_hp(s, o) - o.hp if o != null else 0
	var both: bool = o != null and not o.is_ko() and not h.is_ko()
	for x: HeroState in [h, o]:
		if x != null:
			x.swap_with = ""
			x.body_card = ""
			x.body_wt = 0
	if both:
		# The body h wore is o's, and the other way round.
		o.hp = clampi(max_hp(s, o) - hurt_h, 1, max_hp(s, o))
		h.hp = clampi(max_hp(s, h) - hurt_o, 1, max_hp(s, h))
	else:
		if not h.is_ko():
			h.hp = clampi(max_hp(s, h) - hurt_h, 1, max_hp(s, h))
		if o != null and not o.is_ko():
			o.hp = clampi(max_hp(s, o) - hurt_o, 1, max_hp(s, o))
	s.event("bodies_back", {"a": h.id, "b": o.id if o != null else "", "why": why})
	for x: HeroState in [h, o]:
		if x != null and not x.is_ko():
			_resize(s, x)


## Every body swap on the table ends (the Arrow Core).
func end_all_swaps(s: GameState, why: String) -> void:
	for h: HeroState in s.heroes:
		if not h.swap_with.is_empty():
			end_swap(s, h, why)


## The card whose numbers (HP, DMG, Power, Range, Knockback) the hero has: its body's while it is swapped, else its own.
func body_card(h: HeroState) -> CardDef:
	if not h.body_card.is_empty():
		var c: CardDef = catalog.get_card(h.body_card)
		if c != null:
			return c
	return stat_card(h)


## TRAP_CORE: an enemy of the trap's player activating that core this turn takes damage.
func _spring_core_traps(s: GameState, h: HeroState, c: CoreState) -> void:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "core_trap" or str(m.get("core", "")) != c.id:
			continue
		if s.team_of(JsonUtil.as_int(m.get("player", -1))) == s.team_of(h.owner):
			continue
		s.event("core_trap", {"core": c.id, "hero": h.id})
		hero_damage(s, h, JsonUtil.as_int(m.get("amount", 0)), false, "trap")


## "" when an effect may move core `c` onto `a` (free hex, not on a stage).
func core_move_error(s: GameState, c: CoreState, a: Vector2i) -> String:
	if not s.map().contains(a):
		return "not on the map"
	return _core_spot_error(s, c, a, -1)


## "Cards and abilities can't move them this turn" (STATUS … HELD): a battle's knockback still does.
func held(s: GameState, h: HeroState) -> bool:
	return h != null and has_status(s, h, "held")


## The stages UNLOCK_STAGE can do something about: face up, with whole glass, a lock, a curse, a terrain a card put
## there, or a card that asks for more before Energy goes in. A claimed one too (Marko 2026-12-29), but not for that last
## reason alone: no Energy goes into it any more.
func locked_stages(s: GameState) -> Array[StageState]:
	var out: Array[StageState] = []
	for st: StageState in s.stages:
		if st.placed and st.revealed and (whole_glass(st) or st.locked_until >= s.turn or st.cursed_by >= 0 \
				or not st.terrain_override.is_empty() or (energy_needs(st) > 1 and not st.is_claimed())):
			out.append(st)
	return out


## UNLOCK_STAGE: the glass breaks (Energy in it is lost), what a card put on the stage ends, its own terrain is back, and
## it may be filled like any other for the rest of the match. Its other text stays.
func unlock_stage(s: GameState, st: StageState, card: String = "") -> void:
	if glass_holder(s, st) != null:
		break_glass(s, st, "unlocked")
	st.terrain_override = ""
	st.terrain_override_until = -1
	if stage_terrain(st) == Terrain.Type.MIRROR:
		st.glass_broken = true
	st.locked_until = -1
	st.cursed_by = -1
	st.opened = true
	s.event("stage_unlocked", {"stage": st.id, "card": card})


## MOVE_PAIR: both heroes go up to n hexes the same way, a hex at a time together; one that has something in its way (a
## wall, a hero, the edge of the map) stays there. The one in front goes first, so they never block each other.
func move_pair(s: GameState, a: HeroState, b: HeroState, dir: int, n: int) -> Array[Vector2i]:
	var step: Vector2i = Hex.DIRECTIONS[dir]
	var from: Array[Vector2i] = [a.hex, b.hex]
	var ends: Array[Vector2i] = [a.hex, b.hex]
	var order: Array[HeroState] = [a, b]
	if Hex.distance(a.hex + step * 50, b.hex) < Hex.distance(b.hex + step * 50, a.hex):
		order = [b, a]
	for _i: int in n:
		for h: HeroState in order:
			if s.is_free(h.hex + step, h.big, h):
				h.hex += step
	ends = [a.hex, b.hex]
	a.hex = from[0]
	b.hex = from[1]
	return ends


func shuffle(s: GameState, arr: PackedStringArray) -> void:
	_shuffle(s, arr)


# =====================================================================================
# Phase flow
# =====================================================================================

## Runs every automatic step until the engine needs input.
func _continue(s: GameState) -> void:
	var guard: int = 0
	while not s.is_over() and guard < 64:
		guard += 1
		_sync_companions(s)
		_prune_table_combos(s)
		_drop_held_hits(s)
		for st: StageState in s.stages:
			_leave_glass(s, s.hero(st.glass_hero), -1)
		if not s.pending.is_empty() or not s.pending_knockbacks.is_empty():
			return
		# "Whenever …": what the hits and discards of this move set off, now that nothing is under way (a battle whose
		# hits landed is until its losers have flown).
		if not s.triggers.is_empty() and not _battle_under_way(s):
			fx.fire_triggers(s)
			continue
		# Points are counted when nothing more is asked: what one move set going counts as one moment.
		_check_points(s)
		if s.is_over():
			return
		match s.phase:
			GameState.PHASE_SETUP_STAGES:
				if not _all_stages_placed(s):
					return
				_set_phase(s, GameState.PHASE_SETUP_CORES)
			GameState.PHASE_SETUP_CORES:
				# Spent cores: the stages lie, so the game lays its eight cores now; nobody places any.
				if s.settings.spent_cores() and not s.cores_laid:
					_lay_cores(s)
				if not _all_cores_placed(s):
					return
				# The cores lie: with mines the players plant theirs before the hands are dealt.
				if s.settings.mines_on() and not s.cores.is_empty():
					s.setup_turn = s.initiative
					_set_phase(s, GameState.PHASE_SETUP_MINES)
					if not s.settings.manual_setup:
						_auto_mines(s)
					continue
				for p: PlayerState in s.players:
					draw(s, p, s.settings.start_hand)
				_set_phase(s, GameState.PHASE_MULLIGAN)
			GameState.PHASE_SETUP_MINES:
				if next_to_plant(s) >= 0:
					return
				for p: PlayerState in s.players:
					draw(s, p, s.settings.start_hand)
				_set_phase(s, GameState.PHASE_MULLIGAN)
			GameState.PHASE_MULLIGAN:
				for p: PlayerState in s.players:
					if not p.mulligan_done:
						return
				s.turn = 1
				_begin_turn(s)
			GameState.PHASE_START:
				if s.active.size() < _active_slots(s).size() or not _all_choices_in(s):
					return
				# Everyone decided: the heroes and the Roll / Stay choices come out together.
				s.event("activated", {"heroes": s.active.duplicate()})
				s.event("choices", {"roll": s.choices.duplicate()})
				_start_card_round(s)
				_set_phase(s, GameState.PHASE_PREROLL)
			GameState.PHASE_PREROLL:
				if not s.round_over:
					return
				if _rollers(s).is_empty():
					_start_card_round(s)
					_set_phase(s, GameState.PHASE_POSTROLL)
				else:
					_set_phase(s, GameState.PHASE_ROLL)
			GameState.PHASE_ROLL:
				# Nobody is thrown after all (the only hero that Rolls walked instead, DQ2): on to Postroll, as when
				# nobody Rolls.
				if not s.rolled and not s.awaiting_roll and _rollers(s).is_empty():
					_start_card_round(s)
					_set_phase(s, GameState.PHASE_POSTROLL)
					continue
				if not _all_aims_in(s):
					return
				# The walks come out with the throws: they are made first, then whoever is left is thrown.
				if not s.rolled and _reveal_walks(s):
					continue
				if not s.rolled:
					if s.pending_rolls.is_empty():
						for h: HeroState in _rollers(s):
							s.pending_rolls.append(h.id)
					s.awaiting_roll = true
					return
				# The balls stopped: whoever has a "Roll Phase:" card or ability gets one offer
				# (a roll again brings a new stop and a new offer); then straight to Postroll.
				if not s.roll_offered:
					s.roll_offered = true
					_offer_roll_effects(s)
					if not s.pending.is_empty():
						return
				_start_card_round(s)
				_set_phase(s, GameState.PHASE_POSTROLL)
			GameState.PHASE_POSTROLL:
				if not s.round_over:
					return
				# Postroll bonuses without a duration end with the phase, before battles form;
				# only "until the end of the turn" ones can start a battle.
				_clear_phase_bonuses(s)
				_find_battles(s)
				s.battle_index = -1
				_set_phase(s, GameState.PHASE_BATTLE)
				_next_battle(s)
			GameState.PHASE_BATTLE:
				if s.battle_index >= s.battles.size():
					_set_phase(s, GameState.PHASE_END)
					continue
				var b: Dictionary = s.battles[s.battle_index]
				if JsonUtil.as_bool(b.get("resolved", false)):
					_next_battle(s)
					continue
				if not JsonUtil.as_bool(b.get("hits_done", false)):
					if not s.round_over:
						return
					_resolve_battle(s, s.battle_index)
					b["hits_done"] = true
					if not s.pending.is_empty():
						return
				# What a winner may do before its hit ("If you win this Battle, you may …", WIN_FIRST), then the hits.
				if JsonUtil.as_bool(b.get("hits_due", false)):
					if fx.run_won_first(s, b, _battle_side(s, b, true), _battle_side(s, b, false)):
						return
					b.erase("hits_due")
					_deal_hits(s, _battle_side(s, b, true), _battle_side(s, b, false), {})
					if not s.pending.is_empty():
						return
				_finish_battle(s, s.battle_index)
			GameState.PHASE_END:
				if _next_blast(s):
					continue
				if not s.energy_banked:
					_bank_energy(s)
					if not s.pending.is_empty():
						return
				_end_phase(s)
				if s.is_over():
					return
				_begin_turn(s)
			_:
				return


## Did the hits of the battle being fought land, with its end (what waited for it, the knockbacks) still to come?
func _battle_under_way(s: GameState) -> bool:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return false
	var b: Dictionary = s.battles[s.battle_index]
	return JsonUtil.as_bool(b.get("hits_done", false)) and not JsonUtil.as_bool(b.get("resolved", false))


## A new turn: the draw (cards, energy, turn data) and then the Start phase, whose "Start
## Phase:" effects fire before anyone picks.
func _begin_turn(s: GameState) -> void:
	_draw_phase(s)
	_bochet_turn(s)
	_mines_turn(s)
	_set_phase(s, GameState.PHASE_START)


## Every phase change goes through here, so inventory cores get queued for their return.
func _set_phase(s: GameState, phase: String) -> void:
	s.phase = phase
	_clear_phase_bonuses(s)
	# "… until the end of the Battle Phase" (STATUS … PHASE).
	for i: int in range(s.turn_mods.size() - 1, -1, -1):
		var m: Dictionary = s.turn_mods[i]
		if str(m.get("kind", "")) == "phase_status":
			s.hero(str(m["hero"])).statuses.erase(str(m["status"]))
			s.turn_mods.remove_at(i)
	# A hero that left its stage (or whose stage got claimed) loses the reveal bonus for good.
	s.stage_buffs = s.stage_buffs.filter(func(b: Dictionary) -> bool: return _stage_buff_holds(s, b))
	_queue_core_returns(s)
	if phase == GameState.PHASE_BATTLE:
		s.battle_snapshot.clear()
		for h: HeroState in s.heroes:
			s.battle_snapshot[h.id] = {"zone": h.zone, "hex": Hex.to_json(h.hex)}
	if phase == GameState.PHASE_START:
		# Where everyone stands as the turn begins, for Rewind.
		s.turn_snapshot.clear()
		for h: HeroState in s.heroes:
			s.turn_snapshot[h.id] = {"zone": h.zone, "hex": Hex.to_json(h.hex)}
	if phase == GameState.PHASE_ROLL:
		# Where everyone stands before the balls fly, for REVERSE_ROLL.
		s.roll_snapshot.clear()
		for h: HeroState in s.heroes:
			s.roll_snapshot[h.id] = {"zone": h.zone, "hex": Hex.to_json(h.hex)}
	# No throw came after all (it walked, or may not roll): the giant ball does not outlast the Roll phase.
	if phase == GameState.PHASE_POSTROLL:
		_end_giants(s)
	if phase == GameState.PHASE_END:
		_burn(s)
		_infection(s)
		_late_draws(s)
		_doom(s)
		_end_hp(s)
		_late_heals(s)
		_sleepers(s)
		_returns(s)
	match phase:
		GameState.PHASE_START, GameState.PHASE_PREROLL, GameState.PHASE_ROLL, GameState.PHASE_POSTROLL, \
				GameState.PHASE_BATTLE, GameState.PHASE_END:
			fx.fire_phase(s, phase)


func _all_stages_placed(s: GameState) -> bool:
	for st: StageState in s.stages:
		if not st.placed:
			return false
	return true


func _all_cores_placed(s: GameState) -> bool:
	for c: CoreState in s.cores:
		if c.place == CoreState.UNPLACED:
			return false
	return true


func _all_choices_in(s: GameState) -> bool:
	for slot: int in _active_slots(s):
		if s.active_hero(slot) != null and not s.choices.has(slot):
			return false
	return true


func _rollers(s: GameState) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for slot: int in _active_slots(s):
		if s.choices.get(slot, false):
			var h: HeroState = s.active_hero(slot)
			# "They cannot roll this turn" (a card moved the hero instead).
			if h != null and not h.is_ko() and not no_roll(s, h):
				out.append(h)
	return out


## How far the hero may walk in place of its throw this turn (a `ROLL: WALK <target> <n>` line of a card in play
## that covers it); 0 when it may not, or is not thrown anyway.
func walk_reach(s: GameState, h: HeroState) -> int:
	if h == null or not h.is_on_map() or not _rollers(s).has(h):
		return 0
	return fx.walk_reach(s, h)


## The hexes the player's activated hero may walk to in place of its throw, none when it may not walk.
func walk_options(s: GameState, slot: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var h: HeroState = s.active_hero(slot)
	# The aim that is asked for is the extra ball's, not the hero's: no walk in its place.
	var reach: int = walk_reach(s, h) if s.phase == GameState.PHASE_ROLL and not s.rolled and s.choices.get(slot, false) and s.extra_ball.is_empty() else 0
	if reach > 0:
		for cell: Variant in fx._move_options(s, h, reach):
			out.append(JsonUtil.as_hex(cell))
	return out


## Every aim that is a walk is made, the initiative player's first; true when there was one. The hero that walked
## is not thrown this turn (that was its Roll: it did not Stay), and its aim is left as a throw that is skipped. A
## hex taken meanwhile (another hero walked onto it first) puts the hero on the nearest free hex beside it, the one
## closest to where it stands (Marko 2026-12-11).
func _reveal_walks(s: GameState) -> bool:
	var any: bool = false
	var slot: int = s.initiative
	for _n: int in s.players.size():
		var aim: Dictionary = s.aims.get(slot, {})
		if aim.has("leap"):
			any = true
			var leaper: HeroState = s.active_hero(slot)
			s.aims[slot] = {"skip": true, "walked": true, "leapt": aim["leap"]}
			if leaper != null and leaper.is_on_map():
				# The card is played now, for all to see; its LEAP line reads where to from the aim.
				var failed: String = _play_card(s, Move.make(Move.PLAY_CARD, slot, {"card": str(aim.get("card", "")), "hero": leaper.id}))
				if failed.is_empty():
					leaper.statuses["no_roll"] = 1
				else:
					# The card could not be played after all (the Energy went meanwhile): the hero is not thrown either.
					leaper.statuses["no_roll"] = 1
					s.event("leap_failed", {"hero": leaper.id, "card": aim.get("card", ""), "why": failed})
		if aim.has("walk"):
			any = true
			s.aims[slot] = {"skip": true, "walked": true}
			var h: HeroState = s.active_hero(slot)
			if h != null and h.is_on_map():
				var to: Vector2i = JsonUtil.as_hex(aim["walk"])
				h.statuses["no_roll"] = 1
				to = _walk_end(s, h, to)
				if to != h.hex:
					var from: StageState = begin_move(s, h)
					s.event("walked", {"hero": h.id, "from": Hex.to_json(h.hex), "to": Hex.to_json(to), "steps": Hex.distance(h.hex, to)})
					h.hex = to
					s.event("moved", {"hero": h.id, "hex": Hex.to_json(to), "by": "walk"})
					arrive(s, h)
					end_move(s, h, from, s.team_of(slot))
				else:
					s.event("walk_blocked", {"hero": h.id, "hex": aim["walk"]})
		slot = _next_slot(s, slot)
	return any


## Where a walk to `to` ends: there, or with the hex taken on the free hex nearest to it, of those the one closest
## to the hero (its own hex when that is the one: it stays).
func _walk_end(s: GameState, h: HeroState, to: Vector2i) -> Vector2i:
	if s.is_free(to, h.big, h):
		return to
	for k: int in range(1, s.settings.map_size * 2):
		var best: Vector2i = h.hex
		var found: bool = false
		for cell: Vector2i in Hex.ring(to, k):
			if s.is_free(cell, h.big, h) and (not found or Hex.distance(cell, h.hex) < Hex.distance(best, h.hex)):
				best = cell
				found = true
		if found:
			return best
	return h.hex


func _all_aims_in(s: GameState) -> bool:
	for h: HeroState in _rollers(s):
		if not s.aims.has(h.owner):
			return false
	return true


func _start_card_round(s: GameState) -> void:
	s.to_act = s.initiative
	s.passed = PackedInt32Array()
	s.round_over = false


func _draw_phase(s: GameState) -> void:
	s.reset_turn_data()
	_start_lasting(s)
	s.wins = s.wins.filter(func(w: Dictionary) -> bool: return JsonUtil.as_int(w.get("turn", 0)) >= s.turn - 1)
	for h: HeroState in s.heroes:
		h.taken_turn = 0
		if not h.turn_bonus.is_empty():
			h.turn_bonus.clear()
			clamp_hp(s, h)
	for p: PlayerState in s.players:
		if p.surrendered:
			continue
		draw(s, p, 1)
		p.energy = mini(s.turn, s.settings.max_energy)
	s.event("draw")


func draw(s: GameState, p: PlayerState, n: int) -> void:
	for _i: int in n:
		if p.deck.is_empty():
			return
		p.hand.append(p.deck[0])
		p.deck.remove_at(0)


## Players still in the match.
func _active_slots(s: GameState) -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: PlayerState in s.players:
		if not p.surrendered:
			out.append(p.slot)
	return out


func _next_slot(s: GameState, slot: int) -> int:
	var n: int = s.players.size()
	for i: int in range(1, n + 1):
		var cand: int = (slot + i) % n
		if not s.player(cand).surrendered:
			return cand
	return slot


func other_slot(s: GameState, slot: int) -> int:
	var team: int = s.team_of(slot)
	for p: PlayerState in s.players:
		if p.team != team:
			return p.slot
	return -1


## At the start of every phase a player with cores in the inventory must put them back; a core
## deactivated by an ability or a card is asked for at once, in the same phase (Marko 2026-11-07:
## Zoro's core waited for the Battle phase), after the effect's own choices. One asking per core.
func _queue_core_returns(s: GameState) -> void:
	if s.phase == GameState.PHASE_SETUP_STAGES or s.phase == GameState.PHASE_SETUP_CORES \
			or s.phase == GameState.PHASE_SETUP_MINES or s.phase == GameState.PHASE_MULLIGAN:
		return
	for p: PlayerState in s.players:
		# Spent cores: a core an ability took off goes back within its hero's range by hand, as ever; with that
		# hero off the map there is no range, and the game throws it like a spent one.
		for cid: String in p.inventory.duplicate():
			var loose: CoreState = s.core(cid)
			var picker: HeroState = s.hero(loose.picked_by) if loose != null else null
			if loose != null and s.settings.spent_cores() and (picker == null or not picker.is_on_map()):
				p.inventory.remove_at(p.inventory.find(cid))
				fling_core(s, loose, "loose")
		for cid: String in p.inventory:
			if _return_pending(s, cid) or not _has_free_return_spot(s, s.core(cid)):
				continue
			s.pending.append({"type": DECISION_RETURN_CORE, "player": p.slot, "core": cid})


func _return_pending(s: GameState, cid: String) -> bool:
	for d: Dictionary in s.pending:
		if str(d.get("type", "")) == DECISION_RETURN_CORE and str(d.get("core", "")) == cid:
			return true
	return false


func _has_free_return_spot(s: GameState, c: CoreState) -> bool:
	for a: Vector2i in s.map().cells():
		if core_return_error(s, c, a).is_empty():
			return true
	return false


# =====================================================================================
# Battle
# =====================================================================================

## Battles form at the start of the Battle phase: any two opposing heroes in range. The one
## with the activated hero goes first, the others follow in initiative order. A hero is in at
## most one battle.
func _find_battles(s: GameState) -> void:
	s.battles.clear()
	_settle_locks(s)
	var taken: PackedStringArray = PackedStringArray()
	var seeds: Array[HeroState] = []
	# Locked (tied) groups keep fighting first.
	for h: HeroState in s.heroes:
		if h.is_on_map() and h.tie_turns > 0:
			seeds.append(h)
	var order: PackedInt32Array = PackedInt32Array()
	var slot: int = s.initiative
	for _i: int in s.players.size():
		order.append(slot)
		slot = _next_slot(s, slot)
	for sl: int in order:
		var a: HeroState = s.active_hero(sl)
		if a != null and a.is_on_map():
			seeds.append(a)
	for sl: int in order:
		for h: HeroState in s.heroes_of(sl):
			if h.is_on_map():
				seeds.append(h)
	for seed: HeroState in seeds:
		# "Your Hero can't be in a Battle this turn": it starts none and joins none.
		if taken.has(seed.id) or no_battle(s, seed):
			continue
		var members: Array[HeroState] = [seed]
		if seed.tie_turns > 0:
			for lid: String in seed.locked_with:
				var l: HeroState = s.hero(lid)
				if l != null and l.is_on_map() and not taken.has(l.id) and not no_battle(s, l):
					members.append(l)
		# The starters: the seed (or the locked group) and the enemies in range with it. Then
		# whoever is in range with a starter of the other team joins, allies of the seed too
		# (playtest 2026-10-30: Zoro reaching the enemy was left out). Then one chain step
		# (Marko 2026-11-06: the activated Zoro next to Luffy, a joiner, was left out): whoever is
		# in range with an enemy already in, once; those pull nobody further (GDD 10).
		var starters: Array[HeroState] = members.duplicate()
		for other: HeroState in _joiners(s, [seed], taken, members):
			members.append(other)
			starters.append(other)
		for other: HeroState in _joiners(s, starters, taken, members):
			members.append(other)
		for other: HeroState in _joiners(s, members.duplicate(), taken, members):
			members.append(other)
		var has_enemy: bool = false
		for m: HeroState in members:
			if not s.same_team(m, seed):
				has_enemy = true
		if not has_enemy:
			continue
		var ids: Array = []
		for m: HeroState in members:
			ids.append(m.id)
			taken.append(m.id)
			wake(s, m)
		s.battles.append({"heroes": ids, "resolved": false, "winner_team": -1, "tie": false})
	if not s.battles.is_empty():
		s.event("battles", {"battles": s.battles.duplicate(true)})


## A tied battle stays locked only while its heroes can reach each other (Marko 2026-12-19, playtest 2026-12-02:
## two heroes knocked across the table still fought it). As battles form, a locked hero stays in when an enemy of
## its locked group is in range with it, either way; the others leave the lock and are free heroes again, who join a
## battle by the usual rules. A group with nobody left ends without a battle, and that counts as no tie. A hero that
## can't be in a battle this turn sits it out and stays locked, as before.
func _settle_locks(s: GameState) -> void:
	var seen := PackedStringArray()
	for h: HeroState in s.heroes:
		if h.tie_turns <= 0 or seen.has(h.id):
			continue
		var group: Array[HeroState] = [h]
		for lid: String in h.locked_with:
			var l: HeroState = s.hero(lid)
			if l != null and l.tie_turns > 0 and not group.has(l):
				group.append(l)
		var able: Array[HeroState] = []
		for g: HeroState in group:
			seen.append(g.id)
			if g.is_on_map() and not no_battle(s, g):
				able.append(g)
		var stay: Array[HeroState] = []
		for g: HeroState in able:
			for o: HeroState in able:
				if not s.same_team(g, o) and (in_range(s, g, o) or in_range(s, o, g)):
					stay.append(g)
					break
		var left: Array = []
		for g: HeroState in able:
			if not stay.has(g):
				g.tie_turns = 0
				g.locked_with = PackedStringArray()
				left.append(g.id)
		for g: HeroState in stay:
			g.locked_with = PackedStringArray()
			for o: HeroState in stay:
				if o != g:
					g.locked_with.append(o.id)
		if not left.is_empty():
			s.event("battle_lock_left", {"heroes": left, "ended": stay.is_empty()})


## Heroes on the map, free and not yet in `members`, in range (either way) with a hero of
## `against` from the other team.
func _joiners(s: GameState, against: Array[HeroState], taken: PackedStringArray,
		members: Array[HeroState]) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for other: HeroState in s.heroes:
		if not other.is_on_map() or taken.has(other.id) or members.has(other) or out.has(other) or no_battle(s, other):
			continue
		for m: HeroState in against:
			if not s.same_team(m, other) and (in_range(s, m, other) or in_range(s, other, m)):
				out.append(other)
				break
	return out


func _next_battle(s: GameState) -> void:
	# The battle before this one is over, its knockbacks have landed: a core knocked off in it is anyone's again.
	for c: CoreState in s.cores:
		c.fell_from = ""
	s.battle_index += 1
	if s.battle_index < s.battles.size():
		_start_card_round(s)
		_pair_bonus(s, s.battle_index)
		_grudges(s, s.battle_index)
		fx.fire_battle(s)


## After a hit: the hits still waiting drop the heroes that went down with it (online playtest
## 2026-11-07: "3 DMG from Sanji" asked where to put a hit on a Shanks already at 0). A hit with
## nobody left to take it is wasted, event `hit_wasted {hero, targets}`.
func _drop_dead_targets(s: GameState) -> void:
	var i: int = 0
	while i < s.pending.size():
		var d: Dictionary = s.pending[i]
		if str(d.get("type", "")) != DECISION_DAMAGE:
			i += 1
			continue
		var alive: Array = []
		var gone: Array = []
		# A ring-out's own cost waits for a hero that is on its strip by then (Marko 2026-11-11: with two
		# heroes ringed out by one roll the second choice went as a hit with nobody left); only a KO ends it.
		var ring_out: bool = JsonUtil.as_bool(d.get("ring_out", false))
		for id: String in JsonUtil.as_strings(d.get("targets", [])):
			var h: HeroState = s.hero(id)
			if h != null and not h.has_status("dying") and (h.is_on_map() or (ring_out and not h.is_ko())):
				alive.append(id)
			else:
				gone.append(id)
		if alive.is_empty():
			s.pending.remove_at(i)
			s.event("hit_wasted", {"hero": str(d.get("winner", "")), "targets": gone})
			continue
		if not gone.is_empty():
			d["targets"] = alive
			d["player"] = s.hero(str(alive[0])).owner
		i += 1


## A winner that chose HOLD_HIT deals no damage: its pending damage decisions go away.
func _drop_held_hits(s: GameState) -> void:
	var i: int = 0
	while i < s.pending.size():
		var d: Dictionary = s.pending[i]
		var w: HeroState = s.hero(str(d.get("winner", "")))
		if str(d.get("type", "")) == DECISION_DAMAGE and w != null and w.has_status("hold_hit"):
			s.pending.remove_at(i)
			s.event("hit_held", {"hero": w.id})
			continue
		i += 1


func _battle_heroes(s: GameState, b: Dictionary) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for id: String in JsonUtil.as_strings(b.get("heroes", [])):
		var h: HeroState = s.hero(id)
		if h != null and h.is_on_map():
			out.append(h)
	return out


func _resolve_battle(s: GameState, index: int) -> void:
	var b: Dictionary = s.battles[index]
	var members: Array[HeroState] = _battle_heroes(s, b)
	var power: Dictionary[int, int] = {}
	for h: HeroState in members:
		var t: int = s.team_of(h.owner)
		power[t] = JsonUtil.as_int(power.get(t, 0)) + stat(s, h, "pwr")
	var teams: Array = power.keys()
	if teams.size() < 2:
		b["resolved"] = true
		return
	# A side with a hero that gives the battle up ("loses this Battle without taking DMG") cannot win it.
	var fled: Array[int] = []
	for h: HeroState in members:
		if h.has_status("flee") and not fled.has(s.team_of(h.owner)):
			fled.append(s.team_of(h.owner))
	var best: int = -1
	var best_pow: int = -1
	var tie: bool = false
	for t: int in teams:
		if fled.has(t):
			continue
		if power[t] > best_pow:
			best_pow = power[t]
			best = t
			tie = false
		elif power[t] == best_pow:
			tie = true
	var fighters: Array = []
	# The HP on the table as the winner is named, before the hits ("… with half their HP or less", WIN_HALF, DQ2);
	# the event carries it too, for the band that names the winner.
	var hp_then: Dictionary = {}
	for h: HeroState in members:
		fighters.append(h.id)
		hp_then[h.id] = [h.hp, max_hp(s, h)]
	s.event("battle", {"index": index, "power": power.duplicate(), "heroes": fighters, "hp": hp_then.duplicate(true)})
	# How it ended goes into the event as it is worked out: "winner" (a team; -1 a tie, -2 nobody), then "hits" (the DMG
	# of each winner that reaches a loser), "far" (nobody does), "cores" (what the losers may drop) and "by" (who picks).
	var told: Dictionary = s.log[-1]
	told["winner"] = -2 if best < 0 else -1 if tie else best
	# A hero that gave the battle up leaves its friends in it to lose it (Marko and the other author, 2026-11-23): its
	# side cannot win, they take the hit as losers, it goes unhit and is ringed out after the battle.
	if best < 0:
		# Every side gave up: nobody wins, nobody is hit.
		b["winner_team"] = -2
		return
	if tie:
		b["tie"] = true
		_battle_tie(s, members)
		return
	b["winner_team"] = best
	b["hp_then"] = hp_then
	_give_battle_prize(s, members, best)
	var winners: Array[HeroState] = []
	var losers: Array[HeroState] = []
	for h: HeroState in members:
		if s.team_of(h.owner) == best:
			winners.append(h)
		else:
			losers.append(h)
	for w: HeroState in winners:
		s.wins.append({"turn": s.turn, "hero": w.id})
	# Spent cores: a win that reaches someone knocks one core off the losing side, before the hits.
	if s.settings.spent_cores():
		_offer_core_drop(s, index, winners, losers, told)
	# A card that may still change the hit is asked about first; the hits follow in _continue.
	if not fx.won_first(s, b, winners, losers).is_empty():
		b["hits_due"] = true
		return
	_deal_hits(s, winners, losers, told)


## The heroes of a decided battle that won it, or that lost it.
func _battle_side(s: GameState, b: Dictionary, won: bool) -> Array[HeroState]:
	var best: int = JsonUtil.as_int(b.get("winner_team", -1), -1)
	var out: Array[HeroState] = []
	for h: HeroState in _battle_heroes(s, b):
		if (s.team_of(h.owner) == best) == won:
			out.append(h)
	return out


## The hits of a won battle. `told` is the battle's event, which says what they were (empty when it went out already).
func _deal_hits(s: GameState, winners: Array[HeroState], losers: Array[HeroState], told: Dictionary) -> void:
	var dealt: Array = []
	told["hits"] = dealt
	# Each winner that reaches a loser hits with its own DMG; the loser picks the target.
	for w: HeroState in winners:
		var targets: Array = []
		for l: HeroState in losers:
			if in_range(s, w, l) and not l.has_status("flee"):
				targets.append(l.id)
		if targets.is_empty():
			# Said in the log (playtest 2026-11-06): a win with nothing after it looked like a bug.
			var far: Array = []
			for l: HeroState in losers:
				far.append(l.id)
			s.event("out_of_reach", {"hero": w.id, "losers": far})
			continue
		# "After winning, may deal no DMG": the owner decides before the loser does.
		if fx.hold_hit_effect(s, w) != null:
			fx.offer_hold_hit(s, w)
		var amount: int = stat(s, w, "dmg")
		dealt.append(amount)
		# FULL_HIT (Divine Departure, 2026-11-05): the whole hit lands on the hero, none on cards from the hand.
		var full: bool = fx.full_hit(s, w)
		# Losers this hit is harder on than on the others (BUFF … VS_HALF): {id: {"amount", "min_hero"}}.
		var harder: Dictionary = {}
		var most: int = fx.dmg_cap(s, w)
		for id: Variant in targets:
			var n: int = amount + fx.hit_more(s, w, str(id))
			if most >= 0:
				n = mini(n, most)
			if n > amount:
				harder[id] = {"amount": n, "min_hero": n if full else hero_share(n)}
		# An Assist that may go to the graveyard in place of a small hit is offered first.
		if harder.is_empty():
			fx.offer_shields(s, targets, amount)
		else:
			for id: Variant in targets:
				fx.offer_shields(s, [id], JsonUtil.as_int(JsonUtil.as_dict(harder.get(id, {})).get("amount", amount)))
		# HIT_ALL (YEE-HAW!, 2026-11-30): the hit lands on every loser it reaches, one hit each, instead of on one
		# the loser picks.
		var hits: Array = [targets]
		if fx.hits_all(s, w):
			hits = targets.map(func(id: Variant) -> Variant: return [id])
		for one: Variant in hits:
			var hit_targets: Array = one
			var asks: Dictionary = {
				"type": DECISION_DAMAGE, "player": s.hero(str(hit_targets[0])).owner, "winner": w.id,
				"amount": amount, "targets": hit_targets, "min_hero": amount if full else hero_share(amount),
			}
			if hit_targets.any(func(id: Variant) -> bool: return harder.has(id)):
				asks["harder"] = harder
			s.pending.append(asks)
	told["far"] = dealt.is_empty() and losers.any(func(l: HeroState) -> bool: return not l.has_status("flee"))


## After every damage decision: knockback, then the next battle.
func _finish_battle(s: GameState, index: int) -> void:
	var b: Dictionary = s.battles[index]
	if JsonUtil.as_bool(b.get("resolved", false)):
		return
	if JsonUtil.as_bool(b.get("tie", false)):
		b["resolved"] = true
		_ring_out_fled(s, _battle_heroes(s, b))
		_check_win(s)
		return
	var best: int = JsonUtil.as_int(b.get("winner_team", -1), -1)
	var members: Array[HeroState] = _battle_heroes(s, b)
	var winners: Array[HeroState] = []
	var losers: Array[HeroState] = []
	for h: HeroState in members:
		if s.team_of(h.owner) == best:
			winners.append(h)
		else:
			losers.append(h)
	# Once per battle: what waited for its end runs, and a winner that says which way the losers fly
	# (AIM_KNOCKBACK) is asked, one loser at a time; the knockbacks wait for those answers.
	if not JsonUtil.as_bool(b.get("after", false)):
		b["after"] = true
		# The winner hits first (Marko 2026-12-09): who knocks each loser back, and which way, is settled as the
		# hits land, before what waited for the battle's end moves anybody ("If you lose this Battle, knock the
		# Opponent's Hero back 1" does not carry the winner out of reach of its own knockback).
		var kb_from: Dictionary = {}
		for l: HeroState in losers:
			var hitter: HeroState = _hit_from(s, winners, l) if l.is_on_map() else null
			if hitter != null:
				kb_from[l.id] = [hitter.id, Hex.direction_towards(hitter.hex, l.hex)]
		b["kb_from"] = kb_from
		fx.on_battle_done(s, winners, members)
		var aimer: Dictionary = fx.knockback_aimer(s, winners)
		if not aimer.is_empty():
			for l: HeroState in losers:
				if l.is_on_map() and kb_from.has(l.id):
					fx.ask_knockback_dir(s, aimer, l, index)
		# So do they for whom a card's DMG goes to ("If you lose this Battle, an Enemy in Range takes 2 DMG"): it lands
		# before its hero flies, however many it may choose from (2026-12-30).
		for d: Dictionary in s.pending:
			var asks: String = str(JsonUtil.as_dict(d.get("resume", {})).get("fx", ""))
			if asks.contains("KB_DIR") or asks.contains("DAMAGE ENEMY"):
				return
	b["resolved"] = true
	# "If he loses a Battle … he is KO'd": a loser kept at 0 HP by its form. Not in the battle the form was played
	# in, and not while it cannot be KO'd this turn (By Your Side comes first, Marko 2026-11-30).
	var spared_here: Array = JsonUtil.as_array(b.get("spared", []))
	for l: HeroState in losers:
		if not l.is_ko() and has_status(s, l, "undead") and not spared_here.has(l.id) and not l.has_status("no_ko"):
			l.hp = 0
			fall(s, l, "")
	# "After the Battle, they are ringed out": a full ring-out, before any knockback.
	_ring_out_fled(s, members)
	var kb: int = 0
	for w: HeroState in winners:
		kb = maxi(kb, stat(s, w, "kb") * (2 if w.has_status("hold_hit") or w.has_status("double_kb") else 1))
	var dirs: Dictionary = JsonUtil.as_dict(b.get("kb_dirs", {}))
	var hit_by: Dictionary = JsonUtil.as_dict(b.get("kb_from", {}))
	for l: HeroState in losers:
		if not l.is_on_map():
			continue
		var plan: Array = JsonUtil.as_array(hit_by.get(l.id, []))
		var from: HeroState = s.hero(str(plan[0])) if plan.size() == 2 else null
		# A battle saved before the plan was kept: as it stands now.
		if not b.has("kb_from"):
			from = _hit_from(s, winners, l)
			plan = [from.id, Hex.direction_towards(from.hex, l.hex)] if from != null else []
		if from == null:
			continue
		# A lost battle breaks the glass under the loser, whether or not the knockback takes it off the stage.
		var on_glass: StageState = glass_under(s, l)
		if on_glass != null:
			break_glass(s, on_glass, "lost", from.id)
		var way: int = JsonUtil.as_int(dirs[l.id]) if dirs.has(l.id) else JsonUtil.as_int(plan[1])
		# "The knockback they take this Battle is doubled" (Soft Body). "Knockback from a Battle on this Stage is
		# increased by 1" (KB_BONUS on the card of the stage the loser, or the winner it flies from, stands on).
		var on_stage: int = maxi(stage_word(s, l, "KB_BONUS"), stage_word(s, from, "KB_BONUS") if from.is_on_map() else 0)
		knockback(s, l, way, (kb + on_stage) * (2 if l.has_status("soft_body") else 1), best)
	for h: HeroState in members:
		h.tie_turns = 0
		h.locked_with = PackedStringArray()
		h.statuses.erase("soft_body")
	_check_win(s)


## The winner a loser is knocked back from: the nearest one that reaches it, or null.
func _hit_from(s: GameState, winners: Array[HeroState], l: HeroState) -> HeroState:
	var from: HeroState = null
	for w: HeroState in winners:
		if in_range(s, w, l) and (from == null or Hex.distance(w.hex, l.hex) < Hex.distance(from.hex, l.hex)):
			from = w
	return from


func _ring_out_fled(s: GameState, members: Array[HeroState]) -> void:
	for h: HeroState in members:
		if h.has_status("flee") and h.is_on_map():
			h.statuses.erase("flee")
			h.tie_turns = 0
			h.locked_with = PackedStringArray()
			var fled_from: StageState = begin_move(s, h)
			ring_out(s, h, "fled")
			end_move(s, h, fled_from, -1)


func _battle_tie(s: GameState, members: Array[HeroState]) -> void:
	var ids: PackedStringArray = PackedStringArray()
	for h: HeroState in members:
		ids.append(h.id)
	var turns: int = 0
	for h: HeroState in members:
		turns = maxi(turns, h.tie_turns)
	turns += 1
	if turns >= s.settings.max_tie_turns:
		# Second tie: everyone flies back towards their own side for the other side's full KB.
		var kb_of_team: Dictionary[int, int] = {}
		for h: HeroState in members:
			var t: int = s.team_of(h.owner)
			kb_of_team[t] = maxi(JsonUtil.as_int(kb_of_team.get(t, 0)), stat(s, h, "kb"))
		for h: HeroState in members:
			var t: int = s.team_of(h.owner)
			var kb: int = 0
			for other_t: int in kb_of_team:
				if other_t != t:
					kb = maxi(kb, kb_of_team[other_t])
			var by_team: int = -1
			for other_t: int in kb_of_team:
				if other_t != t:
					by_team = other_t
			h.tie_turns = 0
			h.locked_with = PackedStringArray()
			knockback(s, h, 1 if t == 0 else 4, kb, by_team)
		s.event("battle_tie_break", {"heroes": Array(ids)})
		return
	for h: HeroState in members:
		h.tie_turns = turns
		h.locked_with = PackedStringArray()
		for id: String in ids:
			if id != h.id:
				h.locked_with.append(id)
	s.event("battle_locked", {"heroes": Array(ids), "turns": turns})


# =====================================================================================
# Damage, knockback, KO, ring-out
# =====================================================================================

## Damage to a hero, after "takes ±N DMG from all sources" modifiers (unless unblockable).
## `by`: who or what dealt it (a hero id, "wall", "trap", "ring_out"), `card`: the card that did, for the log;
## `by_team`: the team whose card it was when no hero dealt it (an Assist's effect).
func hero_damage(s: GameState, h: HeroState, amount: int, unblockable: bool = false, by: String = "", card: String = "", by_team: int = -1) -> void:
	var outright: bool = _outright
	_outright = false
	if h == null or h.is_ko() or amount <= 0:
		return
	# "can't take DMG this turn" (NO_DMG); STONE says so too.
	for name: String in ["stone", "no_dmg"]:
		if h.has_status(name):
			s.event("damage", {"hero": h.id, "amount": 0, "hp": h.hp, "blocked": name})
			return
	# "… can't take DMG or be knocked back by your Opponent outside of the Battle Phase" (WARDED, DQ2): only its
	# own side's doing reaches it.
	if warded_from(s, h, _team_behind(s, h, by, by_team)):
		s.event("damage", {"hero": h.id, "amount": 0, "hp": h.hp, "blocked": "warded"})
		return
	# A hero waiting for its player's answer to a KO takes no more.
	if h.has_status("dying"):
		return
	# A form that stays at 0 HP (Borrowed Time): no hit moves it. It falls when it loses a battle, leaves the map
	# or the form ends (Marko 2026-11-30: damage outside a battle does nothing to it).
	if has_status(s, h, "undead"):
		s.event("damage", {"hero": h.id, "amount": 0, "hp": h.hp, "blocked": "undead"})
		return
	# Kept at 0 HP until the End phase (LAST_STAND): nothing more happens to it; healed above 0 it can be hit again.
	if h.hp <= 0 and not last_stand(s, h).is_empty():
		s.event("damage", {"hero": h.id, "amount": 0, "hp": h.hp, "blocked": "last_stand"})
		return
	# "Your Hero takes no DMG in this Battle" (Soft Body): while the battles are fought.
	if h.has_status("soft_body") and s.phase == GameState.PHASE_BATTLE:
		s.event("damage", {"hero": h.id, "amount": 0, "hp": h.hp, "blocked": "soft_body"})
		return
	# A hit of that size was bought off this turn (an Assist put into the graveyard instead).
	for i: int in s.turn_mods.size():
		var pm: Dictionary = s.turn_mods[i]
		if str(pm.get("kind", "")) == "prevent" and str(pm.get("hero", "")) == h.id and amount <= JsonUtil.as_int(pm.get("max", 0)):
			s.turn_mods.remove_at(i)
			s.event("damage", {"hero": h.id, "amount": 0, "hp": h.hp, "blocked": "prevented"})
			return
	if not unblockable:
		# Less damage taken never brings a hit under 1 (Marko 2026-11-08: Kaido paid 0 for a
		# ring-out); more damage taken adds as before.
		var mod: int = fx.damage_mod(s, h, _team_behind(s, h, by, by_team))
		amount = maxi(amount + mod, MIN_HIT if mod < 0 else 0)
	var info: Dictionary = {"hero": h.id, "amount": maxi(amount, 0), "hp": h.hp}
	if not by.is_empty():
		info["by"] = by
	if not card.is_empty():
		info["card"] = card
	if amount <= 0:
		s.event("damage", info)
		return
	# "When X would take DMG, discard 1 card for each DMG instead. If you don't have enough cards, discard your hand
	# and X is KO'd." A KO by a card's own word is no DMG.
	var pays: String = fx.hand_first(s, h) if not outright else ""
	if not pays.is_empty():
		var p: PlayerState = s.player(h.owner)
		var enough: bool = p.hand.size() - fx.hand_owed(s, h.owner) >= amount
		s.event("hand_first", {"hero": h.id, "player": h.owner, "amount": amount, "enough": enough, "card": pays, "by": by})
		if enough:
			fx.ask_hand_pays(s, h, amount, pays)
			return
		discard_cards(s, h.owner, p.hand.duplicate(), "hand_first")
		amount = maxi(h.hp, 1)
		info["amount"] = amount
	var had: int = maxi(h.hp, 0)
	h.hp -= amount
	info["hp"] = h.hp
	s.event("damage", info)
	_note_hit_back(s, h, amount, by)
	_mark_hitter(s, h, by)
	if h.hp <= 0 and _stays_up(s, h):
		_count_damage(s, h, had - h.hp, by, by_team)
		return
	h.hp = maxi(h.hp, 0)
	_count_damage(s, h, had - h.hp, by, by_team)
	if h.hp <= 0:
		settle_fall(s, h, by)


## `h` is at 0 HP: does something keep it from being KO'd? Only one thing answers, in this order: what already holds this
## turn, its own Equipment, an Assist (then, in settle_fall, a card from the hand). Its HP is set.
func _stays_up(s: GameState, h: HeroState) -> bool:
	var info: Dictionary = {"hero": h.id}
	if h.has_status("no_ko"):
		# "Your Heroes in this Battle can't be KO'd this turn; they stay at 1 HP instead."
		h.hp = 1
		info["by"] = "no_ko"
	elif _reborn(s, h):
		h.hp = 1
		info["by"] = "rebirth"
	elif not last_stand(s, h).is_empty():
		h.hp = 0
		info["by"] = "last_stand"
	else:
		var worn: int = fx.equipment_saves(s, h)
		if worn >= 0:
			h.hp = mini(worn, 1)
			info["by"] = "last_stand" if worn == 0 else ("evolution" if worn == FxRuntime.SAVED_BY_FORM else "equipment")
		elif fx.save_from_ko(s, h):
			# "The first time one of your Heroes would be KO'd, they stay at 1 HP instead."
			h.hp = 1
		else:
			return false
	s.event("saved", info)
	return true


## REBIRTH: "If you lose this Battle and your Hero would be KO'd, they survive and heal to full HP at the end of the
## turn." While that battle is the one being fought and its side lost it: every hit of it, its knockback too.
func _reborn(s: GameState, h: HeroState) -> bool:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return false
	var won: int = JsonUtil.as_int(s.battles[s.battle_index].get("winner_team", -1), -1)
	if won < 0 or won == s.team_of(h.owner):
		return false
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "rebirth" and str(m.get("hero", "")) == h.id and JsonUtil.as_int(m.get("battle", -1), -1) == s.battle_index:
			if not JsonUtil.as_bool(m.get("used", false)):
				m["used"] = true
				s.turn_mods.append({"kind": "end_heal", "hero": h.id, "amount": 0, "full": true})
			return true
	return false


## The LAST_STAND the hero is on ({"reach", "amount", "card"}), {} when it is on none.
func last_stand(s: GameState, h: HeroState) -> Dictionary:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "last_stand" and str(m.get("hero", "")) == h.id:
			return m
	return {}


## The End phase: the next hero on its last stand goes off, the player with the initiative first. Every other hero up to
## that many hexes away takes the DMG, friendly or not, as its doing; then it is KO'd (one that can't be KO'd this turn
## stays at 1 HP). False when none is left.
func _next_blast(s: GameState) -> bool:
	var at: int = -1
	for i: int in s.turn_mods.size():
		if str(s.turn_mods[i].get("kind", "")) != "last_stand":
			continue
		if at < 0 or _turn_rank(s, s.hero(str(s.turn_mods[i]["hero"])).owner) < _turn_rank(s, s.hero(str(s.turn_mods[at]["hero"])).owner):
			at = i
	if at < 0:
		return false
	var m: Dictionary = s.turn_mods[at]
	s.turn_mods.remove_at(at)
	var h: HeroState = s.hero(str(m["hero"]))
	if h.is_ko():
		return true
	var near: Array[HeroState] = []
	if h.is_on_map():
		for o: HeroState in s.heroes:
			if o != h and within(h, o, JsonUtil.as_int(m.get("reach", 0))):
				near.append(o)
	s.event("last_stand_blast", {"hero": h.id, "hex": Hex.to_json(h.hex) if h.is_on_map() else [], "reach": m.get("reach", 0),
		"amount": m.get("amount", 0), "hit": near.map(func(o: HeroState) -> String: return o.id), "card": m.get("card", "")})
	for o: HeroState in near:
		hero_damage(s, o, JsonUtil.as_int(m.get("amount", 0)), false, h.id, str(m.get("card", "")))
	if h.has_status("no_ko"):
		h.hp = maxi(h.hp, 1)
		s.event("saved", {"hero": h.id, "by": "no_ko"})
		return true
	h.hp = 0
	fall(s, h, "")
	return true


## HIT_BACK: "If they take DMG in this Battle, the Opponent's Hero that dealt it takes double that DMG." The whole hit
## counts, also what a hero that can't be KO'd did not lose. It goes back once the losers have flown.
func _note_hit_back(s: GameState, h: HeroState, amount: int, by: String) -> void:
	var source: HeroState = s.hero(by)
	if _returning or source == null or s.same_team(source, h) or s.phase != GameState.PHASE_BATTLE:
		return
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "hit_back" and str(m.get("hero", "")) == h.id and JsonUtil.as_int(m.get("battle", -1), -1) == s.battle_index:
			s.triggers.append({"when": "HIT_BACK", "by": by, "to": h.id, "amount": amount * JsonUtil.as_int(m.get("times", 1)), "card": m.get("card", "")})


## MARK_HITTERS: "Opponent's Heroes that deal DMG to your Hero in this Battle get -2000 Power and -2 DMG until the end of
## the next turn." Each of them once, at once, also when the hit KO's the hero that marks.
func _mark_hitter(s: GameState, h: HeroState, by: String) -> void:
	var hitter: HeroState = s.hero(by)
	if hitter == null or s.same_team(hitter, h) or s.phase != GameState.PHASE_BATTLE:
		return
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "mark_hitters" or str(m.get("hero", "")) != h.id or JsonUtil.as_int(m.get("battle", -1), -1) != s.battle_index:
			continue
		var marked: Array = JsonUtil.as_array(m.get("marked", []))
		if marked.has(by):
			continue
		marked.append(by)
		m["marked"] = marked
		s.lasting.append({"kind": "mark", "hero": by, "by": m.get("player", h.owner), "card": m.get("card", ""), "pwr": m.get("pwr", 0),
			"dmg": m.get("dmg", 0), "until": m.get("until", s.turn)})
		s.event("marked", {"hero": by, "by": h.id, "pwr": m.get("pwr", 0), "dmg": m.get("dmg", 0), "card": m.get("card", "")})


## SLEEP: something for the hero (or its player) in every End phase, until it wakes. The same card twice on one hero
## counts once (Marko 2026-12-29).
func fall_asleep(s: GameState, h: HeroState, what: Dictionary) -> void:
	s.lasting = s.lasting.filter(func(m: Dictionary) -> bool:
		return not (str(m.get("kind", "")) == "sleep" and str(m.get("hero", "")) == h.id and str(m.get("card", "")) == str(what.get("card", ""))))
	var m: Dictionary = what.duplicate()
	m["kind"] = "sleep"
	m["hero"] = h.id
	s.lasting.append(m)
	s.event("asleep", {"hero": h.id, "card": what.get("card", ""), "what": what.get("what", ""), "amount": what.get("amount", 0)})


## The hero wakes: activated, in a battle, KO'd. `start_only`: it is in its start zone, which ends only what says so.
func wake(s: GameState, h: HeroState, start_only: bool = false) -> void:
	for i: int in range(s.lasting.size() - 1, -1, -1):
		var m: Dictionary = s.lasting[i]
		if str(m.get("kind", "")) != "sleep" or str(m.get("hero", "")) != h.id or (start_only and not JsonUtil.as_bool(m.get("not_in_start", false))):
			continue
		s.lasting.remove_at(i)
		s.event("awake", {"hero": h.id, "card": m.get("card", "")})


## As the End phase starts: what the sleeping heroes get.
func _sleepers(s: GameState) -> void:
	for h: HeroState in s.heroes:
		if h.zone == HeroState.ZONE_STRIP:
			wake(s, h, true)
	for m: Dictionary in s.lasting:
		if str(m.get("kind", "")) != "sleep":
			continue
		var h: HeroState = s.hero(str(m.get("hero", "")))
		var n: int = JsonUtil.as_int(m.get("amount", 0))
		if str(m.get("what", "")) == "draw":
			draw(s, s.player(h.owner), n)
			s.event("sleep_draw", {"hero": h.id, "player": h.owner, "amount": n, "card": m.get("card", "")})
		elif h.hp < max_hp(s, h):
			var had: int = h.hp
			heal(s, h, n)
			note_heal(s, h, had, {"card": m.get("card", "")})


## HAND_OVER: "Move all Cores and Equipment from your Hero to X." X wears them whatever its card says (Marko
## 2026-12-28). An Equipment it has already is not worn twice: the second one goes to the graveyard.
func hand_over(s: GameState, from: HeroState, to: HeroState, card: String) -> void:
	var gear: PackedStringArray = from.equipment
	var cores: PackedStringArray = from.cores
	from.equipment = PackedStringArray()
	from.cores = PackedStringArray()
	for cid: String in gear:
		if to.equipment.has(cid):
			to_grave(s, from.owner, cid)
			continue
		to.equipment.append(cid)
		if not to.handed.has(cid):
			to.handed.append(cid)
	from.handed = PackedStringArray()
	for cid: String in cores:
		var c: CoreState = s.core(cid)
		if c != null:
			c.holder = to.id
			to.cores.append(cid)
	s.event("handed_over", {"from": from.id, "to": to.id, "equipment": Array(gear), "cores": Array(cores), "card": card})
	for h: HeroState in [from, to]:
		clamp_hp(s, h)
		_resize(s, h)


## One Core of a hero goes to another hero ("move 1 Core from an Opponent's Hero to your Hero").
func move_core_to(s: GameState, from: HeroState, to: HeroState, cid: String, card: String = "") -> void:
	var c: CoreState = s.core(cid)
	if c == null or not from.cores.has(cid):
		return
	from.cores.remove_at(from.cores.find(cid))
	c.holder = to.id
	to.cores.append(cid)
	s.event("core_taken", {"from": from.id, "to": to.id, "core": cid, "kind": c.kind, "card": card})
	for h: HeroState in [from, to]:
		clamp_hp(s, h)
		_resize(s, h)


## One Core of the hero goes, as when it is KO'd: back on the table, or to its player with worn cores.
func let_core_go(s: GameState, h: HeroState, cid: String) -> void:
	var c: CoreState = s.core(cid)
	if h == null or c == null or not h.cores.has(cid):
		return
	h.cores.remove_at(h.cores.find(cid))
	if s.settings.spent_cores():
		fling_core(s, c, "loose")
	else:
		c.place = CoreState.IN_INVENTORY
		c.holder = ""
		c.picked_by = ""
		s.player(c.owner).inventory.append(c.id)


## What marks on the hero add to a stat (MARK_HITTERS).
func _mark_stat(s: GameState, h: HeroState, key: String) -> int:
	var total: int = 0
	for m: Dictionary in s.lasting:
		if str(m.get("kind", "")) == "mark" and str(m.get("hero", "")) == h.id:
			total += JsonUtil.as_int(m.get(key, 0)) if key == "pwr" or key == "dmg" else 0
	return total


## GRUDGE: as a battle starts with both heroes in it, the one that named the other gets its Power for that battle.
func _grudges(s: GameState, index: int) -> void:
	if index < 0 or index >= s.battles.size():
		return
	var ids: PackedStringArray = JsonUtil.as_strings(s.battles[index].get("heroes", []))
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "grudge" or JsonUtil.as_bool(m.get("used", false)) \
				or not ids.has(str(m.get("hero", ""))) or not ids.has(str(m.get("against", ""))):
			continue
		m["used"] = true
		var h: HeroState = s.hero(str(m["hero"]))
		h.add_bonus(h.phase_bonus, "pwr", JsonUtil.as_int(m.get("pwr", 0)))
		s.event("grudge_met", {"hero": h.id, "against": m["against"], "pwr": m.get("pwr", 0), "card": m.get("card", "")})


## DMG given back (`t`: a HIT_BACK of GameState.triggers). It is never given back in turn.
func return_hit(s: GameState, t: Dictionary) -> void:
	var back: HeroState = s.hero(str(t.get("to", "")))
	if back == null or back.is_ko():
		return
	s.event("hit_back", {"hero": t.get("by", ""), "by": back.id, "amount": t.get("amount", 0), "card": t.get("card", "")})
	_returning = true
	hero_damage(s, s.hero(str(t.get("by", ""))), JsonUtil.as_int(t.get("amount", 0)), false, back.id, str(t.get("card", "")))
	_returning = false


## The match counts of a hit (2026-12-28): only the HP it really took off, so a hit for 5 on a hero with 2 HP is 2.
## The hero that dealt it is credited, its own side's heroes included; what a hero does to itself is a price, not DMG
## it dealt.
func _count_damage(s: GameState, h: HeroState, took: int, by: String, by_team: int = -1) -> void:
	if took <= 0:
		return
	h.lost += took
	h.taken_turn += took
	var source: HeroState = s.hero(by)
	if source != null and source != h:
		source.dealt += took
	if not quiet:
		var hit: Dictionary = {"by": by if source != null and source != h else "", "to": h.id, "team": _team_behind(s, h, by, by_team)}
		if source != null and source != h:
			# How far apart they were as it landed: by the time the cards in play answer, one of them may have flown.
			if source.is_on_map() and h.is_on_map():
				hit["far"] = Hex.distance(source.hex, h.hex) - (1 if source.big else 0) - (1 if h.big else 0)
			_note_trigger(s, "DEALT", hit)
		_note_trigger(s, "HURT", hit)


## Something the cards in play may answer ("Whenever …"). Kept only when one of them has such a line.
func _note_trigger(s: GameState, when: String, what: Dictionary) -> void:
	if not fx.watched(s, when):
		return
	var t: Dictionary = what.duplicate()
	t["when"] = when
	t["phase"] = s.phase
	t["done"] = []
	s.triggers.append(t)


## The team a hit on `h` comes from, -1 when nobody's: the team of the hero that dealt it, of the card without a
## hero (`by_team`), of the trap (only the other side's springs), of the ball or knockback behind a ring-out.
func _team_behind(s: GameState, h: HeroState, by: String, by_team: int = -1) -> int:
	var source: HeroState = s.hero(by)
	if source != null:
		return s.team_of(source.owner)
	if by == "ring_out":
		return JsonUtil.as_int(s.ring_out_by.get(h.id, -1), -1)
	if by == "trap":
		return _other_team(s, h)
	return by_team


## A team that is not the hero's own (a trap that springs for it is always the other side's), -1 with none.
func _other_team(s: GameState, h: HeroState) -> int:
	for p: PlayerState in s.players:
		if s.team_of(p.slot) != s.team_of(h.owner):
			return s.team_of(p.slot)
	return -1


## WARDED (DQ2, Marko 2026-12-09 and 2026-12-11): outside the Battle phase the hero takes no DMG and no knockback
## unless it is its own side's doing (`team`): the DMG its own card costs is paid, and a ring-out it rolled itself
## into costs as ever. An opponent's hero, card or trap, a ring-out an opponent's ball caused, terrain and a
## status (Fire, a Virus Cloud, Infected) do nothing to it.
func warded_from(s: GameState, h: HeroState, team: int) -> bool:
	return s.phase != GameState.PHASE_BATTLE and team != s.team_of(h.owner) and has_status(s, h, "warded")


# --- a hero that would be KO'd (GDD 10, JO1, 2026-11-30) ---------------------------------

## The cards in the hand of `h`'s player that may answer its KO: one WOULD_KO line, and playable for `h` now (its
## colour, its first tag, the energy), as [card, the hero it is played for]. A card once, or once for each hero that can
## save the falling one with it (SAVE FRIENDLY).
func ko_reactions(s: GameState, h: HeroState) -> Array:
	var out: Array = []
	var seen: Array = []
	var p: PlayerState = s.player(h.owner)
	if p == null:
		return out
	for cid: String in p.hand:
		var card: CardDef = catalog.get_card(cid)
		if seen.has(cid) or card == null or card.effects_when("WOULD_KO").is_empty():
			continue
		seen.append(cid)
		# "When a friendly Hero in Range would be KO'd": played for another hero, which has this one in its range.
		var savers: Array[HeroState] = [h]
		if _saves_a_friend(card):
			savers = s.heroes_of(h.owner).filter(func(o: HeroState) -> bool:
				return o != h and o.is_on_map() and not o.is_hidden() and not o.has_status("dying") and h.is_on_map() and in_range(s, o, h))
		for by: HeroState in savers:
			var copy: GameState = GameState.from_dict(s.to_dict())
			if play_reaction(copy, h.owner, cid, copy.hero(by.id), copy.hero(h.id)).is_empty():
				out.append([cid, by.id])
	return out


## Is it a card that keeps a friendly hero up (SAVE FRIENDLY on its WOULD_KO line), not the one it is played for?
func _saves_a_friend(card: CardDef) -> bool:
	return card.effects_when("WOULD_KO").any(func(e: FxEffect) -> bool: return e.has_verb("SAVE"))


## Plays a WOULD_KO card for the hero that would be KO'd: in any phase, paid at once; the colour and the first tag
## still have to fit.
func play_reaction(s: GameState, slot: int, cid: String, h: HeroState, falls: HeroState = null) -> String:
	falling = falls.id if falls != null else h.id
	var err: String = _play(s, slot, cid, h.id, false, h, "", "", true)
	falling = ""
	return err


## `h` is at 0 HP. With a card its player may answer with, the KO waits for that answer (the hero is "dying": no hit
## reaches it meanwhile); a hero whose form keeps it at 0 HP is saved; otherwise it falls.
func settle_fall(s: GameState, h: HeroState, by: String) -> void:
	if h == null or h.is_ko():
		return
	if has_status(s, h, "undead"):
		h.statuses.erase("dying")
		h.hp = 0
		s.event("saved", {"hero": h.id, "by": "undead"})
		return
	# A card just kept it up (SAVE).
	if h.hp > 0:
		h.statuses.erase("dying")
		return
	if not ko_reactions(s, h).is_empty():
		h.statuses["dying"] = -1
		fx.ask_ko_reaction(s, h, by)
		return
	fall(s, h, by)


## The KO itself; `by` dealt the hit (its team is whose doing the hero's leaving its stage is).
func fall(s: GameState, h: HeroState, by: String) -> void:
	if h == null or h.is_ko():
		return
	h.statuses.erase("dying")
	var was: StageState = begin_move(s, h)
	var tags: Array = Array(tags_now(s, h))
	var form: String = stat_card(h).id if stat_card(h) != null else ""
	var wt: int = card_weight(h)
	knock_out(s, h, by)
	var source: HeroState = s.hero(by)
	# Whose doing it was ("if you KO'd an Opponent's Hero last turn", DQ2): the team of the hero that dealt it, or
	# of the ball that rang the hero out when the ring-out's DMG took it (Marko 2026-12-09). A trap's, a status's
	# or the turn's end is nobody's.
	s.kos.append({"turn": s.turn, "hero": h.id, "tags": tags, "by": by, "form": form, "wt": wt,
		"team": _team_behind(s, h, by) if source != null or by == "ring_out" else -1})
	end_move(s, h, was, s.team_of(source.owner) if source != null else -1)
	_drop_dead_targets(s)
	_check_win(s)


func heal(s: GameState, h: HeroState, amount: int) -> void:
	# A form that stays at 0 HP cannot heal.
	if has_status(s, h, "undead"):
		return
	h.hp = mini(h.hp + amount, max_hp(s, h))
	# "Healing removes it" (Infected, GDD 10, JO1).
	if amount > 0 and h.statuses.has(INFECTED):
		h.statuses.erase(INFECTED)
		s.event("cured", {"hero": h.id})


## The log's line of a heal: what the hero really got, nothing when it was at full HP already.
func note_heal(s: GameState, h: HeroState, had: int, more: Dictionary = {}) -> void:
	if h.hp <= had:
		return
	var e: Dictionary = {"hero": h.id, "amount": h.hp - had, "hp": h.hp}
	e.merge(more)
	s.event("heal", e)


## A lost battle's damage: at least half of it (rounded up) lands on the hero; the rest the loser
## may take as cards from the hand, one card per DMG (Marko, 2026-11-02). The deck
## never takes damage and the match is never lost by running out of cards.
static func hero_share(amount: int) -> int:
	return (amount + 1) / 2


## What a pending hit (DECISION_DAMAGE) does to that one of its targets: some are hit harder than others ("harder").
static func hit_amount(d: Dictionary, target: String) -> int:
	var amount: int = JsonUtil.as_int(d.get("amount", 0))
	return JsonUtil.as_int(JsonUtil.as_dict(JsonUtil.as_dict(d.get("harder", {})).get(target, {})).get("amount", amount))


## How much of it has to land on that hero, not on cards from the hand.
static func hit_min(d: Dictionary, target: String) -> int:
	var least: int = JsonUtil.as_int(d.get("min_hero", hero_share(JsonUtil.as_int(d.get("amount", 0)))))
	return JsonUtil.as_int(JsonUtil.as_dict(JsonUtil.as_dict(d.get("harder", {})).get(target, {})).get("min_hero", least))


## Cards from the hand to the graveyard in place of damage (one per DMG); `by` is the hitter.
func hand_damage(s: GameState, p: PlayerState, cards: PackedStringArray, by: String = "") -> void:
	if cards.is_empty():
		return
	for cid: String in cards:
		var at: int = p.hand.find(cid)
		if at < 0:
			continue
		_hand_to_grave(s, p, cid)
	var info: Dictionary = {"player": p.slot, "cards": Array(cards), "amount": cards.size(), "hand": p.hand.size()}
	if not by.is_empty():
		info["by"] = by
	s.event("hand_damage", info)


## Cards of the hand go to the graveyard: discarded by an effect or as a price (`why`). `picked_by`: the slot of the
## player who picked it, when that was not its owner.
func discard_cards(s: GameState, slot: int, cards: PackedStringArray, why: String = "", picked_by: String = "") -> void:
	var p: PlayerState = s.player(slot)
	for cid: String in cards:
		var at: int = p.hand.find(cid)
		if at < 0:
			continue
		_hand_to_grave(s, p, cid)
		var info: Dictionary = {"player": slot, "card": cid}
		if not why.is_empty():
			info["why"] = why
		if not picked_by.is_empty():
			info["picked_by"] = picked_by.to_int()
		s.event("discard", info)


## One card discarded, whatever for: a price, an effect, in place of DMG ("Whenever you discard a card").
func _hand_to_grave(s: GameState, p: PlayerState, cid: String) -> void:
	p.hand.remove_at(p.hand.find(cid))
	p.graveyard.append(cid)
	_note_trigger(s, "DISCARDED", {"player": p.slot, "card": cid})


## A card that was in play goes to its player's graveyard, or back to the hand when a card in play says so (TO_HAND).
func to_grave(s: GameState, slot: int, cid: String) -> void:
	# A token Evolution comes from no deck and goes to no graveyard.
	if catalog.get_card(cid) != null and catalog.get_card(cid).token:
		return
	var p: PlayerState = s.player(slot)
	var by: String = fx.brings_back(s, slot, cid)
	if by.is_empty():
		p.graveyard.append(cid)
		return
	p.hand.append(cid)
	s.event("back_to_hand", {"card": cid, "player": slot, "by": by})


func knock_out(s: GameState, h: HeroState, by: String = "") -> void:
	# What it does as it loses its battle by a KO reaches as far as it did where it stood.
	if s.phase == GameState.PHASE_BATTLE and h.is_on_map() and s.battle_index >= 0 and s.battle_index < s.battles.size() \
			and JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])).has(h.id):
		var fell_at: Dictionary = JsonUtil.as_dict(s.battles[s.battle_index].get("fell", {}))
		fell_at[h.id] = [Hex.to_json(h.hex), stat(s, h, "rng"), h.big]
		s.battles[s.battle_index]["fell"] = fell_at
	# "When a Hero on this Stage is KO'd, their player draws 2 cards" (KO_DRAW on the stage's card), or each player.
	var ko_draw: int = stage_word(s, h, "KO_DRAW") if h.is_on_map() else 0
	if ko_draw > 0:
		var each: bool = stage_says(s, h, "KO_DRAW", "EACH")
		for who: PlayerState in s.players:
			if each or who.slot == h.owner:
				draw(s, who, ko_draw)
	h.zone = HeroState.ZONE_KO
	h.statuses.erase(GIANT)
	# The body it wore is gone with it; the hero it swapped with is back in its own numbers.
	end_swap(s, h, "ko")
	_drop_zippers_of(s, h)
	var p: PlayerState = s.player(h.owner)
	for cid: String in h.equipment:
		to_grave(s, p.slot, cid)
	for cid: String in h.evolutions:
		to_grave(s, p.slot, cid)
	if not h.temp_evo.is_empty():
		to_grave(s, p.slot, h.temp_evo)
	h.equipment = PackedStringArray()
	h.evolutions = PackedStringArray()
	h.copy_card = ""
	h.copy_wt = 0
	h.copy_tags = PackedStringArray()
	h.temp_evo = ""
	h.temp_until = 0
	# Out of its evolutions it is its own size again.
	_resize(s, h)
	# What it held goes into the event: its cores are thrown out of it on the screen.
	var held: Array = []
	if s.settings.spent_cores():
		for cid: String in h.cores:
			if s.core(cid) != null:
				held.append(s.core(cid).kind)
	_drop_cores(s, h)
	h.statuses.clear()
	h.kept_tags = PackedStringArray()
	h.handed = PackedStringArray()
	s.lasting = s.lasting.filter(func(m: Dictionary) -> bool: return not (["sleep", "mark"].has(str(m.get("kind", ""))) and str(m.get("hero", "")) == h.id))
	h.stun_by = ""
	h.tie_turns = 0
	h.locked_with = PackedStringArray()
	_lost_active(s, h)
	var fell: Dictionary = {"hero": h.id}
	if not held.is_empty():
		fell["cores"] = held
	s.event("ko", fell)
	_release_stunned_by(s, h)
	# Walls that stand until one of two heroes is KO'd.
	for i: int in range(s.walls.size() - 1, -1, -1):
		if s.walls[i].until_ko.has(h.id):
			s.event("wall_gone", {"id": s.walls[i].id, "why": "ko"})
			s.walls.remove_at(i)
	# "If X KO's an Opponent's Hero this turn, search your deck …": asked once what is under way is over. BY {Hero}: only
	# a KO that hero of the player's dealt.
	for i: int in range(s.turn_mods.size() - 1, -1, -1):
		var m: Dictionary = s.turn_mods[i]
		if str(m.get("kind", "")) == "ko_search" and s.team_of(JsonUtil.as_int(m.get("player", -1), -1)) != s.team_of(h.owner):
			var look: PackedStringArray = JsonUtil.as_strings(m["args"])
			var only: int = look.find("BY")
			if only >= 0:
				var dealt: HeroState = s.hero(by)
				if dealt == null or dealt.owner != JsonUtil.as_int(m["player"]) or not hero_is(s, dealt, look[only + 1]):
					continue
				look = look.slice(0, only)
			s.turn_mods.remove_at(i)
			s.triggers.append({"when": "KO_SEARCH", "player": m["player"], "args": Array(look), "card": m.get("card", "")})
	# Points: every KO is worth its points to the other side, whoever's doing it was (its own card's, a mine's).
	# A ring-out and a KO at once count as the KO alone: the ring-out's point is no longer asked about.
	if s.settings.points():
		for i: int in range(s.pending.size() - 1, -1, -1):
			if str(s.pending[i].get("type", "")) == DECISION_RING_OUT and str(s.pending[i].get("hero", "")) == h.id:
				s.pending.remove_at(i)
		_score(s, _other_team(s, h), MatchSettings.POINTS_KO, "ko", {"hero": h.id})


## A hero that is KO'd as it leaves the map: one its form keeps at 0 HP ("If he … leaves the map … he is KO'd"), and one
## on its last stand, for which nothing goes off then (LAST_STAND, Marko 2026-12-29); one of those that can't be KO'd
## this turn is a hero like any other again, at 1 HP. True when it fell.
func _falls_off_map(s: GameState, h: HeroState, reason: String, by_team: int) -> bool:
	var stand: Dictionary = last_stand(s, h)
	if not stand.is_empty():
		s.turn_mods.erase(stand)
	if not has_status(s, h, "undead"):
		if stand.is_empty():
			return false
		if h.has_status("no_ko"):
			h.hp = maxi(h.hp, 1)
			return false
	s.event("ring_out", {"hero": h.id, "reason": reason})
	h.hp = 0
	h.statuses.erase("dying")
	var tags: Array = Array(tags_now(s, h))
	knock_out(s, h)
	s.kos.append({"turn": s.turn, "hero": h.id, "tags": tags, "team": by_team})
	_check_win(s)
	return true


## `by_team`: the team whose ball or knockback put the hero out (-1: nobody's, it fled or its shelter fell).
func ring_out(s: GameState, h: HeroState, reason: String, by_team: int = -1) -> void:
	s.ring_out_by.erase(h.id)
	if by_team >= 0:
		s.ring_out_by[h.id] = by_team
	if _falls_off_map(s, h, reason, by_team):
		return
	h.zone = HeroState.ZONE_STRIP
	h.statuses.erase(GIANT)
	var p: PlayerState = s.player(h.owner)
	# "… is not removed when X is ringed out" (PERMANENT RING_OUT, DQ2): that Equipment stays on.
	var stays_on: PackedStringArray = PackedStringArray()
	for cid: String in h.equipment:
		if permanent(cid, true):
			stays_on.append(cid)
		else:
			to_grave(s, p.slot, cid)
	h.equipment = stays_on
	h.handed = PackedStringArray(Array(h.handed).filter(func(cid: String) -> bool: return stays_on.has(cid)))
	_resize(s, h)
	_scatter_cores(s, h)
	h.tie_turns = 0
	h.locked_with = PackedStringArray()
	_lost_active(s, h)
	# Points: the hero its own player threw in this roll missed, whatever sent it out (another thrown ball, a mine).
	var miss: bool = s.settings.points() and _thrown.has(h.id)
	var out: Dictionary = {"hero": h.id, "reason": reason}
	if miss:
		out["miss"] = true
	s.event("ring_out", out)
	_note_trigger(s, "RINGED_OUT", {"to": h.id})
	_release_stunned_by(s, h)
	# "If an Opponent's Hero is ringed out in this Battle Phase, draw 1 card": once, for whoever armed it.
	if s.phase == GameState.PHASE_BATTLE:
		for i: int in s.turn_mods.size():
			var rm: Dictionary = s.turn_mods[i]
			if str(rm.get("kind", "")) == "ring_out_draw" and s.team_of(JsonUtil.as_int(rm.get("player", 0))) != s.team_of(h.owner):
				s.turn_mods.remove_at(i)
				draw(s, s.player(JsonUtil.as_int(rm.get("player", 0))), JsonUtil.as_int(rm.get("amount", 1)))
				break
	# Every ring-out costs 1 DMG (Marko 2026-11-07, in place of wall damage): with a card in the
	# hand the player may discard one instead (the usual damage decision, nothing has to land on
	# the hero); with none it lands at once. A hero at 1 HP can be knocked out by it.
	# A warded hero an opponent rang out owes nothing: there is nothing to ask.
	# Points (Marko 2026-12-28): that is what a miss costs. Any other ring-out costs no DMG: it is a point for the
	# other side, which the hero's player may buy off with `ring_out_cards` cards from the hand.
	if s.settings.points() and not miss and reason == "fled" and h.has_status("no_point"):
		# "After the Battle, they are ringed out. Your Opponent gets no point for it."
		h.statuses.erase("no_point")
	elif s.settings.points() and not miss:
		# With too few cards in the hand its player is asked all the same and can only let the point go: the point is
		# theirs to see, and a KO that comes with the ring-out (a mine's DMG in the same roll) takes its place.
		if s.settings.ring_out_cards <= 0:
			_score(s, _other_team(s, h), MatchSettings.POINTS_RING_OUT, "ring_out", {"hero": h.id})
		else:
			_ask_ring_out(s, {"type": DECISION_RING_OUT, "player": h.owner, "hero": h.id, "cards": s.settings.ring_out_cards,
				"team": _other_team(s, h), "ring_out": true})
	elif s.player(h.owner).hand.is_empty() or warded_from(s, h, by_team):
		hero_damage(s, h, RING_OUT_DAMAGE, false, "ring_out")
	else:
		_ask_ring_out(s, {"type": DECISION_DAMAGE, "player": h.owner, "winner": "", "by": "ring_out",
			"amount": RING_OUT_DAMAGE, "targets": [h.id], "min_hero": 0, "ring_out": true})


## Ring-outs waiting together are answered one by one, the player with the initiative first (Marko 2026-12-25).
func _ask_ring_out(s: GameState, d: Dictionary) -> void:
	var who: int = JsonUtil.as_int(d.get("player", -1), -1)
	var at: int = s.pending.size()
	for i: int in s.pending.size():
		var q: Dictionary = s.pending[i]
		if JsonUtil.as_bool(q.get("ring_out", false)) and _turn_rank(s, JsonUtil.as_int(q.get("player", -1), -1)) > _turn_rank(s, who):
			at = i
			break
	s.pending.insert(at, d)


## How many seats after the one with the initiative `slot` comes this turn (0: it has the initiative).
func _turn_rank(s: GameState, slot: int) -> int:
	var at: int = s.initiative
	for i: int in s.players.size():
		if at == slot:
			return i
		at = _next_slot(s, at)
	return s.players.size()


## Cores fall off a ringed-out hero and the game throws them onto random free hexes
## (not on a stage); each keeps its face state.
func _scatter_cores(s: GameState, h: HeroState) -> void:
	if s.settings.spent_cores():
		_shed_cores(s, h, "ring_out")
		return
	for cid: String in h.cores:
		var c: CoreState = s.core(cid)
		if c == null:
			continue
		c.holder = ""
		c.picked_by = ""
		var options: Array[Vector2i] = []
		for a: Vector2i in s.map().cells():
			if _core_spot_error(s, c, a, -1).is_empty():
				options.append(a)
		if options.is_empty():
			c.place = CoreState.IN_INVENTORY
			s.player(c.owner).inventory.append(c.id)
			continue
		c.hex = options[s.random_int(options.size())]
		c.place = CoreState.ON_FIELD
		s.event("core_scattered", {"core": c.id, "hex": Hex.to_json(c.hex)})
	h.cores = PackedStringArray()


## Cores fall off a KO'd hero and go back to their owners, who put them anywhere in their
## own half.
func _drop_cores(s: GameState, h: HeroState) -> void:
	if s.settings.spent_cores():
		_shed_cores(s, h, "ko")
		return
	for cid: String in h.cores:
		var c: CoreState = s.core(cid)
		if c == null:
			continue
		c.place = CoreState.IN_INVENTORY
		c.holder = ""
		c.picked_by = ""
		s.player(c.owner).inventory.append(c.id)
	h.cores = PackedStringArray()


# =====================================================================================
# Spent cores (GDD 10a, MatchSettings.CORES_SPENT)
# =====================================================================================

## A hero that touches a core carries it, up to MatchSettings.core_carry; everyone sees what it carries. A hero that
## carries all it can leaves the core on the table (the ball pushes it, _push_cores_from_under), and so does the hero
## the core was just knocked off, while that battle's knockbacks fly.
func _carry_core(s: GameState, h: HeroState, c: CoreState, touched: bool = true) -> void:
	if c.place != CoreState.ON_FIELD or c.locked or h.cores.size() >= s.settings.core_cap() or c.fell_from == h.id:
		return
	# The mines under it go off for whoever takes it, its own too; the hero still has the core, unless it vanished.
	if _set_off(s, h, c, touched):
		return
	h.cores.append(c.id)
	c.place = CoreState.ON_HERO
	c.holder = h.id
	c.face_up = true
	c.fell_from = ""
	s.event("core_activated", {"core": c.id, "hero": h.id, "kind": c.kind})
	_spring_core_traps(s, h, c)


## Spent cores: a core lying under hero `h` (it could not take it) is pushed to the nearest free hex, the one
## farthest from the ball's centre.
func _push_cores_from_under(s: GameState, h: HeroState) -> void:
	if h == null or not h.is_on_map():
		return
	for a: Vector2i in s.footprint(h):
		var c: CoreState = s.core_at(a)
		# A core in its crystal stays where it is: the ball lies over it.
		if c == null or c.locked:
			continue
		# A meal its cook stopped on with nobody to serve moves beside the ball; any other special core is used by
		# the touch, and with worn cores a ball takes every core it stops on.
		var plate: bool = c.is_meal() and c.cook == h.id
		if not plate and (not s.settings.spent_cores() or not c.special.is_empty()):
			continue
		var from: Vector2i = c.hex
		var to: Vector2i = _farthest(_core_spots_near(s, c, from), h.hex, from)
		if to == from:
			continue
		c.hex = to
		s.event("core_pushed", {"core": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(to), "hero": h.id})


## The free hexes nearest to `center` a core may lie on (the hex itself when it is free), all at one distance.
func _core_spots_near(s: GameState, c: CoreState, center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r: int in range(0, s.settings.map_size * 2 + 1):
		for a: Vector2i in Hex.ring(center, r):
			if s.map().contains(a) and _core_spot_error(s, c, a, -1).is_empty():
				out.append(a)
		if not out.is_empty():
			return out
	return out


## Whether a core on `a` would touch a ball: a hero's ball lies on that hex or on one beside it.
func touches_a_ball(s: GameState, a: Vector2i) -> bool:
	for h: HeroState in s.heroes:
		if h.is_on_map() and Hex.distance(a, h.hex) <= (2 if h.big else 1):
			return true
	return false


## A core nobody holds goes back on the table: a random free hex off the stages, never where it would touch a
## ball. `why`: spent | ring_out | ko | edge | loose.
func fling_core(s: GameState, c: CoreState, why: String) -> void:
	c.holder = ""
	c.picked_by = ""
	c.place = CoreState.UNPLACED
	# One of Bochet's cores is gone when its hero loses it, whatever way.
	if c.is_bochet():
		_remove_core(s, c, why)
		return
	var options: Array[Vector2i] = []
	var beside: Array[Vector2i] = []
	for a: Vector2i in s.map().cells():
		if not _core_spot_error(s, c, a, -1).is_empty():
			continue
		beside.append(a)
		if not touches_a_ball(s, a):
			options.append(a)
	# A table with no hex clear of the balls: beside a ball rather than nowhere.
	if options.is_empty():
		options = beside
	if options.is_empty():
		s.cores.erase(c)
		s.event("core_lost", {"core": c.id, "why": why})
		return
	c.hex = options[s.random_int(options.size())]
	c.place = CoreState.ON_FIELD
	c.face_up = true
	s.event("core_scattered", {"core": c.id, "hex": Hex.to_json(c.hex), "why": why})


## Every core hero `h` carries flies off it (ring-out, KO): each to a random hex, as a spent one.
func _shed_cores(s: GameState, h: HeroState, why: String) -> void:
	var ids: PackedStringArray = h.cores.duplicate()
	h.cores = PackedStringArray()
	for cid: String in ids:
		var c: CoreState = s.core(cid)
		if c != null:
			fling_core(s, c, why)


## Why `slot` may not spend core `cid` of hero `hero_id` now; "" when it may. A core is spent in a card round, when
## it is the player's turn to act, in place of a card: by the hero cards go to (the activated hero; in a battle, a
## hero of the player in it), and in a battle by one hero a side.
func spend_core_error(s: GameState, slot: int, hero_id: String, cid: String, data: Variant = null) -> String:
	if not s.settings.spent_cores():
		return "cores are not spent in this match"
	if not [GameState.PHASE_PREROLL, GameState.PHASE_POSTROLL, GameState.PHASE_BATTLE].has(s.phase) or s.round_over:
		return "a core is spent in a card round"
	if s.to_act != slot or not s.pending.is_empty():
		return "not your turn"
	if pass_only(s, slot):
		return PASS_ONLY_WHY
	var h: HeroState = s.hero(hero_id)
	var c: CoreState = s.core(cid)
	if h == null or c == null or h.owner != slot or not h.cores.has(cid):
		return "that hero does not carry that core"
	if not card_context_heroes(s, slot).has(h):
		return "only the hero your cards go to now may spend a core"
	var err: String = _core_use_error(s, h, c)
	# `data`: the move's own fields, when a move is being checked (null: only whether the core may be spent now).
	if err.is_empty() and data != null:
		err = _core_target_error(s, h, c, JsonUtil.as_dict(data))
	if not err.is_empty():
		return err
	if s.phase == GameState.PHASE_BATTLE:
		var spent: Dictionary = JsonUtil.as_dict(s.battles[s.battle_index].get("cores_spent", {}))
		if spent.has(str(s.team_of(slot))):
			return "your side has spent a core in this battle"
	return ""


## Why core `c` cannot be used by `h` at this point of the turn ("" when it can): the kinds that have their own
## moment say so here.
func _core_use_error(s: GameState, h: HeroState, c: CoreState) -> String:
	match c.kind:
		"again":
			return "another throw is spent when the balls have stopped"
		"giant":
			if s.phase != GameState.PHASE_PREROLL or not _rollers(s).has(h):
				return "the giant ball is spent before your hero's throw"
		"wave", "hand":
			if s.phase == GameState.PHASE_BATTLE:
				return "not in a battle"
			if not h.is_on_map():
				return "your hero is not on the map"
	return ""


## What a core still needs to be told: Bochet's hand moves the ball `target` to `hex`. "" when the move says it all.
func _core_target_error(s: GameState, h: HeroState, c: CoreState, data: Dictionary) -> String:
	if c.kind != "hand":
		return ""
	var target: HeroState = s.hero(str(data.get("target", "")))
	if target == null or not hand_options(s, h).has(target.id):
		return "pick a ball on the map for Bochet's hand"
	if not data.has("hex") or not JsonUtil.as_array(hand_options(s, h)[target.id]).has(Hex.to_json(JsonUtil.as_hex(data["hex"]))):
		return "Bochet's hand puts the ball on a free hex up to %d away" % MatchSettings.HAND_REACH
	return ""


## Where Bochet's hand, spent by `h`, may put each ball: hero id -> [[q, r], ...]. Any ball on the map, its own
## too, onto a hex up to HAND_REACH away where it has room; not a ball warded from the other side.
func hand_options(s: GameState, h: HeroState) -> Dictionary:
	var out: Dictionary = {}
	for o: HeroState in s.heroes:
		if not o.is_on_map() or warded_from(s, o, s.team_of(h.owner)):
			continue
		var spots: Array = []
		for a: Vector2i in Hex.spiral(o.hex, MatchSettings.HAND_REACH):
			if a != o.hex and s.is_free(a, o.big, o):
				spots.append(Hex.to_json(a))
		if not spots.is_empty():
			out[o.id] = spots
	return out


## The cores `slot` may spend now: [{"hero": id, "core": id, "kind": kind}], for whoever shows or picks them.
func spendable_cores(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not s.settings.spent_cores():
		return out
	for h: HeroState in s.heroes_of(slot):
		for cid: String in h.cores:
			if spend_core_error(s, slot, h.id, cid).is_empty():
				out.append({"hero": h.id, "core": cid, "kind": s.core(cid).kind})
	return out


## The core does its one thing and flies back onto the table. A stat core lasts as a card without a duration does:
## to the end of the phase, which in a battle is the battle. Energy from a core may go over the turn's most.
func _spend_core(s: GameState, h: HeroState, c: CoreState, data: Dictionary = {}) -> void:
	h.cores.remove_at(h.cores.find(c.id))
	c.holder = ""
	var amount: int = MatchSettings.CORE_GIVES.get(c.kind, 0)
	if s.phase == GameState.PHASE_BATTLE and s.battle_index >= 0 and s.battle_index < s.battles.size():
		var spent: Dictionary = JsonUtil.as_dict(s.battles[s.battle_index].get("cores_spent", {}))
		spent[str(s.team_of(h.owner))] = c.kind
		s.battles[s.battle_index]["cores_spent"] = spent
	s.event("core_spent", {"core": c.id, "kind": c.kind, "hero": h.id, "player": h.owner, "amount": amount})
	fx.on_core_used(s, h)
	match c.kind:
		"en":
			s.player(h.owner).energy += amount
		"pwr", "dmg", "kb":
			h.add_bonus(h.phase_bonus, c.kind, amount)
		"giant":
			h.statuses[GIANT] = 1
			_resize(s, h)
		"wave":
			_shockwave(s, h)
		"hand":
			_hand_moves(s, h, s.hero(str(data.get("target", ""))), JsonUtil.as_hex(data.get("hex", null)))
	if c.is_bochet():
		_remove_core(s, c, "spent")
	else:
		fling_core(s, c, "spent")


# --- Mines (GDD 10a) ----------------------------------------------------------------------

func mines_of(s: GameState, slot: int) -> Array[Dictionary]:
	return s.mines.filter(func(m: Dictionary) -> bool: return JsonUtil.as_int(m.get("owner", -1), -1) == slot)


func mines_under(s: GameState, cid: String) -> Array[Dictionary]:
	return s.mines.filter(func(m: Dictionary) -> bool: return str(m.get("core", "")) == cid)


## Why `slot` may not plant a mine of `kind` under core `cid`; "" when it may. A mine goes under one of the eight
## cores lying on the table; a player's mines lie under different cores, differ in kind, and one at most is large.
## Both players may mine the same core.
func plant_mine_error(s: GameState, slot: int, cid: String, kind: String) -> String:
	if not s.settings.mines_on():
		return "no mines in this match"
	if not MatchSettings.MINE_KINDS.has(kind):
		return "no such mine"
	var mine: Array[Dictionary] = mines_of(s, slot)
	if mine.size() >= MatchSettings.MINES_EACH:
		return "your mines are all planted"
	var c: CoreState = s.core(cid)
	if c == null or c.place != CoreState.ON_FIELD or c.is_bochet() or not MatchSettings.CORE_KINDS.has(c.kind):
		return "a mine goes under one of the eight cores on the table"
	for m: Dictionary in mine:
		if str(m.get("core", "")) == cid:
			return "your other mine lies under that core"
		if str(m.get("kind", "")) == kind:
			return "your mines must differ"
		if MatchSettings.BIG_MINES.has(kind) and MatchSettings.BIG_MINES.has(str(m.get("kind", ""))):
			return "one large mine at a time"
	return ""


## Every mine `slot` may plant now: [{"core": id, "kind": kind}].
func mine_choices(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not s.settings.mines_on() or mines_of(s, slot).size() >= MatchSettings.MINES_EACH:
		return out
	for c: CoreState in s.cores:
		for kind: String in MatchSettings.MINE_KINDS:
			if plant_mine_error(s, slot, c.id, kind).is_empty():
				out.append({"core": c.id, "kind": kind})
	return out


## The log says only that the player planted: where and what stays its secret (the log goes to every seat).
func _plant_mine(s: GameState, slot: int, cid: String, kind: String) -> void:
	s.mines_made += 1
	s.mines.append({"id": "mine:%d" % s.mines_made, "owner": slot, "kind": kind, "core": cid, "shown": false})
	s.event("mine_planted", {"player": slot})


## The seat that plants the next of the first mines: from `setup_turn` on, the first that still has one to plant
## and somewhere to plant it; -1 when all lie.
func next_to_plant(s: GameState) -> int:
	var slot: int = s.setup_turn
	for _i: int in s.players.size():
		if not s.player(slot).surrendered and not mine_choices(s, slot).is_empty():
			return slot
		slot = _next_slot(s, slot)
	return -1


func _apply_setup_mine(s: GameState, m: Move) -> String:
	if m.type != Move.PLANT_MINE:
		return "plant a mine"
	if m.player != next_to_plant(s):
		return "not your turn to plant"
	var err: String = plant_mine_error(s, m.player, m.str_arg("core"), m.str_arg("kind"))
	if not err.is_empty():
		return err
	_plant_mine(s, m.player, m.str_arg("core"), m.str_arg("kind"))
	s.setup_turn = _next_slot(s, m.player)
	return ""


## Without a manual setup the game plants everyone's first mines at random.
func _auto_mines(s: GameState) -> void:
	var slot: int = next_to_plant(s)
	while slot >= 0:
		var options: Array[Dictionary] = mine_choices(s, slot)
		var pick: Dictionary = options[s.random_int(options.size())]
		_plant_mine(s, slot, str(pick["core"]), str(pick["kind"]))
		s.setup_turn = _next_slot(s, slot)
		slot = next_to_plant(s)


## On turn 3, 6, 9 ... every player plants again until it has MINES_EACH, all at the same time and in secret: the
## decisions wait together, each player answers its own. Fewer where the table has no core left for them.
func _mines_turn(s: GameState) -> void:
	if not s.settings.mines_on() or s.turn % MatchSettings.MINES_EVERY != 0:
		return
	for p: PlayerState in s.players:
		if p.surrendered:
			continue
		var own: Array[Dictionary] = mines_of(s, p.slot)
		var room: Dictionary[String, bool] = {}
		for choice: Dictionary in mine_choices(s, p.slot):
			room[str(choice["core"])] = true
		for _i: int in mini(MatchSettings.MINES_EACH - own.size(), room.size()):
			s.pending.append({"type": DECISION_PLANT_MINE, "player": p.slot})


## Where the first mine `slot` has to plant waits in the queue, -1 when it has none.
func plant_index(s: GameState, slot: int) -> int:
	for i: int in s.pending.size():
		var q: Dictionary = s.pending[i]
		if str(q.get("type", "")) == DECISION_PLANT_MINE and JsonUtil.as_int(q.get("player", -1), -1) == slot:
			return i
	return -1


## The one push the mines of those kinds give the ball that touched the core, the strongest of them (Marko
## 2026-12-25): "blast" (it flies away from the core, as every ball near it), "bounce" (back where it came from, as
## fast as it came), "stop", or "".
static func mine_push(kinds: Array) -> String:
	if kinds.has("blast"):
		return "blast"
	return "bounce" if kinds.has("spring") else ("stop" if kinds.has("glue") else "")


## What happens as the ball of `hero_id` touches core `cid`, for whoever runs the physics:
## - "push": the ball has no room for the core and pushes it; "over": it rolls over it (in its crystal, or it fell off
##   that very hero in this battle); "take": it takes it;
## - with "take" also "ball": mine_push, "gone": the core vanishes (a gulp), "kinds": the mines that go off.
## `taken`: cores the ball has already taken in this roll. The rules do the rest when the outcome is applied.
func core_touch(s: GameState, cid: String, hero_id: String, taken: int = 0) -> Dictionary:
	var c: CoreState = s.core(cid)
	var h: HeroState = s.hero(hero_id)
	if c == null or h == null or c.place != CoreState.ON_FIELD or c.locked or c.fell_from == h.id:
		return {"what": "over"}
	if c.is_meal() and c.cook == h.id:
		# The cook serves: the table finds the nearest of those friends within reach of the cook as it touches the meal
		# (CoreField), and the ball rolls over a meal nobody is near enough to get.
		var service: Dictionary = meal_service(s, h)
		service["what"] = "serve"
		return service
	if not c.special.is_empty():
		# A Ladybug, an Arrow or a meal takes no slot: it is used at once.
		return {"what": "take", "ball": "", "gone": true, "kinds": [], "special": c.special}
	if h.cores.size() + taken >= s.settings.core_cap():
		return {"what": "push"}
	# "… doesn't set off Mines" (NO_MINES).
	var kinds: Array = [] if has_status(s, h, "no_mines") else mines_under(s, cid).map(func(m: Dictionary) -> String: return str(m.get("kind", "")))
	return {"what": "take", "ball": mine_push(kinds), "gone": kinds.has("gulp"), "kinds": kinds}


## Does a blast move this hero (for the table: it moves the balls as the mine goes off)?
func blast_moves(s: GameState, h: HeroState) -> bool:
	return h != null and not h.is_ko() and not has_status(s, h, "immune_kb") and not warded_from(s, h, -1)


## Hero `h` takes core `c`: every mine under it goes off, whoever planted it. True when the core vanished (gulp): it
## comes up on a random hex and nobody has it. The damage waits until every ball of the roll lies where it stopped
## (_resolve_mines).
func _set_off(s: GameState, h: HeroState, c: CoreState, touched: bool) -> bool:
	var under: Array[Dictionary] = mines_under(s, c.id)
	if under.is_empty():
		return false
	var said: Array = []
	var kinds: Array = []
	# NO_MINES: they go with the core it takes, and do nothing.
	if has_status(s, h, "no_mines"):
		for m: Dictionary in under:
			s.mines.erase(m)
		s.event("mines_smashed", {"core": c.id, "hex": Hex.to_json(c.hex), "hero": h.id, "count": under.size()})
		return false
	for m: Dictionary in under:
		s.mines.erase(m)
		said.append({"id": m.get("id", ""), "owner": m.get("owner", -1), "kind": m.get("kind", "")})
		kinds.append(str(m.get("kind", "")))
	s.event("mines_set_off", {"core": c.id, "hex": Hex.to_json(c.hex), "hero": h.id, "mines": said,
		"touch": mine_push(kinds) if touched else ""})
	_fired.append({"core": c.id, "hero": h.id, "hex": c.hex, "kinds": kinds, "touched": touched})
	var gone: bool = kinds.has("gulp")
	if gone:
		fling_core(s, c, "gulp")
	if _mine_hold <= 0:
		_resolve_mines(s)
	return gone


## The mines that went off do their damage, in the order they went off and as nobody's doing (Marko 2026-12-25).
## Two under one core do not add up: a hero takes MINE_DAMAGE at most, from spikes (the hero that took the core) or a
## bomb (every ball within MINE_REACH hexes of the core as it went off, and the one that touched it). `touches`: what
## the table saw (RollOutcome.core_touches). It has thrown the balls of a blast already; without it (a card put a
## ball on the core, the grid) who is near is judged where the balls lie now, and a blast is a knockback straight away
## from the core, the farthest first.
func _resolve_mines(s: GameState, touches: Array[Dictionary] = []) -> void:
	var seen: Dictionary[String, int] = {}
	for i: int in touches.size():
		seen[str(touches[i].get("core", ""))] = i
	if not seen.is_empty():
		_fired.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return seen.get(str(a["core"]), 0) < seen.get(str(b["core"]), 0))
	while not _fired.is_empty():
		var f: Dictionary = _fired.pop_front()
		var taker: HeroState = s.hero(str(f["hero"]))
		var at: Vector2i = f["hex"]
		var kinds: Array = f["kinds"]
		var big: bool = kinds.has("bomb") or kinds.has("blast")
		var from_table: bool = seen.has(str(f["core"]))
		var near: Array[HeroState] = []
		if big and from_table:
			for id: String in JsonUtil.as_strings(touches[seen[str(f["core"])]].get("near", [])):
				if s.hero(id) != null:
					near.append(s.hero(id))
			if not near.has(taker):
				near.append(taker)
		elif big:
			for o: HeroState in s.heroes:
				if o.is_on_map() and ((o == taker and JsonUtil.as_bool(f["touched"])) \
						or Hex.distance(o.hex, at) - (1 if o.big else 0) <= MatchSettings.MINE_REACH):
					near.append(o)
			# The farthest first, so a blast leaves the near ones room to fly.
			near.sort_custom(func(a: HeroState, b: HeroState) -> bool:
				var da: int = Hex.distance(a.hex, at)
				var db: int = Hex.distance(b.hex, at)
				return da > db or (da == db and a.id < b.id))
		var hurt: Array[HeroState] = []
		if kinds.has("spikes"):
			hurt.append(taker)
		if big:
			var ids: Array = near.map(func(o: HeroState) -> String: return o.id)
			s.event("mine_blast", {"kinds": kinds.filter(func(k: String) -> bool: return MatchSettings.BIG_MINES.has(k)),
				"hex": Hex.to_json(at), "hit": ids})
		if kinds.has("bomb"):
			for o: HeroState in near:
				if not hurt.has(o):
					hurt.append(o)
		for o: HeroState in hurt:
			hero_damage(s, o, MatchSettings.MINE_DAMAGE, false, "mine")
		if kinds.has("blast") and not from_table:
			_throw_from(s, at, near, MatchSettings.MINE_REACH, MatchSettings.MINE_PUSH)


## Cores the balls pushed ahead of them (RollOutcome.cores_moved) lie where the table left them, or on the nearest
## free hex; over the edge one comes back on a random hex. A mine goes with its core.
func _apply_cores_moved(s: GameState, o: RollOutcome) -> void:
	for cid: Variant in o.cores_moved:
		var c: CoreState = s.core(str(cid))
		if c == null or c.place != CoreState.ON_FIELD or not s.settings.spent_cores():
			continue
		var to: Array = JsonUtil.as_array(o.cores_moved[cid])
		var from: Vector2i = c.hex
		var spots: Array[Vector2i] = []
		if to.size() == 2:
			spots = _core_spots_near(s, c, Vector2i(JsonUtil.as_int(to[0]), JsonUtil.as_int(to[1])))
		if spots.is_empty():
			fling_core(s, c, "edge")
			continue
		c.hex = spots[s.random_int(spots.size())]
		s.event("core_pushed", {"core": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(c.hex), "hero": ""})


## Player `slot` looks under `cores` for mines ("reveal a Core" with spent cores, where every core lies open): only that
## player learns what lies there (Marko 2026-12-26).
func look_for_mines(s: GameState, slot: int, cores: Array) -> int:
	var found: int = 0
	for id: Variant in cores:
		for m: Dictionary in mines_under(s, str(id)):
			# A find is a mine it did not know of: not its own, nor one it has looked at before (Marko 2026-12-27).
			if not mine_known(m, slot) and not sees_mines(s, slot):
				if not JsonUtil.as_bool(m.get("shown", false)):
					found += 1
				var seen: Array = JsonUtil.as_array(m.get("seen_by", []))
				seen.append(slot)
				m["seen_by"] = seen
	# The log goes to every seat: it says where the player looked, not what lies there.
	s.event("mines_looked", {"player": slot, "cores": cores})
	return found


## Whether player `slot` knows where mine `m` lies and what it is: its own, or one it has looked at.
static func mine_known(m: Dictionary, slot: int) -> bool:
	if slot < 0:
		return false
	return JsonUtil.as_int(m.get("owner", -1), -1) == slot \
		or JsonUtil.as_array(m.get("seen_by", [])).any(func(x: Variant) -> bool: return JsonUtil.as_int(x, -1) == slot)


## SEE_MINES: "While the equipped Hero is activated, you see all Mines on the map."
func sees_mines(s: GameState, slot: int) -> bool:
	var h: HeroState = s.active_hero(slot) if slot >= 0 else null
	return h != null and not h.is_ko() and fx.passive_word(s, h, "SEE_MINES")


# --- Hidden things on the map (GDD 10b, DQ4) ----------------------------------------------

func hidden_of(s: GameState, slot: int, kind: String) -> Array[Dictionary]:
	return s.hidden.filter(func(x: Dictionary) -> bool: return str(x.get("kind", "")) == kind and JsonUtil.as_int(x.get("owner", -1), -1) == slot)


## Puts one down at `hex`: with `most` of the kind out already, the player's oldest goes. The log says that one was put
## down, and by whom, never where.
func hide_thing(s: GameState, kind: String, h: HeroState, card: String, hex: Vector2i, most: int, dmg: int = 0) -> void:
	var mine: Array[Dictionary] = hidden_of(s, h.owner, kind)
	while mine.size() >= maxi(most, 1):
		var old: Dictionary = mine.pop_front()
		s.hidden.erase(old)
		s.event("hidden_gone", {"id": old["id"], "kind": kind, "player": h.owner, "why": "replaced"})
	s.hidden_made += 1
	var thing: Dictionary = {"id": "hidden:%d" % s.hidden_made, "kind": kind, "owner": h.owner, "hero": h.id, "card": card, "hex": Hex.to_json(hex)}
	if dmg > 0:
		thing["dmg"] = dmg
	s.hidden.append(thing)
	s.event("hidden_put", {"id": thing["id"], "kind": kind, "player": h.owner, "hero": h.id, "card": card})


func hidden_thing(s: GameState, id: String) -> Dictionary:
	for x: Dictionary in s.hidden:
		if str(x.get("id", "")) == id:
			return x
	return {}


## A ball that came to stand on a hidden blade (a card put it there, or it stopped on it) touches it.
func touch_blades(s: GameState, h: HeroState) -> void:
	for x: Dictionary in s.hidden.duplicate():
		if h.is_on_map() and not h.is_ko() and str(x["kind"]) == "blade" and s.footprint(h).has(JsonUtil.as_hex(x["hex"])):
			_cut(s, x, h.id)


## The blades the balls of a roll touched, once every ball lies where it stopped, then those a ball lies on.
func _resolve_blades(s: GameState, o: RollOutcome) -> void:
	for t: Dictionary in o.blade_touches:
		var x: Dictionary = hidden_thing(s, str(t.get("id", "")))
		if not x.is_empty():
			_cut(s, x, str(t.get("ball", "")))
	for r: RollResult in o.results:
		var h: HeroState = s.hero(r.ball_id)
		if h != null:
			touch_blades(s, h)


## A blade cuts the ball that touched it: its DMG counts as the DMG of the hero that put it there. A companion's ball only
## makes it go.
func _cut(s: GameState, x: Dictionary, ball: String) -> void:
	s.hidden.erase(x)
	var h: HeroState = s.hero(ball)
	s.event("blade_cut", {"id": x["id"], "player": x["owner"], "hex": x["hex"], "hero": h.id if h != null else "", "by": x.get("hero", ""), "card": x.get("card", "")})
	if h != null and not h.is_ko():
		hero_damage(s, h, JsonUtil.as_int(x.get("dmg", 0)), false, str(x.get("hero", "")), str(x.get("card", "")), s.team_of(JsonUtil.as_int(x["owner"])))


## The mark `h` may move to instead of its throw: its own, in the Preroll phase, activated and about to roll. {} when
## there is none, it cannot be moved, or something lies on it.
func bloom_for(s: GameState, h: HeroState) -> Dictionary:
	if h == null or s.phase != GameState.PHASE_PREROLL or s.active_hero(h.owner) != h or not s.choices.get(h.owner, false) or no_roll(s, h) or held(s, h):
		return {}
	for x: Dictionary in hidden_of(s, h.owner, "bloom"):
		if str(x.get("hero", "")) == h.id and s.is_free(JsonUtil.as_hex(x["hex"]), h.big, h):
			return x
	return {}


# --- Bochet's cores (GDD 10a) -------------------------------------------------------------

## The status of a hero whose ball is giant for its throw.
const GIANT: String = "giant"


## A core leaves the match for good: one of Bochet's that was used, lost or replaced.
func _remove_core(s: GameState, c: CoreState, why: String) -> void:
	c.holder = ""
	c.place = CoreState.UNPLACED
	c.locked = false
	s.cores.erase(c)
	s.event("core_gone", {"core": c.id, "kind": c.kind, "why": why})


## As a turn begins: the core that fell last turn comes out of its crystal, and whoever lies on it has it at once
## (two balls: the nearer one, then turn order); then, on turn 3, 6, 9 ..., Bochet throws a new one, and takes back
## the old one if it still lies there.
func _bochet_turn(s: GameState) -> void:
	if not s.settings.spent_cores() or not s.settings.core_bochet or s.settings.core_cap() <= 0:
		return
	for c: CoreState in s.cores.duplicate():
		if not c.locked:
			continue
		c.locked = false
		var taker: HeroState = null
		var on_it: Array[HeroState] = []
		for h: HeroState in s.heroes:
			if not h.is_on_map() or Hex.distance(h.hex, c.hex) > (1 if h.big else 0):
				continue
			on_it.append(h)
			if h.cores.size() >= s.settings.core_cap():
				continue
			if taker == null or Hex.distance(h.hex, c.hex) < Hex.distance(taker.hex, c.hex) \
					or (Hex.distance(h.hex, c.hex) == Hex.distance(taker.hex, c.hex) and _turn_rank(s, h.owner) < _turn_rank(s, taker.owner)):
				taker = h
		s.event("bochet_core_unlocked", {"core": c.id, "kind": c.kind, "hex": Hex.to_json(c.hex), "hero": taker.id if taker != null else ""})
		if taker != null:
			_carry_core(s, taker, c)
		else:
			for h: HeroState in on_it:
				_push_cores_from_under(s, h)
	if s.turn <= 0 or s.turn % MatchSettings.BOCHET_EVERY != 0:
		return
	for c: CoreState in s.cores.duplicate():
		if c.is_bochet() and c.place == CoreState.ON_FIELD:
			_remove_core(s, c, "replaced")
	var kinds: Array[String] = MatchSettings.BOCHET_KINDS.filter(func(k: String) -> bool: return k != s.bochet_last)
	var spots: Array[Vector2i] = []
	var middle: Vector2i = s.map().center_cell()
	for r: int in range(MatchSettings.BOCHET_SPREAD, s.settings.map_size * 2 + 1):
		for a: Vector2i in Hex.spiral(middle, r):
			if s.map().contains(a) and _core_spot_error(s, null, a, -1).is_empty():
				spots.append(a)
		if not spots.is_empty():
			break
	if spots.is_empty():
		return
	s.bochet_made += 1
	var c := CoreState.new()
	c.id = "bochet:%d" % s.bochet_made
	c.kind = kinds[s.random_int(kinds.size())]
	c.owner = -1
	c.hex = spots[s.random_int(spots.size())]
	c.place = CoreState.ON_FIELD
	c.face_up = true
	c.locked = true
	s.bochet_last = c.kind
	s.cores.append(c)
	s.event("bochet_core", {"core": c.id, "kind": c.kind, "hex": Hex.to_json(c.hex)})


## The giant balls are their own size again (the throw is over, or never came).
func _end_giants(s: GameState) -> void:
	for h: HeroState in s.heroes:
		if h.statuses.has(GIANT):
			h.statuses.erase(GIANT)
			_resize(s, h)
			s.event("giant_over", {"hero": h.id})


## The shockwave: every other ball within WAVE_REACH hexes of `h`, a companion too, flies WAVE_PUSH hexes straight
## away from it, its own side's as well. A knockback like any other: what cannot be
## knocked back is not, and in the game the sim moves the balls.
func _shockwave(s: GameState, h: HeroState) -> void:
	var hit: Array[HeroState] = []
	for o: HeroState in s.heroes:
		if o != h and o.is_on_map() and Hex.distance(o.hex, h.hex) - (1 if o.big else 0) - (1 if h.big else 0) <= MatchSettings.WAVE_REACH:
			hit.append(o)
	s.event("bochet_wave", {"hero": h.id, "hit": hit.map(func(o: HeroState) -> String: return o.id)})
	_throw_from(s, h.hex, hit, MatchSettings.WAVE_REACH + (1 if h.big else 0), MatchSettings.WAVE_PUSH, s.team_of(h.owner))


## The farthest from `at` first (of two as far, the first by id), so that the near ones have room to fly. `hexes`: where
## each of them, by id, lies.
func _farthest_first(hexes: Dictionary[String, Vector2i], at: Vector2i) -> Array[String]:
	var out: Array[String] = hexes.keys()
	out.sort_custom(func(a: String, b: String) -> bool:
		var da: int = Hex.distance(hexes[a], at)
		var db: int = Hex.distance(hexes[b], at)
		return da > db or (da == db and a < b))
	return out


## Everything that can be thrown flies `steps` hexes straight away from `at`: the heroes in `hit`, and with them
## every companion within `reach` hexes, whichever card put it there (Marko 2026-12-25). A new kind of piece that
## balls can push belongs here, for the shockwave and the blast alike.
func _throw_from(s: GameState, at: Vector2i, hit: Array[HeroState], reach: int, steps: int, team: int = -1) -> void:
	var hexes: Dictionary[String, Vector2i] = {}
	for o: HeroState in hit:
		hexes[o.id] = o.hex
	for c: CompanionState in s.companions:
		if Hex.distance(c.hex, at) <= reach:
			hexes[c.id] = c.hex
	for id: String in _farthest_first(hexes, at):
		var h: HeroState = s.hero(id)
		var c: CompanionState = s.companion(id)
		var spot: Vector2i = h.hex if h != null else (c.hex if c != null else at)
		var dir: int = Hex.direction_towards(at, spot) if spot != at else s.random_int(6)
		if h == null:
			knock_companion(s, c, dir, steps, team)
		elif h.is_on_map():
			knockback(s, h, dir, steps, team)


## Bochet's hand, spent by `h`, lifts the ball `target` and puts it down on `hex`: a move like a card's, so it
## turns a stage face up and takes the core lying there.
func _hand_moves(s: GameState, h: HeroState, target: HeroState, hex: Vector2i) -> void:
	if target == null or not target.is_on_map():
		return
	var from: Vector2i = target.hex
	var was: StageState = begin_move(s, target)
	target.hex = hex
	s.event("bochet_hand", {"hero": h.id, "target": target.id, "from": Hex.to_json(from), "hex": Hex.to_json(hex)})
	s.event("moved", {"hero": target.id, "hex": Hex.to_json(hex), "by": "hand"})
	arrive(s, target)
	land_on_cores(s, target)
	end_move(s, target, was, s.team_of(h.owner))


## A battle is won and a winner reaches a loser: one core falls off the losing side, the winner's pick (asked when
## the losers carry more than one; the player of the winner with the most Power picks). No reach, no hit, no core.
## `told`: the battle's event, which says what may fall and who picks.
func _offer_core_drop(s: GameState, index: int, winners: Array[HeroState], losers: Array[HeroState], told: Dictionary) -> void:
	var picker: HeroState = null
	# Only off a loser some winner can hit (Marko 2026-12-25), as with the hit itself.
	var options: Array = []
	for l: HeroState in losers:
		var reached: bool = false
		for w: HeroState in winners:
			if in_range(s, w, l) and not l.has_status("flee"):
				reached = true
				if picker == null or stat(s, w, "pwr") > stat(s, picker, "pwr"):
					picker = w
		if reached:
			for cid: String in l.cores:
				options.append(cid)
	if picker == null:
		return
	if options.is_empty():
		return
	var may_fall: Array = []
	for cid: String in options:
		may_fall.append({"core": cid, "kind": s.core(cid).kind, "hero": s.core(cid).holder})
	told["cores"] = may_fall
	told["by"] = picker.owner
	if options.size() == 1:
		_knock_core_off(s, index, str(options[0]), picker.owner)
		return
	s.pending.append({"type": DECISION_DROP_CORE, "player": picker.owner, "battle": index, "options": options})


## The core flies off its hero in a random direction, 2 to 4 hexes, whatever the hero is immune to. The first hero in
## its way takes it; a wall, or a hero that carries all it can, throws it back the way it came for the rest of its
## hexes (Marko 2026-12-25). Off the table it comes back on a random hex; on a stage, a wall or another core it lies
## on the nearest free hex. The hero it fell from does not pick it up again while this battle's knockbacks fly
## (CoreState.fell_from). The event's `path` is the hexes it flew over, the hero's own first.
func _knock_core_off(s: GameState, index: int, cid: String, by: int) -> void:
	var c: CoreState = s.core(cid)
	var h: HeroState = s.hero(c.holder) if c != null else null
	if h == null or not h.cores.has(cid):
		return
	h.cores.remove_at(h.cores.find(cid))
	c.holder = ""
	c.place = CoreState.UNPLACED
	if index >= 0 and index < s.battles.size():
		s.battles[index]["core_dropped"] = c.id
	if _catch_core(s, index, c, h, by):
		return
	# One of Bochet's cores does not fly: it is gone.
	if c.is_bochet():
		s.event("core_knocked_off", {"core": c.id, "kind": c.kind, "hero": h.id, "by": by, "from": Hex.to_json(h.hex),
			"dir": -1, "steps": 0})
		_remove_core(s, c, "knocked")
		return
	c.fell_from = h.id
	var dir: int = s.random_int(6)
	var steps: int = 2 + s.random_int(3)
	var f: Dictionary = _core_flight(s, h, h.hex, dir, steps, true)
	s.event("core_knocked_off", {"core": c.id, "kind": c.kind, "hero": h.id, "by": by, "from": Hex.to_json(h.hex),
		"dir": dir, "steps": steps, "path": f["path"]})
	_core_comes_down(s, c, f, "knocked")


## "The Core that falls off an Opponent's Hero goes to your Hero" (CATCH_CORE): core `c`, just knocked off `from` in
## battle `index`, goes straight to the hero of the winning side that a card waits for it with, one of Bochet's cores
## too. A hero that then carries more than it can lets one go, its player's pick, before the hit.
func _catch_core(s: GameState, index: int, c: CoreState, from: HeroState, by: int) -> bool:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "catch_core" or JsonUtil.as_int(m.get("battle", -1), -1) != index:
			continue
		var to: HeroState = s.hero(str(m.get("hero", "")))
		if to == null or not to.is_on_map() or s.team_of(to.owner) == s.team_of(from.owner):
			continue
		var card: String = str(m.get("card", ""))
		s.turn_mods.erase(m)
		to.cores.append(c.id)
		c.place = CoreState.ON_HERO
		c.holder = to.id
		s.event("core_knocked_off", {"core": c.id, "kind": c.kind, "hero": from.id, "by": by, "from": Hex.to_json(from.hex),
			"dir": -1, "steps": 0})
		s.event("core_taken", {"from": from.id, "to": to.id, "core": c.id, "kind": c.kind, "card": card})
		if to.cores.size() > s.settings.core_cap():
			var waiting: int = s.pending.size()
			fx.run(s, {"player": to.owner, "hero": to.id, "card": card, "stage": "", "battle": index},
				FxEffect.parse_line("BATTLE: LET_CORE_GO %s" % to.id))
			if s.pending.size() > waiting:
				s.pending.push_front(s.pending.pop_back())
		return true
	return false


## The way a core flies from hex `at` under hero `from`, `steps` hexes in direction `way`: back from a wall and from
## a hero that has no room for it (`caught` false: from any hero), into the hands of one that has.
## {"path": hexes from the first, "at", "over": off the table, "taker": hero or null}.
func _core_flight(s: GameState, from: HeroState, at: Vector2i, way: int, steps: int, caught: bool) -> Dictionary:
	var path: Array = [Hex.to_json(at)]
	var over: bool = false
	var taker: HeroState = null
	for _i: int in steps:
		var next: Vector2i = Hex.neighbor(at, way)
		var hit: HeroState = s.hero_at(next, from)
		if s.wall_at(next) or (hit != null and (not caught or hit.cores.size() >= s.settings.core_cap())):
			way = (way + 3) % 6
			next = Hex.neighbor(at, way)
			hit = s.hero_at(next, from)
			# Boxed in on that side too: it falls where it is.
			if s.wall_at(next) or (hit != null and (not caught or hit.cores.size() >= s.settings.core_cap())):
				break
		at = next
		path.append(Hex.to_json(at))
		over = not s.map().contains(at)
		taker = hit
		if over or taker != null:
			break
	return {"path": path, "at": at, "over": over, "taker": taker}


## Core `c` comes down where its flight `f` (_core_flight) ends; `why` goes into its event.
func _core_comes_down(s: GameState, c: CoreState, f: Dictionary, why: String) -> void:
	if f["over"]:
		fling_core(s, c, "edge")
		return
	var at: Vector2i = f["at"]
	var taker: HeroState = f["taker"]
	if taker != null:
		c.hex = at
		c.place = CoreState.ON_FIELD
		_carry_core(s, taker, c)
		return
	var spots: Array[Vector2i] = _core_spots_near(s, c, at)
	if spots.is_empty():
		fling_core(s, c, "edge")
		return
	c.hex = spots[s.random_int(spots.size())]
	c.place = CoreState.ON_FIELD
	c.face_up = true
	s.event("core_scattered", {"core": c.id, "hex": Hex.to_json(c.hex), "why": why})


## The activated hero leaving the map mid-turn leaves its player with Pass or an Assist (pass_only); in a battle,
## which battle it was is kept too.
func _lost_active(s: GameState, h: HeroState) -> void:
	if s.active.get(h.owner, "") == h.id and not s.only_pass.has(h.owner):
		s.only_pass.append(h.owner)
		if s.phase == GameState.PHASE_BATTLE and s.battle_index >= 0 and s.battle_index < s.battles.size():
			s.only_pass_battle[h.owner] = s.battle_index


const PASS_ONLY_WHY: String = "your activated hero is out: pass, or play an Assist"


## Whether `slot` is down to Pass or an Assist now (GDD 10; Marko 2026-11-13): its activated hero was
## knocked out or rung out this turn. Outside the Battle phase that holds until the turn ends: cards go to the
## activated hero there, and it is gone. In the Battle phase it holds only in the battle it fell in; in the
## battles after it (all of them, when it fell before the Battle phase) the player's other heroes get their cards
## and use their abilities as ever. An Assist goes on no hero, so it may always be played (its colour is the
## activated hero's, gone or not: _play).
func pass_only(s: GameState, slot: int) -> bool:
	if not s.only_pass.has(slot):
		return false
	if s.phase != GameState.PHASE_BATTLE:
		return true
	return s.battle_index >= 0 and s.only_pass_battle.get(slot, -1) == s.battle_index


## Grid knockback: `steps` hexes in direction `dir`. A wall or hero stops it (no damage,
## Marko 2026-11-07); leaving the map is a ring-out.
## Knockback (GDD 10). In the "physics" mode (the game) the hero is not moved here: the
## knockback waits in `pending_knockbacks` for the sim (apply_knockback). On the grid it goes
## hex by hex, stopped by walls and heroes.
## `by_team`: the team whose doing it is (a battle's winners, an effect's player), for the
## energy a hero knocked off a stage loses (end_move).
func knockback(s: GameState, h: HeroState, dir: int, steps: int, by_team: int = -1) -> void:
	if steps <= 0 or not h.is_on_map() or has_status(s, h, "immune_kb"):
		return
	# A warded hero is knocked back outside the Battle phase only by its own side.
	if warded_from(s, h, by_team):
		return
	if s.settings.knockback == "physics":
		s.pending_knockbacks.append({"hero": h.id, "dir": dir, "steps": steps, "by_team": by_team})
		s.event("knockback_launched", {"hero": h.id, "dir": dir, "steps": steps})
		return
	var was: StageState = begin_move(s, h)
	# At half speed it goes half as far (the table does this in its physics; on the grid: half the steps, rounded up).
	_grid_knockback(s, h, dir, steps if pace(s, h) >= 1.0 else (steps + 1) / 2, by_team)
	end_move(s, h, was, by_team)


## `pushed`: this hero is being pushed on by one that came out of a Zipper (_push_through): such a push never
## pushes anyone through a Zipper in its turn.
func _grid_knockback(s: GameState, h: HeroState, dir: int, steps: int, by_team: int = -1, pushed: bool = false) -> void:
	var start: Vector2i = h.hex
	var pos: Vector2i = h.hex
	var left: int = steps
	var tm: TerrainMap = terrain(s)
	var zips: Dictionary[Vector2i, Vector2i] = zipper_links(s)
	# Knocked while standing on a Zipper: it comes out of the other one first, as on the table. Whoever stands there
	# is pushed on and the knocked hero stops where it came out (Marko 2026-12-01); with no way to push, it goes
	# from where it stands.
	if zips.has(pos):
		if s.is_free(zips[pos], h.big, h):
			pos = zips[pos]
		elif not pushed and _push_through(s, h, zips[pos], dir, by_team):
			pos = zips[pos]
			left = 0
			steps = 0
	while left > 0:
		var next: Vector2i = Hex.neighbor(pos, dir)
		# A step onto a Zipper comes out of the other one and goes on the same way. A hero standing there is pushed
		# on, as a ball that comes out pushes the ball standing there (Marko 2026-12-01), and the knocked hero stops
		# where it came out. With no way to push (a wall there, a hero that cannot be knocked or has no room to
		# go) the knockback ends on this side.
		if zips.has(next):
			if not s.is_free(zips[next], h.big, h):
				if pushed or not _push_through(s, h, zips[next], dir, by_team):
					break
				pos = zips[next]
				left -= 1
				break
			next = zips[next]
		var off_map: bool = false
		var blocked: bool = false
		for cell: Vector2i in Hex.spiral(next, 1 if h.big else 0):
			if not s.map().contains(cell):
				off_map = true
			elif s.wall_at(cell) or s.hero_at(cell, h) != null:
				blocked = true
		if off_map:
			h.hex = next
			s.event("knockback", {"hero": h.id, "from": Hex.to_json(start), "to": Hex.to_json(next), "steps": steps - left + 1})
			ring_out(s, h, "knockback", by_team)
			return
		if blocked:
			break
		pos = next
		left -= 1
	h.hex = pos
	s.event("knockback", {"hero": h.id, "from": Hex.to_json(start), "to": Hex.to_json(pos), "steps": steps - left})
	arrive(s, h)


## `h` is knocked through a Zipper and comes out on `out`, where someone stands: each hero in its way there is
## knocked 1 hex on the same way, `by_team`'s doing (one standing on the Zipper itself comes out of the other end
## first, as every hero knocked on a Zipper does). False, with nobody moved, when a wall or the table's edge is in
## the way or one of them cannot be knocked; false too when they could not make room.
func _push_through(s: GameState, h: HeroState, out: Vector2i, dir: int, by_team: int) -> bool:
	var standing: Array[HeroState] = []
	for cell: Vector2i in Hex.spiral(out, 1 if h.big else 0):
		if not s.map().contains(cell) or s.wall_at(cell):
			return false
		var o: HeroState = s.hero_at(cell, h)
		if o != null and not standing.has(o):
			standing.append(o)
	if standing.is_empty():
		return false
	for o: HeroState in standing:
		if has_status(s, o, "immune_kb"):
			return false
	for o: HeroState in standing:
		var stood: StageState = begin_move(s, o)
		_grid_knockback(s, o, dir, 1, by_team, true)
		end_move(s, o, stood, by_team)
	return s.is_free(out, h.big, h)


# =====================================================================================
# End of turn
# =====================================================================================

func _end_phase(s: GameState) -> void:
	for h: HeroState in s.heroes:
		var gone: PackedStringArray = PackedStringArray()
		for name: String in h.statuses:
			if h.statuses[name] > 0:
				h.statuses[name] -= 1
				if h.statuses[name] == 0:
					gone.append(name)
		for name: String in gone:
			h.statuses.erase(name)
			if name == "stun":
				h.stun_by = ""
	_check_win(s)
	_check_points(s)
	if s.is_over():
		return
	_expire_temp_evolutions(s)
	_expire_terrains(s)
	_expire_clouds(s)
	_expire_walls(s)
	_drop_tokens(s)
	_return_fallen(s)
	s.event("turn_end")
	s.turn += 1
	s.initiative = _next_slot(s, s.initiative)


## Temporary evolutions whose last turn this was go to the graveyard (GDD 10, 2026-11-15).
func _expire_temp_evolutions(s: GameState) -> void:
	for h: HeroState in s.heroes:
		if not h.temp_evo.is_empty() and s.turn >= h.temp_until:
			_drop_temp_evolution(s, h, "expired")


## Takes a hero's temporary evolution off (card to the graveyard): the hero is back on the level under it.
## The damage is remembered (Marko 2026-11-15): 10/12 that was 6/8 in the form is 10/12 again; the change
## itself never kills (1 HP at least). `why`: expired | replaced | evolved | removed.
func _drop_temp_evolution(s: GameState, h: HeroState, why: String) -> void:
	if h.temp_evo.is_empty():
		return
	end_swap(s, h, "evolution")
	var cid: String = h.temp_evo
	var held: bool = has_status(s, h, "undead")
	var damage: int = max_hp(s, h) - h.hp
	h.temp_evo = ""
	h.temp_until = 0
	to_grave(s, h.owner, cid)
	h.hp = clampi(max_hp(s, h) - damage, 1, max_hp(s, h))
	s.event("evolution_removed", {"card": cid, "hero": h.id, "temporary": true, "why": why})
	_resize(s, h)
	_drop_unfit_equipment(s, h)
	# "… or when this card ends, he is KO'd": the form that kept it at 0 HP is gone.
	if held:
		h.hp = 0
		fall(s, h, "")


## The heroes of the side of `slot` that stand on a stage: who took it, for its flag.
func _claimers_on(s: GameState, st: StageState, slot: int) -> PackedStringArray:
	var out := PackedStringArray()
	for h: HeroState in s.heroes_on_stage(st):
		if s.team_of(h.owner) == s.team_of(slot):
			out.append(h.id)
	return out


# =====================================================================================
# Stage claims: the energy left goes into the stages (Marko 2026-11-02), into a ring both sides share (2026-11-10)
# =====================================================================================

## End phase: each player's energy left goes into the unclaimed stages its own heroes stand on.
## A stage with heroes of two teams on it is contested: nobody puts energy in. One stage takes
## it all; more than one asks the player for a split (DECISION_STAGE_ENERGY). Energy that finds
## no stage is lost, as it always is at the end of the turn.
func _bank_energy(s: GameState) -> void:
	s.energy_banked = true
	for st: StageState in s.stages:
		if contested(s, st):
			s.event("stage_contested", {"stage": st.id})
	for slot: int in _active_slots(s):
		var p: PlayerState = s.player(slot)
		if p.energy <= 0:
			continue
		var open: Array[StageState] = energy_stages(s, slot)
		if open.is_empty():
			continue
		if open.size() == 1:
			_put_energy(s, slot, open[0], p.energy)
			p.energy = 0
			continue
		var ids: Array = []
		for st: StageState in open:
			ids.append(st.id)
		s.pending.append({"type": DECISION_STAGE_ENERGY, "player": slot, "energy": p.energy,
			"stages": ids, "goal": s.settings.stage_goal})
	# Claims are looked at when all the energy is in (code review 2026-11-13): with a split still to be made, a
	# full ring was claimed before the other side's energy could take places in it, and that energy then went
	# into a claimed stage and was lost. The last split answered looks at the claims (_apply_decision).
	for d: Dictionary in s.pending:
		if str(d.get("type", "")) == DECISION_STAGE_ENERGY:
			return
	_claim_by_energy(s)


## Unclaimed stages `slot` can put energy into now: one of its own heroes stands on it and no
## hero of another team does.
func energy_stages(s: GameState, slot: int) -> Array[StageState]:
	var out: Array[StageState] = []
	for st: StageState in s.stages:
		# A locked stage takes no Energy (LOCK_STAGE, DQ2).
		if not st.placed or st.is_claimed() or contested(s, st) or st.locked_until >= s.turn:
			continue
		if s.heroes_on_stage(st).filter(func(h: HeroState) -> bool: return h.owner == slot).size() < energy_needs(st):
			continue
		for h: HeroState in s.heroes_on_stage(st):
			# "They can't put Energy into a Stage this turn": that hero opens no stage for its player.
			if h.owner == slot and not h.has_status("no_energy"):
				out.append(st)
				break
	return out


## How many of its heroes a player needs on the stage to put Energy into it ("only while at least 2 of their Heroes
## are on it", ENERGY_NEEDS on the stage's card).
func energy_needs(st: StageState) -> int:
	var card: CardDef = catalog.get_card(st.card_id) if st.revealed else null
	var e: FxEffect = _effect_with(card, "ENERGY_NEEDS") if card != null else null
	if e == null or st.opened:
		return 1
	for a: Dictionary in e.actions:
		if str(a["verb"]) == "ENERGY_NEEDS":
			var args: PackedStringArray = a["args"]
			return maxi(args[0].to_int(), 1)
	return 1


## An unclaimed stage with heroes of two teams on it.
func contested(s: GameState, st: StageState) -> bool:
	if not st.placed or st.is_claimed():
		return false
	var teams: Dictionary[int, bool] = {}
	for h: HeroState in s.heroes_on_stage(st):
		teams[s.team_of(h.owner)] = true
	return teams.size() >= 2


## The energy in `st` of every player on `team` (the shared ring is per team).
func stage_energy_of_team(s: GameState, st: StageState, team: int) -> int:
	var total: int = 0
	for slot: int in st.progress:
		if s.team_of(slot) == team:
			total += st.progress[slot]
	return total


## The shared ring's empty places in `st`.
func ring_free(s: GameState, st: StageState) -> int:
	var total: int = 0
	for slot: int in st.progress:
		total += st.progress[slot]
	return maxi(s.settings.stage_goal - total, 0)


## The shared ring (CLAIM_RING): `n` energy of `slot` into `st`. It fills the empty places first;
## with none left, each energy turns one place of another team into this player's (from whoever
## holds the most, the lower slot on a tie). What is left when the ring is all its team's is lost.
func _put_energy_ring(s: GameState, slot: int, st: StageState, n: int) -> void:
	var goal: int = s.settings.stage_goal
	var team: int = s.team_of(slot)
	var filled: int = mini(n, ring_free(s, st))
	var left: int = n - filled
	var taken: int = 0
	while left > 0:
		var from: int = -1
		var slots: Array = st.progress.keys()
		slots.sort()
		for other: int in slots:
			if s.team_of(other) != team and st.progress[other] > 0 and (from < 0 or st.progress[other] > st.progress[from]):
				from = other
		if from < 0:
			break
		var part: int = mini(left, st.progress[from])
		st.progress[from] -= part
		taken += part
		left -= part
	st.progress[slot] = st.progress_of(slot) + filled + taken
	var p: PlayerState = s.player(slot)
	if p != null:
		# Everything put in counts for the tie-break, places taken too (Marko 2026-11-10).
		p.energy_invested += n
	var info: Dictionary = {"player": slot, "stage": st.id, "amount": filled + taken,
		"progress": stage_energy_of_team(s, st, team), "goal": goal}
	if taken > 0:
		info["taken"] = taken
	if left > 0:
		info["wasted"] = left
	s.event("stage_energy", info)
	if filled + taken > 0:
		fx.on_energy_put(s, slot, st)


## `n` energy of `slot` into `st`: into its ring, or into the glass while that is whole.
func _put_energy(s: GameState, slot: int, st: StageState, n: int) -> void:
	if st == null or n <= 0:
		return
	# On a Mirror stage it waits in the glass for as long as that is whole.
	if glass_holder(s, st) != null:
		var had: int = st.glass_energy_of(slot)
		var waits: int = mini(had + n, s.settings.stage_goal)
		s.event("glass_energy", {"player": slot, "stage": st.id, "amount": waits - had, "total": waits,
			"goal": s.settings.stage_goal})
		st.glass_energy[slot] = waits
		return
	_put_energy_ring(s, slot, st, n)


## A stage is claimed by the first player whose energy in it reached the goal (a "cannot claim"
## effect holds it back until a later End phase).
func _claim_by_energy(s: GameState) -> void:
	_glass_gives_way(s)
	for st: StageState in s.stages:
		if st.is_claimed():
			continue
		var slots: Array = st.progress.keys()
		slots.sort()
		for slot: int in slots:
			# The shared ring is claimed by a team holding all of it.
			var have: int = stage_energy_of_team(s, st, s.team_of(slot))
			if have < s.settings.stage_goal or st.progress[slot] <= 0:
				continue
			if _claim_blocked(s, slot, st):
				s.event("claim_blocked", {"stage": st.id, "player": slot})
				continue
			st.claimed_by = slot
			st.claimed_heroes = _claimers_on(s, st, slot)
			st.terrain_until_turn = s.turn + 1
			s.event("stage_claimed", {"stage": st.id, "player": slot, "energy": st.progress[slot], "heroes": Array(st.claimed_heroes)})
			if s.settings.points():
				_score(s, s.team_of(slot), MatchSettings.POINTS_STAGE, "stage", {"stage": st.id})
			fx.on_claim(s, st, slot)
			break


# =====================================================================================
# Mirror stages: the glass (GDD 6, Marko 2026-12-26)
# =====================================================================================

## The hero standing on the whole glass of this Mirror stage: the first that stopped on it. Null when there is no
## glass, nobody has stood on it yet, or it is broken.
func glass_holder(s: GameState, st: StageState) -> HeroState:
	if st == null or not whole_glass(st) or st.glass_hero.is_empty():
		return null
	return s.hero(st.glass_hero)


## The stage whose glass `h` stands on, or null.
func glass_under(s: GameState, h: HeroState) -> StageState:
	if h == null:
		return null
	for st: StageState in s.stages:
		if glass_holder(s, st) == h:
			return st
	return null


## The heroes a glass protects now: a ball that rolls into one of them goes straight back (BallBody.glass).
func glass_heroes(s: GameState) -> PackedStringArray:
	var out := PackedStringArray()
	for st: StageState in s.stages:
		if glass_holder(s, st) != null:
			out.append(st.glass_hero)
	return out


## A face-up Mirror stage nobody has claimed, its glass not broken yet.
func whole_glass(st: StageState) -> bool:
	return st.placed and st.revealed and not st.is_claimed() and not st.glass_broken and stage_terrain(st) == Terrain.Type.MIRROR


## A hero stopped somewhere: on a Mirror stage nobody stands on the glass of yet, it is the one that does. It holds
## until the End phase of the next turn. Under a hero that ignores terrain it breaks at once, for nobody (Marko
## 2026-12-26): the hero has nothing from it, and an opponent who comes later does not get it either.
func _step_on_glass(s: GameState, h: HeroState) -> void:
	var st: StageState = stage_under(s, h)
	if st == null or not whole_glass(st) or not st.glass_hero.is_empty():
		return
	st.glass_hero = h.id
	if ignores_terrain(s, h):
		break_glass(s, st, "ignored")
		return
	st.glass_until = s.turn + 1
	s.event("glass", {"stage": st.id, "hero": h.id, "until": st.glass_until})


## The glass breaks before its time and the energy in it is lost. `why`: hit (`by` is the ball that rolled into the hero),
## lost (a battle, to `by`), left (the hero is not on the stage any more), terrain (a card put another terrain there), ignored (the
## first hero on it ignores terrain).
func break_glass(s: GameState, st: StageState, why: String, by: String = "") -> void:
	if glass_holder(s, st) == null:
		return
	st.glass_broken = true
	var info: Dictionary = {"stage": st.id, "hero": st.glass_hero, "why": why, "energy": StageState._slots_dict(st.glass_energy)}
	if not by.is_empty():
		info["by"] = by
	st.glass_energy.clear()
	s.event("glass_broken", info)


## `h` moved, fell or left the table: the glass it stood on breaks when it is off that stage.
func _leave_glass(s: GameState, h: HeroState, by_team: int) -> void:
	var st: StageState = glass_under(s, h)
	if st == null or (h.is_on_map() and st.covers(h.hex)):
		return
	break_glass(s, st, "left")
	if by_team >= 0 and by_team != s.team_of(h.owner):
		s.log[-1]["by_team"] = by_team


## The End phase, this turn's energy put away: a glass whose turn has come gives way by itself, and the energy in it goes
## into the stage. On a locked stage (no Energy goes into it) it waits.
func _glass_gives_way(s: GameState) -> void:
	for st: StageState in s.stages:
		if glass_holder(s, st) == null or s.turn < st.glass_until or st.locked_until >= s.turn:
			continue
		st.glass_broken = true
		var held: Dictionary[int, int] = st.glass_energy.duplicate()
		st.glass_energy.clear()
		s.event("glass_gone", {"stage": st.id, "hero": st.glass_hero, "energy": StageState._slots_dict(held)})
		var slots: Array = held.keys()
		slots.sort()
		for slot: int in slots:
			var from: int = s.log.size()
			_put_energy(s, slot, st, held[slot])
			for i: int in range(from, s.log.size()):
				if str(s.log[i].get("type", "")) == "stage_energy":
					s.log[i]["glass"] = true


## The stage under `h` as one of its moves begins; pair with end_move.
func begin_move(s: GameState, h: HeroState) -> StageState:
	if h == null:
		return null
	_moving[h.id] = _moving.get(h.id, 0) + 1
	return s.stage_at(h.hex) if h.is_on_map() else null


## A move of `h` that began on stage `was` is over. A hero that
## left an unclaimed stage through team `by_team`'s doing (another team: a hit, a knockback, a
## ring-out, a KO, an effect) costs its player half the energy in that stage, rounded down;
## leaving by its own roll (or its own side's doing) costs nothing, and so does it while another
## of the player's heroes still stands there (Marko 2026-11-02).
func end_move(s: GameState, h: HeroState, was: StageState, by_team: int) -> void:
	if h == null:
		return
	var depth: int = _moving.get(h.id, 1) - 1
	if depth > 0:
		_moving[h.id] = depth
		return
	_moving.erase(h.id)
	_leave_glass(s, h, by_team)
	if was == null or was.is_claimed():
		return
	if h.is_on_map() and was.covers(h.hex):
		return
	if by_team < 0 or by_team == s.team_of(h.owner):
		return
	var have: int = was.progress_of(h.owner)
	var lost: int = have / 2
	for o: HeroState in s.heroes_on_stage(was):
		if o != h and o.owner == h.owner:
			lost = 0
	if lost > 0:
		was.progress[h.owner] = have - lost
	s.event("stage_knocked_off", {"hero": h.id, "stage": was.id, "player": h.owner, "lost": lost,
		"progress": have - lost, "goal": s.settings.stage_goal, "by_team": by_team})


## "Cannot claim" this turn: the player (NO_CLAIM OPP), or every hero of the player standing on
## that stage carries the "no_claim" status (NO_CLAIM on heroes, Conqueror's Haki 2026-11-05).
func _claim_blocked(s: GameState, slot: int, st: StageState) -> bool:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "no_claim" and JsonUtil.as_int(m.get("player", -1)) == slot:
			return true
	var mine: int = 0
	var blocked: int = 0
	for h: HeroState in s.heroes_on_stage(st):
		if h.owner == slot:
			mine += 1
			if h.has_status("no_claim"):
				blocked += 1
	return mine > 0 and blocked == mine


func claimed_count(s: GameState, slot: int) -> int:
	var n: int = 0
	for st: StageState in s.stages:
		if st.claimed_by == slot:
			n += 1
	return n


## Points (MatchSettings.WIN_POINTS): `amount` points for `team`; `what` names the hero or the stage they are for.
## Points are never taken back (Marko 2026-12-28). Who has won is looked at when nothing more is asked
## (_check_points), so that everything one move set going is in.
func _score(s: GameState, team: int, amount: int, by: String, what: Dictionary) -> void:
	if team < 0 or amount <= 0:
		return
	var x: Dictionary = {"turn": s.turn, "team": team, "amount": amount, "by": by}
	x.merge(what)
	s.points.append(x)
	var said: Dictionary = {"team": team, "amount": amount, "by": by, "total": s.points_of(team)}
	said.merge(what)
	s.event("points", said)


## Points: a side that has reached `points_to_win` and has more points than every other side has won. With the
## sides level at or over it the match goes on until one leads (Marko 2026-12-28). Nothing is decided while a
## ring-out's point may still be bought off.
func _check_points(s: GameState) -> void:
	if s.is_over() or not s.settings.points():
		return
	for d: Dictionary in s.pending:
		if str(d.get("type", "")) == DECISION_RING_OUT:
			return
	var best: int = -1
	var most: int = -1
	var level: bool = false
	var teams: Dictionary[int, bool] = {}
	for p: PlayerState in s.players:
		if p.surrendered or teams.has(p.team):
			continue
		teams[p.team] = true
		var has: int = s.points_of(p.team)
		if has > most:
			most = has
			best = p.team
			level = false
		elif has == most:
			level = true
	if most < s.settings.points_to_win or level:
		return
	for p: PlayerState in s.players:
		if p.team == best and not p.surrendered:
			_end_match(s, p.slot, "points")
			return


## Points: the heroes knocked out this turn come back as it ends: in their start zone, as the base hero with all its
## HP (the KO took its evolutions, Equipment and cores). They may be activated in the turn that follows.
func _return_fallen(s: GameState) -> void:
	if not s.settings.points():
		return
	for h: HeroState in s.heroes:
		if h.is_ko():
			h.zone = HeroState.ZONE_STRIP
			h.hp = maxi(max_hp(s, h), 1)
			s.event("revived", {"hero": h.id, "hp": h.hp, "returned": true})


## The classic win (MatchSettings.WIN_CLASSIC). A match on points is decided by _check_points.
func _check_win(s: GameState) -> void:
	if s.is_over() or s.settings.points():
		return
	var winners: PackedInt32Array = PackedInt32Array()
	var teams_alive: Dictionary[int, bool] = {}
	for h: HeroState in s.heroes:
		if not h.is_ko() and not s.player(h.owner).surrendered:
			teams_alive[s.team_of(h.owner)] = true
	for p: PlayerState in s.players:
		if p.surrendered:
			continue
		var won: bool = claimed_count(s, p.slot) >= s.settings.stages_to_win
		if teams_alive.size() == 1 and teams_alive.has(p.team):
			won = true
		if won and not winners.has(p.team):
			winners.append(p.team)
	if winners.size() == 1:
		for p: PlayerState in s.players:
			if p.team == winners[0]:
				var reason: String = "stages" if claimed_count(s, p.slot) >= s.settings.stages_to_win else "ko"
				_end_match(s, p.slot, reason)
				return
	elif winners.size() > 1:
		# Energy claims (Marko 2026-11-04): when every side reaches its stages in the same End phase, the side
		# that put more energy into stages over the whole match (over the goal and later lost included) wins;
		# equal is a draw.
		var by_stages: bool = true
		for p: PlayerState in s.players:
			if winners.has(p.team) and claimed_count(s, p.slot) < s.settings.stages_to_win:
				by_stages = false
		if by_stages:
			var totals: Dictionary[int, int] = {}
			for p: PlayerState in s.players:
				totals[p.team] = totals.get(p.team, 0) + p.energy_invested
			var best: int = -1
			var best_total: int = -1
			var tied: bool = false
			for team: int in winners:
				var t: int = totals.get(team, 0)
				if t > best_total:
					best_total = t
					best = team
					tied = false
				elif t == best_total:
					tied = true
			var shown: Dictionary = {}
			for team: int in winners:
				shown[str(team)] = totals.get(team, 0)
			s.event("tie_broken", {"by": "energy", "totals": shown, "winner_team": -1 if tied else best})
			if not tied:
				for p: PlayerState in s.players:
					if p.team == best:
						_end_match(s, p.slot, "stages_energy")
						return
		_end_match(s, -1, "draw")


func _end_match(s: GameState, winner_slot: int, reason: String) -> void:
	s.winner = winner_slot
	s.result = reason
	s.event("match_end", {"winner": winner_slot, "result": reason})
	s.phase = GameState.PHASE_OVER


# =====================================================================================
# Queries
# =====================================================================================

## From this weight on a hero fills seven hexes (GDD 5).
const BIG_WT: int = 4


## A hero's weight now (GDD 5: "WT is a field on the evolution card too"): that of the top card over it that names
## one, a temporary evolution first, then the evolutions from the top down; else its own card's. The ball's size,
## its mass and how far a throw carries follow it (the match scene, the bot).
func weight(h: HeroState) -> int:
	var own: int = card_weight(h) + _worn_weight(h)
	# In a swapped body it weighs what that body weighs.
	if not h.swap_with.is_empty() and h.body_wt > 0:
		own = h.body_wt
	# The giant ball (one of Bochet's cores): a ball of seven hexes for its throw, unless it is heavier already.
	return maxi(own, BIG_WT) if h.has_status(GIANT) else own


## The weight the hero's own cards say: that of the top card over it that names one, else its own card's.
func card_weight(h: HeroState) -> int:
	if h.temp_evo.is_empty() and not h.copy_card.is_empty():
		return h.copy_wt
	var over := PackedStringArray()
	if not h.temp_evo.is_empty():
		over.append(h.temp_evo)
	for i: int in range(h.evolutions.size() - 1, -1, -1):
		over.append(h.evolutions[i])
	for id: String in over:
		var c: CardDef = catalog.get_card(id)
		if c != null and c.wt_set:
			return c.wt
	var own: CardDef = catalog.get_card(h.card_id)
	return own.wt if own != null else 2


## How far the weight now is from what the hero's own cards say (the HUD shows the weight only then, coloured): what
## its Equipment adds, or in a swapped body the difference to that body's weight (Marko 2026-12-22).
func weight_shift(h: HeroState) -> int:
	return weight(h) - card_weight(h)


## The weight the hero's Equipment adds ("The equipped Hero gets +1 Weight": PASSIVE: BUFF EQUIPPED WGT 1, DQ2). Only
## an Equipment's own line without a condition counts, so the weight needs nothing but the hero.
func _worn_weight(h: HeroState) -> int:
	var total: int = 0
	for cid: String in h.equipment:
		var c: CardDef = catalog.get_card(cid)
		if c == null or not equipment_works(h, cid):
			continue
		for e: FxEffect in c.effects_when("PASSIVE"):
			if not e.cond.is_empty():
				continue
			for a: Dictionary in e.actions:
				var args: PackedStringArray = a["args"]
				if str(a["verb"]) == "BUFF" and str(a["target"]) == "EQUIPPED" and args.size() >= 2 and args[0] == "WGT":
					total += args[1].to_int()
	return total


## After a hero's evolutions changed: it fills seven hexes from BIG_WT on, one under it. Growing (Marko
## 2026-11-29): a wall or the table's edge in its ring makes the hero itself move, to the nearest hex where its
## seven hexes are on the table and clear of walls; heroes that then stand in those hexes are knocked back out of
## them, so it can grow (_push_out_of). Shrinking never moves anyone.
func _resize(s: GameState, h: HeroState) -> void:
	var big: bool = weight(h) >= BIG_WT
	if big == h.big:
		return
	h.big = big
	if not big or not h.is_on_map():
		return
	var came: bool = false
	if not _ring_on_table(s, h.hex):
		var at: Vector2i = _nearest_ring_on_table(s, h)
		if at != h.hex:
			h.hex = at
			came = true
			s.event("moved", {"hero": h.id, "hex": Hex.to_json(h.hex), "by": "size"})
	_push_out_of(s, h)
	if came:
		arrive(s, h)


## Whether the seven hexes round `a` are all on the table and clear of walls.
func _ring_on_table(s: GameState, a: Vector2i) -> bool:
	for cell: Vector2i in Hex.spiral(a, 1):
		if not s.map().contains(cell) or s.wall_at(cell):
			return false
	return true


## The nearest hex to the hero where its seven hexes are on the table and clear of walls: of the first ring that
## has any, the one with the fewest heroes and companions to push, the first of those. Its own hex when the table
## has none.
func _nearest_ring_on_table(s: GameState, h: HeroState) -> Vector2i:
	for r: int in range(1, s.settings.map_size * 2 + 1):
		var best: Vector2i = h.hex
		var fewest: int = -1
		for a: Vector2i in Hex.ring(h.hex, r):
			if not _ring_on_table(s, a):
				continue
			var in_way: int = 0
			for cell: Vector2i in Hex.spiral(a, 1):
				if s.hero_at(cell, h) != null or s.companion_at(cell) != null:
					in_way += 1
			if fewest < 0 or in_way < fewest:
				fewest = in_way
				best = a
		if fewest >= 0:
			return best
	return h.hex


## Heroes standing in a grown hero's seven hexes are knocked back out of them (Marko 2026-11-29: a real hit, not a
## move): straight away from it, as many hexes as it takes to stand clear (1, or 2 from right beside a big one), the
## grown hero's team's doing. It goes the way of every knockback: through the sim in the game, where it may hit
## others and leave the table; hex by hex on the grid, where a wall or a hero stops it. One that cannot be knocked
## (immune to Knockback, or standing on the grown hero's own hex), and one the grid stopped short, is put on the
## nearest free hex instead (_put_clear); after the sim the same is done for whoever still stands there
## (apply_knockback). A companion in the way is knocked back like a hero (Marko 2026-12-01): it may leave the
## table, and is gone with its Assist then (knock_companion).
func _push_out_of(s: GameState, h: HeroState) -> void:
	var team: int = s.team_of(h.owner)
	for o: HeroState in s.heroes:
		if o == h or not o.is_on_map() or _clear_of(o, h):
			continue
		if o.hex == h.hex or has_status(s, o, "immune_kb"):
			_put_clear(s, h, o)
			continue
		var steps: int = 2 + (1 if o.big else 0) - Hex.distance(o.hex, h.hex)
		var queued: int = s.pending_knockbacks.size()
		knockback(s, o, _dir_from(h.hex, o.hex), steps, team)
		if s.pending_knockbacks.size() > queued:
			# The sim decides where it stops: whoever is still in the way after it is put clear then.
			s.pending_knockbacks[s.pending_knockbacks.size() - 1]["grown"] = h.id
		elif o.is_on_map() and not _clear_of(o, h):
			_put_clear(s, h, o)
	for c: CompanionState in s.companions.duplicate():
		if Hex.distance(c.hex, h.hex) > 1:
			continue
		if c.hex == h.hex:
			_companion_clear(s, h, c)
			continue
		knock_companion(s, c, _dir_from(h.hex, c.hex), 2 - Hex.distance(c.hex, h.hex), team, h.id)
		# The grid stopped it short: it is put clear.
		if s.companions.has(c) and s.settings.knockback != "physics" and Hex.distance(c.hex, h.hex) <= 1:
			_companion_clear(s, h, c)


## A companion standing in the grown hero `g`'s seven hexes goes to the nearest free hex, the one farthest from it.
func _companion_clear(s: GameState, g: HeroState, c: CompanionState) -> void:
	var from: Vector2i = c.hex
	var to: Vector2i = _farthest(_nearest_free(s, c.hex, null), g.hex, c.hex)
	if to == from:
		return
	c.hex = to
	s.event("companion_moved", {"id": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(to), "why": "pushed"})


## A companion is knocked back `steps` hexes in direction `dir`, team `by_team`'s doing. In the game it waits in
## `pending_knockbacks` for the sim like a hero's (under "companion"; `grown`: the hero that grew and pushed it), and
## the sim's stop decides: off the table it is gone with its Assist, and a hero inside pays as for a ring-out
## (_apply_companion_result). On the grid it goes hex by hex: a wall, a hero or another companion stops it, the
## table's edge takes it.
func knock_companion(s: GameState, c: CompanionState, dir: int, steps: int, by_team: int = -1, grown: String = "") -> void:
	if c == null or steps <= 0 or not s.companions.has(c):
		return
	if s.settings.knockback == "physics":
		var k: Dictionary = {"hero": "", "companion": c.id, "dir": dir, "steps": steps, "by_team": by_team}
		if not grown.is_empty():
			k["grown"] = grown
		s.pending_knockbacks.append(k)
		s.event("companion_knocked", {"id": c.id, "dir": dir, "steps": steps})
		return
	var from: Vector2i = c.hex
	var at: Vector2i = c.hex
	for _i: int in steps:
		var next: Vector2i = Hex.neighbor(at, dir)
		if not s.map().contains(next):
			c.hex = at
			companion_falls(s, c)
			return
		if not companion_spot_free(s, next):
			break
		at = next
	if at != from:
		c.hex = at
		s.event("companion_moved", {"id": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(at), "why": "knockback"})


## Whether `o` stands clear of the big hero `g`'s seven hexes.
func _clear_of(o: HeroState, g: HeroState) -> bool:
	return Hex.distance(o.hex, g.hex) >= 2 + (1 if o.big else 0)


## The hex direction (0 to 5) that leads from `from` most nearly to `to`.
func _dir_from(from: Vector2i, to: Vector2i) -> int:
	var far: int = maxi(Hex.distance(from, to), 1)
	var best: int = 0
	var off: int = -1
	for d: int in 6:
		var o: int = Hex.distance(from + Hex.DIRECTIONS[d] * far, to)
		if off < 0 or o < off:
			off = o
			best = d
	return best


## Puts `o` on the nearest hex free for it, of those the one farthest from the big hero `g` (straight away from
## it when that hex is free): for a hero no knockback could take out of `g`'s seven hexes.
func _put_clear(s: GameState, g: HeroState, o: HeroState) -> void:
	var to: Vector2i = _farthest(_nearest_free(s, o.hex, o), g.hex, o.hex)
	if to == o.hex:
		return
	o.hex = to
	s.event("moved", {"hero": o.id, "hex": Hex.to_json(o.hex), "by": "pushed", "from": g.id})
	arrive(s, o)


## Of `spots` the one farthest from `away_from`; of those the nearest to the hex straight on from `away_from`
## through `from` (pushed straight away when that way is free), the first of them. `from` when there is none.
func _farthest(spots: Array[Vector2i], away_from: Vector2i, from: Vector2i) -> Vector2i:
	var straight: Vector2i = from * 2 - away_from
	var best: Vector2i = from
	var far: int = -1
	var off: int = 0
	for a: Vector2i in spots:
		var d: int = Hex.distance(a, away_from)
		var o: int = Hex.distance(a, straight)
		if d > far or (d == far and o < off):
			far = d
			off = o
			best = a
	return best


## DQ2 (2026-12-09) ---------------------------------------------------------------------------------------------

## The card whose ability the hero has now: this turn one a card gave it in place of its own (COPY_ABILITY), else
## the card its stats come from. Stats, tags and size always come from stat_card.
func ability_card(s: GameState, h: HeroState) -> CardDef:
	if h == null:
		return null
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "ability" and str(m.get("hero", "")) == h.id:
			var copied: CardDef = catalog.get_card(str(m.get("card", "")))
			if copied != null:
				return copied
	return stat_card(h)


## The hero's top evolution (the temporary one first), "" when it has none.
func top_evolution(h: HeroState) -> String:
	if h == null:
		return ""
	if not h.temp_evo.is_empty():
		return h.temp_evo
	return h.evolutions[h.evolutions.size() - 1] if not h.evolutions.is_empty() else ""


## "This card can't be removed" (PASSIVE: PERMANENT): no card takes it off its hero; a KO still does.
## `ring_out`: does it also stay on through a ring-out (PERMANENT RING_OUT)?
func permanent(cid: String, ring_out: bool = false) -> bool:
	var c: CardDef = catalog.get_card(cid)
	if c == null:
		return false
	for e: FxEffect in c.effects_when("PASSIVE"):
		for a: Dictionary in e.actions:
			if str(a["verb"]) == "PERMANENT":
				var args: PackedStringArray = a["args"]
				return not ring_out or args.has("RING_OUT")
	return false


## The hero's Equipment with the tag ("" or "-": any), as card ids.
func equipment_with(h: HeroState, tag: String) -> Array:
	var out: Array = []
	if h == null:
		return out
	var want: String = tag.trim_prefix("{").trim_suffix("}")
	for cid: String in h.equipment:
		var c: CardDef = catalog.get_card(cid)
		if c != null and (want.is_empty() or want == "-" or c.has_trait(want)):
			out.append(cid)
	return out


## Of those, what a card may take off.
func removable_equipment(h: HeroState, tag: String) -> Array:
	return equipment_with(h, tag).filter(func(cid: Variant) -> bool: return not permanent(str(cid)))


## How many heroes of the other side the player's side KO'd in that turn.
func ko_count(s: GameState, slot: int, turn: int) -> int:
	var n: int = 0
	for k: Dictionary in s.kos:
		var gone: HeroState = s.hero(str(k.get("hero", "")))
		if JsonUtil.as_int(k.get("turn", -1), -1) == turn and JsonUtil.as_int(k.get("team", -1), -1) == s.team_of(slot) \
				and gone != null and s.team_of(gone.owner) != s.team_of(slot):
			n += 1
	return n


## How many times heroes of `slot` called that or carrying the tag as they fell were KO'd in this match; the same
## hero counts every time.
func fallen_count(s: GameState, slot: int, tag: String) -> int:
	var want: String = FirstTag.norm(tag.trim_prefix("{").trim_suffix("}"))
	var n: int = 0
	for k: Dictionary in s.kos:
		var gone: HeroState = s.hero(str(k.get("hero", "")))
		if gone == null or gone.owner != slot:
			continue
		var base: CardDef = catalog.get_card(gone.card_id)
		var fits: bool = base != null and FirstTag.aliases_of(base).has(want)
		for t: String in JsonUtil.as_strings(k.get("tags", [])):
			fits = fits or FirstTag.norm(t) == want
		if fits:
			n += 1
	return n


## A KO'd hero comes back (REVIVE): in its start zone, as the base hero (the KO took its cards and cores), with
## `hp` HP.
func revive(s: GameState, h: HeroState, hp: int) -> void:
	if h == null or not h.is_ko():
		return
	h.zone = HeroState.ZONE_STRIP
	h.hp = clampi(hp, 1, maxi(max_hp(s, h), 1))
	s.event("revived", {"hero": h.id, "hp": h.hp})


## MOVE_STAGE (DQ2, Marko 2026-12-11): the centres stage `st` may be moved to, up to `reach` hexes from where it
## lies. It lands whole on the map, anywhere (not only in the middle third), as far from the other stages as the
## setup asks, and with every hero that rides it still on the map. A locked stage does not move; a claimed one does.
func stage_move_options(s: GameState, st: StageState, reach: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if st == null or not st.placed or st.locked_until >= s.turn:
		return out
	var gap: int = s.settings.effective_stage_gap()
	var riders: Array[HeroState] = s.heroes_on_stage(st)
	for a: Vector2i in Hex.spiral(st.center, reach):
		if a == st.center:
			continue
		var ok: bool = true
		for cell: Vector2i in Hex.spiral(a, 1):
			if not s.map().contains(cell):
				ok = false
		for other: StageState in s.stages:
			if other != st and other.placed and Hex.distance(a, other.center) < gap + 3:
				ok = false
		for h: HeroState in riders:
			for cell: Vector2i in Hex.spiral(h.hex + a - st.center, 1 if h.big else 0):
				if not s.map().contains(cell):
					ok = false
		if ok:
			out.append(a)
	return out


## MOVE_STAGE: stage `st` goes to `to` with all that is its own (the Energy in it, its claim, its terrain, its
## lock) and with everything that stands on it: every hero and companion whose hex it covers, each on the same hex
## of the stage as before. Anything may lie where it lands:
## - walls under it (and under a hero it carries) are broken, hex by hex;
## - a hero or companion standing there stays where it is, now on the stage; one that a carried hero lands on moves
##   to the free hex of the stage nearest to it, or the nearest free hex when the stage has none: no DMG, no
##   ring-out, nothing lost;
## - cores under it fly off, each to a random free hex off every stage within 3 of this one (nearer rings first
##   when there is none; the match's seed, so every seat sees the same).
func move_stage(s: GameState, st: StageState, to: Vector2i, card: String = "") -> void:
	if st == null or not st.placed or to == st.center:
		return
	var from: Vector2i = st.center
	var delta: Vector2i = to - from
	var riders: Array[HeroState] = s.heroes_on_stage(st)
	var carried: Array[CompanionState] = []
	for c: CompanionState in s.companions:
		if st.covers(c.hex):
			carried.append(c)
	st.center = to
	s.event("stage_moved", {"stage": st.id, "from": Hex.to_json(from), "to": Hex.to_json(to), "card": card})
	for h: HeroState in riders:
		h.hex += delta
		s.event("moved", {"hero": h.id, "hex": Hex.to_json(h.hex), "by": "stage"})
	for c: CompanionState in carried:
		var c_from: Vector2i = c.hex
		c.hex += delta
		s.event("companion_moved", {"id": c.id, "from": Hex.to_json(c_from), "hex": Hex.to_json(c.hex), "why": "stage"})
	# What it lands on: the hexes of the stage and of all it carries.
	var landed: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in st.footprint():
		landed[cell] = true
	var taken: Dictionary[Vector2i, bool] = {}
	for h: HeroState in riders:
		for cell: Vector2i in s.footprint(h):
			landed[cell] = true
			taken[cell] = true
	for c: CompanionState in carried:
		taken[c.hex] = true
	for i: int in range(s.walls.size() - 1, -1, -1):
		var w: WallState = s.walls[i]
		var broken: Array = []
		for cell: Vector2i in w.hexes.duplicate():
			if landed.has(cell):
				w.hexes.erase(cell)
				broken.append(Hex.to_json(cell))
		if broken.is_empty():
			continue
		s.event("wall_broken", {"id": w.id, "hexes": broken, "by": "stage"})
		if w.hexes.is_empty():
			s.event("wall_gone", {"id": w.id})
			s.walls.remove_at(i)
	# Who stood where a carried one now stands makes room.
	for h: HeroState in s.heroes:
		if not h.is_on_map() or riders.has(h):
			continue
		var under: bool = false
		for cell: Vector2i in s.footprint(h):
			if taken.has(cell):
				under = true
		if not under:
			continue
		var h_from: Vector2i = h.hex
		h.hex = _seat_by_stage(s, st, h)
		s.event("moved", {"hero": h.id, "hex": Hex.to_json(h.hex), "from": Hex.to_json(h_from), "by": "stage_push"})
		arrive(s, h)
	for c: CompanionState in s.companions:
		if carried.has(c) or not taken.has(c.hex):
			continue
		var spots: Array[Vector2i] = _nearest_free(s, c.hex, null)
		if spots.is_empty():
			continue
		var c_was: Vector2i = c.hex
		c.hex = spots[0]
		s.event("companion_moved", {"id": c.id, "from": Hex.to_json(c_was), "hex": Hex.to_json(c.hex), "why": "stage"})
	for c: CoreState in s.cores:
		if c.place != CoreState.ON_FIELD or not st.covers(c.hex):
			continue
		var spots: Array[Vector2i] = []
		for k: int in range(2, s.settings.map_size * 2):
			for cell: Vector2i in Hex.ring(to, k):
				if s.map().contains(cell) and _core_spot_error(s, c, cell, -1).is_empty():
					spots.append(cell)
			# Rings 2 to 4 are the hexes within 3 of the stage; farther only when none of those is free.
			if k >= 4 and not spots.is_empty():
				break
		if spots.is_empty():
			continue
		var c_from: Vector2i = c.hex
		c.hex = spots[s.random_int(spots.size())]
		s.event("core_moved", {"core": c.id, "hex": Hex.to_json(c.hex), "from": Hex.to_json(c_from), "why": "stage"})
	for h: HeroState in riders:
		arrive(s, h)


## Where a hero that a moved stage's passenger landed on goes: the free hex of the stage nearest to it, else the
## nearest free hex.
func _seat_by_stage(s: GameState, st: StageState, h: HeroState) -> Vector2i:
	var best: Vector2i = h.hex
	var found: bool = false
	for cell: Vector2i in st.footprint():
		if s.is_free(cell, h.big, h) and (not found or Hex.distance(cell, h.hex) < Hex.distance(best, h.hex)):
			best = cell
			found = true
	if found:
		return best
	return nearest_free(s, h.hex, h)


## The stage the hero stands on is locked now (LOCK_STAGE): it can't Roll, can't be in a battle, and nobody puts
## Energy into that stage.
func stage_locked(s: GameState, h: HeroState) -> bool:
	if h == null or not h.is_on_map():
		return false
	var st: StageState = s.stage_at(h.hex)
	return st != null and st.locked_until >= s.turn


func no_roll(s: GameState, h: HeroState) -> bool:
	return h.has_status("no_roll") or stage_locked(s, h)


func no_battle(s: GameState, h: HeroState) -> bool:
	return h.has_status("no_battle") or stage_locked(s, h)


## As the End phase starts: "at the end of the turn X is at 1 HP" (SET_HP_LATER).
func _end_hp(s: GameState) -> void:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "end_hp":
			continue
		var h: HeroState = s.hero(str(m.get("hero", "")))
		if h == null or h.is_ko():
			continue
		var to: int = mini(JsonUtil.as_int(m.get("hp", 1)), max_hp(s, h))
		if h.hp != to:
			h.lost += maxi(h.hp - to, 0)
			h.hp = to
			s.event("hp_set", {"hero": h.id, "hp": to})


## A terrain a card put on a stage for some turns is gone after its last one.
func _expire_terrains(s: GameState) -> void:
	for st: StageState in s.stages:
		if st.terrain_override_until >= 0 and s.turn >= st.terrain_override_until:
			st.terrain_override = ""
			st.terrain_override_until = -1
			s.event("terrain", {"stage": st.id, "terrain": "", "ended": true})


## As a turn begins: what was kept for it ("the next card you play next turn costs 1 Energy") starts to count;
## what was for a turn that is over is gone.
func _start_lasting(s: GameState) -> void:
	for i: int in range(s.lasting.size() - 1, -1, -1):
		var m: Dictionary = s.lasting[i]
		if str(m.get("kind", "")) == "mark" and s.turn > JsonUtil.as_int(m.get("until", 0)):
			s.lasting.remove_at(i)
			s.event("mark_ended", {"hero": m.get("hero", ""), "card": m.get("card", "")})
			continue
		var turn: int = JsonUtil.as_int(m.get("turn", -1), -1)
		if turn < 0:
			continue
		s.lasting.remove_at(i)
		if turn != s.turn:
			continue
		# "If you KO'd an Opponent's Hero": in the turn that just ended.
		if JsonUtil.as_bool(m.get("if_ko", false)) and ko_count(s, JsonUtil.as_int(m.get("player", -1), -1), s.turn - 1) <= 0:
			continue
		s.turn_mods.append(m)


## "The winner of the next Battle …" (BATTLE_PRIZE): each player of the winning side in this battle gets it, for
## the next card it fits.
func _give_battle_prize(s: GameState, members: Array[HeroState], team: int) -> void:
	for i: int in range(s.lasting.size() - 1, -1, -1):
		var m: Dictionary = s.lasting[i]
		if str(m.get("kind", "")) != "battle_prize":
			continue
		s.lasting.remove_at(i)
		var given: PackedInt32Array = PackedInt32Array()
		for h: HeroState in members:
			if s.team_of(h.owner) != team or given.has(h.owner):
				continue
			given.append(h.owner)
			s.lasting.append({"kind": "cost", "player": h.owner, "amount": JsonUtil.as_int(m.get("amount", 0)), "args": m.get("args", []),
				"turn": -1, "card": m.get("card", "")})
			s.event("prize_won", {"player": h.owner, "card": m.get("card", ""), "amount": JsonUtil.as_int(m.get("amount", 0))})


## Set while a TRADE_IN card's price is worked out for a play whose player keeps the card it could trade.
var _no_trade: bool = false


static func _trade_name(card: CardDef) -> String:
	if card == null:
		return ""
	for e: FxEffect in card.effects:
		for a: Dictionary in e.actions:
			if str(a["verb"]) == "TRADE_IN":
				var args: PackedStringArray = a["args"]
				return args[0]
	return ""


## How a TRADE_IN card's trade can be made now: "hand" (a card called that is in the hand), "hero" (the hero the
## card is played for wears one). Empty: the card has no such line, or there is nothing to trade.
func trade_ways(s: GameState, p: PlayerState, card: CardDef, hero: HeroState) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var name: String = _trade_name(card)
	if name.is_empty() or _no_trade:
		return out
	if not trade_in_card(s, p, card, hero, "hand").is_empty():
		out.append("hand")
	if not trade_in_card(s, p, card, hero, "hero").is_empty():
		out.append("hero")
	return out


## The card that would go to the graveyard that way, "" when none.
func trade_in_card(_s: GameState, p: PlayerState, card: CardDef, hero: HeroState, way: String) -> String:
	var name: String = _trade_name(card)
	if name.is_empty():
		return ""
	var from: PackedStringArray = p.hand if way == "hand" else (hero.equipment if hero != null else PackedStringArray())
	for cid: String in from:
		if cid != card.id and FxRuntime._named(catalog.get_card(cid), name):
			return cid
	return ""


func _trade_away(s: GameState, p: PlayerState, hero: HeroState, cid: String, way: String) -> void:
	if cid.is_empty():
		return
	if way == "hero" and hero != null and hero.equipment.has(cid):
		hero.equipment.remove_at(hero.equipment.find(cid))
		to_grave(s, p.slot, cid)
		clamp_hp(s, hero)
		s.event("equipment_removed", {"card": cid, "hero": hero.id, "why": "traded"})
		_resize(s, hero)
	elif p.hand.has(cid):
		discard_cards(s, p.slot, PackedStringArray([cid]), "traded")


## The cards of copies made so far: the copied card with the tags the copy has.
var _copies: Dictionary[String, CardDef] = {}


## The card of a hero that became a copy of another (BECOME_KOED): that card, with the copy's tags alone.
func _copy_of(h: HeroState) -> CardDef:
	var key: String = h.copy_card + "|" + "|".join(h.copy_tags)
	if not _copies.has(key):
		var of: CardDef = catalog.get_card(h.copy_card)
		if of == null:
			return null
		var c: CardDef = CardDef.from_card(of.to_record())
		c.traits = h.copy_tags.duplicate()
		c.aliases = PackedStringArray()
		_copies[key] = c
	return _copies[key]


## `h` becomes a copy of a KO'd hero as it was then (GameState.kos): that card's name, stats and ability and its weight,
## until `h` is KO'd itself. DMG it has taken stays, but that alone never KO's it.
func become_copy(s: GameState, h: HeroState, ko: Dictionary, tags: PackedStringArray, card: String = "") -> void:
	end_swap(s, h, "copy")
	var damage: int = max_hp(s, h) - h.hp
	h.copy_card = str(ko.get("form", ""))
	h.copy_wt = JsonUtil.as_int(ko.get("wt", 2))
	h.copy_tags = tags
	h.hp = maxi(max_hp(s, h) - damage, 1)
	s.event("copied_hero", {"hero": h.id, "of": ko.get("hero", ""), "form": h.copy_card, "card": card})
	_resize(s, h)
	_drop_unfit_equipment(s, h)


## The card whose stats the hero uses: its own, or the top evolution's; a temporary evolution is over both.
func stat_card(h: HeroState) -> CardDef:
	if not h.temp_evo.is_empty():
		var temp: CardDef = catalog.get_card(h.temp_evo)
		if temp != null:
			return temp
	if not h.copy_card.is_empty():
		var copied: CardDef = _copy_of(h)
		if copied != null:
			return copied
	if not h.evolutions.is_empty():
		var evo: CardDef = catalog.get_card(h.evolutions[h.evolutions.size() - 1])
		if evo != null:
			return evo
	return catalog.get_card(h.card_id)


## One current stat: "hp" (max), "dmg", "pwr", "rng" or "kb": the flat value plus what
## passive effects in play add. Never below 0 (a Debuff core can pull a small stat under).
func stat(s: GameState, h: HeroState, key: String) -> int:
	# "has 0 Power and cannot take DMG this turn".
	if key == "pwr" and h.has_status("stone"):
		return 0
	var now: int = maxi(0, stat_flat(s, h, key) + fx.passive_stat(s, h, key))
	# "… has 2 DMG until the end of the turn" (DMG_CAP).
	var cap: int = fx.dmg_cap(s, h) if key == "dmg" else -1
	return mini(now, cap) if cap >= 0 else now


## The printed value of the hero's current card (range after the match's range change), before
## anything adds to it: the HUD colours a stat that differs.
func base_stat(s: GameState, h: HeroState, key: String) -> int:
	var card: CardDef = body_card(h)
	if card == null:
		return 0
	match key:
		"hp":
			return card.hp
		"dmg":
			return card.dmg
		"pwr":
			return card.pwr
		"rng":
			return s.settings.adjust_rng(card.rng)
		"kb":
			return card.kb
	return 0


## The card's value plus equipment and active core `bonus` fields plus bonuses that last the
## phase or the turn; no passive effects (they use this to avoid asking about themselves).
func stat_flat(s: GameState, h: HeroState, key: String) -> int:
	var card: CardDef = body_card(h)
	if card == null:
		return 0
	var base: int = 0
	match key:
		"hp":
			base = card.hp
		"dmg":
			base = card.dmg
		"pwr":
			base = card.pwr
		"rng":
			base = s.settings.adjust_rng(card.rng)
		"kb":
			base = card.kb
	for eid: String in h.equipment:
		var e: CardDef = catalog.get_card(eid)
		if e != null and equipment_works(h, eid):
			base += e.bonus.get(key, 0)
	# A core counts while it sits in one of the hero's slots (GDD 7.4): a Debuff hurts whoever
	# picked it up.
	for cid: String in h.cores:
		var c: CoreState = s.core(cid)
		var core: CardDef = catalog.get_card(c.card_id) if c != null else null
		if core != null:
			base += core.bonus.get(key, 0)
	base += h.phase_bonus.get(key, 0) + h.turn_bonus.get(key, 0) + _mark_stat(s, h, key)
	for b: Dictionary in s.stage_buffs:
		if str(b.get("hero", "")) == h.id and str(b.get("stat", "")) == key and _stage_buff_holds(s, b):
			base += JsonUtil.as_int(b.get("amount", 0))
	return base


func _clear_phase_bonuses(s: GameState) -> void:
	for h: HeroState in s.heroes:
		if not h.phase_bonus.is_empty():
			h.phase_bonus.clear()
			clamp_hp(s, h)


## A stage reveal bonus counts while its hero stands on that stage and the stage is unclaimed.
func _stage_buff_holds(s: GameState, b: Dictionary) -> bool:
	var h: HeroState = s.hero(str(b.get("hero", "")))
	var st: StageState = s.stage(str(b.get("stage", "")))
	return h != null and st != null and h.is_on_map() and st.covers(h.hex) and not st.is_claimed()


## Current HP never exceeds the current max (GDD 10: losing an HP source lowers HP to the
## new max, never below it).
func clamp_hp(s: GameState, h: HeroState) -> void:
	h.hp = mini(h.hp, max_hp(s, h))


# =====================================================================================
# Playing cards (step 2b: no text effects yet)
# =====================================================================================

## Own heroes a card may be played for right now: the activated hero, or in a battle the
## own heroes taking part in it. Cards are played in the colour of these heroes.
func card_context_heroes(s: GameState, slot: int) -> Array[HeroState]:
	var out: Array[HeroState] = []
	if s.phase == GameState.PHASE_BATTLE:
		# Only the heroes of the battle being fought; between battles (a core being put back,
		# a knockback) nobody, not the activated hero (playtest 2026-10-30).
		if s.battle_index >= 0 and s.battle_index < s.battles.size():
			for h: HeroState in _battle_heroes(s, s.battles[s.battle_index]):
				if h.owner == slot:
					out.append(h)
		return out
	var a: HeroState = s.active_hero(slot)
	if a != null and not a.is_ko():
		out.append(a)
	return out


## play_card {"card": id, "hero": target id (optional when only one fits), "replace": assist id}.
func _play_card(s: GameState, m: Move) -> String:
	return _play(s, m.player, m.str_arg("card"), m.str_arg("hero"), false, null, m.str_arg("replace"), m.str_arg("wearer"), false, m.str_arg("trade"))


## FREE_PLAY: a card from the hand goes on `on` without paying its cost (colour and context
## rules do not apply; the card's own limits and phase lock do).
func play_free(s: GameState, slot: int, cid: String, on: HeroState) -> String:
	return _play(s, slot, cid, on.id, true, on)


## Why play_free would refuse `cid` on `on` ("" when it would go), tried on a copy.
func free_play_error(s: GameState, slot: int, cid: String, on: HeroState) -> String:
	var copy: GameState = GameState.from_dict(s.to_dict())
	return play_free(copy, slot, cid, copy.hero(on.id))


## `wearer`: for an Equipment that goes on another friendly hero (EQUIP_OTHER), the hero that takes it.
func _play(s: GameState, slot: int, cid: String, wanted: String, free: bool, forced: HeroState,
		replace: String = "", wearer: String = "", reaction: bool = false, trade: String = "") -> String:
	var p: PlayerState = s.player(slot)
	# A token (GDD 10, 2026-11-14) is played like a card from the hand, from beside it.
	if not p.hand.has(cid) and not p.tokens.has(cid):
		return "card is not in your hand"
	var card: CardDef = catalog.get_card(cid)
	if card == null:
		return "unknown card"
	if not card.is_ready():
		return "card effects are not ready yet"
	var phase_lock: String = _play_phase(card)
	# A WOULD_KO card answers a KO in any phase; an Action that is only that is played at no other time.
	if reaction:
		if card.effects_when("WOULD_KO").is_empty():
			return "that card does not answer a KO"
		var falling_card: CardDef = catalog.get_card(forced.card_id) if forced != null else null
		if falling_card == null or not card.plays_for_color(falling_card.color):
			return "needs a %s hero" % card.color
	elif not card.effects_when("WOULD_KO").is_empty():
		# A card that answers a KO is played at no other time, an Evolution too (Marko 2026-11-30: Borrowed Time is
		# not put on a healthy hero).
		return "playable only when your hero would be KO'd"
	elif not phase_lock.is_empty() and phase_lock != s.phase.to_upper():
		return "playable in the %s phase" % phase_lock.to_lower()
	var banned: String = banned_by(s, slot, card)
	if not banned.is_empty():
		return banned
	var same_colour: Array[HeroState] = []
	if forced != null:
		same_colour.append(forced)
	else:
		var context: Array[HeroState] = card_context_heroes(s, slot)
		if context.is_empty() and card.type == "Assist" and pass_only(s, slot) and s.active_hero(slot) != null:
			# Down to Pass or an Assist: the Assist is played in the colour of the activated hero that is gone.
			context.append(s.active_hero(slot))
		if context.is_empty():
			return "no hero to play cards for"
		# A colorless card is for a hero of any colour (its bonus is worked out per hero).
		for h: HeroState in context:
			if plays_for(s, card, h):
				same_colour.append(h)
		if same_colour.is_empty():
			if s.phase == GameState.PHASE_BATTLE:
				return "needs a %s hero in this battle" % card.color
			return "needs an activated %s hero" % card.color
	# The first tag (GDD 10): the card goes only to a hero it names, or whose current traits fit.
	var fit: Array[HeroState] = []
	var unfit: String = ""
	for h: HeroState in same_colour:
		# "No cards can be played for X."
		if has_status(s, h, "no_cards"):
			unfit = "no cards can be played for %s" % hero_name(h)
			continue
		var v: Dictionary = FirstTag.play_verdict(catalog, card, catalog.get_card(h.card_id), stat_card(h), gained_tags(s, h))
		if JsonUtil.as_bool(v["ok"]):
			fit.append(h)
		else:
			unfit = str(v["why"])
	if fit.is_empty():
		return unfit
	same_colour = fit
	var target: HeroState = null
	if wanted.is_empty():
		if same_colour.size() == 1:
			target = same_colour[0]
		elif card.type != "Assist":
			return "say which hero: " + ", ".join(_ids(same_colour))
	else:
		for h: HeroState in same_colour:
			if h.id == wanted:
				target = h
		if target == null:
			return "that hero cannot take this card now"
	# The cost depends on the hero the card is played for (a colorless card's bonus): with no
	# target picked (an Assist), the cheapest of the heroes that fit.
	var payer_hero: HeroState = target if target != null else _cheapest_for(s, p, card, same_colour)
	# A card that costs less for a named card put into the graveyard from the hand or from the hero (TRADE_IN, DQ2):
	# asked with the play, as who wears an Equipment is.
	var trade_card: String = ""
	var ways: PackedStringArray = PackedStringArray() if free else trade_ways(s, p, card, payer_hero)
	if not ways.is_empty():
		if not ways.has(trade) and trade != "none":
			return "say what to trade: " + ", ".join(ways) + ", none"
		if trade != "none":
			trade_card = trade_in_card(s, p, card, payer_hero, trade)
	var cost: int = 0
	# What the price uses up, and the one-card discounts that took nothing off it: those wait for a later card.
	var price_uses: Array[Dictionary] = []
	var waived: PackedStringArray = PackedStringArray()
	if not free:
		_no_trade = trade_card.is_empty()
		var own: int = fx.own_cost(s, p, card, payer_hero)
		_no_trade = false
		var all_uses: Array[Dictionary] = fx.cost_uses(s, p, card, payer_hero)
		cost = _price_with(card, own, all_uses)
		var kept: Array[Dictionary] = _uses_kept(card, own, all_uses)
		for u: Dictionary in all_uses:
			if _same_at(kept, u) < 0:
				price_uses.append(u)
			elif u.has("first"):
				waived.append(str(u["first"]))
	# "Play this card only if …" on a card of any type (an Action's is asked below, with what its effect needs).
	if card.type != "Action":
		var barred: String = _requirement(s, slot, target, card)
		if not barred.is_empty():
			return barred
	# A stage cursed by an opposing side: no Battle Phase cards for a hero standing on it, for the rest of the match.
	if s.phase == GameState.PHASE_BATTLE and target != null and target.is_on_map():
		var under: StageState = s.stage_at(target.hex)
		if under != null and under.cursed_by >= 0 and under.cursed_by != s.team_of(slot):
			return "no Battle Phase cards for a hero on that stage"
	var hp_before: int = target.hp if target != null else 0
	# The DMG the card made its hero pay as an additional cost, for the cards in play that watch for it.
	var hp_cost: int = 0
	var had_phase: Dictionary = target.phase_bonus.duplicate() if target != null else {}
	var had_turn: Dictionary = target.turn_bonus.duplicate() if target != null else {}
	var gain_before: int = _bonus_pwr(target)
	# The cards in play as the card is played: they are the ones that see it (a hero's own card still answers the
	# Evolution that takes its place).
	var watchers: Array[Dictionary] = fx.sources(s)
	if cost > p.energy:
		return "not enough energy (%d, costs %d)" % [p.energy, cost]
	match card.type:
		"Equipment":
			# "Equip this to another friendly Hero in Range with {Tag}": the hero it is played for hands it on.
			var takes: HeroState = target
			var other: FxEffect = _effect_with(card, "EQUIP_OTHER")
			if other != null:
				var fits: Array[HeroState] = equip_other_options(s, target, card, other)
				if fits.is_empty():
					return "no other friendly hero in range that can take it"
				takes = null
				for h: HeroState in fits:
					if h.id == wearer or (wearer.is_empty() and fits.size() == 1):
						takes = h
				if takes == null:
					return "say who takes it: " + ", ".join(_ids(fits))
			# A card traded in from the hero that takes it has left room for this one.
			var freed: int = 1 if trade == "hero" and not trade_card.is_empty() and takes == payer_hero else 0
			if takes.equipment.size() - freed >= s.settings.equipment_limit:
				return "hero already has %d equipment" % s.settings.equipment_limit
			if takes.equipment.has(cid):
				return "hero already has that equipment"
			# "As an additional cost, your Hero takes 3 DMG" on an Equipment: the hero that takes it pays, as it goes on.
			var gear_cost: int = _cost_damage(s, slot, takes, card)
			var no_gear: String = _cannot_pay_dmg(s, takes, gear_cost, card)
			if not no_gear.is_empty():
				return no_gear
			_trade_away(s, p, payer_hero, trade_card, trade)
			trade_card = ""
			_take_from_hand(p, cid)
			takes.equipment.append(cid)
			if takes != target:
				_aimed = takes.id
			s.event("equipped", {"card": cid, "hero": takes.id})
			# An Equipment may weigh (WGT): the hero's size follows.
			_resize(s, takes)
			fx.arm_worn(s, takes, card)
			if gear_cost > 0:
				hp_cost = gear_cost
				hero_damage(s, takes, gear_cost, false, "", cid, s.team_of(takes.owner))
		"Evolution":
			# The card that answers a KO goes on a hero the ring-out's DMG took too, in its start zone (Marko 2026-12-21).
			if not target.is_on_map() and not (reaction and target.zone == HeroState.ZONE_STRIP):
				return "a hero in the start zone cannot evolve"
			var no_form: String = evolve_error(s, target, card)
			if not no_form.is_empty():
				return no_form
			# "As an additional cost, X takes 3 DMG" on an Evolution: paid as it goes on.
			var evo_cost: int = _cost_damage(s, slot, target, card)
			var no_evo: String = _cannot_pay_dmg(s, target, evo_cost, card)
			if not no_evo.is_empty():
				return no_evo
			_take_from_hand(p, cid)
			_evolve(s, target, card)
			if evo_cost > 0:
				hp_cost = evo_cost
				hero_damage(s, target, evo_cost, false, "", cid, s.team_of(target.owner))
		"Assist":
			if p.assists.has(cid):
				return "that assist is already in play"
			var comp_err: String = _companion_blocker(s, slot, target, card)
			if not comp_err.is_empty():
				return comp_err
			if p.assists.size() >= s.settings.assist_limit:
				var out: String = replace
				if not p.assists.has(out):
					return "choose an assist to replace: " + ", ".join(p.assists)
				p.assists.remove_at(p.assists.find(out))
				to_grave(s, slot, out)
			_take_from_hand(p, cid)
			p.assists.append(cid)
			s.event("assist", {"card": cid, "player": slot})
			_note_played(s, slot, cid, "", {})
		"Action":
			if card.bonus.is_empty() and card.effects.is_empty():
				return "card effects are not ready yet"
			var extra: int = _cost_damage(s, slot, target, card)
			var no_extra: String = _cannot_pay_dmg(s, target, extra, card)
			if not no_extra.is_empty():
				return no_extra
			hp_cost = extra
			# An Action whose effect has nothing to work on (no hex for its wall, no core in reach)
			# is not played: it stays in the hand and costs nothing.
			var blocked: String = _requirement(s, slot, target, card)
			if blocked.is_empty():
				blocked = _play_blocker(s, slot, target, card)
			if not blocked.is_empty():
				return blocked
			_take_from_hand(p, cid)
			# The stat box, unless a bonus line says "instead" of it for this hero ("Yellow Bonus: … instead").
			var box: Dictionary[String, int] = {}
			if not fx.box_replaced(s, slot, target, card):
				box = card.bonus
			for key: String in box:
				target.add_bonus(target.phase_bonus, key, box[key])
			# A played token is gone: it never reaches the graveyard.
			if card.token:
				s.event("action", {"card": cid, "hero": target.id, "token": true})
			else:
				p.graveyard.append(cid)
				s.event("action", {"card": cid, "hero": target.id})
			_note_played(s, slot, cid, target.id, box)
		_:
			return "%s cards cannot be played" % card.type
	_trade_away(s, p, payer_hero, trade_card, trade)
	p.energy -= cost
	# "The next Evolution you play this turn costs 2 Energy less": what is for one card (a change marked NEXT, a set
	# price, a once-per-turn discount, a battle's prize) is used up by the card it counted for.
	fx.spend_cost_uses(s, price_uses)
	var played: Dictionary = {"player": slot, "card": cid, "hero": target.id if target != null else "", "phase": s.phase,
		"battle": s.battle_index if s.phase == GameState.PHASE_BATTLE else -1}
	# "The first {Mage} card you play each turn costs 1 less" that took nothing off this card: it is not the first yet.
	if not waived.is_empty():
		played["waived"] = Array(waived)
	s.turn_plays.append(played)
	# "Whenever X targets another friendly Hero with a card": an Equipment X hands on counts too.
	if not _aimed.is_empty():
		var at_hero: HeroState = s.hero(_aimed)
		_aimed = ""
		fx.note_aimed(s, target, at_hero, cid)
	_run_play_effects(s, slot, target, card)
	# Cards in play that watch for a card being played ("Whenever you play a {Fire} card, …").
	fx.on_card_played(s, slot, card, target, {"hp_before": hp_before, "pwr_gain": _bonus_pwr(target) - gain_before, "hp_cost": hp_cost}, watchers)
	_note_gave(s, cid, target, had_phase, had_turn)
	return ""


## What a card played in the battle gave its hero, kept with the card in the battle's list: whatever undoes the
## card takes exactly that back.
func _note_gave(s: GameState, cid: String, target: HeroState, had_phase: Dictionary, had_turn: Dictionary) -> void:
	if target == null or s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return
	var played: Array = JsonUtil.as_array(s.battles[s.battle_index].get("played", []))
	for i: int in range(played.size() - 1, -1, -1):
		var x: Dictionary = played[i]
		if str(x.get("card", "")) == cid and str(x.get("hero", "")) == target.id and not x.has("gave_phase"):
			x["gave_phase"] = _bonus_diff(target.phase_bonus, had_phase)
			x["gave_turn"] = _bonus_diff(target.turn_bonus, had_turn)
			return


static func _bonus_diff(now: Dictionary, was: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in now:
		var d: int = JsonUtil.as_int(now[k]) - JsonUtil.as_int(was.get(k, 0))
		if d != 0:
			out[k] = d
	return out


## Things a Battle Phase card waits for in its battle: gone when the card is undone.
const WAITING_MODS: Array[String] = ["rebirth", "hit_back", "catch_core", "mark_hitters", "next_card", "cost"]


## A card played in this battle is undone (Marko 2026-11-22): it loses the stats it gave and its effects that still
## wait ("If you win this Battle, …"); what already happened stays. `x` is its entry in the battle's list.
func undo_card(s: GameState, x: Dictionary) -> void:
	var h: HeroState = s.hero(str(x.get("hero", "")))
	if h != null:
		var gave_phase: Dictionary = JsonUtil.as_dict(x.get("gave_phase", x.get("bonus", {})))
		for k: Variant in gave_phase:
			h.add_bonus(h.phase_bonus, str(k), -JsonUtil.as_int(gave_phase[k]))
		var gave_turn: Dictionary = JsonUtil.as_dict(x.get("gave_turn", {}))
		for k: Variant in gave_turn:
			h.add_bonus(h.turn_bonus, str(k), -JsonUtil.as_int(gave_turn[k]))
		clamp_hp(s, h)
	for i: int in range(s.deferred.size() - 1, -1, -1):
		var d: Dictionary = s.deferred[i]
		if str(JsonUtil.as_dict(d.get("ctx", {})).get("card", "")) == str(x.get("card", "")) and str(d.get("hero", "")) == str(x.get("hero", "")):
			s.deferred.remove_at(i)
			break
	for i: int in range(s.turn_mods.size() - 1, -1, -1):
		var m: Dictionary = s.turn_mods[i]
		if WAITING_MODS.has(str(m.get("kind", ""))) and str(m.get("card", "")) == str(x.get("card", "")) and str(m.get("hero", "")) == str(x.get("hero", "")):
			s.turn_mods.remove_at(i)
			break
	x["negated"] = true
	x["used"] = true
	s.event("card_undone", {"card": x.get("card", ""), "hero": x.get("hero", "")})


## The Power a played card gave from its stat box alone ("Your Hero gets its Power bonus."): not what its text gave,
## nor what a card in play added to it. `x` is its entry in the battle's list.
static func box_power(x: Dictionary) -> int:
	return JsonUtil.as_int(JsonUtil.as_dict(x.get("bonus", {})).get("pwr", 0)) - JsonUtil.as_int(JsonUtil.as_dict(x.get("added", {})).get("pwr", 0))


## The card's effect that carries the verb; null when none does.
func _effect_with(card: CardDef, verb: String) -> FxEffect:
	for e: FxEffect in card.effects:
		if e.has_verb(verb):
			return e
	return null


## The heroes an Equipment with EQUIP_OTHER may go on: other heroes of the player on the map, in the range of the
## hero it is played for, carrying the tag the line names, with room for it.
func equip_other_options(s: GameState, by: HeroState, card: CardDef, e: FxEffect) -> Array[HeroState]:
	var out: Array[HeroState] = []
	var tag: String = ""
	for a: Dictionary in e.actions:
		for x: String in JsonUtil.as_strings(a["args"]):
			if x.begins_with("{"):
				tag = x
	if by == null:
		return out
	for h: HeroState in s.heroes_of(by.owner):
		if h == by or not h.is_on_map() or not in_range(s, by, h) or h.equipment.has(card.id) or h.equipment.size() >= s.settings.equipment_limit:
			continue
		if tag.is_empty() or hero_has_tag(s, h, tag):
			out.append(h)
	return out


## The Power the hero has from this phase and this turn's bonuses (what cards gave it).
func _bonus_pwr(h: HeroState) -> int:
	if h == null:
		return 0
	return JsonUtil.as_int(h.phase_bonus.get("pwr", 0)) + JsonUtil.as_int(h.turn_bonus.get("pwr", 0))


## A card played in the battle being fought, for the combo offer: who, which hero (an Assist has none)
## and the stat bonus it put on the hero.
func _note_played(s: GameState, slot: int, cid: String, hero: String, bonus: Dictionary) -> void:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return
	var b: Dictionary = s.battles[s.battle_index]
	var played: Array = JsonUtil.as_array(b.get("played", []))
	played.append({"player": slot, "card": cid, "hero": hero, "bonus": bonus.duplicate(), "used": false})
	b["played"] = played


## A bonus something in play put on the card played last in this battle ("The first {Mage} card you play gets
## +2000 Power"): kept with that card, so whatever takes the card back takes the bonus too.
func note_card_bonus(s: GameState, stat_key: String, amount: int) -> void:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return
	var played: Array = JsonUtil.as_array(s.battles[s.battle_index].get("played", []))
	if played.is_empty():
		return
	var last: Dictionary = JsonUtil.as_dict(played[played.size() - 1])
	var bonus: Dictionary = JsonUtil.as_dict(last.get("bonus", {}))
	bonus[stat_key] = JsonUtil.as_int(bonus.get(stat_key, 0)) + amount
	last["bonus"] = bonus
	var added: Dictionary = JsonUtil.as_dict(last.get("added", {}))
	added[stat_key] = JsonUtil.as_int(added.get(stat_key, 0)) + amount
	last["added"] = added
	played[played.size() - 1] = last
	s.battles[s.battle_index]["played"] = played


## Combo (2026-11-07; Marko 2026-11-21: a bonus on top, not a replacement): two cards of a combo's pair played by
## one player in the same battle. Both resolve as ever; right after the second, its player may pay the combo's
## extra energy and the Combo card's effect comes on top of them. The Combo card says who plays them (Marko
## 2026-11-22): a team combo two different heroes, a solo combo one hero both. A solo combo may name three cards
## (Marko 2026-12-27): it is offered once the last of them is played. The decision, or {} when no combo is on offer.
func _combo_offer(s: GameState, slot: int, cid: String) -> Dictionary:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return {}
	var card: CardDef = catalog.get_card(cid)
	if card == null or (card.type != "Action" and card.type != "Assist"):
		return {}
	# A token is never part of a combo (GDD 10, 2026-11-14), whatever a combo card lists.
	if card.token:
		return {}
	var hero: String = ""
	var options: Array = []
	for combo: CardDef in catalog.of_type("Combo"):
		# A table combo is made of what lies on the table, never of two cards played.
		if combo.combo_kind == "table":
			continue
		if not combo.ingredients.has(cid) or not combo.is_ready():
			continue
		if Array(combo.ingredients).any(func(id: String) -> bool: return catalog.get_card(id) != null and catalog.get_card(id).token):
			continue
		var made: Array[Dictionary] = _combo_played(s, slot, combo, cid)
		if made.is_empty() or s.player(slot).energy < combo_cost(s, slot, combo):
			continue
		if not _combo_payable(s, slot, combo, _combo_heroes(s, made)):
			continue
		hero = str(made[made.size() - 1].get("hero", ""))
		var option: Dictionary = {"id": combo.id, "with": str(made[0].get("card", "")), "with_hero": str(made[0].get("hero", "")), "extra": combo_cost(s, slot, combo)}
		# Of three cards: every one of them, in the order they were played.
		if made.size() > 2:
			option["cards"] = made.map(func(m: Dictionary) -> String: return str(m.get("card", "")))
		options.append(option)
	if options.is_empty():
		return {}
	return {"type": DECISION_COMBO, "player": slot, "card": cid, "hero": hero, "combos": options}


## The played cards `combo` would be made of now, in the order they were played, the one played last (`last_id`)
## at the end: records of this battle's card round not yet in a combo; [] when they are not all there.
## A team combo (Marko 2026-11-22): two cards played for two different heroes of the player in the battle (an
## Assist has no hero and pairs with any). A solo combo: two or three cards played for the same hero (an Assist goes
## with the others' hero). The same holds when a card is asked for more than once.
func _combo_played(s: GameState, slot: int, combo: CardDef, last_id: String) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	var solo: bool = combo.combo_kind == "solo"
	if combo.ingredients.size() != 2 and not (solo and combo.ingredients.size() == 3):
		return none
	var rest: Array[String] = []
	rest.assign(Array(combo.ingredients))
	rest.erase(last_id)
	if rest.size() != combo.ingredients.size() - 1 or (not solo and card_context_heroes(s, slot).size() < 2):
		return none
	# The records that may take part, oldest first; the newest one of `last_id` is the card just played.
	var free: Array[Dictionary] = []
	for v: Variant in JsonUtil.as_array(s.battles[s.battle_index].get("played", [])):
		var r: Dictionary = JsonUtil.as_dict(v)
		if JsonUtil.as_int(r.get("player", -1), -1) == slot and combo.ingredients.has(str(r.get("card", ""))) and not JsonUtil.as_bool(r.get("used", false)):
			free.append(r)
	var last: Dictionary = {}
	for i: int in range(free.size() - 1, -1, -1):
		if str(free[i].get("card", "")) == last_id:
			last = free[i]
			free.remove_at(i)
			break
	if last.is_empty():
		return none
	var by: String = str(last.get("hero", ""))
	if not solo:
		for r: Dictionary in free:
			var other: String = str(r.get("hero", ""))
			# Not both on one hero.
			if str(r.get("card", "")) == rest[0] and (other.is_empty() or by.is_empty() or other != by):
				var pair: Array[Dictionary] = [r, last]
				return pair
		return none
	# One hero for all of them: the last card's, or when that was an Assist, whoever has the others.
	var heroes: Array[String] = [by]
	if by.is_empty():
		heroes.clear()
		for r: Dictionary in free:
			if not heroes.has(str(r.get("hero", ""))):
				heroes.append(str(r.get("hero", "")))
	for h: String in heroes:
		var want: Array[String] = rest.duplicate()
		var out: Array[Dictionary] = []
		for r: Dictionary in free:
			var its: String = str(r.get("hero", ""))
			if want.has(str(r.get("card", ""))) and (its.is_empty() or its == h):
				want.erase(str(r.get("card", "")))
				out.append(r)
		if want.is_empty():
			out.append(last)
			return out
	return none


## The heroes a combo works for: the ones its cards were played for (one, when all were played for it).
func _combo_heroes(s: GameState, made: Array[Dictionary]) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for r: Dictionary in made:
		var h: HeroState = s.hero(str(r.get("hero", "")))
		if h != null and not out.has(h):
			out.append(h)
	return out


## Can every hero of the combo pay its additional cost (COST_DAMAGE needs more HP than it takes)?
func _combo_payable(s: GameState, slot: int, combo: CardDef, heroes: Array[HeroState]) -> bool:
	for h: HeroState in heroes:
		var n: int = _cost_damage(s, slot, h, combo)
		if not _cannot_pay_dmg(s, h, n, combo).is_empty():
			return false
	return true


## The combo is paid: its cards stay as they were played, and the Combo card comes on top. Its stat boxes
## and whatever its text does for "your Hero" go to every hero the cards were played for (Marko 2026-11-21);
## an effect that names its own targets ("Each of your Heroes in this Battle …") runs once.
func _accept_combo(s: GameState, slot: int, d: Dictionary, option: Dictionary) -> String:
	var p: PlayerState = s.player(slot)
	var cid: String = str(d.get("card", ""))
	var combo: CardDef = catalog.get_card(str(option.get("id", "")))
	if combo == null:
		return "that combo cannot be made now"
	var extra: int = combo_cost(s, slot, combo)
	if p.energy < extra:
		return "not enough energy (%d, costs %d)" % [p.energy, extra]
	var made: Array[Dictionary] = _combo_played(s, slot, combo, cid)
	if made.is_empty():
		return "the other cards of the combo are no longer in this battle"
	var heroes: Array[HeroState] = _combo_heroes(s, made)
	if not _combo_payable(s, slot, combo, heroes):
		return "a hero cannot pay the combo's additional cost"
	p.energy -= extra
	var cards: Array = []
	var by: Array = []
	for r: Dictionary in made:
		r["used"] = true
		cards.append(str(r.get("card", "")))
		by.append(str(r.get("hero", "")))
	s.event("combo", {"combo": combo.id, "cards": cards, "heroes": by, "player": slot, "extra": extra})
	for h: HeroState in heroes:
		for k: String in combo.bonus:
			h.add_bonus(h.phase_bonus, k, combo.bonus[k])
	# The last card's hero leads (an earlier one's for an Assist): effects that run once run for it.
	var lead: Array[HeroState] = []
	if not heroes.is_empty():
		lead.append(heroes[heroes.size() - 1])
	for e: FxEffect in combo.effects:
		if _for_each_hero(e) and not heroes.is_empty():
			for h: HeroState in heroes:
				_run_play_effect(s, slot, h, combo, e, s.battle_index)
		else:
			_run_play_effect(s, slot, lead[0] if not lead.is_empty() else null, combo, e, s.battle_index)
	fx.on_combo(s, slot, combo, heroes)
	_queue_core_returns(s)
	return ""


# --- the card rework of 2026-12-26: colours, a banned tag, a shot, a stopped move ------------------------

## May `card` be played for `h` as far as colour goes: its own colour, a colorless card, or a tag a card on the
## hero lets it play in any colour ("X can play {Sage} cards of any color.").
func plays_for(s: GameState, card: CardDef, h: HeroState) -> bool:
	var hc: CardDef = catalog.get_card(h.card_id)
	return hc != null and (card.plays_for_color(hc.color) or fx.tag_passive(s, h, "ANY_COLOR", card))


## Why `slot` may not play `card` in the battle being fought ("" when it may): a hero of the other side in it
## bans the card's tag ("{Lightning} cards can't be played in a Battle against this Hero.").
func banned_by(s: GameState, slot: int, card: CardDef) -> String:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return ""
	for id: String in JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])):
		var h: HeroState = s.hero(id)
		if h != null and s.team_of(h.owner) != s.team_of(slot) and fx.tag_passive(s, h, "BAN_TAG", card):
			return "that card can't be played in a battle against %s" % hero_name(h)
	return ""


## Is there nothing between hexes `a` and `b` on the straight line from one to the other: no wall, no hero but
## those in `but`, no companion?
func clear_line(s: GameState, a: Vector2i, b: Vector2i, but: Array[HeroState] = []) -> bool:
	var n: int = Hex.distance(a, b)
	for i: int in range(1, n):
		var t: float = float(i) / float(n)
		var at: Vector2i = Hex.cube_round(a.x + (b.x - a.x) * t + 0.000001, a.y + (b.y - a.y) * t + 0.000002)
		var on: HeroState = s.hero_at(at)
		if s.wall_at(at) or s.companion_at(at) != null or (on != null and not but.has(on)):
			return false
	return true


## The heroes a shot from `from` can hit: every other hero on the map with a clear straight line to it, friend or
## foe ("The first Hero it hits takes 1 DMG, friendly or not.").
func shot_targets(s: GameState, from: HeroState) -> Array[HeroState]:
	var out: Array[HeroState] = []
	if from == null or not from.is_on_map():
		return out
	for h: HeroState in s.heroes:
		var ends: Array[HeroState] = [from, h]
		if h != from and h.is_on_map() and not h.is_hidden() and clear_line(s, from.hex, h.hex, ends):
			out.append(h)
	return out


## A card in play of an opponent of `slot` that stops moves near its hero (STOP_MOVES), when these effects could
## move a hero within its reach and its player has the Energy: {"player", "guard", "cost"}; {} when there is none.
## Where the heroes stand before anything moves is what counts.
func _stop_guard(s: GameState, slot: int, ctx: Dictionary, effects: Array) -> Dictionary:
	var moved: Array[HeroState] = []
	var looked: bool = false
	for src: Dictionary in fx.sources(s):
		var owner: int = JsonUtil.as_int(src["player"], -1)
		if owner < 0 or s.team_of(owner) == s.team_of(slot):
			continue
		var guard: CardDef = src["card"]
		for e: FxEffect in guard.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "STOP_MOVES":
					continue
				var args: PackedStringArray = a["args"]
				if s.player(owner).energy < args[2].to_int():
					continue
				if not looked:
					looked = true
					moved = fx.could_move(s, ctx, effects)
				for near: HeroState in s.heroes_of(owner):
					if not near.is_on_map() or not hero_is(s, near, args[0]):
						continue
					for h: HeroState in moved:
						if Hex.distance(h.hex, near.hex) <= args[1].to_int():
							return {"player": owner, "guard": guard.id, "cost": args[2].to_int()}
	return {}


## Asks the guarding player (see _stop_guard) before these effects run; `later` is what the answer needs to run them
## after all. True when it asked: the effects wait for the answer.
func stop_offer(s: GameState, slot: int, ctx: Dictionary, effects: Array, later: Dictionary) -> bool:
	var guard: Dictionary = _stop_guard(s, slot, ctx, effects)
	if guard.is_empty():
		return false
	var d: Dictionary = {"type": DECISION_STOP, "player": guard["player"], "by": slot, "card": ctx.get("card", ""), "guard": guard["guard"], "cost": guard["cost"]}
	d.merge(later)
	s.pending.append(d)
	return true


# --- Table combos (GDD 10, 2026-12-26) ---------------------------------------------------------------
# "You have every part on the table: pay and fire, once a turn." The parts are two or three cards already in
# play: Assists of the player and Equipment on one of its heroes. Firing is a move of the card round, in any
# phase that has one. The cards stay unless the combo's own text sends them away.

## Are the combo's cards all in play for `slot`, its Equipment all on `h`?
func table_combo_parts_on(s: GameState, slot: int, combo: CardDef, h: HeroState) -> bool:
	var p: PlayerState = s.player(slot)
	for cid: String in combo.ingredients:
		var part: CardDef = catalog.get_card(cid)
		if part == null:
			return false
		if part.type == "Equipment":
			if h == null or not h.equipment.has(cid):
				return false
		elif not p.assists.has(cid):
			return false
	return true


## The hero a table combo of `slot` is for: the one that wears its Equipment; with no Equipment in it, always the
## activated one (Marko 2026-12-27), as for a card from the hand. Null when its cards are not all on the table.
func table_combo_hero(s: GameState, slot: int, combo: CardDef, asked: String = "") -> HeroState:
	if combo == null or combo.type != "Combo" or combo.combo_kind != "table":
		return null
	var worn: bool = false
	for cid: String in combo.ingredients:
		var part: CardDef = catalog.get_card(cid)
		worn = worn or (part != null and part.type == "Equipment")
	var first: HeroState = null
	for h: HeroState in s.heroes_of(slot):
		if not h.is_on_map() or h.is_hidden() or not table_combo_parts_on(s, slot, combo, h):
			continue
		if not worn and h.id != str(s.active.get(slot, "")):
			continue
		if h.id == asked:
			return h
		if first == null:
			first = h
	return first if asked.is_empty() or worn else null


static func _table_combo_key(slot: int, combo: CardDef) -> String:
	return "table_combo|%d|%s" % [slot, combo.id]


## Does the combo stay in play after it fires (any line that is not a PLAY line)?
static func table_combo_stays(combo: CardDef) -> bool:
	for e: FxEffect in combo.effects:
		if e.when != "PLAY":
			return true
	return false


func table_combo_active(s: GameState, slot: int, combo_id: String) -> bool:
	for held: Dictionary in s.player(slot).table_combos:
		if str(held.get("combo", "")) == combo_id:
			return true
	return false


## Why `slot` cannot fire the table combo now ("" when it can).
func table_combo_error(s: GameState, slot: int, combo_id: String, hero_id: String = "") -> String:
	var combo: CardDef = catalog.get_card(combo_id)
	if combo == null or combo.type != "Combo" or combo.combo_kind != "table" or not combo.is_ready():
		return "that is not a table combo"
	var h: HeroState = table_combo_hero(s, slot, combo, hero_id)
	if h == null:
		return "not all of its cards are on the table"
	if table_combo_active(s, slot, combo.id):
		return "that combo is already in play"
	if s.abilities_used.has(_table_combo_key(slot, combo)):
		return "once per turn"
	var cost: int = combo_cost(s, slot, combo)
	if s.player(slot).energy < cost:
		return "not enough energy (%d, costs %d)" % [s.player(slot).energy, cost]
	var heroes: Array[HeroState] = [h]
	if not _combo_payable(s, slot, combo, heroes):
		return "the hero cannot pay the combo's additional cost"
	return _play_blocker(s, slot, h, combo)


## The table combos `slot` could fire now: {"combo", "hero", "cost", "cards"}. The HUD shows each as a card
## with a price beside the hand; nothing is said about a combo that lacks a part.
func table_combo_options(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.player(slot) == null:
		return out
	for combo: CardDef in catalog.of_type("Combo"):
		if combo.combo_kind != "table" or not table_combo_error(s, slot, combo.id).is_empty():
			continue
		out.append({"combo": combo.id, "hero": table_combo_hero(s, slot, combo).id, "cost": combo_cost(s, slot, combo), "cards": Array(combo.ingredients)})
	return out


func _fire_table_combo(s: GameState, slot: int, combo: CardDef, h: HeroState) -> void:
	var p: PlayerState = s.player(slot)
	var cost: int = combo_cost(s, slot, combo)
	p.energy -= cost
	s.abilities_used.append(_table_combo_key(slot, combo))
	var stays: bool = table_combo_stays(combo)
	s.event("table_combo", {"combo": combo.id, "player": slot, "hero": h.id, "cards": Array(combo.ingredients), "extra": cost, "stays": stays})
	# In play before its PLAY lines run: a line that sends a part away ends it at once.
	if stays:
		p.table_combos.append({"combo": combo.id, "hero": h.id})
	for k: String in combo.bonus:
		h.add_bonus(h.phase_bonus if s.phase == GameState.PHASE_BATTLE else h.turn_bonus, k, combo.bonus[k])
	for e: FxEffect in combo.effects:
		if e.when == "PLAY":
			_run_play_effect(s, slot, h, combo, e, s.battle_index if s.phase == GameState.PHASE_BATTLE else -1)
	fx.on_combo(s, slot, combo, [h] as Array[HeroState])
	_queue_core_returns(s)
	_prune_table_combos(s)
	if stays:
		clamp_hp(s, h)
		_resize(s, h)


## The cards a table combo lasts with, when its text names them ("While Lucky is in play, …": PASSIVE IF IN_PLAY {Lucky});
## empty for one that lasts while all its parts and its hero do.
static func combo_lasts_with(combo: CardDef) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if combo != null and combo.type == "Combo":
		for e: FxEffect in combo.effects:
			if e.when == "PASSIVE" and e.cond == "IN_PLAY":
				for n: String in e.cond_args:
					if not out.has(n):
						out.append(n)
	return out


## A table combo in play ends the moment one of its cards leaves the table or its hero does: to have it again
## the player pays again.
func _prune_table_combos(s: GameState) -> void:
	for p: PlayerState in s.players:
		for held: Dictionary in p.table_combos.duplicate():
			var combo: CardDef = catalog.get_card(str(held.get("combo", "")))
			var h: HeroState = s.hero(str(held.get("hero", "")))
			var lasts: PackedStringArray = combo_lasts_with(combo)
			if not lasts.is_empty():
				if Array(lasts).all(func(card_name: String) -> bool: return fx.in_play(s, p.slot, card_name)):
					continue
			elif combo != null and h != null and h.is_on_map() and table_combo_parts_on(s, p.slot, combo, h):
				continue
			p.table_combos.erase(held)
			s.event("table_combo_lost", {"combo": held.get("combo", ""), "player": p.slot, "hero": held.get("hero", "")})
			if h != null:
				clamp_hp(s, h)
				_resize(s, h)


## The extra energy a combo costs this player now ("Your combos cost 2 Energy less").
func combo_cost(s: GameState, slot: int, combo: CardDef) -> int:
	var mod: int = 0
	var set_to: int = -1
	for u: Dictionary in fx.cost_uses(s, s.player(slot), combo, null):
		if not u.has("set"):
			mod += JsonUtil.as_int(u.get("amount", 0))
		elif not u.has("mod"):
			# "Your combos with an {X} card cost 1 Energy" (a card in play): that price when it is the lower one.
			set_to = JsonUtil.as_int(u["set"]) if set_to < 0 else mini(set_to, JsonUtil.as_int(u["set"]))
	# Like a card (Marko 2026-11-22): a discount never brings a combo that costs something under 1.
	var cost: int = maxi(combo.extra_cost + mod, 0 if combo.extra_cost <= 0 else 1)
	return mini(cost, set_to) if set_to >= 0 else cost


## Does a combo's effect speak of "your Hero" (then it runs for each hero of the combo), or of targets of its own?
func _for_each_hero(e: FxEffect) -> bool:
	if e.bonus or e.cond == "ACTIVATED":
		return true
	for a: Dictionary in e.actions:
		if str(a["target"]) == "SELF" or str(a["verb"]) == "COST_DAMAGE":
			return true
	return false


## Why the first effect an Action runs as it is played cannot start ("" when it can).
func _play_blocker(s: GameState, slot: int, target: HeroState, card: CardDef) -> String:
	var ctx: Dictionary = {"player": slot, "hero": target.id if target != null else "", "card": card.id, "stage": "", "in_hand": s.player(slot).hand.has(card.id)}
	for e: FxEffect in card.effects:
		if e.when == "PASSIVE" or e.when == "REVEAL" or FxEffect.TRIGGER_WHENS.has(e.when) or e.waits_for_battle():
			continue
		if not fx.cond_ok(s, ctx, e):
			continue
		var err: String = fx.first_error(s, ctx, e)
		# A line that is only a cost ("As an additional cost, deactivate a Core on your Hero.") is followed by what the
		# card does: that has to be able to start too, or the cost would be paid for nothing.
		if not err.is_empty() or not _only_costs(e):
			return err
	return ""


## Is the effect nothing but what the card asks of its player before it does anything?
func _only_costs(e: FxEffect) -> bool:
	for a: Dictionary in e.actions:
		if not ["REQUIRE", "COST_DAMAGE", "COST_DISCARD", "DEACTIVATE_CORE", "PAY", "OWN_COST"].has(str(a["verb"])):
			return false
	return not e.actions.is_empty()


## "Play this card only if …" (REQUIRE): why the card may not be played now, "" when it may.
func _requirement(s: GameState, slot: int, target: HeroState, card: CardDef) -> String:
	var ctx: Dictionary = {"player": slot, "hero": target.id if target != null else "", "card": card.id, "stage": ""}
	for e: FxEffect in card.effects:
		if e.has_verb("REQUIRE") and fx.cond_ok(s, ctx, e):
			var err: String = fx.first_error(s, ctx, e)
			if not err.is_empty():
				return err
	return ""


## Effects that happen as the card is played: PLAY ones, and phase ones on an Action
## (its WHEN only says when it may be played). "If you win" ones wait for the battle.
func _run_play_effects(s: GameState, slot: int, target: HeroState, card: CardDef, battle: int = -1, asked: bool = false) -> void:
	# A card in play of an opponent may stop a card that would move a hero near its own: asked before anything runs.
	if not asked and stop_offer(s, slot, {"player": slot, "hero": target.id if target != null else "", "card": card.id, "stage": ""}, card.effects,
			{"what": "card", "hero": target.id if target != null else "", "battle": battle}):
		return
	for e: FxEffect in card.effects:
		_run_play_effect(s, slot, target, card, e, battle)
	# A core the card took off comes back now, after the card's own choices.
	_queue_core_returns(s)


## One effect of a card as it is played for `target` (null: no hero).
func _run_play_effect(s: GameState, slot: int, target: HeroState, card: CardDef, e: FxEffect, battle: int = -1) -> void:
	var ctx: Dictionary = {"player": slot, "hero": target.id if target != null else "", "card": card.id, "stage": ""}
	if battle >= 0:
		ctx["battle"] = battle
	if e.when == "PASSIVE" or e.when == "REVEAL" or FxEffect.TRIGGER_WHENS.has(e.when):
		return
	if card.type != "Action" and card.type != "Combo" and e.when != "PLAY":
		return
	if e.optional and card.type != "Action":
		return
	if not fx.cond_ok(s, ctx, e):
		return
	if e.waits_for_battle() and not e.arms_on_play():
		s.deferred.append({"player": slot, "hero": ctx["hero"], "fx": e.line, "ctx": ctx})
		return
	var err: String = fx.run(s, ctx, e)
	if not err.is_empty():
		s.event("fx_skipped", {"card": card.id, "why": err})


## The phase an Action is locked to ("" = any card round).
func _play_phase(card: CardDef) -> String:
	if card.type != "Action":
		# An Equipment handed to another hero is played in the phase its sentence opens with.
		var other: FxEffect = _effect_with(card, "EQUIP_OTHER")
		return other.when if other != null and other.when != "PLAY" and other.when != "PASSIVE" else ""
	for e: FxEffect in card.effects:
		if e.when != "PLAY" and e.when != "PASSIVE" and not FxEffect.TRIGGER_WHENS.has(e.when):
			return e.when
	return ""


## The damage `target` pays as the card's additional cost: its COST_DAMAGE that counts for this hero (a bonus
## may replace it: "Do not pay the additional cost" is INSTEAD … COST_DAMAGE 0).
func _cost_damage(s: GameState, slot: int, target: HeroState, card: CardDef) -> int:
	var ctx: Dictionary = {"player": slot, "hero": target.id if target != null else "", "card": card.id, "stage": ""}
	for e: FxEffect in card.effects:
		if not e.has_verb("COST_DAMAGE") or not fx.cond_ok(s, ctx, e):
			continue
		for a: Dictionary in e.actions:
			if str(a["verb"]) == "COST_DAMAGE":
				var args: PackedStringArray = a["args"]
				return args[0].to_int()
	return 0


## Why the hero cannot pay `n` DMG as a cost ("" when it can). A hero that takes no DMG now cannot pay with it, so the
## card is not played at all (Marko 2026-12-29). One whose DMG the hand pays needs that many other cards, not the HP.
func _cannot_pay_dmg(s: GameState, h: HeroState, n: int, card: CardDef) -> String:
	if n <= 0:
		return ""
	if takes_no_dmg(s, h):
		return "%s can't take DMG, so it can't pay with it" % hero_name(h)
	if not fx.hand_first(s, h).is_empty():
		var hand: PackedStringArray = s.player(h.owner).hand
		var left: int = hand.size() - fx.hand_owed(s, h.owner) - (1 if hand.has(card.id) else 0)
		return "" if left >= n else "cannot pay %d DMG from the hand" % n
	return "cannot pay %d damage" % n if h.hp <= n else ""


## Does the hero take no DMG at all now, its own side's included?
func takes_no_dmg(s: GameState, h: HeroState) -> bool:
	return h.has_status("stone") or h.has_status("no_dmg") or (h.has_status("soft_body") and s.phase == GameState.PHASE_BATTLE)


## Energy a card costs this player now: discounts never go below 1 (GDD 10). `hero` is the hero
## the card is played for (a colorless card's own-cost bonus); without one, the cheapest of the
## heroes it could go to now, so the hand shows the price the player can get.
func card_cost(s: GameState, p: PlayerState, card: CardDef, hero: HeroState = null) -> int:
	if hero == null:
		hero = _cheapest_for(s, p, card, playable_heroes(s, p.slot, card))
	return _price_with(card, fx.own_cost(s, p, card, hero), fx.cost_uses(s, p, card, hero))


## What `card` costs with its own bonus (`own`) and these changes to its price (FxRuntime.cost_uses).
func _price_with(card: CardDef, own: int, uses: Array[Dictionary]) -> int:
	# "Without paying its cost."
	if uses.any(func(u: Dictionary) -> bool: return JsonUtil.as_bool(u.get("free", false))):
		return 0
	var mod: int = own
	var set_to: int = -1
	for u: Dictionary in uses:
		if u.has("set"):
			var to: int = JsonUtil.as_int(u["set"])
			set_to = to if set_to < 0 else mini(set_to, to)
		else:
			mod += JsonUtil.as_int(u.get("amount", 0))
	if card.cost <= 0:
		return maxi(card.cost + mod, 0)
	# A discount never takes a card under 1; a card may name a higher floor of its own (MIN_COST).
	var cost: int = maxi(card.cost + mod, maxi(1, fx.min_cost(card)))
	# "The next card you play costs 1 Energy" (SET_COST, DQ2): that price when it is the lower one.
	return mini(cost, maxi(set_to, 1)) if set_to >= 0 else cost


## Of the changes to a card's price, the ones the card does not use up: a discount for one card that takes nothing
## off this one (it already costs 1, or the others got it there) waits for the next card it saves Energy on (GDD 10,
## 2026-12-09). What lasts longest is kept first: a battle's prize, then a turn's change, then a once-per-turn line.
func _uses_kept(card: CardDef, own: int, uses: Array[Dictionary]) -> Array[Dictionary]:
	var counted: Array[Dictionary] = uses.duplicate()
	var kept: Array[Dictionary] = []
	var price: int = _price_with(card, own, counted)
	for i: int in range(uses.size() - 1, -1, -1):
		var u: Dictionary = uses[i]
		if not (u.has("once") or u.has("mod") or u.has("lasting") or u.has("first")):
			continue
		if not u.has("set") and JsonUtil.as_int(u.get("amount", 0)) >= 0:
			continue
		var without: Array[Dictionary] = counted.duplicate()
		without.remove_at(_same_at(without, u))
		if _price_with(card, own, without) == price:
			counted = without
			kept.append(u)
	return kept


static func _same_at(list: Array[Dictionary], d: Dictionary) -> int:
	for i: int in list.size():
		if is_same(list[i], d):
			return i
	return -1


## The heroes in the card round's context that this card may go to now (colour and first tag).
func playable_heroes(s: GameState, slot: int, card: CardDef) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for h: HeroState in card_context_heroes(s, slot):
		var hc: CardDef = catalog.get_card(h.card_id)
		if hc == null or not plays_for(s, card, h):
			continue
		if JsonUtil.as_bool(FirstTag.play_verdict(catalog, card, hc, stat_card(h), gained_tags(s, h))["ok"]):
			out.append(h)
	return out


## Of these heroes, the one the card costs least for (its colour bonus); null when none.
func _cheapest_for(s: GameState, p: PlayerState, card: CardDef, heroes: Array[HeroState]) -> HeroState:
	var best: HeroState = null
	var best_cost: int = 0
	for h: HeroState in heroes:
		var c: int = fx.own_cost(s, p, card, h) + fx.cost_mod(s, p, card, h)
		if best == null or c < best_cost:
			best = h
			best_cost = c
	return best


## ROLL_AGAIN: the activated hero rolls once more, right away, in the Roll phase.
func roll_again(s: GameState, slot: int) -> String:
	if s.phase != GameState.PHASE_ROLL or not s.rolled:
		return "roll again only works in the Roll phase after the roll"
	var h: HeroState = s.active_hero(slot)
	if h == null or h.is_ko():
		return "no activated hero to roll"
	s.rolled = false
	# Only this hero is thrown again (playtest 2026-11-06: the others' aims stayed and their balls were
	# thrown a second time with the same aim); the others stay where they stopped, as with roll_retry.
	for other: int in s.aims.keys():
		s.aims[other] = {"skip": true}
	s.aims.erase(slot)
	s.choices[slot] = true
	s.pending_rolls = PackedStringArray([h.id])
	# The other offers of this stop fall away; everyone gets a new one when the ball stops again.
	s.pending = s.pending.filter(func(d: Dictionary) -> bool: return str(d.get("type", "")) != DECISION_ROLL_OFFER)
	s.roll_offered = false
	s.event("roll_again", {"hero": h.id})
	return ""


## A core comes off a hero (deactivated by an effect): its owner puts it back within the
## hero's range at the next phase, like an overflow core.
func deactivate_core(s: GameState, h: HeroState, cid: String) -> void:
	if not h.cores.has(cid):
		return
	var c: CoreState = s.core(cid)
	h.cores.remove_at(h.cores.find(cid))
	if c == null:
		return
	# One of Bochet's cores is lost for good, not put back.
	if c.is_bochet():
		s.event("core_deactivated", {"core": c.id, "hero": h.id})
		_remove_core(s, c, "deactivated")
		fx.on_core_used(s, h)
		return
	c.place = CoreState.IN_INVENTORY
	c.holder = ""
	c.picked_by = h.id
	s.player(h.owner).inventory.append(c.id)
	s.event("core_deactivated", {"core": c.id, "hero": h.id})
	fx.on_core_used(s, h)


## The card leaves the hand as it is played; a token leaves the tokens beside it.
func _take_from_hand(p: PlayerState, cid: String) -> void:
	var at: int = p.hand.find(cid)
	if at >= 0:
		p.hand.remove_at(at)
		return
	at = p.tokens.find(cid)
	if at >= 0:
		p.tokens.remove_at(at)


## TOKEN (GDD 10, 2026-11-14): n copies of a token card appear beside the player's hand, open to everyone.
## Nothing is made in the End phase (the turn's end would take it at once). "" or why not.
func make_token(s: GameState, slot: int, cid: String, n: int = 1) -> String:
	var card: CardDef = catalog.get_card(cid)
	if card == null or not card.token:
		return "%s is not a token card" % cid
	var p: PlayerState = s.player(slot)
	if p == null:
		return "no such player"
	if s.phase == GameState.PHASE_END:
		return ""
	var count: int = maxi(n, 1)
	# A card that keeps this token over the turn also says how many there may be.
	var cap: int = token_cap(s, slot, cid)
	if cap > 0:
		count = mini(count, maxi(cap - p.tokens.count(cid), 0))
	for _i: int in count:
		p.tokens.append(cid)
	if count > 0:
		s.event("token", {"player": slot, "card": cid, "amount": count})
	return ""


## The end of the turn takes every token nobody played: no graveyard, as if it had never been. A token a card in
## play keeps ("Your X Tokens stay at the end of the turn.") stays beside the hand.
func _drop_tokens(s: GameState) -> void:
	for p: PlayerState in s.players:
		if p.tokens.is_empty():
			continue
		var kept := PackedStringArray()
		var gone: Array = []
		for cid: String in p.tokens:
			if token_cap(s, p.slot, cid) > kept.count(cid):
				kept.append(cid)
			else:
				gone.append(cid)
		if not gone.is_empty():
			s.event("tokens_gone", {"player": p.slot, "cards": gone})
		p.tokens = kept


## How many of token `cid` the player's cards in play let it keep over the end of the turn, and have at most
## (KEEP_TOKENS {Name} n); 0 when nothing keeps it: then it is gone with the turn and nothing limits it.
func token_cap(s: GameState, slot: int, cid: String) -> int:
	var token: CardDef = catalog.get_card(cid)
	var most: int = 0
	if token == null:
		return 0
	for src: Dictionary in fx.sources(s):
		if JsonUtil.as_int(src["player"]) != slot:
			continue
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				var args: PackedStringArray = a["args"]
				if str(a["verb"]) == "KEEP_TOKENS" and FxRuntime._named(token, args[0]) and fx.cond_ok(s, FxRuntime._ctx_of(src), e):
					most = maxi(most, args[1].to_int())
	return most


## Why `slot` may not play `n` of token `cid` as one play ("" when it may): the token says so itself (SALVO) and that
## many lie beside the hand.
func salvo_error(s: GameState, slot: int, cid: String, n: int) -> String:
	var card: CardDef = catalog.get_card(cid)
	if card == null or not card.token or _effect_with(card, "SALVO") == null:
		return "one card at a time"
	if s.player(slot).tokens.count(cid) < n:
		return "you do not have %d of them" % n
	return ""


static func _ids(list: Array[HeroState]) -> PackedStringArray:
	var out := PackedStringArray()
	for h: HeroState in list:
		out.append(h.id)
	return out


## Takes the top evolution off (card to the graveyard); HP only drops to the new max. A temporary
## evolution is the top one while it lasts.
## `rolled`: it broke because its hero was thrown, not because a card took it off.
func remove_evolution(s: GameState, h: HeroState, rolled: bool = false) -> void:
	if not h.temp_evo.is_empty():
		_drop_temp_evolution(s, h, "removed")
		return
	if h.evolutions.is_empty():
		return
	end_swap(s, h, "evolution")
	var cid: String = h.evolutions[h.evolutions.size() - 1]
	# "If this Evolution is removed, X is KO'd": asked while the Evolution is still on.
	var fatal: bool = not rolled and has_status(s, h, "ko_if_removed")
	h.evolutions.remove_at(h.evolutions.size() - 1)
	to_grave(s, h.owner, cid)
	clamp_hp(s, h)
	s.event("evolution_removed", {"card": cid, "hero": h.id})
	_resize(s, h)
	_drop_unfit_equipment(s, h)
	if fatal:
		ko_hero(s, h, "", cid)


## Whether a piece of equipment on the hero does anything now. In a temporary evolution the hero has that
## form's traits; equipment whose first tag the form does not satisfy stays on the hero but does not work
## until the form is gone (Marko 2026-11-15): no stat bonus, no effect of its own. It still is equipped
## (the limit, and effects that count equipped cards).
func equipment_works(h: HeroState, cid: String) -> bool:
	if h.temp_evo.is_empty() or h.handed.has(cid):
		return true
	var c: CardDef = catalog.get_card(cid)
	if c == null:
		return false
	return JsonUtil.as_bool(FirstTag.play_verdict(catalog, c, catalog.get_card(h.card_id), stat_card(h))["ok"])


## Equipment whose first tag the hero no longer satisfies (an evolution came or went) falls
## into the graveyard (GDD 10, 2026-10-26). Not while a temporary evolution lasts: then it only stops
## working (equipment_works) and is looked at again when the form is gone.
func _drop_unfit_equipment(s: GameState, h: HeroState) -> void:
	if not h.temp_evo.is_empty():
		return
	for cid: String in h.equipment.duplicate():
		var c: CardDef = catalog.get_card(cid)
		if c == null or h.handed.has(cid):
			continue
		var v: Dictionary = FirstTag.play_verdict(catalog, c, catalog.get_card(h.card_id), stat_card(h), gained_tags(s, h))
		if not JsonUtil.as_bool(v["ok"]):
			remove_equipment(s, h, cid)
			s.event("equipment_unfit", {"card": cid, "hero": h.id, "why": str(v["why"])})


## Takes one equipment off (card to the graveyard); HP only drops to the new max.
func remove_equipment(s: GameState, h: HeroState, cid: String) -> void:
	if not h.equipment.has(cid):
		return
	h.equipment.remove_at(h.equipment.find(cid))
	if h.handed.has(cid):
		h.handed.remove_at(h.handed.find(cid))
	to_grave(s, h.owner, cid)
	clamp_hp(s, h)
	s.event("equipment_removed", {"card": cid, "hero": h.id})
	_resize(s, h)


## All current stats, for display.
func stats(s: GameState, h: HeroState) -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["hp", "dmg", "pwr", "rng", "kb"]:
		out[key] = stat(s, h, key)
	return out


func max_hp(s: GameState, h: HeroState) -> int:
	return stat(s, h, "hp")


## Attacker `a` reaches `b`: b's footprint lies within a's range, counted from a's outer hexes.
# =====================================================================================
# Companions (GDD 10, 2026-11-21)
# =====================================================================================

## A companion could rest on `a`: on the map, no wall, hero, core or other companion there.
func companion_spot_free(s: GameState, a: Vector2i) -> bool:
	return s.map().contains(a) and not s.wall_at(a) and s.hero_at(a) == null and s.core_at(a) == null and s.companion_at(a) == null


## Where `h`'s player may put a companion: the free hexes nearest to the hero. Next to it when there is room;
## with none there, the nearest ring that has a free hex (Marko 2026-11-22). The player picks among them.
func companion_spots(s: GameState, h: HeroState) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if h == null or not h.is_on_map():
		return none
	return _nearest_free(s, h.hex, null)


## Where the hero hidden in a companion may come out as it is activated: the free hexes nearest to the companion
## (next to it when there is room, else the nearest ring that has one; Marko 2026-11-22). The player picks.
func shelter_exits(s: GameState, h: HeroState) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	var c: CompanionState = s.shelter_of(h.id) if h != null else null
	if c == null:
		return none
	return _nearest_free(s, c.hex, h)


## The free hexes of the first ring round `center` that has any, from the centre out: free for `hero` to stand
## on (its size counted), or for a companion when `hero` is null. [] only when the map is full.
func _nearest_free(s: GameState, center: Vector2i, hero: HeroState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r: int in range(0, s.settings.map_size * 2 + 1):
		for a: Vector2i in Hex.ring(center, r):
			if (s.is_free(a, hero.big, hero) if hero != null else companion_spot_free(s, a)):
				out.append(a)
		if not out.is_empty():
			return out
	return out


## The hero an Assist's companion is put next to: the one the card was played for, else the player's hero
## that cards go to now (the activated one; in a battle, theirs in it).
func companion_hero(s: GameState, slot: int, hero_id: String) -> HeroState:
	var h: HeroState = s.hero(hero_id)
	if h != null:
		return h
	var ctx: Array[HeroState] = card_context_heroes(s, slot)
	return ctx[0] if not ctx.is_empty() else s.active_hero(slot)


## An Assist whose PLAY effect puts a companion down is not played without a free hex for it (a full map).
func _companion_blocker(s: GameState, slot: int, target: HeroState, card: CardDef) -> String:
	for e: FxEffect in card.effects_when("PLAY"):
		for a: Dictionary in e.actions:
			if str(a["verb"]) == "COMPANION" and companion_spots(s, companion_hero(s, slot, target.id if target != null else "")).is_empty():
				return "no free space on the map"
	return ""


## Puts `slot`'s companion from `card_id` on `a`. A player has one: the one before it leaves with its Assist.
func place_companion(s: GameState, slot: int, card_id: String, a: Vector2i) -> void:
	var old: CompanionState = s.companion_of(slot)
	if old != null:
		remove_companion(s, old, "replaced")
	var c := CompanionState.new()
	c.id = CompanionState.id_for(slot)
	c.owner = slot
	c.card_id = card_id
	c.hex = a
	s.companions.append(c)
	s.event("companion", {"id": c.id, "player": slot, "card": card_id, "hex": Hex.to_json(a)})


## Takes a companion off the table. `why`: assist (its Assist left play) | replaced (a new one came) | fell
## (off the table). A hero inside comes out where it stood, unhurt; a fall is handled by companion_falls first.
## Replaced or fallen, its Assist goes to the graveyard with it.
func remove_companion(s: GameState, c: CompanionState, why: String) -> void:
	if c == null or not s.companions.has(c):
		return
	var inside: HeroState = s.hero(c.inside)
	s.companions.erase(c)
	c.inside = ""
	if inside != null and inside.is_hidden():
		_put_out(s, inside, c.hex, null)
	var p: PlayerState = s.player(c.owner)
	if why != "assist" and p != null and p.assists.has(c.card_id):
		p.assists.remove_at(p.assists.find(c.card_id))
		to_grave(s, p.slot, c.card_id)
	s.event("companion_gone", {"id": c.id, "player": c.owner, "card": c.card_id, "why": why})


## A companion left the table (a ball pushed it over the edge): it is gone with its Assist; a hero inside
## pays as for a ring-out and goes back to its start zone.
func companion_falls(s: GameState, c: CompanionState) -> void:
	var inside: HeroState = s.hero(c.inside)
	c.inside = ""
	s.event("companion_fell", {"id": c.id, "player": c.owner, "hero": inside.id if inside != null else ""})
	remove_companion(s, c, "fell")
	if inside != null and inside.is_hidden():
		ring_out(s, inside, "companion")


## A companion whose Assist is no longer in play leaves; a hero that was knocked out inside is not inside.
func _sync_companions(s: GameState) -> void:
	for c: CompanionState in s.companions.duplicate():
		var p: PlayerState = s.player(c.owner)
		var h: HeroState = s.hero(c.inside)
		if not c.inside.is_empty() and (h == null or not h.is_hidden()):
			c.inside = ""
		if p == null or not p.assists.has(c.card_id):
			remove_companion(s, c, "assist")


## Heroes of `c`'s owner that may hide in it now: on the map, free (not locked in a tie), within `reach`.
func shelter_candidates(s: GameState, c: CompanionState, reach: int) -> Array[HeroState]:
	var out: Array[HeroState] = []
	if c == null or not c.inside.is_empty():
		return out
	for h: HeroState in s.heroes_of(c.owner):
		if not h.is_on_map() or h.tie_turns > 0:
			continue
		if Hex.distance(c.hex, h.hex) - (1 if h.big else 0) <= reach:
			out.append(h)
	return out


## `h` hides in its player's companion: off the table (not a target, in no battle, on no stage, no cards
## for it); if it was the activated hero, its player is down to Pass or an Assist for the turn.
func enter_shelter(s: GameState, h: HeroState, c: CompanionState) -> void:
	var was: StageState = begin_move(s, h)
	h.zone = HeroState.ZONE_SHELTER
	c.inside = h.id
	_lost_active(s, h)
	end_move(s, h, was, -1)
	s.event("sheltered", {"hero": h.id, "companion": c.id})


## A hidden hero comes out as it is activated: on `wanted` (a hex as JSON) when that is one of its exits
## (shelter_exits), else on the first of them. "" or why not.
func leave_shelter(s: GameState, h: HeroState, wanted: Variant) -> String:
	var c: CompanionState = s.shelter_of(h.id)
	if c == null:
		return "hero is not hidden"
	var exits: Array[Vector2i] = shelter_exits(s, h)
	if exits.is_empty():
		return "no free space on the map"
	var at: Vector2i = exits[0]
	if wanted != null:
		at = JsonUtil.as_hex(wanted)
		if not exits.has(at):
			return "not one of the free hexes nearest to the companion"
	c.inside = ""
	_set_out(s, h, at)
	return ""


## Puts a hidden hero back on the map round `from`, the hex its companion stood on: there when it is free (the
## companion is gone), else on the nearest free hex.
func _put_out(s: GameState, h: HeroState, from: Vector2i, _wanted: Variant) -> bool:
	var spots: Array[Vector2i] = _nearest_free(s, from, h)
	if spots.is_empty():
		return false
	_set_out(s, h, spots[0])
	return true


func _set_out(s: GameState, h: HeroState, at: Vector2i) -> void:
	h.zone = HeroState.ZONE_MAP
	h.hex = at
	s.event("left_shelter", {"hero": h.id, "hex": Hex.to_json(h.hex)})
	arrive(s, h)


## The End phase: a companion walks by itself, 1 to `steps` hexes in a direction drawn by lot, until
## something is in the way; a direction with no free first step is skipped. It never leaves the table and
## carries the hero inside along.
func wander_companion(s: GameState, c: CompanionState, steps: int) -> void:
	if c == null or steps <= 0:
		return
	var first: int = s.random_int(6)
	var want: int = 1 + s.random_int(steps)
	for k: int in 6:
		var dir: int = (first + k) % 6
		var at: Vector2i = c.hex
		var done: int = 0
		while done < want:
			var next: Vector2i = Hex.neighbor(at, dir)
			if not companion_spot_free(s, next):
				break
			at = next
			done += 1
		if done > 0:
			var from: Vector2i = c.hex
			c.hex = at
			s.event("companion_moved", {"id": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(at), "why": "wander"})
			return


## One ball's stop that is a companion's (the sim reports it under the companion's id): it rests where it
## stopped, or it is gone when it left the map.
func _apply_companion_result(s: GameState, r: RollResult) -> void:
	var c: CompanionState = s.companion(r.ball_id)
	if c == null:
		return
	if r.ring_out or r.strip_entered >= 0 or r.end_area != BallWorld.Area.MAP:
		companion_falls(s, c)
		return
	if r.end_hex != c.hex:
		var from: Vector2i = c.hex
		c.hex = r.end_hex
		s.event("companion_moved", {"id": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(c.hex), "why": "pushed"})


## A hero that stopped on a companion's hex pushes it onto the nearest free one (a roll worked out without
## the sim, or two stops snapped to the same hex).
func _unstack_companions(s: GameState) -> void:
	for c: CompanionState in s.companions:
		if s.hero_at(c.hex) == null and not s.wall_at(c.hex):
			continue
		for r: int in range(1, 5):
			var moved: bool = false
			for a: Vector2i in Hex.spiral(c.hex, r):
				if companion_spot_free(s, a):
					var from: Vector2i = c.hex
					c.hex = a
					s.event("companion_moved", {"id": c.id, "from": Hex.to_json(from), "hex": Hex.to_json(a), "why": "pushed"})
					moved = true
					break
			if moved:
				break


func in_range(s: GameState, a: HeroState, b: HeroState) -> bool:
	return within(a, b, stat(s, a, "rng"))


## Whether two heroes on the map are at most `far` hexes apart, from edge to edge.
static func within(a: HeroState, b: HeroState, far: int) -> bool:
	if not a.is_on_map() or not b.is_on_map():
		return false
	return Hex.distance(a.hex, b.hex) - (1 if a.big else 0) - (1 if b.big else 0) <= far


## A hex in `a`'s range. A hero in its start zone reaches nothing (GDD 6: it does not act on the
## map until it enters it).
func reaches_hex(s: GameState, a: HeroState, cell: Vector2i) -> bool:
	if not a.is_on_map():
		return false
	var gap: int = Hex.distance(a.hex, cell) - (1 if a.big else 0)
	return gap >= 1 and gap <= stat(s, a, "rng")


## Terrain in force: revealed stages, until the turn after their claim.
func terrain(s: GameState) -> TerrainMap:
	var tm := TerrainMap.new()
	for st: StageState in s.stages:
		if not st.placed or not st.revealed:
			continue
		if st.is_claimed() and s.turn > st.terrain_until_turn:
			continue
		var kind: Terrain.Type = stage_terrain(st)
		# A Mirror whose glass is gone is plain ground.
		if kind == Terrain.Type.NONE or (kind == Terrain.Type.MIRROR and not whole_glass(st)):
			continue
		tm.set_patch(st.center, kind, s.map(), maxi(0, st.wind_dir))
	return tm


## The stage's terrain: the one a card put on it, else its own.
func stage_terrain(st: StageState) -> Terrain.Type:
	if not st.terrain_override.is_empty():
		return Terrain.parse(st.terrain_override)
	var card: CardDef = catalog.get_card(st.card_id)
	return card.terrain if card != null else Terrain.Type.NONE


## The revealed, unclaimed stage this hero stands on; null when none.
func stage_under(s: GameState, h: HeroState) -> StageState:
	if h == null or not h.is_on_map():
		return null
	for st: StageState in s.stages:
		if st.placed and st.revealed and not st.is_claimed() and st.covers(h.hex):
			return st
	return null


## Does the hero carry this status now: one put on it, or one a passive in play gives it ("is immune to Knockback")?
func has_status(s: GameState, h: HeroState, name: String) -> bool:
	return h.has_status(name) or fx.passive_status(s, h, name.to_upper())


## Tags the hero got in the match ("The equipped Hero gains {Mage}", "Your Heroes gain {Brave Hero}"): from passives
## in play and from this turn's effects. They count like tags it carries, for playing cards and for effects.
func gained_tags(s: GameState, h: HeroState) -> PackedStringArray:
	var out: PackedStringArray = fx.passive_tags(s, h)
	out.append_array(h.kept_tags)
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "tag" and str(m.get("hero", "")) == h.id:
			out.append(str(m.get("tag", "")))
	return out


## Does the hero carry the tag now: on the card it plays as, or gained in the match?
func hero_has_tag(s: GameState, h: HeroState, tag: String) -> bool:
	var want: String = FirstTag.norm(tag.trim_prefix("{").trim_suffix("}"))
	var card: CardDef = stat_card(h)
	if card != null and FirstTag.has_trait(card, want):
		return true
	for g: String in gained_tags(s, h):
		if FirstTag.norm(g) == want:
			return true
	return false


## Every tag the hero carries now, as its cards spell them.
func tags_now(s: GameState, h: HeroState) -> PackedStringArray:
	var card: CardDef = stat_card(h)
	var out: PackedStringArray = PackedStringArray(card.traits) if card != null else PackedStringArray()
	out.append_array(gained_tags(s, h))
	return out


## Is this the hero a name or tag speaks of: it is called that, or it has the tag?
func hero_is(s: GameState, h: HeroState, tag: String) -> bool:
	var base: CardDef = catalog.get_card(h.card_id)
	var want: String = FirstTag.norm(tag.trim_prefix("{").trim_suffix("}"))
	return (base != null and FirstTag.aliases_of(base).has(want)) or hero_has_tag(s, h, tag)


## An Assist leaves play for the graveyard (sacrificed by its own text, or used up).
func discard_assist(s: GameState, slot: int, cid: String, why: String) -> bool:
	var p: PlayerState = s.player(slot)
	var at: int = p.assists.find(cid)
	if at < 0:
		return false
	p.assists.remove_at(at)
	to_grave(s, slot, cid)
	s.event("assist_gone", {"card": cid, "player": slot, "why": why})
	return true


## As the End phase starts: the heals that were put off till then ("heals 1 HP at the end of the turn").
func _late_heals(s: GameState) -> void:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "end_heal":
			continue
		var h: HeroState = s.hero(str(m.get("hero", "")))
		if h == null or h.is_ko():
			continue
		if m.has("draw"):
			draw(s, s.player(JsonUtil.as_int(m["player"])), JsonUtil.as_int(m["draw"]))
		var amount: int = max_hp(s, h) - h.hp if JsonUtil.as_bool(m.get("full", false)) else JsonUtil.as_int(m.get("amount", 0))
		if amount <= 0:
			continue
		var had: int = h.hp
		heal(s, h, amount)
		note_heal(s, h, had)


## As the End phase starts: heroes sent back to where the Battle phase found them ("At the end of the turn, return
## your Hero to where they were at the start of the Battle Phase"): from wherever they are now, onto that hex or
## the free hex nearest to it. A hero that is KO stays out.
func _returns(s: GameState) -> void:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "return":
			continue
		var h: HeroState = s.hero(str(m.get("hero", "")))
		var was: Dictionary = JsonUtil.as_dict(s.battle_snapshot.get(str(m.get("hero", "")), {}))
		if h == null or h.is_ko() or h.is_hidden() or str(was.get("zone", "")) != HeroState.ZONE_MAP:
			continue
		var home: Vector2i = JsonUtil.as_hex(was.get("hex", null))
		if h.is_on_map() and h.hex == home:
			continue
		var spots: Array[Vector2i] = _nearest_free(s, home, h)
		if spots.is_empty():
			continue
		var from: StageState = begin_move(s, h)
		h.zone = HeroState.ZONE_MAP
		h.hex = spots[0]
		s.event("moved", {"hero": h.id, "hex": Hex.to_json(h.hex), "by": "return"})
		arrive(s, h)
		end_move(s, h, from, s.team_of(h.owner))


## A face-down stage turns face up (a hero stopped on it, or a card says so).
func reveal_stage(s: GameState, st: StageState, by: HeroState) -> void:
	if st == null or not st.placed or st.revealed:
		return
	st.revealed = true
	# A wind blows in a direction drawn now and kept (GDD 6, 2026-10-26); it goes into the
	# state and the replay with the stage.
	st.wind_dir = s.random_int(6)
	s.event("stage_revealed", {"stage": st.id, "by": by.id if by != null else "", "wind": st.wind_dir})
	if by != null:
		fx.on_reveal(s, st, by)


## The hero goes down whatever HP it has (a card's "KO", the End of a doomed hero), as a hit for all its HP: what
## saves a hero from a KO can save it here too.
func ko_hero(s: GameState, h: HeroState, by: String = "", card: String = "") -> void:
	if h == null or h.is_ko():
		return
	_outright = true
	hero_damage(s, h, maxi(h.hp, 1), true, by, card)
	_outright = false


## As the End phase starts: a hero marked to go down ("Your Hero is KO'd during the End Phase") does.
func _doom(s: GameState) -> void:
	for h: HeroState in s.heroes:
		if h.has_status("doomed") and not h.is_ko():
			s.event("doomed", {"hero": h.id})
			ko_hero(s, h, "doom")


## A hero that held others still ("… or until X is KO'd or ringed out") lets them go as it leaves the map.
func _release_stunned_by(s: GameState, h: HeroState) -> void:
	for o: HeroState in s.heroes:
		if o.stun_by == h.id:
			o.stun_by = ""
			o.statuses.erase("stun")
			s.event("released", {"hero": o.id, "by": h.id})


## A hero that ignores terrain: Ice, Mud, Wind and Fire do nothing to it; a Ramp still does.
func ignores_terrain(s: GameState, h: HeroState) -> bool:
	return has_status(s, h, "ignore_terrain")


## Fire terrain (Marko 2026-11-22): as the End phase starts, each hero standing on it takes 1 DMG.
func _burn(s: GameState) -> void:
	var tm: TerrainMap = terrain(s)
	if not tm.has(Terrain.Type.FIRE):
		return
	for h: HeroState in s.heroes:
		if not h.is_on_map() or tm.at(h.hex) != Terrain.Type.FIRE or ignores_terrain(s, h):
			continue
		s.event("burn", {"hero": h.id})
		hero_damage(s, h, FIRE_DAMAGE, false, "fire")
