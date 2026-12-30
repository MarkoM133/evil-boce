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
	# Table combos: one that uses up two of its parts, one that stays while its hero holds all three.
	{"id": "TR-030", "name": "Thunder", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TR-031", "name": "Flame", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TR-032", "name": "Hat", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TR-033", "name": "First Blade", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TR-034", "name": "Second Blade", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TRC-001", "name": "Storm", "type": "Combo", "comboKind": "table", "ingredients": ["TR-030", "TR-031", "TR-032"], "extraCost": 3,
		"fx": "PLAY RANGE: DISCARD_PART {Thunder} {Flame}; DAMAGE ALL_ENEMY_IN_RANGE 3"},
	{"id": "TRC-002", "name": "Two Blades", "type": "Combo", "comboKind": "table", "ingredients": ["TR-033", "TR-034"], "extraCost": 3,
		"fx": "PASSIVE: BUFF SELF RNG 1"},
	# Meals: a cook's card puts two on the table, a helper one at random.
	{"id": "TR-041", "name": "Kitchen", "type": "Action", "color": "Red", "cost": 2, "traits": ["General"], "fx": "POSTROLL RANGE: MEAL 2"},
	{"id": "TR-042", "name": "Old Chef", "type": "Assist", "color": "Red", "cost": 3, "traits": ["General"], "fx": "END: MEAL RANDOM FOR {Alpha}"},
	# A shot in a straight line, a tag in any colour, a banned tag, a stopped move.
	{"id": "TR-050", "name": "Marksman", "type": "Assist", "color": "Red", "cost": 3, "traits": ["General"], "fx": "POSTROLL ONCE OPTIONAL: SHOT 1 FROM {Alpha}"},
	{"id": "TR-051", "name": "Scholar", "type": "Hero", "color": "Red", "wt": 2, "traits": ["Scholar", "Sage"], "stats": {"hp": 8, "dmg": 2, "pwr": 2000, "rng": 3, "kb": 1},
		"fx": "PASSIVE: ANY_COLOR {Sage}"},
	{"id": "TR-052", "name": "Blue Lore", "type": "Action", "color": "Blue", "cost": 1, "traits": ["Sage"], "fx": "POSTROLL: HEAL SELF 1"},
	{"id": "TR-053", "name": "Blue Trick", "type": "Action", "color": "Blue", "cost": 1, "traits": ["General"], "fx": "POSTROLL: HEAL SELF 1"},
	{"id": "TR-054", "name": "Rubber Man", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 8, "dmg": 2, "pwr": 2000, "rng": 3, "kb": 1},
		"fx": "PASSIVE: BAN_TAG {Lightning}"},
	{"id": "TR-055", "name": "Bolt", "type": "Action", "color": "Red", "cost": 1, "traits": ["General", "Lightning"], "fx": "BATTLE: BUFF SELF PWR 1000"},
	{"id": "TR-056", "name": "First Mate", "type": "Assist", "color": "Red", "cost": 4, "traits": ["General"], "fx": "PASSIVE: STOP_MOVES {Echo} 5 2"},
	{"id": "TR-057", "name": "Gust", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: KNOCKBACK ENEMY 2 AWAY"},
	{"id": "TR-058", "name": "Mover", "type": "Hero", "color": "Red", "wt": 2, "stats": {"hp": 8, "dmg": 2, "pwr": 2000, "rng": 3, "kb": 1},
		"fx": "POSTROLL ONCE OPTIONAL RANGE: KNOCKBACK ENEMY 2 AWAY"},
	# The Roll phase: a ball that sways, a leap in place of the throw.
	{"id": "TR-060", "name": "Tipsy", "type": "Action", "color": "Red", "cost": 2, "traits": ["General"],
		"fx": "PREROLL: SWAY SELF; BUFF SELF PWR 3000 TURN; BUFF SELF KB 3 TURN"},
	{"id": "TR-061", "name": "Skyfall", "type": "Action", "color": "Red", "cost": 4, "traits": ["General"], "fx": "ROLL: LEAP 6 3; DAMAGE SELF 1"},
	{"id": "TR-071", "name": "Meteor", "type": "Action", "color": "Red", "cost": 4, "traits": ["General"], "fx": "ROLL: LEAP 6 3 1; DAMAGE SELF 1"},
	{"id": "TR-062", "name": "Cannonball", "type": "Action", "color": "Red", "cost": 3, "traits": ["General"], "fx": "ROLL: EXTRA_BALL 3"},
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
	# Looked at again it is nothing new: a card.
	assert_eq(engine.look_for_mines(s, 0, [c.id]), 0)
	assert_eq(engine.look_for_mines(s, 1, [c.id]), 0, "nor for whoever laid it")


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
	# Another core of the layout may lie in range too: then the card asks which.
	if not s.pending.is_empty():
		assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 0, {"value": c.id})), "")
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


# --- table combos (GDD 10, 2026-12-26) -----------------------------------------------------------------

func _combo(s: GameState, slot: int, combo: String, hero: String = "") -> String:
	s.to_act = slot
	var args: Dictionary = {"combo": combo}
	if not hero.is_empty():
		args["hero"] = hero
	return engine.apply(s, Move.make(Move.TABLE_COMBO, slot, args))


