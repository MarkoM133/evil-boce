extends GutTest
## Mechanics that came with the Team Bucciarati set (GDD 10, "JO1: pravila i presude", 2026-11-30): special cores
## (Ladybug, Arrow) and swap bodies. Each is tested on the rules alone, with the fixture heroes.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"    # 10 HP, 3 DMG, 2000 PWR, 3 RNG, 2 KB, WT 2
const BRAVO: String = "p0:TA-002"    # 12 HP, 4 DMG, 3000 PWR, 2 RNG, 3 KB, WT 3
const CHARLIE: String = "p0:TA-003"  # 8 HP, 2 DMG, 1000 PWR, 4 RNG, 1 KB, WT 1
const ECHO: String = "p1:TB-001"     # 10 HP, 3 DMG, 2000 PWR, 3 RNG, 2 KB, WT 2

## Test cards on top of the fixtures.
const CARDS: Array = [
	{"id": "TJ-001", "name": "Titan", "type": "Hero", "color": "Purple", "wt": 4,
		"stats": {"hp": 14, "dmg": 5, "pwr": 4000, "rng": 2, "kb": 4}, "text": ""},
	{"id": "TJ-012", "name": "Alpha, Brief", "type": "Evolution", "color": "Red", "cost": 0, "evo": 1, "hero": "Alpha", "tempTurns": 1,
		"stats": {"hp": 12, "dmg": 3, "pwr": 5000, "rng": 3, "kb": 2}, "text": ""},
]


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(CARDS)
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)


## Alpha activated in the middle of the map and Echo far from it; player 0 to act in Postroll with energy.
func _state(heroes_a: Array = ["TA-001", "TA-002", "TA-003"]) -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	var decks: Array = [
		{"name": "A", "heroes": heroes_a, "cards": {"TX-010": 40}, "stages": [], "cores": ["CR1-001"]},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]
	var s: GameState = engine.start_match(settings, decks, 3)
	s.active = {0: ALPHA, 1: ECHO}
	_put(s, ALPHA, 8, 10)
	_put(s, ECHO, 8, 2)
	s.phase = GameState.PHASE_POSTROLL
	s.to_act = 0
	s.player(0).energy = 10
	return s


func _put(s: GameState, id: String, col: int, row: int) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(col, row)
	return h


func _play(s: GameState, card: String, hero: String = ALPHA) -> String:
	s.player(0).hand.append(card)
	s.to_act = 0
	return engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": card, "hero": hero}))


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


# --- special cores ------------------------------------------------------------------------

func test_a_ladybug_core_heals_whoever_picks_it_up_and_is_gone() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	h.hp = 5
	var c: CoreState = engine.place_special_core(s, CoreState.LADYBUG, h.hex + Hex.DIRECTIONS[0] * 2)
	assert_not_null(c)
	assert_true(c.face_up, "a special core lies face up")
	assert_eq(c.place, CoreState.ON_FIELD)
	assert_eq(s.core_at(c.hex), c)
	engine.pick_core(s, h, c)
	assert_eq(h.hp, 7, "2 HP")
	assert_null(s.core(c.id), "then it is removed")
	assert_eq(h.cores.size(), 0, "it takes no slot")
	assert_eq(s.player(0).inventory.size(), 0, "and never goes to the inventory")
	assert_eq(_events(s, "special_core_used").size(), 1)
	# The opponent's hero heals as well, and never over its max.
	var e: HeroState = s.hero(ECHO)
	e.hp = 9
	var d: CoreState = engine.place_special_core(s, CoreState.LADYBUG, e.hex + Hex.DIRECTIONS[0] * 2)
	engine.pick_core(s, e, d)
	assert_eq(e.hp, 10)


func test_a_ladybug_core_is_picked_up_by_a_ball_that_rolls_over_it_even_with_full_slots() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	h.hp = 4
	for i: int in s.settings.core_slots:
		h.cores.append("held:%d" % i)
	var c: CoreState = engine.place_special_core(s, CoreState.LADYBUG, h.hex + Hex.DIRECTIONS[1] * 2)
	var r := RollResult.new()
	r.ball_id = h.id
	r.thrown = true
	r.end_area = BallWorld.Area.MAP
	r.end_hex = h.hex + Hex.DIRECTIONS[1] * 4
	r.cores_picked.append(c.id)
	engine._place_result(s, h, r)
	assert_eq(h.hp, 6)
	assert_null(s.core(c.id))
	assert_eq(s.player(0).inventory.size(), 0, "full slots send a card's core to the inventory; not this one")


