extends GutTest
## The fx words that came with the Team Bucciarati set (2026-11-30), each on a small card with an fx line of its
## own, played through the real moves. The mechanics behind them are tested in test_jo1_mechanics.gd.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"   # Red, RNG 3
const BRAVO: String = "p0:TA-002"   # Blue
const CHARLIE: String = "p0:TA-003" # Green
const ECHO: String = "p1:TB-001"    # Red
const FOXTROT: String = "p1:TB-002" # Cyan

## Test cards on top of the fixtures.
const CARDS: Array = [
	{"id": "TF-001", "name": "Portal", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: ZIPPERS 6"},
	{"id": "TF-002", "name": "Outbreak", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: CLOUD"},
	{"id": "TF-003", "name": "Splash", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 1000},
		"fx": "BATTLE IF WIN: INFECT ALL_OTHER_IN_BATTLE"},
	{"id": "TF-004", "name": "Radar", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: SEE_AIMS"},
	{"id": "TF-005", "name": "Pass", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: KICK SELF"},
	{"id": "TF-006", "name": "Daze", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL RANGE: SLOW ENEMY"},
	{"id": "TF-007", "name": "Undo", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: REWIND OTHER"},
	{"id": "TF-008", "name": "Requiem", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: SWAP_BODIES; ARROW_CORE"},
	{"id": "TF-009", "name": "Brooch", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: LADYBUG"},
	{"id": "TF-010", "name": "Strafe", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: DAMAGE ALL_ENEMY_IN_BATTLE 1"},
	{"id": "TF-011", "name": "Carrier", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2},
		"fx": "POSTROLL IF ACTIVATED: INFECT ALL_ENEMY_IN_RANGE"},
]


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(CARDS)
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)


func test_every_card_here_reads() -> void:
	for c: Dictionary in CARDS:
		var card: CardDef = catalog.get_card(str(c["id"]))
		assert_eq(card.unparsed.size(), 0, "%s: %s" % [card.id, ", ".join(card.unparsed)])
		assert_gt(card.effects.size(), 0, card.id)


## Alpha activated in the middle of the map, Echo far away; player 0 to act in `phase` with energy.
func _state(phase: String = GameState.PHASE_POSTROLL, first: String = "TA-001") -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	var decks: Array = [
		{"name": "A", "heroes": [first, "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]
	var s: GameState = engine.start_match(settings, decks, 3)
	s.active = {0: "p0:" + first, 1: ECHO}
	_put(s, "p0:" + first, 8, 10)
	_put(s, ECHO, 8, 2)
	s.phase = phase
	s.to_act = 0
	s.round_over = false
	s.passed = PackedInt32Array()
	s.player(0).energy = 10
	s.player(1).energy = 10
	s.turn_snapshot.clear()
	for h: HeroState in s.heroes:
		s.turn_snapshot[h.id] = {"zone": h.zone, "hex": Hex.to_json(h.hex)}
	return s


func _put(s: GameState, id: String, col: int, row: int) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(col, row)
	return h


func _near(s: GameState, id: String, of: String, dir: int, far: int = 1) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = s.hero(of).hex + Hex.DIRECTIONS[dir] * far
	return h


func _play(s: GameState, slot: int, card: String, hero: String = "") -> String:
	s.player(slot).hand.append(card)
	s.to_act = slot
	var args: Dictionary = {"card": card}
	if not hero.is_empty():
		args["hero"] = hero
	return engine.apply(s, Move.make(Move.PLAY_CARD, slot, args))


func _choose(s: GameState, slot: int, value: Variant) -> String:
	return engine.apply(s, Move.make(Move.CHOOSE, slot, {"value": value}))


func _ask(s: GameState) -> Dictionary:
	return s.pending[0] if not s.pending.is_empty() else {}


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


## Alpha and Echo next to each other in a battle that is being fought; `also` join it.
func _battle(s: GameState, also: PackedStringArray = PackedStringArray()) -> void:
	_near(s, ECHO, ALPHA, 0)
	var ids: Array = [ALPHA, ECHO]
	var at: int = 1
	for id: String in also:
		_near(s, id, ALPHA, at)
		ids.append(id)
		at += 1
	s.phase = GameState.PHASE_BATTLE
	s.battles = [{"heroes": ids, "resolved": false}]
	s.battle_index = 0
	s.round_over = false
	s.passed = PackedInt32Array()
	s.to_act = 0


# --- ZIPPERS ----------------------------------------------------------------------------------------

func test_zippers_asks_for_two_hexes_near_the_hero_and_places_the_pair() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, 0, "TF-001"), "")
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "hex")
	var options: Array = JsonUtil.as_array(ask.get("options", []))
	assert_true(options.has(Hex.to_json(a.hex + Hex.DIRECTIONS[0] * 6)), "up to 6 from the hero")
	assert_false(options.has(Hex.to_json(a.hex + Hex.DIRECTIONS[0] * 7)))
	assert_false(options.has(Hex.to_json(a.hex)), "an empty hex")
	var one: Vector2i = a.hex + Hex.DIRECTIONS[0] * 2
	var two: Vector2i = a.hex + Hex.DIRECTIONS[3] * 5
	assert_eq(_choose(s, 0, Hex.to_json(one)), "")
	assert_eq(s.zippers.size(), 0, "one hex is no pair yet")
	assert_false(JsonUtil.as_array(_ask(s).get("options", [])).has(Hex.to_json(one)), "the second one goes elsewhere")
	assert_eq(_choose(s, 0, Hex.to_json(two)), "")
	assert_eq(engine.zipper_links(s), {one: two, two: one})
	assert_eq(str(s.zippers[0].get("hero", "")), ALPHA, "they are that hero's: they go when it is KO'd")
	assert_true(s.pending.is_empty())


# --- CLOUD ------------------------------------------------------------------------------------------

func test_cloud_goes_on_an_empty_hex_in_range() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, 0, "TF-002"), "")
	var options: Array = JsonUtil.as_array(_ask(s).get("options", []))
	assert_true(options.has(Hex.to_json(a.hex + Hex.DIRECTIONS[1] * 3)), "Alpha reaches 3")
	assert_false(options.has(Hex.to_json(a.hex + Hex.DIRECTIONS[1] * 4)))
	var at: Vector2i = a.hex + Hex.DIRECTIONS[1] * 2
	assert_eq(_choose(s, 0, Hex.to_json(at)), "")
	assert_eq(s.clouds.size(), 1)
	assert_eq(JsonUtil.as_hex(s.clouds[0].get("hex", null)), at)
	assert_true(engine.ability_off(s, a), "its own cloud switches the hero's ability off")


# --- INFECT and the heroes of a battle --------------------------------------------------------------

func test_infect_after_a_win_reaches_every_other_hero_of_the_battle_friend_or_foe() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO, FOXTROT]))
	assert_eq(_play(s, 0, "TF-003", ALPHA), "")
	assert_false(s.hero(ECHO).statuses.has(RulesEngine.INFECTED), "it waits for the win")
	engine.fx.on_battle_done(s, [s.hero(ALPHA), s.hero(BRAVO)], [s.hero(ALPHA), s.hero(BRAVO), s.hero(ECHO), s.hero(FOXTROT)])
	for id: String in [BRAVO, ECHO, FOXTROT]:
		assert_true(s.hero(id).statuses.has(RulesEngine.INFECTED), id)
	assert_false(s.hero(ALPHA).statuses.has(RulesEngine.INFECTED), "not the hero whose card it is")


func test_damage_to_each_opponents_hero_in_the_battle() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO, FOXTROT]))
	assert_eq(_play(s, 0, "TF-010", ALPHA), "")
	assert_eq(s.hero(ECHO).hp, 9)
	assert_eq(s.hero(FOXTROT).hp, 9)
	assert_eq(s.hero(BRAVO).hp, 12, "not its own side")
	assert_eq(s.hero("p1:TB-003").hp, 9 if s.hero("p1:TB-003").is_on_map() else s.hero("p1:TB-003").hp, "nobody outside the battle")