func test_a_table_combo_fires_when_every_part_is_on_the_table() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 2)
	var f: HeroState = _near(s, FOXTROT, ALPHA, 3, 3)
	s.player(0).assists.append("TR-030")
	a.equipment.append("TR-032")
	assert_eq(engine.table_combo_options(s, 0).size(), 0, "one Assist is missing")
	assert_ne(_combo(s, 0, "TRC-001"), "")
	s.player(0).assists.append("TR-031")
	var offered: Array[Dictionary] = engine.table_combo_options(s, 0)
	assert_eq(offered.size(), 1)
	assert_eq(str(offered[0]["combo"]), "TRC-001")
	assert_eq(str(offered[0]["hero"]), ALPHA)
	assert_eq(JsonUtil.as_int(offered[0]["cost"]), 3)
	var e_hp: int = e.hp
	var f_hp: int = f.hp
	assert_eq(_combo(s, 0, "TRC-001"), "")
	assert_eq(s.player(0).energy, 7, "X paid")
	assert_eq(e.hp, e_hp - 3)
	assert_eq(f.hp, f_hp - 3, "every opponent's hero in the range of the hero that wears the Equipment")
	assert_eq(Array(s.player(0).assists), [], "the two Assists are used up")
	assert_true(s.player(0).graveyard.has("TR-030") and s.player(0).graveyard.has("TR-031"))
	assert_true(a.equipment.has("TR-032"), "the Equipment stays")
	assert_eq(s.player(0).table_combos.size(), 0, "nothing of it stays in play")
	assert_eq(s.to_act, 1, "a move of the card round")
	assert_eq(_events(s, "table_combo").size(), 1)


func test_a_table_combo_is_once_a_turn_and_needs_its_price() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	_near(s, ECHO, ALPHA, 0, 2)
	s.player(0).assists = PackedStringArray(["TR-030", "TR-031"])
	a.equipment.append("TR-032")
	s.player(0).energy = 2
	assert_string_contains(_combo(s, 0, "TRC-001"), "not enough energy")
	s.player(0).energy = 10
	assert_eq(_combo(s, 0, "TRC-001"), "")
	# The parts are back the same turn: still once.
	s.player(0).assists = PackedStringArray(["TR-030", "TR-031"])
	assert_eq(_combo(s, 0, "TRC-001"), "once per turn")
	assert_eq(engine.table_combo_options(s, 0).size(), 0)
	s.abilities_used.clear()
	assert_eq(_combo(s, 0, "TRC-001"), "", "a new turn")
	# Not out of turn, and not a combo of played cards.
	s.player(0).assists = PackedStringArray(["TR-030", "TR-031"])
	s.abilities_used.clear()
	s.to_act = 1
	assert_eq(engine.apply(s, Move.make(Move.TABLE_COMBO, 0, {"combo": "TRC-001"})), "not your turn")
	assert_ne(_combo(s, 0, "TA-001"), "")


func test_the_equipment_of_a_table_combo_is_on_one_hero() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _near(s, BRAVO, ALPHA, 2, 2)
	a.equipment.append("TR-033")
	b.equipment.append("TR-034")
	assert_ne(_combo(s, 0, "TRC-002"), "", "one blade each: no combo")
	b.equipment.clear()
	a.equipment.append("TR-034")
	assert_eq(_combo(s, 0, "TRC-002"), "")


func test_a_table_combo_that_stays_lasts_while_its_hero_holds_every_part() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TR-033", "TR-034"])
	var rng: int = engine.stat(s, a, "rng")
	assert_eq(_combo(s, 0, "TRC-002"), "")
	assert_eq(engine.stat(s, a, "rng"), rng + 1)
	assert_eq(s.player(0).table_combos.size(), 1)
	assert_true(a.equipment.has("TR-033") and a.equipment.has("TR-034"), "the blades stay")
	assert_eq(_combo(s, 0, "TRC-002"), "that combo is already in play")
	# It is there next turn too, and a save keeps it.
	s.abilities_used.clear()
	var again: GameState = GameState.from_dict(s.to_dict())
	assert_eq(engine.stat(again, again.hero(ALPHA), "rng"), rng + 1)
	# One blade gone: the combo is gone, and getting the blade back does not bring it back.
	engine.remove_equipment(s, a, "TR-034")
	assert_eq(engine.apply(s, Move.make(Move.PASS, 0)), "")
	assert_eq(s.player(0).table_combos.size(), 0)
	assert_eq(engine.stat(s, a, "rng"), rng)
	assert_eq(_events(s, "table_combo_lost").size(), 1)
	a.equipment.append("TR-034")
	assert_eq(engine.stat(s, a, "rng"), rng, "it has to be paid again")
	s.player(0).energy = 10
	assert_eq(_combo(s, 0, "TRC-002"), "")
	assert_eq(engine.stat(s, a, "rng"), rng + 1)


func test_two_played_cards_never_make_a_table_combo() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TR-030"), "")
	assert_eq(_play(s, 0, "TR-031"), "")
	assert_eq(s.pending.filter(func(d: Dictionary) -> bool: return str(d.get("type", "")) == RulesEngine.DECISION_COMBO).size(), 0)


# --- meals (GDD 10, 2026-12-26) ------------------------------------------------------------------------

func _meal(s: GameState, kind: String, dir: int, far: int, cook: String = ALPHA) -> CoreState:
	var c: CoreState = engine.place_meal(s, s.hero(cook), kind, s.hero(cook).hex + Hex.DIRECTIONS[dir] * far)
	assert_not_null(c, "a meal %d from its cook" % far)
	return c