func test_a_special_core_goes_only_on_an_empty_hex_off_the_stages() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	assert_null(engine.place_special_core(s, CoreState.LADYBUG, h.hex), "a hero stands there")
	assert_null(engine.place_special_core(s, CoreState.LADYBUG, Vector2i(-50, -50)), "off the map")
	assert_null(engine.place_special_core(s, "banana", h.hex + Hex.DIRECTIONS[0] * 2), "no such core")
	var st := StageState.new()
	st.id = "stage:test"
	st.placed = true
	st.center = h.hex + Hex.DIRECTIONS[3] * 4
	s.stages.append(st)
	assert_null(engine.place_special_core(s, CoreState.LADYBUG, st.center), "not on a stage")
	var first: CoreState = engine.place_special_core(s, CoreState.LADYBUG, h.hex + Hex.DIRECTIONS[0] * 2)
	assert_not_null(first)
	assert_null(engine.place_special_core(s, CoreState.ARROW, first.hex), "a core lies there")


func test_the_arrow_core_lands_far_from_every_hero_and_only_one_lies_on_the_table() -> void:
	var s: GameState = _state()
	_put(s, BRAVO, 12, 12)
	var st := StageState.new()
	st.id = "stage:test"
	st.placed = true
	st.center = Hex.offset_to_axial(15, 6)
	s.stages.append(st)
	for seed_n: int in 12:
		var t: GameState = GameState.from_dict(s.to_dict())
		t.rng_state = 1000 + seed_n * 77
		var c: CoreState = engine.place_arrow_core(t)
		assert_not_null(c)
		assert_eq(c.special, CoreState.ARROW)
		assert_true(c.face_up)
		assert_true(t.map().contains(c.hex))
		assert_null(t.stage_at(c.hex), "not on a stage")
		for h: HeroState in t.heroes:
			if h.is_on_map():
				assert_gte(Hex.distance(c.hex, h.hex), RulesEngine.ARROW_GAP, "at least 4 from every hero")
		# One Arrow Core at a time: a new one takes the old one off and lands on a hex drawn anew.
		var again: CoreState = engine.place_arrow_core(t)
		assert_ne(again.id, c.id)
		assert_null(t.core(c.id), "the old one is gone")
		assert_eq(t.cores.filter(func(x: CoreState) -> bool: return x.special == CoreState.ARROW).size(), 1)


func test_a_special_core_survives_a_save() -> void:
	var s: GameState = _state()
	var c: CoreState = engine.place_special_core(s, CoreState.LADYBUG, s.hero(ALPHA).hex + Hex.DIRECTIONS[0] * 2)
	var t: GameState = GameState.from_dict(s.to_dict())
	assert_eq(t.core(c.id).special, CoreState.LADYBUG)
	assert_eq(t.specials_made, 1)
	# A core from a card says nothing about it, so older records read the same.
	assert_false(t.cores[0].to_dict().has("special"))


# --- swap bodies ----------------------------------------------------------------------------

func test_two_heroes_swap_their_numbers_and_the_damage_stays_with_the_body() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	a.hp = 7  # Alpha's body has taken 3
	assert_eq(engine.swap_bodies(s, a, b), "")
	assert_eq(engine.stats(s, a), {"hp": 12, "dmg": 4, "pwr": 3000, "rng": 2, "kb": 3}, "Alpha has Bravo's numbers")
	assert_eq(engine.stats(s, b), {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2})
	assert_eq(engine.weight(a), 3)
	assert_eq(engine.weight(b), 2)
	assert_eq(engine.weight_shift(a), 1, "one more than Alpha's card says: the HUD shows it")
	assert_eq(engine.weight_shift(b), -1)
	assert_eq(a.hp, 12, "Bravo's body was whole")
	assert_eq(b.hp, 7, "Alpha's body had taken 3")
	assert_eq(a.card_id, "TA-001", "the hero is still itself: its card, abilities and tags")
	assert_eq(engine.stat_card(a).id, "TA-001")
	assert_eq(_events(s, "bodies_swapped").size(), 1)


func test_cores_and_bonuses_stay_with_the_hero() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	var core: CoreState = s.cores[0]
	core.place = CoreState.ON_HERO
	core.holder = a.id
	a.cores.append(core.id)
	assert_eq(engine.stat(s, a, "pwr"), 6000)
	engine.swap_bodies(s, a, b)
	assert_eq(a.cores, PackedStringArray([core.id]))
	assert_eq(engine.stat(s, a, "pwr"), 7000, "Bravo's 3000 and Alpha's own +4000 core")
	assert_eq(engine.stat(s, b, "pwr"), 2000)


