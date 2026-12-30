extends GutTest
## Spent cores (GDD 10a, MatchSettings.CORES_SPENT): the game's own eight cores, carried two a hero and spent once
## each in place of a card. The worn cores (core cards) stay the rule of `MatchSettings.new()` and are tested
## elsewhere; here every match sets `core_rules`.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"    # 10 HP, 3 DMG, 2000 PWR, 3 RNG, 2 KB, WT 2
const BRAVO: String = "p0:TA-002"    # 12 HP, 4 DMG, 3000 PWR, 2 RNG, 3 KB, WT 3
const CHARLIE: String = "p0:TA-003"  # 8 HP, 2 DMG, 1000 PWR, 4 RNG, 1 KB, WT 1
const ECHO: String = "p1:TB-001"     # 10 HP, 3 DMG, 2000 PWR, 3 RNG, 2 KB, WT 2
const FOXTROT: String = "p1:TB-002"  # 10 HP, 3 DMG, 2500 PWR, 3 RNG, 2 KB, WT 2
const GOLF: String = "p1:TB-003"     # 9 HP, 2 DMG, 1500 PWR, 2 RNG, 1 KB, WT 1


func before_all() -> void:
	catalog = CardCatalog.from_json_text(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))
	engine = RulesEngine.new(catalog)


func _settings(map: int = 17) -> MatchSettings:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.core_rules = MatchSettings.CORES_SPENT
	# The mines have their own tests (test_core_mines.gd).
	settings.core_mines = false
	settings.map_size = map
	return settings


## The fixture decks, with their three stages each or with none (a bare table). The core cards they name stay out.
func _decks(stages: bool = true) -> Array:
	var cores: Array = ["CR0-001", "CR0-002", "CR0-003", "CR0-004", "CR0-005", "CR0-006"]
	return [
		{"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 40},
			"stages": ["TS-001", "TS-002", "TS-003"] if stages else [], "cores": cores},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40},
			"stages": ["TS-004", "TS-005", "TS-006"] if stages else [], "cores": cores},
	]


## A started match with spent cores: both mulligans kept, turn 1, Start phase.
func _match(seed: int = 3, map: int = 17, stages: bool = true) -> GameState:
	var decks: Array = _decks(stages)
	var s: GameState = engine.start_match(_settings(map), decks, seed)
	assert_eq(engine.apply(s, Move.make(Move.MULLIGAN, 0, {"keep": true})), "")
	assert_eq(engine.apply(s, Move.make(Move.MULLIGAN, 1, {"keep": true})), "")
	return s


## Alpha activated in the middle and Echo far away, player 0 to act in Postroll: the card round of a quiet turn.
func _postroll(seed: int = 3) -> GameState:
	var s: GameState = _match(seed, 17, false)
	s.active = {0: ALPHA, 1: ECHO}
	s.choices = {0: false, 1: false}
	_put(s, ALPHA, 8, 10)
	_put(s, ECHO, 8, 2)
	s.phase = GameState.PHASE_POSTROLL
	s.round_over = false
	s.passed = PackedInt32Array()
	s.to_act = 0
	return s


## Alpha and Foxtrot in range of each other, both Stay, passed up to the card round of their battle.
func _battle(seed: int = 3) -> GameState:
	var s: GameState = _match(seed, 17, false)
	s.initiative = 0
	_put(s, ALPHA, 6, 8)
	_put(s, FOXTROT, 8, 8)
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": ALPHA, "roll": false})), "")
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": FOXTROT, "roll": false})), "")
	_pass_round(s)
	_pass_round(s)
	assert_eq(s.phase, GameState.PHASE_BATTLE)
	assert_eq(s.battles.size(), 1)
	return s


func _pass_round(s: GameState) -> void:
	var phase: String = s.phase
	var battle: int = s.battle_index
	var n: int = 0
	while not s.round_over and s.pending.is_empty() and s.phase == phase and s.battle_index == battle and n < 8:
		assert_eq(engine.apply(s, Move.make(Move.PASS, s.to_act)), "")
		n += 1


func _put(s: GameState, id: String, col: int, row: int) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(col, row)
	return h


## Puts a core of `kind` from the table into the hero's hands, as if it had rolled over it.
func _give(s: GameState, id: String, kind: String) -> CoreState:
	var h: HeroState = s.hero(id)
	for c: CoreState in s.cores:
		if c.kind == kind and c.place == CoreState.ON_FIELD:
			c.place = CoreState.ON_HERO
			c.holder = h.id
			h.cores.append(c.id)
			return c
	fail_test("no %s core left on the table" % kind)
	return null


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


