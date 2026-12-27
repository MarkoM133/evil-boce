extends GutTest
## The fx words that came with the card rework of 2026-12-26 (docs/fx-keywords.md, "Words that came with the card
## rework"), each on a small card with an fx line of its own, played through the real moves.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"   # Red, RNG 3
const BRAVO: String = "p0:TA-002"   # Blue
const CHARLIE: String = "p0:TA-003" # Green
const ECHO: String = "p1:TB-001"    # Red
const FOXTROT: String = "p1:TB-002" # Cyan

## Test cards on top of the fixtures.
const CARDS: Array = [
	{"id": "TR-001", "name": "Appraiser", "type": "Assist", "color": "None", "bonusColors": ["Red"], "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF OPP_EQUIPPED: BUFF SELF PWR 1000\nBATTLE BONUS IF OPP_EQUIPPED: BUFF SELF PWR 1000"},
	{"id": "TR-002", "name": "Lookout", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL RANGE: REVEAL_CORE; DRAW ME 1 IF_NONE"},
	{"id": "TR-003", "name": "Glutton", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 12, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2},
		"fx": "POSTROLL ONCE OPTIONAL RANGE: DEACTIVATE_CORE SELF 2 UPTO; HEAL SELF 3 IF_COUNT 1; DAMAGE ENEMY 3 IF_COUNT 2; SCATTER_CORES IF_COUNT 2"},
	{"id": "TR-004", "name": "Gardener", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: LADYBUG CORE"},
	{"id": "TR-005", "name": "Shove", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL: DEACTIVATE_CORE SELF 1\nPLAY RANGE: DAMAGE ENEMY 2; KNOCKBACK LAST 3 AWAY"},
	{"id": "TR-006", "name": "Saddle", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 1000}},
	{"id": "TRS-001", "name": "Feast", "type": "Stage", "fx": "CORE_USED ONCE: BUFF SELF PWR 2000 TURN"},
	# Tokens: several as one play, and a card that keeps them.
	{"id": "TR-010", "name": "Sharpshooter", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 8, "dmg": 2, "pwr": 2000, "rng": 3, "kb": 1},
		"fx": "POSTROLL ONCE OPTIONAL: DEACTIVATE_CORE SELF 1; TOKEN ME TR-010-1 2"},
	{"id": "TR-010-1", "name": "Round", "type": "Action", "color": "Red", "cost": 0, "token": true, "traits": ["General"],
		"fx": "BATTLE: BUFF SELF DMG 1; BUFF SELF PWR 1000\nPLAY: SALVO"},
	{"id": "TR-011", "name": "Holster", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: KEEP_TOKENS {Round} 6"},
	# Cards that cost their hero HP, and the cards in play that watch for them.
	{"id": "TR-020", "name": "Bloodprice", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 1000},
		"fx": "BATTLE: COST_DAMAGE 2"},
	{"id": "TR-024", "name": "Jab", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: BUFF SELF PWR 1000"},
	{"id": "TR-021", "name": "Cloud", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PLAYED ONCE IF TAG ANY HP_COST FOR {Alpha} PHASE BATTLE: RECYCLE ME 1 TOP PICK"},
	{"id": "TR-022", "name": "Sun", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PLAYED ONCE IF TAG ANY HP_COST FOR {Alpha} PHASE BATTLE: BUFF CARD_HERO DMG 1"},
	{"id": "TR-023", "name": "Cutlass", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 1000},
		"fx": "PLAYED IF TAG ANY HP_COST FOR_SELF: BUFF CARD_HERO PWR 1000"},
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
		if c.has("fx"):
			assert_gt(card.effects.size(), 0, card.id)


## The first hero activated in the middle of the map, Echo far away; player 0 to act in `phase` with energy.
## `spent`: cores are spent (GDD 10a), eight of them lie on the table and nobody has planted a mine.
func _state(phase: String = GameState.PHASE_POSTROLL, first: String = "TA-001", spent: bool = false) -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	if spent:
		settings.core_rules = MatchSettings.CORES_SPENT
		settings.core_bochet = false
	var decks: Array = [
		{"name": "A", "heroes": [first, "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]
	var s: GameState = engine.start_match(settings, decks, 3)
	s.mines.clear()
	s.pending.clear()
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


func _play(s: GameState, slot: int, card: String, hero: String = "", more: Dictionary = {}) -> String:
	s.player(slot).hand.append(card)
	s.to_act = slot
	var args: Dictionary = {"card": card}
	if not hero.is_empty():
		args["hero"] = hero
	args.merge(more)
	var err: String = engine.apply(s, Move.make(Move.PLAY_CARD, slot, args))
	if not err.is_empty():
		s.player(slot).hand.remove_at(s.player(slot).hand.find(card))
	return err


func _choose(s: GameState, slot: int, value: Variant) -> String:
	return engine.apply(s, Move.make(Move.CHOOSE, slot, {"value": value}))


func _ask(s: GameState) -> Dictionary:
	return s.pending[0] if not s.pending.is_empty() else {}


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


## `lead` and Echo next to each other in a battle that is being fought; `also` join it. The lines that fire as a
## battle starts (a hero's own, an Assist's) have fired.
func _battle(s: GameState, also: PackedStringArray = PackedStringArray(), lead: String = ALPHA) -> void:
	_near(s, ECHO, lead, 0)
	var ids: Array = [lead, ECHO]
	var at: int = 1
	for id: String in also:
		_near(s, id, lead, at)
		ids.append(id)
		at += 1
	s.phase = GameState.PHASE_BATTLE
	s.battles = [{"heroes": ids, "resolved": false}]
	s.battle_index = 0
	s.round_over = false
	s.passed = PackedInt32Array()
	s.to_act = 0
	engine.fx.fire_phase(s, GameState.PHASE_BATTLE)
	engine.fx.fire_battle(s)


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


## A core of its own on hero `h` (worn cores), or with spent cores `n` of the table's cores.
func _give_core(s: GameState, h: HeroState, n: int = 1) -> void:
	for i: int in n:
		var c: CoreState = null
		if s.settings.spent_cores():
			for x: CoreState in s.cores:
				if x.place == CoreState.ON_FIELD and c == null:
					c = x
		else:
			c = CoreState.new()
			c.id = "core:g%d" % s.cores.size()
			c.card_id = "CR1-001"
			c.owner = h.owner
			s.cores.append(c)
		c.place = CoreState.ON_HERO
		c.holder = h.id
		c.face_up = true
		h.cores.append(c.id)


## A core lying on the hex `far` steps from `of` in direction `dir`.
func _core_near(s: GameState, of: String, dir: int, far: int) -> CoreState:
	var c: CoreState = null
	for x: CoreState in s.cores:
		if x.place == CoreState.ON_FIELD and c == null:
			c = x
	c.hex = s.hero(of).hex + Hex.DIRECTIONS[dir] * far
	return c


func _offered(s: GameState, card: String) -> int:
	return engine.fx.usable_abilities(s, 0).filter(func(a: Dictionary) -> bool: return str(a["card"]) == card).size()


# --- IF OPP_EQUIPPED without a tag ------------------------------------------------------------------

func test_any_equipment_on_an_opponent_in_the_battle_counts() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-001")
	_battle(s)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), engine.base_stat(s, s.hero(ALPHA), "pwr"), "nobody wears anything")
	s = _state()
	s.player(0).assists.append("TR-001")
	s.hero(ECHO).equipment.append("TR-006")
	_battle(s)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), engine.base_stat(s, s.hero(ALPHA), "pwr") + 2000, "once for the Equipment, once more for the bonus colour")
	# Two pieces give no more than one: the line asks whether, not how many.
	s = _state(GameState.PHASE_POSTROLL, "TA-002")
	s.player(0).assists.append("TR-001")
	s.hero(ECHO).equipment.append("TR-006")
	s.hero(ECHO).equipment.append("TX-030")
	_battle(s, PackedStringArray(), BRAVO)
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), engine.base_stat(s, s.hero(BRAVO), "pwr") + 1000, "a hero of another colour: no bonus")