func test_the_arrow_core_ends_every_swap_and_each_body_keeps_what_it_took() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	a.hp = 7
	engine.swap_bodies(s, a, b)
	# Bravo, in Alpha's body, takes 2 more.
	engine.hero_damage(s, b, 2, true)
	assert_eq(b.hp, 5)
	var arrow: CoreState = engine.place_arrow_core(s)
	engine.pick_core(s, s.hero(ECHO), arrow)
	assert_eq(a.swap_with, "")
	assert_eq(b.swap_with, "")
	assert_eq(engine.stats(s, a), {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2})
	assert_eq(a.hp, 5, "Alpha's body took 3 before and 2 while Bravo wore it")
	assert_eq(b.hp, 12, "Bravo's body took nothing")
	assert_eq(engine.weight(a), 2)
	assert_null(s.core(arrow.id), "the Arrow Core is removed")
	assert_eq(str(JsonUtil.as_dict(_events(s, "bodies_back")[0]).get("why", "")), "arrow")


func test_the_swap_itself_never_takes_the_last_hp() -> void:
	var s: GameState = _state()
	var b: HeroState = _put(s, BRAVO, 10, 10)
	var c: HeroState = _put(s, CHARLIE, 12, 10)
	b.hp = 1  # Bravo's body has taken 11; Charlie's whole body has 8
	engine.swap_bodies(s, b, c)
	assert_eq(c.hp, 1, "Charlie in Bravo's body: 12 - 11")
	assert_eq(b.hp, 8, "Bravo in Charlie's whole body")
	# Charlie's body takes 7; back in it Charlie has 1, and Bravo's own body still has its 11.
	engine.hero_damage(s, b, 7, true)
	engine.end_swap(s, b, "arrow")
	assert_eq(c.hp, 1)
	assert_eq(b.hp, 1)
	assert_false(b.is_ko())
	assert_false(c.is_ko())


func test_a_body_at_0_hp_knocks_out_the_hero_in_it_and_the_other_is_itself_again() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	engine.swap_bodies(s, a, b)
	engine.hero_damage(s, a, 4, true)   # Alpha carries 4
	engine.hero_damage(s, b, 10, true)  # Bravo, in Alpha's 10 HP body, falls
	assert_true(b.is_ko())
	assert_false(a.is_ko())
	assert_eq(a.swap_with, "")
	assert_eq(engine.stats(s, a), {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2}, "back in its own numbers")
	assert_eq(a.hp, 6, "with the damage it carried")


func test_who_may_swap() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	var c: HeroState = _put(s, CHARLIE, 12, 10)
	assert_ne(engine.swap_bodies_error(s, a, a), "", "two different heroes")
	assert_ne(engine.swap_bodies_error(s, a, s.hero("p1:TB-002")), "", "a hero in its start zone is not on the map")
	assert_eq(engine.swap_bodies_error(s, a, s.hero(ECHO)), "", "an opponent's hero may be one of the two")
	# No chains (Marko 2026-11-30).
	engine.swap_bodies(s, a, b)
	assert_ne(engine.swap_bodies_error(s, a, c), "")
	assert_ne(engine.swap_bodies(s, c, b), "")
	assert_eq(c.swap_with, "")
	# A hero in a temporary evolution cannot be picked.
	var t: GameState = _state()
	assert_eq(_play(t, "TJ-012"), "")
	assert_ne(engine.swap_bodies_error(t, t.hero(ALPHA), _put(t, BRAVO, 10, 10)), "")


func test_an_evolution_played_on_a_swapped_hero_ends_the_swap_first() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	a.hp = 7
	engine.swap_bodies(s, a, b)
	assert_eq(_play(s, "TA-012"), "")
	assert_eq(a.swap_with, "")
	assert_eq(b.swap_with, "")
	assert_eq(str(JsonUtil.as_dict(_events(s, "bodies_back")[0]).get("why", "")), "evolution")
	assert_eq(engine.stats(s, a), {"hp": 12, "dmg": 4, "pwr": 3000, "rng": 3, "kb": 2}, "Alpha, Awakened")
	assert_eq(a.hp, 9, "its own body had taken 3")
	assert_eq(b.hp, 12)
	# A temporary one does the same.
	var t: GameState = _state()
	engine.swap_bodies(t, t.hero(ALPHA), _put(t, BRAVO, 10, 10))
	assert_eq(_play(t, "TJ-012"), "")
	assert_eq(t.hero(ALPHA).swap_with, "")
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 5000)


func test_an_evolution_taken_off_a_swapped_hero_ends_the_swap_too() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 10, 10)
	assert_eq(_play(s, "TA-012"), "")
	assert_eq(engine.swap_bodies(s, a, b), "", "a hero with an evolution that stays may swap")
	assert_eq(engine.stat(s, b, "hp"), 12, "Bravo has the numbers of Alpha, Awakened")
	assert_eq(engine.stat(s, b, "pwr"), 3000)
	engine.remove_evolution(s, a)
	assert_eq(a.swap_with, "")
	assert_eq(a.evolutions.size(), 0)
	assert_eq(engine.stats(s, a), {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2})


