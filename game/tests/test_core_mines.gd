extends GutTest
## Mines under the cores (GDD 10a, with MatchSettings.CORES_SPENT and `core_mines`): two hidden mines a player,
## planted before turn 1 and again the turn after one went off; they go off for whoever takes the core.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"    # 10 HP
const BRAVO: String = "p0:TA-002"    # 12 HP
const CHARLIE: String = "p0:TA-003"  # 8 HP
const ECHO: String = "p1:TB-001"     # 10 HP
const FOXTROT: String = "p1:TB-002"  # 10 HP


## Test cards on top of the fixtures: the two things cards do to a core on the table.
const CARDS: Array = [
	{"id": "TM-001", "name": "Keen Eye", "type": "Action", "color": "Red", "cost": 0, "traits": ["General"],
		"text": "Postroll Phase: Reveal a Core."},
	{"id": "TM-002", "name": "Long Arm", "type": "Action", "color": "Red", "cost": 0, "traits": ["General"],
		"text": "Postroll Phase: Activate a Core."},
]


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(CARDS)
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)


func _decks() -> Array:
	return [
		{"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]


func _settings(manual: bool) -> MatchSettings:
	var settings := MatchSettings.new()
	settings.manual_setup = manual
	settings.core_rules = MatchSettings.CORES_SPENT
	settings.core_bochet = false
	settings.first_initiative = 0
	return settings


## A bare table with the cores laid and nobody's mines planted yet: the setup_mines phase, player 0 first.
func _setup() -> GameState:
	var s: GameState = engine.start_match(_settings(true), _decks(), 3)
	assert_eq(s.phase, GameState.PHASE_SETUP_MINES)
	return s


## Turn 1, Start phase, with no mines on the table: each test plants the ones it needs (_mine).
func _match() -> GameState:
	var s: GameState = engine.start_match(_settings(false), _decks(), 3)
	s.mines.clear()
	assert_eq(engine.apply(s, Move.make(Move.MULLIGAN, 0, {"keep": true})), "")
	assert_eq(engine.apply(s, Move.make(Move.MULLIGAN, 1, {"keep": true})), "")
	return s


func _mine(s: GameState, slot: int, c: CoreState, kind: String) -> Dictionary:
	assert_eq(engine.plant_mine_error(s, slot, c.id, kind), "")
	engine._plant_mine(s, slot, c.id, kind)
	return s.mines[-1]


func _plant(s: GameState, slot: int, core: String, kind: String) -> String:
	return engine.apply(s, Move.make(Move.PLANT_MINE, slot, {"core": core, "kind": kind}))


func _put(s: GameState, id: String, at: Vector2i) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = at
	return h


## A core moved to a quiet hex in the middle of the bare table, with nothing near it.
func _core(s: GameState, n: int = 0) -> CoreState:
	var c: CoreState = s.cores[n]
	c.hex = Hex.offset_to_axial(8, 8)
	for other: CoreState in s.cores:
		if other != c and Hex.distance(other.hex, c.hex) <= 5:
			other.hex = Hex.offset_to_axial(1 + s.cores.find(other), 0)
	return c


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


func _next_turn(s: GameState) -> void:
	s.pending.clear()
	s.phase = GameState.PHASE_END
	engine._continue(s)


# --- planting ---------------------------------------------------------------------------------

func test_the_first_mines_are_planted_in_turn_before_the_hands_are_dealt() -> void:
	var s: GameState = _setup()
	assert_eq(s.player(0).hand.size(), 0, "no hands yet")
	assert_eq(Array(MatchClock.waiting_on(engine, s)), [0])
	assert_string_contains(_plant(s, 1, "core:1", "spikes"), "not your turn to plant")
	assert_string_contains(_plant(s, 0, "core:1", "banana"), "no such mine")
	assert_string_contains(_plant(s, 0, "core:99", "spikes"), "one of the eight cores")
	assert_eq(_plant(s, 0, "core:1", "bomb"), "")
	assert_eq(Array(MatchClock.waiting_on(engine, s)), [1], "one by one, in turn")
	assert_eq(_plant(s, 1, "core:1", "bomb"), "", "both may mine the same core")
	assert_string_contains(_plant(s, 0, "core:1", "glue"), "your other mine lies under that core")
	assert_string_contains(_plant(s, 0, "core:2", "bomb"), "your mines must differ")
	assert_string_contains(_plant(s, 0, "core:2", "blast"), "one large mine at a time")
	assert_eq(_plant(s, 0, "core:2", "glue"), "")
	assert_eq(s.phase, GameState.PHASE_SETUP_MINES)
	assert_eq(_plant(s, 1, "core:5", "gulp"), "")
	assert_eq(s.phase, GameState.PHASE_MULLIGAN, "all four lie: the hands are dealt")
	assert_eq(s.player(0).hand.size(), s.settings.start_hand)
	assert_eq(s.mines.size(), 4)
	assert_eq(engine.mines_of(s, 0).map(func(m: Dictionary) -> String: return str(m["kind"])), ["bomb", "glue"])
	assert_eq(engine.mines_under(s, "core:1").size(), 2)
	assert_eq(engine.mine_choices(s, 0).size(), 0)


func test_the_log_never_says_where_or_what() -> void:
	var s: GameState = _setup()
	assert_eq(_plant(s, 0, "core:3", "spring"), "")
	var ev: Dictionary = _events(s, "mine_planted")[0]
	assert_eq(JsonUtil.as_int(ev["player"]), 0)
	assert_false(ev.has("core"))
	assert_false(ev.has("kind"))
	assert_false(JSON.stringify(s.log).contains("spring"))


func test_without_a_manual_setup_the_game_plants_them() -> void:
	for seed: int in range(1, 9):
		var s: GameState = engine.start_match(_settings(false), _decks(), seed)
		assert_eq(s.phase, GameState.PHASE_MULLIGAN)
		for slot: int in 2:
			var mine: Array[Dictionary] = engine.mines_of(s, slot)
			assert_eq(mine.size(), 2, "seed %d" % seed)
			assert_ne(str(mine[0]["kind"]), str(mine[1]["kind"]), "they differ")
			assert_ne(str(mine[0]["core"]), str(mine[1]["core"]), "under two cores")
			assert_false(MatchSettings.BIG_MINES.has(str(mine[0]["kind"])) and MatchSettings.BIG_MINES.has(str(mine[1]["kind"])), "one large at most")


func test_no_mines_without_the_switch() -> void:
	var settings: MatchSettings = _settings(true)
	settings.core_mines = false
	var s: GameState = engine.start_match(settings, _decks(), 3)
	assert_eq(s.phase, GameState.PHASE_MULLIGAN)
	assert_eq(s.mines.size(), 0)
	assert_string_contains(engine.plant_mine_error(s, 0, "core:1", "glue"), "no mines in this match")


func test_out_of_time_plants_a_random_legal_mine() -> void:
	var s: GameState = _setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for _i: int in 4:
		var waiting: PackedInt32Array = MatchClock.waiting_on(engine, s)
		assert_eq(waiting.size(), 1)
		var m: Move = MatchClock.timeout_move(engine, s, waiting[0], rng)
		assert_not_null(m)
		assert_eq(m.type, Move.PLANT_MINE)
		assert_eq(engine.apply(s, m), "")
	assert_eq(s.phase, GameState.PHASE_MULLIGAN)
	assert_eq(s.mines.size(), 4)


# --- what the other seat is told ------------------------------------------------------------------

func test_a_seat_sees_its_own_mines_and_only_that_the_others_lie() -> void:
	var s: GameState = _match()
	_mine(s, 0, s.cores[0], "glue")
	_mine(s, 1, s.cores[1], "bomb")
	var mine: Dictionary = NetProtocol.redact(s.to_dict(), 0, catalog)
	var seen: Array = JsonUtil.as_array(mine["mines"])
	assert_eq(seen.size(), 2)
	assert_eq(str(JsonUtil.as_dict(seen[0])["kind"]), "glue")
	assert_eq(str(JsonUtil.as_dict(seen[0])["core"]), s.cores[0].id)
	assert_false(JsonUtil.as_dict(seen[1]).has("kind"), "the other player's: no kind")
	assert_false(JsonUtil.as_dict(seen[1]).has("core"), "and no core")
	assert_eq(JsonUtil.as_int(JsonUtil.as_dict(seen[1])["owner"]), 1)
	var watcher: Array = JsonUtil.as_array(NetProtocol.redact(s.to_dict(), -1, catalog)["mines"])
	for m: Variant in watcher:
		assert_false(JsonUtil.as_dict(m).has("kind"), "a spectator sees none")
	assert_false(JSON.stringify(NetProtocol.redact(s.to_dict(), 0, catalog)).contains("bomb"), "nowhere in the state it gets")
	# Shown (a card looked under the core): now everyone knows.
	engine.reveal_mines(s, s.cores[1])
	var after: Array = JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["mines"])
	assert_eq(str(JsonUtil.as_dict(after[1])["kind"]), "bomb")
	assert_eq(JsonUtil.as_array(_events(s, "core_revealed")[0]["mines"]).size(), 1)


func test_mines_survive_a_save() -> void:
	var s: GameState = _match()
	_mine(s, 0, s.cores[0], "glue")
	s.mines_owed.append(1)
	var back: GameState = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_eq(back.mines.size(), 1)
	assert_eq(engine.mines_of(back, 0).size(), 1)
	assert_eq(str(back.mines[0]["kind"]), "glue")
	assert_eq(Array(back.mines_owed), [1])
	assert_eq(back.mines_made, s.mines_made)


# --- going off --------------------------------------------------------------------------------

func test_spikes_hurt_whoever_takes_the_core_its_owner_too() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 0, c, "spikes")
	var h: HeroState = _put(s, ALPHA, c.hex)
	engine.land_on_cores(s, h)
	assert_eq(h.hp, 8, "its own mine, and still 2 DMG")
	assert_eq(Array(h.cores), [c.id], "whoever sets it off still has the core")
	assert_eq(s.mines.size(), 0)
	assert_eq(Array(s.mines_owed), [0])
	var ev: Dictionary = _events(s, "mines_set_off")[0]
	assert_eq(str(ev["hero"]), ALPHA)
	assert_eq(str(JsonUtil.as_dict(JsonUtil.as_array(ev["mines"])[0])["kind"]), "spikes")


