extends GutTest
## Bochet's cores (GDD 10a, with MatchSettings.CORES_SPENT and `core_bochet`): one flies onto the table as turn 3, 6,
## 9 ... begins, lies locked for a turn, is carried like any core, used once and gone.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"    # 10 HP, 3 DMG, 2000 PWR, 3 RNG, 2 KB, WT 2
const BRAVO: String = "p0:TA-002"    # 12 HP, 4 DMG, 3000 PWR, 2 RNG, 3 KB, WT 3
const CHARLIE: String = "p0:TA-003"  # 8 HP, 2 DMG, 1000 PWR, 4 RNG, 1 KB, WT 1
const ECHO: String = "p1:TB-001"     # 10 HP, 3 DMG, 2000 PWR, 3 RNG, 2 KB, WT 2
const FOXTROT: String = "p1:TB-002"  # 10 HP, 3 DMG, 2500 PWR, 3 RNG, 2 KB, WT 2

## Test cards on top of the fixtures: a hero of seven hexes.
const CARDS: Array = [
	{"id": "TJ-001", "name": "Titan", "type": "Hero", "color": "Purple", "wt": 4,
		"stats": {"hp": 14, "dmg": 5, "pwr": 4000, "rng": 2, "kb": 4}, "text": ""},
]


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(CARDS)
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)