func test_the_ball_takes_the_size_of_the_body() -> void:
	var s: GameState = _state(["TA-001", "TA-002", "TJ-001"])
	var a: HeroState = s.hero(ALPHA)
	var titan: HeroState = _put(s, "p0:TJ-001", 14, 10)
	assert_true(titan.big)
	assert_false(a.big)
	engine.swap_bodies(s, a, titan)
	assert_eq(engine.weight(a), 4)
	assert_true(a.big, "Alpha fills seven hexes in the Titan's body")
	assert_false(titan.big)
	engine.end_swap(s, titan, "arrow")
	assert_false(a.big)
	assert_true(titan.big)


func test_a_swap_survives_a_save() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	engine.swap_bodies(s, a, _put(s, BRAVO, 10, 10))
	var t: GameState = GameState.from_dict(s.to_dict())
	assert_eq(t.hero(ALPHA).swap_with, BRAVO)
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 3000)
	assert_eq(engine.weight(t.hero(ALPHA)), 3)
	assert_false(t.hero(ECHO).to_dict().has("swap_with"), "a hero in its own body says nothing about it")


# --- Rewind -----------------------------------------------------------------------------------

## The turn begins with the heroes where they stand now.
func _begin(s: GameState) -> void:
	s.turn_snapshot.clear()
	for h: HeroState in s.heroes:
		s.turn_snapshot[h.id] = {"zone": h.zone, "hex": Hex.to_json(h.hex)}


func test_the_start_phase_remembers_where_everyone_stands() -> void:
	var s: GameState = _state()
	engine._set_phase(s, GameState.PHASE_START)
	assert_eq(JsonUtil.as_hex(s.turn_snapshot[ALPHA].get("hex", null)), s.hero(ALPHA).hex)
	assert_eq(str(s.turn_snapshot[BRAVO].get("zone", "")), HeroState.ZONE_STRIP)
	# It is still that turn's start after the hero has moved, and after a save.
	s.hero(ALPHA).hex += Hex.DIRECTIONS[0] * 3
	engine._set_phase(s, GameState.PHASE_POSTROLL)
	var t: GameState = GameState.from_dict(s.to_dict())
	assert_eq(JsonUtil.as_hex(t.turn_snapshot[ALPHA].get("hex", null)), s.hero(ALPHA).hex - Hex.DIRECTIONS[0] * 3)


func test_rewind_puts_a_hero_back_where_it_was_as_the_turn_began() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	var start: Vector2i = e.hex
	_begin(s)
	assert_ne(engine.rewind_error(s, e), "", "it has not moved")
	e.hex = start + Hex.DIRECTIONS[1] * 5
	assert_eq(engine.rewind(s, e, 0), "")
	assert_eq(e.hex, start)
	assert_eq(_events(s, "rewound").size(), 1)


func test_rewind_makes_whoever_stands_there_now_move_to_the_nearest_free_hex() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	var start: Vector2i = e.hex
	_begin(s)
	e.hex = start + Hex.DIRECTIONS[1] * 5
	var b: HeroState = _put(s, BRAVO, 0, 0)
	b.hex = start
	assert_eq(engine.rewind(s, e, 0), "")
	assert_eq(e.hex, start, "the rewound hero has its hex")
	assert_eq(Hex.distance(b.hex, start), 1, "the one that stood there is next to it")
	assert_true(s.is_free(b.hex, false, b))


func test_rewind_takes_a_hero_back_to_its_start_zone_without_a_ring_out() -> void:
	var s: GameState = _state()
	var b: HeroState = s.hero(BRAVO)
	_begin(s)
	_put(s, BRAVO, 10, 10)
	b.equipment.append("TX-020")
	var hp: int = b.hp
	assert_eq(engine.rewind(s, b, 1), "")
	assert_eq(b.zone, HeroState.ZONE_STRIP)
	assert_eq(b.hp, hp, "no ring-out damage")
	assert_eq(b.equipment.size(), 1, "and nothing is lost")
	assert_eq(_events(s, "ring_out").size(), 0)
	assert_eq(s.pending.size(), 0, "nothing to pay")


func test_rewind_does_not_reach_a_hero_that_was_not_on_the_table() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.zone = HeroState.ZONE_SHELTER
	_begin(s)
	a.zone = HeroState.ZONE_MAP
	assert_ne(engine.rewind_error(s, a), "", "it was hidden as the turn began")
	var t: GameState = _state()
	_begin(t)
	t.hero(ECHO).hex += Hex.DIRECTIONS[0]
	t.hero(ECHO).zone = HeroState.ZONE_KO
	assert_ne(engine.rewind_error(t, t.hero(ECHO)), "", "a KO'd hero stays out")


# --- Infected -----------------------------------------------------------------------------------

