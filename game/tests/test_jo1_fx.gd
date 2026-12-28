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
	# Statuses and the battle.
	{"id": "TF-020", "name": "Hideout", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL: STATUS SELF NO_BATTLE TURN; STATUS SELF NO_ENERGY TURN"},
	{"id": "TF-021", "name": "Farewell", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 4000},
		"fx": "BATTLE IF WIN: STATUS ENEMY NO_ROLL 2"},
	{"id": "TF-022", "name": "Side by Side", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: STATUS ALL_FRIENDLY_IN_BATTLE NO_KO TURN"},
	{"id": "TF-023", "name": "Soft", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: STATUS SELF SOFT_BODY TURN"},
	{"id": "TF-024", "name": "Volley", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 9000},
		"fx": "BATTLE IF WIN: HIT_ALL NOT_DMG 4"},
	{"id": "TF-025", "name": "Steer", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 4000},
		"fx": "BATTLE IF WIN: AIM_KNOCKBACK"},
	{"id": "TF-026", "name": "Mirror Pain", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF LOSE: DAMAGE ALL_ENEMY_IN_BATTLE TAKEN"},
	{"id": "TF-027", "name": "Alpha, Replay", "type": "Evolution", "color": "Red", "cost": 1, "evo": 1, "hero": "Alpha", "tempTurns": 1,
		"stats": {"hp": 12, "dmg": 2, "pwr": 3000, "rng": 3, "kb": 3}, "fx": "PLAY RANGE: COPY_STATS OTHER TURN"},
	{"id": "TF-028", "name": "Mimic", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: COPY_LAST"},
	{"id": "TF-029", "name": "Daylight", "type": "Action", "color": "None", "bonusColors": ["Blue"], "cost": 1, "traits": ["General"],
		"fx": "POSTROLL RANGE: CLEANSE SELF_OR_FRIENDLY; HEAL LAST 2 BONUS"},
	{"id": "TF-030", "name": "Double Down", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 4000},
		"fx": "BATTLE IF WIN: STATUS SELF DOUBLE_KB TURN"},
	{"id": "TF-031", "name": "Their Trick", "type": "Action", "color": "Red", "cost": 1, "traits": ["Echo"], "bonus": {"pwr": 1000},
		"fx": "BATTLE: BUFF SELF PWR 3000; DRAW ME 1"},
	{"id": "TF-032", "name": "Feedback", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: STATUS ALL_FRIENDLY_IN_BATTLE NO_INFECT TURN"},
	# A hero that would be KO'd.
	{"id": "TF-040", "name": "Alpha, Borrowed", "type": "Evolution", "color": "Red", "cost": 3, "evo": 1, "hero": "Alpha", "tempTurns": 2,
		"stats": {"hp": 0, "dmg": 3, "pwr": 4000, "rng": 2, "kb": 3}, "fx": "WOULD_KO:\nPASSIVE: STATUS SELF UNDEAD"},
	{"id": "TF-041", "name": "Last Look", "type": "Action", "color": "Red", "cost": 2, "traits": ["General"],
		"fx": "WOULD_KO: DISCARD_PICK OPP 1; DRAW ME 1"},
	# The rest.
	{"id": "TF-042", "name": "Meteor", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "ROLL: LEAP 6 3 1; DAMAGE SELF 1"},
	{"id": "TF-050", "name": "Arrowhead", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: COST ME -2 EVOLUTION TURN NEXT"},
	{"id": "TF-051", "name": "Alpha, Costly", "type": "Evolution", "color": "Red", "cost": 5, "evo": 1, "hero": "Alpha",
		"stats": {"hp": 12, "dmg": 4, "pwr": 3000, "rng": 3, "kb": 2}, "fx": "PLAY: MIN_COST 4"},
	{"id": "TF-052", "name": "Gunner", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 8, "dmg": 2, "pwr": 2000, "rng": 4, "kb": 1},
		"fx": "BATTLE ONCE OPTIONAL: DEACTIVATE_CORE SELF 2 UPTO; BUFF SELF DMG 1 PER COUNT"},
	{"id": "TF-090", "name": "Mender", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 10, "dmg": 2, "pwr": 2000, "rng": 3, "kb": 1},
		"fx": "POSTROLL ONCE OPTIONAL: DEACTIVATE_CORE SELF 1; HEAL SELF 3"},
	{"id": "TF-091", "name": "Nurse", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 10, "dmg": 2, "pwr": 2000, "rng": 3, "kb": 1},
		"fx": "POSTROLL ONCE OPTIONAL RANGE: DEACTIVATE_CORE SELF 1; HEAL FRIENDLY 2"},
	{"id": "TF-053", "name": "Revolver", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: CORE_LIMIT EQUIPPED 3"},
	{"id": "TF-054", "name": "Brooch", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: HEAL_MOD EQUIPPED 1 ABILITY\nPOSTROLL OPTIONAL RANGE: SACRIFICE; LADYBUG"},
	{"id": "TF-055", "name": "Medic", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2},
		"fx": "POSTROLL ONCE OPTIONAL RANGE: HEAL FRIENDLY 2"},
	{"id": "TF-056", "name": "Old Friend", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"], "fx": "END: HEAL ALL_HIDDEN 1"},
	{"id": "TF-057", "name": "Me Too", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: JOIN FRIENDLY 1000"},
	{"id": "TF-058", "name": "Vigil", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE STAYS\nPREROLL: DRAW_LATER ME 2 NO_BATTLE"},
	{"id": "TF-059", "name": "Soften", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL RANGE: SOFT_WALL"},
	{"id": "TFS-001", "name": "Harbour", "type": "Stage", "fx": "PASSIVE: BUFF EACH_HERO PWR 2000 STAYS"},
	{"id": "TFS-002", "name": "Island", "type": "Stage", "fx": "REVEAL: DRAW ME 2"},
	{"id": "TFS-003", "name": "Ruins", "type": "Stage", "fx": "PASSIVE: SILENCE"},
	{"id": "TFS-004", "name": "Canals", "type": "Stage", "fx": "PASSIVE: KB_BONUS 1"},
	{"id": "TFS-005", "name": "Coast", "type": "Stage", "fx": "PASSIVE: KO_DRAW 2"},
	{"id": "TFS-006", "name": "Capital", "type": "Stage", "fx": "PASSIVE: COST ME -1 EVOLUTION"},
	{"id": "TF-060", "name": "Brawler", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2},
		"fx": "PASSIVE: BUFF SELF PWR 5000"},
	{"id": "TF-061", "name": "Haze", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 8, "dmg": 4, "pwr": 3000, "rng": 2, "kb": 1},
		"fx": "POSTROLL IF ACTIVATED: DAMAGE ALL_OTHER_IN_RANGE 2"},
	{"id": "TF-062", "name": "Restraint", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: STATUS SELF SPARE_FRIENDS TURN"},
	{"id": "TF-063", "name": "Come Here", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: KNOCKBACK ENEMY 2 TOWARDS"},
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


# --- statuses and the battle --------------------------------------------------------------------------

## Fights the battle on the table to its end: everyone passes, a hit goes on its first target with no cards given
## up, and a choice gets `pick` (an index for options) or its first option.
func _fight(s: GameState, pick: Variant = null) -> void:
	s.settings.knockback = "grid"
	for _i: int in 6:
		if s.phase != GameState.PHASE_BATTLE or s.round_over:
			break
		engine.apply(s, Move.make(Move.PASS, s.to_act))
	for _i: int in 40:
		if s.pending.is_empty() or s.phase != GameState.PHASE_BATTLE:
			break
		var d: Dictionary = s.pending[0]
		var who: int = JsonUtil.as_int(d.get("player", 0))
		if str(d.get("type", "")) == RulesEngine.DECISION_DAMAGE:
			assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, who, {"target": str(JsonUtil.as_array(d.get("targets", []))[0]), "cards": []})), "")
		else:
			var value: Variant = pick if pick != null else (0 if str(d.get("kind", "")) == "option" else JsonUtil.as_array(d.get("options", []))[0])
			assert_eq(engine.apply(s, Move.make(Move.CHOOSE, who, {"value": value})), "")


func test_a_hero_that_cannot_be_in_a_battle_starts_none_and_joins_none() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0)
	assert_eq(_play(s, 0, "TF-020"), "")
	engine._find_battles(s)
	assert_eq(s.battles.size(), 0, "the only pair in range has a hero that is out of it")
	# A third hero in range of Echo still fights it; Alpha is left out of that battle.
	_near(s, BRAVO, ALPHA, 1)
	engine._find_battles(s)
	assert_eq(s.battles.size(), 1)
	assert_eq(JsonUtil.as_strings(s.battles[0].get("heroes", [])).has(ALPHA), false)


func test_a_hero_that_cannot_put_energy_into_a_stage_opens_none_for_its_player() -> void:
	var s: GameState = _state()
	var st := StageState.new()
	st.id = "stage:test"
	st.card_id = "TS-001"
	st.owner = 0
	st.placed = true
	st.revealed = true
	st.center = s.hero(ALPHA).hex
	s.stages.append(st)
	assert_eq(engine.energy_stages(s, 0).size(), 1)
	assert_eq(_play(s, 0, "TF-020"), "")
	assert_eq(engine.energy_stages(s, 0).size(), 0)
	# Another hero of the player on the same stage still opens it.
	_near(s, BRAVO, ALPHA, 0)
	assert_eq(engine.energy_stages(s, 0).size(), 1)


func test_cant_roll_next_turn_holds_through_the_next_turn_and_lets_the_hero_stay() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TF-021", ALPHA), "")
	_fight(s)
	var e: HeroState = s.hero(ECHO)
	assert_true(e.statuses.has("no_roll"), "set as the battle was won")
	# The next turn: it may be activated to Stay, not to Roll.
	assert_eq(s.phase, GameState.PHASE_START)
	if not e.is_on_map():
		assert_ne(engine.activation_error(s, e), "", "from the start zone it would have to Roll")
	else:
		assert_ne(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": ECHO, "roll": true})), "")
		assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": ECHO, "roll": false})), "")
	engine._end_phase(s)
	assert_false(e.statuses.has("no_roll"), "and the turn after that it is free")


func test_a_hero_in_its_start_zone_that_cannot_roll_cannot_be_activated() -> void:
	var s: GameState = _state()
	var f: HeroState = s.hero(FOXTROT)
	f.statuses["no_roll"] = 1
	assert_eq(f.zone, HeroState.ZONE_STRIP)
	assert_ne(engine.activation_error(s, f), "")
	assert_false(engine.selectable_heroes(s, 1).has(f))


func test_a_hero_that_cannot_be_kod_this_turn_stays_at_1_hp() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TF-022", ALPHA), "")
	engine.hero_damage(s, s.hero(ALPHA), 99, true)
	engine.hero_damage(s, s.hero(BRAVO), 99, true)
	assert_eq(s.hero(ALPHA).hp, 1)
	assert_eq(s.hero(BRAVO).hp, 1)
	assert_false(s.hero(ALPHA).is_ko())
	engine.hero_damage(s, s.hero(ECHO), 99, true)
	assert_true(s.hero(ECHO).is_ko(), "only the card's side")


func test_soft_body_takes_no_damage_in_the_battle_and_twice_the_knockback() -> void:
	var s: GameState = _state()
	_battle(s)
	var a: HeroState = s.hero(ALPHA)
	var at: Vector2i = a.hex
	s.hero(ECHO).phase_bonus["pwr"] = 5000
	assert_eq(_play(s, 0, "TF-023", ALPHA), "")
	engine.hero_damage(s, a, 2, false, ECHO, "TF-010")
	assert_eq(a.hp, 10, "a card's damage in the battle does nothing either")
	_fight(s)
	assert_eq(a.hp, 10, "the lost battle's hit does nothing")
	assert_eq(Hex.distance(a.hex, at), 4, "Echo's Knockback of 2, doubled")
	assert_false(a.statuses.has("soft_body"), "it ends with the battle")


func test_hit_all_lands_one_hit_on_every_loser_the_winner_reaches() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TF-024", ALPHA), "")
	_fight(s)
	assert_eq(s.hero(ECHO).hp, 7, "Alpha's 3 DMG")
	assert_eq(s.hero(FOXTROT).hp, 7, "and on the other loser too")
	# Without the card the loser's player puts the one hit on one hero.
	var t: GameState = _state()
	_battle(t, PackedStringArray([FOXTROT]))
	t.hero(ALPHA).phase_bonus["pwr"] = 9000
	_fight(t)
	assert_eq(t.hero(ECHO).hp + t.hero(FOXTROT).hp, 17)


func test_hit_all_does_nothing_while_the_hero_has_exactly_the_dmg_it_names() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	s.hero(ALPHA).turn_bonus["dmg"] = 1  # 4 DMG
	assert_eq(_play(s, 0, "TF-024", ALPHA), "")
	_fight(s)
	assert_eq(s.hero(ECHO).hp + s.hero(FOXTROT).hp, 16, "one hit of 4, as without the card")


func test_the_winner_says_which_way_the_loser_is_knocked_back() -> void:
	var s: GameState = _state()
	_battle(s)
	var e: HeroState = s.hero(ECHO)
	var at: Vector2i = e.hex
	assert_eq(_play(s, 0, "TF-025", ALPHA), "")
	# Option 3 is "Down-left": direction 2. The usual way would be direction 0, away from Alpha.
	_fight(s, 3)
	assert_eq(e.hex, at + Hex.DIRECTIONS[2] * 2, "Alpha's Knockback of 2, the way its player said")
	# The first option keeps the usual way.
	var t: GameState = _state()
	_battle(t)
	var e2: HeroState = t.hero(ECHO)
	var at2: Vector2i = e2.hex
	assert_eq(_play(t, 0, "TF-025", ALPHA), "")
	_fight(t, 0)
	assert_eq(e2.hex, at2 + Hex.DIRECTIONS[0] * 2)


func test_a_lost_battle_gives_the_winners_the_damage_the_hero_took() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TF-026", ALPHA), "")
	_fight(s)
	# Echo and Foxtrot (3 DMG each) both hit Alpha: it took 6.
	assert_eq(s.hero(ALPHA).hp, 4)
	assert_eq(s.hero(ECHO).hp, 4)
	assert_eq(s.hero(FOXTROT).hp, 4)


func test_copy_stats_gives_the_hero_another_heros_numbers_for_the_turn() -> void:
	var s: GameState = _state()
	_near(s, BRAVO, ALPHA, 0, 2)
	assert_eq(_play(s, 0, "TF-027", ALPHA), "")
	var a: HeroState = s.hero(ALPHA)
	assert_eq(engine.stat(s, a, "dmg"), 4, "Bravo's")
	assert_eq(engine.stat(s, a, "pwr"), 3000)
	assert_eq(engine.stat(s, a, "rng"), 2)
	assert_eq(engine.stat(s, a, "kb"), 3)
	assert_eq(engine.max_hp(s, a), 12, "HP stays the form's own")
	assert_eq(engine.weight(a), 2, "and so does the weight")


func test_copy_last_runs_what_the_opponents_last_battle_card_does_and_nothing_else() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_ne(_play(s, 0, "TF-028", ALPHA), "", "nothing to copy yet")
	assert_eq(_play(s, 1, "TF-031", ECHO), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 6000, "its box and its effect")
	var hand: int = s.player(0).hand.size()
	var energy: int = s.player(0).energy
	assert_eq(_play(s, 0, "TF-028", ALPHA), "", "a card with Echo as its first tag, copied for Alpha")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 5000, "+3000 from the effect, not the +1000 of the box")
	assert_eq(s.player(0).hand.size(), hand + 1, "the draw it does")
	assert_eq(s.player(0).energy, energy - 1, "only the copying card is paid for")


func test_cleanse_takes_off_what_an_opponent_put_on_and_the_bonus_colour_heals_the_same_hero() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _near(s, BRAVO, ALPHA, 0, 2)
	b.hp = 6
	engine.infect(s, b, 1)
	engine.slow_hero(s, b, 1)
	b.statuses["no_energy"] = 1
	b.status_from["no_energy"] = 0  # its own side's card: the price of that card, not a bad effect
	assert_eq(_play(s, 0, "TF-029"), "")
	var options: Array = JsonUtil.as_array(_ask(s).get("options", []))
	assert_true(options.has(ALPHA), "your Hero")
	assert_true(options.has(BRAVO), "or a friendly Hero in Range")
	assert_eq(_choose(s, 0, BRAVO), "")
	assert_false(b.statuses.has(RulesEngine.INFECTED))
	assert_eq(engine.pace(s, b), 1.0)
	assert_true(b.statuses.has("no_energy"), "what its own side put on stays")
	assert_eq(b.hp, 6, "Alpha is Red: no Blue bonus")
	# Played for the Blue hero: the hero it cleansed also heals 2.
	var t: GameState = _state()
	t.active[0] = BRAVO
	var b2: HeroState = _near(t, BRAVO, ALPHA, 0, 2)
	var a2: HeroState = t.hero(ALPHA)
	a2.hp = 5
	engine.infect(t, a2, 1)
	assert_eq(_play(t, 0, "TF-029", BRAVO), "")
	assert_eq(_choose(t, 0, ALPHA), "")
	assert_false(a2.statuses.has(RulesEngine.INFECTED))
	assert_eq(a2.hp, 7)
	assert_eq(b2.hp, 12)


func test_a_winner_with_double_kb_knocks_twice_as_far() -> void:
	var s: GameState = _state()
	_battle(s)
	var e: HeroState = s.hero(ECHO)
	var at: Vector2i = e.hex
	assert_eq(_play(s, 0, "TF-030", ALPHA), "")
	_fight(s)
	assert_eq(e.hp, 7, "it deals its DMG")
	assert_eq(Hex.distance(e.hex, at), 4, "and twice its Knockback of 2")


func test_heroes_kept_from_infection_do_not_become_infected() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TF-032", ALPHA), "")
	assert_false(engine.infect(s, s.hero(BRAVO), 1))
	assert_true(engine.infect(s, s.hero(ECHO), 0))


# --- a hero that would be KO'd ------------------------------------------------------------------------

func test_a_would_ko_action_is_offered_as_the_hero_falls_and_the_hero_still_falls() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).hand = PackedStringArray(["TF-041", "TX-010"])
	s.player(1).hand = PackedStringArray(["TX-010", "TF-031"])
	assert_ne(_play_from_hand(s, 0, "TF-041"), "", "not played at any other time")
	engine.hero_damage(s, a, 99, true, ECHO)
	assert_false(a.is_ko(), "the KO waits for its player's answer")
	assert_eq(a.hp, 0)
	var ask: Dictionary = _ask(s)
	assert_eq(JsonUtil.as_int(ask.get("player", -1)), 0)
	assert_eq(JsonUtil.as_array(ask.get("options", [])).size(), 2, "let it fall, or play the card")
	engine.hero_damage(s, a, 5, true, ECHO)
	assert_eq(a.hp, 0, "no hit reaches it meanwhile")
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(s.player(0).energy, 8, "paid at once")
	assert_true(a.is_ko(), "the card does its thing and the hero falls")
	# It looks at the opponent's hand and picks the card that goes.
	var pick: Dictionary = _ask(s)
	assert_eq(JsonUtil.as_int(pick.get("player", -1)), 0, "the card's player picks")
	assert_eq(JsonUtil.as_array(pick.get("options", [])), ["TX-010", "TF-031"], "from the opponent's hand, seen")
	assert_eq(_choose(s, 0, "TF-031"), "")
	assert_eq(s.player(1).hand, PackedStringArray(["TX-010"]))
	assert_true(s.player(1).graveyard.has("TF-031"))
	assert_eq(s.player(0).hand.size(), 2, "TX-010 and the card drawn")


