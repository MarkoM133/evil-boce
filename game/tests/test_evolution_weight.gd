extends GutTest
## An Evolution may name a weight of its own (GDD 5: "WT is a field on the evolution card too"; built 2026-11-29).
## The hero weighs what the top card over it names, a temporary evolution first, and its own weight when none does.
## From WT 4 on it fills seven hexes.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"   # WT 2
const BRAVO: String = "p0:TA-002"
const PLAIN: String = "TA-012"      # Alpha's first evolution in the fixtures: names no weight

## Test cards on top of the fixtures.
const CARDS: Array = [
	{"id": "TW-012", "name": "Alpha, Heavy", "type": "Evolution", "color": "Red", "cost": 0, "evo": 1, "hero": "Alpha", "wt": 3,
		"stats": {"hp": 12, "dmg": 3, "pwr": 3000, "rng": 3, "kb": 2}, "text": ""},
	{"id": "TW-013", "name": "Alpha, Higher", "type": "Evolution", "color": "Red", "cost": 0, "evo": 2, "hero": "Alpha",
		"stats": {"hp": 13, "dmg": 3, "pwr": 4000, "rng": 3, "kb": 2}, "text": ""},
	{"id": "TW-014", "name": "Alpha, Giant", "type": "Evolution", "color": "Red", "cost": 0, "evo": 1, "hero": "Alpha", "tempTurns": 1, "wt": 4,
		"stats": {"hp": 12, "dmg": 3, "pwr": 5000, "rng": 3, "kb": 2}, "text": ""},
	{"id": "TW-015", "name": "Alpha, Same", "type": "Evolution", "color": "Red", "cost": 0, "evo": 1, "hero": "Alpha", "wt": 2,
		"stats": {"hp": 12, "dmg": 3, "pwr": 3000, "rng": 3, "kb": 2}, "text": ""},
	{"id": "TW-001", "name": "Featherless", "type": "Hero", "color": "Red",
		"stats": {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2}, "text": ""},
]


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(CARDS)
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)


## Alpha activated in the middle of the map, player 1 to act in Postroll with energy.
func _state() -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	var decks: Array = [
		{"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]
	var s: GameState = engine.start_match(settings, decks, 3)
	s.active = {0: ALPHA, 1: "p1:TB-001"}
	var a: HeroState = s.hero(ALPHA)
	a.zone = HeroState.ZONE_MAP
	a.hex = Hex.offset_to_axial(8, 10)
	var e: HeroState = s.hero("p1:TB-001")
	e.zone = HeroState.ZONE_MAP
	e.hex = Hex.offset_to_axial(8, 2)
	s.phase = GameState.PHASE_POSTROLL
	s.to_act = 0
	s.player(0).energy = 10
	return s


func _play(s: GameState, card: String) -> String:
	s.player(0).hand.append(card)
	s.to_act = 0
	return engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": card, "hero": ALPHA}))


func test_a_card_says_whether_it_names_a_weight() -> void:
	assert_true(catalog.get_card("TW-012").wt_set)
	assert_eq(catalog.get_card("TW-012").wt, 3)
	assert_false(catalog.get_card("TW-013").wt_set, "an Evolution that says nothing names none")
	assert_true(catalog.get_card("TW-015").wt_set, "2 written out is a weight named")
	# A hero that says nothing weighs 2.
	assert_eq(catalog.get_card("TW-001").wt, 2)
	# A record carries an Evolution's weight only when it names one.
	assert_eq(JsonUtil.as_int(catalog.get_card("TW-012").to_record().get("wt", 0)), 3)
	assert_false(catalog.get_card("TW-013").to_record().has("wt"))
	assert_false(catalog.get_card(PLAIN).to_record().has("wt"))
	assert_eq(JsonUtil.as_int(catalog.get_card("TA-001").to_record().get("wt", 0)), 2, "a hero's always")


func test_the_hero_weighs_what_the_top_card_over_it_names() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	assert_eq(engine.weight(h), 2)
	assert_eq(_play(s, "TW-012"), "")
	assert_eq(engine.weight(h), 3, "the evolution names 3")
	# The level over it names none: the one under it still counts.
	assert_eq(_play(s, "TW-013"), "")
	assert_eq(engine.weight(h), 3)
	engine.remove_evolution(s, h)
	assert_eq(engine.weight(h), 3)
	engine.remove_evolution(s, h)
	assert_eq(engine.weight(h), 2, "back to its own")
	assert_false(h.big)


func test_an_evolution_that_names_no_weight_leaves_the_heros() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, PLAIN), "")
	assert_eq(engine.weight(h), 2)
	# One that names the hero's own weight changes nothing either.
	var t: GameState = _state()
	assert_eq(_play(t, "TW-015"), "")
	assert_eq(engine.weight(t.hero(ALPHA)), 2)