func test_infected_takes_1_dmg_in_the_end_phase_of_this_turn_and_the_next() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	assert_true(engine.infect(s, e))
	assert_false(engine.infect(s, e), "never twice at the same time")
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(e.hp, 9)
	engine._end_phase(s)
	assert_true(e.statuses.has(RulesEngine.INFECTED), "one more turn")
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(e.hp, 8)
	engine._end_phase(s)
	assert_false(e.statuses.has(RulesEngine.INFECTED))
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(e.hp, 8, "and no more")
	assert_true(engine.infect(s, e), "once it is over it can be Infected again")


func test_infected_hurts_a_hero_hidden_in_a_companion_too() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	assert_true(engine.infect(s, e))
	var c := CompanionState.new()
	c.id = "c1"
	c.owner = e.owner
	c.hex = e.hex
	c.inside = e.id
	s.companions.append(c)
	e.zone = HeroState.ZONE_SHELTER
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(e.hp, 9, "hidden, and hurt all the same (Marko 2026-12-01)")
	# One that falls inside is knocked out there.
	e.hp = 1
	engine._end_phase(s)
	engine._set_phase(s, GameState.PHASE_END)
	assert_true(e.is_ko())


func test_effects_a_hero_took_into_a_companion_still_work_and_run_out() -> void:
	# Marko 2026-12-01: whatever is on the hero when it hides goes on inside, and ends when it would.
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	var c := CompanionState.new()
	c.id = "c1"
	c.owner = e.owner
	c.hex = e.hex
	c.inside = e.id
	s.companions.append(c)
	e.zone = HeroState.ZONE_SHELTER
	e.statuses["stun"] = 1
	e.statuses["no_roll"] = 2
	engine._end_phase(s)
	assert_false(e.statuses.has("stun"), "a status counts down inside")
	assert_true(e.statuses.has("no_roll"))
	assert_eq(e.statuses["no_roll"], 1)
	engine._end_phase(s)
	assert_false(e.statuses.has("no_roll"))


func test_healing_removes_infected() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	e.hp = 6
	engine.infect(s, e)
	engine.heal(s, e, 1)
	assert_false(e.statuses.has(RulesEngine.INFECTED))
	assert_eq(_events(s, "cured").size(), 1)
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(e.hp, 7)
	# A Ladybug Core heals, so it cures as well.
	engine.infect(s, e)
	engine.pick_core(s, e, engine.place_special_core(s, CoreState.LADYBUG, e.hex + Hex.DIRECTIONS[0] * 2))
	assert_false(e.statuses.has(RulesEngine.INFECTED))


func test_a_hero_kept_from_it_this_turn_does_not_become_infected() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.turn_mods.append({"kind": "no_infect", "hero": a.id})
	assert_false(engine.infect(s, a))
	assert_true(engine.infect(s, s.hero(ECHO)))


# --- Virus Cloud --------------------------------------------------------------------------------

func test_a_hero_that_stops_in_a_virus_cloud_takes_2_dmg_friendly_or_not() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = s.hero(ECHO)
	var mid: Vector2i = Hex.offset_to_axial(8, 6)
	assert_eq(engine.place_cloud(s, 0, mid, a.id), "")
	# The centre and the six round it.
	for step: Vector2i in [Vector2i.ZERO, Hex.DIRECTIONS[0], Hex.DIRECTIONS[4]]:
		var r := RollResult.new()
		r.ball_id = e.id
		r.thrown = true
		r.end_area = BallWorld.Area.MAP
		r.end_hex = mid + step
		var hp: int = e.hp
		engine._place_result(s, e, r)
		assert_eq(e.hp, hp - 2)
	# Two hexes away is outside it.
	var out := RollResult.new()
	out.ball_id = a.id
	out.thrown = true
	out.end_area = BallWorld.Area.MAP
	out.end_hex = mid + Hex.DIRECTIONS[2] * 2
	engine._place_result(s, a, out)
	assert_eq(a.hp, 10)
	# Its own player's hero is hurt as well.
	out.end_hex = mid + Hex.DIRECTIONS[2]
	engine._place_result(s, a, out)
	assert_eq(a.hp, 8)


func test_a_hero_already_in_the_cloud_takes_nothing_until_it_moves() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	assert_eq(engine.place_cloud(s, 0, e.hex + Hex.DIRECTIONS[0], ALPHA), "", "next to a hero is an empty hex")
	assert_eq(e.hp, 10)
	assert_eq(engine.clouds_over(s, e), 1)
	# A ball nobody threw that lies where it lay has not stopped anywhere.
	var still := RollResult.new()
	still.ball_id = e.id
	still.end_area = BallWorld.Area.MAP
	still.end_hex = e.hex
	engine._place_result(s, e, still)
	assert_eq(e.hp, 10)
	# Pushed one hex, still inside: it stopped there.
	still.end_hex = e.hex + Hex.DIRECTIONS[0] + Hex.DIRECTIONS[1]
	engine._place_result(s, e, still)
	assert_eq(e.hp, 8)