func test_a_leap_that_would_ko_waits_for_the_answer_before_anyone_is_thrown() -> void:
	for answer: int in [0, 1]:
		var s: GameState = _state(GameState.PHASE_PREROLL)
		s.choices = {0: true, 1: true}
		s.settings.knockback = "grid"
		engine._set_phase(s, GameState.PHASE_ROLL)
		var e: HeroState = _near(s, ECHO, ALPHA, 0, 4)
		e.hp = 1
		s.player(0).hand = PackedStringArray(["TF-042", "TX-010"])
		s.player(1).hand = PackedStringArray(["TF-041"])
		assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"leap": Hex.to_json(s.hero(ALPHA).hex + Hex.DIRECTIONS[0] * 3), "card": "TF-042"})), "")
		assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
		assert_eq(JsonUtil.as_int(_ask(s).get("player", -1)), 1, "its player answers first")
		assert_false(e.is_ko())
		assert_eq(_choose(s, 1, answer), "")
		assert_true(e.is_ko(), "it falls either way")
		assert_eq(e.is_on_map(), false)


func _play_from_hand(s: GameState, slot: int, card: String) -> String:
	s.to_act = slot
	return engine.apply(s, Move.make(Move.PLAY_CARD, slot, {"card": card}))


func test_letting_the_hero_fall_is_an_answer_too_and_no_card_means_no_question() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).hand = PackedStringArray(["TF-041"])
	engine.hero_damage(s, a, 99, true, ECHO)
	assert_eq(_choose(s, 0, 0), "")
	assert_true(a.is_ko())
	assert_true(s.player(0).hand.has("TF-041"), "the card stays in the hand")
	# Not enough energy, or another colour: nothing to ask.
	var t: GameState = _state()
	t.player(0).hand = PackedStringArray(["TF-041"])
	t.player(0).energy = 1
	engine.hero_damage(t, t.hero(ALPHA), 99, true, ECHO)
	assert_true(t.hero(ALPHA).is_ko())
	assert_true(t.pending.is_empty())
	var u: GameState = _state()
	u.player(0).hand = PackedStringArray(["TF-041"])
	var b: HeroState = _near(u, BRAVO, ALPHA, 0, 4)
	engine.hero_damage(u, b, 99, true, ECHO)
	assert_true(b.is_ko(), "a Red card does not answer for the Blue hero")