# --- IF_NONE: looking for mines ---------------------------------------------------------------------

func test_looking_under_the_cores_draws_a_card_when_no_mine_is_found() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL, "TA-001", true)
	var c: CoreState = _core_near(s, ALPHA, 0, 2)
	var hand: int = s.player(0).hand.size()
	assert_eq(_play(s, 0, "TR-002"), "")
	assert_eq(s.player(0).hand.size(), hand + 1, "none found: a card")
	# One of its own lies there: it knew of it, that is not a find.
	s = _state(GameState.PHASE_PREROLL, "TA-001", true)
	c = _core_near(s, ALPHA, 0, 2)
	engine._plant_mine(s, 0, c.id, "glue")
	hand = s.player(0).hand.size()
	assert_eq(_play(s, 0, "TR-002"), "")
	assert_eq(s.player(0).hand.size(), hand + 1)
	# The opponent's: found, no card, and now it knows what lies there.
	s = _state(GameState.PHASE_PREROLL, "TA-001", true)
	c = _core_near(s, ALPHA, 0, 2)
	engine._plant_mine(s, 1, c.id, "bomb")
	hand = s.player(0).hand.size()
	assert_eq(_play(s, 0, "TR-002"), "")
	assert_eq(s.player(0).hand.size(), hand, "a mine found: no card")
	assert_true(RulesEngine.mine_known(s.mines[0], 0))


