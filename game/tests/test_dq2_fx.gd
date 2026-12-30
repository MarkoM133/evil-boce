extends GutTest
## The fx words that came with the second quest set (2026-12-09), each on a small made-up card with an fx line of
## its own, played through the real moves.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"   # Red, RNG 3, {Haki}
const BRAVO: String = "p0:TA-002"   # Blue
const CHARLIE: String = "p0:TA-003" # Green
const ECHO: String = "p1:TB-001"    # Red
const FOXTROT: String = "p1:TB-002" # Cyan

const HERO: Dictionary = {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2}

## Test cards on top of the fixtures.
const CARDS: Array = [
	# Conditions.
	{"id": "TQ-001", "name": "Flare", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF HAS_EVO: BUFF SELF PWR 2000"},
	{"id": "TQ-002", "name": "Slayer", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE IF OPP_TAG {Haki}: BUFF EQUIPPED PWR 3000"},
	{"id": "TQ-003", "name": "Brawler", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "PASSIVE IF TWO_ON_ONE: BUFF SELF PWR 3000"},
	{"id": "TQ-004", "name": "Alpha, Raging", "type": "Evolution", "color": "Red", "cost": 3, "hero": "Alpha", "evo": 1, "traits": ["Haki"],
		"stats": {"hp": 12, "dmg": 4, "pwr": 3000, "rng": 3, "kb": 2}, "fx": "END IF NO_BATTLE: REMOVE_EVO SELF"},
	{"id": "TQ-005", "name": "Miser", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "END IF PUT_ENERGY: HEAL SELF 1"},
	{"id": "TQ-006", "name": "Spoils", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE KO_LAST_TURN\nPREROLL: SET_COST ME 1 TURN NEXT"},
	{"id": "TQ-007", "name": "Captain", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: BUFF ALL_FRIENDLY PWR 1000 WITH {Haki} WEARS {Sword}\nPASSIVE INSTEAD IF IN_PLAY {Helper One} {Helper Two}: BUFF ALL_FRIENDLY PWR 2000 WITH {Haki} WEARS {Sword}"},
	{"id": "TQ-008", "name": "Squad", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE IF ALLIES {Haki} 2: BUFF ALL_FRIENDLY_IN_BATTLE PWR 1000 WITH {Haki}\nPASSIVE INSTEAD IF ALLIES {Haki} 3: BUFF ALL_FRIENDLY_IN_BATTLE PWR 2000 WITH {Haki}"},
	{"id": "TQ-009", "name": "Reforged", "type": "Equipment", "color": "Red", "cost": 2, "traits": ["General"], "bonus": {"pwr": 1000},
		"fx": "PLAY: REQUIRE GRAVE_CARD {Red Blade}"},
	{"id": "TQ-010", "name": "Reaper", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF WIN_HALF: CHARGE ME 2"},
	# Cards that stay on.
	{"id": "TQ-011", "name": "Alpha, Eternal", "type": "Evolution", "color": "Red", "cost": 3, "hero": "Alpha", "evo": 1, "traits": ["Haki"],
		"stats": {"hp": 12, "dmg": 4, "pwr": 3000, "rng": 3, "kb": 2}, "fx": "PASSIVE: PERMANENT"},
	{"id": "TQ-012", "name": "Old Sash", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General", "Sword"],
		"fx": "PASSIVE: PERMANENT RING_OUT\nPASSIVE: COST ME -1 {Haki} FIRST"},
	{"id": "TQ-013", "name": "Disarm", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 9000},
		"fx": "BATTLE IF WIN: REMOVE_EQUIP ENEMY {Sword}"},
	{"id": "TQ-014", "name": "Shred", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 9000},
		"fx": "BATTLE IF WIN: REMOVE_EQUIP ENEMY {Sword} ALL"},
	# The deck, the graveyard and heroes that are out.
	{"id": "TQ-015", "name": "Second Wind", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: REVIVE 5"},
	{"id": "TQ-016", "name": "Search", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: DIG 5 {Sword}; DAMAGE_MOD SELF -1 TURN"},
	{"id": "TQ-017", "name": "Seer", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "START: SCRY"},
	# Numbers.
	{"id": "TQ-018", "name": "All In", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: BUFF SELF PWR 2000 PER HP 2; BUFF SELF DMG 1 PER HP 2; SET_HP_LATER SELF 1"},
	{"id": "TQ-019", "name": "Echo Punch", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: BUFF SELF DMG 1 PER OPP_HP 2"},
	{"id": "TQ-020", "name": "Lancer", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO,
		"fx": "BATTLE IF WIN: MOVE SELF 1 PER GRAVE {Sword} 2 MAY"},
	# What cards cost.
	{"id": "TQ-021", "name": "Squire", "type": "Hero", "color": "Blue", "wt": 2, "stats": HERO, "fx": "PASSIVE: COST ME -1 FOR {Alpha}"},
	{"id": "TQ-022", "name": "Mentors", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE ONCE: COST ME -1 FOR {Alpha} IN BATTLE"},
	{"id": "TQ-023", "name": "Tax", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: COST OPP 2 NOT {Sword} TURN"},
	{"id": "TQ-024", "name": "Finisher", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: BUFF SELF DMG 3; SET_COST ME 1 {Sword} NEXT LATER IF_KO"},
	{"id": "TQ-030", "name": "Great Sword", "type": "Equipment", "color": "Red", "cost": 4, "traits": ["General"], "bonus": {"pwr": 2000},
		"fx": "PLAY: TRADE_IN {Red Cloak} -2"},
	{"id": "TQ-032", "name": "Prize Ring", "type": "Stage", "fx": "REVEAL: BATTLE_PRIZE -3 EQUIPMENT"},
	# Counting, statuses, the stage.
	{"id": "TQ-025", "name": "Patience", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: BUFF ALL_FRIENDLY PWR 2000 WITH {Haki}\nBATTLE IF LOSE: TALLY 2; KO ALL_FRIENDLY PICK BY_OPP; SACRIFICE"},
	{"id": "TQ-026", "name": "Slime", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 9000},
		"fx": "BATTLE IF WIN: STATUS ENEMY NO_CARDS 2 HURT"},
	{"id": "TQ-027", "name": "Ward", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: STATUS SELF WARDED TURN; HEAL SELF 1"},
	{"id": "TQ-028", "name": "Smoke", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL: REQUIRE ON_STAGE\nPOSTROLL: LOCK_STAGE 2"},
	{"id": "TQ-070", "name": "Lever", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: MOVE_STAGE 5"},
	{"id": "TQ-035", "name": "Mudslide", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 1000},
		"fx": "BATTLE: TERRAIN Mud ENEMY 2"},
	# Abilities.
	{"id": "TQ-029", "name": "Mimic", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: COPY_ABILITY ENEMY TURN"},
	{"id": "TQ-031", "name": "Smith", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: COST ME -2 {Sword}\nBATTLE OPTIONAL: MELT {General} {Sword}; BUFF ALL_FRIENDLY DMG 2 PICK PER COUNT; TUCK 5"},
	{"id": "TQ-071", "name": "Late Smith", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN_FIRST: MELT {General} {Sword}; BUFF SELF DMG 2 PER COUNT; TUCK 5"},
	{"id": "TQ-072", "name": "Heavy Sword", "type": "Equipment", "color": "Red", "cost": 2, "traits": ["General", "Sword"], "bonus": {"dmg": 1}},
	{"id": "TQ-073", "name": "Last Blow", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 1000},
		"fx": "BATTLE IF WIN_FIRST: MELT {General} {Sword}; BUFF SELF DMG 1 PER COUNT"},
	{"id": "TQ-074", "name": "Swordsman", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "traits": ["Sword"],
		"fx": "POSTROLL ONCE OPTIONAL: DEACTIVATE_CORE SELF 1; COST ME -3 {Sword} TURN NEXT"},
	{"id": "TQ-075", "name": "Costly Sword", "type": "Equipment", "color": "Red", "cost": 8, "traits": ["Sword"]},
	{"id": "TQ-077", "name": "Her Sword", "type": "Equipment", "color": "Red", "cost": 5, "traits": ["Echo", "Sword"]},
	{"id": "TQ-076", "name": "Swordmaker", "type": "Assist", "color": "Red", "cost": 8, "traits": ["General", "Sword"], "fx": "PASSIVE: BUFF ALL_FRIENDLY PWR 1000"},
	{"id": "TQ-033", "name": "Judge", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO,
		"fx": "BATTLE ONCE OPTIONAL: DISCARD_FOR_LAST; NEGATE_LAST"},
	{"id": "TQ-036", "name": "Healer", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "BATTLE RANGE IF WIN: HEAL FRIENDLY 1"},
	{"id": "TQ-037", "name": "Healer, Fallen", "type": "Evolution", "hero": "Healer", "evo": 1, "color": "Red", "cost": 1, "stats": HERO,
		"fx": "BATTLE IF WIN: DAMAGE SELF 1"},
	{"id": "TQ-038", "name": "Healing Rest", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: HEAL SELF 3"},
	# Plain cards the tests lean on.
	{"id": "TQ-040", "name": "Spare Sword", "type": "Equipment", "color": "Red", "cost": 2, "traits": ["General", "Sword"]},
	{"id": "TQ-041", "name": "Tank", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "PASSIVE: BUFF SELF PWR 3000"},
	{"id": "TQ-042", "name": "Cadet", "type": "Hero", "color": "Blue", "wt": 2, "traits": ["Haki"], "stats": HERO},
	# Weight and walking.
	{"id": "TQ-050", "name": "Plate", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: BUFF EQUIPPED WGT 1
ROLL: WALK EQUIPPED 3"},
	{"id": "TQ-051", "name": "Heavy", "type": "Hero", "color": "Red", "wt": 3, "stats": HERO},
	# The rulings of 2026-12-09.
	{"id": "TQ-060", "name": "Jab", "type": "Action", "color": "Red", "cost": 1, "traits": ["General", "Haki"], "bonus": {"pwr": 1000}},
	{"id": "TQ-062", "name": "Hook", "type": "Action", "color": "Red", "cost": 2, "traits": ["General", "Haki"], "bonus": {"pwr": 1000}},
	{"id": "TQ-061", "name": "Shove", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF LOSE: KNOCKBACK ENEMY 1"},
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


## Passes the card round and answers what the battle asks: damage on the first hero named, a choice with `pick`
## (the first option when null). `stop`: leaves the first choice unanswered, for the test to look at.
func _fight(s: GameState, pick: Variant = null, stop: bool = false) -> void:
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
		elif stop:
			return
		else:
			var value: Variant = pick if pick != null else (0 if str(d.get("kind", "")) == "option" else JsonUtil.as_array(d.get("options", []))[0])
			assert_eq(engine.apply(s, Move.make(Move.CHOOSE, who, {"value": value})), "")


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


func _stronger(s: GameState, id: String, by: int = 5000) -> void:
	var h: HeroState = s.hero(id)
	h.add_bonus(h.phase_bonus, "pwr", by)


func _triggered(s: GameState, card: String) -> bool:
	return _events(s, "triggered").any(func(e: Dictionary) -> bool: return str(e.get("card", "")) == card)


# --- Conditions -------------------------------------------------------------------------------------

func test_has_evo_counts_only_for_a_hero_with_an_evolution_on() -> void:
	var s: GameState = _state()
	_battle(s)
	var a: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, 0, "TQ-001", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), 2000, "the base hero gets nothing")
	a.evolutions.append("TA-012")
	assert_eq(_play(s, 0, "TQ-001", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), 3000 + 2000)


func test_opp_tag_holds_while_an_opponent_with_the_tag_is_in_the_heros_battle() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	e.equipment.append("TQ-002")
	assert_eq(engine.stat(s, e, "pwr"), 2000, "outside a battle")
	_battle(s)
	assert_eq(engine.stat(s, e, "pwr"), 5000, "Alpha carries the tag")
	# Against a hero without the tag: nothing.
	var t: GameState = _state()
	t.hero(ALPHA).equipment.append("TQ-002")
	_battle(t)
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 2000)


func test_two_on_one_needs_a_friend_in_the_battle_and_a_single_opponent() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-003")
	var lead: String = "p0:TQ-003"
	_battle(s, PackedStringArray(), lead)
	assert_eq(engine.stat(s, s.hero(lead), "pwr"), 2000, "one on one")
	_battle(s, PackedStringArray([BRAVO]), lead)
	assert_eq(engine.stat(s, s.hero(lead), "pwr"), 5000)
	_battle(s, PackedStringArray([BRAVO, FOXTROT]), lead)
	assert_eq(engine.stat(s, s.hero(lead), "pwr"), 2000, "two opponents")


func test_no_battle_takes_the_evolution_off_at_the_end_of_a_turn_without_one() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.evolutions.append("TQ-004")
	s.battles = [{"heroes": [ALPHA, ECHO], "resolved": true}]
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(a.evolutions.size(), 1, "it fought this turn")
	s.battles = []
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(a.evolutions.size(), 0)
	assert_true(s.player(0).graveyard.has("TQ-004"))


func test_put_energy_fires_as_the_players_energy_goes_into_the_stage_the_hero_stands_on() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-005")
	var m: HeroState = s.hero("p0:TQ-005")
	m.hp = 5
	var st: StageState = _stage(s, "TS-001", m.hex)
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(m.hp, 5, "the End phase alone does nothing")
	engine._put_energy(s, 0, st, 1)
	assert_eq(m.hp, 6)
	# Energy into another stage, or another player's energy: nothing.
	var far: StageState = _stage(s, "TS-002", m.hex + Hex.DIRECTIONS[0] * 6)
	engine._put_energy(s, 0, far, 1)
	engine._put_energy(s, 1, st, 1)
	assert_eq(m.hp, 6)


func test_a_ko_is_written_down_with_the_side_that_dealt_it() -> void:
	var s: GameState = _state()
	engine.fall(s, s.hero(FOXTROT), ALPHA)
	assert_eq(s.kos.size(), 1)
	assert_eq(engine.ko_count(s, 0, s.turn), 1)
	assert_eq(engine.ko_count(s, 1, s.turn), 0)
	assert_eq(engine.ko_count(s, 0, s.turn - 1), 0)
	# A KO nobody dealt (a trap, a ring-out) is nobody's.
	engine.fall(s, s.hero(CHARLIE), "trap")
	assert_eq(engine.ko_count(s, 1, s.turn), 0)
	var back: GameState = GameState.from_dict(s.to_dict())
	assert_eq(back.kos.size(), 2)
	assert_eq(engine.ko_count(back, 0, back.turn), 1)


func test_a_card_that_needs_a_ko_last_turn_sets_the_next_cards_price() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	assert_ne(_play(s, 0, "TQ-006"), "", "nobody was KO'd last turn")
	s.kos.append({"turn": s.turn - 1, "hero": FOXTROT, "team": 0})
	assert_eq(_play(s, 0, "TQ-006"), "")
	assert_eq(p.energy, 9)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-013"), a), 1, "5 becomes 1")
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-012"), a), 1)
	assert_eq(_play(s, 0, "TA-012", ALPHA), "")
	assert_eq(p.energy, 8)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-013"), a), 5, "the next card only")


func test_in_play_and_wears_narrow_a_passive_to_the_heroes_it_names() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3)
	s.player(0).assists.append("TQ-007")
	assert_eq(engine.stat(s, a, "pwr"), 2000, "no Sword on")
	a.equipment.append("TQ-040")
	b.equipment.append("TQ-040")
	assert_eq(engine.stat(s, a, "pwr"), 3000)
	assert_eq(engine.stat(s, b, "pwr"), 3000, "Bravo does not carry the tag")
	s.player(0).assists.append("TA-030")
	assert_eq(engine.stat(s, a, "pwr"), 3000, "one of the two named cards is not enough")
	s.player(0).assists.append("TA-031")
	assert_eq(engine.stat(s, a, "pwr"), 4000, "2000 instead of 1000")


func test_allies_counts_the_players_heroes_with_the_tag_in_the_battle() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TQ-008")
	s.hero(BRAVO).card_id = "TQ-042"
	s.hero(CHARLIE).card_id = "TQ-042"
	_battle(s)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000, "alone")
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 3000)
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), 3000)
	_battle(s, PackedStringArray([BRAVO, CHARLIE]))
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 4000, "three of them: 2000 instead")
	s.phase = GameState.PHASE_POSTROLL
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000, "only in the battle")


func test_grave_card_lets_an_equipment_be_played_only_with_the_named_card_in_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	assert_ne(_play(s, 0, "TQ-009", ALPHA), "")
	assert_false(s.hero(ALPHA).equipment.has("TQ-009"))
	s.player(0).graveyard.append("TA-020")
	assert_eq(_play(s, 0, "TQ-009", ALPHA), "")
	assert_true(s.hero(ALPHA).equipment.has("TQ-009"))


func test_win_half_looks_at_the_losers_hp_as_the_winner_is_named() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TQ-010")
	s.hero(ECHO).hp = 5
	_battle(s)
	_stronger(s, ALPHA)
	_fight(s)
	assert_true(_triggered(s, "TQ-010"), "5 of 10 is half")
	# The battle event carries the HP as the winner is named, for the band that names the winner.
	var told: Array = []
	for e: Dictionary in s.log:
		if str(e.get("type", "")) == "battle":
			told = JsonUtil.as_array(JsonUtil.as_dict(e.get("hp", {})).get(ECHO, []))
	assert_eq(told, [5, 10])
	var t: GameState = _state()
	t.player(0).assists.append("TQ-010")
	t.hero(ECHO).hp = 6
	_battle(t)
	_stronger(t, ALPHA)
	_fight(t)
	assert_false(_triggered(t, "TQ-010"), "6 of 10 before the hit, whatever it is after")
	# Losing with the Assist in play: nothing.
	var u: GameState = _state()
	u.player(0).assists.append("TQ-010")
	u.hero(ECHO).hp = 3
	_battle(u)
	_stronger(u, ECHO)
	_fight(u)
	assert_false(_triggered(u, "TQ-010"))


# --- Cards that stay on -----------------------------------------------------------------------------

func test_a_permanent_evolution_is_not_removed_by_a_card() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.evolutions.append("TQ-011")
	_near(s, ECHO, ALPHA, 0)
	var line: FxEffect = FxEffect.parse_line("POSTROLL: REMOVE_EVO ENEMY")
	assert_ne(engine.fx.run(s, {"player": 1, "hero": ECHO, "card": "TX-010", "stage": ""}, line), "", "nobody to pick")
	assert_eq(a.evolutions.size(), 1)
	engine.fx.run(s, {"player": 0, "hero": ALPHA, "card": "TX-010", "stage": ""}, FxEffect.parse_line("POSTROLL: REMOVE_EVO SELF"))
	assert_eq(a.evolutions.size(), 1)
	# A KO still takes it.
	engine.fall(s, a, ECHO)
	assert_eq(a.evolutions.size(), 0)


func test_remove_equip_takes_one_equipment_with_the_tag_and_all_takes_them_all() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	e.equipment = PackedStringArray(["TA-020", "TA-024"])
	_battle(s)
	assert_eq(_play(s, 0, "TQ-013", ALPHA), "")
	_fight(s)
	assert_eq(Array(e.equipment), ["TA-020"], "the Sword goes, the other card stays")
	assert_true(s.player(1).graveyard.has("TA-024"))
	# Two of them: its player says which.
	var t: GameState = _state()
	var e2: HeroState = t.hero(ECHO)
	e2.equipment = PackedStringArray(["TA-024", "TQ-040"])
	_battle(t)
	assert_eq(_play(t, 0, "TQ-013", ALPHA), "")
	_fight(t, null, true)
	assert_eq(str(_ask(t).get("kind", "")), "card")
	assert_eq(JsonUtil.as_int(_ask(t).get("player", -1)), 0)
	assert_eq(_choose(t, 0, "TQ-040"), "")
	assert_eq(Array(e2.equipment), ["TA-024"])
	# ALL: every one, but never a card that cannot be removed.
	var u: GameState = _state()
	var e3: HeroState = u.hero(ECHO)
	e3.equipment = PackedStringArray(["TA-024", "TQ-040", "TQ-012", "TA-020"])
	_battle(u)
	assert_eq(_play(u, 0, "TQ-014", ALPHA), "")
	_fight(u)
	assert_eq(Array(e3.equipment), ["TQ-012", "TA-020"])


func test_remove_equip_is_nothing_against_a_hero_with_only_a_permanent_card() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	e.equipment = PackedStringArray(["TQ-012"])
	_battle(s)
	assert_eq(_play(s, 0, "TQ-013", ALPHA), "")
	_fight(s)
	assert_eq(Array(e.equipment), ["TQ-012"])


func test_a_ring_out_leaves_the_equipment_that_says_so_and_a_ko_takes_it() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TA-020", "TQ-012"])
	s.player(0).hand = PackedStringArray()
	engine.ring_out(s, a, "edge")
	assert_eq(Array(a.equipment), ["TQ-012"])
	assert_true(s.player(0).graveyard.has("TA-020"))
	a.zone = HeroState.ZONE_MAP
	engine.fall(s, a, ECHO)
	assert_eq(a.equipment.size(), 0)
	assert_true(s.player(0).graveyard.has("TQ-012"))


# --- The deck, the graveyard and heroes that are out ------------------------------------------------

func test_revive_brings_a_kod_hero_back_into_its_start_zone() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	assert_ne(_play(s, 0, "TQ-015"), "", "nobody is out")
	var b: HeroState = s.hero(BRAVO)
	engine.fall(s, b, ECHO)
	assert_true(b.is_ko())
	assert_eq(_play(s, 0, "TQ-015"), "")
	assert_eq(b.zone, HeroState.ZONE_STRIP)
	assert_eq(b.hp, 5)
	assert_eq(_events(s, "revived").size(), 1)
	# Two out: its player says who.
	engine.fall(s, b, ECHO)
	engine.fall(s, s.hero(CHARLIE), ECHO)
	assert_eq(_play(s, 0, "TQ-015"), "")
	assert_eq(str(_ask(s).get("kind", "")), "option")
	assert_eq(JsonUtil.as_array(_ask(s).get("options", [])).size(), 2)
	assert_eq(_choose(s, 0, 1), "")
	assert_true(b.is_ko())
	assert_eq(s.hero(CHARLIE).zone, HeroState.ZONE_STRIP)
	assert_eq(s.hero(CHARLIE).hp, 5)


func test_dig_shows_its_player_the_top_cards_and_one_with_the_tag_may_go_to_the_hand() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	p.deck = PackedStringArray(["TA-040", "TA-024", "TA-041", "TQ-040", "TA-043", "TA-020", "TA-021"])
	p.hand = PackedStringArray()
	_battle(s)
	assert_eq(_play(s, 0, "TQ-016", ALPHA), "")
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "option")
	assert_true(JsonUtil.as_bool(ask.get("private", false)), "only its player sees the cards")
	assert_eq(JsonUtil.as_array(ask.get("options", [])), ["Take none", "Take Blue Sword", "Take Spare Sword"])
	assert_eq(JsonUtil.as_array(ask.get("fits", [])), [1, 3], "where those two stand among the five")
	assert_eq(str(ask.get("tag", "")), "Sword")
	var theirs: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 1)["pending"])[0])
	assert_false(theirs.has("fits"), "the other player does not learn which fit")
	assert_false(JSON.stringify(theirs.get("cards", [])).contains("TA-024"))
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(Array(p.hand), ["TQ-040"])
	assert_eq(p.deck.size(), 6)
	assert_eq(p.deck[0], "TA-020", "the sixth card is on top now")
	var bottom: Array = Array(p.deck.slice(2))
	bottom.sort()
	assert_eq(bottom, ["TA-024", "TA-040", "TA-041", "TA-043"], "the rest went under")
	assert_eq(_events(s, "card_shown").size(), 1, "the card taken is shown to everyone")
	assert_true(JsonUtil.as_bool(JsonUtil.as_dict(_events(s, "card_shown")[0]).get("found", false)), "and marked as found in a search")
	assert_true(s.pending.is_empty())
	# Taking none: all five go under.
	var t: GameState = _state()
	var q: PlayerState = t.player(0)
	q.deck = PackedStringArray(["TA-040", "TA-024", "TA-041", "TQ-040", "TA-043", "TA-020"])
	q.hand = PackedStringArray()
	_battle(t)
	assert_eq(_play(t, 0, "TQ-016", ALPHA), "")
	assert_eq(_choose(t, 0, 0), "")
	assert_eq(q.hand.size(), 0)
	assert_eq(q.deck[0], "TA-020")
	assert_eq(q.deck.size(), 6)


func test_scry_lets_its_player_put_the_top_card_on_the_bottom() -> void:
	var s: GameState = _state(GameState.PHASE_START, "TQ-017")
	var p: PlayerState = s.player(0)
	p.deck = PackedStringArray(["TA-040", "TA-041", "TA-043"])
	engine.fx.fire_phase(s, GameState.PHASE_START)
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "option")
	assert_true(JsonUtil.as_bool(ask.get("private", false)))
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(Array(p.deck), ["TA-041", "TA-043", "TA-040"])
	engine.fx.fire_phase(s, GameState.PHASE_START)
	assert_eq(_choose(s, 0, 0), "")
	assert_eq(Array(p.deck), ["TA-041", "TA-043", "TA-040"], "kept on top")


## Marko 2026-12-21, online: while the other player looked at their top card (Merle), the host's hero pick was refused
## ("waiting for player 1") as often as it was confirmed. A look at one's own deck holds nobody else's pick.
func test_a_look_at_the_deck_in_the_start_phase_does_not_hold_the_other_players_pick() -> void:
	var s: GameState = _state(GameState.PHASE_START, "TQ-017")
	s.active.clear()
	s.choices.clear()
	s.player(0).deck = PackedStringArray(["TA-040", "TA-041", "TA-043"])
	engine.fx.fire_phase(s, GameState.PHASE_START)
	assert_true(JsonUtil.as_bool(_ask(s).get("private", false)))
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 1, {"hero": ECHO, "roll": false})), "", "the other player picks meanwhile")
	assert_eq(s.phase, GameState.PHASE_START, "the phase waits for the look")
	assert_ne(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": "p0:TQ-017", "roll": false})), "", "the one who looks answers first")
	assert_eq(_choose(s, 0, 0), "")
	assert_eq(engine.apply(s, Move.make(Move.SELECT, 0, {"hero": "p0:TQ-017", "roll": false})), "")
	assert_eq(s.phase, GameState.PHASE_PREROLL)


# --- Numbers ----------------------------------------------------------------------------------------

func test_per_hp_counts_each_two_hp_and_the_hero_is_at_1_hp_as_the_turn_ends() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.hp = 7
	_battle(s)
	assert_eq(_play(s, 0, "TQ-018", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), 2000 + 3 * 2000)
	assert_eq(engine.stat(s, a, "dmg"), 3 + 3)
	assert_eq(a.hp, 7)
	engine._end_hp(s)
	assert_eq(a.hp, 1)


func test_per_opp_hp_counts_the_opponent_with_the_most_hp_in_the_battle() -> void:
	var s: GameState = _state()
	s.hero(ECHO).hp = 5
	s.hero(FOXTROT).hp = 9
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TQ-019", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 3 + 4)


func test_a_winner_may_move_a_space_for_each_two_cards_in_the_graveyard_or_stay() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-020")
	var lead: String = "p0:TQ-020"
	var l: HeroState = s.hero(lead)
	s.player(0).graveyard = PackedStringArray(["TA-024", "TQ-040", "TA-024", "TQ-040", "TA-024"])
	_battle(s, PackedStringArray(), lead)
	_stronger(s, lead)
	_fight(s, null, true)
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "hex")
	var options: Array = JsonUtil.as_array(ask.get("options", []))
	assert_true(options.has(Hex.to_json(l.hex)), "it may stay")
	assert_true(options.has(Hex.to_json(l.hex + Hex.DIRECTIONS[3] * 2)), "five cards: two spaces")
	assert_false(options.has(Hex.to_json(l.hex + Hex.DIRECTIONS[3] * 3)))
	var to: Vector2i = l.hex + Hex.DIRECTIONS[3] * 2
	assert_eq(_choose(s, 0, Hex.to_json(to)), "")
	assert_eq(l.hex, to)
	# Staying is an answer; with too few cards there is no question.
	var t: GameState = _state(GameState.PHASE_POSTROLL, "TQ-020")
	var l2: HeroState = t.hero(lead)
	t.player(0).graveyard = PackedStringArray(["TA-024", "TQ-040"])
	_battle(t, PackedStringArray(), lead)
	_stronger(t, lead)
	_fight(t, null, true)
	var was: Vector2i = l2.hex
	assert_eq(_choose(t, 0, Hex.to_json(was)), "")
	assert_eq(l2.hex, was)
	var u: GameState = _state(GameState.PHASE_POSTROLL, "TQ-020")
	u.player(0).graveyard = PackedStringArray(["TA-024"])
	_battle(u, PackedStringArray(), lead)
	_stronger(u, lead)
	_fight(u, null, true)
	assert_true(u.pending.is_empty() or str(_ask(u).get("kind", "")) != "hex")


# --- What cards cost --------------------------------------------------------------------------------

func test_cards_played_for_a_named_hero_cost_less() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var p: PlayerState = s.player(0)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3)
	b.card_id = "TQ-021"
	var blade: CardDef = catalog.get_card("TA-020")
	assert_eq(engine.card_cost(s, p, blade, s.hero(ALPHA)), 1)
	assert_eq(engine.card_cost(s, p, blade, b), 2, "a card for another hero")