# --- settings and state ---------------------------------------------------------------------

func test_the_worn_cores_stay_the_rule_until_asked() -> void:
	assert_eq(MatchSettings.new().core_rules, MatchSettings.CORES_WORN)
	assert_eq(MatchSettings.standard().core_rules, MatchSettings.CORES_SPENT, "the rule since 2026-12-27")
	assert_eq(MatchSettings.from_dict({}).core_rules, MatchSettings.CORES_WORN, "a save or replay from before keeps its own")
	assert_eq(MatchSettings.standard().mode_of(), "standard")
	assert_eq(MatchSettings.new().core_cap(), 3)
	var spent: MatchSettings = MatchSettings.from_dict(_settings().to_dict())
	assert_true(spent.spent_cores())
	assert_eq(spent.core_cap(), 2)
	# Settings saved before the rule existed are the worn cores.
	var old: Dictionary = MatchSettings.new().to_dict()
	old.erase("core_rules")
	old.erase("core_carry")
	assert_false(MatchSettings.from_dict(old).spent_cores())


func test_a_core_keeps_its_kind_through_a_save() -> void:
	var s: GameState = _battle()
	_give(s, ALPHA, "kb")
	s.cores[0].fell_from = ECHO
	var back: GameState = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_true(back.cores_laid)
	assert_eq(back.cores.size(), 8)
	assert_eq(back.core(s.cores[0].id).fell_from, ECHO)
	for c: CoreState in s.cores:
		assert_eq(back.core(c.id).kind, c.kind)
		assert_eq(back.core(c.id).place, c.place)


# --- the layout -----------------------------------------------------------------------------

func test_the_game_lays_eight_cores_mirrored_across_the_middle_row() -> void:
	for map: int in [15, 17, 23, 27]:
		for seed: int in range(1, 13):
			var s: GameState = engine.start_match(_settings(map), _decks(), seed)
			var tag: String = "map %d seed %d" % [map, seed]
			assert_eq(s.phase, GameState.PHASE_MULLIGAN, tag)
			assert_eq(s.cores.size(), 8, tag)
			# The eight fit at the map's own gaps (the small maps have smaller ones); where the stages crowd one side,
			# half of them on each side takes a hex off the stages' gap.
			var relaxed: Array = _events(s, "setup_gap_relaxed").filter(func(e: Dictionary) -> bool: return e.has("cores"))
			var gap: int = s.settings.effective_core_gap()
			var stage_gap: int = 1 if map <= 17 else 2
			if not relaxed.is_empty():
				assert_eq(JsonUtil.as_int(relaxed[0]["gap"]), gap, "%s: the cores' own gap stays" % tag)
				assert_eq(JsonUtil.as_int(relaxed[0]["stage_gap"]), stage_gap - 1, "%s: one hex off the stages' gap" % tag)
				stage_gap -= 1
			var free_rows: int = {15: 2, 17: 3}.get(map, 4)
			var kinds: Dictionary = {}
			var mid: int = (map - 1) / 2
			for c: CoreState in s.cores:
				kinds[c.kind] = JsonUtil.as_int(kinds.get(c.kind, 0)) + 1
				var row: int = s.row_of(c.hex)
				assert_eq(c.place, CoreState.ON_FIELD, tag)
				assert_true(c.face_up, "%s: every core lies open" % tag)
				assert_eq(c.card_id, "", "%s: no card behind it" % tag)
				assert_eq(c.owner, -1, "%s: nobody's" % tag)
				assert_true(row >= free_rows and row < map - free_rows,
					"%s: %s lies in row %d, inside the rows kept empty" % [tag, c.id, row])
				assert_ne(row, mid, "%s: none on the middle row" % tag)
				assert_null(s.stage_at(c.hex), "%s: none on a stage" % tag)
				for st: StageState in s.stages:
					assert_true(Hex.distance(c.hex, st.center) > stage_gap + 1,
						"%s: %s keeps %d empty hexes from %s" % [tag, c.id, stage_gap, st.id])
				var twin: CoreState = s.core_at(engine.mirror_hex(s, c.hex))
				assert_not_null(twin, "%s: %s has its image across the middle row" % [tag, c.id])
				if twin != null:
					assert_eq(twin.kind, c.kind, "%s: the image is the same kind" % tag)
				for other: CoreState in s.cores:
					if other != c:
						assert_true(Hex.distance(c.hex, other.hex) > maxi(gap, 0),
							"%s: %s and %s keep the core gap %d" % [tag, c.id, other.id, gap])
			for kind: String in MatchSettings.CORE_KINDS:
				assert_eq(JsonUtil.as_int(kinds.get(kind, 0)), 2, "%s: two %s cores" % [tag, kind])
			for side: int in [-1, 1]:
				var there: int = s.cores.filter(func(c: CoreState) -> bool: return engine.side_of(s, c.hex) == side).size()
				assert_true(there == 4 or (there == 2 and _in_middle(s) > 0), "%s: %d of them on side %d" % [tag, there, side])
			assert_true(_in_middle(s) <= 4, "%s: few in the middle column" % tag)


