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
	# Discarding, paying, drawing, searching.
	{"id": "TR-020", "name": "Dear Blow", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "bonus": {"pwr": 5000}, "fx": "BATTLE: COST_DISCARD 1"},
	{"id": "TR-021", "name": "Dearest Blow", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: COST_DISCARD 2 PHASE BATTLE; BUFF SELF DMG 1"},
	{"id": "TR-022", "name": "Burn It All", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: DISCARD_ANY; BUFF SELF PWR 2000 PER COUNT"},
	{"id": "TR-023", "name": "Burn Some", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: DISCARD_ANY {Sword}; BUFF SELF PWR 3000 PER COUNT"},
	{"id": "TR-024", "name": "Meter", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL ONCE OPTIONAL: PAY_UPTO 4; BUFF EQUIPPED PWR 1000 TURN PER COUNT; BUFF EQUIPPED RNG 1 TURN IF_COUNT 4"},
	{"id": "TR-025", "name": "Battle Meter", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: PAY_UPTO 8; BUFF EQUIPPED PWR 1000 PER COUNT"},
	{"id": "TR-026", "name": "Old Page", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: SET_COST ME 1 COMBO PART {Haki}"},
	{"id": "TR-027", "name": "Come Again", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: HEAL SELF 3; SHUFFLE_THIS"},
	{"id": "TR-028", "name": "Lucky Draw", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: DRAW_PLAY {Sword} 1"},
	{"id": "TR-029", "name": "Show And Tell", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL RANGE: DIG 5 {Sword} SHOW_ANY; DAMAGE OTHER 2 IF_COUNT 2"},
	{"id": "TR-030", "name": "Big Haki", "type": "Combo", "ingredients": ["TA-049", "TA-040"], "extraCost": 3, "introducedIn": "TA", "comboKind": "solo", "text": "x", "fx": "BATTLE: BUFF SELF DMG 1"},
	{"id": "TR-031", "name": "Big Plain", "type": "Combo", "ingredients": ["TA-040", "TA-041"], "extraCost": 3, "introducedIn": "TA", "comboKind": "solo", "text": "x", "fx": "BATTLE: BUFF SELF DMG 1"},
	{"id": "TR-032", "name": "Small Haki", "type": "Combo", "ingredients": ["TA-049", "TA-041"], "extraCost": 0, "introducedIn": "TA", "comboKind": "solo", "text": "x", "fx": "BATTLE: BUFF SELF DMG 1"},
	{"id": "TR-033", "name": "Dear Sword", "type": "Equipment", "color": "Red", "cost": 5, "traits": ["General", "Sword"]},
	{"id": "TR-034", "name": "Mimicry", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: COPY_LAST"},
	# Undoing a card.
	{"id": "TR-040", "name": "Swallow", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: NEGATE_LAST COSTS_UPTO 3 TAKE"},
	{"id": "TR-041", "name": "Send It Back", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: NEGATE_LAST {Haki} TAKE"},
	{"id": "TR-042", "name": "Hand Mirror", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE OPTIONAL: NEGATE_LAST {Haki} TAKE; SACRIFICE"},
	{"id": "TR-046", "name": "Close The Door", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: NEGATE_LAST RANGE 4"},
	{"id": "TR-043", "name": "Haki Bolt", "type": "Action", "color": "Red", "cost": 2, "traits": ["General", "Haki"], "bonus": {"pwr": 4000}, "fx": "BATTLE: BUFF SELF PWR 3000"},
	{"id": "TR-044", "name": "Dear Bolt", "type": "Action", "color": "Red", "cost": 4, "traits": ["General", "Haki"], "bonus": {"pwr": 5000}},
	{"id": "TR-045", "name": "Haki Lens", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PLAYED IF TAG {Haki} PHASE BATTLE: BUFF CARD_HERO PWR 2000"},
	# Cards that answer what happened.
	{"id": "TR-050", "name": "Grave Fire", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "DISCARDED: BUFF SELF PWR 1000 TURN"},
	{"id": "TR-051", "name": "Little Helper", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "DEALT OPTIONAL RANGE IF FOR {Alpha}: DAMAGE OTHER 1 QUIET"},
	{"id": "TR-052", "name": "Dancing Shoes", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "DEALT OPTIONAL: MOVE SELF 1"},
	{"id": "TR-053", "name": "Itchy Coat", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "HURT ONCE IF BY_OPP PHASE BATTLE: DISCARD OPP 1"},
	{"id": "TR-054", "name": "Poke", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: DAMAGE ENEMY 1"},
	{"id": "TR-055", "name": "Sweep", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: DAMAGE ALL_ENEMY_IN_RANGE 1"},
	{"id": "TR-056", "name": "Blood Price", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: COST_DAMAGE 1; BUFF SELF PWR 9000"},
	{"id": "TR-057", "name": "Tally", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "DEALT OPTIONAL: DRAW ME 1"},
	# A KO that does not come.
	{"id": "TR-060", "name": "Charm", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: SAVE_KO EQUIPPED"},
	{"id": "TR-061", "name": "Fuse", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: LAST_STAND 5 5"},
	{"id": "TR-062", "name": "Ashes", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: REBIRTH SELF"},
	{"id": "TR-063", "name": "Empty Hands", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: STATUS SELF NO_KO TURN; HIT_BACK 2"},
	{"id": "TR-064", "name": "Guardian", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: SAVE_KO ALL_FRIENDLY"},
	# What stays on a hero.
	{"id": "TR-070", "name": "Nap", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: SLEEP SELF DRAW 1 NOT_IN_START"},
	{"id": "TR-071", "name": "Snooze", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: SLEEP FRIENDLY HEAL 2"},
	{"id": "TR-072", "name": "Spite", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: MARK_HITTERS -2000 -2 2"},
	{"id": "TR-073", "name": "Dare", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: GRUDGE ENEMY 6000"},
	{"id": "TR-074", "name": "Legacy", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: HAND_OVER {Bravo}; GAIN_TAG LAST {Royal} KEEP; STATUS LAST NO_DMG TURN; STATUS SELF DOOMED TURN"},
	{"id": "TR-075", "name": "Alpha's Own", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["Alpha"], "bonus": {"pwr": 1000}},
	{"id": "TR-016", "name": "Cadet", "type": "Hero", "color": "Blue", "wt": 2, "traits": ["Haki"], "stats": HERO},
	# On the map.
	{"id": "TR-080", "name": "Long Shot", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: DAMAGE ENEMY 1 WITHIN 5; KNOCKBACK LAST 3 TOWARDS"},
	{"id": "TR-081", "name": "By Your Side", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE IN_START; TELEPORT SELF BESIDE {Bravo}; STATUS SELF NO_ROLL TURN"},
	{"id": "TR-082", "name": "Step Out", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: GO_HOME SELF"},
	{"id": "TR-083", "name": "Fence", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE RANGE: DISCARD_ANY; WALL_LINE 2 PER COUNT"},
	{"id": "TR-084", "name": "Power Cut", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: DRAIN_STAGE ALL"},
	{"id": "TR-085", "name": "Second Wind", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: GRAVE_EVO {Alpha}"},
	{"id": "TR-086", "name": "Thick Coat", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: DAMAGE_MOD EQUIPPED -1 BY_OPP"},
	# Stages and combos.
	{"id": "TRS-1", "name": "Pyre", "type": "Stage", "fx": "PASSIVE: KO_DRAW 3 EACH"},
	{"id": "TRS-2", "name": "Gate", "type": "Stage", "fx": "PASSIVE: ENERGY_NEEDS 2"},
	{"id": "TRS-3", "name": "Hall", "type": "Stage", "fx": "BATTLE: BUFF MOST_CARDS PWR 3000 PICK"},
	{"id": "TRS-4", "name": "Trial", "type": "Stage", "fx": "CLAIMED: SEARCH ME ANY"},
	{"id": "TR-090", "name": "Winner Takes", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN: KO ENEMY\nBATTLE IF LOSE: KO ALL_FRIENDLY_IN_BATTLE PICK BY_OPP"},
	{"id": "TR-091", "name": "Three Strong", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF ALLIES ANY 3: BUFF SELF DMG 3"},
	{"id": "TR-092", "name": "Look It Up", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: SEARCH ME {Haki} EVOLUTION"},
	{"id": "TR-096", "name": "Alpha, Haki Form", "type": "Evolution", "hero": "Alpha", "evo": 1, "color": "Red", "cost": 1, "traits": ["Haki"], "stats": HERO},
	{"id": "TR-093", "name": "Keeper", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TR-094", "name": "Relic", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TR-095", "name": "Cape", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "END IF ACTIVATED: DRAW ME 1\nPLAYED IF TAG ANY EVOLUTION FOR_SELF: SACRIFICE"},
	{"id": "TRC-1", "name": "Never Lost", "type": "Combo", "comboKind": "table", "ingredients": ["TR-093", "TR-094"], "extraCost": 3, "text": "x",
		"fx": "PASSIVE IF IN_PLAY {Keeper}: TO_HAND {Relic} {Alpha, Awakened}"},
	{"id": "TRC-2", "name": "Two Assists", "type": "Combo", "comboKind": "table", "ingredients": ["TR-093", "TR-001"], "extraCost": 0, "text": "x",
		"fx": "PASSIVE IF IN_PLAY {Keeper} {Close Order}: COST ME -1 FOR {Alpha} IN BATTLE"},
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


## How many times that card said it answered something.
func _told(s: GameState, card: String) -> int:
	return _events(s, "triggered").filter(func(e: Dictionary) -> bool: return str(e.get("card", "")) == card).size()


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


# --- Discarding and paying --------------------------------------------------------------------------

func _hand(s: GameState, slot: int, cards: Array) -> void:
	s.player(slot).hand = PackedStringArray(cards)


func test_a_discard_as_a_price_is_picked_by_its_player_and_the_card_itself_does_not_count() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 0, [])
	assert_string_contains(_play(s, 0, "TR-020", ALPHA), "needs 1 card to discard")
	assert_eq(s.player(0).energy, 10, "nothing was paid")
	_hand(s, 0, ["TR-020"])
	assert_eq(_play(s, 0, "TR-020", ALPHA), "", "the other copy pays")
	assert_eq(s.player(0).hand.size(), 0)
	assert_eq(Array(s.player(0).graveyard), ["TR-020", "TR-020"])
	_hand(s, 0, ["TA-040", "TA-041"])
	assert_eq(_play(s, 0, "TR-020", ALPHA), "")
	assert_eq([_ask(s)["kind"], _ask(s)["min"], _ask(s)["max"]], ["cards", 1, 1])
	assert_ne(_choose(s, 0, []), "")
	assert_ne(_choose(s, 0, ["TA-040", "TA-041"]), "")
	assert_ne(_choose(s, 0, ["TA-012"]), "", "not in the hand")
	assert_ne(_choose(s, 0, "TA-040"), "", "a list, not a card")
	assert_eq(_choose(s, 0, ["TA-041"]), "")
	assert_eq(Array(s.player(0).hand), ["TA-040"])


func test_a_price_in_cards_of_a_phase_takes_only_those() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 0, ["TR-020", "TR-027"])
	assert_string_contains(_play(s, 0, "TR-021", ALPHA), "Battle Phase cards")
	_hand(s, 0, ["TR-020", "TR-027", "TR-022"])
	assert_eq(_play(s, 0, "TR-021", ALPHA), "", "exactly two: nothing to pick")
	assert_true(s.pending.is_empty())
	assert_eq(Array(s.player(0).hand), ["TR-027"])
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 4)


func test_discard_any_counts_what_went() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 0, ["TA-040", "TA-040", "TA-024"])
	assert_eq(_play(s, 0, "TR-022", ALPHA), "")
	assert_ne(_choose(s, 0, ["TA-024", "TA-024"]), "", "only one of those")
	# Through a save in the middle of the question.
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_eq(_choose(s, 0, ["TA-040", "TA-040"]), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 6000)
	assert_eq(Array(s.player(0).hand), ["TA-024"])
	_hand(s, 0, ["TA-040", "TA-024"])
	assert_eq(_play(s, 0, "TR-023", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["TA-024"], "only cards with the tag")
	assert_eq(_choose(s, 0, []), "", "none is an answer")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 6000)
	_hand(s, 0, ["TA-040"])
	assert_eq(_play(s, 0, "TR-023", ALPHA), "", "with none to give it is played all the same")
	assert_true(s.pending.is_empty())


func test_the_opponent_learns_nothing_of_a_pick_of_cards() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 0, ["TA-040", "TA-024", "TA-024"])
	assert_eq(_play(s, 0, "TR-023", ALPHA), "")
	var theirs: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 1, catalog)["pending"])[0])
	assert_eq(JsonUtil.as_array(theirs["options"]), [], "not even how many")
	assert_false(theirs.has("max"))
	assert_false(JSON.stringify(theirs).contains("TA-024"))
	var own: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["pending"])[0])
	assert_eq(JsonUtil.as_array(own["options"]).size(), 2)


func test_pay_upto_takes_what_its_player_says() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-024")
	var use: Move = Move.make(Move.USE_ABILITY, 0, {"hero": ALPHA, "card": "TR-024", "index": 0})
	s.player(0).energy = 0
	var offered: Callable = func() -> bool: return engine.fx.usable_abilities(s, 0).any(func(x: Dictionary) -> bool: return x["card"] == "TR-024")
	assert_false(JsonUtil.as_bool(offered.call()), "nothing to pay with: not offered")
	s.player(0).energy = 3
	assert_true(JsonUtil.as_bool(offered.call()))
	assert_eq(engine.apply(s, use), "")
	assert_eq([_ask(s)["kind"], _ask(s)["options"]], ["number", [0, 1, 2, 3]])
	assert_ne(_choose(s, 0, 4), "")
	assert_eq(_choose(s, 0, 2), "")
	assert_eq(s.player(0).energy, 1)
	assert_eq(engine.stat(s, a, "pwr"), 4000)
	assert_eq(engine.stat(s, a, "rng"), 3)
	var t: GameState = _state()
	t.hero(ALPHA).equipment.append("TR-024")
	assert_eq(engine.apply(t, use), "")
	assert_eq(_choose(t, 0, 4), "")
	assert_eq(engine.stat(t, t.hero(ALPHA), "rng"), 4, "all four")


func test_pay_upto_at_the_start_of_the_battle_phase_asks_only_a_hero_that_fights() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-025")
	_battle(s)
	assert_eq(str(_ask(s)["kind"]), "number")
	assert_eq(_choose(s, 0, 5), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 7000)
	var t: GameState = _state()
	_put(t, CHARLIE, 2, 2)
	t.hero(CHARLIE).equipment.append("TR-025")
	_battle(t)
	assert_true(t.pending.is_empty())


func test_a_copied_card_asks_no_price_in_cards() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 1, ["TA-040", "TA-041"])
	assert_eq(_play(s, 1, "TR-021", ECHO), "needs 2 Battle Phase cards to discard")
	_hand(s, 1, ["TR-020", "TR-020"])
	assert_eq(_play(s, 1, "TR-021", ECHO), "")
	_hand(s, 0, [])
	assert_eq(_play(s, 0, "TR-034", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 4)


func test_combos_with_a_card_of_the_tag_cost_what_the_line_says() -> void:
	var s: GameState = _state()
	assert_eq(engine.combo_cost(s, 0, catalog.get_card("TR-030")), 3)
	s.hero(BRAVO).equipment.append("TR-026")
	assert_eq(engine.combo_cost(s, 0, catalog.get_card("TR-030")), 1)
	assert_eq(engine.combo_cost(s, 0, catalog.get_card("TR-031")), 3, "neither of its cards has the tag")
	assert_eq(engine.combo_cost(s, 0, catalog.get_card("TR-032")), 0, "never dearer")
	assert_eq(engine.combo_cost(s, 1, catalog.get_card("TR-030")), 3, "the player's own only")
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TA-049"), s.hero(ALPHA)), catalog.get_card("TA-049").cost, "cards cost what they did")


func test_shuffle_this_puts_the_card_back_into_the_deck() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.hero(ALPHA).hp = 5
	var deck: int = s.player(0).deck.size()
	assert_eq(_play(s, 0, "TR-027", ALPHA), "")
	assert_eq(s.hero(ALPHA).hp, 8)
	assert_false(s.player(0).graveyard.has("TR-027"))
	assert_eq(s.player(0).deck.size(), deck + 1)
	assert_true(s.player(0).deck.has("TR-027"))


func test_draw_play_lets_a_drawn_card_with_the_tag_cost_less_this_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.player(0).deck.insert(0, "TR-033")
	assert_eq(_play(s, 0, "TR-028", ALPHA), "")
	assert_eq(s.player(0).hand[-1], "TR-033")
	var a: HeroState = s.hero(ALPHA)
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TR-033"), a), 1)
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TA-013"), a), 5, "that card only")
	# The opponent is not told what was drawn, not even that it fits.
	assert_eq(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 1, catalog)["turn_mods"]).size(), 0)
	assert_eq(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["turn_mods"]).size(), 1)
	assert_false(JSON.stringify(NetProtocol.redact(s.to_dict(), 1, catalog)).contains("TR-033"))
	var left: int = s.player(0).energy
	assert_eq(_play(s, 0, "TR-033", ALPHA), "")
	assert_eq(s.player(0).energy, left - 1)
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TR-033"), s.hero(ALPHA)), 5, "once")
	var t: GameState = _state(GameState.PHASE_PREROLL)
	t.player(0).deck.insert(0, "TA-013")
	assert_eq(_play(t, 0, "TR-028", ALPHA), "")
	assert_eq(t.turn_mods.size(), 0, "drawn, and that is all")


func test_dig_show_any_shows_several_and_keeps_one() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0)
	s.player(0).deck = PackedStringArray(["TA-024", "TA-040", "TR-033", "TA-041", "TA-024", "TX-011"])
	_hand(s, 0, [])
	assert_eq(_play(s, 0, "TR-029", ALPHA), "")
	assert_eq([_ask(s)["kind"], _ask(s)["options"], _ask(s)["fits"]], ["cards", ["TA-024", "TR-033", "TA-024"], [0, 2, 4]])
	assert_false(JSON.stringify(NetProtocol.redact(s.to_dict(), 1, catalog)["pending"]).contains("TR-033"), "only its player looks")
	assert_eq(_choose(s, 0, ["TA-024", "TR-033"]), "")
	assert_eq(_events(s, "card_shown").size(), 2)
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["TA-024", "TR-033"])
	assert_eq(_choose(s, 0, "TR-033"), "")
	assert_eq(Array(s.player(0).hand), ["TR-033"])
	assert_eq(s.player(0).deck.size(), 5)
	assert_eq(s.player(0).deck[0], "TX-011", "the rest went to the bottom")
	assert_eq(s.hero(ECHO).hp, 8, "two shown: the DMG")
	# One shown: taken, and no DMG. None: nothing.
	for shown: Array in [["TA-024"], []]:
		var t: GameState = _state()
		_near(t, ECHO, ALPHA, 0)
		t.player(0).deck = PackedStringArray(["TA-024", "TA-040", "TX-011"])
		_hand(t, 0, [])
		assert_eq(_play(t, 0, "TR-029", ALPHA), "")
		assert_eq(_choose(t, 0, shown), "")
		assert_true(t.pending.is_empty())
		assert_eq(Array(t.player(0).hand), shown)
		assert_eq(t.player(0).deck.size(), 3 - shown.size())
		assert_eq(t.hero(ECHO).hp, 10)


# --- Undoing a card ---------------------------------------------------------------------------------

func test_an_undone_card_gives_the_power_of_its_box_to_the_hero() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TR-040", ALPHA), "no card of the opponent to undo")
	assert_eq(_play(s, 1, "TR-043", ECHO), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 9000)
	assert_eq(_play(s, 0, "TR-040", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 2000)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 6000, "the box, not what the text gave")
	assert_eq(_events(s, "power_taken").size(), 1)
	assert_eq(JsonUtil.as_int(_events(s, "power_taken")[0]["amount"]), 4000)
	# Undone in turn, the thief gives it back to whoever undoes it; the box of the thief itself is empty.
	assert_eq(_play(s, 1, "TR-040", ECHO), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000)
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 2000)
	assert_eq(_events(s, "power_taken").size(), 1, "nothing in that box")


func test_a_card_too_dear_is_not_undone() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 1, "TR-043", ECHO), "")
	assert_eq(_play(s, 1, "TR-044", ECHO), "")
	assert_eq(_play(s, 0, "TR-040", ALPHA), "no card of the opponent to undo", "only the last card is looked at")


func test_a_card_for_a_hero_with_too_little_range_is_not_undone() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 1, "TR-043", ECHO), "")
	assert_lt(engine.stat(s, s.hero(ECHO), "rng"), 4)
	assert_eq(_play(s, 0, "TR-046", ALPHA), "no card of the opponent to undo")
	s.hero(ECHO).add_bonus(s.hero(ECHO).phase_bonus, "rng", 4)
	assert_eq(_play(s, 0, "TR-046", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 2000)
	assert_eq(_events(s, "power_taken").size(), 0)


func test_a_card_without_the_tag_covers_the_one_before_it() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 1, "TR-044", ECHO), "")
	assert_eq(_play(s, 1, "TA-040", ECHO), "")
	assert_eq(_play(s, 0, "TR-041", ALPHA), "no card of the opponent to undo")
	assert_eq(_play(s, 1, "TR-043", ECHO), "")
	assert_eq(_play(s, 0, "TR-041", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 6000, "the box of the last one")
	assert_eq(_play(s, 0, "TR-041", ALPHA), "no card of the opponent to undo", "undone, it still covers what is under it")


func test_what_a_card_in_play_added_is_not_the_cards_own_power() -> void:
	var s: GameState = _state()
	s.player(1).assists.append("TR-045")
	_battle(s)
	assert_eq(_play(s, 1, "TR-044", ECHO), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 9000, "2000 + 5000 + 2000")
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_eq(_play(s, 0, "TR-041", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 2000)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 7000)


func test_an_equipment_that_undoes_a_card_goes_to_the_graveyard_for_it() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-042")
	_battle(s)
	var offered: Callable = func() -> bool: return engine.fx.usable_abilities(s, 0).any(func(x: Dictionary) -> bool: return x["card"] == "TR-042")
	assert_eq(_play(s, 1, "TA-040", ECHO), "")
	s.to_act = 0
	assert_false(JsonUtil.as_bool(offered.call()), "no such card yet")
	assert_eq(_play(s, 1, "TR-044", ECHO), "")
	s.to_act = 0
	assert_true(JsonUtil.as_bool(offered.call()))
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": ALPHA, "card": "TR-042", "index": 0})), "")
	assert_eq(engine.stat(s, a, "pwr"), 7000)
	assert_false(a.equipment.has("TR-042"))
	assert_true(s.player(0).graveyard.has("TR-042"))


# --- Cards that answer what happened ----------------------------------------------------------------

func test_every_card_discarded_counts_whatever_it_was_for() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-050")
	_battle(s)
	_hand(s, 0, ["TR-020", "TR-020", "TA-040", "TA-040"])
	assert_eq(_play(s, 0, "TR-021", ALPHA), "")
	assert_eq(engine.stat(s, a, "pwr"), 4000, "two as a price, the card played is not one")
	assert_eq(_play(s, 0, "TR-022", ALPHA), "")
	assert_eq(_choose(s, 0, ["TA-040", "TA-040"]), "")
	assert_eq(engine.stat(s, a, "pwr"), 10000, "two more, and 4000 from the card itself")
	_hand(s, 1, ["TA-040"])
	assert_eq(_play(s, 1, "TR-020", ECHO), "")
	assert_eq(engine.stat(s, a, "pwr"), 10000, "the opponent's do not count")
	assert_true(s.triggers.is_empty())


func test_cards_taken_as_dmg_count_as_discarded() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-050")
	engine.hand_damage(s, s.player(0), PackedStringArray([s.player(0).hand[0], s.player(0).hand[1]]))
	assert_eq(s.triggers.size(), 2)
	engine.fx.fire_triggers(s)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 4000)


func test_dealt_offers_a_hit_on_another_hero_and_that_one_is_quiet() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-051")
	_near(s, ECHO, ALPHA, 0)
	var f: HeroState = _near(s, FOXTROT, ALPHA, 2)
	assert_eq(_play(s, 0, "TR-054", ALPHA), "")
	assert_eq(_choose(s, 0, ECHO), "")
	assert_eq(s.hero(ECHO).hp, 9)
	assert_eq(str(_ask(s)["kind"]), "hero")
	assert_eq(str(_ask(s)["none"]), ALPHA)
	assert_true(JsonUtil.as_array(_ask(s)["options"]).has(FOXTROT))
	assert_eq(_told(s, "TR-051"), 0, "told once it does something")
	assert_eq(_choose(s, 0, FOXTROT), "")
	assert_eq(f.hp, 9)
	assert_true(s.pending.is_empty(), "its own DMG sets nothing off")
	assert_eq(_told(s, "TR-051"), 1)
	# "May": the hero itself is the no.
	assert_eq(_play(s, 0, "TR-054", ALPHA), "")
	assert_eq(_choose(s, 0, ECHO), "")
	assert_eq(_choose(s, 0, ALPHA), "")
	assert_eq([s.hero(ALPHA).hp, f.hp, s.hero(ECHO).hp], [10, 9, 8])
	assert_eq(_told(s, "TR-051"), 1)
	# Another hero of the player dealing DMG is not the one it is for.
	_near(s, BRAVO, ECHO, 1)
	engine.hero_damage(s, s.hero(ECHO), 1, false, BRAVO)
	engine.fx.fire_triggers(s)
	assert_true(s.pending.is_empty())


func test_dealt_fires_for_each_hero_hit_one_at_a_time() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TR-051")
	_near(s, ECHO, ALPHA, 0)
	var f: HeroState = _near(s, FOXTROT, ALPHA, 2)
	f.hp = 2
	assert_eq(_play(s, 0, "TR-055", ALPHA), "")
	assert_eq(s.pending.size(), 1)
	# Through a save with one answer still to come.
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_eq(_choose(s, 0, FOXTROT), "")
	assert_true(s.hero(FOXTROT).is_ko())
	assert_eq(s.pending.size(), 1, "the second hit asks too")
	assert_false(JsonUtil.as_array(_ask(s)["options"]).has(FOXTROT), "and no longer offers whoever fell")
	assert_eq(_choose(s, 0, ALPHA), "")
	assert_true(s.pending.is_empty() and s.triggers.is_empty())


func test_dealt_lets_the_hero_step_or_stay() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-052")
	_near(s, ECHO, ALPHA, 0)
	assert_eq(_play(s, 0, "TR-054", ALPHA), "")
	assert_eq(str(_ask(s)["kind"]), "hex")
	var was: Vector2i = a.hex
	assert_eq(_choose(s, 0, Hex.to_json(was)), "")
	assert_eq(a.hex, was)
	assert_eq(_told(s, "TR-052"), 0)
	assert_eq(_play(s, 0, "TR-054", ALPHA), "")
	assert_eq(_choose(s, 0, Hex.to_json(was + Hex.DIRECTIONS[3])), "")
	assert_eq(a.hex, was + Hex.DIRECTIONS[3])
	assert_eq(_told(s, "TR-052"), 1)


func test_an_optional_answer_without_a_pick_is_a_yes_or_no() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-057")
	_near(s, ECHO, ALPHA, 0)
	_hand(s, 0, [])
	assert_eq(_play(s, 0, "TR-054", ALPHA), "")
	assert_eq(str(_ask(s)["kind"]), "option")
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(s.player(0).hand.size(), 0)
	assert_eq(_play(s, 0, "TR-054", ALPHA), "")
	assert_eq(_choose(s, 0, 0), "")
	assert_eq(s.player(0).hand.size(), 1)


func test_hurt_answers_the_opponents_hit_in_the_battle_phase_once_a_turn() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-053")
	_near(s, ECHO, ALPHA, 0)
	assert_eq(_play(s, 1, "TR-054", ECHO), "")
	assert_eq(s.hero(ALPHA).hp, 9)
	assert_true(s.pending.is_empty(), "not in the Battle Phase")
	_battle(s)
	assert_eq(_play(s, 0, "TR-056", ALPHA), "")
	assert_eq(s.hero(ALPHA).hp, 8)
	assert_true(s.pending.is_empty(), "a price it paid itself")
	engine.hero_damage(s, s.hero(ALPHA), 1, false, ECHO)
	engine.fx.fire_triggers(s)
	assert_eq(JsonUtil.as_int(_ask(s)["player"]), 1, "the opponent picks what goes")
	var cards: int = s.player(1).hand.size()
	assert_eq(_choose(s, 1, s.player(1).hand[0]), "")
	assert_eq(s.player(1).hand.size(), cards - 1)
	engine.hero_damage(s, s.hero(ALPHA), 1, false, ECHO)
	engine.fx.fire_triggers(s)
	assert_true(s.pending.is_empty(), "once a turn")


func test_what_a_battle_sets_off_waits_for_its_knockback() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-052")
	_battle(s)
	_stronger(s, ALPHA)
	_fight(s, null, true)
	assert_eq(str(_ask(s)["kind"]), "hex", "the winner may step")
	assert_true(s.pending_knockbacks.is_empty())
	assert_gt(Hex.distance(a.hex, s.hero(ECHO).hex), 1, "the loser has flown")
	assert_eq(s.phase, GameState.PHASE_BATTLE)
	assert_eq(_choose(s, 0, Hex.to_json(a.hex)), "")


func test_nothing_waits_when_no_card_watches() -> void:
	var s: GameState = _state()
	engine.hero_damage(s, s.hero(ECHO), 1, false, ALPHA)
	assert_true(s.triggers.is_empty())


# --- A KO that does not come ------------------------------------------------------------------------

func _saved(s: GameState) -> Array:
	return _events(s, "saved").map(func(e: Dictionary) -> String: return str(e.get("by", "assist")))


func test_an_equipment_keeps_its_hero_up_once_and_before_an_assist() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-060")
	s.player(0).assists.append("TR-064")
	a.hp = 2
	engine.hero_damage(s, a, 5, false, ECHO)
	assert_eq(a.hp, 1)
	assert_false(a.equipment.has("TR-060"))
	assert_true(s.player(0).graveyard.has("TR-060"))
	assert_true(s.player(0).assists.has("TR-064"), "only one of them is used")
	engine.hero_damage(s, a, 5, false, ECHO)
	assert_eq(a.hp, 1)
	assert_false(s.player(0).assists.has("TR-064"))
	assert_eq(_saved(s), ["equipment", "assist"])
	engine.hero_damage(s, a, 5, false, ECHO)
	assert_true(a.is_ko())
	# Another hero of the player does not wear it.
	var t: GameState = _state()
	t.hero(ALPHA).equipment.append("TR-060")
	_put(t, BRAVO, 5, 5)
	engine.hero_damage(t, t.hero(BRAVO), 50, false, ECHO)
	assert_true(t.hero(BRAVO).is_ko())


func test_a_last_stand_holds_at_0_hp_until_the_end_phase() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-061")
	engine.hero_damage(s, a, 50, false, ECHO)
	assert_eq([a.hp, a.is_ko()], [0, false])
	assert_eq(a.lost, 10)
	assert_eq(s.points_of(1), 0, "no KO yet")
	engine.hero_damage(s, a, 5, false, ECHO)
	assert_eq([a.hp, a.is_ko(), a.lost], [0, false, 10])
	# Healed it is hit again, and still does not fall; without the Equipment neither.
	engine.heal(s, a, 3)
	a.equipment.clear()
	engine.hero_damage(s, a, 5, false, ECHO)
	assert_eq([a.hp, a.is_ko()], [0, false])
	assert_eq(_saved(s), ["last_stand", "last_stand"])
	assert_eq(s.turn_mods.filter(func(m: Dictionary) -> bool: return str(m.get("kind", "")) == "last_stand").size(), 1)


func test_the_blast_hits_everyone_near_and_then_its_hero_falls() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment.append("TR-061")
	_near(s, BRAVO, ALPHA, 3, 5)
	_near(s, ECHO, ALPHA, 0, 2)
	_near(s, FOXTROT, ALPHA, 0, 6)
	s.hero(ECHO).hp = 4
	engine.hero_damage(s, a, 50, false, FOXTROT)
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	s.phase = GameState.PHASE_END
	assert_true(engine._next_blast(s))
	assert_eq(s.hero(BRAVO).hp, engine.max_hp(s, s.hero(BRAVO)) - 5, "a friend five hexes away too")
	assert_true(s.hero(ECHO).is_ko())
	assert_eq(s.hero(FOXTROT).hp, 10, "six is too far")
	assert_true(s.hero(ALPHA).is_ko())
	assert_eq(s.hero(ALPHA).dealt, 9, "its doing")
	assert_eq(JsonUtil.as_int(s.kos[0]["team"]), 0)
	assert_eq(JsonUtil.as_int(s.kos[1]["team"]), -1)
	if s.settings.points():
		assert_eq([s.points_of(0), s.points_of(1)], [MatchSettings.POINTS_KO, MatchSettings.POINTS_KO])
	assert_false(engine._next_blast(s))


func test_a_hero_put_on_its_last_stand_by_a_blast_goes_off_too() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-061")
	s.hero(ECHO).equipment.append("TR-061")
	_near(s, ECHO, ALPHA, 0, 5)
	_near(s, BRAVO, ALPHA, 0, 7)
	s.hero(ECHO).hp = 5
	engine.hero_damage(s, s.hero(ALPHA), 50, false, FOXTROT)
	s.phase = GameState.PHASE_END
	assert_true(engine._next_blast(s))
	assert_false(s.hero(ECHO).is_ko())
	assert_true(engine._next_blast(s))
	assert_true(s.hero(ECHO).is_ko())
	assert_eq(s.hero(BRAVO).hp, engine.max_hp(s, s.hero(BRAVO)) - 5, "out of the first one's reach, in the second's")


func test_a_last_stand_goes_off_as_the_turn_ends() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment.append("TR-061")
	_battle(s)
	engine.hero_damage(s, s.hero(ALPHA), 50, false, FOXTROT)
	var turn: int = s.turn
	_stronger(s, ALPHA)
	_fight(s)
	assert_eq(s.turn, turn + 1)
	assert_eq(_events(s, "last_stand_blast").size(), 1)
	assert_false(JsonUtil.as_array(_events(s, "last_stand_blast")[0]["hit"]).is_empty())
	assert_true(_events(s, "ko").any(func(e: Dictionary) -> bool: return str(e.get("hero", "")) == ALPHA))


func test_a_last_stand_that_leaves_the_map_is_a_ko_without_a_blast() -> void:
	for kept: bool in [false, true]:
		var s: GameState = _state()
		var a: HeroState = s.hero(ALPHA)
		a.equipment.append("TR-061")
		_battle(s)
		var hp: int = s.hero(ECHO).hp
		engine.hero_damage(s, a, 50, false, FOXTROT)
		if kept:
			a.statuses["no_ko"] = 1
		engine.ring_out(s, a, "test", 1)
		assert_eq(a.is_ko(), not kept, "one that can't be KO'd is only ringed out")
		assert_true(engine.last_stand(s, a).is_empty())
		assert_false(engine._next_blast(s))
		assert_eq(s.hero(ECHO).hp, hp)
		assert_eq(_events(s, "ring_out").size(), 1)
		if kept:
			assert_eq([a.hp, a.zone], [1, HeroState.ZONE_STRIP])
		else:
			assert_eq(JsonUtil.as_int(s.kos[0]["team"]), 1)
			assert_true(s.pending.is_empty(), "no DMG and no ring-out question on top")
			if s.settings.points():
				assert_eq(s.points_of(1), MatchSettings.POINTS_KO, "the KO alone")


func test_rebirth_holds_only_in_the_battle_it_was_played_in_and_only_when_lost() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	_battle(s)
	a.hp = 2
	assert_eq(_play(s, 0, "TR-062", ALPHA), "")
	_stronger(s, ECHO)
	_hand(s, 0, [])
	_fight(s)
	assert_eq(_saved(s), ["rebirth"])
	assert_false(_events(s, "ko").any(func(e: Dictionary) -> bool: return str(e.get("hero", "")) == ALPHA))
	assert_eq(a.hp, engine.max_hp(s, a), "full at the end of the turn")
	# Before the battle is lost it holds nothing.
	var t: GameState = _state()
	_battle(t)
	assert_eq(_play(t, 0, "TR-062", ALPHA), "")
	engine.hero_damage(t, t.hero(ALPHA), 50, false, ECHO)
	assert_true(t.hero(ALPHA).is_ko())


func test_a_hit_is_given_back_double_after_the_battle() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	_battle(s)
	a.hp = 1
	assert_eq(_play(s, 0, "TR-063", ALPHA), "")
	_stronger(s, ECHO)
	_hand(s, 0, [])
	var dmg: int = engine.stat(s, s.hero(ECHO), "dmg")
	_fight(s)
	assert_eq(a.hp, 1, "it can't be KO'd")
	assert_eq(s.hero(ECHO).hp, 10 - 2 * dmg, "the whole hit counts, not the HP it took")
	assert_eq(_events(s, "hit_back").size(), 1)


func test_two_that_give_hits_back_do_not_go_on_for_ever() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TR-063", ALPHA), "")
	assert_eq(_play(s, 1, "TR-063", ECHO), "")
	engine.hero_damage(s, s.hero(ALPHA), 2, false, ECHO)
	assert_eq(s.triggers.size(), 1)
	engine.fx.fire_triggers(s)
	assert_eq([s.hero(ALPHA).hp, s.hero(ECHO).hp], [8, 6])
	assert_true(s.triggers.is_empty())
	# Its own side's hit is not the opponent's.
	engine.hero_damage(s, s.hero(ALPHA), 1, false, BRAVO)
	assert_true(s.triggers.is_empty())


# --- What stays on a hero ----------------------------------------------------------------------------

func test_a_sleeping_hero_draws_every_end_phase_until_it_wakes() -> void:
	var s: GameState = _state()
	assert_eq(_play(s, 0, "TR-070", ALPHA), "")
	assert_eq(_play(s, 0, "TR-070", ALPHA), "")
	assert_eq(s.lasting.size(), 1, "the same card twice counts once")
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	var had: int = s.player(0).hand.size()
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(s.player(0).hand.size(), had + 1, "this End phase too")
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(s.player(0).hand.size(), had + 2)
	# Activated, it wakes.
	s.phase = GameState.PHASE_START
	s.active = {}
	s.to_act = 0
	assert_eq(engine._apply_start(s, Move.make(Move.SELECT, 0, {"hero": ALPHA, "roll": false})), "")
	assert_true(s.lasting.is_empty())
	assert_eq(_events(s, "awake").size(), 1)


func test_a_battle_and_the_start_zone_wake_it() -> void:
	var s: GameState = _state()
	_put(s, BRAVO, 3, 12)
	s.hero(BRAVO).hp = 5
	assert_eq(_play(s, 0, "TR-071", ALPHA), "")
	assert_eq(_play(s, 0, "TR-070", ALPHA), "")
	assert_eq(s.lasting.size(), 2)
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(s.hero(BRAVO).hp, 7)
	# In the start zone only the one that says so ends.
	s.hero(BRAVO).zone = HeroState.ZONE_STRIP
	s.hero(ALPHA).zone = HeroState.ZONE_STRIP
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(s.hero(BRAVO).hp, 9)
	assert_eq(s.lasting.size(), 1)
	_put(s, BRAVO, 8, 3)
	engine._find_battles(s)
	assert_true(s.lasting.is_empty(), "in a battle with Echo")


func test_a_ko_ends_what_was_on_the_hero() -> void:
	var s: GameState = _state()
	assert_eq(_play(s, 0, "TR-070", ALPHA), "")
	engine.hero_damage(s, s.hero(ALPHA), 50, false, ECHO)
	assert_true(s.hero(ALPHA).is_ko())
	assert_true(s.lasting.is_empty())


func test_who_hurts_the_marked_hero_is_weaker_until_the_next_turn_ends() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TR-072", ALPHA), "")
	var pwr: int = engine.stat(s, s.hero(ECHO), "pwr")
	var dmg: int = engine.stat(s, s.hero(ECHO), "dmg")
	engine.hero_damage(s, s.hero(ALPHA), 1, false, ECHO)
	engine.hero_damage(s, s.hero(ALPHA), 1, false, ECHO)
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), maxi(pwr - 2000, 0), "once for the card")
	assert_eq(engine.stat(s, s.hero(ECHO), "dmg"), maxi(dmg - 2, 0))
	assert_eq(s.lasting.size(), 1, "Foxtrot dealt nothing")
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	s.turn += 1
	engine._draw_phase(s)
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), maxi(pwr - 2000, 0), "the next turn")
	s.turn += 1
	engine._draw_phase(s)
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), pwr)


func test_a_mark_is_a_bad_effect_and_marks_even_as_the_hero_falls() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TR-072", ALPHA), "")
	engine.hero_damage(s, s.hero(ALPHA), 50, false, ECHO)
	assert_true(s.hero(ALPHA).is_ko())
	assert_eq(s.lasting.size(), 1)
	assert_true(engine.cleanse(s, s.hero(ECHO)).has("mark"))
	assert_true(s.lasting.is_empty())


func test_a_named_hero_is_met_in_a_battle() -> void:
	for met: bool in [true, false]:
		var s: GameState = _state(GameState.PHASE_PREROLL)
		assert_eq(s.hero(FOXTROT).zone, HeroState.ZONE_STRIP)
		assert_eq(_play(s, 0, "TR-073", ALPHA), "")
		assert_true(JsonUtil.as_array(_ask(s)["options"]).has(FOXTROT), "one in its start zone too")
		assert_eq(_choose(s, 0, ECHO if met else FOXTROT), "")
		var pwr: int = engine.stat(s, s.hero(ALPHA), "pwr")
		_near(s, ECHO, ALPHA, 0)
		engine._find_battles(s)
		s.battle_index = -1
		engine._set_phase(s, GameState.PHASE_BATTLE)
		engine._next_battle(s)
		assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), pwr + (6000 if met else 0))


func test_a_hero_hands_over_all_it_has_and_falls() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TR-075", "TR-060"])
	_battle(s)
	assert_eq(_play(s, 0, "TR-074", ALPHA), "Bravo is not on the map")
	_put(s, BRAVO, 3, 12)
	var b: HeroState = s.hero(BRAVO)
	var pwr: int = engine.stat(s, b, "pwr")
	assert_eq(_play(s, 0, "TR-074", ALPHA), "")
	assert_true(s.pending.is_empty())
	assert_true(a.equipment.is_empty())
	assert_eq(Array(b.equipment), ["TR-075", "TR-060"])
	assert_eq(engine.stat(s, b, "pwr"), pwr + 1000, "a card only Alpha may wear works on it")
	engine._drop_unfit_equipment(s, b)
	assert_eq(b.equipment.size(), 2)
	assert_true(engine.hero_has_tag(s, b, "Royal"))
	var hp: int = b.hp
	engine.hero_damage(s, b, 5, false, ECHO)
	assert_eq(b.hp, hp)
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	engine._set_phase(s, GameState.PHASE_END)
	assert_true(s.hero(ALPHA).is_ko())
	engine._draw_phase(s)
	assert_true(engine.hero_has_tag(s, s.hero(BRAVO), "Royal"), "until it is KO'd")
	engine.knock_out(s, s.hero(BRAVO))
	assert_false(engine.hero_has_tag(s, s.hero(BRAVO), "Royal"))


func test_with_too_much_handed_over_the_player_says_what_stays() -> void:
	var s: GameState = _state()
	_put(s, BRAVO, 3, 12)
	var b: HeroState = s.hero(BRAVO)
	s.hero(ALPHA).equipment = PackedStringArray(["TR-075", "TR-060"])
	b.equipment = PackedStringArray(["TR-061", "TR-060", "TR-050"])
	_battle(s)
	assert_eq(_play(s, 0, "TR-074", ALPHA), "")
	assert_true(s.player(0).graveyard.has("TR-060"), "the one it had already")
	assert_eq(str(_ask(s)["kind"]), "cards")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]).size(), 4)
	assert_ne(_choose(s, 0, ["TR-075"]), "")
	assert_eq(_choose(s, 0, ["TR-075", "TR-061", "TR-060"]), "")
	assert_eq(Array(b.equipment), ["TR-061", "TR-060", "TR-075"])
	assert_true(s.pending.is_empty())
	assert_true(b.has_status("no_dmg"), "the rest of the card goes on")
	assert_true(s.hero(ALPHA).has_status("doomed"))


func test_cores_go_along_and_one_too_many_is_let_go() -> void:
	var s: GameState = _state()
	s.settings.core_rules = MatchSettings.CORES_SPENT
	_put(s, BRAVO, 3, 12)
	for i: int in 3:
		var c := CoreState.new()
		c.id = "field:%d" % (i + 90)
		c.kind = "Power"
		c.face_up = true
		c.place = CoreState.ON_HERO
		c.holder = BRAVO if i == 0 else ALPHA
		s.cores.append(c)
		s.hero(c.holder).cores.append(c.id)
	_battle(s)
	assert_eq(_play(s, 0, "TR-074", ALPHA), "")
	var b: HeroState = s.hero(BRAVO)
	assert_eq(str(_ask(s)["kind"]), "core")
	assert_eq(_choose(s, 0, "field:91"), "")
	assert_eq(b.cores.size(), s.settings.core_cap())
	assert_false(b.cores.has("field:91"))
	assert_ne(s.core("field:91").holder, BRAVO)
	for cid: String in b.cores:
		assert_eq(s.core(cid).holder, BRAVO)
	assert_true(b.has_status("no_dmg"))


func test_an_undone_card_loses_what_still_waits() -> void:
	for cid: String in ["TR-062", "TR-063", "TR-072"]:
		var s: GameState = _state()
		_battle(s)
		assert_eq(_play(s, 0, cid, ALPHA), "")
		assert_eq(s.turn_mods.size(), 1, cid)
		var played: Array = JsonUtil.as_array(s.battles[s.battle_index]["played"])
		engine.undo_card(s, JsonUtil.as_dict(played[0]))
		assert_eq(s.turn_mods.size(), 0, cid)


func test_the_clock_and_the_bot_answer_the_new_questions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for card: String in ["TR-020", "TR-022"]:
		var s: GameState = _state()
		_battle(s)
		_hand(s, 0, ["TA-040", "TA-041", "TA-049"])
		assert_eq(_play(s, 0, card, ALPHA), "")
		var least: int = _ask(s)["min"]
		var late: Move = MatchClock.timeout_move(engine, s, 0, rng)
		assert_not_null(late)
		var bot_state: GameState = GameState.from_dict(s.to_dict())
		assert_eq(engine.apply(s, late), "")
		assert_eq(s.player(0).hand.size(), 3 - least, "no more cards than it takes")
		for level: Bot.Level in [Bot.Level.EASY, Bot.Level.HARD]:
			var copy: GameState = GameState.from_dict(bot_state.to_dict())
			assert_eq(engine.apply(copy, Bot.new(1, level).next_move(engine, copy, 0, {} as Dictionary[String, Vector2], PhysicsTuning.new())), "")


func test_a_state_without_the_counts_reads_as_before() -> void:
	var s: GameState = _state()
	var d: Dictionary = s.to_dict()
	assert_false(JsonUtil.as_dict(JsonUtil.as_dict(d["heroes"])[ALPHA]).has("lost"), "written only once there is something")
	d.erase("wins")
	assert_eq(GameState.from_dict(d).wins.size(), 0)


# --- On the map ----------------------------------------------------------------------------------------

func test_within_reaches_past_the_heros_range() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0, 6)
	assert_ne(_play(s, 0, "TR-080", ALPHA), "", "six spaces away")
	_near(s, ECHO, ALPHA, 0, 5)
	_near(s, FOXTROT, ALPHA, 3, 1)
	assert_eq(_play(s, 0, "TR-080", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]).size(), 2)
	assert_eq(_choose(s, 0, ECHO), "")
	assert_eq(s.hero(ECHO).hp, 9)


func test_teleport_beside_comes_out_of_the_start_zone() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	var b: HeroState = _put(s, BRAVO, 5, 5)
	assert_ne(_play(s, 0, "TR-081", ALPHA), "", "it is on the map")
	a.zone = HeroState.ZONE_STRIP
	b.zone = HeroState.ZONE_STRIP
	assert_ne(_play(s, 0, "TR-081", ALPHA), "", "nobody to stand beside")
	b.zone = HeroState.ZONE_MAP
	_near(s, ECHO, BRAVO, 0)
	assert_eq(_play(s, 0, "TR-081", ALPHA), "")
	var free: Array = JsonUtil.as_array(_ask(s)["options"])
	assert_eq(free.size(), 5, "the hero next to it takes one")
	assert_eq(_choose(s, 0, free[0]), "")
	assert_true(a.is_on_map())
	assert_eq(Hex.distance(a.hex, b.hex), 1)
	assert_true(engine.no_roll(s, a))
	assert_eq(str(_events(s, "moved").back()["from"]), HeroState.ZONE_STRIP)


func test_going_home_is_no_ring_out() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TR-061"])
	a.hp = 5
	var st: StageState = _stage(s, "TS-003", a.hex)
	st.progress[0] = 6
	assert_eq(_play(s, 0, "TR-082", ALPHA), "")
	assert_eq(a.zone, HeroState.ZONE_STRIP)
	assert_eq(a.hp, 5)
	assert_eq(Array(a.equipment), ["TR-061"])
	assert_eq(st.progress_of(0), 6, "leaving by its own card costs no Energy")
	assert_eq(_events(s, "ring_out").size(), 0)
	assert_eq(_events(s, "went_home").size(), 1)
	assert_eq(s.pending.size(), 0)


func _fence(s: GameState, cards: int = 3) -> Dictionary:
	_battle(s)
	_hand(s, 0, ["TA-040", "TA-041", "TA-049"])
	assert_eq(_play(s, 0, "TR-083", ALPHA), "")
	assert_eq(_choose(s, 0, ["TA-040", "TA-041", "TA-049"].slice(0, cards)), "")
	return _ask(s)


func test_a_wall_line_is_laid_at_once_and_in_one_piece() -> void:
	var s: GameState = _state()
	var d: Dictionary = _fence(s)
	assert_eq(str(d["kind"]), "hexes")
	assert_eq(JsonUtil.as_int(d["max"]), 3)
	var options: Array = JsonUtil.as_array(d["options"])
	var a: Vector2i = s.hero(ALPHA).hex
	for o: Variant in options:
		assert_lte(Hex.distance(a, JsonUtil.as_hex(o)), 3)
	var one: Array = Hex.to_json(a + Hex.DIRECTIONS[2])
	var two: Array = Hex.to_json(a + Hex.DIRECTIONS[2] * 2)
	var three: Array = Hex.to_json(a + Hex.DIRECTIONS[2] * 3)
	assert_string_contains(_choose(s, 0, [one, three]), "connected")
	assert_ne(_choose(s, 0, []), "", "at least one")
	assert_ne(_choose(s, 0, [one, one]), "")
	assert_ne(_choose(s, 0, [one, Hex.to_json(s.hero(ECHO).hex)]), "", "a hero stands there")
	assert_eq(s.walls.size(), 0)
	# In any order, as long as the whole is one piece.
	assert_eq(_choose(s, 0, [one, three, two]), "")
	assert_eq(s.walls.size(), 1, "one wall: a ball that hits two of its hexes hit one wall")
	assert_eq(s.walls[0].hexes.size(), 3)
	assert_eq(s.walls[0].until_turn, s.turn + 1)
	assert_eq(WallState.from_dict(s.walls[0].to_dict()).kind, "line", "the table draws it as flames, after a load too")
	engine._expire_walls(s)
	assert_eq(s.walls.size(), 1, "it stands through the next turn")
	s.turn += 1
	engine._expire_walls(s)
	assert_eq(s.walls.size(), 0)


func test_a_wall_line_may_be_shorter_and_none_without_a_discard() -> void:
	var s: GameState = _state()
	var d: Dictionary = _fence(s)
	assert_eq(_choose(s, 0, [JsonUtil.as_array(d["options"])[0]]), "")
	assert_eq(s.walls[0].hexes.size(), 1)
	var t: GameState = _state()
	assert_true(_fence(t, 0).is_empty())
	assert_eq(t.walls.size(), 0)


func test_the_other_player_does_not_see_the_walls_being_laid() -> void:
	var s: GameState = _state()
	_fence(s)
	var theirs: Dictionary = NetProtocol.redact(s.to_dict(), 1, catalog)
	var seen: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(theirs["pending"])[0])
	assert_eq(JsonUtil.as_array(seen["options"]).size(), 0)
	var mine: Dictionary = NetProtocol.redact(s.to_dict(), 0, catalog)
	assert_gt(JsonUtil.as_array(JsonUtil.as_dict(JsonUtil.as_array(mine["pending"])[0])["options"]).size(), 0)


func test_the_clock_and_the_bot_lay_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var s: GameState = _state()
	_fence(s)
	for level: Bot.Level in [Bot.Level.EASY, Bot.Level.HARD]:
		var copy: GameState = GameState.from_dict(s.to_dict())
		assert_eq(engine.apply(copy, Bot.new(1, level).next_move(engine, copy, 0, {} as Dictionary[String, Vector2], PhysicsTuning.new())), "")
		assert_eq(copy.walls.size(), 1)
	assert_eq(engine.apply(s, MatchClock.timeout_move(engine, s, 0, rng)), "")
	assert_eq(s.walls[0].hexes.size(), 1, "out of time: one wall")


func test_drain_all_takes_the_opponents_energy_everywhere() -> void:
	var s: GameState = _state()
	assert_ne(_play(s, 0, "TR-084", ALPHA), "", "nothing to take")
	var one: StageState = _stage(s, "TS-003", Hex.offset_to_axial(3, 3))
	one.progress = {0: 4, 1: 5}
	one.glass_energy = {0: 1, 1: 2}
	var two: StageState = _stage(s, "TS-006", Hex.offset_to_axial(12, 12))
	two.progress = {1: 3}
	var won: StageState = _stage(s, "TS-001", Hex.offset_to_axial(12, 3))
	won.progress = {1: 9}
	won.claimed_by = 1
	assert_eq(_play(s, 0, "TR-084", ALPHA), "")
	assert_eq([one.progress_of(0), one.progress_of(1), one.glass_energy_of(0), one.glass_energy_of(1)], [4, 0, 1, 0])
	assert_eq(two.progress_of(1), 0)
	assert_eq(won.progress_of(1), 9, "a claimed stage keeps what it has")
	assert_eq(_events(s, "stage_drained").map(func(e: Dictionary) -> int: return JsonUtil.as_int(e["amount"])), [7, 3])


func test_an_evolution_comes_out_of_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var a: HeroState = s.hero(ALPHA)
	a.hp = 6
	s.player(0).graveyard = PackedStringArray(["TA-013", "TA-012", "TB-012", "TA-061"])
	var had: int = s.player(0).energy
	assert_eq(_play(s, 0, "TR-085", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["TA-061", "TA-012"], "level 2 does not go on yet, and Echo's is not Alpha's")
	assert_eq(_choose(s, 0, "TA-012"), "")
	assert_eq(Array(a.evolutions), ["TA-012"])
	assert_eq(a.hp, 8, "its damage stays")
	assert_false(s.player(0).graveyard.has("TA-012"))
	assert_eq(s.player(0).energy, had - 1, "only the card was paid")
	# Now level 2 is the only one (the temporary form is out of the way): no question.
	s.player(0).graveyard.remove_at(s.player(0).graveyard.find("TA-061"))
	assert_eq(_play(s, 0, "TR-085", ALPHA), "")
	assert_eq(s.pending.size(), 0)
	assert_eq(Array(a.evolutions), ["TA-012", "TA-013"])


func test_a_coat_against_the_opponent_only() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TR-086"])
	engine.hero_damage(s, a, 3, false, ECHO)
	assert_eq(a.hp, 8)
	engine.hero_damage(s, a, 1, false, ECHO)
	assert_eq(a.hp, 7, "never under 1")
	engine.hero_damage(s, a, 3, false, BRAVO)
	assert_eq(a.hp, 4, "its own side's doing lands in full")
	engine.hero_damage(s, a, 2)
	assert_eq(a.hp, 2, "and so does nobody's")


# --- Stages and combos ---------------------------------------------------------------------------------

func test_a_ko_on_the_stage_draws_for_each_player() -> void:
	var s: GameState = _state()
	_stage(s, "TRS-1", s.hero(ALPHA).hex)
	var had: Array = [s.player(0).hand.size(), s.player(1).hand.size()]
	engine.ko_hero(s, s.hero(ECHO))
	assert_eq([s.player(0).hand.size(), s.player(1).hand.size()], had, "that one was not on it")
	engine.ko_hero(s, s.hero(ALPHA))
	assert_eq([s.player(0).hand.size(), s.player(1).hand.size()], [had[0] + 3, had[1] + 3])


func test_a_stage_that_wants_two_heroes_for_energy() -> void:
	var s: GameState = _state()
	var st: StageState = _stage(s, "TRS-2", s.hero(ALPHA).hex)
	assert_eq(engine.energy_stages(s, 0).size(), 0)
	_near(s, BRAVO, ALPHA, 1)
	assert_eq(engine.energy_stages(s, 0), [st])
	s.hero(BRAVO).zone = HeroState.ZONE_STRIP
	st.revealed = false
	assert_eq(engine.energy_stages(s, 0), [st], "face down it says nothing")


func test_the_player_with_more_cards_gets_the_power() -> void:
	var s: GameState = _state()
	_stage(s, "TRS-3", s.hero(ALPHA).hex)
	_hand(s, 0, ["TA-040"])
	_hand(s, 1, ["TA-040", "TA-041"])
	_battle(s)
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 5000)
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000)
	var t: GameState = _state()
	_stage(t, "TRS-3", t.hero(ALPHA).hex)
	_hand(t, 0, ["TA-040"])
	_hand(t, 1, ["TA-041"])
	_battle(t)
	assert_eq(engine.stat(t, t.hero(ECHO), "pwr"), 2000, "as many each: nobody")


func test_who_claims_the_stage_searches_the_deck() -> void:
	var s: GameState = _state()
	var st: StageState = _stage(s, "TRS-4", s.hero(ALPHA).hex)
	s.player(0).deck = PackedStringArray(["TX-010", "TA-041", "TX-010", "TA-040"])
	s.player(0).hand = PackedStringArray()
	st.progress[0] = s.settings.stage_goal
	engine._claim_by_energy(s)
	var d: Dictionary = _ask(s)
	assert_eq(JsonUtil.as_int(d["player"]), 0)
	assert_eq(JsonUtil.as_array(d["cards"]), ["TA-040", "TA-041", "TX-010"], "each once, and not in the deck's order")
	var theirs: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 1, catalog)["pending"])[0])
	assert_eq([JsonUtil.as_array(theirs["cards"]).size(), JsonUtil.as_array(theirs["options"]).size()], [0, 0])
	assert_eq(_choose(s, 0, 2), "")
	assert_true(s.player(0).hand.has("TA-041"))
	var shown: Dictionary = _events(s, "card_shown").back()
	assert_eq(str(shown["card"]), "TA-041")
	assert_eq(_events(s, "searched").size(), 1)