func test_a_once_per_turn_discount_in_the_battle_phase_is_used_up_by_the_card_it_counted_for() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	p.assists.append("TQ-022")
	var strike: CardDef = catalog.get_card("TA-049")
	assert_eq(engine.card_cost(s, p, strike, a), 3, "not in the Battle phase")
	_battle(s)
	assert_eq(engine.card_cost(s, p, strike, a), 2)
	assert_eq(engine.card_cost(s, p, strike, s.hero(BRAVO)), 3, "a card for another hero")
	assert_eq(_play(s, 0, "TA-049", ALPHA), "")
	assert_eq(p.energy, 8)
	assert_eq(engine.card_cost(s, p, strike, a), 3, "once per turn")
	s.reset_turn_data()
	assert_eq(engine.card_cost(s, p, strike, a), 2)


func test_first_is_for_the_first_card_with_the_tag_each_turn() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TQ-012")
	var strike: CardDef = catalog.get_card("TA-049")
	_battle(s)
	assert_eq(engine.card_cost(s, p, strike, a), 2)
	assert_eq(_play(s, 0, "TA-040", ALPHA), "")
	assert_eq(engine.card_cost(s, p, strike, a), 2, "a card without the tag does not use it up")
	assert_eq(_play(s, 0, "TA-049", ALPHA), "")
	assert_eq(p.energy, 10 - 1 - 2)
	assert_eq(engine.card_cost(s, p, strike, a), 3, "the second one pays in full")