func test_the_owner_plants_a_new_one_as_the_next_turn_begins() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "spikes")
	_mine(s, 1, s.cores[3], "glue")
	engine.land_on_cores(s, _put(s, ALPHA, c.hex))
	assert_eq(s.pending.size(), 0, "not this turn")
	_next_turn(s)
	assert_eq(s.turn, 2)
	assert_eq(s.pending.size(), 1)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_PLANT_MINE)
	assert_eq(JsonUtil.as_int(s.pending[0]["player"]), 1)
	assert_eq(s.mines_owed.size(), 0)
	# The other player's hero pick does not wait for it.
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": ALPHA, "roll": false})), "")
	assert_string_contains(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": ECHO, "roll": true})), "plant your new mine")
	assert_string_contains(_plant(s, 1, s.cores[5].id, "glue"), "your mines must differ")
	assert_string_contains(_plant(s, 1, s.cores[3].id, "bomb"), "your other mine lies under that core")
	assert_string_contains(_plant(s, 1, c.id, "bomb"), "one of the eight cores on the table", "the core a hero carries cannot be mined")
	assert_eq(_plant(s, 1, s.cores[5].id, "bomb"), "", "any kind it likes, chosen anew")
	assert_eq(s.pending.size(), 0)
	assert_eq(engine.mines_of(s, 1).size(), 2)
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": ECHO, "roll": true})), "")


func test_out_of_time_on_the_new_mine_plants_a_random_one() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "spikes")
	engine.land_on_cores(s, _put(s, ALPHA, c.hex))
	_next_turn(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var m: Move = MatchClock.timeout_move(engine, s, 1, rng)
	assert_eq(m.type, Move.PLANT_MINE)
	assert_eq(engine.apply(s, m), "")
	assert_eq(engine.mines_of(s, 1).size(), 1)


func test_gulp_the_core_vanishes_and_nobody_has_it() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "gulp")
	var h: HeroState = _put(s, ALPHA, c.hex)
	var was: Vector2i = c.hex
	engine.land_on_cores(s, h)
	assert_eq(h.cores.size(), 0)
	assert_eq(h.hp, 10)
	assert_eq(c.place, CoreState.ON_FIELD)
	assert_ne(c.hex, was, "it comes up somewhere else")
	assert_false(engine.touches_a_ball(s, c.hex))
	assert_eq(str(_events(s, "core_scattered")[-1]["why"]), "gulp")
	assert_eq(engine.mines_under(s, c.id).size(), 0, "and it is a clean core there")