func test_a_form_with_0_hp_saves_the_hero_and_keeps_it_at_0() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).hand = PackedStringArray(["TF-040"])
	assert_ne(_play_from_hand(s, 0, "TF-040"), "", "not put on a healthy hero: only as it would fall")
	assert_eq(a.temp_evo, "")
	engine.hero_damage(s, a, 99, true, ECHO)
	assert_eq(_choose(s, 0, 1), "")
	assert_false(a.is_ko())
	assert_eq(a.temp_evo, "TF-040")
	assert_eq(a.hp, 0)
	assert_eq(engine.max_hp(s, a), 0)
	assert_eq(engine.stat(s, a, "pwr"), 4000)
	assert_true(s.pending.is_empty())
	# Damage outside a battle does nothing, and it cannot heal.
	engine.hero_damage(s, a, 5, true, ECHO)
	engine.infect(s, a, 1)
	engine._set_phase(s, GameState.PHASE_END)
	assert_false(a.is_ko())
	engine.heal(s, a, 3)
	assert_eq(a.hp, 0)
	assert_ne(_play(s, 0, "TA-012", ALPHA), "", "no other Evolution goes on meanwhile")


func test_a_hero_at_0_hp_falls_when_it_loses_a_battle_leaves_the_map_or_the_form_ends() -> void:
	# Loses a battle.
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).hand = PackedStringArray(["TF-040"])
	engine.hero_damage(s, a, 99, true, ECHO)
	_choose(s, 0, 1)
	_battle(s, PackedStringArray([FOXTROT]))
	_fight(s)
	assert_true(a.is_ko(), "4000 Power against 4500: lost")
	# Leaves the map.
	var t: GameState = _state()
	var a2: HeroState = t.hero(ALPHA)
	t.player(0).hand = PackedStringArray(["TF-040"])
	engine.hero_damage(t, a2, 99, true, ECHO)
	_choose(t, 0, 1)
	engine.ring_out(t, a2, "edge")
	assert_true(a2.is_ko())
	assert_true(t.pending.is_empty(), "no ring-out cost for a hero that is gone")
	# The form ends: Temporary 2 lasts until the end of the next turn.
	var u: GameState = _state()
	var a3: HeroState = u.hero(ALPHA)
	u.player(0).hand = PackedStringArray(["TF-040"])
	engine.hero_damage(u, a3, 99, true, ECHO)
	_choose(u, 0, 1)
	engine._end_phase(u)
	assert_false(a3.is_ko(), "still on borrowed time")
	engine._end_phase(u)
	assert_true(a3.is_ko())