## A bare 17 x 17 table (no stages) with spent cores, both mulligans kept: turn 1, Start phase.
func _match(seed: int = 3, heroes_a: Array = ["TA-001", "TA-002", "TA-003"]) -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.core_rules = MatchSettings.CORES_SPENT
	settings.core_mines = false
	var decks: Array = [
		{"name": "A", "heroes": heroes_a, "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]
	var s: GameState = engine.start_match(settings, decks, seed)
	assert_eq(engine.apply(s, Move.make(Move.MULLIGAN, 0, {"keep": true})), "")
	assert_eq(engine.apply(s, Move.make(Move.MULLIGAN, 1, {"keep": true})), "")
	s.initiative = 0
	return s


## The turn ends here and the next one begins (its draw, and what Bochet does as it begins).
func _next_turn(s: GameState) -> void:
	s.pending.clear()
	s.phase = GameState.PHASE_END
	engine._continue(s)
	assert_eq(s.phase, GameState.PHASE_START)


func _to_turn(s: GameState, turn: int) -> void:
	while s.turn < turn:
		_next_turn(s)


func _put(s: GameState, id: String, col: int, row: int) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(col, row)
	return h


## Both pick their hero; the match stands in Preroll with player 0 to act.
func _preroll(s: GameState, mine: String, roll: bool, theirs: String = ECHO) -> void:
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": mine, "roll": roll})), "")
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": theirs, "roll": false})), "")
	assert_eq(s.phase, GameState.PHASE_PREROLL)
	assert_eq(s.to_act, 0)


func _pass_round(s: GameState) -> void:
	var phase: String = s.phase
	var battle: int = s.battle_index
	var n: int = 0
	while not s.round_over and s.pending.is_empty() and s.phase == phase and s.battle_index == battle and n < 8:
		assert_eq(engine.apply(s, Move.make(Move.PASS, s.to_act)), "")
		n += 1


## One of Bochet's cores straight into the hero's hands.
func _give(s: GameState, id: String, kind: String) -> CoreState:
	var h: HeroState = s.hero(id)
	var c := CoreState.new()
	s.bochet_made += 1
	c.id = "bochet:%d" % s.bochet_made
	c.kind = kind
	c.owner = -1
	c.face_up = true
	c.place = CoreState.ON_HERO
	c.holder = h.id
	s.cores.append(c)
	h.cores.append(c.id)
	return c


func _bochet_on_table(s: GameState) -> Array[CoreState]:
	return s.cores.filter(func(c: CoreState) -> bool: return c.is_bochet() and c.place == CoreState.ON_FIELD)


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


func _spend(s: GameState, hero: String, c: CoreState, more: Dictionary = {}) -> String:
	var data: Dictionary = {"hero": hero, "core": c.id}
	data.merge(more)
	return engine.apply(s, Move.make(Move.SPEND_CORE, s.hero(hero).owner, data))


# --- when it falls ----------------------------------------------------------------------------

func test_one_falls_as_turn_three_begins_locked_near_the_middle() -> void:
	for seed: int in range(1, 9):
		var s: GameState = _match(seed)
		_next_turn(s)
		assert_eq(s.turn, 2)
		assert_eq(_bochet_on_table(s).size(), 0, "none before turn 3")
		_next_turn(s)
		assert_eq(s.turn, 3)
		var there: Array[CoreState] = _bochet_on_table(s)
		assert_eq(there.size(), 1)
		var c: CoreState = there[0]
		assert_eq(c.id, "bochet:1")
		assert_true(MatchSettings.BOCHET_KINDS.has(c.kind))
		assert_true(c.locked, "in its crystal")
		assert_true(c.face_up)
		assert_true(Hex.distance(c.hex, s.map().center_cell()) <= MatchSettings.BOCHET_SPREAD, "seed %d: around the middle" % seed)
		assert_eq(s.cores.filter(func(o: CoreState) -> bool: return o != c and o.place == CoreState.ON_FIELD and o.hex == c.hex).size(), 0)
		var ev: Array = _events(s, "bochet_core")
		assert_eq(ev.size(), 1)
		assert_eq(str(ev[0]["kind"]), c.kind)
		assert_eq(s.cores.size(), 9, "the eight stay")


func test_none_without_the_switch_or_with_worn_cores() -> void:
	var s: GameState = _match()
	s.settings.core_bochet = false
	_to_turn(s, 6)
	assert_eq(_bochet_on_table(s).size(), 0)
	var worn: GameState = _match()
	worn.settings.core_rules = MatchSettings.CORES_WORN
	_to_turn(worn, 3)
	assert_eq(_bochet_on_table(worn).size(), 0)


func test_locked_for_a_turn_then_whoever_lies_on_it_has_it() -> void:
	var s: GameState = _match()
	_to_turn(s, 3)
	var c: CoreState = _bochet_on_table(s)[0]
	var h: HeroState = s.hero(ALPHA)
	h.zone = HeroState.ZONE_MAP
	h.hex = c.hex
	engine.pick_core(s, h, c)
	assert_eq(h.cores.size(), 0, "nobody takes it out of the crystal")
	engine.land_on_cores(s, h)
	assert_eq(c.hex, h.hex, "and the ball lies over it")
	assert_eq(c.place, CoreState.ON_FIELD)
	_next_turn(s)
	assert_false(c.locked)
	assert_eq(Array(h.cores), [c.id], "the crystal breaks under it: it has the core")
	assert_eq(c.place, CoreState.ON_HERO)
	assert_eq(str(_events(s, "bochet_core_unlocked")[0]["hero"]), ALPHA)


func test_two_balls_on_it_the_nearer_one_has_it() -> void:
	var s: GameState = _match(3, ["TJ-001", "TA-002", "TA-003"])
	_to_turn(s, 3)
	var c: CoreState = _bochet_on_table(s)[0]
	# Echo lies on the core; the Titan's seven hexes cover it from the next hex.
	var echo: HeroState = s.hero(ECHO)
	echo.zone = HeroState.ZONE_MAP
	echo.hex = c.hex
	var titan: HeroState = s.hero("p0:TJ-001")
	titan.zone = HeroState.ZONE_MAP
	titan.hex = c.hex + Hex.DIRECTIONS[0]
	_next_turn(s)
	assert_eq(Array(echo.cores), [c.id])
	assert_eq(titan.cores.size(), 0)


func test_a_ball_with_full_hands_does_not_get_it() -> void:
	var s: GameState = _match()
	_to_turn(s, 3)
	var c: CoreState = _bochet_on_table(s)[0]
	var h: HeroState = s.hero(ALPHA)
	h.zone = HeroState.ZONE_MAP
	h.hex = c.hex
	_give(s, ALPHA, "wave")
	_give(s, ALPHA, "hand")
	_next_turn(s)
	assert_eq(h.cores.size(), 2)
	assert_eq(c.place, CoreState.ON_FIELD)
	assert_eq(Hex.distance(c.hex, h.hex), 1, "out of the crystal it is pushed from under the ball")


func test_bochet_takes_the_old_one_back_and_never_repeats_the_kind() -> void:
	for seed: int in range(1, 13):
		var s: GameState = _match(seed)
		_to_turn(s, 3)
		var first: CoreState = _bochet_on_table(s)[0]
		var last: String = first.kind
		for turn: int in [6, 9, 12, 15]:
			_to_turn(s, turn)
			var there: Array[CoreState] = _bochet_on_table(s)
			assert_eq(there.size(), 1, "seed %d turn %d: at most one on the table" % [seed, turn])
			assert_ne(there[0].kind, last, "seed %d turn %d: not the same twice running" % [seed, turn])
			assert_true(there[0].locked)
			last = there[0].kind
		assert_null(s.core(first.id), "the old one is gone")
		assert_eq(_events(s, "core_gone").filter(func(e: Dictionary) -> bool: return str(e["why"]) == "replaced").size(), 4)


func test_a_carried_one_does_not_hold_the_next_back() -> void:
	var s: GameState = _match()
	_to_turn(s, 5)
	var c: CoreState = _bochet_on_table(s)[0]
	var h: HeroState = _put(s, ALPHA, 2, 12)
	c.hex = h.hex
	engine.pick_core(s, h, c)
	assert_eq(Array(h.cores), [c.id])
	_to_turn(s, 6)
	assert_eq(_bochet_on_table(s).size(), 1)
	assert_eq(Array(h.cores), [c.id], "the one it carries is still its own")
	# It takes one of the two places like any core.
	var lying: Array[CoreState] = s.cores.filter(func(o: CoreState) -> bool: return not o.is_bochet())
	engine.pick_core(s, h, lying[0])
	engine.pick_core(s, h, lying[1])
	assert_eq(h.cores.size(), 2)


# --- the four kinds ---------------------------------------------------------------------------

func test_the_giant_ball_is_for_one_throw() -> void:
	var s: GameState = _match()
	var h: HeroState = _put(s, ALPHA, 8, 12)
	_put(s, ECHO, 8, 2)
	var c: CoreState = _give(s, ALPHA, "giant")
	_preroll(s, ALPHA, true)
	assert_eq(engine.spendable_cores(s, 0), [{"hero": ALPHA, "core": c.id, "kind": "giant"}] as Array[Dictionary])
	assert_eq(_spend(s, ALPHA, c), "")
	assert_eq(engine.weight(h), 4)
	assert_true(h.big, "seven hexes")
	assert_null(s.core(c.id), "used once and gone")
	assert_eq(h.cores.size(), 0)
	assert_eq(_bochet_on_table(s).size(), 0)
	_pass_round(s)
	assert_eq(s.phase, GameState.PHASE_ROLL)
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"dir": [0, -1], "power": 0.6})), "")
	var o: RollOutcome = RollOutcome.from_dict({"thrower": ALPHA, "results": [
		{"ball": ALPHA, "thrown": true, "end_area": 0, "end_hex": Hex.to_json(Hex.offset_to_axial(8, 8))}]})
	assert_eq(engine.apply_roll(s, o), "")
	assert_eq(engine.weight(h), 2, "its own size again as it stops")
	assert_false(h.big)
	assert_eq(_events(s, "giant_over").size(), 1)