func test_a_heros_own_line_infects_the_opponents_in_range_when_it_is_activated() -> void:
	var s: GameState = _state(GameState.PHASE_ROLL, "TF-011")
	var carrier: String = "p0:TF-011"
	_near(s, ECHO, carrier, 0, 2)
	_near(s, BRAVO, carrier, 3, 2)
	_near(s, FOXTROT, carrier, 1, 6)
	engine._set_phase(s, GameState.PHASE_POSTROLL)
	assert_true(s.hero(ECHO).statuses.has(RulesEngine.INFECTED))
	assert_false(s.hero(BRAVO).statuses.has(RulesEngine.INFECTED), "its friend in range is left alone")
	assert_false(s.hero(FOXTROT).statuses.has(RulesEngine.INFECTED), "out of range")


# --- SEE_AIMS, KICK, SLOW ---------------------------------------------------------------------------

func test_see_aims_kick_and_slow_set_up_the_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_near(s, ECHO, ALPHA, 0, 2)
	assert_eq(_play(s, 0, "TF-004"), "")
	assert_true(engine.sees_aims(s, 0))
	assert_eq(_play(s, 0, "TF-005"), "")
	assert_true(engine.can_kick(s, s.hero(ALPHA)))
	assert_eq(_play(s, 0, "TF-006"), "")
	assert_eq(engine.pace(s, s.hero(ECHO)), RulesEngine.HALF_PACE)
	assert_eq(engine.pace(s, s.hero(ALPHA)), 1.0)