func test_a_discount_for_one_card_waits_for_a_card_it_takes_energy_off() -> void:
	# "The first {Haki} card each turn costs 1 less": a {Haki} card that costs 1 is not that card.
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TQ-012")
	var strike: CardDef = catalog.get_card("TA-049")
	_battle(s)
	assert_eq(_play(s, 0, "TQ-060", ALPHA), "")
	assert_eq(p.energy, 9)
	assert_eq(engine.card_cost(s, p, strike, a), 2, "still waiting")
	var saved: GameState = GameState.from_dict(s.to_dict())
	assert_eq(engine.card_cost(saved, saved.player(0), strike, saved.hero(ALPHA)), 2, "and in a saved game")
	assert_eq(_play(s, 0, "TA-049", ALPHA), "")
	assert_eq(p.energy, 7)
	assert_eq(engine.card_cost(s, p, strike, a), 3)
	# Once per turn.
	var t: GameState = _state()
	var tp: PlayerState = t.player(0)
	tp.assists.append("TQ-022")
	_battle(t)
	assert_eq(_play(t, 0, "TA-040", ALPHA), "")
	assert_eq(tp.energy, 9)
	assert_eq(engine.card_cost(t, tp, strike, t.hero(ALPHA)), 2)
	# "The next card you play costs 1 Energy".
	var u: GameState = _state(GameState.PHASE_PREROLL)
	var up: PlayerState = u.player(0)
	u.kos.append({"turn": u.turn - 1, "hero": FOXTROT, "team": 0})
	assert_eq(_play(u, 0, "TQ-006"), "")
	assert_eq(_play(u, 0, "TQ-027"), "")
	assert_eq(up.energy, 8)
	assert_eq(engine.card_cost(u, up, catalog.get_card("TA-013"), u.hero(ALPHA)), 1, "the card of 1 did not take it")
	# A battle's prize.
	var v: GameState = _state()
	var vp: PlayerState = v.player(0)
	var va: HeroState = v.hero(ALPHA)
	engine.reveal_stage(v, _stage(v, "TQ-032", va.hex + Hex.DIRECTIONS[3] * 5, false), va)
	_battle(v)
	_stronger(v, ALPHA)
	_fight(v)
	v.phase = GameState.PHASE_PREROLL
	v.round_over = false
	va.zone = HeroState.ZONE_MAP
	v.active = {0: ALPHA, 1: ECHO}
	assert_eq(_play(v, 0, "TA-021", ALPHA), "")
	assert_eq(engine.card_cost(v, vp, catalog.get_card("TA-020"), va), 1, "the Equipment of 1 left the prize for this one")
	# Two discounts on a card of 2: one of them is enough, the other waits.
	var w: GameState = _state()
	var wp: PlayerState = w.player(0)
	var wa: HeroState = w.hero(ALPHA)
	wa.equipment.append("TQ-012")
	wp.assists.append("TQ-022")
	_battle(w)
	assert_eq(engine.card_cost(w, wp, strike, wa), 1)
	assert_eq(_play(w, 0, "TQ-062", ALPHA), "")
	assert_eq(wp.energy, 9)
	assert_eq(engine.card_cost(w, wp, strike, wa), 2, "the other one is still there")