func test_a_card_puts_two_meals_of_the_players_choice_in_range() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, 0, "TR-041", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["Meat", "Spicy Curry", "Dessert"])
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(str(_ask(s).get("kind", "")), "hex")
	var first: Vector2i = a.hex + Hex.DIRECTIONS[0] * 2
	assert_true(JsonUtil.as_array(_ask(s)["options"]).has(Hex.to_json(first)))
	assert_false(JsonUtil.as_array(_ask(s)["options"]).has(Hex.to_json(a.hex + Hex.DIRECTIONS[0] * 5)), "out of range")
	assert_eq(_choose(s, 0, Hex.to_json(first)), "")
	assert_eq(_choose(s, 0, 2), "")
	assert_false(JsonUtil.as_array(_ask(s)["options"]).has(Hex.to_json(first)), "the first meal lies there")
	assert_eq(_choose(s, 0, Hex.to_json(a.hex + Hex.DIRECTIONS[3] * 1)), "")
	var meals: Array[CoreState] = engine.meals_of(s, 0)
	assert_eq(meals.size(), 2)
	assert_eq(meals[0].special, CoreState.CURRY)
	assert_eq(meals[1].special, CoreState.DESSERT)
	assert_eq(meals[0].cook, ALPHA)
	assert_eq(meals[0].hex, first)
	assert_true(s.pending.is_empty())
	assert_eq(CoreState.from_dict(meals[0].to_dict()).cook, ALPHA, "a save keeps the cook")


func test_a_player_has_two_meals_on_the_table_at_most() -> void:
	var s: GameState = _state()
	_meal(s, CoreState.MEAT, 0, 2)
	assert_eq(_play(s, 0, "TR-041", ALPHA), "")
	assert_eq(_choose(s, 0, 0), "")
	assert_eq(_choose(s, 0, Hex.to_json(s.hero(ALPHA).hex + Hex.DIRECTIONS[3] * 2)), "")
	assert_true(s.pending.is_empty(), "one more fitted, the second is not asked for")
	assert_eq(engine.meals_of(s, 0).size(), 2)
	var energy: int = s.player(0).energy
	assert_string_contains(_play(s, 0, "TR-041", ALPHA), "already have 2 Meals")
	assert_eq(s.player(0).energy, energy, "not played, not paid")
	assert_null(engine.place_meal(s, s.hero(ALPHA), CoreState.MEAT, s.hero(ALPHA).hex + Hex.DIRECTIONS[1] * 2))
	# The other player's meals are counted apart.
	_near(s, ECHO, ALPHA, 0, 6)
	assert_not_null(engine.place_meal(s, s.hero(ECHO), CoreState.MEAT, s.hero(ECHO).hex + Hex.DIRECTIONS[0]))


func test_whoever_touches_a_meal_first_eats_it() -> void:
	var s: GameState = _state()
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 5)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3, 5)
	# Meat: an opponent eats it as well as a friend.
	var meat: CoreState = _meal(s, CoreState.MEAT, 0, 2)
	e.hp -= 5
	assert_eq(str(engine.core_touch(s, meat.id, e.id)["what"]), "take")
	assert_true(JsonUtil.as_bool(engine.core_touch(s, meat.id, e.id)["gone"]), "it takes no room on the hero")
	engine.pick_core(s, e, meat)
	assert_eq(e.hp, engine.max_hp(s, e) - 5 + RulesEngine.MEAL_HEAL)
	assert_false(s.cores.has(meat))
	assert_eq(e.cores.size(), 0)
	# Spicy Curry: Power for the turn.
	var curry: CoreState = _meal(s, CoreState.CURRY, 0, 2)
	var pwr: int = engine.stat(s, b, "pwr")
	engine.pick_core(s, b, curry)
	assert_eq(engine.stat(s, b, "pwr"), pwr + 1000)
	assert_eq(JsonUtil.as_int(b.turn_bonus.get("pwr", 0)), 1000, "this turn")
	# Dessert: the player of the hero that ate it draws.
	var dessert: CoreState = _meal(s, CoreState.DESSERT, 0, 2)
	var hand: int = s.player(1).hand.size()
	var own: int = s.player(0).hand.size()
	engine.pick_core(s, e, dessert)
	assert_eq(s.player(1).hand.size(), hand + 1)
	assert_eq(s.player(0).hand.size(), own)
	assert_eq(_events(s, "meal_eaten").size(), 3)
	assert_eq(engine.meals_of(s, 0).size(), 0)


func test_a_trap_on_a_meal_springs_on_the_opponent_that_gets_it() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3, 2)
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 5)
	# The trap of player 0: player 1's hero eats and is hurt.
	var curry: CoreState = _meal(s, CoreState.CURRY, 0, 2)
	s.turn_mods.append({"kind": "core_trap", "core": curry.id, "player": 0, "amount": 3})
	engine.pick_core(s, e, curry)
	assert_eq(JsonUtil.as_int(e.turn_bonus.get("pwr", 0)), 1000, "it still eats")
	assert_eq(e.hp, engine.max_hp(s, e) - 3)
	assert_eq(_events(s, "core_trap").size(), 1)
	# A friend of the trap's player eats in peace.
	var own: CoreState = _meal(s, CoreState.CURRY, 0, 2)
	s.turn_mods.append({"kind": "core_trap", "core": own.id, "player": 0, "amount": 3})
	engine.pick_core(s, b, own)
	assert_eq(b.hp, engine.max_hp(s, b))
	# Served by its cook: the hero that gets the meal gets the trap, not the cook.
	var served: CoreState = _meal(s, CoreState.CURRY, 0, 2)
	s.turn_mods.append({"kind": "core_trap", "core": served.id, "player": 1, "amount": 3})
	engine.pick_core(s, a, served)
	assert_eq(b.hp, engine.max_hp(s, b) - 3)
	assert_eq(a.hp, engine.max_hp(s, a))