func test_a_temporary_evolution_is_over_the_others_and_gives_the_weight_back() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	var at: Vector2i = h.hex
	assert_eq(_play(s, "TW-012"), "")
	assert_eq(_play(s, "TW-014"), "")
	assert_eq(engine.weight(h), 4, "the temporary form is on top")
	assert_true(h.big, "from WT 4 on a hero fills seven hexes")
	assert_eq(h.hex, at, "the ring round it was free: it grows where it stands")
	s.turn = h.temp_until
	engine._expire_temp_evolutions(s)
	assert_eq(h.temp_evo, "")
	assert_eq(engine.weight(h), 3, "the evolution under it")
	assert_false(h.big)
	assert_eq(h.hex, at, "shrinking never moves it")


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


func _moved(s: GameState, by: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "moved" and str(e.get("by", "")) == by)


func test_a_hero_that_grows_pushes_the_heroes_in_its_way_out() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	var at: Vector2i = h.hex
	var friend: HeroState = s.hero(BRAVO)
	friend.zone = HeroState.ZONE_MAP
	friend.hex = at + Hex.DIRECTIONS[0]
	var foe: HeroState = s.hero("p1:TB-002")
	foe.zone = HeroState.ZONE_MAP
	foe.hex = at + Hex.DIRECTIONS[3]
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_eq(h.hex, at, "it grows where it stands")
	# Both are out of its seven hexes, each pushed straight away from it.
	assert_eq(friend.hex, at + Hex.DIRECTIONS[0] * 2)
	assert_eq(foe.hex, at + Hex.DIRECTIONS[3] * 2, "an opponent's hero is pushed as well")
	assert_true(s.is_free(h.hex, true, h), "its seven hexes are its own")
	assert_eq(_events(s, "knockback").size(), 2, "a real hit: a knockback of one hex each")
	assert_eq(_moved(s, "pushed").size(), 0)
	assert_eq(_moved(s, "size").size(), 0, "the hero itself did not move")


func test_a_hero_that_grows_at_the_tables_edge_moves_itself() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	h.hex = Hex.offset_to_axial(0, 10)
	assert_false(engine._ring_on_table(s, h.hex), "part of its ring would be off the table")
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_eq(Hex.distance(h.hex, Hex.offset_to_axial(0, 10)), 1, "one hex in")
	assert_true(engine._ring_on_table(s, h.hex))
	assert_eq(_moved(s, "size").size(), 1)


func test_a_hero_that_grows_beside_a_wall_moves_itself_and_then_pushes() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	var at: Vector2i = h.hex
	var wall := WallState.new()
	wall.id = "w1"
	wall.hexes = [at + Hex.DIRECTIONS[0]]
	s.walls.append(wall)
	# A friend stands on the far side from the wall, where the hero will have to go.
	var friend: HeroState = s.hero(BRAVO)
	friend.zone = HeroState.ZONE_MAP
	friend.hex = at + Hex.DIRECTIONS[3] * 2
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_ne(h.hex, at, "the wall is in its ring: the hero moves, the wall stays")
	assert_true(engine._ring_on_table(s, h.hex))
	assert_eq(_moved(s, "size").size(), 1)
	assert_true(s.is_free(h.hex, true, h), "whoever stood where it went was pushed out")
	assert_true(Hex.distance(friend.hex, h.hex) >= 2)


func test_a_hero_that_grows_knocks_a_companion_out_too() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	var c := CompanionState.new()
	c.id = "c1"
	c.owner = 1
	c.hex = h.hex + Hex.DIRECTIONS[1]
	s.companions.append(c)
	assert_eq(_play(s, "TW-014"), "")
	assert_eq(c.hex, h.hex + Hex.DIRECTIONS[1] * 2)
	var pushed: Array = s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "companion_moved")
	assert_eq(pushed.size(), 1)
	assert_eq(str(pushed[0]["why"]), "knockback", "a real knockback of one hex (Marko 2026-12-01)")