func test_a_bomb_hurts_every_ball_within_two_hexes_of_the_core() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "bomb")
	var taker: HeroState = _put(s, ALPHA, c.hex)
	var friend: HeroState = _put(s, BRAVO, c.hex + Hex.DIRECTIONS[0] * 2)
	var owner: HeroState = _put(s, ECHO, c.hex + Hex.DIRECTIONS[3])
	var far: HeroState = _put(s, FOXTROT, c.hex + Hex.DIRECTIONS[1] * 3)
	engine.land_on_cores(s, taker)
	assert_eq(taker.hp, 8)
	assert_eq(friend.hp, 10)
	assert_eq(owner.hp, 8, "the owner's hero too")
	assert_eq(far.hp, 10, "three hexes off is out of it")
	assert_eq(Array(taker.cores), [c.id])
	assert_eq(JsonUtil.as_array(_events(s, "mine_blast")[0]["hit"]).size(), 3)


func test_a_blast_throws_every_ball_near_the_core_three_hexes() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	var at: Vector2i = c.hex
	_mine(s, 1, c, "blast")
	var taker: HeroState = _put(s, ALPHA, at)
	var near: HeroState = _put(s, ECHO, at + Hex.DIRECTIONS[0] * 2)
	var far: HeroState = _put(s, FOXTROT, at + Hex.DIRECTIONS[3] * 6)
	engine.land_on_cores(s, taker)
	assert_eq(near.hex, at + Hex.DIRECTIONS[0] * 5, "the far one flies first and leaves room")
	assert_eq(Hex.distance(taker.hex, at), 3, "the one on the core flies too, some way")
	assert_eq(far.hex, at + Hex.DIRECTIONS[3] * 6, "six hexes off is out of it")
	assert_eq(taker.hp, 10, "a blast does no damage")
	assert_eq(Array(taker.cores), [c.id])