func test_not_makes_every_card_without_the_tag_dearer_for_the_opponent() -> void:
	var s: GameState = _state()
	assert_eq(_play(s, 0, "TQ-023"), "")
	var q: PlayerState = s.player(1)
	var e: HeroState = s.hero(ECHO)
	assert_eq(engine.card_cost(s, q, catalog.get_card("TA-040"), e), 3)
	assert_eq(engine.card_cost(s, q, catalog.get_card("TA-024"), e), 3, "a card with the tag keeps its price")
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TA-040"), s.hero(ALPHA)), 1, "its own player pays as before")


func test_a_price_set_for_next_turn_counts_only_after_a_ko() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	_battle(s)
	assert_eq(_play(s, 0, "TQ-024", ALPHA), "")
	assert_eq(s.lasting.size(), 1)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-024"), a), 3, "not this turn")
	var kept: GameState = GameState.from_dict(s.to_dict())
	# No KO this turn: gone.
	s.turn += 1
	s.reset_turn_data()
	engine._start_lasting(s)
	assert_eq(s.lasting.size(), 0)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-024"), a), 3)
	# With one: the next card with the tag costs 1.
	assert_eq(kept.lasting.size(), 1, "kept in a saved game")
	kept.kos.append({"turn": kept.turn, "hero": FOXTROT, "team": 0})
	kept.turn += 1
	kept.reset_turn_data()
	engine._start_lasting(kept)
	var kp: PlayerState = kept.player(0)
	var ka: HeroState = kept.hero(ALPHA)
	assert_eq(engine.card_cost(kept, kp, catalog.get_card("TA-024"), ka), 1)
	assert_eq(engine.card_cost(kept, kp, catalog.get_card("TA-013"), ka), 5, "a card without the tag")


func test_a_card_traded_in_from_the_hand_or_the_hero_makes_the_card_cheaper() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	var sword: CardDef = catalog.get_card("TQ-030")
	p.hand = PackedStringArray()
	assert_eq(engine.card_cost(s, p, sword, a), 4, "nothing to trade")
	assert_eq(_play(s, 0, "TQ-030", ALPHA), "")
	assert_eq(p.energy, 6)
	# One in the hand: the play asks.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	var tp: PlayerState = t.player(0)
	var ta: HeroState = t.hero(ALPHA)
	tp.hand = PackedStringArray(["TA-021"])
	ta.equipment.append("TA-021")
	assert_eq(engine.card_cost(t, tp, sword, ta), 2, "the hand shows the price with the trade")
	assert_eq(_play(t, 0, "TQ-030", ALPHA), "say what to trade: hand, hero, none")
	assert_eq(_play(t, 0, "TQ-030", ALPHA, {"trade": "hand"}), "")
	assert_eq(tp.energy, 8)
	assert_false(tp.hand.has("TA-021"))
	assert_eq(Array(ta.equipment), ["TA-021", "TQ-030"])
	assert_true(tp.graveyard.has("TA-021"))
	# From the hero: it makes room for the card.
	var u: GameState = _state(GameState.PHASE_PREROLL)
	var up: PlayerState = u.player(0)
	var ua: HeroState = u.hero(ALPHA)
	up.hand = PackedStringArray()
	ua.equipment = PackedStringArray(["TA-021"])
	u.settings.equipment_limit = 1
	assert_ne(_play(u, 0, "TQ-030", ALPHA, {"trade": "none"}), "", "no room without the trade")
	assert_eq(_play(u, 0, "TQ-030", ALPHA, {"trade": "hero"}), "")
	assert_eq(Array(ua.equipment), ["TQ-030"])
	assert_eq(up.energy, 8)
	# Keeping it: the full price.
	var v: GameState = _state(GameState.PHASE_PREROLL)
	v.player(0).hand = PackedStringArray(["TA-021"])
	assert_eq(_play(v, 0, "TQ-030", ALPHA, {"trade": "none"}), "")
	assert_eq(v.player(0).energy, 6)
	assert_true(v.player(0).hand.has("TA-021"))


func test_the_winner_of_the_next_battle_plays_an_equipment_for_less() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	var st: StageState = _stage(s, "TQ-032", a.hex + Hex.DIRECTIONS[3] * 5, false)
	engine.reveal_stage(s, st, a)
	assert_eq(s.lasting.size(), 1)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-024"), a), 3, "nobody has won yet")
	_battle(s)
	_stronger(s, ALPHA)
	_fight(s)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-024"), a), 1, "3 less, never under 1")
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-013"), a), 5, "an Equipment only")
	assert_eq(engine.card_cost(s, s.player(1), catalog.get_card("TA-024"), s.hero(ECHO)), 3, "the winner only")
	s.phase = GameState.PHASE_PREROLL
	s.round_over = false
	p.energy = 10
	a.zone = HeroState.ZONE_MAP
	s.active = {0: ALPHA, 1: ECHO}
	assert_eq(_play(s, 0, "TQ-040", ALPHA), "")
	assert_eq(p.energy, 9)
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-020"), a), 2, "one card")


# --- Counting, statuses, the stage ------------------------------------------------------------------