func _in_middle(s: GameState) -> int:
	return s.cores.filter(func(c: CoreState) -> bool: return engine.side_of(s, c.hex) == 0).size()


func test_no_kind_of_core_keeps_to_one_side() -> void:
	var left: Dictionary = {}
	for seed: int in range(1, 25):
		var s: GameState = engine.start_match(_settings(23), _decks(), seed)
		for c: CoreState in s.cores:
			if engine.side_of(s, c.hex) < 0:
				left[c.kind] = JsonUtil.as_int(left.get(c.kind, 0)) + 1
	for kind: String in MatchSettings.CORE_KINDS:
		var n: int = JsonUtil.as_int(left.get(kind, 0))
		assert_true(n > 0 and n < 48, "%s lies left in %d of 48" % [kind, n])


func test_the_core_cards_of_the_decks_stay_out() -> void:
	var s: GameState = _match()
	for c: CoreState in s.cores:
		assert_true(c.id.begins_with("core:") and not c.id.contains("p"), "%s is the game's own" % c.id)
		assert_ne(c.kind, "")
	assert_eq(engine.apply(s, Move.make(Move.PLACE_CORE, 0, {"core": "core:1", "hex": [4, 8]})).is_empty(), false,
		"nobody places a core")


func test_no_cores_with_none_to_carry() -> void:
	var settings: MatchSettings = _settings()
	settings.core_carry = 0
	var s: GameState = engine.start_match(settings, _decks(), 1)
	assert_eq(s.cores.size(), 0)
	assert_eq(s.phase, GameState.PHASE_MULLIGAN)


# --- carrying -------------------------------------------------------------------------------

func test_a_hero_carries_two_and_pushes_the_third() -> void:
	var s: GameState = _postroll()
	var h: HeroState = s.hero(ALPHA)
	var three: Array[CoreState] = [s.cores[0], s.cores[2], s.cores[4]]
	engine.pick_core(s, h, three[0])
	engine.pick_core(s, h, three[1])
	assert_eq(Array(h.cores), [three[0].id, three[1].id])
	assert_eq(three[0].place, CoreState.ON_HERO)
	assert_eq(three[0].holder, ALPHA)
	assert_eq(_events(s, "core_activated").size(), 2)
	# Worn cores would give their bonus now; a carried core gives nothing until it is spent.
	assert_eq(engine.stat(s, h, "pwr"), 2000)
	assert_eq(engine.stat(s, h, "dmg"), 3)
	engine.pick_core(s, h, three[2])
	assert_eq(h.cores.size(), 2, "the third stays on the table")
	assert_eq(three[2].place, CoreState.ON_FIELD)
	assert_eq(s.player(0).inventory.size(), 0, "and never goes to an inventory")
	# The ball stops on it: the core is pushed to a hex beside the ball.
	three[2].hex = h.hex
	engine.land_on_cores(s, h)
	assert_eq(three[2].place, CoreState.ON_FIELD)
	assert_eq(Hex.distance(three[2].hex, h.hex), 1)
	assert_eq(_events(s, "core_pushed").size(), 1)


func test_a_roll_over_a_core_with_full_hands_leaves_it() -> void:
	var s: GameState = _postroll()
	var h: HeroState = s.hero(ALPHA)
	_give(s, ALPHA, "pwr")
	_give(s, ALPHA, "dmg")
	var lying: CoreState = null
	for c: CoreState in s.cores:
		if c.place == CoreState.ON_FIELD:
			lying = c
			break
	var r := RollResult.new()
	r.ball_id = ALPHA
	r.thrown = true
	r.end_area = BallWorld.Area.MAP
	r.end_hex = lying.hex
	r.cores_picked = PackedStringArray([lying.id])
	engine._apply_result(s, h, r)
	assert_eq(h.hex, r.end_hex)
	assert_eq(h.cores.size(), 2)
	assert_eq(lying.place, CoreState.ON_FIELD)
	assert_eq(Hex.distance(lying.hex, h.hex), 1, "pushed from under the ball")