func test_the_giant_ball_only_before_a_throw() -> void:
	var s: GameState = _match()
	_put(s, ALPHA, 8, 12)
	_put(s, ECHO, 8, 2)
	var c: CoreState = _give(s, ALPHA, "giant")
	_preroll(s, ALPHA, false)
	assert_string_contains(_spend(s, ALPHA, c), "before your hero's throw")
	_pass_round(s)
	assert_eq(s.phase, GameState.PHASE_POSTROLL)
	assert_string_contains(_spend(s, ALPHA, c), "before your hero's throw")
	assert_eq(engine.spendable_cores(s, 0).size(), 0)


func test_another_throw_is_spent_when_the_ball_has_stopped() -> void:
	var s: GameState = _match()
	var h: HeroState = _put(s, ALPHA, 8, 12)
	_put(s, ECHO, 8, 2)
	var c: CoreState = _give(s, ALPHA, "again")
	_preroll(s, ALPHA, true)
	assert_string_contains(_spend(s, ALPHA, c), "when the balls have stopped")
	_pass_round(s)
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"dir": [0, -1], "power": 0.6})), "")
	var stop: Vector2i = Hex.offset_to_axial(8, 8)
	assert_eq(engine.apply_roll(s, RollOutcome.from_dict({"thrower": ALPHA, "results": [
		{"ball": ALPHA, "thrown": true, "end_area": 0, "end_hex": Hex.to_json(stop)}]})), "")
	assert_eq(s.pending.size(), 1, "only the hero that rolled gets the offer")
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_ROLL_OFFER)
	assert_eq(JsonUtil.as_array(s.pending[0]["cores"]), [c.id])
	assert_string_contains(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": "core:1"})), "not on offer")
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": c.id})), "")
	assert_null(s.core(c.id))
	assert_eq(h.cores.size(), 0)
	assert_eq(s.phase, GameState.PHASE_ROLL)
	assert_false(s.rolled, "it is thrown again")
	assert_eq(_events(s, "roll_again").size(), 1)
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"dir": [0, -1], "power": 0.3})), "")
	assert_eq(Array(s.pending_rolls), [ALPHA])