func test_tally_counts_lost_battles_and_the_rest_of_the_line_runs_on_the_last_one() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	p.assists.append("TQ-025")
	var a: HeroState = s.hero(ALPHA)
	_put(s, BRAVO, 2, 10)
	assert_eq(engine.stat(s, a, "pwr"), 4000, "the passive, for the hero with the tag")
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), 3000)
	_battle(s)
	_stronger(s, ECHO)
	_fight(s)
	assert_eq(JsonUtil.as_int(s.counters.get("0|TQ-025", 0)), 1)
	assert_true(p.assists.has("TQ-025"))
	assert_false(s.hero(BRAVO).is_ko())
	assert_eq(JsonUtil.as_int(GameState.from_dict(s.to_dict()).counters.get("0|TQ-025", 0)), 1, "kept in a saved game")
	# The second lost battle: the opponent picks one of the player's heroes, and the Assist goes.
	a.zone = HeroState.ZONE_MAP
	a.hp = 10
	_put(s, ALPHA, 8, 10)
	s.active = {0: ALPHA, 1: ECHO}
	_battle(s)
	_stronger(s, ECHO)
	_fight(s, null, true)
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "hero")
	assert_eq(JsonUtil.as_int(ask.get("player", -1)), 1, "the opponent picks")
	assert_true(JsonUtil.as_array(ask.get("options", [])).has(BRAVO))
	assert_eq(_choose(s, 1, BRAVO), "")
	assert_true(s.hero(BRAVO).is_ko())
	assert_false(p.assists.has("TQ-025"))
	assert_true(p.graveyard.has("TQ-025"))
	assert_false(s.counters.has("0|TQ-025"))


func test_no_cards_lands_on_a_hero_that_took_damage_and_lasts_through_the_next_turn() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TQ-026", ALPHA), "")
	_fight(s)
	var e: HeroState = s.hero(ECHO)
	assert_true(e.statuses.has("no_cards"), "it took the hit")
	assert_eq(s.phase, GameState.PHASE_START, "the next turn")
	e.zone = HeroState.ZONE_MAP
	s.active = {0: ALPHA, 1: ECHO}
	s.phase = GameState.PHASE_PREROLL
	s.round_over = false
	s.player(1).energy = 10
	assert_ne(_play(s, 1, "TA-040", ECHO), "")
	engine._end_phase(s)
	assert_false(e.statuses.has("no_cards"), "and the turn after that it is free")


func test_a_warded_hero_takes_no_damage_and_no_knockback_outside_the_battle_phase() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.settings.knockback = "grid"
	var a: HeroState = s.hero(ALPHA)
	a.hp = 5
	assert_eq(_play(s, 0, "TQ-027"), "")
	assert_eq(a.hp, 6)
	engine.hero_damage(s, a, 3, false, ECHO)
	assert_eq(a.hp, 6)
	var was: Vector2i = a.hex
	engine.knockback(s, a, 0, 2)
	assert_eq(a.hex, was)
	s.phase = GameState.PHASE_BATTLE
	engine.hero_damage(s, a, 3, false, ECHO)
	assert_eq(a.hp, 3, "in the Battle phase it is hit as usual")


func test_a_ward_is_against_the_opponent_only() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.settings.knockback = "grid"
	var a: HeroState = s.hero(ALPHA)
	a.hp = 5
	assert_eq(_play(s, 0, "TQ-027"), "")
	assert_eq(a.hp, 6)
	engine.hero_damage(s, a, 1, false, "", "TA-040", 0)
	assert_eq(a.hp, 5, "what its own card costs is paid")
	engine.hero_damage(s, a, 1, false, BRAVO)
	assert_eq(a.hp, 4, "a friendly hero's doing")
	engine.hero_damage(s, a, 1, false, "fire")
	engine.hero_damage(s, a, 1, false, "cloud")
	engine.hero_damage(s, a, 1, false, RulesEngine.INFECTED)
	assert_eq(a.hp, 4, "terrain and a status do nothing to it (Marko 2026-12-11)")
	engine.hero_damage(s, a, 1, false, "", "TA-040", 1)
	engine.hero_damage(s, a, 1, false, "trap")
	assert_eq(a.hp, 4, "an opponent's card with no hero, an opponent's trap")
	s.phase = GameState.PHASE_END
	engine.hero_damage(s, a, 1, false, "fire")
	assert_eq(a.hp, 4, "in every phase but the Battle phase")
	s.phase = GameState.PHASE_PREROLL
	var was: Vector2i = a.hex
	engine.knockback(s, a, 0, 2, 1)
	assert_eq(a.hex, was)
	engine.knockback(s, a, 0, 2, 0)
	assert_eq(a.hex, was + Hex.DIRECTIONS[0] * 2, "its own side may move it")
	# Rung out by an opponent's ball: the ring-out costs it nothing, and nothing is asked.
	s.player(0).hand = PackedStringArray(["TA-040"])
	engine.ring_out(s, a, "edge", 1)
	assert_eq(a.hp, 4)
	assert_true(s.pending.is_empty())
	# By its own roll: as ever.
	_put(s, ALPHA, 8, 10)
	s.player(0).hand = PackedStringArray()
	engine.ring_out(s, a, "edge", 0)
	assert_eq(a.hp, 3)


func test_a_ko_by_a_ring_out_is_the_doing_of_the_ball_behind_it() -> void:
	var s: GameState = _state()
	var e: HeroState = s.hero(ECHO)
	e.hp = 1
	s.player(1).hand = PackedStringArray()
	engine.ring_out(s, e, "edge", 0)
	assert_true(e.is_ko())
	assert_eq(engine.ko_count(s, 0, s.turn), 1)
	# With a card in the hand the player is asked first; the hit taken on the hero is still that ball's.
	var t: GameState = _state()
	var f: HeroState = t.hero(ECHO)
	f.hp = 1
	t.player(1).hand = PackedStringArray(["TA-040"])
	engine.ring_out(t, f, "edge", 0)
	assert_false(f.is_ko())
	var kept: GameState = GameState.from_dict(t.to_dict())
	assert_eq(engine.apply(kept, Move.make(Move.DAMAGE_TO, 1, {"target": ECHO, "cards": []})), "")
	assert_true(kept.hero(ECHO).is_ko(), "and in a saved game")
	assert_eq(engine.ko_count(kept, 0, kept.turn), 1)
	# A hero that rolled itself out, or fled: nobody's.
	var u: GameState = _state()
	var g: HeroState = u.hero(ECHO)
	g.hp = 1
	u.player(1).hand = PackedStringArray()
	engine.ring_out(u, g, "edge", 1)
	assert_true(g.is_ko())
	assert_eq(engine.ko_count(u, 0, u.turn), 0)
	var v: GameState = _state()
	var h: HeroState = v.hero(ECHO)
	h.hp = 1
	v.player(1).hand = PackedStringArray()
	engine.ring_out(v, h, "fled")
	assert_eq(engine.ko_count(v, 0, v.turn), 0)
	# A trap is nobody's.
	var w: GameState = _state()
	var i: HeroState = w.hero(ECHO)
	i.hp = 1
	engine.hero_damage(w, i, 1, false, "trap")
	assert_true(i.is_ko())
	assert_eq(engine.ko_count(w, 0, w.turn), 0)


func test_the_winner_knocks_the_loser_back_before_the_loser_shoves_it_away() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = s.hero(ECHO)
	_battle(s)
	# Echo at the edge of its range: one step further and it would not reach.
	_near(s, ECHO, ALPHA, 0, 3)
	var a_was: Vector2i = a.hex
	var e_was: Vector2i = e.hex
	assert_eq(_play(s, 0, "TQ-061", ALPHA), "")
	_stronger(s, ECHO)
	_fight(s)
	assert_eq(a.hp, 7, "the hit landed")
	assert_eq(e.hex, e_was + Hex.DIRECTIONS[0], "the winner is shoved 1 away")
	assert_eq(a.hex, a_was + Hex.DIRECTIONS[3] * 2, "and the loser still flies from where it was hit")


func test_a_locked_stage_keeps_its_heroes_from_rolling_fighting_and_putting_energy_in() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	assert_ne(_play(s, 0, "TQ-028"), "", "the hero stands on no stage")
	var st: StageState = _stage(s, "TS-001", a.hex)
	assert_eq(engine.energy_stages(s, 0).size(), 1)
	assert_eq(_play(s, 0, "TQ-028"), "")
	assert_eq(st.locked_until, s.turn + 1, "this turn and the next")
	assert_eq(engine.energy_stages(s, 0).size(), 0)
	assert_true(engine.no_roll(s, a))
	_near(s, ECHO, ALPHA, 0)
	assert_true(engine.no_battle(s, s.hero(ECHO)), "a hero that comes onto the stage later too")
	engine._find_battles(s)
	assert_eq(s.battles.size(), 0)
	assert_eq(GameState.from_dict(s.to_dict()).stages[0].locked_until, st.locked_until, "kept in a saved game")
	s.turn += 2
	assert_false(engine.no_roll(s, a))
	assert_eq(engine.energy_stages(s, 0).size(), 0, "two teams on it now")
	engine._find_battles(s)
	assert_eq(s.battles.size(), 1)


func test_terrain_on_the_opponents_stage_lasts_the_turns_the_card_names() -> void:
	var s: GameState = _state()
	_battle(s)
	var e: HeroState = s.hero(ECHO)
	var st: StageState = _stage(s, "TS-001", e.hex + Hex.DIRECTIONS[0])
	var own: Terrain.Type = engine.stage_terrain(st)
	assert_ne(own, Terrain.Type.MUD)
	assert_eq(_play(s, 0, "TQ-035", ALPHA), "")
	assert_eq(engine.stage_terrain(st), Terrain.Type.MUD)
	assert_eq(st.terrain_override_until, s.turn + 1)
	engine._expire_terrains(s)
	assert_eq(engine.stage_terrain(st), Terrain.Type.MUD, "the next turn too")
	s.turn += 1
	engine._expire_terrains(s)
	assert_eq(engine.stage_terrain(st), own, "the stage's own ground is back")
	# No stage under the opponent: the card is played for its numbers.
	var t: GameState = _state()
	_battle(t)
	assert_eq(_play(t, 0, "TQ-035", ALPHA), "")
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 3000)


# --- Abilities --------------------------------------------------------------------------------------