func test_the_cook_serves_the_nearest_friendly_hero_in_range() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3, 3)
	var c: HeroState = _near(s, CHARLIE, ALPHA, 1, 2)
	_near(s, ECHO, ALPHA, 0, 1)
	var meat: CoreState = _meal(s, CoreState.MEAT, 5, 2)
	b.hp -= 4
	c.hp -= 4
	a.hp -= 4
	var touch: Dictionary = engine.core_touch(s, meat.id, ALPHA)
	assert_eq(str(touch["what"]), "serve")
	assert_eq(JsonUtil.as_array(touch["friends"]), [BRAVO, CHARLIE])
	assert_eq(JsonUtil.as_int(touch["reach"]), engine.stat(s, a, "rng"))
	engine.pick_core(s, a, meat)
	assert_eq(c.hp, engine.max_hp(s, c) - 2, "the nearer friend eats")
	assert_eq(b.hp, engine.max_hp(s, b) - 4)
	assert_eq(a.hp, engine.max_hp(s, a) - 4, "the cook does not eat its own meal")
	assert_eq(str(_events(s, "meal_served")[0]["hero"]), CHARLIE)
	# What the table saw as the ball touched it counts before where the heroes lie afterwards.
	var curry: CoreState = _meal(s, CoreState.CURRY, 5, 2)
	var roll := RollOutcome.new()
	roll.core_touches.append({"core": curry.id, "ball": ALPHA, "near": [], "to": BRAVO})
	engine._note_served(roll)
	engine.pick_core(s, a, curry)
	assert_eq(JsonUtil.as_int(b.turn_bonus.get("pwr", 0)), 1000)
	engine._served.clear()


func test_a_meal_stays_when_its_cook_has_nobody_to_serve() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	_near(s, BRAVO, ALPHA, 3, 6)
	var meat: CoreState = _meal(s, CoreState.MEAT, 0, 2)
	var at: Vector2i = meat.hex
	a.hp -= 4
	engine.pick_core(s, a, meat)
	assert_true(s.cores.has(meat), "it stays")
	assert_eq(meat.hex, at)
	assert_eq(a.hp, engine.max_hp(s, a) - 4)
	assert_eq(_events(s, "meal_left").size(), 1)
	# The cook stops right on it: the meal moves to a free hex beside the ball.
	a.hex = at
	engine.land_on_cores(s, a)
	assert_true(s.cores.has(meat))
	assert_eq(Hex.distance(meat.hex, a.hex), 1)
	# Another hero of its player is not a cook: it eats.
	var b: HeroState = s.hero(BRAVO)
	b.hp -= 3
	b.hex = meat.hex
	engine.land_on_cores(s, b)
	assert_false(s.cores.has(meat))
	assert_eq(b.hp, engine.max_hp(s, b) - 1)


func test_a_helper_puts_a_random_meal_in_the_cooks_range_as_the_turn_ends() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).assists.append("TR-042")
	engine.fx.fire_phase(s, GameState.PHASE_END)
	var meals: Array[CoreState] = engine.meals_of(s, 0)
	assert_eq(meals.size(), 1)
	assert_true(CoreState.MEALS.has(meals[0].special))
	assert_true(engine.reaches_hex(s, a, meals[0].hex))
	assert_eq(meals[0].cook, ALPHA)
	engine.fx.fire_phase(s, GameState.PHASE_END)
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(engine.meals_of(s, 0).size(), 2, "two at most")
	# The cook is not on the map: nothing.
	s = _state()
	s.player(0).assists.append("TR-042")
	s.hero(ALPHA).zone = HeroState.ZONE_STRIP
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(engine.meals_of(s, 0).size(), 0)


# --- SHOT: a straight line from a hero -------------------------------------------------------------------

func test_a_shot_hits_a_hero_with_nothing_between_friend_or_foe() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).assists.append("TR-050")
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 4)
	var b: HeroState = _near(s, BRAVO, ALPHA, 2, 3)
	# Foxtrot stands right behind Echo: Echo is in the way.
	var f: HeroState = _near(s, FOXTROT, ALPHA, 0, 6)
	assert_eq(engine.shot_targets(s, a).map(func(h: HeroState) -> String: return h.id), [BRAVO, ECHO])
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": "", "card": "TR-050", "index": 0})), "")
	assert_eq(str(_ask(s).get("kind", "")), "hero")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), [BRAVO, ECHO])
	assert_ne(_choose(s, 0, FOXTROT), "", "not through another hero")
	var hp: int = e.hp
	assert_eq(_choose(s, 0, ECHO), "")
	assert_eq(e.hp, hp - 1)
	assert_eq(f.hp, engine.max_hp(s, f))
	assert_eq(_events(s, "shot").size(), 1)
	assert_eq(_offered(s, "TR-050"), 0, "once a turn")
	# A friend can be hit too.
	s.abilities_used.clear()
	s.to_act = 0
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": "", "card": "TR-050", "index": 0})), "")
	assert_eq(_choose(s, 0, BRAVO), "")
	assert_eq(b.hp, engine.max_hp(s, b) - 1)


func test_a_wall_stops_a_shot_and_with_nobody_in_line_it_is_not_offered() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).assists.append("TR-050")
	_near(s, ECHO, ALPHA, 0, 4)
	assert_eq(_offered(s, "TR-050"), 1)
	var wall := WallState.new()
	wall.id = "wall:t"
	wall.hexes.append(a.hex + Hex.DIRECTIONS[0] * 2)
	s.walls.append(wall)
	assert_eq(engine.shot_targets(s, a).size(), 0)
	assert_eq(_offered(s, "TR-050"), 0)
	# The hero the shot comes from is not on the map: nothing.
	s.walls.clear()
	a.zone = HeroState.ZONE_STRIP
	assert_eq(_offered(s, "TR-050"), 0)