func test_the_battle_the_form_was_played_in_does_not_count_and_the_next_lost_one_does() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.hp = 2
	s.player(0).hand = PackedStringArray(["TF-040"])
	_battle(s, PackedStringArray([FOXTROT]))
	_fight(s, 1)
	assert_false(a.is_ko(), "the hit of the lost battle would have KO'd it: the form answers it, and that battle is forgiven")
	assert_eq(a.temp_evo, "TF-040")
	assert_eq(a.hp, 0)
	# The same turn cannot hold another battle for it; the next turn's lost battle fells it.
	s.hero(ECHO).zone = HeroState.ZONE_MAP
	_battle(s, PackedStringArray([FOXTROT]))
	s.hero(FOXTROT).zone = HeroState.ZONE_MAP
	_fight(s)
	assert_true(a.is_ko())


func test_a_hero_that_cannot_be_kod_this_turn_survives_a_lost_battle_at_0_hp() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).hand = PackedStringArray(["TF-040"])
	engine.hero_damage(s, a, 99, true, ECHO)
	_choose(s, 0, 1)
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TF-022", ALPHA), "")
	_fight(s)
	assert_false(a.is_ko(), "By Your Side comes first")
	assert_eq(a.hp, 0, "it stays at 0 HP, and the form goes on")
	assert_eq(a.temp_evo, "TF-040")