func test_looking_for_mines_is_not_played_with_no_core_in_range() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL, "TA-001", true)
	for c: CoreState in s.cores:
		c.hex = s.hero(ECHO).hex + Hex.DIRECTIONS[0] * 2
	var energy: int = s.player(0).energy
	assert_ne(_play(s, 0, "TR-002"), "")
	assert_eq(s.player(0).energy, energy, "nothing paid")


# --- IF_COUNT and SCATTER_CORES: up to two cores, each number its own reward --------------------------

func test_one_core_heals_and_goes_back_by_hand() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-003", true)
	var g: HeroState = s.hero("p0:TR-003")
	_near(s, ECHO, g.id, 0, 2)
	_give_core(s, g, 2)
	g.hp -= 5
	var foe_hp: int = s.hero(ECHO).hp
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": g.id, "card": "TR-003", "index": 0})), "")
	assert_eq(JsonUtil.as_array(_ask(s).get("options", [])).size(), 3, "nothing, one or two")
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(g.hp, 12 - 5 + 3)
	assert_eq(s.hero(ECHO).hp, foe_hp, "one core: no DMG")
	assert_eq(g.cores.size(), 1)
	assert_eq(s.player(0).inventory.size(), 1, "it waits to be put back in range")
	assert_eq(str(_ask(s).get("type", "")), RulesEngine.DECISION_RETURN_CORE)


func test_two_cores_heal_hit_an_opponent_in_range_and_land_at_random() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-003", true)
	var g: HeroState = s.hero("p0:TR-003")
	_near(s, ECHO, g.id, 0, 2)
	_give_core(s, g, 2)
	var carried: Array = Array(g.cores)
	g.hp -= 5
	var foe_hp: int = s.hero(ECHO).hp
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": g.id, "card": "TR-003", "index": 0})), "")
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(g.hp, 12 - 5 + 3, "3 HP, not 3 for each core")
	assert_eq(s.hero(ECHO).hp, foe_hp - 3)
	assert_eq(g.cores.size(), 0)
	assert_eq(s.player(0).inventory.size(), 0, "nothing to put back")
	assert_true(s.pending.is_empty(), "and nothing asked")
	for id: Variant in carried:
		assert_eq(s.core(str(id)).place, CoreState.ON_FIELD, "both lie on the table again")
	assert_eq(_events(s, "core_scattered").size(), 2)


func test_two_cores_with_nobody_in_range_still_heal() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-003", true)
	var g: HeroState = s.hero("p0:TR-003")
	_give_core(s, g, 2)
	g.hp -= 5
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": g.id, "card": "TR-003", "index": 0})), "")
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(g.hp, 10)
	assert_eq(s.player(0).inventory.size(), 0)