# --- ANY_COLOR and BAN_TAG -------------------------------------------------------------------------------

func test_a_hero_plays_cards_with_a_tag_in_any_colour() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-051")
	var h: HeroState = s.hero("p0:TR-051")
	h.hp -= 3
	assert_eq(_play(s, 0, "TR-052", h.id), "", "a blue card with the tag, a red hero")
	assert_eq(h.hp, engine.max_hp(s, h) - 2)
	assert_ne(_play(s, 0, "TR-053", h.id), "", "another blue card stays out")
	# A hero without the line plays neither.
	s = _state()
	assert_ne(_play(s, 0, "TR-052", ALPHA), "")


func test_a_tag_is_banned_in_a_battle_against_the_hero() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-054")
	var r: HeroState = s.hero("p0:TR-054")
	_battle(s, PackedStringArray(), r.id)
	assert_string_contains(_play(s, 1, "TR-055", ECHO), "can't be played in a battle against")
	assert_eq(_play(s, 1, "TR-024", ECHO), "", "any other card is fine")
	assert_eq(_play(s, 0, "TR-055", r.id), "", "its own side plays the tag")
	# In a battle it is not in, the tag is played as ever.
	s = _state(GameState.PHASE_POSTROLL, "TR-054")
	_put(s, "p0:TR-054", 2, 2)
	_battle(s, PackedStringArray(), BRAVO)
	catalog.get_card("TR-055").color = "None"
	assert_eq(_play(s, 1, "TR-055", ECHO), "")
	catalog.get_card("TR-055").color = "Red"


# --- STOP_MOVES: an opponent's move near a guarded hero ----------------------------------------------------

func test_the_guard_may_pay_and_the_card_that_would_move_a_hero_does_nothing() -> void:
	var s: GameState = _state()
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 2)
	s.player(1).assists.append("TR-056")
	var at: Vector2i = e.hex
	s.settings.knockback = "grid"
	assert_eq(_play(s, 0, "TR-057", ALPHA), "")
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("type", "")), RulesEngine.DECISION_STOP)
	assert_eq(JsonUtil.as_int(ask.get("player", -1)), 1, "the guard's player is asked")
	assert_eq(JsonUtil.as_int(ask.get("cost", 0)), 2)
	assert_eq(e.hex, at, "nothing has happened yet")
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 1, {"value": true})), "")
	assert_eq(s.player(1).energy, 8)
	assert_eq(e.hex, at, "the card has no effect")
	assert_eq(s.player(0).energy, 9, "it was paid for all the same")
	assert_true(s.player(0).graveyard.has("TR-057"))
	assert_eq(_events(s, "card_stopped").size(), 1)


func test_the_guard_may_let_it_through() -> void:
	var s: GameState = _state()
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 2)
	s.player(1).assists.append("TR-056")
	var at: Vector2i = e.hex
	s.settings.knockback = "grid"
	assert_eq(_play(s, 0, "TR-057", ALPHA), "")
	assert_eq(engine.apply(s, Move.make(Move.PASS, 1)), "")
	assert_eq(s.player(1).energy, 10)
	assert_eq(e.hex, at + Hex.DIRECTIONS[0] * 2, "knocked back as the card says")


func test_the_guard_is_not_asked_when_it_cannot_pay_or_nobody_near_would_move() -> void:
	var s: GameState = _state()
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 2)
	s.player(1).assists.append("TR-056")
	s.settings.knockback = "grid"
	s.player(1).energy = 1
	var at: Vector2i = e.hex
	assert_eq(_play(s, 0, "TR-057", ALPHA), "")
	assert_true(s.pending.is_empty(), "no Energy: not asked")
	assert_eq(e.hex, at + Hex.DIRECTIONS[0] * 2)
	# The hero that would be moved is far from the guarded one: not asked.
	s = _state()
	s.player(1).assists.append("TR-056")
	s.settings.knockback = "grid"
	_put(s, ECHO, 1, 1)
	var f: HeroState = _near(s, FOXTROT, ALPHA, 0, 2)
	assert_gt(Hex.distance(f.hex, s.hero(ECHO).hex), 5)
	at = f.hex
	assert_eq(_play(s, 0, "TR-057", ALPHA), "")
	assert_true(s.pending.is_empty())
	assert_eq(f.hex, at + Hex.DIRECTIONS[0] * 2)
	# A card that moves nobody is never asked about; nor is the guard's own player's card.
	s = _state()
	_near(s, ECHO, ALPHA, 0, 2)
	s.player(1).assists.append("TR-056")
	s.hero(ALPHA).hp -= 2
	assert_eq(_play(s, 0, "TR-024", ALPHA), "playable in the battle phase")
	s.settings.knockback = "grid"
	_near(s, BRAVO, ECHO, 2, 2)
	assert_eq(_play(s, 1, "TR-057", ECHO), "")
	assert_eq(s.pending.filter(func(d: Dictionary) -> bool: return str(d.get("type", "")) == RulesEngine.DECISION_STOP).size(), 0, "its own card")