func test_a_companion_knocked_back_at_the_tables_edge_is_gone() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	h.hex = Hex.offset_to_axial(1, 10)
	assert_true(engine._ring_on_table(s, h.hex))
	var c := CompanionState.new()
	c.id = "c1"
	c.owner = 1
	for d: int in 6:
		var beside: Vector2i = h.hex + Hex.DIRECTIONS[d]
		if s.map().contains(beside) and not s.map().contains(beside + Hex.DIRECTIONS[d]):
			c.hex = beside
	assert_eq(Hex.distance(c.hex, h.hex), 1)
	s.companions.append(c)
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_eq(s.companions.size(), 0, "knocked off the table: gone")
	assert_eq(_events(s, "companion_fell").size(), 1)


func test_a_companion_the_grid_stops_short_is_put_clear() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	var c := CompanionState.new()
	c.id = "c1"
	c.owner = 1
	c.hex = h.hex + Hex.DIRECTIONS[1]
	s.companions.append(c)
	# A wall right behind it: the knockback cannot move it, so it goes to the nearest free hex.
	var wall := WallState.new()
	wall.id = "w1"
	wall.hexes = [h.hex + Hex.DIRECTIONS[1] * 2]
	s.walls.append(wall)
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_true(Hex.distance(c.hex, h.hex) >= 2, "clear of the seven hexes")


func test_in_the_game_a_companion_in_the_ring_waits_for_the_sim() -> void:
	var s: GameState = _state()
	s.settings.knockback = "physics"
	var h: HeroState = s.hero(ALPHA)
	var c := CompanionState.new()
	c.id = "c1"
	c.owner = 1
	c.hex = h.hex + Hex.DIRECTIONS[1]
	# Its Assist is in play, so it stays on the table when the match goes on.
	c.card_id = "TX-ASSIST"
	s.player(1).assists.append("TX-ASSIST")
	s.companions.append(c)
	assert_eq(_play(s, "TW-014"), "")
	assert_eq(s.pending_knockbacks.size(), 1)
	var k: Dictionary = s.pending_knockbacks[0]
	assert_eq(str(k.get("companion", "")), "c1")
	assert_eq(JsonUtil.as_int(k.get("steps", 0)), 1)
	assert_eq(str(k.get("grown", "")), h.id)
	assert_eq(c.hex, h.hex + Hex.DIRECTIONS[1], "the sim moves it")
	# The sim left it where it was (something held it): it is put clear then.
	assert_eq(engine.apply_knockback(s, RollOutcome.new()), "")
	assert_true(Hex.distance(c.hex, h.hex) >= 2)
	# ...and one the sim took off the table is gone.
	var s2: GameState = _state()
	s2.settings.knockback = "physics"
	var h2: HeroState = s2.hero(ALPHA)
	var c2 := CompanionState.new()
	c2.id = "c1"
	c2.owner = 1
	c2.hex = h2.hex + Hex.DIRECTIONS[1]
	c2.card_id = "TX-ASSIST"
	s2.player(1).assists.append("TX-ASSIST")
	s2.companions.append(c2)
	assert_eq(_play(s2, "TW-014"), "")
	var out := RollOutcome.new()
	var r := RollResult.new()
	r.ball_id = "c1"
	r.ring_out = true
	out.results.append(r)
	assert_eq(engine.apply_knockback(s2, out), "")
	assert_eq(s2.companions.size(), 0)
	assert_eq(_events(s2, "companion_fell").size(), 1, "off the table, with its Assist")
	assert_false(s2.player(1).assists.has("TX-ASSIST"))


func test_a_hero_knocked_back_at_the_tables_edge_leaves_the_table() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	h.hex = Hex.offset_to_axial(1, 10)
	assert_true(engine._ring_on_table(s, h.hex), "its seven hexes are on the table: it grows where it stands")
	# An opponent's hero on the last hex of the table, right beside it.
	var foe: HeroState = s.hero("p1:TB-002")
	foe.zone = HeroState.ZONE_MAP
	for d: int in 6:
		var beside: Vector2i = h.hex + Hex.DIRECTIONS[d]
		if s.map().contains(beside) and not s.map().contains(beside + Hex.DIRECTIONS[d]):
			foe.hex = beside
	assert_eq(Hex.distance(foe.hex, h.hex), 1)
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_eq(foe.zone, HeroState.ZONE_STRIP, "knocked off the table")
	assert_eq(_events(s, "ring_out").size(), 1)