func test_the_ability_is_offered_only_when_it_would_do_something() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-003", true)
	var g: HeroState = s.hero("p0:TR-003")
	assert_eq(_offered(s, "TR-003"), 0, "no core")
	_give_core(s, g)
	assert_eq(_offered(s, "TR-003"), 0, "one core at full HP: nothing to heal")
	_give_core(s, g)
	assert_eq(_offered(s, "TR-003"), 0, "two cores, nobody in range, full HP")
	_near(s, ECHO, g.id, 0, 2)
	assert_eq(_offered(s, "TR-003"), 1, "two cores and an opponent in range: the DMG")
	_near(s, ECHO, g.id, 0, 6)
	g.hp -= 1
	assert_eq(_offered(s, "TR-003"), 1, "hurt: the heal")


# --- LADYBUG CORE: a core of the table becomes the Ladybug --------------------------------------------

func test_a_core_in_range_becomes_a_ladybug_and_comes_back_when_it_is_used() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TA-001", true)
	var a: HeroState = s.hero(ALPHA)
	var c: CoreState = _core_near(s, ALPHA, 0, 2)
	var kind: String = c.kind
	engine._plant_mine(s, 1, c.id, "glue")
	assert_eq(_play(s, 0, "TR-004"), "")
	assert_eq(c.special, CoreState.LADYBUG)
	assert_eq(c.kind, kind, "what it is underneath stays")
	assert_eq(_events(s, "core_turned").size(), 1)
	assert_eq(CoreState.from_dict(c.to_dict()).turned, true, "a save keeps it")
	# The first hero to touch it is healed, takes no core, and the core lies on the table again.
	a.hp -= 5
	var at: Vector2i = c.hex
	engine.pick_core(s, a, c)
	assert_eq(a.hp, engine.max_hp(s, a) - 5 + RulesEngine.LADYBUG_HEAL)
	assert_eq(a.cores.size(), 0, "the Ladybug takes no room")
	assert_true(s.cores.has(c))
	assert_eq(c.special, "")
	assert_eq(c.place, CoreState.ON_FIELD)
	assert_ne(c.hex, at, "somewhere else")
	assert_eq(engine.mines_under(s, c.id).size(), 1, "the mine under it is still under it")


func test_only_a_plain_core_in_range_can_be_turned() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TA-001", true)
	for c: CoreState in s.cores:
		c.hex = s.hero(ECHO).hex + Hex.DIRECTIONS[0] * 2
	assert_ne(_play(s, 0, "TR-004"), "", "none in range")
	var near: CoreState = _core_near(s, ALPHA, 0, 2)
	near.locked = true
	assert_ne(_play(s, 0, "TR-004"), "", "not one in its crystal")
	near.locked = false
	near.special = CoreState.LADYBUG
	assert_ne(_play(s, 0, "TR-004"), "", "not a Ladybug already")


# --- CORE_USED: a stage that rewards spending ---------------------------------------------------------

func test_a_hero_on_the_stage_that_deactivates_a_core_gets_the_power_once_a_turn() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-003", true)
	var g: HeroState = s.hero("p0:TR-003")
	_stage(s, "TRS-001", g.hex)
	_give_core(s, g, 2)
	g.hp -= 5
	var base: int = engine.stat(s, g, "pwr")
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": g.id, "card": "TR-003", "index": 0})), "")
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(engine.stat(s, g, "pwr"), base + 2000, "two cores, one reward: once a turn")
	assert_eq(JsonUtil.as_int(g.turn_bonus.get("pwr", 0)), 2000, "for the turn")