# --- spending -------------------------------------------------------------------------------

func test_an_energy_core_gives_two_even_over_the_most() -> void:
	var s: GameState = _postroll()
	var c: CoreState = _give(s, ALPHA, "en")
	s.player(0).energy = s.settings.max_energy
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": c.id})), "")
	assert_eq(s.player(0).energy, s.settings.max_energy + 2)
	assert_eq(s.hero(ALPHA).cores.size(), 0)
	assert_eq(s.to_act, 1, "spending a core is the player's action: the other one acts next")
	assert_eq(c.place, CoreState.ON_FIELD, "the core flies back onto the table")
	assert_false(engine.touches_a_ball(s, c.hex))
	var spent: Array = _events(s, "core_spent")
	assert_eq(spent.size(), 1)
	assert_eq(str(spent[0]["kind"]), "en")
	assert_eq(JsonUtil.as_int(spent[0]["amount"]), 2)


func test_a_stat_core_lasts_the_phase() -> void:
	var s: GameState = _postroll()
	var c: CoreState = _give(s, ALPHA, "dmg")
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": c.id})), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 6)
	_pass_round(s)
	assert_ne(s.phase, GameState.PHASE_POSTROLL)
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 3, "gone with the phase, like a card without a duration")


func test_who_may_spend_and_when() -> void:
	var s: GameState = _postroll()
	var mine: CoreState = _give(s, ALPHA, "pwr")
	var benched: CoreState = _give(s, BRAVO, "kb")
	var theirs: CoreState = _give(s, ECHO, "pwr")
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 1, {"hero": ECHO, "core": theirs.id})), "not your turn")
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ECHO, "core": theirs.id})), "does not carry")
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": benched.id})), "does not carry")
	_put(s, BRAVO, 4, 10)
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": BRAVO, "core": benched.id})), "only the hero your cards go to")
	assert_eq(engine.spendable_cores(s, 0), [{"hero": ALPHA, "core": mine.id, "kind": "pwr"}] as Array[Dictionary])
	assert_eq(engine.spendable_cores(s, 1).size(), 0, "not its turn to act")
	# Its activated hero rung out this turn: Pass or an Assist is all that is left.
	s.only_pass.append(0)
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": mine.id})), RulesEngine.PASS_ONLY_WHY)
	s.only_pass.clear()
	s.settings.core_rules = MatchSettings.CORES_WORN
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": mine.id})), "not spent in this match")


func test_one_core_a_side_in_a_battle_and_it_can_turn_it() -> void:
	var s: GameState = _battle()
	var pwr: CoreState = _give(s, ALPHA, "pwr")
	var dmg: CoreState = _give(s, ALPHA, "dmg")
	var their: CoreState = _give(s, FOXTROT, "kb")
	assert_eq(s.to_act, 0)
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": pwr.id})), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 5000)
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 1, {"hero": FOXTROT, "core": their.id})), "", "one each")
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": dmg.id})), "has spent a core in this battle")
	assert_eq(engine.spendable_cores(s, 0).size(), 0)
	_pass_round(s)
	# 5000 against 2500: Alpha wins a battle it would have lost, and knocks Foxtrot back 2 + 0 (its own KB).
	assert_eq(JsonUtil.as_int(s.battles[0]["winner_team"]), 0)
	assert_eq(s.pending.size(), 1)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DAMAGE)
	assert_eq(JsonUtil.as_int(s.pending[0]["amount"]), 3)
	assert_eq(JsonUtil.as_int(s.pending[0]["player"]), 1)
	# Alpha still carries its DMG core: the loser's side has none left, so none falls.
	assert_eq(Array(s.hero(ALPHA).cores), [dmg.id])
	assert_eq(_events(s, "core_knocked_off").size(), 0)


func test_a_core_spent_in_a_tie_is_spent() -> void:
	var s: GameState = _battle()
	var kb: CoreState = _give(s, ALPHA, "kb")
	# 2000 + 500 against 2500: a tie.
	s.hero(ALPHA).add_bonus(s.hero(ALPHA).turn_bonus, "pwr", 500)
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": kb.id})), "")
	_pass_round(s)
	assert_eq(_events(s, "battle_locked").size(), 1, "the battle tied")
	assert_eq(s.hero(ALPHA).cores.size(), 0)
	assert_eq(kb.place, CoreState.ON_FIELD)
	assert_eq(engine.stat(s, s.hero(ALPHA), "kb"), 2, "and the bonus is gone with the phase")