func test_a_hero_the_knockback_cannot_move_is_put_clear() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	var at: Vector2i = h.hex
	var friend: HeroState = s.hero(BRAVO)
	friend.zone = HeroState.ZONE_MAP
	friend.hex = at + Hex.DIRECTIONS[0]
	# A wall right behind it: outside the grown hero's ring, so that one stays, but the knockback has nowhere to go.
	var wall := WallState.new()
	wall.id = "w1"
	wall.hexes = [at + Hex.DIRECTIONS[0] * 2]
	s.walls.append(wall)
	assert_eq(_play(s, "TW-014"), "")
	assert_eq(h.hex, at)
	assert_ne(friend.hex, at + Hex.DIRECTIONS[0], "it could not stay")
	assert_true(Hex.distance(friend.hex, at) >= 2, "put on the nearest free hex clear of it")
	assert_eq(_moved(s, "pushed").size(), 1)


func test_in_the_game_the_knockback_waits_for_the_table() -> void:
	var s: GameState = _state()
	s.settings.knockback = "physics"
	var h: HeroState = s.hero(ALPHA)
	var at: Vector2i = h.hex
	var foe: HeroState = s.hero("p1:TB-002")
	foe.zone = HeroState.ZONE_MAP
	foe.hex = at + Hex.DIRECTIONS[2]
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	assert_eq(s.pending_knockbacks.size(), 1)
	var k: Dictionary = s.pending_knockbacks[0]
	assert_eq(str(k["hero"]), foe.id)
	assert_eq(JsonUtil.as_int(k["dir"]), 2, "straight away from the grown hero")
	assert_eq(JsonUtil.as_int(k["steps"]), 1)
	assert_eq(JsonUtil.as_int(k["by_team"]), 0, "the grown hero's team's doing")
	assert_eq(str(k["grown"]), ALPHA)
	assert_eq(foe.hex, at + Hex.DIRECTIONS[2], "not moved yet: the table decides")
	# The table stopped it short (something was in the way): it is still in the seven hexes, so it is put clear.
	var o := RollOutcome.new()
	var r := RollResult.new()
	r.ball_id = foe.id
	r.start_hex = foe.hex
	r.end_hex = foe.hex
	r.end_area = BallWorld.Area.MAP
	o.add(r)
	assert_eq(engine.apply_knockback(s, o), "")
	assert_true(s.pending_knockbacks.is_empty())
	assert_true(Hex.distance(foe.hex, at) >= 2)
	assert_true(s.is_free(h.hex, true, h))


func test_a_knocked_out_hero_is_its_own_size_again() -> void:
	var s: GameState = _state()
	var h: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, "TW-014"), "")
	assert_true(h.big)
	engine.knock_out(s, h)
	assert_eq(engine.weight(h), 2)
	assert_false(h.big)


func test_an_old_record_names_no_weight_on_its_evolutions() -> void:
	# Records from before evolutions had weights wrote "wt": 2 on every Evolution.
	var old := MatchRecord.new()
	old.cards = {"TA-001": catalog.get_card("TA-001").to_record(), "TW-012": {"id": "TW-012", "name": "Alpha, Heavy", "type": "Evolution", "evo": 1, "hero": "Alpha", "wt": 2}}
	assert_false(old.catalog().get_card("TW-012").wt_set)
	assert_true(old.catalog().get_card("TA-001").wt_set, "a hero's weight was always its own")
	# A record of now says its Evolutions' weights are named, and keeps that when saved and read again.
	var now: MatchRecord = MatchRecord.from_dict(old.to_dict())
	assert_false(now.evolution_weights)
	now.evolution_weights = true
	now.cards["TW-012"] = catalog.get_card("TW-012").to_record()
	var back: MatchRecord = MatchRecord.from_dict(now.to_dict())
	assert_true(back.evolution_weights)
	assert_true(back.catalog().get_card("TW-012").wt_set)
	assert_eq(back.catalog().get_card("TW-012").wt, 3)