func test_copy_ability_gives_the_hero_another_heros_ability_for_the_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = s.hero(ECHO)
	e.card_id = "TQ-041"
	assert_eq(engine.stat(s, e, "pwr"), 5000)
	assert_eq(_play(s, 0, "TQ-029"), "")
	assert_eq(engine.ability_card(s, a).id, "TQ-041")
	assert_eq(engine.stat_card(a).id, "TA-001", "its numbers and tags stay its own")
	assert_eq(engine.stat(s, a, "pwr"), 5000, "the copied passive counts for it")
	assert_eq(engine.stat(s, e, "pwr"), 5000, "the other hero keeps its ability")
	s.reset_turn_data()
	assert_eq(engine.ability_card(s, a).id, "TA-001")
	assert_eq(engine.stat(s, a, "pwr"), 2000)


func test_melt_puts_equipped_cards_away_and_the_assist_goes_into_the_deck() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	p.assists.append("TQ-031")
	assert_eq(engine.card_cost(s, p, catalog.get_card("TA-024"), a), 1, "the passive: 3 - 2")
	_battle(s)
	assert_eq(engine.fx.usable_abilities(s, 0).size(), 0, "nothing equipped to put away")
	a.equipment = PackedStringArray(["TA-020", "TA-024"])
	var able: Array[Dictionary] = engine.fx.usable_abilities(s, 0)
	assert_eq(able.size(), 1)
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": able[0]["hero"], "card": "TQ-031", "index": able[0]["index"]})), "")
	assert_eq(JsonUtil.as_array(_ask(s).get("options", [])), ["Done", "Red Blade (Alpha)", "Blue Sword (Alpha)"])
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(Array(a.equipment), ["TA-020"])
	assert_eq(JsonUtil.as_array(_ask(s).get("options", [])), ["Done", "Red Blade (Alpha)"], "asked again")
	assert_eq(_choose(s, 0, 0), "")
	if not s.pending.is_empty():
		assert_eq(_choose(s, 0, ALPHA), "")
	assert_eq(engine.stat(s, a, "dmg"), 3 + 4, "the card with the second tag counted twice")
	assert_false(p.assists.has("TQ-031"))
	assert_eq(p.deck[4], "TQ-031", "the fifth card from the top")
	assert_true(p.graveyard.has("TA-024"))


func test_melt_with_nothing_put_away_does_nothing_more() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	p.assists.append("TQ-031")
	a.equipment = PackedStringArray(["TA-020"])
	_battle(s)
	var able: Array[Dictionary] = engine.fx.usable_abilities(s, 0)
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": able[0]["hero"], "card": "TQ-031", "index": able[0]["index"]})), "")
	assert_eq(_choose(s, 0, 0), "")
	assert_true(s.pending.is_empty())
	assert_true(p.assists.has("TQ-031"))
	assert_eq(engine.stat(s, a, "dmg"), 3)


## The card round of a battle passed by both; what waits then is asked.
func _pass_round(s: GameState) -> void:
	s.settings.knockback = "grid"
	for _i: int in 6:
		if s.phase != GameState.PHASE_BATTLE or s.round_over:
			break
		assert_eq(engine.apply(s, Move.make(Move.PASS, s.to_act)), "")


func test_melt_after_a_win_comes_before_the_hit() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	p.assists.append("TQ-071")
	a.equipment = PackedStringArray(["TA-020", "TQ-072"])
	_battle(s)
	s.player(1).hand = PackedStringArray()
	_stronger(s, ALPHA)
	assert_eq(engine.fx.usable_abilities(s, 0).size(), 0, "nothing to click before the battle is decided")
	var bare: int = engine.stat(s, a, "dmg")
	_pass_round(s)
	var d: Dictionary = _ask(s)
	assert_eq(JsonUtil.as_int(d.get("hit", 0)), bare)
	assert_eq(JsonUtil.as_array(d.get("adds", [])), [2, 3], "the heavy one counts twice and takes its own DMG along")
	assert_true(s.pending.all(func(x: Dictionary) -> bool: return str(x.get("type", "")) != RulesEngine.DECISION_DAMAGE), "no hit yet")
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(JsonUtil.as_int(_ask(s).get("hit", 0)), bare + 3)
	assert_eq(_choose(s, 0, 0), "")
	var hit: Dictionary = s.pending[0]
	assert_eq(str(hit.get("type", "")), RulesEngine.DECISION_DAMAGE)
	assert_eq(JsonUtil.as_int(hit.get("amount", 0)), bare + 3)
	assert_eq(Array(a.equipment), ["TA-020"])
	assert_false(p.assists.has("TQ-071"))
	assert_eq(p.deck[4], "TQ-071", "the fifth card from the top")


func test_melt_after_a_win_with_nothing_put_away_changes_nothing() -> void:
	var s: GameState = _state()
	var p: PlayerState = s.player(0)
	var a: HeroState = s.hero(ALPHA)
	p.assists.append("TQ-071")
	a.equipment = PackedStringArray(["TA-020"])
	_battle(s)
	_stronger(s, ALPHA)
	var bare: int = engine.stat(s, a, "dmg")
	_pass_round(s)
	# Kept through a save in the middle of the question.
	var t: GameState = GameState.from_dict(s.to_dict())
	assert_eq(_choose(t, 0, 0), "")
	assert_eq(JsonUtil.as_int(t.pending[0].get("amount", 0)), bare)
	assert_eq(str(t.pending[0].get("type", "")), RulesEngine.DECISION_DAMAGE, "asked once a battle")
	assert_true(t.player(0).assists.has("TQ-071"))


func test_melt_after_a_win_is_not_asked_without_one() -> void:
	# Lost.
	var s: GameState = _state()
	s.player(0).assists.append("TQ-071")
	s.hero(ALPHA).equipment = PackedStringArray(["TA-020"])
	_battle(s)
	_stronger(s, ECHO)
	_pass_round(s)
	assert_eq(str(s.pending[0].get("type", "")), RulesEngine.DECISION_DAMAGE)
	assert_eq(JsonUtil.as_int(s.pending[0].get("player", -1)), 0)
	# Won with nothing equipped.
	var t: GameState = _state()
	t.player(0).assists.append("TQ-071")
	_battle(t)
	_stronger(t, ALPHA)
	_pass_round(t)
	assert_eq(str(t.pending[0].get("type", "")), RulesEngine.DECISION_DAMAGE)


func test_a_card_played_for_the_battle_may_ask_before_the_hit_too() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TA-020"])
	_battle(s)
	_stronger(s, ALPHA)
	assert_eq(_play(s, 0, "TQ-073", ALPHA), "")
	var bare: int = engine.stat(s, a, "dmg")
	_pass_round(s)
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(JsonUtil.as_int(s.pending[0].get("amount", 0)), bare + 1, "nothing left to put away: no more questions")


func test_the_bot_melts_only_for_a_knock_out() -> void:
	for hp: int in [20, 4]:
		var s: GameState = _state()
		s.player(0).assists.append("TQ-071")
		s.hero(ALPHA).equipment = PackedStringArray(["TA-020", "TQ-040"])
		_battle(s)
		_stronger(s, ALPHA)
		s.player(1).hand = PackedStringArray()
		s.hero(ECHO).hp = hp
		_pass_round(s)
		var m: Move = Bot.new(1)._decide(engine, s, 0, _ask(s))
		assert_eq(JsonUtil.as_int(m.data.get("value", -1)), 0 if hp == 20 else 2, "HP %d" % hp)


func test_a_core_makes_the_next_card_with_the_tag_cheaper_whatever_its_type() -> void:
	for cid: String in ["TQ-075", "TQ-076"]:
		var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-074")
		var lead: HeroState = s.hero("p0:TQ-074")
		var p: PlayerState = s.player(0)
		var price: Callable = func(id: String) -> int: return engine.card_cost(s, p, catalog.get_card(id), lead)
		assert_eq(engine.fx.usable_abilities(s, 0).size(), 0, "no core to deactivate")
		var c := CoreState.new()
		c.id = "core:test"
		c.kind = "pwr"
		c.holder = lead.id
		s.cores.append(c)
		lead.cores.append(c.id)
		assert_eq(JsonUtil.as_int(price.call(cid)), 8)
		p.hand = PackedStringArray(["TA-049"])
		assert_eq(engine.fx.usable_abilities(s, 0).size(), 0, "no card with the tag to save on")
		p.hand = PackedStringArray(["TQ-077"])
		assert_eq(engine.fx.usable_abilities(s, 0).size(), 0, "another hero's sword is no reason")
		p.hand = PackedStringArray([cid])
		assert_eq(engine.fx.usable_abilities(s, 0).size(), 1)
		if cid == "TQ-075":
			p.energy = 5
			var m: Move = Bot.new(1, Bot.Level.HARD)._card_round(engine, GameState.from_dict(s.to_dict()), 0)
			assert_eq(m.type, Move.USE_ABILITY, "the bot sees the card it could then pay for")
			p.energy = 10
		assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": lead.id, "card": "TQ-074", "index": 0})), "")
		if not s.pending.is_empty() and str(_ask(s).get("kind", "")) == "core":
			assert_eq(_choose(s, 0, c.id), "")
		assert_eq(JsonUtil.as_int(price.call("TQ-075")), 5)
		assert_eq(JsonUtil.as_int(price.call("TQ-076")), 5, "an Assist with the tag too")
		assert_eq(JsonUtil.as_int(price.call("TQ-040")), 1, "never under 1")
		s.pending.clear()
		s.to_act = 0
		assert_eq(_play(s, 0, cid, lead.id), "")
		assert_eq(p.energy, 5, "10 - 5")
		assert_eq(JsonUtil.as_int(price.call("TQ-075")), 8, "one card only")


func test_discard_for_last_costs_half_the_card_it_undoes() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-033")
	var lead: String = "p0:TQ-033"
	var p: PlayerState = s.player(0)
	var e: HeroState = s.hero(ECHO)
	_battle(s, PackedStringArray(), lead)
	assert_eq(_play(s, 1, "TA-049", ECHO), "")
	assert_eq(engine.stat(s, e, "pwr"), 3000)
	p.hand = PackedStringArray(["TA-040"])
	s.to_act = 0
	assert_eq(engine.fx.usable_abilities(s, 0).size(), 0, "a card that costs 3 asks for 2 cards")
	p.hand = PackedStringArray(["TA-040", "TA-041", "TA-043"])
	assert_eq(engine.fx.usable_abilities(s, 0).size(), 1)
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": lead, "card": "TQ-033", "index": 0})), "")
	assert_eq(_choose(s, 0, "TA-040"), "")
	assert_eq(_choose(s, 0, "TA-041"), "")
	assert_true(s.pending.is_empty())
	assert_eq(Array(p.hand), ["TA-043"])
	assert_eq(engine.stat(s, e, "pwr"), 2000, "the card is undone")
	assert_eq(_events(s, "card_undone").size(), 1)