func test_a_cloud_needs_an_empty_hex_and_a_player_has_one() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	assert_ne(engine.place_cloud(s, 0, a.hex, a.id), "", "a hero stands there")
	assert_ne(engine.place_cloud(s, 0, Vector2i(-40, -40), a.id), "")
	assert_eq(engine.place_cloud(s, 0, Hex.offset_to_axial(8, 6), a.id), "")
	assert_eq(engine.place_cloud(s, 1, Hex.offset_to_axial(4, 6), ECHO), "")
	assert_eq(s.clouds.size(), 2)
	assert_eq(engine.place_cloud(s, 0, Hex.offset_to_axial(14, 6), a.id), "")
	assert_eq(s.clouds.size(), 2, "a new one replaces that player's old one")
	assert_eq(engine.cloud_cells(s).size(), 14)
	assert_false(engine.cloud_cells(s).has(Hex.offset_to_axial(8, 6)))


func test_a_cloud_lasts_until_the_end_of_the_next_turn() -> void:
	var s: GameState = _state()
	engine.place_cloud(s, 0, Hex.offset_to_axial(8, 6), ALPHA)
	engine._end_phase(s)
	assert_eq(s.clouds.size(), 1, "the turn it was placed in")
	engine._end_phase(s)
	assert_eq(s.clouds.size(), 0, "and the next")
	assert_eq(str(JsonUtil.as_dict(_events(s, "cloud_gone")[0]).get("why", "")), "expired")


func test_while_its_own_cloud_is_on_the_map_a_heros_ability_does_not_work() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var mine: Callable = func(t: GameState) -> int:
		return engine.fx.sources(t).filter(func(src: Dictionary) -> bool: return src["hero"] == t.hero(ALPHA) and src["card"] == engine.stat_card(t.hero(ALPHA))).size()
	assert_eq(JsonUtil.as_int(mine.call(s)), 1)
	engine.place_cloud(s, 0, Hex.offset_to_axial(8, 6), a.id)
	assert_true(engine.ability_off(s, a))
	assert_eq(JsonUtil.as_int(mine.call(s)), 0, "its card is no source of effects meanwhile")
	assert_false(engine.ability_off(s, s.hero(BRAVO)), "only the hero that placed it")
	engine._end_phase(s)
	engine._end_phase(s)
	assert_eq(JsonUtil.as_int(mine.call(s)), 1, "the cloud is gone, the ability is back")


func test_clouds_survive_a_save() -> void:
	var s: GameState = _state()
	engine.place_cloud(s, 0, Hex.offset_to_axial(8, 6), ALPHA)
	var t: GameState = GameState.from_dict(s.to_dict())
	assert_eq(t.clouds.size(), 1)
	assert_true(engine.ability_off(t, t.hero(ALPHA)))
	assert_eq(engine.cloud_cells(t), engine.cloud_cells(s))


# --- Half speed -----------------------------------------------------------------------------------

func test_a_slowed_hero_moves_at_half_pace_until_the_turn_ends() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	assert_eq(engine.pace(s, e), 1.0)
	engine.slow_hero(s, e)
	engine.slow_hero(s, e)
	assert_eq(engine.pace(s, e), RulesEngine.HALF_PACE)
	assert_eq(_events(s, "slowed").size(), 1, "once is enough")
	assert_eq(engine.pace(s, s.hero(ALPHA)), 1.0, "only that hero")
	# It is a turn mod: gone with the turn.
	assert_eq(s.turn_mods.filter(func(m: Dictionary) -> bool: return str(m.get("kind", "")) == "half_speed").size(), 1)


func test_the_throw_preview_of_a_slowed_ball_goes_half_as_far() -> void:
	var tuning: PhysicsTuning = PhysicsTuning.load_default()
	var map := HexMap.new(23, tuning.hex_size)
	var from: Vector2 = map.to_world(map.center_cell())
	for power: float in [0.2, 0.35, 0.5]:
		var whole: PackedVector2Array = TerrainPhysics.roll_path(TerrainMap.new(), map, tuning, 2, from, Vector2(1, 0), power)
		var half: PackedVector2Array = TerrainPhysics.roll_path(TerrainMap.new(), map, tuning, 2, from, Vector2(1, 0), power, 1.0 / 60.0, false, RulesEngine.HALF_PACE)
		var far: float = from.distance_to(whole[whole.size() - 1])
		assert_almost_eq(from.distance_to(half[half.size() - 1]), far * 0.5, far * 0.04, "half the way at power %s" % power)


func test_a_slowed_hero_is_knocked_half_as_far_on_the_grid() -> void:
	var s: GameState = _state()
	s.settings.knockback = "grid"
	var e: HeroState = s.hero(ECHO)
	var at: Vector2i = e.hex
	engine.slow_hero(s, e)
	engine.knockback(s, e, 2, 4)
	assert_eq(Hex.distance(e.hex, at), 2)
	engine.knockback(s, e, 2, 3)
	assert_eq(Hex.distance(e.hex, at), 4, "3 steps: 2, rounded up")