func test_glue_and_a_spring_are_for_the_table_and_the_spring_is_stronger() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 0, c, "glue")
	assert_eq(engine.core_touch_effect(s, c.id, ALPHA), "stop")
	_mine(s, 1, c, "spring")
	assert_eq(engine.core_touch_effect(s, c.id, ALPHA), "bounce")
	assert_eq(engine.core_touch_effect(s, s.cores[4].id, ALPHA), "")
	var h: HeroState = _put(s, ALPHA, c.hex)
	engine.land_on_cores(s, h)
	assert_eq(Array(h.cores), [c.id])
	assert_eq(h.hp, 10)
	var ev: Dictionary = _events(s, "mines_set_off")[0]
	assert_eq(str(ev["touch"]), "bounce")
	assert_eq(JsonUtil.as_array(ev["mines"]).size(), 2, "both went off")
	assert_eq(Array(s.mines_owed), [0, 1], "and both plant again")


func test_full_hands_set_nothing_off_and_the_mine_goes_with_the_pushed_core() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	var mine: Dictionary = _mine(s, 1, c, "spikes")
	var h: HeroState = _put(s, ALPHA, c.hex)
	h.cores = PackedStringArray([s.cores[6].id, s.cores[7].id])
	s.cores[6].place = CoreState.ON_HERO
	s.cores[7].place = CoreState.ON_HERO
	assert_eq(engine.core_touch_effect(s, c.id, ALPHA), "")
	engine.land_on_cores(s, h)
	assert_eq(h.hp, 10)
	assert_eq(s.mines.size(), 1)
	assert_eq(Hex.distance(c.hex, h.hex), 1, "pushed from under the ball")
	assert_eq(str(mine["core"]), c.id, "the mine is under it still")
	assert_eq(engine.mines_under(s, c.id).size(), 1)


func test_taken_from_afar_damage_and_gulp_work_the_rest_is_round_the_core() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 0, c, "glue")
	_mine(s, 1, c, "bomb")
	var far: HeroState = _put(s, ALPHA, c.hex + Hex.DIRECTIONS[0] * 4)
	var beside: HeroState = _put(s, ECHO, c.hex + Hex.DIRECTIONS[3])
	engine.pick_core(s, far, c, false)
	assert_eq(Array(far.cores), [c.id])
	assert_eq(far.hp, 10, "the bomb goes off round the core, not round the hero")
	assert_eq(beside.hp, 8)
	assert_eq(str(_events(s, "mines_set_off")[0]["touch"]), "", "nothing to stop: no ball rolled there")
	var d: CoreState = s.cores[3]
	_mine(s, 1, d, "spikes")
	engine.pick_core(s, far, d, false)
	assert_eq(far.hp, 8, "spikes reach it")