func test_a_flung_core_never_touches_a_ball() -> void:
	var s: GameState = _postroll()
	_put(s, BRAVO, 5, 5)
	_put(s, CHARLIE, 12, 12)
	_put(s, FOXTROT, 3, 13)
	var c: CoreState = _give(s, ALPHA, "en")
	s.hero(ALPHA).cores = PackedStringArray()
	for i: int in 120:
		engine.fling_core(s, c, "spent")
		assert_eq(c.place, CoreState.ON_FIELD)
		assert_false(engine.touches_a_ball(s, c.hex), "fling %d landed beside a ball" % i)
		assert_null(s.stage_at(c.hex))
		for other: CoreState in s.cores:
			assert_true(other == c or other.place != CoreState.ON_FIELD or other.hex != c.hex, "never onto another core")


# --- the lost battle ------------------------------------------------------------------------

func test_the_winner_picks_the_core_that_falls_before_the_hits() -> void:
	var s: GameState = _battle()
	var a: CoreState = _give(s, ALPHA, "pwr")
	var b: CoreState = _give(s, ALPHA, "en")
	_pass_round(s)
	# 2000 against 2500: Foxtrot wins and reaches Alpha.
	assert_eq(JsonUtil.as_int(s.battles[0]["winner_team"]), 1)
	assert_eq(s.pending.size(), 2)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DROP_CORE, "the core is picked before the hit")
	assert_eq(JsonUtil.as_int(s.pending[0]["player"]), 1)
	assert_eq(JsonUtil.as_array(s.pending[0]["options"]), [a.id, b.id])
	assert_eq(str(s.pending[1]["type"]), RulesEngine.DECISION_DAMAGE)
	assert_string_contains(engine.apply(s, Move.make(Move.DAMAGE_TO, 0, {"target": ALPHA})), "waiting for player 1")
	assert_string_contains(engine.apply(s, Move.make(Move.CHOOSE, 1, {"value": "core:99"})), "pick one of the cores")
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 1, {"value": b.id})), "")
	assert_eq(Array(s.hero(ALPHA).cores), [a.id], "one core a battle")
	assert_ne(b.place, CoreState.UNPLACED)
	assert_eq(_events(s, "core_knocked_off").size(), 1)
	assert_eq(str(s.battles[0]["core_dropped"]), b.id)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DAMAGE)
	assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, 0, {"target": ALPHA})), "")
	assert_eq(s.hero(ALPHA).hp, 7)
	assert_eq(s.turn, 2)
	assert_eq(b.fell_from, "", "the battle is over: the core is anyone's")


func test_a_single_core_falls_without_a_question() -> void:
	var s: GameState = _battle()
	var a: CoreState = _give(s, ALPHA, "kb")
	_pass_round(s)
	assert_eq(s.pending.size(), 1)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DAMAGE)
	assert_eq(s.hero(ALPHA).cores.size(), 0)
	assert_eq(_events(s, "core_knocked_off").size(), 1)
	assert_true(a.place == CoreState.ON_FIELD or a.holder == FOXTROT)


func test_only_a_core_off_a_hero_the_winner_can_hit() -> void:
	# Foxtrot beats Alpha beside it; Charlie, in the battle from afar, is out of its reach: its core is not on offer.
	var s: GameState = _battle()
	var near: CoreState = _give(s, ALPHA, "kb")
	var far: CoreState = _give(s, CHARLIE, "pwr")
	var winners: Array[HeroState] = [s.hero(FOXTROT)]
	var losers: Array[HeroState] = [s.hero(ALPHA), _put(s, CHARLIE, 15, 15)]
	assert_false(engine.in_range(s, winners[0], losers[1]))
	var told: Dictionary = {}
	engine._offer_core_drop(s, 0, winners, losers, told)
	assert_eq(JsonUtil.as_array(told["cores"]), [{"core": near.id, "kind": "kb", "hero": ALPHA}])
	assert_eq(s.pending.size(), 0, "one core left to pick: no question")
	assert_eq(Array(s.hero(ALPHA).cores), [])
	assert_eq(Array(s.hero(CHARLIE).cores), [far.id])
	assert_eq(str(_events(s, "core_knocked_off")[0]["core"]), near.id)


