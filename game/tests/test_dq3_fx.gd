extends GutTest
## The fx words that came with DQ3 (2026-12-28), each on a small made-up card with an fx line of its own, played
## through the real moves.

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
	{"id": "TR-001", "name": "Close Order", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE IF SAME_STAGE 2: BUFF ALL_FRIENDLY PWR 2000"},
	{"id": "TR-002", "name": "All Aboard", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL: REQUIRE SAME_STAGE 3 ALL; DRAW ME 1"},
	{"id": "TR-003", "name": "Underdog", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE IF FEWER_STAGES: BUFF ALL_FRIENDLY PWR 2000"},
	{"id": "TR-004", "name": "Quiet Badge", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "END IF QUIET_TURN: DRAW ME 1"},
	{"id": "TR-005", "name": "Sheathed Cut", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF WEARS {Sword}: BUFF SELF DMG 2"},
	{"id": "TR-006", "name": "Fresh Start", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF FULL_HP: BUFF SELF PWR 2000"},
	{"id": "TR-007", "name": "From The Bench", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: REQUIRE IN_START; DRAW ME 1"},
	{"id": "TR-008", "name": "High Spirits", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE WON_LAST_TURN {Haki}; DRAW ME 2"},
	{"id": "TR-009", "name": "Wake", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE FALLEN {Haki} 1; DRAW ME 1\nPREROLL INSTEAD IF FALLEN {Haki} 2: HEAL ALL_FRIENDLY FULL"},
	# Counters.
	{"id": "TR-010", "name": "Reaper", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "PASSIVE: BUFF SELF PWR 1000 PER DEALT 5"},
	{"id": "TR-011", "name": "Scarred", "type": "Hero", "color": "Red", "wt": 2, "stats": HERO, "fx": "PASSIVE: BUFF SELF PWR 1000 PER LOST 5"},
	{"id": "TR-012", "name": "Sore Ring", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF LOSE: CHOOSE ME [SACRIFICE; DRAW ME 1 PER TAKEN_TURN] [NOOP]"},
	{"id": "TR-013", "name": "Rally", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: BUFF SELF PWR 3000 PER ALLY_IN_BATTLE"},
	{"id": "TR-014", "name": "Lone Star", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: BUFF ALL_FRIENDLY PWR 2000 WITH {Haki} ALONE"},
	{"id": "TR-015", "name": "Blood Price", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: COST_DAMAGE 3; DRAW ME 1"},
	{"id": "TR-016", "name": "Cadet", "type": "Hero", "color": "Blue", "wt": 2, "traits": ["Haki"], "stats": HERO},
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

func test_same_stage_counts_the_players_heroes_on_one_revealed_stage() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-001")
	var a: HeroState = s.hero(ALPHA)
	_stage(s, "TS-003", a.hex)
	assert_eq(engine.stat(s, a, "pwr"), 2000, "one hero on it")
	_near(s, BRAVO, ALPHA, 1)
	assert_eq(engine.stat(s, a, "pwr"), 4000)
	assert_eq(engine.stat(s, s.hero(CHARLIE), "pwr"), engine.stat_flat(s, s.hero(CHARLIE), "pwr") + 2000, "every hero of the player gets it")
	# On two stages, one each: not the same one.
	_put(s, BRAVO, 3, 3)
	_stage(s, "TS-006", s.hero(BRAVO).hex)
	assert_eq(engine.stat(s, a, "pwr"), 2000)
	# An opponent's hero beside it is not "your Heroes".
	_near(s, ECHO, ALPHA, 1)
	assert_eq(engine.stat(s, a, "pwr"), 2000)
	# Nor is a stage still face down one they stand on.
	var t: GameState = _state()
	t.player(0).assists.append("TR-001")
	_stage(t, "TS-003", t.hero(ALPHA).hex, false)
	_near(t, BRAVO, ALPHA, 1)
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 2000)


func test_same_stage_all_wants_every_hero_of_the_player() -> void:
	var s: GameState = _state()
	_stage(s, "TS-003", s.hero(ALPHA).hex)
	_near(s, BRAVO, ALPHA, 1)
	assert_string_contains(_play(s, 0, "TR-002", ALPHA), "not on the same stage")
	_near(s, CHARLIE, ALPHA, 2)
	s.hero(CHARLIE).zone = HeroState.ZONE_KO
	assert_ne(_play(s, 0, "TR-002", ALPHA), "", "one of the three is KO'd")
	s.hero(CHARLIE).zone = HeroState.ZONE_MAP
	assert_eq(_play(s, 0, "TR-002", ALPHA), "")


func test_fewer_stages_compares_the_claimed_ones() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-003")
	var a: HeroState = s.hero(ALPHA)
	assert_eq(engine.stat(s, a, "pwr"), 2000, "none each")
	var theirs: StageState = _stage(s, "TS-003", Hex.offset_to_axial(2, 2))
	theirs.claimed_by = 1
	assert_eq(engine.stat(s, a, "pwr"), 4000)
	var mine: StageState = _stage(s, "TS-006", Hex.offset_to_axial(13, 13))
	mine.claimed_by = 0
	assert_eq(engine.stat(s, a, "pwr"), 2000, "one each")


func test_quiet_turn_is_a_turn_without_any_battle() -> void:
	var s: GameState = _state(GameState.PHASE_END)
	s.hero(ALPHA).equipment.append("TR-004")
	var hand: int = s.player(0).hand.size()
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(s.player(0).hand.size(), hand + 1)
	# Somebody else's battle counts too.
	s.battles = [{"heroes": [BRAVO, FOXTROT], "resolved": true}]
	engine.fx.fire_phase(s, GameState.PHASE_END)
	assert_eq(s.player(0).hand.size(), hand + 1)


func test_wears_asks_for_an_equipment_with_the_tag() -> void:
	var s: GameState = _state()
	_battle(s)
	var dmg: int = engine.stat(s, s.hero(ALPHA), "dmg")
	assert_eq(_play(s, 0, "TR-005", ALPHA), "", "played all the same")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), dmg)
	s.hero(ALPHA).equipment.append("TA-024")
	dmg = engine.stat(s, s.hero(ALPHA), "dmg")
	assert_eq(_play(s, 0, "TR-005", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), dmg + 2)


func test_full_hp_is_read_as_the_card_is_played() -> void:
	var s: GameState = _state()
	_battle(s)
	var a: HeroState = s.hero(ALPHA)
	assert_eq(_play(s, 0, "TR-006", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), 4000)
	a.hp -= 1
	assert_eq(engine.stat(s, a, "pwr"), 4000, "what it got stays")
	assert_eq(_play(s, 0, "TR-006", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), 4000)


func test_in_start_is_a_card_for_a_hero_in_its_start_zone() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	assert_string_contains(_play(s, 0, "TR-007", ALPHA), "start zone")
	s.hero(ALPHA).zone = HeroState.ZONE_STRIP
	assert_eq(_play(s, 0, "TR-007", ALPHA), "")


func test_won_last_turn_remembers_the_winners_for_one_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	assert_string_contains(_play(s, 0, "TR-008", ALPHA), "won a battle last turn")
	var then: int = s.turn
	_battle(s)
	_stronger(s, ALPHA)
	_fight(s)
	# The battle was the turn's last thing: the next turn has begun.
	assert_eq(s.turn, then + 1)
	assert_eq(s.wins, [{"turn": then, "hero": ALPHA}] as Array[Dictionary])
	s.phase = GameState.PHASE_PREROLL
	s.active = {0: ALPHA, 1: ECHO}
	s.player(0).energy = 5
	var kept: GameState = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_eq(_play(kept, 0, "TR-008", ALPHA), "", "through a save too")
	# A winner without the tag is no reason, nor is the opponent's.
	s.wins = [{"turn": s.turn - 1, "hero": BRAVO}, {"turn": s.turn - 1, "hero": ECHO}] as Array[Dictionary]
	assert_ne(_play(s, 0, "TR-008", ALPHA), "")
	s.wins = [{"turn": s.turn - 1, "hero": ALPHA}] as Array[Dictionary]
	s.turn += 1
	engine._draw_phase(s)
	assert_eq(s.wins.size(), 0, "two turns ago is over")


func test_fallen_counts_every_ko_of_a_hero_with_the_tag() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.active = {0: BRAVO, 1: ECHO}
	s.hero(BRAVO).card_id = "TR-010"
	_put(s, BRAVO, 5, 5)
	assert_string_contains(_play(s, 0, "TR-009", BRAVO), "KO'd in this match")
	# Charlie carries the tag only while it is evolved: what it was as it fell counts.
	_put(s, CHARLIE, 3, 3)
	s.hero(CHARLIE).evolutions.append("TA-012")
	engine.fall(s, s.hero(CHARLIE), "trap")
	assert_eq(engine.fallen_count(s, 0, "{Haki}"), 1)
	assert_eq(engine.fallen_count(s, 1, "{Haki}"), 0)
	var hand: int = s.player(0).hand.size()
	assert_eq(_play(s, 0, "TR-009", BRAVO), "")
	assert_eq(s.player(0).hand.size(), hand + 1)
	# The same hero again.
	engine.revive(s, s.hero(ALPHA), 5)
	_put(s, ALPHA, 8, 10)
	engine.fall(s, s.hero(ALPHA), "trap")
	engine.revive(s, s.hero(ALPHA), 5)
	_put(s, ALPHA, 8, 10)
	engine.fall(s, s.hero(ALPHA), "trap")
	assert_eq(engine.fallen_count(s, 0, "{Haki}"), 3)
	s.hero(BRAVO).hp = 4
	hand = s.player(0).hand.size()
	assert_eq(_play(s, 0, "TR-009", BRAVO), "")
	assert_eq(s.player(0).hand.size(), hand, "the heal instead of the card")
	assert_eq(s.hero(BRAVO).hp, 10)
	assert_eq(engine.fallen_count(GameState.from_dict(s.to_dict()), 0, "{Haki}"), 3)


# --- Counters ---------------------------------------------------------------------------------------

func test_dealt_counts_only_the_hp_that_came_off() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-010")
	var a: HeroState = s.hero("p0:TR-010")
	var e: HeroState = s.hero(ECHO)
	engine.hero_damage(s, e, 4, false, a.id)
	assert_eq([a.dealt, e.lost, e.taken_turn], [4, 4, 4])
	assert_eq(engine.stat(s, a, "pwr"), 2000)
	e.hp = 2
	engine.hero_damage(s, e, 5, false, a.id)
	assert_eq(a.dealt, 6, "a hit for 5 on 2 HP is 2")
	assert_eq(engine.stat(s, a, "pwr"), 3000)
	# Its own side's heroes count, itself does not.
	engine.hero_damage(s, _put(s, BRAVO, 4, 4), 1, false, a.id)
	assert_eq(a.dealt, 7)
	engine.hero_damage(s, a, 2, false, a.id)
	assert_eq(a.dealt, 7)
	# One that cannot be KO'd stays at 1: only what came off.
	var f: HeroState = _put(s, FOXTROT, 9, 2)
	f.hp = 3
	f.statuses["no_ko"] = 1
	engine.hero_damage(s, f, 9, false, a.id)
	assert_eq([a.dealt, f.lost, f.hp], [9, 2, 1])


func test_a_battle_hit_counts_what_landed_on_the_hero() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL, "TR-010")
	var a: HeroState = s.hero("p0:TR-010")
	_battle(s, PackedStringArray(), a.id)
	_stronger(s, a.id)
	s.settings.knockback = "grid"
	while s.pending.is_empty() and not s.round_over:
		engine.apply(s, Move.make(Move.PASS, s.to_act))
	# 3 DMG: one of them is paid with a card from the hand.
	var paid: String = s.player(1).hand[0]
	assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, 1, {"target": ECHO, "cards": [paid]})), "")
	assert_eq(a.dealt, 2)
	assert_eq(s.hero(ECHO).lost, 2)


func test_lost_counts_paid_hp_too_and_outlives_a_ko() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL, "TR-011")
	var a: HeroState = s.hero("p0:TR-011")
	assert_eq(_play(s, 0, "TR-015", a.id), "")
	assert_eq(a.lost, 3)
	engine.hero_damage(s, a, 2, false, ECHO)
	assert_eq(a.lost, 5)
	assert_eq(engine.stat(s, a, "pwr"), 3000)
	engine.heal(s, a, 5)
	assert_eq(a.lost, 5, "healing gives nothing back")
	engine.hero_damage(s, a, 99, false, ECHO)
	assert_true(a.is_ko())
	assert_eq(a.lost, 15)
	engine.revive(s, a, 10)
	assert_eq(engine.stat(s, a, "pwr"), 5000)
	var back: HeroState = GameState.from_dict(s.to_dict()).hero(a.id)
	assert_eq([back.lost, back.taken_turn], [15, 15])
	s.turn += 1
	engine._draw_phase(s)
	assert_eq([a.lost, a.taken_turn], [15, 0])


func test_a_worn_card_goes_for_a_card_per_dmg_taken_this_turn() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-012")
	engine.hero_damage(s, a, 1, false, "trap")
	_battle(s)
	_stronger(s, ECHO)
	var hand: int = s.player(0).hand.size()
	_fight(s, 0)
	assert_false(a.equipment.has("TR-012"))
	assert_true(s.player(0).graveyard.has("TR-012"))
	assert_eq(a.lost, 4)
	assert_eq(a.taken_turn, 0, "the next turn has begun")
	assert_eq(s.player(0).hand.size(), hand + 4 + 1, "the DMG before the battle counts too; 1 is the new turn's draw")
	var t: GameState = _state()
	t.hero(ALPHA).equipment.append("TR-012")
	_battle(t)
	_stronger(t, ECHO)
	hand = t.player(0).hand.size()
	_fight(t, 1)
	assert_true(t.hero(ALPHA).equipment.has("TR-012"), "it may stay")
	assert_eq(t.player(0).hand.size(), hand + 1, "the new turn's draw")


func test_ally_in_battle_counts_the_other_friendly_heroes() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TR-013", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000, "nobody else")
	_battle(s, PackedStringArray([BRAVO, CHARLIE]))
	assert_eq(_play(s, 0, "TR-013", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 8000)


func test_alone_is_the_only_hero_of_its_side_in_the_battle() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-014")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000, "no battle")
	_battle(s)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 4000)
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000)
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 4000, "the opponent's heroes do not matter")


func test_a_state_without_the_counts_reads_as_before() -> void:
	var s: GameState = _state()
	var d: Dictionary = s.to_dict()
	assert_false(JsonUtil.as_dict(JsonUtil.as_dict(d["heroes"])[ALPHA]).has("lost"), "written only once there is something")
	d.erase("wins")
	assert_eq(GameState.from_dict(d).wins.size(), 0)