## Alpha activated on `at` and Echo far off, player 0 to act in Postroll with `card` in hand.
func _postroll(s: GameState, at: Vector2i, card: String) -> void:
	s.active = {0: ALPHA, 1: ECHO}
	s.choices = {0: false, 1: false}
	_put(s, ALPHA, at)
	_put(s, ECHO, Hex.offset_to_axial(8, 1))
	s.phase = GameState.PHASE_POSTROLL
	s.round_over = false
	s.passed = PackedInt32Array()
	s.to_act = 0
	s.player(0).hand = PackedStringArray([card])


func test_a_card_that_reveals_a_core_shows_the_mines_under_it() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "gulp")
	_postroll(s, c.hex + Hex.DIRECTIONS[0] * 5, "TM-001")
	assert_eq(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TM-001", "hero": ALPHA})), "")
	assert_eq(s.pending.size(), 1, "every core lies open: it picks the one to look under")
	assert_eq(JsonUtil.as_array(s.pending[0]["options"]).size(), 8)
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 0, {"value": c.id})), "")
	assert_true(JsonUtil.as_bool(s.mines[0]["shown"]))
	assert_eq(str(JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["mines"])[0])["kind"]), "gulp")
	assert_eq(s.mines.size(), 1, "looking sets nothing off")


func test_a_card_that_activates_a_core_takes_it_from_afar() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "spikes")
	_mine(s, 0, c, "glue")
	_postroll(s, c.hex + Hex.DIRECTIONS[0] * 5, "TM-002")
	assert_eq(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TM-002", "hero": ALPHA})), "")
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 0, {"value": c.id})), "")
	var h: HeroState = s.hero(ALPHA)
	assert_eq(Array(h.cores), [c.id])
	assert_eq(h.hp, 8, "the spikes reach it")
	assert_eq(str(_events(s, "mines_set_off")[0]["touch"]), "", "the glue has no ball to stop")
	assert_eq(s.mines.size(), 0)


func test_a_roll_sets_them_off_when_every_ball_lies() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	var at: Vector2i = c.hex
	_mine(s, 1, c, "bomb")
	_put(s, ALPHA, at + Hex.DIRECTIONS[1] * 5)
	_put(s, ECHO, at + Hex.DIRECTIONS[4] * 6)
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": ALPHA, "roll": true})), "")
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": ECHO, "roll": true})), "")
	assert_eq(engine.apply(s, Move.make(Move.PASS, 0)), "")
	assert_eq(engine.apply(s, Move.make(Move.PASS, 1)), "")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"dir": [0, -1], "power": 1.0})), "")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [0, 1], "power": 1.0})), "")
	# Alpha rolls over the core and on, five hexes past it; Echo, applied after it, stops beside where the core lay.
	var o: RollOutcome = RollOutcome.from_dict({"thrower": ALPHA, "results": [
		{"ball": ALPHA, "thrown": true, "end_area": 0, "end_hex": Hex.to_json(at + Hex.DIRECTIONS[4] * 5), "cores_picked": [c.id]},
		{"ball": ECHO, "thrown": true, "end_area": 0, "end_hex": Hex.to_json(at + Hex.DIRECTIONS[0])}]})
	assert_eq(engine.apply_roll(s, o), "")
	assert_eq(Array(s.hero(ALPHA).cores), [c.id])
	assert_eq(s.hero(ALPHA).hp, 8, "the ball that touched it, wherever it stopped")
	assert_eq(s.hero(ECHO).hp, 8, "and the ball that lies near the core when all have stopped")
	assert_eq(engine._fired.size(), 0)
	assert_eq(engine._mine_hold, 0)


func test_a_mine_owed_with_nowhere_to_go_waits() -> void:
	var s: GameState = _match()
	var c: CoreState = _core(s)
	_mine(s, 1, c, "spikes")
	engine.land_on_cores(s, _put(s, ALPHA, c.hex))
	for other: CoreState in s.cores:
		other.place = CoreState.ON_HERO
	_next_turn(s)
	assert_eq(s.pending.size(), 0)
	assert_eq(Array(s.mines_owed), [1])
	for other: CoreState in s.cores:
		if other != c:
			other.place = CoreState.ON_FIELD
	_next_turn(s)
	assert_eq(s.pending.size(), 1)
	assert_eq(JsonUtil.as_int(s.pending[0]["player"]), 1)