func test_no_reach_no_core() -> void:
	# Charlie (range 4) starts the battle against Golf (range 2) three hexes away: Golf wins on Power, reaches
	# nobody, hits nobody, and no core falls.
	var s: GameState = _match(3, 17, false)
	s.initiative = 0
	_put(s, CHARLIE, 5, 8)
	_put(s, GOLF, 8, 8)
	_give(s, CHARLIE, "pwr")
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": CHARLIE, "roll": false})), "")
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": GOLF, "roll": false})), "")
	_pass_round(s)
	_pass_round(s)
	assert_eq(s.battles.size(), 1)
	_pass_round(s)
	assert_eq(_events(s, "out_of_reach").size(), 1)
	assert_eq(_events(s, "core_knocked_off").size(), 0)
	assert_eq(s.hero(CHARLIE).cores.size(), 1)


func test_the_battle_event_says_how_it_ended() -> void:
	# The band of a battle is told by its event: who won, the DMG that lands, what may fall and who picks.
	var s: GameState = _battle()
	var a: CoreState = _give(s, ALPHA, "kb")
	var b: CoreState = _give(s, ALPHA, "pwr")
	s.hero(FOXTROT).turn_bonus["pwr"] = 9000
	_pass_round(s)
	var e: Dictionary = _events(s, "battle")[0]
	assert_eq([e["winner"], e["by"], e["far"]], [1, 1, false])
	assert_eq(JsonUtil.as_array(e["hits"]), [engine.stat(s, s.hero(FOXTROT), "dmg")])
	assert_eq(JsonUtil.as_array(e["cores"]).map(func(c: Dictionary) -> String: return c["core"]), [a.id, b.id])
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DROP_CORE, "two to pick from: the winner is asked")


func test_the_stronger_side_that_gives_up_did_not_win() -> void:
	var s: GameState = _battle()
	s.hero(ALPHA).turn_bonus["pwr"] = 9000
	s.hero(ALPHA).statuses["flee"] = 1
	_pass_round(s)
	var e: Dictionary = _events(s, "battle")[0]
	assert_eq(JsonUtil.as_int(e["winner"]), 1, "more Power, but it gave the battle up")
	assert_eq([JsonUtil.as_array(e["hits"]), e["far"]], [[], false], "nobody left to hit is not out of reach")
	var t: GameState = _battle()
	t.hero(ALPHA).statuses["flee"] = 1
	t.hero(FOXTROT).statuses["flee"] = 1
	_pass_round(t)
	assert_eq(JsonUtil.as_int(_events(t, "battle")[0]["winner"]), -2, "nobody wins")


func test_a_ko_says_which_cores_fell_out() -> void:
	var s: GameState = _battle()
	_give(s, ALPHA, "kb")
	_give(s, ALPHA, "pwr")
	engine.hero_damage(s, s.hero(ALPHA), 99, true)
	assert_eq(Array(JsonUtil.as_strings(_events(s, "ko")[0]["cores"])), ["kb", "pwr"])
	engine.hero_damage(s, s.hero(FOXTROT), 99, true)
	assert_false(JsonUtil.as_dict(_events(s, "ko")[1]).has("cores"), "nothing held, nothing said")


func test_a_tie_says_so_in_the_event() -> void:
	var s: GameState = _battle()
	var diff: int = engine.stat(s, s.hero(ALPHA), "pwr") - engine.stat(s, s.hero(FOXTROT), "pwr")
	s.hero(FOXTROT if diff > 0 else ALPHA).turn_bonus["pwr"] = absi(diff)
	_pass_round(s)
	assert_eq(JsonUtil.as_int(_events(s, "battle")[0]["winner"]), -1)
	assert_eq(_events(s, "battle_locked").size(), 1)