func test_the_shockwave_throws_every_ball_near_it_three_hexes_its_own_too() -> void:
	var s: GameState = _match()
	var h: HeroState = _put(s, ALPHA, 8, 8)
	var friend: HeroState = _put(s, BRAVO, 8, 8)
	friend.hex = h.hex + Hex.DIRECTIONS[3] * 2
	var foe: HeroState = _put(s, ECHO, 8, 8)
	foe.hex = h.hex + Hex.DIRECTIONS[0]
	var far: HeroState = _put(s, FOXTROT, 8, 8)
	far.hex = h.hex + Hex.DIRECTIONS[1] * 3
	var far_was: Vector2i = far.hex
	for c: CoreState in s.cores:
		c.hex = Hex.offset_to_axial(0, 0) if c.id == "core:1" else c.hex
	var c: CoreState = _give(s, ALPHA, "wave")
	_preroll(s, ALPHA, false, FOXTROT)
	assert_eq(_spend(s, ALPHA, c), "")
	assert_eq(foe.hex, h.hex + Hex.DIRECTIONS[0] * 4, "one hex away, thrown three more")
	assert_eq(friend.hex, h.hex + Hex.DIRECTIONS[3] * 5, "its own side flies too")
	assert_eq(far.hex, far_was, "three hexes away is out of it")
	assert_null(s.core(c.id))
	assert_eq(JsonUtil.as_array(_events(s, "bochet_wave")[0]["hit"]).size(), 2)
	assert_eq(s.to_act, 1)


func _companion(s: GameState, slot: int, at: Vector2i, card: String = "") -> CompanionState:
	var c := CompanionState.new()
	c.id = CompanionState.id_for(slot)
	c.owner = slot
	c.card_id = card
	c.hex = at
	s.companions.append(c)
	return c