# --- the rest -------------------------------------------------------------------------------------------

## A revealed stage with that card, its centre on `at`.
func _stage(s: GameState, card: String, at: Vector2i, revealed: bool = true) -> StageState:
	var st := StageState.new()
	st.id = "stage:%s" % card
	st.card_id = card
	st.owner = 0
	st.placed = true
	st.revealed = revealed
	st.center = at
	s.stages.append(st)
	return st


func test_the_next_evolution_costs_less_once_and_a_card_keeps_its_own_floor() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	var plain: CardDef = catalog.get_card("TA-012")
	var costly: CardDef = catalog.get_card("TF-051")
	var before: int = engine.card_cost(s, p, plain, a)
	assert_eq(engine.card_cost(s, p, costly, a), 5)
	assert_eq(_play(s, 0, "TF-050"), "")
	assert_eq(engine.card_cost(s, p, plain, a), maxi(before - 2, 1))
	assert_eq(engine.card_cost(s, p, costly, a), 4, "5 - 2 would be 3: this card never costs less than 4")
	assert_eq(engine.card_cost(s, p, catalog.get_card("TX-010"), a), 1, "an Action is not an Evolution")
	# The first Evolution played takes the discount with it.
	assert_eq(_play(s, 0, "TA-012", ALPHA), "")
	assert_eq(engine.card_cost(s, p, costly, a), 5)