func test_spending_a_core_in_a_battle_on_the_stage_counts_and_off_it_does_not() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TA-001", true)
	var a: HeroState = s.hero(ALPHA)
	_stage(s, "TRS-001", a.hex)
	_battle(s)
	_give_core(s, a)
	_give_core(s, s.hero(ECHO))
	s.core(a.cores[0]).kind = "dmg"
	s.core(s.hero(ECHO).cores[0]).kind = "dmg"
	var base: int = engine.stat(s, a, "pwr")
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 0, {"hero": ALPHA, "core": a.cores[0]})), "")
	assert_eq(engine.stat(s, a, "pwr"), base + 2000)
	# The other player's hero on the same stage has its own once a turn.
	var foe: HeroState = s.hero(ECHO)
	var foe_base: int = engine.stat(s, foe, "pwr")
	assert_eq(engine.apply(s, Move.make(Move.SPEND_CORE, 1, {"hero": ECHO, "core": foe.cores[0]})), "")
	assert_eq(engine.stat(s, foe, "pwr"), foe_base + (2000 if s.stage_at(foe.hex) != null else 0))


func test_a_core_used_off_the_stage_gives_nothing() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-003", true)
	var g: HeroState = s.hero("p0:TR-003")
	_stage(s, "TRS-001", g.hex + Hex.DIRECTIONS[0] * 6)
	_give_core(s, g, 1)
	g.hp -= 5
	var base: int = engine.stat(s, g, "pwr")
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": g.id, "card": "TR-003", "index": 0})), "")
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(engine.stat(s, g, "pwr"), base)


# --- a hit and a shove for a core ---------------------------------------------------------------------

func test_damage_then_knockback_on_the_same_hero() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	_give_core(s, a)
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 2)
	var was: Vector2i = e.hex
	var hp: int = e.hp
	s.settings.knockback = "grid"
	assert_eq(_play(s, 0, "TR-005"), "")
	assert_eq(e.hp, hp - 2)
	assert_eq(e.hex, was + Hex.DIRECTIONS[0] * 3, "three spaces away from the hero")
	assert_eq(a.cores.size(), 0, "for a core")
	# Without a core it is not played.
	s = _state()
	_near(s, ECHO, ALPHA, 0, 2)
	assert_ne(_play(s, 0, "TR-005"), "")


# --- tokens: SALVO and KEEP_TOKENS ------------------------------------------------------------------