func test_an_ability_that_would_move_a_hero_can_be_stopped_too() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-058")
	var m: HeroState = s.hero("p0:TR-058")
	var e: HeroState = _near(s, ECHO, m.id, 0, 2)
	s.player(1).assists.append("TR-056")
	s.settings.knockback = "grid"
	var at: Vector2i = e.hex
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": m.id, "card": "TR-058", "index": 0})), "")
	assert_eq(str(_ask(s).get("type", "")), RulesEngine.DECISION_STOP)
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 1, {"value": true})), "")
	assert_eq(e.hex, at)
	assert_eq(_offered(s, "TR-058"), 0, "used all the same")
	# Next turn it is let through.
	s.abilities_used.clear()
	s.to_act = 0
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": m.id, "card": "TR-058", "index": 0})), "")
	assert_eq(engine.apply(s, Move.make(Move.PASS, 1)), "")
	assert_eq(e.hex, at + Hex.DIRECTIONS[0] * 2)


# --- the Roll phase: SWAY and LEAP ------------------------------------------------------------------------

func test_a_card_makes_the_ball_sway_for_the_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	assert_false(engine.sways(s, a))
	var pwr: int = engine.stat(s, a, "pwr")
	var kb: int = engine.stat(s, a, "kb")
	assert_eq(_play(s, 0, "TR-060", ALPHA), "")
	assert_true(engine.sways(s, a))
	assert_false(engine.sways(s, s.hero(ECHO)))
	assert_eq(engine.stat(s, a, "pwr"), pwr + 3000)
	assert_eq(engine.stat(s, a, "kb"), kb + 3)
	assert_eq(_events(s, "swaying").size(), 1)
	assert_true(engine.sways(GameState.from_dict(s.to_dict()), a), "a save keeps it")
	s.reset_turn_data()
	assert_false(engine.sways(s, a), "this turn only")


func _roll_phase(first: String = "TA-001") -> GameState:
	var s: GameState = _state(GameState.PHASE_PREROLL, first)
	s.choices = {0: true, 1: true}
	s.settings.knockback = "grid"
	engine._set_phase(s, GameState.PHASE_ROLL)
	return s


func test_a_leap_is_taken_where_an_aim_goes_and_made_as_the_throws_go_off() -> void:
	var s: GameState = _roll_phase()
	var a: HeroState = s.hero(ALPHA)
	assert_eq(engine.leap_options(s, 0).size(), 0, "no such card in the hand")
	s.player(0).hand.append("TR-061")
	var was: Vector2i = a.hex
	var to: Vector2i = was + Hex.DIRECTIONS[0] * 5
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 6)
	var b: HeroState = _put(s, BRAVO, 0, 0)
	b.hex = to + Hex.DIRECTIONS[2]
	var e_at: Vector2i = e.hex
	var b_at: Vector2i = b.hex
	var offered: Array[Dictionary] = engine.leap_options(s, 0)
	assert_eq(offered.size(), 1)
	assert_eq(str(offered[0]["card"]), "TR-061")
	assert_true(JsonUtil.as_array(offered[0]["hexes"]).has(Hex.to_json(to)))
	assert_false(JsonUtil.as_array(offered[0]["hexes"]).has(Hex.to_json(e.hex)), "an empty space")
	assert_false(JsonUtil.as_array(offered[0]["hexes"]).has(Hex.to_json(was + Hex.DIRECTIONS[3] * 7)), "six at most")
	assert_ne(engine.apply(s, Move.make(Move.AIM, 0, {"leap": Hex.to_json(e.hex), "card": "TR-061"})), "")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"leap": Hex.to_json(to), "card": "TR-061"})), "")
	# Secret until the throws: nothing moved, nothing paid, the card is still in the hand.
	assert_eq(a.hex, was)
	assert_eq(s.player(0).energy, 10)
	assert_true(s.player(0).hand.has("TR-061"))
	assert_eq(JsonUtil.as_dict(JsonUtil.as_dict(NetProtocol.redact(s.to_dict(), 1, catalog).get("aims", {})).get("0", {"x": 1})), {})
	var hp: int = a.hp
	assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_eq(a.hex, to, "it landed")
	assert_eq(s.player(0).energy, 6, "the card is paid as it is played")
	assert_true(s.player(0).graveyard.has("TR-061"))
	assert_eq(a.hp, hp - 1, "the landing costs it 1 DMG")
	assert_eq(e.hex, e_at + Hex.DIRECTIONS[0] * 3, "the opponent next to it flies 3 away")
	assert_eq(b.hex, b_at + Hex.DIRECTIONS[2] * 3, "and so does its own side's hero")
	assert_false(engine._rollers(s).has(a), "it is not thrown as well")
	assert_eq(_events(s, "leapt").size(), 1)