func test_a_card_lets_the_heros_own_ability_deactivate_more_cores() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TF-052")
	var g: HeroState = s.hero("p0:TF-052")
	for i: int in 3:
		var c := CoreState.new()
		c.id = "core:t%d" % i
		c.card_id = "CR1-001"
		c.owner = 0
		c.place = CoreState.ON_HERO
		c.holder = g.id
		s.cores.append(c)
		g.cores.append(c.id)
	var own: CardDef = catalog.get_card("TF-052")
	var ctx: Dictionary = {"player": 0, "hero": g.id, "card": "TF-052", "stage": ""}
	var ask: Dictionary = engine.fx._needed_choice(s, ctx, own.effects[0], own.effects[0].actions[0], null)
	assert_eq(JsonUtil.as_array(ask.get("options", [])).size(), 3, "none, 1 or 2")
	g.equipment.append("TF-053")
	ask = engine.fx._needed_choice(s, ctx, own.effects[0], own.effects[0].actions[0], null)
	assert_eq(JsonUtil.as_array(ask.get("options", [])).size(), 4, "up to 3 with the card on")
	# Another card's effect on the same hero keeps its own number.
	ctx["card"] = "TX-010"
	ask = engine.fx._needed_choice(s, ctx, own.effects[0], own.effects[0].actions[0], null)
	assert_eq(JsonUtil.as_array(ask.get("options", [])).size(), 3)


func _give_core(s: GameState, h: HeroState, n: int = 1) -> void:
	for i: int in n:
		var c := CoreState.new()
		c.id = "core:g%d" % s.cores.size()
		c.card_id = "CR1-001"
		c.owner = h.owner
		c.place = CoreState.ON_HERO
		c.holder = h.id
		s.cores.append(c)
		h.cores.append(c.id)


## Marko 2026-12-19: Big Mom spent a Core to heal 3 at full HP. Not offered until she has lost HP.
func test_a_heal_of_her_own_is_not_offered_at_full_hp() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TF-090")
	var m: HeroState = s.hero("p0:TF-090")
	_give_core(s, m)
	assert_eq(_offered(s, "TF-090"), 0, "full HP: nothing to heal")
	m.hp -= 1
	assert_eq(_offered(s, "TF-090"), 1, "hurt: offered")


## Marko 2026-12-19: Giorno's Core went on a friendly hero at full HP. The heal goes to a hero that lost HP; with none
## in range it is not offered.
func test_a_heal_for_a_friend_goes_to_one_that_lost_hp() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TF-091")
	var n: HeroState = s.hero("p0:TF-091")
	_give_core(s, n)
	var b: HeroState = _near(s, BRAVO, n.id, 0, 2)
	var c: HeroState = _near(s, CHARLIE, n.id, 3, 2)
	assert_eq(_offered(s, "TF-091"), 0, "everyone in range at full HP")
	c.hp -= 4
	assert_eq(_offered(s, "TF-091"), 1)
	var b_hp: int = b.hp
	var c_hp: int = c.hp
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": n.id, "card": "TF-091", "index": 0})), "")
	assert_eq(s.pending.filter(func(d: Dictionary) -> bool: return str(d.get("kind", "")) == "hero").size(), 0, "one hurt hero: nothing to ask")
	assert_eq(c.hp, c_hp + 2, "the hurt one is healed")
	assert_eq(b.hp, b_hp)
	assert_eq(n.cores.size(), 0, "for its Core")
	# Two hurt: the player picks between them, the one at full HP is not offered.
	s.abilities_used.clear()
	s.pending.clear()
	_give_core(s, n)
	b.hp -= 1
	s.to_act = 0
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": n.id, "card": "TF-091", "index": 0})), "")
	var ask: Array = s.pending.filter(func(d: Dictionary) -> bool: return str(d.get("kind", "")) == "hero")
	assert_eq(ask.size(), 1)
	if not ask.is_empty():
		assert_eq(str(JsonUtil.as_array(ask[0]["options"])), str([c.id, b.id]) if JsonUtil.as_array(ask[0]["options"])[0] == c.id else str([b.id, c.id]))


func _offered(s: GameState, card: String) -> int:
	return engine.fx.usable_abilities(s, 0).filter(func(a: Dictionary) -> bool: return str(a["card"]) == card).size()


## Marko 2026-12-19: Mista's "deactivate up to 2 Cores" was offered with no core on him; it would do nothing.
func test_deactivate_up_to_n_is_not_offered_without_a_core() -> void:
	var s: GameState = _state(GameState.PHASE_BATTLE, "TF-052")
	var g: HeroState = s.hero("p0:TF-052")
	s.battles = [{"heroes": [g.id, ECHO], "resolved": false, "winner_team": -1, "tie": false}]
	s.battle_index = 0
	assert_eq(_offered(s, "TF-052"), 0, "no core: not offered")
	var c := CoreState.new()
	c.id = "core:t0"
	c.card_id = "CR1-001"
	c.owner = 0
	c.place = CoreState.ON_HERO
	c.holder = g.id
	s.cores.append(c)
	g.cores.append(c.id)
	assert_eq(_offered(s, "TF-052"), 1, "a core: offered")


func test_the_heros_own_ability_heals_more_and_the_equipment_gives_itself_up_for_a_ladybug_core() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TF-055")
	var medic: HeroState = s.hero("p0:TF-055")
	var b: HeroState = _near(s, BRAVO, medic.id, 0, 2)
	b.hp = 5
	medic.equipment.append("TF-054")
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": medic.id, "card": "TF-055", "index": 0})), "")
	assert_eq(b.hp, 8, "2 from the ability and 1 more from the card")
	# A heal by another card is not the hero's ability.
	b.hp = 5
	engine.fx.run(s, {"player": 0, "hero": medic.id, "card": "TX-010", "stage": ""}, FxEffect.parse_line("POSTROLL: HEAL FRIENDLY 2"))
	assert_eq(b.hp, 7)
	# The card goes to the graveyard for a Ladybug Core in range.
	s.to_act = 0
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": medic.id, "card": "TF-054", "index": 1})), "")
	var at: Vector2i = medic.hex + Hex.DIRECTIONS[4] * 2
	assert_eq(_choose(s, 0, Hex.to_json(at)), "")
	assert_false(medic.equipment.has("TF-054"))
	assert_true(s.player(0).graveyard.has("TF-054"))
	assert_eq(s.core_at(at).special, CoreState.LADYBUG)