func test_a_core_makes_two_tokens_and_any_number_go_as_one_play() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-010")
	var g: HeroState = s.hero("p0:TR-010")
	_give_core(s, g)
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": g.id, "card": "TR-010", "index": 0})), "")
	assert_eq(s.player(0).tokens.count("TR-010-1"), 2)
	s.pending.clear()
	s.player(0).inventory.clear()
	s.player(0).tokens.append("TR-010-1")
	_battle(s, PackedStringArray(), g.id)
	var dmg: int = engine.stat(s, g, "dmg")
	var pwr: int = engine.stat(s, g, "pwr")
	assert_eq(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TR-010-1", "hero": g.id, "count": 2})), "")
	assert_eq(engine.stat(s, g, "dmg"), dmg + 2)
	assert_eq(engine.stat(s, g, "pwr"), pwr + 2000)
	assert_eq(s.player(0).tokens.count("TR-010-1"), 1, "the third stays beside the hand")
	assert_eq(s.to_act, 1, "one play: the opponent answers once")
	assert_eq(_events(s, "salvo").size(), 1)
	assert_eq(JsonUtil.as_int(_events(s, "salvo")[0]["count"]), 2)


func test_more_tokens_than_there_are_is_refused_whole() -> void:
	var s: GameState = _state()
	s.player(0).tokens.append("TR-010-1")
	_battle(s)
	assert_ne(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TR-010-1", "hero": ALPHA, "count": 2})), "")
	assert_eq(s.player(0).tokens.size(), 1, "none went")
	assert_eq(s.to_act, 0)
	# A token that does not say so goes one at a time.
	s.player(0).tokens.append("TA-061-1")
	s.player(0).tokens.append("TA-061-1")
	assert_ne(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TA-061-1", "hero": ALPHA, "count": 2})), "")


func test_tokens_are_gone_with_the_turn_unless_a_card_keeps_them() -> void:
	var s: GameState = _state()
	s.player(0).tokens = PackedStringArray(["TR-010-1", "TR-010-1", "TA-060-1"])
	engine._drop_tokens(s)
	assert_eq(s.player(0).tokens.size(), 0)
	s.player(0).tokens = PackedStringArray(["TR-010-1", "TR-010-1", "TA-060-1"])
	s.hero(ALPHA).equipment.append("TR-011")
	engine._drop_tokens(s)
	assert_eq(Array(s.player(0).tokens), ["TR-010-1", "TR-010-1"], "its own kind stays, the other token goes")


func test_the_card_that_keeps_tokens_also_caps_them() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-011")
	s.player(0).tokens = PackedStringArray(["TR-010-1", "TR-010-1", "TR-010-1", "TR-010-1", "TR-010-1"])
	assert_eq(engine.make_token(s, 0, "TR-010-1", 2), "")
	assert_eq(s.player(0).tokens.size(), 6, "six at most")
	assert_eq(engine.make_token(s, 0, "TR-010-1", 2), "")
	assert_eq(s.player(0).tokens.size(), 6)
	# Without it nothing limits them: they are gone with the turn anyway.
	s.hero(ALPHA).equipment.clear()
	assert_eq(engine.make_token(s, 0, "TR-010-1", 2), "")
	assert_eq(s.player(0).tokens.size(), 8)


# --- a card that costs its hero HP, and who watches ---------------------------------------------------

func test_an_assist_answers_once_a_turn_when_its_hero_pays_hp_for_a_card() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-022")
	_battle(s)
	var a: HeroState = s.hero(ALPHA)
	var dmg: int = engine.stat(s, a, "dmg")
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	assert_eq(a.hp, engine.max_hp(s, a) - 2, "the cost")
	assert_eq(engine.stat(s, a, "dmg"), dmg + 1)
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	assert_eq(engine.stat(s, a, "dmg"), dmg + 1, "once a turn")
	# A card with no such cost does not count.
	s = _state()
	s.player(0).assists.append("TR-022")
	_battle(s)
	assert_eq(_play(s, 0, "TR-024", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), dmg)
	# Nor one played for another hero.
	s = _state(GameState.PHASE_POSTROLL, "TA-002")
	s.player(0).assists.append("TR-022")
	_battle(s, PackedStringArray(), BRAVO)
	var b_dmg: int = engine.stat(s, s.hero(BRAVO), "dmg")
	s.hero(BRAVO).zone = HeroState.ZONE_MAP
	catalog.get_card("TR-020").color = "Blue"
	assert_eq(_play(s, 0, "TR-020", BRAVO), "")
	catalog.get_card("TR-020").color = "Red"
	assert_eq(engine.stat(s, s.hero(BRAVO), "dmg"), b_dmg, "the line names another hero")


func test_a_card_from_the_graveyard_may_go_on_top_of_the_deck() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-021")
	s.player(0).graveyard = PackedStringArray(["TX-030", "TX-011"])
	_battle(s)
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "option")
	assert_eq(JsonUtil.as_array(ask.get("cards", [])), ["TR-020", "TX-011", "TX-030"], "the newest first, the card just played too")
	assert_eq(_choose(s, 0, 3), "")
	assert_eq(s.player(0).deck[0], "TX-030")
	assert_false(s.player(0).graveyard.has("TX-030"))
	# "may": none is an answer.
	s = _state()
	s.player(0).assists.append("TR-021")
	s.player(0).graveyard = PackedStringArray(["TX-030"])
	_battle(s)
	var top: String = s.player(0).deck[0]
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	assert_eq(_choose(s, 0, 0), "")
	assert_eq(s.player(0).deck[0], top)


func test_an_equipment_makes_hp_cost_cards_for_its_hero_stronger() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-023")
	_battle(s)
	var a: HeroState = s.hero(ALPHA)
	var pwr: int = engine.stat(s, a, "pwr")
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), pwr + 1000 + 1000, "the card's own box and the Equipment's answer")
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), pwr + 4000, "every such card, not once a turn")