func test_a_leap_with_dmg_hurts_everyone_beside_the_landing_before_they_fly() -> void:
	var s: GameState = _roll_phase()
	var a: HeroState = s.hero(ALPHA)
	var to: Vector2i = a.hex + Hex.DIRECTIONS[0] * 5
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 6)
	var b: HeroState = _put(s, BRAVO, 0, 0)
	b.hex = to + Hex.DIRECTIONS[2]
	var e_at: Vector2i = e.hex
	var b_at: Vector2i = b.hex
	var was: Array[int] = [a.hp, b.hp, e.hp]
	s.player(0).hand.append("TR-071")
	assert_eq(JsonUtil.as_int(engine.leap_options(s, 0)[0]["dmg"]), 1)
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"leap": Hex.to_json(to), "card": "TR-071"})), "")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_eq([a.hp, b.hp, e.hp], [was[0] - 1, was[1] - 1, was[2] - 1], "itself, its own side and the opponent")
	assert_eq(e.hex, e_at + Hex.DIRECTIONS[0] * 3)
	assert_eq(b.hex, b_at + Hex.DIRECTIONS[2] * 3)
	# One the hit KOs is off the table and flies nowhere.
	var t: GameState = _roll_phase()
	var f: HeroState = _near(t, ECHO, ALPHA, 0, 6)
	f.hp = 1
	t.player(0).hand.append("TR-071")
	assert_eq(engine.apply(t, Move.make(Move.AIM, 0, {"leap": Hex.to_json(to), "card": "TR-071"})), "")
	assert_eq(engine.apply(t, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_true(f.is_ko())
	assert_eq(_events(t, "ko").size(), 1)


func test_a_leap_is_not_offered_after_the_roll_or_without_the_energy() -> void:
	var s: GameState = _roll_phase()
	s.player(0).hand.append("TR-061")
	s.player(0).energy = 3
	assert_eq(engine.leap_options(s, 0).size(), 0, "it costs 4")
	s.player(0).energy = 10
	assert_eq(engine.leap_options(s, 0).size(), 1)
	s.rolled = true
	assert_eq(engine.leap_options(s, 0).size(), 0)
	engine._offer_roll_effects(s)
	for d: Dictionary in s.pending:
		assert_false(JsonUtil.as_strings(d.get("cards", [])).has("TR-061"), "nor among the cards for after the roll")
	# A hero that Stays has no leap.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	t.choices = {0: false, 1: true}
	engine._set_phase(t, GameState.PHASE_ROLL)
	t.player(0).hand.append("TR-061")
	assert_eq(engine.leap_options(t, 0).size(), 0)


func test_a_card_throws_one_more_ball_from_the_heros_space_after_its_roll() -> void:
	var s: GameState = _roll_phase()
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 3)
	s.rolled = true
	s.roll_offered = true
	s.aims = {0: {"dir": [1.0, 0.0], "power": 0.5}, 1: {"dir": [1.0, 0.0], "power": 0.5}}
	s.pending.append({"type": RulesEngine.DECISION_ROLL_OFFER, "player": 0, "hero": ALPHA, "at": 0, "abilities": [], "cards": ["TR-062"], "cores": []})
	s.pending.append({"type": RulesEngine.DECISION_ROLL_OFFER, "player": 1, "hero": ECHO, "at": 0, "abilities": [], "cards": [], "cores": []})
	s.player(0).hand.append("TR-062")
	assert_eq(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TR-062", "hero": ALPHA})), "")
	assert_eq(str(s.extra_ball.get("id", "")), "extra:0")
	assert_eq(str(s.extra_ball.get("hero", "")), ALPHA)
	assert_eq(JsonUtil.as_int(s.extra_ball.get("wt", 0)), 3)
	assert_true(s.pending.is_empty(), "the other offer of this stop falls away")
	assert_false(s.awaiting_roll, "its player aims first")
	assert_eq(GameState.from_dict(s.to_dict()).extra_ball, s.extra_ball, "a save keeps it")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "already aimed", "nobody else is thrown")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"dir": [1.0, 0.0], "power": 0.8})), "")
	assert_true(s.awaiting_roll)
	assert_eq(Array(s.pending_rolls), ["extra:0"])
	# The table rolls it: it hit Echo, which moved; the ball itself is nobody's hero and takes no core.
	var plate: CoreState = engine.place_meal(s, a, CoreState.MEAT, a.hex + Hex.DIRECTIONS[4] * 2)
	assert_eq(str(engine.core_touch(s, plate.id, "extra:0")["what"]), "over", "it rolls over what lies on the table")
	var o := RollOutcome.new()
	o.thrower = "extra:0"
	var ball := RollResult.new()
	ball.ball_id = "extra:0"
	ball.thrown = true
	ball.collisions = PackedStringArray([ECHO])
	ball.end_hex = a.hex + Hex.DIRECTIONS[0] * 2
	ball.end_area = BallWorld.Area.MAP
	o.results.append(ball)
	var hit := RollResult.new()
	hit.ball_id = ECHO
	hit.start_hex = e.hex
	hit.end_hex = e.hex + Hex.DIRECTIONS[0] * 2
	hit.end_area = BallWorld.Area.MAP
	o.results.append(hit)
	assert_eq(JsonUtil.as_int(engine.roll_causes(s, o).get(ECHO, -1), -1), 0, "the push is its player's doing")
	var at: Vector2i = a.hex
	assert_eq(engine.apply_roll(s, o), "")
	assert_eq(e.hex, hit.end_hex)
	assert_eq(a.hex, at, "the hero it came from stays")
	assert_true(s.extra_ball.is_empty(), "gone as it stops")
	assert_eq(_events(s, "extra_ball_gone").size(), 1)
	assert_true(s.rolled)



func test_the_bot_leaps_where_it_sends_an_opponent_flying() -> void:
	var tuning: PhysicsTuning = PhysicsTuning.load_default()
	var positions: Dictionary[String, Vector2] = {}
	var leapt: int = 0
	for seed_: int in [1, 2, 3, 4, 5, 6]:
		var s: GameState = _roll_phase()
		var e: HeroState = s.hero(ECHO)
		# The opponent stands at the edge of the map: a hit there sends it over.
		e.zone = HeroState.ZONE_MAP
		for d: int in 6:
			var far: Vector2i = s.hero(ALPHA).hex
			while s.map().contains(far + Hex.DIRECTIONS[d]):
				far += Hex.DIRECTIONS[d]
			if Hex.distance(far, s.hero(ALPHA).hex) <= 6:
				e.hex = far
				break
		s.player(0).hand.append("TR-061")
		var m: Move = Bot.new(seed_, Bot.Level.HARD).next_move(engine, s, 0, positions, tuning)
		assert_not_null(m)
		if m.data.has("leap"):
			leapt += 1
			assert_eq(str(m.data.get("card", "")), "TR-061")
			assert_eq(Hex.distance(JsonUtil.as_hex(m.data["leap"]), e.hex), 1, "right beside it")
		assert_eq(engine.apply(s, m), "")
	assert_gt(leapt, 3, "worth more than a throw")
	# Nobody in reach of it: the card stays in the hand.
	var t: GameState = _roll_phase()
	t.hero(ECHO).zone = HeroState.ZONE_STRIP
	t.player(0).hand.append("TR-061")
	assert_true(Bot.new(1, Bot.Level.HARD).next_move(engine, t, 0, positions, tuning).data.has("dir"))