func test_a_search_wants_the_tag_and_the_type() -> void:
	var s: GameState = _state()
	_battle(s)
	s.player(0).deck = PackedStringArray(["TA-012", "TR-043", "TR-096", "TA-013"])
	assert_eq(_play(s, 0, "TR-092", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["cards"]), ["TA-012", "TR-096"], "level 2 has no such tag, the Action is no Evolution")
	assert_eq(_choose(s, 0, 0), "", "it may take none")
	assert_eq(s.player(0).deck.size(), 4)


func test_the_winner_knocks_one_out() -> void:
	var s: GameState = _state()
	_battle(s)
	_stronger(s, ALPHA)
	assert_eq(_play(s, 0, "TR-090", ALPHA), "")
	_fight(s)
	assert_eq(_events(s, "ko").size(), 1)
	assert_true(_events(s, "ko").any(func(e: Dictionary) -> bool: return str(e["hero"]) == ECHO))
	# The opponent who wins picks one of the card's player's heroes.
	var t: GameState = _state()
	_battle(t, PackedStringArray([BRAVO]))
	_stronger(t, ECHO, 20000)
	assert_eq(_play(t, 0, "TR-090", ALPHA), "")
	_fight(t, BRAVO, true)
	assert_eq(JsonUtil.as_int(_ask(t)["player"]), 1)
	assert_eq(_choose(t, 1, BRAVO), "")
	assert_true(_events(t, "ko").any(func(e: Dictionary) -> bool: return str(e["hero"]) == BRAVO))