func test_where_a_knocked_off_core_goes() -> void:
	# Many flights from the same table, each checked against the rule by walking the path the event names.
	var seen: Dictionary = {}
	for seed: int in range(1, 60):
		var s: GameState = _battle()
		s.rng_state = seed * 7919
		var loser: HeroState = s.hero(ALPHA)
		# A friend with full hands, a friend with room and a wall stand in the way; the winner stands two hexes off.
		var w := WallState.new()
		w.id = "wall:1"
		w.hexes = [Hex.neighbor(Hex.neighbor(loser.hex, 1), 1)]
		s.walls.append(w)
		var full: HeroState = _put(s, BRAVO, 6, 6)
		full.hex = loser.hex + Hex.DIRECTIONS[4] * 2
		assert_null(s.hero_at(full.hex, full), "that hex is free")
		var open: HeroState = _put(s, CHARLIE, 4, 8)
		_give(s, BRAVO, "pwr")
		_give(s, BRAVO, "dmg")
		var c: CoreState = _give(s, ALPHA, "kb")
		var from: Vector2i = loser.hex
		engine._knock_core_off(s, 0, c.id, 1)
		var ev: Dictionary = _events(s, "core_knocked_off")[0]
		var dir: int = JsonUtil.as_int(ev["dir"])
		var steps: int = JsonUtil.as_int(ev["steps"])
		assert_true(dir >= 0 and dir < 6)
		assert_true(steps >= 2 and steps <= 4, "2 to 4 hexes, got %d" % steps)
		assert_eq(loser.cores.size(), 0)
		var at: Vector2i = from
		var outcome: String = "lands"
		var taker: HeroState = null
		var bounced: String = ""
		var walked: int = 0
		for _i: int in steps:
			var next: Vector2i = Hex.neighbor(at, dir)
			if s.wall_at(next) or s.hero_at(next, loser) == full:
				bounced = "off a wall" if s.wall_at(next) else "off a full hero"
				dir = (dir + 3) % 6
				next = Hex.neighbor(at, dir)
			at = next
			walked += 1
			if not s.map().contains(at):
				outcome = "edge"
				break
			taker = s.hero_at(at, loser)
			if taker != null:
				outcome = "caught"
				break
		if not bounced.is_empty():
			seen[bounced] = true
		var path: Array = JsonUtil.as_array(ev["path"])
		assert_eq(path.size(), walked + 1, "seed %d: the path names every hex" % seed)
		assert_eq(JsonUtil.as_array(path[-1]), Array(Hex.to_json(at)), "seed %d: and ends where the flight does" % seed)
		seen[outcome] = true
		var tag: String = "seed %d dir %d steps %d: %s" % [seed, dir, steps, outcome]
		match outcome:
			"caught":
				assert_eq(c.place, CoreState.ON_HERO, tag)
				assert_eq(c.holder, taker.id, tag)
				assert_true(taker.cores.has(c.id), tag)
			"edge":
				assert_eq(c.place, CoreState.ON_FIELD, tag)
				assert_eq(str(_events(s, "core_scattered")[-1]["why"]), "edge", tag)
			"lands":
				assert_eq(c.fell_from, ALPHA, tag)
				assert_eq(c.place, CoreState.ON_FIELD, tag)
				# Thrown back right under the hero it fell from, it lies on the nearest free hex.
				assert_true(c.hex == at if at != from else Hex.distance(c.hex, at) >= 1, tag)
		assert_eq(full.cores.size(), 2, tag)
		assert_true(open.cores.size() <= 1, tag)
	assert_true(seen.has("lands"), "some flights land on an empty hex")
	assert_true(seen.has("caught"), "some hit a hero with room")
	assert_true(seen.has("off a wall"), "some bounce off the wall")
	assert_true(seen.has("off a full hero"), "some bounce off the hero with full hands")


func test_a_core_that_would_land_on_a_stage_lies_beside_it() -> void:
	var found: bool = false
	for seed: int in range(1, 200):
		var s: GameState = _match(4, 17, true)
		s.rng_state = seed * 104729
		var loser: HeroState = _put(s, ALPHA, 8, 8)
		var c: CoreState = _give(s, ALPHA, "kb")
		engine._knock_core_off(s, -1, c.id, 1)
		var ev: Dictionary = _events(s, "core_knocked_off")[0]
		var target: Vector2i = loser.hex + Hex.DIRECTIONS[JsonUtil.as_int(ev["dir"])] * JsonUtil.as_int(ev["steps"])
		assert_null(s.stage_at(c.hex), "never on a stage")
		if s.map().contains(target) and s.stage_at(target) != null and c.place == CoreState.ON_FIELD:
			found = true
			for a: Vector2i in Hex.ring(target, Hex.distance(c.hex, target) - 1):
				assert_false(engine._core_spot_error(s, c, a, -1).is_empty() and Hex.distance(a, target) < Hex.distance(c.hex, target),
					"a nearer free hex was passed over")
	assert_true(found, "some flight ended over a stage")


func test_the_hero_it_fell_from_cannot_take_it_back_in_that_battle() -> void:
	var s: GameState = _battle()
	var c: CoreState = _give(s, ALPHA, "pwr")
	var h: HeroState = s.hero(ALPHA)
	_pass_round(s)
	assert_eq(c.fell_from, ALPHA)
	if c.place == CoreState.ON_FIELD:
		engine.pick_core(s, h, c)
		assert_eq(h.cores.size(), 0, "not while this battle's knockbacks fly")
		assert_eq(c.place, CoreState.ON_FIELD)
	assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, 0, {"target": ALPHA})), "")
	assert_eq(c.fell_from, "")
	if c.place == CoreState.ON_FIELD:
		engine.pick_core(s, h, c)
		assert_eq(Array(h.cores), [c.id], "next turn it is a core like any other")