# --- Seeing the aim ---------------------------------------------------------------------------------

## Both activated heroes roll and nobody has aimed.
func _roll_phase() -> GameState:
	var s: GameState = _state()
	s.choices = {0: true, 1: true}
	s.phase = GameState.PHASE_ROLL
	s.aims.clear()
	return s


func _aim(s: GameState, slot: int) -> String:
	return engine.apply(s, Move.make(Move.AIM, slot, {"dir": [0.0, 1.0], "power": 0.4}))


func test_a_player_that_sees_the_aims_aims_after_the_opponent() -> void:
	var s: GameState = _roll_phase()
	engine.reveal_aims(s, 0)
	assert_true(engine.sees_aims(s, 0))
	assert_false(engine.sees_aims(s, 1))
	assert_false(engine.must_aim(s, 0), "it waits")
	assert_true(engine.must_aim(s, 1))
	assert_ne(_aim(s, 0), "", "the opponent aims first")
	assert_eq(MatchClock.wait_key(engine, s, 0), "", "and its move timer does not run meanwhile")
	assert_ne(MatchClock.wait_key(engine, s, 1), "")
	assert_eq(_aim(s, 1), "")
	assert_ne(MatchClock.wait_key(engine, s, 0), "", "now the game waits for it")
	assert_false(s.awaiting_roll, "nothing is thrown before the last aim")
	assert_true(engine.must_aim(s, 0), "now it aims, seeing the other aim")
	assert_eq(_aim(s, 0), "")
	assert_true(s.awaiting_roll, "all aims in: the balls fly")


func test_an_opponent_that_stays_leaves_nothing_to_wait_for() -> void:
	var s: GameState = _roll_phase()
	s.choices = {0: true, 1: false}
	engine.reveal_aims(s, 0)
	assert_true(engine.must_aim(s, 0))
	assert_eq(_aim(s, 0), "")


func test_two_opposing_players_that_both_see_cancel_each_other() -> void:
	var s: GameState = _roll_phase()
	engine.reveal_aims(s, 0)
	engine.reveal_aims(s, 1)
	assert_false(engine.sees_aims(s, 0))
	assert_false(engine.sees_aims(s, 1))
	assert_true(engine.must_aim(s, 0), "nobody waits for anybody")
	assert_true(engine.must_aim(s, 1))
	assert_true(JsonUtil.as_bool(JsonUtil.as_dict(_events(s, "aims_peek")[1]).get("cancelled", false)))


func test_over_the_net_only_the_seat_that_sees_gets_the_other_aim() -> void:
	var s: GameState = _roll_phase()
	engine.reveal_aims(s, 0)
	_aim(s, 1)
	var seen: Dictionary = JsonUtil.as_dict(NetProtocol.redact(s.to_dict(), 0, catalog).get("aims", {}))
	assert_eq(JsonUtil.as_array(JsonUtil.as_dict(seen.get("1", {})).get("dir", [])).size(), 2, "seat 0 sees where seat 1 aims")
	# Seat 1 never sees seat 0's aim, and without the card nobody sees anything.
	_aim(s, 0)
	var other: Dictionary = JsonUtil.as_dict(NetProtocol.redact(s.to_dict(), 1, catalog).get("aims", {}))
	assert_true(JsonUtil.as_dict(other.get("0", {})).is_empty())
	var t: GameState = _roll_phase()
	_aim(t, 1)
	var plain: Dictionary = JsonUtil.as_dict(NetProtocol.redact(t.to_dict(), 0, catalog).get("aims", {}))
	assert_true(JsonUtil.as_dict(plain.get("1", {})).is_empty())
	# Cancelled: hidden again.
	var u: GameState = _roll_phase()
	engine.reveal_aims(u, 0)
	engine.reveal_aims(u, 1)
	_aim(u, 1)
	var both: Dictionary = JsonUtil.as_dict(NetProtocol.redact(u.to_dict(), 0, catalog).get("aims", {}))
	assert_true(JsonUtil.as_dict(both.get("1", {})).is_empty())


# --- Kick -------------------------------------------------------------------------------------------