func test_the_shockwave_throws_companions_of_both_sides_whatever_card_they_come_from() -> void:
	# Marko 2026-12-25: companions fly too, also those of cards still to come.
	var s: GameState = _match()
	var h: HeroState = _put(s, ALPHA, 8, 8)
	for c: CoreState in s.cores:
		c.hex = Hex.offset_to_axial(0, 0) if c.id == "core:1" else c.hex
	var mine: CompanionState = _companion(s, 0, h.hex + Hex.DIRECTIONS[3], "one card")
	var theirs: CompanionState = _companion(s, 1, h.hex + Hex.DIRECTIONS[0] * 2, "another card")
	var nobody: Array[HeroState] = []
	engine._throw_from(s, h.hex, nobody, MatchSettings.WAVE_REACH, MatchSettings.WAVE_PUSH)
	assert_eq(mine.hex, h.hex + Hex.DIRECTIONS[3] * 4)
	assert_eq(theirs.hex, h.hex + Hex.DIRECTIONS[0] * 5)
	theirs.hex = h.hex + Hex.DIRECTIONS[1] * 3
	engine._throw_from(s, h.hex, nobody, MatchSettings.WAVE_REACH, MatchSettings.WAVE_PUSH)
	assert_eq(theirs.hex, h.hex + Hex.DIRECTIONS[1] * 3, "three hexes away is out of it")
	# In the game the table moves them: they wait for the sim like a hero.
	s.settings.knockback = "physics"
	theirs.hex = h.hex + Hex.DIRECTIONS[0]
	engine._shockwave(s, h)
	assert_eq(s.pending_knockbacks.size(), 1)
	assert_eq(str(s.pending_knockbacks[0]["companion"]), theirs.id)
	assert_eq(JsonUtil.as_int(s.pending_knockbacks[0]["steps"]), MatchSettings.WAVE_PUSH)


func test_the_shockwave_and_the_hand_are_not_for_a_battle() -> void:
	var s: GameState = _match()
	_put(s, ALPHA, 6, 8)
	_put(s, FOXTROT, 8, 8)
	var wave: CoreState = _give(s, ALPHA, "wave")
	var hand: CoreState = _give(s, ALPHA, "hand")
	_preroll(s, ALPHA, false, FOXTROT)
	_pass_round(s)
	_pass_round(s)
	assert_eq(s.phase, GameState.PHASE_BATTLE)
	assert_string_contains(_spend(s, ALPHA, wave), "not in a battle")
	assert_string_contains(_spend(s, ALPHA, hand, {"target": FOXTROT, "hex": [0, 8]}), "not in a battle")
	assert_eq(engine.spendable_cores(s, 0).size(), 0)


func test_bochets_hand_moves_any_ball_up_to_three_hexes() -> void:
	var s: GameState = _match()
	var h: HeroState = _put(s, ALPHA, 8, 12)
	var foe: HeroState = _put(s, ECHO, 8, 4)
	var c: CoreState = _give(s, ALPHA, "hand")
	_preroll(s, ALPHA, false)
	assert_string_contains(_spend(s, ALPHA, c), "pick a ball")
	var options: Dictionary = engine.hand_options(s, h)
	assert_true(options.has(ALPHA) and options.has(ECHO), "any ball on the map, its own too")
	assert_false(options.has(BRAVO), "not one in its start zone")
	var from: Vector2i = foe.hex
	assert_string_contains(_spend(s, ALPHA, c, {"target": ECHO, "hex": Hex.to_json(from + Hex.DIRECTIONS[1] * 4)}), "up to 3 away")
	assert_string_contains(_spend(s, ALPHA, c, {"target": ECHO, "hex": Hex.to_json(from)}), "up to 3 away")
	var to: Vector2i = from + Hex.DIRECTIONS[1] * 3
	# A core lies where the ball is put down: it takes it, as after any move.
	var lying: CoreState = s.cores[0]
	lying.hex = to
	assert_eq(_spend(s, ALPHA, c, {"target": ECHO, "hex": Hex.to_json(to)}), "")
	assert_eq(foe.hex, to)
	assert_eq(Array(foe.cores), [lying.id])
	assert_null(s.core(c.id))
	var ev: Dictionary = _events(s, "bochet_hand")[0]
	assert_eq(str(ev["target"]), ECHO)
	assert_eq(s.to_act, 1)