func test_a_winner_heals_a_friend_in_range_that_was_not_in_the_battle() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-036")
	var lead: String = "p0:TQ-036"
	var b: HeroState = _near(s, BRAVO, lead, 3, 2)
	b.hp = 5
	_battle(s, PackedStringArray(), lead)
	_stronger(s, lead)
	_fight(s, null, true)
	if not s.pending.is_empty():
		assert_eq(_choose(s, 0, BRAVO), "")
	assert_eq(b.hp, 6)


## The form a hero takes in the middle of a battle brings its own "whenever he wins", and the ability it replaces is gone
## with what that one waited for (2026-12-30: both were armed as the phase began, only for what was there then).
func test_a_form_taken_in_the_battle_counts_for_its_end_and_the_old_ability_does_not() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TQ-036")
	var lead: String = "p0:TQ-036"
	var b: HeroState = _near(s, BRAVO, lead, 3, 2)
	b.hp = 5
	_battle(s, PackedStringArray(), lead)
	_stronger(s, lead)
	assert_eq(s.deferred.size(), 1)
	assert_eq(_play(s, 0, "TQ-037", lead), "")
	assert_eq(s.deferred.size(), 1)
	var was: int = s.hero(lead).hp
	_fight(s, null, true)
	assert_eq(s.hero(lead).hp, was - 1, "the form's own line")
	assert_eq(b.hp, 5, "the ability it replaced heals nobody")


func test_the_log_tells_what_a_heal_really_gave() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.hp = engine.max_hp(s, a) - 1
	assert_eq(_play(s, 0, "TQ-038", ALPHA), "")
	assert_eq(a.hp, engine.max_hp(s, a))
	assert_eq(JsonUtil.as_int(_events(s, "heal")[-1]["amount"]), 1, "not the 3 on the card")
	assert_eq(_play(s, 0, "TQ-038", ALPHA), "")
	assert_eq(_events(s, "heal").size(), 1, "nothing to tell at full HP")


# --- Weight and walking -----------------------------------------------------------------------------

func test_an_equipment_adds_weight_and_a_hero_that_reaches_four_fills_seven_hexes() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	var own: int = engine.weight(a)
	assert_eq(engine.weight_shift(a), 0)
	a.equipment.append("TQ-050")
	assert_eq(engine.weight(a), own + 1)
	assert_eq(engine.weight_shift(a), 1, "the HUD shows the weight while it is added to")
	var t: GameState = _state(GameState.PHASE_PREROLL, "TQ-051")
	var h: HeroState = t.hero("p0:TQ-051")
	assert_false(h.big)
	assert_eq(_play(t, 0, "TQ-050", h.id), "")
	assert_eq(engine.weight(h), 4)
	assert_true(h.big, "it grew as the card went on")
	engine.remove_equipment(t, h, "TQ-050")
	assert_false(h.big, "and is its own size without it")