func test_a_kick_is_allowed_once_and_the_rolls_result_uses_it_up() -> void:
	var s: GameState = _roll_phase()
	var a: HeroState = s.hero(ALPHA)
	assert_false(engine.can_kick(s, a))
	engine.allow_kick(s, a)
	engine.allow_kick(s, a)
	assert_true(engine.can_kick(s, a))
	assert_false(engine.can_kick(s, s.hero(ECHO)), "only that hero's ball")
	assert_eq(_events(s, "kick_ready").size(), 1)
	_aim(s, 1)
	_aim(s, 0)
	var o := RollOutcome.new()
	o.thrower = a.id
	var r := RollResult.new()
	r.ball_id = a.id
	r.thrown = true
	r.end_area = BallWorld.Area.MAP
	r.end_hex = a.hex + Hex.DIRECTIONS[0] * 3
	r.kicked = true
	r.kick_deg = -22.5
	o.add(r)
	assert_eq(engine.apply_roll(s, o), "")
	assert_false(engine.can_kick(s, a), "used")
	var said: Dictionary = JsonUtil.as_dict(_events(s, "kicked")[0])
	assert_eq(str(said.get("hero", "")), a.id)
	assert_almost_eq(JsonUtil.as_float(said.get("deg", 0.0)), -22.5, 0.01)
	# The fact survives the record.
	var back: RollResult = RollResult.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(r.to_dict()))))
	assert_true(back.kicked)
	assert_almost_eq(back.kick_deg, -22.5, 0.01)


func test_a_roll_nobody_kicked_leaves_the_kick_for_later_in_the_turn() -> void:
	var s: GameState = _roll_phase()
	var a: HeroState = s.hero(ALPHA)
	engine.allow_kick(s, a)
	_aim(s, 1)
	_aim(s, 0)
	var o := RollOutcome.new()
	o.thrower = a.id
	var r := RollResult.new()
	r.ball_id = a.id
	r.thrown = true
	r.end_area = BallWorld.Area.MAP
	r.end_hex = a.hex + Hex.DIRECTIONS[0] * 3
	o.add(r)
	assert_eq(engine.apply_roll(s, o), "")
	assert_true(engine.can_kick(s, a), "a roll again may still be kicked")


# --- the evening's rulings (Marko 2026-11-30) ----------------------------------------------------------

func test_a_knockback_that_ends_in_a_cloud_hurts_even_when_the_hero_stayed_on_its_hex() -> void:
	var s: GameState = _state()
	s.settings.knockback = "physics"
	var e: HeroState = s.hero(ECHO)
	engine.place_cloud(s, 0, e.hex + Hex.DIRECTIONS[0], ALPHA)
	# Knocked into a wall behind it: the table reports it on the hex it stood on.
	engine.knockback(s, e, 3, 2)
	var o := RollOutcome.new()
	o.thrower = e.id
	var r := RollResult.new()
	r.ball_id = e.id
	r.end_area = BallWorld.Area.MAP
	r.end_hex = e.hex
	r.walls_hit = 1
	o.add(r)
	assert_eq(engine.apply_knockback(s, o), "")
	assert_eq(e.hp, 8, "a knockback is a move")
	# The table reports nothing at all for it (it never stirred): the same.
	engine.knockback(s, e, 3, 2)
	assert_eq(engine.apply_knockback(s, RollOutcome.new()), "")
	assert_eq(e.hp, 6)
	# A hero that was not knocked and lies where it lay still takes nothing.
	var a: HeroState = s.hero(ALPHA)
	engine.place_cloud(s, 1, a.hex + Hex.DIRECTIONS[0], ECHO)
	engine.knockback(s, e, 3, 2)
	var o2 := RollOutcome.new()
	o2.thrower = e.id
	var bystander := RollResult.new()
	bystander.ball_id = a.id
	bystander.end_area = BallWorld.Area.MAP
	bystander.end_hex = a.hex
	o2.add(bystander)
	engine.apply_knockback(s, o2)
	assert_eq(a.hp, 10)


func test_a_move_by_hexes_goes_through_a_zipper() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var entry: Vector2i = a.hex + Hex.DIRECTIONS[0]
	var exit: Vector2i = a.hex + Hex.DIRECTIONS[3] * 6
	engine.place_zippers(s, 0, a.id, entry, exit)
	var two: Array = engine.fx._move_options(s, a, 2)
	assert_true(two.has(Hex.to_json(exit)), "one step onto the Zipper is a step out of the other one")
	assert_false(two.has(Hex.to_json(entry)), "the Zipper's own hex is no place to stop")
	assert_true(two.has(Hex.to_json(exit + Hex.DIRECTIONS[3])), "and the second step goes on from there")
	assert_true(two.has(Hex.to_json(a.hex + Hex.DIRECTIONS[1])), "the hexes round it as always")
	assert_false(engine.fx._move_options(s, a, 1).has(Hex.to_json(exit + Hex.DIRECTIONS[3])), "one step is one step")
	# A hero standing at the other end: the Zipper is a hex like any other.
	var b: HeroState = _put(s, BRAVO, 0, 0)
	b.hex = exit
	var shut: Array = engine.fx._move_options(s, a, 2)
	assert_true(shut.has(Hex.to_json(entry)))
	assert_false(shut.has(Hex.to_json(exit)))