func test_the_bot_throws_the_extra_ball_at_the_nearest_opponent() -> void:
	var s: GameState = _roll_phase()
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 4)
	s.rolled = true
	s.aims = {0: {"skip": true}, 1: {"skip": true}}
	assert_eq(engine.roll_extra_ball(s, 0, 3, "TR-062"), "")
	var positions: Dictionary[String, Vector2] = {}
	var m: Move = Bot.new(1, Bot.Level.HARD).next_move(engine, s, 0, positions, PhysicsTuning.load_default())
	var d: Array = JsonUtil.as_array(m.data.get("dir"))
	var way: Vector2 = (s.map().to_world(e.hex) - s.map().to_world(s.hero(ALPHA).hex)).normalized()
	assert_gt(Vector2(JsonUtil.as_float(d[0]), JsonUtil.as_float(d[1])).dot(way), 0.95)
	assert_eq(engine.apply(s, m), "")
	assert_true(s.awaiting_roll)


# --- a leap onto a core (Marko 2026-12-27) ---------------------------------------------------------------

func _core_on(s: GameState, a: Vector2i) -> CoreState:
	var c := CoreState.new()
	c.id = "core:t"
	c.card_id = "CR1-001"
	c.kind = "pwr"
	s.cores.append(c)
	c.place = CoreState.ON_FIELD
	c.hex = a
	return c


func test_a_core_a_leap_lands_on_flies_off_and_is_not_picked_up() -> void:
	var seen: Dictionary[String, bool] = {}
	for seed_: int in range(1, 40):
		var s: GameState = _roll_phase()
		s.settings.core_rules = MatchSettings.CORES_SPENT
		s.rng_state = seed_ * 7919
		var a: HeroState = s.hero(ALPHA)
		var to: Vector2i = a.hex + Hex.DIRECTIONS[0] * 5
		var c: CoreState = _core_on(s, to)
		# A hero right beside the core may catch it.
		var e: HeroState = _near(s, ECHO, ALPHA, 0, 6)
		s.player(0).hand.append("TR-061")
		assert_true(JsonUtil.as_array(engine.leap_options(s, 0)[0]["hexes"]).has(Hex.to_json(to)))
		assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"leap": Hex.to_json(to), "card": "TR-061"})), "")
		assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
		assert_eq(a.hex, to)
		assert_eq(a.cores.size(), 0, "it picks up nothing")
		assert_eq(_events(s, "core_kicked").size(), 1)
		var path: Array = JsonUtil.as_array(_events(s, "core_kicked")[0]["path"])
		assert_eq(JsonUtil.as_hex(path[0]), to)
		assert_true(path.size() <= 4, "as far as the heroes beside it: 3")
		var took: Array[Dictionary] = _events(s, "core_activated")
		if not took.is_empty():
			# It flies off the table a moment later, and the core falls off it as at any ring-out.
			assert_eq(str(took[0]["hero"]), e.id)
			assert_eq(path.size(), 2)
			seen["caught"] = true
		else:
			assert_eq(c.place, CoreState.ON_FIELD)
			assert_ne(c.hex, to)
			seen["lands"] = true
	assert_true(seen.has("caught"), "some fly into the hero beside it")
	assert_true(seen.has("lands"), "some come down on the table")


func test_a_worn_core_flies_off_a_hero_and_keeps_its_face() -> void:
	for seed_: int in range(1, 20):
		var s: GameState = _roll_phase()
		s.settings.core_rules = MatchSettings.CORES_WORN
		s.rng_state = seed_ * 104729
		var a: HeroState = s.hero(ALPHA)
		var to: Vector2i = a.hex + Hex.DIRECTIONS[0] * 5
		var c: CoreState = _core_on(s, to)
		c.face_up = false
		_near(s, ECHO, ALPHA, 0, 6)
		s.player(0).hand.append("TR-061")
		assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"leap": Hex.to_json(to), "card": "TR-061"})), "")
		assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
		assert_eq(c.place, CoreState.ON_FIELD, "nobody takes it in the air")
		assert_ne(c.hex, to)
		assert_false(c.face_up)


func test_a_core_in_its_crystal_and_a_meal_are_not_landed_on() -> void:
	var s: GameState = _roll_phase()
	s.settings.core_rules = MatchSettings.CORES_SPENT
	var to: Vector2i = s.hero(ALPHA).hex + Hex.DIRECTIONS[0] * 5
	var c: CoreState = _core_on(s, to)
	s.player(0).hand.append("TR-061")
	c.locked = true
	assert_false(JsonUtil.as_array(engine.leap_options(s, 0)[0]["hexes"]).has(Hex.to_json(to)))
	c.locked = false
	c.special = "meat"
	assert_false(JsonUtil.as_array(engine.leap_options(s, 0)[0]["hexes"]).has(Hex.to_json(to)))