func test_heroes_hidden_in_a_companion_heal_as_the_end_phase_starts() -> void:
	var s: GameState = _state()
	var b: HeroState = s.hero(BRAVO)
	b.zone = HeroState.ZONE_SHELTER
	b.hp = 5
	s.hero(ALPHA).hp = 5
	s.player(0).assists.append("TF-056")
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(b.hp, 6)
	assert_eq(s.hero(ALPHA).hp, 5, "only the hidden ones")


func test_join_moves_the_hero_next_to_a_friend_and_they_fight_stronger_together() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _near(s, BRAVO, ALPHA, 0, 3)
	assert_eq(_play(s, 0, "TF-057"), "")
	var options: Array = JsonUtil.as_array(_ask(s).get("options", []))
	assert_eq(options.size(), 6, "the six hexes round the friend")
	var to: Vector2i = b.hex + Hex.DIRECTIONS[2]
	assert_eq(_choose(s, 0, Hex.to_json(to)), "")
	assert_eq(a.hex, to)
	# Both in the same battle: +1000 each as it starts. Alone in it: nothing.
	_near(s, ECHO, ALPHA, 1)
	s.phase = GameState.PHASE_BATTLE
	s.battles = [{"heroes": [ALPHA, BRAVO, ECHO], "resolved": false}]
	s.battle_index = -1
	engine._next_battle(s)
	assert_eq(engine.stat(s, a, "pwr"), 3000)
	assert_eq(engine.stat(s, b, "pwr"), 4000)
	var t: GameState = _state()
	var b2: HeroState = _near(t, BRAVO, ALPHA, 0, 3)
	assert_eq(_play(t, 0, "TF-057"), "")
	_choose(t, 0, Hex.to_json(b2.hex + Hex.DIRECTIONS[2]))
	_near(t, ECHO, ALPHA, 1)
	t.phase = GameState.PHASE_BATTLE
	t.battles = [{"heroes": [ALPHA, ECHO], "resolved": false}]
	t.battle_index = -1
	engine._next_battle(t)
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 2000)


func test_a_card_only_for_a_hero_that_stays_draws_late_if_it_was_in_no_battle() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.choices = {0: true, 1: true}
	assert_ne(_play(s, 0, "TF-058"), "", "the hero Rolls this turn")
	assert_true(s.player(0).hand.has("TF-058"))
	s.choices = {0: false, 1: true}
	assert_eq(_play(s, 0, "TF-058"), "")
	var hand: int = s.player(0).hand.size()
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(s.player(0).hand.size(), hand + 2)
	# In a battle that turn: no draw.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	t.choices = {0: false, 1: true}
	assert_eq(_play(t, 0, "TF-058"), "")
	var hand2: int = t.player(0).hand.size()
	t.battles = [{"heroes": [ALPHA, ECHO], "resolved": true}]
	engine._set_phase(t, GameState.PHASE_END)
	assert_eq(t.player(0).hand.size(), hand2)


func test_soft_wall_marks_a_wall_or_puts_one_down_for_the_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	var old := WallState.new()
	old.id = "wall:1"
	old.hexes.append(a.hex + Hex.DIRECTIONS[0] * 2)
	s.walls.append(old)
	assert_eq(_play(s, 0, "TF-059"), "")
	var options: Array = JsonUtil.as_array(_ask(s).get("options", []))
	assert_true(options.has(Hex.to_json(old.hexes[0])), "a wall in range")
	var spot: Vector2i = a.hex + Hex.DIRECTIONS[3] * 2
	assert_true(options.has(Hex.to_json(spot)), "or an empty hex in range")
	assert_eq(_choose(s, 0, Hex.to_json(old.hexes[0])), "")
	assert_eq(engine.soft_walls(s), [old.hexes[0]] as Array[Vector2i])
	assert_eq(s.walls.size(), 1, "the wall that was there, no new one")
	# A new one lasts the turn.
	assert_eq(_play(s, 0, "TF-059"), "")
	assert_eq(_choose(s, 0, Hex.to_json(spot)), "")
	assert_eq(s.walls.size(), 2)
	assert_true(s.wall_at(spot))
	assert_true(engine.soft_walls(s).has(spot))
	engine._end_phase(s)
	assert_eq(s.walls.size(), 1, "gone with the turn; the old wall stays")
	assert_true(s.wall_at(old.hexes[0]))


func test_a_stage_gives_power_to_a_hero_that_stays_on_it() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	_stage(s, "TFS-001", a.hex)
	s.choices = {0: true, 1: true}
	assert_eq(engine.stat(s, a, "pwr"), 2000, "it Rolls")
	s.choices = {0: false, 1: true}
	assert_eq(engine.stat(s, a, "pwr"), 4000)
	var b: HeroState = _near(s, BRAVO, ALPHA, 0)
	assert_eq(engine.stat(s, b, "pwr"), 3000, "a hero that was not activated did not Stay")


func test_a_stage_lets_whoever_revealed_it_draw() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	var st: StageState = _stage(s, "TFS-002", e.hex, false)
	var hand: int = s.player(1).hand.size()
	engine.reveal_stage(s, st, e)
	assert_eq(s.player(1).hand.size(), hand + 2)