func test_three_of_ones_heroes_in_the_battle() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TR-091", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 3)
	var t: GameState = _state()
	_battle(t, PackedStringArray([BRAVO, CHARLIE]))
	assert_eq(_play(t, 0, "TR-091", ALPHA), "")
	assert_eq(engine.stat(t, t.hero(ALPHA), "dmg"), 6)


func test_a_table_combo_that_lasts_with_one_assist_brings_cards_back() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	s.player(0).assists.append("TR-093")
	a.equipment = PackedStringArray(["TR-094"])
	a.evolutions = PackedStringArray(["TA-012"])
	assert_eq(engine.apply(s, Move.make(Move.TABLE_COMBO, 0, {"combo": "TRC-1"})), "")
	assert_eq(s.player(0).table_combos.size(), 1)
	s.player(0).hand = PackedStringArray()
	s.player(0).graveyard = PackedStringArray()
	engine.ko_hero(s, a)
	assert_eq(Array(s.player(0).hand), ["TR-094", "TA-012"])
	assert_eq(s.player(0).graveyard.size(), 0)
	assert_eq(_events(s, "back_to_hand").size(), 2)
	engine._prune_table_combos(s)
	assert_eq(s.player(0).table_combos.size(), 1, "paid once: its hero and the Equipment are gone, the Assist is not")
	# A card discarded from the hand was not in play.
	engine._hand_to_grave(s, s.player(0), "TR-094")
	assert_true(s.player(0).graveyard.has("TR-094"))
	engine.discard_assist(s, 0, "TR-093", "sacrificed")
	engine._prune_table_combos(s)
	assert_eq(s.player(0).table_combos.size(), 0)