func test_out_of_time_on_the_pick_takes_a_random_core() -> void:
	var s: GameState = _battle()
	var a: CoreState = _give(s, ALPHA, "pwr")
	var b: CoreState = _give(s, ALPHA, "en")
	_pass_round(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	assert_eq(Array(MatchClock.waiting_on(engine, s)), [1])
	var m: Move = MatchClock.timeout_move(engine, s, 1, rng)
	assert_not_null(m)
	assert_eq(m.type, Move.CHOOSE)
	assert_true([a.id, b.id].has(str(m.data["value"])))
	assert_eq(engine.apply(s, m), "")
	assert_eq(s.hero(ALPHA).cores.size(), 1)


# --- ring-out, KO, abilities -----------------------------------------------------------------

func test_a_ring_out_and_a_ko_throw_the_cores_over_the_table() -> void:
	for how: String in ["ring_out", "ko"]:
		var s: GameState = _postroll()
		var h: HeroState = s.hero(ALPHA)
		var a: CoreState = _give(s, ALPHA, "pwr")
		var b: CoreState = _give(s, ALPHA, "en")
		if how == "ring_out":
			engine.ring_out(s, h, "edge", 1)
		else:
			h.hp = 0
			engine.knock_out(s, h)
		assert_eq(h.cores.size(), 0, how)
		for c: CoreState in [a, b]:
			assert_eq(c.place, CoreState.ON_FIELD, how)
			assert_false(engine.touches_a_ball(s, c.hex), how)
		assert_eq(s.player(0).inventory.size() + s.player(1).inventory.size(), 0, "%s: nobody puts them back by hand" % how)
		var whys: Array = _events(s, "core_scattered").map(func(e: Dictionary) -> String: return str(e.get("why", "")))
		assert_eq(whys, [how, how])


func test_a_core_an_ability_takes_off_goes_back_by_hand_in_its_heros_range() -> void:
	var s: GameState = _postroll()
	var h: HeroState = s.hero(ALPHA)
	var c: CoreState = _give(s, ALPHA, "pwr")
	engine.deactivate_core(s, h, c.id)
	engine._queue_core_returns(s)
	assert_eq(s.pending.size(), 1)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_RETURN_CORE)
	assert_eq(JsonUtil.as_int(s.pending[0]["player"]), 0)
	var far: Vector2i = h.hex
	var near: Vector2i = h.hex
	for dir: Vector2i in Hex.DIRECTIONS:
		if s.core_at(h.hex + dir * 6) == null and s.core_at(h.hex + dir * 2) == null:
			far = h.hex + dir * 6
			near = h.hex + dir * 2
	assert_string_contains(engine.apply(s, Move.make(Move.RETURN_CORE, 0, {"core": c.id, "hex": Hex.to_json(far)})), "within the range")
	assert_eq(engine.apply(s, Move.make(Move.RETURN_CORE, 0, {"core": c.id, "hex": Hex.to_json(near)})), "")
	assert_eq(c.hex, near)
	assert_eq(c.place, CoreState.ON_FIELD)
	# With its hero off the map there is no range: the game throws it.
	var d: CoreState = _give(s, ALPHA, "dmg")
	engine.deactivate_core(s, h, d.id)
	h.zone = HeroState.ZONE_STRIP
	engine._queue_core_returns(s)
	assert_eq(s.pending.size(), 0)
	assert_eq(d.place, CoreState.ON_FIELD)
	assert_eq(s.player(0).inventory.size(), 0)


func test_ring_outs_waiting_together_are_paid_initiative_first() -> void:
	var s: GameState = _postroll()
	s.initiative = 1
	s.player(0).hand = PackedStringArray(["TX-010"])
	s.player(1).hand = PackedStringArray(["TX-010"])
	engine.ring_out(s, s.hero(ALPHA), "edge", 1)
	engine.ring_out(s, s.hero(ECHO), "edge", 0)
	assert_eq(s.pending.size(), 2)
	assert_eq(JsonUtil.as_int(s.pending[0]["player"]), 1, "the player with the initiative pays first")
	assert_eq(JsonUtil.as_int(s.pending[1]["player"]), 0)