func test_a_hero_that_rolls_may_walk_instead_of_being_thrown() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TQ-050")
	s.choices = {0: true, 1: true}
	engine._set_phase(s, GameState.PHASE_ROLL)
	assert_true(s.pending.is_empty(), "nothing is asked: the walk goes where an aim goes")
	var was: Vector2i = a.hex
	var options: Array[Vector2i] = engine.walk_options(s, 0)
	assert_false(options.has(was))
	assert_true(options.has(was + Hex.DIRECTIONS[1] * 3))
	assert_false(options.has(was + Hex.DIRECTIONS[1] * 4))
	assert_true(engine.walk_options(s, 1).is_empty(), "a hero without the card")
	var to: Vector2i = was + Hex.DIRECTIONS[1] * 2
	assert_ne(engine.apply(s, Move.make(Move.AIM, 0, {"walk": Hex.to_json(was + Hex.DIRECTIONS[1] * 4)})), "")
	assert_eq(engine.apply(s, Move.make(Move.AIM, 0, {"walk": Hex.to_json(to)})), "")
	# Secret until the others have aimed: it stands where it stood, the log says nothing, and another seat's state
	# shows an aim it cannot read.
	assert_eq(a.hex, was)
	assert_true(_events(s, "walked").is_empty())
	assert_false(s.awaiting_roll)
	var seen: Dictionary = NetProtocol.redact(s.to_dict(), 1, catalog)
	assert_eq(JsonUtil.as_dict(JsonUtil.as_dict(seen.get("aims", {})).get("0", {"x": 1})), {})
	var saved: GameState = GameState.from_dict(s.to_dict())
	assert_eq(engine.apply(s, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_eq(a.hex, to, "made as the throws go off")
	assert_eq(_events(s, "walked").size(), 1)
	assert_true(s.awaiting_roll)
	assert_eq(Array(s.pending_rolls), [ECHO], "only the other hero is thrown")
	assert_false(engine._rollers(s).has(a))
	assert_false(engine.stays(s, a), "walking is its Roll, not a Stay")
	assert_eq(engine.apply(saved, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_eq(saved.hero(ALPHA).hex, to, "and from a saved game")
	# Throwing it instead: an aim as ever.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	var b: HeroState = t.hero(ALPHA)
	b.equipment.append("TQ-050")
	t.choices = {0: true, 1: true}
	engine._set_phase(t, GameState.PHASE_ROLL)
	assert_eq(engine.apply(t, Move.make(Move.AIM, 0, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_eq(engine.apply(t, Move.make(Move.AIM, 1, {"dir": [1.0, 0.0], "power": 0.5})), "")
	assert_eq(t.pending_rolls.size(), 2)
	# A hero that Stays, cannot Roll, or is still in its start zone has no walk.
	var u: GameState = _state(GameState.PHASE_PREROLL)
	u.hero(ALPHA).equipment.append("TQ-050")
	u.choices = {0: false, 1: true}
	engine._set_phase(u, GameState.PHASE_ROLL)
	assert_true(engine.walk_options(u, 0).is_empty())
	var v: GameState = _state(GameState.PHASE_PREROLL)
	v.hero(ALPHA).equipment.append("TQ-050")
	v.hero(ALPHA).statuses["no_roll"] = 1
	v.choices = {0: true, 1: true}
	engine._set_phase(v, GameState.PHASE_ROLL)
	assert_true(engine.walk_options(v, 0).is_empty())
	var w: GameState = _state(GameState.PHASE_PREROLL)
	w.hero(ALPHA).equipment.append("TQ-050")
	w.hero(ALPHA).zone = HeroState.ZONE_STRIP
	w.choices = {0: true, 1: true}
	engine._set_phase(w, GameState.PHASE_ROLL)
	assert_true(engine.walk_options(w, 0).is_empty())
	# Two heroes that walk onto the same hex: the initiative player's gets it, the other stops on the free hex
	# beside it that is nearest to where it stood (and is still not thrown).
	var x: GameState = _state(GameState.PHASE_PREROLL)
	var xa: HeroState = x.hero(ALPHA)
	var xe: HeroState = _near(x, ECHO, ALPHA, 0, 2)
	xa.equipment.append("TQ-050")
	xe.equipment.append("TQ-050")
	x.choices = {0: true, 1: true}
	x.initiative = 0
	engine._set_phase(x, GameState.PHASE_ROLL)
	var mid: Vector2i = xa.hex + Hex.DIRECTIONS[0]
	var e_was: Vector2i = xe.hex
	assert_eq(engine.apply(x, Move.make(Move.AIM, 1, {"walk": Hex.to_json(mid)})), "")
	assert_eq(engine.apply(x, Move.make(Move.AIM, 0, {"walk": Hex.to_json(mid)})), "")
	assert_eq(xa.hex, mid)
	assert_eq(xe.hex, e_was, "two apart on a line: its own hex is the free hex beside the taken one")
	assert_eq(x.phase, GameState.PHASE_POSTROLL, "nobody is left to throw")
	# From further off it comes up beside the hero that got there first.
	var y: GameState = _state(GameState.PHASE_PREROLL)
	var ya: HeroState = y.hero(ALPHA)
	var ye: HeroState = _near(y, ECHO, ALPHA, 0, 4)
	ya.equipment.append("TQ-050")
	ye.equipment.append("TQ-050")
	y.choices = {0: true, 1: true}
	y.initiative = 0
	engine._set_phase(y, GameState.PHASE_ROLL)
	var goal: Vector2i = ya.hex + Hex.DIRECTIONS[0] * 2
	assert_eq(engine.apply(y, Move.make(Move.AIM, 0, {"walk": Hex.to_json(goal)})), "")
	assert_eq(engine.apply(y, Move.make(Move.AIM, 1, {"walk": Hex.to_json(goal)})), "")
	assert_eq(ya.hex, goal)
	assert_eq(ye.hex, goal + Hex.DIRECTIONS[0], "beside it, on its own side")
	assert_false(engine._rollers(y).has(ye))


# --- Saved games ------------------------------------------------------------------------------------

func test_a_stages_terrain_for_some_turns_is_kept_in_a_saved_game() -> void:
	var s: GameState = _state()
	var st: StageState = _stage(s, "TS-001", s.hero(ALPHA).hex)
	st.terrain_override = "Mud"
	st.terrain_override_until = 4
	var back: GameState = GameState.from_dict(s.to_dict())
	assert_eq(back.stages[0].terrain_override_until, 4)
	assert_eq(back.stages[0].locked_until, -1)


## The bot walks when a walk is as good as its best throw: an open stage two hexes off, nobody else near, it walks
## onto it (a throw could miss); with no walk on offer it throws.
func test_the_bot_walks_onto_a_stage_in_reach() -> void:
	var tuning: PhysicsTuning = PhysicsTuning.load_default()
	for seed_: int in [1, 2, 3, 4, 5]:
		for level: Bot.Level in [Bot.Level.EASY, Bot.Level.HARD]:
			var settings := MatchSettings.new()
			settings.manual_setup = false
			var s: GameState = engine.start_match(settings, [
				{"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": ["TQ-032"], "cores": []},
				{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
			], 3)
			var a: HeroState = _put(s, ALPHA, 8, 10)
			_put(s, ECHO, 8, 2)
			var st: StageState = s.stage("stage:p0:1")
			st.placed = true
			st.center = a.hex + Hex.DIRECTIONS[0] * 3
			s.active = {0: ALPHA, 1: ECHO}
			a.equipment.append("TQ-050")
			s.choices = {0: true, 1: true}
			engine._set_phase(s, GameState.PHASE_ROLL)
			var positions: Dictionary[String, Vector2] = {}
			var m: Move = Bot.new(seed_, level).next_move(engine, s, 0, positions, tuning)
			assert_not_null(m)
			if m == null:
				continue
			assert_true(m.data.has("walk"), "seed %d, level %d: it walks" % [seed_, level])
			var to: Vector2i = JsonUtil.as_hex(m.data.get("walk", null))
			assert_true(st.covers(to), "onto the stage")
			assert_eq(engine.apply(s, m), "")
			a.equipment.clear()
	# No walk on offer: a throw.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	t.choices = {0: true, 1: true}
	engine._set_phase(t, GameState.PHASE_ROLL)
	var positions_t: Dictionary[String, Vector2] = {}
	var throw: Move = Bot.new(1, Bot.Level.HARD).next_move(engine, t, 0, positions_t, tuning)
	assert_true(throw.data.has("dir"))


# --- A stage that is moved (Marko 2026-12-11) ---------------------------------------------------------

func test_a_stage_is_moved_with_all_that_stands_on_it_and_all_that_is_its_own() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	assert_ne(_play(s, 0, "TQ-070"), "", "the hero stands on no stage")
	var st: StageState = _stage(s, "TS-001", a.hex + Hex.DIRECTIONS[0])
	var e: HeroState = _near(s, ECHO, ALPHA, 0, 2)
	var b: HeroState = _near(s, BRAVO, ALPHA, 3, 2)
	st.progress = {0: 5, 1: 3}
	st.terrain_override = "Mud"
	var other: StageState = _stage(s, "TS-002", st.center + Hex.DIRECTIONS[1] * 9)
	assert_true(st.covers(a.hex) and st.covers(e.hex) and not st.covers(b.hex))
	assert_eq(_play(s, 0, "TQ-070"), "")
	var ask: Dictionary = _ask(s)
	assert_eq(str(ask.get("kind", "")), "hex")
	var options: Array = JsonUtil.as_array(ask.get("options", []))
	var was: Vector2i = st.center
	assert_false(options.has(Hex.to_json(was)), "it has to move")
	assert_true(options.has(Hex.to_json(was + Hex.DIRECTIONS[1] * 5)), "five hexes off")
	assert_false(options.has(Hex.to_json(was + Hex.DIRECTIONS[1] * 6)), "not six")
	var gap: int = s.settings.effective_stage_gap()
	for o: Variant in options:
		assert_true(Hex.distance(JsonUtil.as_hex(o), other.center) >= gap + 3, "as far from another stage as the setup asks")
	# Outside the middle third is fine (the setup's rule is not asked).
	var outside: bool = false
	for o: Variant in options:
		if not s.in_middle_third(JsonUtil.as_hex(o)):
			outside = true
	assert_true(outside)
	var to: Vector2i = was + Hex.DIRECTIONS[4] * 3
	var a_was: Vector2i = a.hex
	var e_was: Vector2i = e.hex
	var b_was: Vector2i = b.hex
	assert_ne(_choose(s, 0, Hex.to_json(was + Hex.DIRECTIONS[1] * 6)), "", "an answer that is not on offer")
	assert_eq(_choose(s, 0, Hex.to_json(to)), "")
	assert_eq(st.center, to)
	assert_eq(a.hex, a_was + Hex.DIRECTIONS[4] * 3, "its own hero rides it")
	assert_eq(e.hex, e_was + Hex.DIRECTIONS[4] * 3, "and the opponent's on it")
	assert_eq(b.hex, b_was, "a hero beside it stays")
	assert_eq(st.progress, {0: 5, 1: 3}, "the Energy in it")
	assert_eq(st.terrain_override, "Mud", "its terrain")
	assert_eq(_events(s, "stage_moved").size(), 1)
	assert_eq(_events(s, "stage_knocked_off").size(), 0, "nobody left the stage")
	assert_eq(GameState.from_dict(s.to_dict()).stages[0].center, to)


func test_a_claimed_stage_moves_and_a_locked_one_does_not() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	var st: StageState = _stage(s, "TS-001", a.hex)
	st.claimed_by = 1
	assert_eq(_play(s, 0, "TQ-070"), "", "a claimed stage, the opponent's too")
	assert_eq(_choose(s, 0, Hex.to_json(st.center + Hex.DIRECTIONS[0] * 2)), "")
	assert_eq(st.claimed_by, 1)
	assert_true(st.covers(a.hex))
	var t: GameState = _state(GameState.PHASE_PREROLL)
	var lt: StageState = _stage(t, "TS-001", t.hero(ALPHA).hex)
	lt.locked_until = t.turn
	assert_ne(_play(t, 0, "TQ-070"), "", "a locked stage stays")
	assert_true(engine.stage_move_options(t, lt, 5).is_empty())
	lt.center += Hex.DIRECTIONS[0] * 9
	lt.locked_until = -1
	assert_ne(_play(t, 0, "TQ-070"), "", "not standing on it")


func test_a_moved_stage_breaks_walls_seats_heroes_and_scatters_cores() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	var st: StageState = _stage(s, "TS-001", a.hex)
	var to: Vector2i = st.center + Hex.DIRECTIONS[0] * 4
	# A wall of two hexes, one under where the stage lands; a hero on the hex the carried one lands on; a hero on
	# another hex of that spot; two cores there and one beside it.
	var w := WallState.new()
	w.id = "wall:1"
	w.hexes.append(to + Hex.DIRECTIONS[1])
	w.hexes.append(to + Hex.DIRECTIONS[1] * 2)
	s.walls.append(w)
	var whole := WallState.new()
	whole.id = "wall:2"
	whole.hexes.append(to + Hex.DIRECTIONS[2])
	s.walls.append(whole)
	var e: HeroState = _put(s, ECHO, 0, 0)
	e.hex = to
	var f: HeroState = _put(s, FOXTROT, 0, 0)
	f.hex = to + Hex.DIRECTIONS[3]
	var cores: Array[CoreState] = []
	for i: int in 3:
		var c := CoreState.new()
		c.id = "core:t%d" % i
		c.card_id = "CR1-001"
		c.owner = 1
		c.place = CoreState.ON_FIELD
		c.hex = to + [Hex.DIRECTIONS[4], Hex.DIRECTIONS[5], Hex.DIRECTIONS[5] * 2][i]
		s.cores.append(c)
		cores.append(c)
	var beside: Vector2i = cores[2].hex
	var e_hp: int = e.hp
	assert_eq(_play(s, 0, "TQ-070"), "")
	assert_true(JsonUtil.as_array(_ask(s).get("options", [])).has(Hex.to_json(to)), "anything may lie where it lands")
	assert_eq(_choose(s, 0, Hex.to_json(to)), "")
	assert_eq(a.hex, to)
	assert_eq(w.hexes, [to + Hex.DIRECTIONS[1] * 2] as Array[Vector2i], "the wall hex under it is broken, the rest stands")
	assert_false(s.walls.has(whole), "a wall wholly under it is gone")
	assert_eq(s.walls.size(), 1)
	assert_ne(e.hex, to, "the hero the carried one landed on made room")
	assert_true(st.covers(e.hex), "on the stage")
	assert_eq(Hex.distance(e.hex, to), 1)
	assert_eq(e.hp, e_hp, "no DMG")
	assert_true(e.is_on_map(), "no ring-out")
	assert_eq(f.hex, to + Hex.DIRECTIONS[3], "a hero on another hex of it stays, now on the stage")
	for i: int in 2:
		assert_false(st.covers(cores[i].hex), "a core under it flew off")
		assert_true(Hex.distance(cores[i].hex, to) <= 4, "within 3 of the stage")
		assert_null(s.stage_at(cores[i].hex))
		assert_null(s.hero_at(cores[i].hex))
	assert_ne(cores[0].hex, cores[1].hex)
	assert_eq(cores[2].hex, beside, "a core beside it stays")
	# The same seed, the same hexes: every seat sees the cores land alike.
	assert_eq(_events(s, "core_moved").size(), 2)
	# The table flies them from where they lay (the events say so).
	var first_core: Dictionary = _events(s, "core_moved")[0]
	assert_eq(JsonUtil.as_hex(first_core.get("from", null)), to + Hex.DIRECTIONS[4])
	var pushes: Array = _events(s, "moved").filter(func(ev: Dictionary) -> bool: return str(ev.get("by", "")) == "stage_push")
	assert_eq(pushes.size(), 1)
	var push: Dictionary = pushes[0]
	assert_eq(JsonUtil.as_hex(push.get("from", null)), to)


func test_the_stage_move_is_read_from_the_cards_text() -> void:
	assert_eq(catalog.get_card("TQ-070").unparsed.size(), 0)
	var worded: CardDef = CardDef.from_card({"id": "TQ-071", "name": "Lever", "type": "Action", "color": "Red", "cost": 6,
		"text": "Preroll Phase: Move a Stage you are standing on up to 5 spaces (It may be placed outside of the central area but not in 3 space of another Stage)."})
	assert_eq(worded.fx, "PREROLL: MOVE_STAGE 5")
	assert_eq(worded.unparsed.size(), 0, ", ".join(worded.unparsed))