func test_a_table_combo_of_assists_makes_one_heros_battle_cards_cheaper() -> void:
	var s: GameState = _state()
	s.player(0).assists = PackedStringArray(["TR-093", "TR-001"])
	assert_eq(engine.apply(s, Move.make(Move.TABLE_COMBO, 0, {"combo": "TRC-2"})), "")
	var dear: CardDef = catalog.get_card("TR-044")
	assert_eq(engine.card_cost(s, s.player(0), dear, s.hero(ALPHA)), 4, "not in this phase")
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(engine.card_cost(s, s.player(0), dear, s.hero(ALPHA)), 3)
	assert_eq(engine.card_cost(s, s.player(0), dear, s.hero(BRAVO)), 4)
	s.hero(ALPHA).zone = HeroState.ZONE_STRIP
	engine._prune_table_combos(s)
	assert_eq(s.player(0).table_combos.size(), 1, "it lasts while the Assists do")


# --- the windows that ask ---

func test_the_table_lights_only_hexes_that_touch_the_walls_laid() -> void:
	var s: GameState = _state()
	var d: Dictionary = _fence(s)
	var hud: MatchHud = autofree(MatchHud.new())
	hud.state = s
	hud.local_slots = PackedInt32Array([1])
	assert_true(hud.hexes_asked().is_empty(), "the other player is not asked")
	hud.local_slots = PackedInt32Array([0])
	assert_eq(hud.hexes_open().size(), JsonUtil.as_array(d["options"]).size())
	var first: Vector2i = s.hero(ALPHA).hex + Hex.DIRECTIONS[2]
	hud.laid = [first]
	for a: Vector2i in hud.hexes_open():
		assert_eq(Hex.distance(a, first), 1)
	hud.laid = [first, first + Hex.DIRECTIONS[2], first + Hex.DIRECTIONS[2] * 2]
	assert_eq(hud.hexes_open().size(), 0, "all of them stand")


func test_a_window_knows_what_each_card_gives() -> void:
	var s: GameState = _state()
	var each: Dictionary = FxRuntime.gain_per_count({"resume": {"fx": "BATTLE: DISCARD_ANY; BUFF SELF PWR 2000 PER COUNT", "action": 0}})
	assert_eq(each, {"stat": "pwr", "amount": 2000, "target": "SELF"})
	var four: Dictionary = FxRuntime.gain_per_count({"resume": {"fx": "POSTROLL: PAY_UPTO 4; BUFF SELF RNG 1 TURN IF_COUNT 4", "action": 0}})
	assert_eq(four, {}, "not one for each")
	var hud: MatchHud = autofree(MatchHud.new())
	hud.state = s
	hud.local_slots = PackedInt32Array([0])
	_fence(s)
	assert_true(hud.hand_pick().is_empty(), "the walls come after the cards")


func test_an_equipment_that_goes_when_its_hero_evolves() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	a.equipment = PackedStringArray(["TR-095"])
	assert_eq(_play(s, 0, "TA-012", ALPHA), "")
	assert_eq(a.equipment.size(), 0)
	assert_true(s.player(0).graveyard.has("TR-095"))