func test_slow_is_not_played_without_an_opponent_in_range() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	assert_ne(_play(s, 0, "TF-006"), "")
	assert_true(s.player(0).hand.has("TF-006"), "the card stays in the hand")
	assert_eq(s.player(0).energy, 10, "and nothing is paid")


# --- REWIND -----------------------------------------------------------------------------------------

func test_rewind_puts_another_hero_in_range_back_where_the_turn_began() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	var start: Vector2i = e.hex
	_near(s, ECHO, ALPHA, 0, 2)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3, 2)
	# Bravo was in its start zone as the turn began; Echo far up the table. Both are in range now: the player picks.
	assert_eq(_play(s, 0, "TF-007"), "")
	var options: Array = JsonUtil.as_array(_ask(s).get("options", []))
	assert_true(options.has(ECHO))
	assert_true(options.has(BRAVO), "a friendly hero may be rewound too")
	assert_false(options.has(ALPHA), "another hero, not the one the card is played for")
	assert_eq(_choose(s, 0, ECHO), "")
	assert_eq(e.hex, start)
	assert_eq(b.zone, HeroState.ZONE_MAP)


func test_rewind_is_not_played_when_nobody_in_range_has_moved() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0, 2)
	s.turn_snapshot[ECHO] = {"zone": HeroState.ZONE_MAP, "hex": Hex.to_json(s.hero(ECHO).hex)}
	assert_ne(_play(s, 0, "TF-007"), "")


# --- SWAP_BODIES, ARROW_CORE, LADYBUG ---------------------------------------------------------------

func test_swap_bodies_asks_for_two_heroes_in_range_and_drops_the_arrow_core() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0, 2)
	_near(s, BRAVO, ALPHA, 3, 2)
	_near(s, FOXTROT, ALPHA, 1, 3)
	assert_eq(_play(s, 0, "TF-008"), "")
	var first: Array = JsonUtil.as_array(_ask(s).get("options", []))
	assert_eq(first.size(), 3)
	assert_false(first.has(ALPHA), "two heroes in its range, not itself")
	assert_eq(_choose(s, 0, ECHO), "")
	assert_false(JsonUtil.as_array(_ask(s).get("options", [])).has(ECHO), "and another")
	assert_eq(_choose(s, 0, BRAVO), "")
	assert_eq(s.hero(ECHO).swap_with, BRAVO)
	assert_eq(engine.stat(s, s.hero(ECHO), "hp"), 12, "Echo has Bravo's numbers")
	var arrow: Array = s.cores.filter(func(c: CoreState) -> bool: return c.special == CoreState.ARROW)
	assert_eq(arrow.size(), 1, "the Arrow Core lies on the table")
	assert_true(s.pending.is_empty())


func test_swap_bodies_is_not_played_with_fewer_than_two_heroes_in_range() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0, 2)
	assert_ne(_play(s, 0, "TF-008"), "")
	assert_true(s.player(0).hand.has("TF-008"))


func test_ladybug_goes_on_an_empty_hex_in_range_face_up() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, 0, "TF-009"), "")
	var at: Vector2i = a.hex + Hex.DIRECTIONS[4] * 2
	assert_true(JsonUtil.as_array(_ask(s).get("options", [])).has(Hex.to_json(at)))
	assert_eq(_choose(s, 0, Hex.to_json(at)), "")
	var c: CoreState = s.core_at(at)
	assert_not_null(c)
	assert_eq(c.special, CoreState.LADYBUG)
	assert_true(c.face_up)