func test_the_hand_puts_no_ball_onto_another() -> void:
	var s: GameState = _match()
	var h: HeroState = _put(s, ALPHA, 8, 12)
	var foe: HeroState = _put(s, ECHO, 8, 12)
	foe.hex = h.hex + Hex.DIRECTIONS[0] * 2
	var c: CoreState = _give(s, ALPHA, "hand")
	_preroll(s, ALPHA, false)
	assert_string_contains(_spend(s, ALPHA, c, {"target": ECHO, "hex": Hex.to_json(h.hex)}), "up to 3 away")
	assert_eq(_spend(s, ALPHA, c, {"target": ALPHA, "hex": Hex.to_json(h.hex + Hex.DIRECTIONS[3] * 3)}), "", "its own ball too")


# --- losing one -------------------------------------------------------------------------------

func test_a_lost_one_is_gone_for_good() -> void:
	for how: String in ["ring_out", "ko", "ability"]:
		var s: GameState = _match()
		var h: HeroState = _put(s, ALPHA, 8, 10)
		var c: CoreState = _give(s, ALPHA, "wave")
		match how:
			"ring_out":
				engine.ring_out(s, h, "edge", 1)
			"ko":
				h.hp = 0
				engine.knock_out(s, h)
			"ability":
				engine.deactivate_core(s, h, c.id)
		assert_eq(h.cores.size(), 0, how)
		assert_null(s.core(c.id), "%s: it does not come back onto the table" % how)
		assert_eq(s.player(0).inventory.size(), 0, how)
		assert_eq(_events(s, "core_gone").size(), 1, how)


func test_the_winner_may_knock_it_off_and_it_does_not_fly() -> void:
	var s: GameState = _match()
	_put(s, ALPHA, 6, 8)
	_put(s, FOXTROT, 8, 8)
	var c: CoreState = _give(s, ALPHA, "hand")
	_preroll(s, ALPHA, false, FOXTROT)
	_pass_round(s)
	_pass_round(s)
	_pass_round(s)
	assert_eq(JsonUtil.as_int(s.battles[0]["winner_team"]), 1)
	assert_null(s.core(c.id))
	assert_eq(s.hero(ALPHA).cores.size(), 0)
	assert_eq(JsonUtil.as_int(_events(s, "core_knocked_off")[0]["steps"]), 0)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DAMAGE)


func test_a_bochet_core_keeps_its_crystal_through_a_save() -> void:
	var s: GameState = _match()
	_to_turn(s, 3)
	var c: CoreState = _bochet_on_table(s)[0]
	var back: GameState = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_true(back.core(c.id).locked)
	assert_eq(back.core(c.id).kind, c.kind)
	assert_eq(back.bochet_made, 1)
	assert_eq(back.bochet_last, c.kind)


func test_every_core_on_the_map_says_what_it_is() -> void:
	for kind: String in MatchSettings.CORE_GIVES.keys() + MatchSettings.BOCHET_KINDS as Array[String]:
		var c := CoreState.new()
		c.kind = kind
		var words: PackedStringArray = CoreLooks.words(c)
		assert_eq(words.size(), 3, kind)
		assert_false(words[1].is_empty() or words[2].begins_with("\n"), kind)
	for special: String in [CoreState.LADYBUG, CoreState.ARROW] + CoreState.MEALS as Array[String]:
		var c := CoreState.new()
		c.kind = "pwr"
		c.special = special
		var words: PackedStringArray = CoreLooks.words(c)
		assert_eq(words.size(), 3, special)
		assert_false(words[1].is_empty() or words[2].begins_with("\n") or words[2].begins_with("."), special)