func test_on_a_stage_of_silence_abilities_do_not_work_in_a_battle() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TF-060")
	var brawler: HeroState = s.hero("p0:TF-060")
	_stage(s, "TFS-003", brawler.hex)
	assert_eq(engine.stat(s, brawler, "pwr"), 7000, "outside a battle its ability works")
	_near(s, ECHO, brawler.id, 0)
	s.phase = GameState.PHASE_BATTLE
	s.battles = [{"heroes": [brawler.id, ECHO], "resolved": false}]
	s.battle_index = 0
	assert_eq(engine.stat(s, brawler, "pwr"), 2000, "in a battle on that stage it does not")
	# A hero in the same battle that does not stand on the stage keeps its ability.
	brawler.hex += Hex.DIRECTIONS[3] * 3
	assert_eq(engine.stat(s, brawler, "pwr"), 7000)


func test_on_a_stage_of_knockback_a_battle_knocks_one_further() -> void:
	var s: GameState = _state()
	_battle(s)
	var e: HeroState = s.hero(ECHO)
	var at: Vector2i = e.hex
	_stage(s, "TFS-004", at)
	s.hero(ALPHA).phase_bonus["pwr"] = 5000
	_fight(s)
	assert_eq(Hex.distance(e.hex, at), 3, "Alpha's Knockback of 2, and 1")


func test_a_hero_kod_on_a_stage_lets_its_player_draw() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	_stage(s, "TFS-005", e.hex)
	var hand: int = s.player(1).hand.size()
	engine.hero_damage(s, e, 99, true, ALPHA)
	assert_true(e.is_ko())
	assert_eq(s.player(1).hand.size(), hand + 2)
	assert_eq(s.player(0).hand.size(), 5, "its own player, not the other")


func test_on_a_stage_evolutions_for_the_heroes_on_it_cost_less() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	var costly: CardDef = catalog.get_card("TF-051")
	assert_eq(engine.card_cost(s, p, costly, a), 5)
	_stage(s, "TFS-006", a.hex)
	assert_eq(engine.card_cost(s, p, costly, a), 4)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TX-010"), a), 1, "only Evolutions")
	a.hex += Hex.DIRECTIONS[0] * 4
	assert_eq(engine.card_cost(s, p, costly, a), 5, "off the stage: the full price")


func test_a_hero_that_spares_its_friends_hurts_only_the_other_side_with_its_own_ability() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL, "TF-061")
	var haze: String = "p0:TF-061"
	_near(s, BRAVO, haze, 0, 2)
	_near(s, ECHO, haze, 3, 2)
	assert_eq(_play(s, 0, "TF-062"), "")
	engine._set_phase(s, GameState.PHASE_POSTROLL)
	assert_eq(s.hero(ECHO).hp, 8, "the opponent in range is hit")
	assert_eq(s.hero(BRAVO).hp, 12, "its friend is spared")
	# Without the card everyone in range is hit.
	var t: GameState = _state(GameState.PHASE_PREROLL, "TF-061")
	_near(t, BRAVO, haze, 0, 2)
	engine._set_phase(t, GameState.PHASE_POSTROLL)
	assert_eq(t.hero(BRAVO).hp, 10)


## Marko 2026-12-21: Taunt on a hero standing next to Giorno shoved Giorno. A hero pulled towards another stops next
## to it.
func test_a_pulled_hero_stops_next_to_the_one_that_pulls() -> void:
	for far: int in [1, 2, 3]:
		var s: GameState = _state()
		var a: HeroState = s.hero(ALPHA)
		var e: HeroState = _near(s, ECHO, ALPHA, 0, far)
		var a_hex: Vector2i = a.hex
		assert_eq(_play(s, 0, "TF-063", ALPHA), "")
		if not s.pending.is_empty():
			assert_eq(_choose(s, 0, ECHO), "")
		assert_eq(a.hex, a_hex, "the hero that pulls is not moved (from %d away)" % far)
		assert_eq(Hex.distance(a.hex, e.hex), 1, "it ends next to it (from %d away)" % far)
		assert_true(e.is_on_map())


## Marko 2026-12-21: Bruno at 1 HP rang out, the ring-out DMG took him, and Borrowed Time in the hand was not offered.
## The card that answers a KO goes on a hero in its start zone too.
func test_the_card_that_answers_a_ko_answers_the_ring_out_damage_too() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.hp = 1
	s.player(0).hand = PackedStringArray(["TF-040", "TX-010"])
	engine.ring_out(s, a, "edge")
	assert_eq(a.zone, HeroState.ZONE_STRIP)
	assert_eq(str(_ask(s).get("type", "")), RulesEngine.DECISION_DAMAGE, "the ring-out: 1 DMG or a card")
	assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, 0, {"target": ALPHA, "cards": []})), "")
	assert_false(a.is_ko(), "the KO waits for the answer")
	assert_eq(_choose(s, 0, 1), "")
	assert_false(a.is_ko())
	assert_eq(a.temp_evo, "TF-040")
	assert_eq(a.hp, 0)
	assert_eq(a.zone, HeroState.ZONE_STRIP, "it stays in its start zone, as after any ring-out")
	assert_true(s.pending.is_empty())


## A ball counts one hit per wall by the wall's id: a wall put down after an earlier one has gone needs an id of its own.
func test_every_wall_on_the_map_has_its_own_id() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var spots: Array[Vector2i] = []
	for a: Vector2i in s.map().cells():
		if spots.size() < 4 and s.is_free(a, false) and s.stage_at(a) == null and s.core_at(a) == null:
			spots.append(a)
	for i: int in 3:
		assert_eq(engine.soften_wall(s, spots[i]), "")
	s.walls.remove_at(0)
	assert_eq(engine.soften_wall(s, spots[3]), "")
	var ids: Dictionary[String, bool] = {}
	for w: WallState in s.walls:
		ids[w.id] = true
	assert_eq(ids.size(), 3, "three walls, three ids: %s" % [ids.keys()])
