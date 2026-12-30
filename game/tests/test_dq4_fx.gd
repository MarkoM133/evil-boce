extends "res://tests/fx_bench.gd"
## The fx words that came with DQ4 (2026-12-29), each on a small made-up card with an fx line of its own, played
## through the real moves.

## Test cards on top of the fixtures.
const CARDS: Array = [
	# Conditions.
	{"id": "TV-001", "name": "One Of Them", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF OPP_COUNT 1 ONLY: BUFF SELF DMG 2"},
	{"id": "TV-002", "name": "Against All", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF OPP_COUNT 2 AND ALONE: BUFF SELF PWR 9000"},
	{"id": "TV-003", "name": "Cold Stare", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF OPP_IN_RANGE 1 ONLY: DAMAGE ALL_ENEMY_IN_RANGE 1"},
	{"id": "TV-004", "name": "Finisher", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN_FIRST AND OPP_HALF: BUFF EQUIPPED DMG 2 VS_HALF"},
	{"id": "TV-005", "name": "Payback", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE OPP_CLAIMED_LAST_TURN; COST_DISCARD 2; DAMAGE ALL_ON_OPP_CLAIM 3"},
	{"id": "TV-006", "name": "Twin Keys", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: REQUIRE GRAVE_CARD {Twin Keys} 2; DRAW ME 1"},
	{"id": "TV-007", "name": "War Drum", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN AND ALLIES {Alpha}: DRAW ME 1\nBATTLE IF WIN AND ALLIES {Alpha} AND GRAVE {Sword} 2: DRAW ME 1"},
	{"id": "TV-008", "name": "Blade", "type": "Action", "color": "Red", "cost": 1, "traits": ["General", "Sword"], "bonus": {"pwr": 1000}},
	{"id": "TV-009", "name": "Blue Blade", "type": "Action", "color": "Blue", "cost": 1, "traits": ["General", "Sword"], "bonus": {"pwr": 1000}},
	# Before the hits.
	{"id": "TV-010", "name": "Soft Landing", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF LOSE_FIRST: DAMAGE_MOD SELF -3 BATTLE"},
	{"id": "TV-011", "name": "Blunted", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF LOSE_FIRST: DMG_CAP ALL_ENEMY_IN_BATTLE 2"},
	{"id": "TV-012", "name": "All In", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN_FIRST: BUFF ALL_FRIENDLY_IN_BATTLE DMG 1 PER OPP_DMG PICK\nBATTLE IF LOSE_FIRST: BUFF ALL_ENEMY_IN_BATTLE DMG 1 PER OPP_DMG PICK"},
	{"id": "TV-013", "name": "Turned Around", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN_FIRST: BUFF SELF DMG 1 PER OPP_DMG"},
	# Counters.
	{"id": "TV-020", "name": "Core Hunter", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: BUFF SELF PWR 3000 PER OPP_CORES"},
	{"id": "TV-021", "name": "Old Friends", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PASSIVE: BUFF EQUIPPED PWR 1000 PER ALL_GRAVES ASSIST 2"},
	{"id": "TV-022", "name": "Friend", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"]},
	{"id": "TV-023", "name": "Late Bloom", "type": "Action", "color": "Red", "cost": 9, "traits": ["General"], "fx": "PREROLL: OWN_COST -1 PER GRAVE {Sword} 2; DRAW ME 1"},
	{"id": "TV-024", "name": "Second Strike", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PLAYED IF TAG ANY ACTION NTH 2 PHASE BATTLE FOR_SELF: BUFF CARD_HERO PWR 3000"},
	{"id": "TV-025", "name": "Two Schools", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: FREE_PLAY 3 {Sword} {Mage}"},
	# What it gives.
	{"id": "TV-030", "name": "Camp", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL: STATUS SELF_AND_FRIENDLY_IN_RANGE NO_ROLL TURN; STATUS SELF_AND_FRIENDLY_IN_RANGE NO_CARDS TURN; HEAL_LATER SELF_AND_FRIENDLY_IN_RANGE 2 DRAW 1"},
	{"id": "TV-031", "name": "Healer's Rod", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: HEAL_MOD SELF 1 {Mage}"},
	{"id": "TV-032", "name": "Mend", "type": "Action", "color": "Red", "cost": 1, "traits": ["General", "Mage"], "fx": "PREROLL: HEAL SELF 2"},
	{"id": "TV-033", "name": "Bandage", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: HEAL SELF 2"},
	{"id": "TV-034", "name": "Unbroken", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: STATUS SELF NO_DMG PHASE"},
	{"id": "TV-035", "name": "Steady Step", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: STATUS EQUIPPED NO_MINES"},
	{"id": "TV-036", "name": "Hold The Weak", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN: STATUS ALL_ENEMY_IN_BATTLE STUN 2 HALF"},
	# Cards and hands.
	{"id": "TV-040", "name": "Lucky Find", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: SEARCH ME ANY FREE"},
	{"id": "TV-041", "name": "Dear One", "type": "Action", "color": "Red", "cost": 6, "traits": ["General"], "fx": "PREROLL: HEAL SELF 1"},
	{"id": "TV-042", "name": "Pouch", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL ONCE OPTIONAL: PAY 2; RETRIEVE {Mend} {Bandage}"},
	{"id": "TV-043", "name": "Old Armour", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: GRAVE_EQUIP"},
	{"id": "TV-044", "name": "Open Book", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: SHOW_HAND OPP"},
	{"id": "TV-045", "name": "Name One", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: SHOW_HAND ENEMY"},
	{"id": "TV-046", "name": "Pass It On", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: NEXT_CARD ANY PWR 5000 OTHER"},
	{"id": "TV-047", "name": "Your Turn", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: COST ME FREE NEXT OTHER COSTS_UPTO 4"},
	{"id": "TV-048", "name": "Heavy Air", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: TAX ENEMY 4"},
	{"id": "TV-049", "name": "Blue Four", "type": "Action", "color": "Blue", "cost": 4, "traits": ["General"], "bonus": {"pwr": 1000}},
	{"id": "TV-050", "name": "Blue Five", "type": "Action", "color": "Blue", "cost": 5, "traits": ["General"], "bonus": {"pwr": 1000}},
	# What was played, and what is in play.
	{"id": "TV-051", "name": "Snuffed Out", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE OPTIONAL IF ALLIES {Alpha}: SACRIFICE; NEGATE_LAST PICK"},
	{"id": "TV-052", "name": "Not Over", "type": "Action", "color": "Red", "cost": 0, "traits": ["General"], "fx": "BATTLE: DISCARD ME 1; UNDONE_BONUS 2"},
	{"id": "TV-053", "name": "Kind Heart", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: TARGET_BUFF PWR 2000"},
	{"id": "TV-054", "name": "Helping Hand", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: HEAL FRIENDLY 1; BUFF LAST PWR 1000 TURN"},
	{"id": "TV-055", "name": "Pickpocket", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF WIN: STEAL_CORE ENEMY MAY"},
	{"id": "TV-107", "name": "Good Catch", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: CATCH_CORE"},
	{"id": "TV-056", "name": "Sweep", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: CLEAR_ASSISTS"},
	{"id": "TV-057", "name": "Hunt", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: KO_SEARCH EVOLUTION OF {Alpha}"},
	{"id": "TV-058", "name": "Old Smith", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE IF WIN_FIRST: MELT {Ore}; BUFF SELF DMG 2 PER COUNT; TUCK 5"},
	{"id": "TV-059", "name": "Master's Work", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General", "Ore"], "fx": "PASSIVE: MELTED {Old Smith} DMG 2"},
	{"id": "TV-060", "name": "Plain Ore", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General", "Ore"]},
	# A hero that would be KO'd.
	{"id": "TV-070", "name": "Catch", "type": "Action", "color": "Red", "cost": 2, "traits": ["General"], "fx": "WOULD_KO RANGE: SAVE FRIENDLY 5"},
	{"id": "TV-071", "name": "Own Blood", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "WOULD_KO RANGE: COST_DAMAGE 3; SAVE FRIENDLY 1"},
	{"id": "TV-072", "name": "Alpha, Shell", "type": "Evolution", "color": "Red", "cost": 1, "hero": "Alpha", "evo": 1, "traits": ["Haki"],
		"stats": {"hp": 12, "dmg": 3, "pwr": 3000, "rng": 3, "kb": 2}, "fx": "PASSIVE: SAVE_KO SELF"},
	{"id": "TV-073", "name": "Alpha, Cards", "type": "Evolution", "color": "Red", "cost": 1, "hero": "Alpha", "evo": 1, "traits": ["Haki"],
		"stats": {"hp": 12, "dmg": 3, "pwr": 3000, "rng": 3, "kb": 2}, "fx": "PASSIVE: HAND_FIRST SELF"},
	{"id": "TV-074", "name": "Way Out", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "BATTLE: STATUS SELF FLEE TURN; STATUS SELF NO_POINT TURN"},
	# On the map.
	{"id": "TV-080", "name": "Open Up", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL: UNLOCK_STAGE"},
	{"id": "TV-081", "name": "Mudslide", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: TERRAIN Mud PICK"},
	{"id": "TV-082", "name": "Come Along", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: MOVE_PAIR ENEMY 3"},
	{"id": "TV-083", "name": "Threads", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "PREROLL RANGE: BUFF SELF RNG 2; STATUS ENEMY NO_ROLL TURN; STATUS LAST HELD TURN"},
	{"id": "TV-084", "name": "Arena", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF FACE_OFF: WALL_STAGE"},
	{"id": "TV-085", "name": "Swat", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"], "fx": "RINGED_OUT: DAMAGE LAST 1"},
	{"id": "TV-086", "name": "Thorns", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "HURT IF FOR {Alpha} AND BY_OPP AND HIT_WITHIN 2: DAMAGE HITTER 1"},
	{"id": "TV-087", "name": "Snipe", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "POSTROLL ONCE OPTIONAL: COST_DISCARD 1; DAMAGE ENEMY 1 REACHED_BY {Bravo} MORE 1 GRAVE {Sword} 2"},
	{"id": "TV-088", "name": "Shove", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: KNOCKBACK ENEMY 2"},
	{"id": "TV-089", "name": "Gate", "type": "Stage", "color": "None", "cost": 0, "traits": ["General"], "fx": "PASSIVE: ENERGY_NEEDS 2"},
	# Hidden on the map.
	{"id": "TV-090", "name": "Hat", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL ONCE OPTIONAL RANGE: PAY 2; BLADE 2 2"},
	{"id": "TV-091", "name": "Seed", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: BLOOM"},
	{"id": "TV-092", "name": "Glasses", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: SEE_MINES"},
	{"id": "TV-093", "name": "Hop", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: MOVE SELF 1"},
	# Forms and copies.
	{"id": "TV-094", "name": "Alpha, Iron King", "type": "Evolution", "color": "Red", "cost": 1, "hero": "Alpha", "evo": 1, "traits": ["Sword"],
		"stats": {"hp": 12, "dmg": 3, "pwr": 4000, "rng": 2, "kb": 2}},
	{"id": "TV-095-1", "name": "Alpha, Last Form", "type": "Evolution", "token": true, "color": "Red", "cost": 0, "hero": "Alpha", "evo": 2, "traits": ["Shade"],
		"stats": {"hp": 10, "dmg": 4, "pwr": 5000, "rng": 3, "kb": 2}, "fx": "DEALT IF KO_BY_SELF: BECOME_KOED {Shade} {Dark Tag}\nPASSIVE: PERMANENT"},
	{"id": "TV-095", "name": "Bravo, Great King", "type": "Evolution", "color": "Blue", "cost": 2, "hero": "Bravo", "evo": 1, "traits": ["Sword"],
		"stats": {"hp": 10, "dmg": 3, "pwr": 4000, "rng": 2, "kb": 2},
		"fx": "PLAY: REQUIRE IN_FORM {Alpha, Iron King}; FORM_ON {Alpha, Iron King} TV-095-1; HEAL SELF FULL\nPLAYED IF TAG ANY COMBO FOR_SELF: BUFF SELF PWR 2000; BUFF SELF DMG 2\nPASSIVE: PERMANENT"},
	{"id": "TV-096", "name": "Two Hats", "type": "Combo", "color": "Blue", "cost": 0, "comboKind": "table", "ingredients": ["TV-085", "TV-086"], "extraCost": 1, "traits": [],
		"fx": "PLAY: BUFF SELF PWR 1000 TURN"},
	{"id": "TV-100", "name": "Last Laugh", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF LOSE_BELOW 1: DAMAGE ALL_OTHER_IN_RANGE 3"},
	# What Marko answered on 2026-12-29.
	{"id": "TV-101", "name": "Own Price", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: COST_DAMAGE 2; BUFF SELF PWR 3000"},
	{"id": "TV-102", "name": "Old Tricks", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"],
		"fx": "ANYTIME ONCE OPTIONAL: DEACTIVATE_CORE SELF 1; FREE_PLAY 3 {Trick}"},
	{"id": "TV-103", "name": "Trick One", "type": "Action", "color": "Red", "cost": 3, "traits": ["General", "Trick"], "fx": "PREROLL: BUFF SELF PWR 1000 TURN"},
	{"id": "TV-104", "name": "Trick Two", "type": "Action", "color": "Red", "cost": 3, "traits": ["General", "Trick"], "fx": "POSTROLL: BUFF SELF PWR 1000 TURN"},
	{"id": "TV-105", "name": "His Hunt", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: KO_SEARCH EVOLUTION OF {Alpha} BY {Alpha}"},
	{"id": "TV-106", "name": "Blue Plate", "type": "Equipment", "color": "Blue", "cost": 1, "traits": ["General"]},
	# What an Ally and an Enemy in Range are, and what counts as lost HP (2026-12-30).
	{"id": "TV-108", "name": "Trainer", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: BUFF FRIENDLY PWR 5000 WITH {Sword}"},
	{"id": "TV-112", "name": "Blade Badge", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE: GAIN_TAG EQUIPPED {Sword}"},
	{"id": "TV-109", "name": "Sore Loser", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE RANGE IF LOSE: DAMAGE ENEMY 2"},
	{"id": "TV-110", "name": "All In", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE: SET_HP_LATER SELF 1"},
	{"id": "TV-111", "name": "Nap Near", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "POSTROLL RANGE: SLEEP FRIENDLY HEAL 2"},
	{"id": "TV-113", "name": "Big Freeze", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF WIN: STATUS ENEMY STUN 2"},
	{"id": "TV-114", "name": "Wide Freeze", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "BATTLE IF WIN: STATUS ALL_ENEMY_IN_BATTLE NO_ROLL 2"},
	{"id": "TV-115", "name": "Behind", "type": "Assist", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PASSIVE IF OPP_LEADS 3: BUFF ALL_FRIENDLY PWR 2000"},
	{"id": "TV-097", "name": "Bravo Only", "type": "Action", "color": "Red", "cost": 1, "traits": ["Shade"], "fx": "PREROLL: HEAL SELF 1"},
	{"id": "TV-098", "name": "Dark Sword", "type": "Equipment", "color": "Red", "cost": 1, "traits": ["Shade"], "bonus": {"pwr": 1000}},
]


func cards() -> Array:
	return CARDS


# --- S1: conditions, counters, before the hits --------------------------------------------------

func test_exactly_one_opponent() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TV-001", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), 5)
	var t: GameState = _state()
	_battle(t, PackedStringArray([FOXTROT]))
	assert_eq(_play(t, 0, "TV-001", ALPHA), "")
	assert_eq(engine.stat(t, t.hero(ALPHA), "dmg"), 3, "two of them")


func test_and_wants_both() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TV-002", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 11000)
	var t: GameState = _state()
	_battle(t, PackedStringArray([FOXTROT, BRAVO]))
	assert_eq(_play(t, 0, "TV-002", ALPHA), "")
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), 2000, "it is not alone")
	var u: GameState = _state()
	_battle(u)
	assert_eq(_play(u, 0, "TV-002", ALPHA), "")
	assert_eq(engine.stat(u, u.hero(ALPHA), "pwr"), 2000, "one of them only")


func test_and_reads_and_writes_the_same_line() -> void:
	var line: String = "BATTLE IF WIN AND ALLIES {Alpha} AND GRAVE {Sword} 2: DRAW ME 1"
	var e: FxEffect = FxEffect.parse_line(line)
	assert_eq(e.to_fx(), line)
	assert_eq(e.conds().size(), 3)
	assert_null(FxEffect.parse_line("BATTLE IF ALONE AND WIN: DRAW ME 1"), "the battle's end comes first")
	assert_null(FxEffect.parse_line("BATTLE IF ALONE AND: DRAW ME 1"))


func test_the_only_opponent_in_range_as_the_battle_phase_starts() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment = PackedStringArray(["TV-003"])
	_battle(s)
	assert_eq(s.hero(ECHO).hp, 9)
	var t: GameState = _state()
	t.hero(ALPHA).equipment = PackedStringArray(["TV-003"])
	_battle(t, PackedStringArray([FOXTROT]))
	assert_eq(t.hero(ECHO).hp, 10)
	assert_eq(t.hero(FOXTROT).hp, 10)


func test_a_harder_hit_on_a_hero_at_half() -> void:
	for hp: int in [5, 6]:
		var s: GameState = _state()
		s.hero(ALPHA).equipment = PackedStringArray(["TV-004"])
		s.hero(ECHO).hp = hp
		_battle(s)
		_stronger(s, ALPHA)
		_fight(s)
		assert_eq(s.hero(ECHO).is_ko(), hp == 5, "HP %d" % hp)


## Two losers and one of them low: the hit is harder on that one only.
func test_the_harder_hit_is_for_the_low_one_alone() -> void:
	for pick: String in [ECHO, FOXTROT]:
		var s: GameState = _state()
		s.hero(ALPHA).equipment = PackedStringArray(["TV-004"])
		s.hero(ECHO).hp = 5
		_battle(s, PackedStringArray([FOXTROT]))
		_stronger(s, ALPHA)
		var base: int = engine.stat(s, s.hero(ALPHA), "dmg")
		_until_hit(s)
		var d: Dictionary = s.pending[0]
		assert_eq([RulesEngine.hit_amount(d, ECHO), RulesEngine.hit_amount(d, FOXTROT)], [base + 2, base])
		assert_eq([RulesEngine.hit_min(d, ECHO), RulesEngine.hit_min(d, FOXTROT)], [RulesEngine.hero_share(base + 2), RulesEngine.hero_share(base)])
		assert_eq(engine.stat(s, s.hero(ALPHA), "dmg"), base, "its DMG itself is what it was")
		s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
		var was: int = s.hero(pick).hp
		assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, 1, {"target": pick, "cards": []})), "")
		assert_eq(maxi(s.hero(pick).hp, 0), maxi(was - (base + 2 if pick == ECHO else base), 0))


func test_the_harder_hit_is_capped_and_gone_when_nobody_low_is_reached() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment = PackedStringArray(["TV-004"])
	s.hero(ECHO).hp = 5
	_battle(s, PackedStringArray([FOXTROT]))
	_stronger(s, ALPHA)
	s.turn_mods.append({"kind": "dmg_cap", "hero": ALPHA, "max": 1, "card": ""})
	_until_hit(s)
	assert_eq(RulesEngine.hit_amount(s.pending[0], ECHO), 1)
	# The low one gets away: only the healthy one is there to hit.
	var t: GameState = _state()
	t.hero(ALPHA).equipment = PackedStringArray(["TV-004"])
	t.hero(ECHO).hp = 5
	_battle(t, PackedStringArray([FOXTROT]))
	_stronger(t, ALPHA)
	t.hero(ECHO).statuses["flee"] = 1
	var base: int = engine.stat(t, t.hero(ALPHA), "dmg")
	_until_hit(t)
	assert_eq(JsonUtil.as_strings(t.pending[0]["targets"]), PackedStringArray([FOXTROT]))
	assert_eq(RulesEngine.hit_amount(t.pending[0], FOXTROT), base)


## Both sides pass until the loser is asked where the hit goes.
func _until_hit(s: GameState) -> void:
	for _i: int in 12:
		if not s.pending.is_empty():
			break
		assert_eq(engine.apply(s, Move.make(Move.PASS, s.to_act)), "")
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DAMAGE)


func test_the_heroes_on_the_stage_the_opponent_claimed() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var st: StageState = _stage(s, "TS-003", s.hero(ECHO).hex)
	_hand(s, 0, ["TX-010", "TX-010"])
	assert_string_contains(_play(s, 0, "TV-005", ALPHA), "did not claim")
	st.claimed_by = 1
	st.terrain_until_turn = s.turn
	assert_eq(_play(s, 0, "TV-005", ALPHA), "")
	assert_eq(s.hero(ECHO).hp, 7)
	assert_eq(s.hero(ALPHA).hp, 10)
	assert_eq(s.player(0).hand.size(), 0)


func test_two_copies_in_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.player(0).graveyard = PackedStringArray(["TV-006"])
	assert_string_contains(_play(s, 0, "TV-006", ALPHA), "in your graveyard")
	s.player(0).graveyard.append("TV-006")
	assert_eq(_play(s, 0, "TV-006", ALPHA), "")


func test_a_win_with_a_named_hero_in_it() -> void:
	for swords: int in [0, 2]:
		var s: GameState = _state()
		s.player(0).assists.append("TV-007")
		s.player(0).graveyard = PackedStringArray(["TV-008", "TV-008"].slice(0, swords))
		_battle(s)
		_stronger(s, ALPHA)
		_fight(s)
		assert_eq(_told(s, "TV-007"), 2 if swords == 2 else 1)
	# Another hero's win is not it.
	var t: GameState = _state()
	t.player(0).assists.append("TV-007")
	_put(t, ALPHA, 1, 14)
	_put(t, BRAVO, 8, 10)
	_battle(t, PackedStringArray(), BRAVO)
	_stronger(t, BRAVO)
	_fight(t)
	assert_eq(t.hero(ECHO).hp, 6)
	assert_eq(_told(t, "TV-007"), 0)


func test_a_loser_takes_less_in_that_battle_only() -> void:
	var s: GameState = _state()
	s.hero(BRAVO).add_bonus(s.hero(BRAVO).turn_bonus, "pwr", -9000)
	_battle(s)
	assert_eq(_play(s, 0, "TV-010", ALPHA), "")
	s.hero(ECHO).add_bonus(s.hero(ECHO).phase_bonus, "dmg", 2)
	_stronger(s, ECHO)
	_fight(s)
	assert_eq(s.hero(ALPHA).hp, 8, "5 DMG, 3 less")
	assert_eq(engine.fx.damage_mod(s, s.hero(ALPHA)), 0, "gone with the battle")
	# Won, nothing happens.
	var t: GameState = _state()
	_battle(t)
	assert_eq(_play(t, 0, "TV-010", ALPHA), "")
	_stronger(t, ALPHA)
	_fight(t)
	assert_eq(t.hero(ECHO).hp, 7)


func test_a_capped_hit_stays_capped_for_the_turn() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment = PackedStringArray(["TV-011"])
	_battle(s)
	# Another battle waits, so the turn is not over yet.
	_put(s, CHARLIE, 2, 14)
	_near(s, "p1:TB-003", CHARLIE, 0)
	s.battles.append({"heroes": [CHARLIE, "p1:TB-003"], "resolved": false})
	_stronger(s, ECHO)
	_fight(s)
	assert_eq(s.hero(ALPHA).hp, 8)
	assert_eq(s.battle_index, 1)
	assert_eq(engine.stat(s, s.hero(ECHO), "dmg"), 2)
	s.hero(ECHO).add_bonus(s.hero(ECHO).turn_bonus, "dmg", 4)
	assert_eq(engine.stat(s, s.hero(ECHO), "dmg"), 2, "whatever comes on top")
	assert_eq(_events(s, "dmg_capped").size(), 1)


func test_the_winner_gets_the_other_sides_dmg() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	assert_eq(_play(s, 0, "TV-013", ALPHA), "")
	_stronger(s, ALPHA, 9000)
	_fight(s)
	assert_eq(s.hero(ECHO).hp, 1, "3 and the 3 + 3 of the two")


func test_either_side_may_get_the_dmg_of_the_other() -> void:
	# The card's player wins and says which of its two heroes gets it.
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TV-012", ALPHA), "")
	_stronger(s, ALPHA, 9000)
	_fight(s, null, true)
	assert_eq(JsonUtil.as_int(_ask(s)["player"]), 0)
	assert_eq(_choose(s, 0, BRAVO), "")
	assert_eq(engine.stat(s, s.hero(BRAVO), "dmg"), 7)
	# The other side wins: its player gets the DMG of both.
	var t: GameState = _state()
	_battle(t, PackedStringArray([BRAVO]))
	assert_eq(_play(t, 0, "TV-012", ALPHA), "")
	_stronger(t, ECHO, 9000)
	_fight(t)
	assert_true(t.hero(ALPHA).is_ko() or t.hero(BRAVO).is_ko(), "3 + 3 + 4 on one of them")


func test_the_cores_of_one_opposing_hero() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	s.hero(ECHO).cores = PackedStringArray(["a"])
	s.hero(FOXTROT).cores = PackedStringArray(["b", "c"])
	assert_eq(_play(s, 0, "TV-020", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 8000)


func test_assists_in_all_graveyards() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment = PackedStringArray(["TV-021"])
	s.player(0).graveyard = PackedStringArray(["TV-022", "TV-022", "TX-010"])
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 3000)
	s.player(1).graveyard = PackedStringArray(["TV-022"])
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 3000)
	s.player(1).graveyard.append("TV-022")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 4000)


func test_a_price_that_falls_with_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	var card: CardDef = catalog.get_card("TV-023")
	assert_eq(engine.fx.own_cost(s, s.player(0), card, null), 0)
	s.player(0).graveyard = PackedStringArray(["TV-008", "TV-008", "TV-008", "TV-008", "TV-008"])
	assert_eq(engine.fx.own_cost(s, s.player(0), card, null), -2)
	assert_eq(_play(s, 0, "TV-023", ALPHA), "")
	assert_eq(s.player(0).energy, 3)


func test_the_second_card_for_that_hero() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment = PackedStringArray(["TV-024"])
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TV-009", BRAVO), "")
	# What stays in play is no Battle Phase card.
	s.turn_plays.append({"player": 0, "card": "TV-035", "hero": ALPHA, "phase": s.phase, "battle": s.battle_index})
	assert_eq(_play(s, 0, "TV-008", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 3000, "the first one for it")
	assert_eq(_play(s, 0, "TV-008", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 7000)


func test_a_free_card_of_either_tag() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_hand(s, 0, ["TV-032", "TV-033"])
	s.hero(ALPHA).hp = 5
	assert_eq(_play(s, 0, "TV-025", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["TV-032"], "a Sword card is for the Battle phase, the Bandage has neither")
	assert_eq(_choose(s, 0, "TV-032"), "")
	assert_eq(s.hero(ALPHA).hp, 7)


func test_camp_heals_and_draws_at_the_end() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_near(s, BRAVO, ALPHA, 1)
	s.hero(ALPHA).hp = 5
	assert_eq(_play(s, 0, "TV-030", ALPHA), "")
	assert_true(s.hero(ALPHA).has_status("no_roll"))
	assert_true(s.hero(BRAVO).has_status("no_roll"))
	assert_false(s.hero(CHARLIE).has_status("no_roll"))
	assert_ne(_play(s, 0, "TV-032", BRAVO), "", "no cards for it")
	s.phase = GameState.PHASE_BATTLE
	var had: int = s.player(0).hand.size()
	engine._late_heals(s)
	assert_eq(s.hero(ALPHA).hp, 7)
	assert_eq(s.player(0).hand.size() - had, 2, "one for each, the unhurt one too")


func test_cards_with_the_tag_heal_more() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.hero(BRAVO).equipment = PackedStringArray(["TV-031"])
	s.hero(ALPHA).hp = 1
	assert_eq(_play(s, 0, "TV-032", ALPHA), "")
	assert_eq(s.hero(ALPHA).hp, 4)
	assert_eq(_play(s, 0, "TV-033", ALPHA), "")
	assert_eq(s.hero(ALPHA).hp, 6)


func test_no_dmg_until_the_battle_phase_ends() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TV-034", ALPHA), "")
	engine.hero_damage(s, s.hero(ALPHA), 4)
	assert_eq(s.hero(ALPHA).hp, 10)
	engine._set_phase(s, GameState.PHASE_END)
	engine.hero_damage(s, s.hero(ALPHA), 4)
	assert_eq(s.hero(ALPHA).hp, 6)


func test_a_hero_that_sets_off_no_mines() -> void:
	var s: GameState = _state()
	var c := CoreState.new()
	c.id = "core:x"
	c.place = CoreState.ON_FIELD
	c.hex = Hex.offset_to_axial(4, 12)
	s.cores.append(c)
	s.mines = [{"id": "m1", "owner": 1, "core": c.id, "kind": "bomb"}]
	s.hero(ALPHA).equipment = PackedStringArray(["TV-035"])
	assert_eq(JsonUtil.as_array(engine.core_touch(s, c.id, ALPHA).get("kinds", [])).size(), 0)
	engine._carry_core(s, s.hero(ALPHA), c)
	assert_true(s.hero(ALPHA).cores.has(c.id))
	assert_eq(s.hero(ALPHA).hp, 10)
	assert_eq(s.mines.size(), 0)
	assert_eq(_events(s, "mines_smashed").size(), 1)


func test_only_heroes_at_half_are_held() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([FOXTROT]))
	s.hero(FOXTROT).hp = 5
	assert_eq(_play(s, 0, "TV-036", ALPHA), "")
	_stronger(s, ALPHA, 9000)
	_fight(s)
	assert_eq(s.hero(ECHO).hp, 7)
	assert_true(s.hero(FOXTROT).has_status("stun"))
	assert_false(s.hero(ECHO).has_status("stun"))


## Undoes the n-th card played in this battle.
func _undo(s: GameState, n: int) -> void:
	var x: Dictionary = JsonUtil.as_array(s.battles[0]["played"])[n]
	engine.undo_card(s, x)


# --- S2: cards, hands and what was played -------------------------------------------------------

func test_a_card_searched_for_is_free_this_turn() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.player(0).deck = PackedStringArray(["TV-041", "TX-010"])
	s.player(0).energy = 1
	assert_eq(_play(s, 0, "TV-040", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["cards"]), ["TV-041", "TX-010"])
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(s.player(0).energy, 0)
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TV-041")), 0)
	s.to_act = 0
	assert_eq(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TV-041", "hero": ALPHA})), "")
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TV-041")), 6, "that one play only")


func test_a_named_card_comes_back_from_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.player(0).assists.append("TV-042")
	assert_eq(engine.fx.usable_abilities(s, 0).filter(func(a: Dictionary) -> bool: return str(a["card"]) == "TV-042").size(), 0, "nothing to take")
	s.player(0).graveyard = PackedStringArray(["TV-032", "TX-010", "TV-033", "TV-032"])
	var a: Dictionary = engine.fx.usable_abilities(s, 0).filter(func(x: Dictionary) -> bool: return str(x["card"]) == "TV-042")[0]
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": a["hero"], "card": a["card"], "index": a["index"]})), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["TV-032", "TV-033"])
	assert_eq(_choose(s, 0, "TV-033"), "")
	assert_true(s.player(0).hand.has("TV-033"))
	assert_eq(s.player(0).graveyard, PackedStringArray(["TV-032", "TX-010", "TV-032"]))
	assert_eq(s.player(0).energy, 8)


func test_an_equipment_out_of_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	assert_ne(_play(s, 0, "TV-043", ALPHA), "")
	s.player(0).graveyard = PackedStringArray(["TX-010", "TV-060", "TV-035"])
	s.hero(ALPHA).equipment = PackedStringArray(["TV-060"])
	var had: int = s.player(0).energy
	assert_eq(_play(s, 0, "TV-043", ALPHA), "")
	assert_eq(s.hero(ALPHA).equipment, PackedStringArray(["TV-060", "TV-035"]), "it wears the other one already")
	assert_eq(s.player(0).graveyard, PackedStringArray(["TX-010", "TV-060", "TV-043"]))
	assert_eq(s.player(0).energy, had - 1)


func test_a_hand_is_shown() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_hand(s, 1, ["TV-008", "TV-009", "TV-008"])
	assert_eq(_play(s, 0, "TV-044", ALPHA), "")
	assert_eq(JsonUtil.as_array(_events(s, "hand_shown")[0]["cards"]), ["TV-008", "TV-009", "TV-008"])
	# For a hero named, wherever it is: only what it could be given.
	s.phase = GameState.PHASE_POSTROLL
	assert_eq(_play(s, 0, "TV-045", ALPHA), "")
	assert_true(JsonUtil.as_array(_ask(s)["options"]).has("p1:TB-003"), "in the start zone too")
	assert_eq(_choose(s, 0, ECHO), "")
	var told: Dictionary = _events(s, "hand_shown")[1]
	assert_eq(JsonUtil.as_array(told["cards"]), ["TV-008", "TV-008"], "Echo is Red")
	assert_eq(str(told["hero"]), ECHO)


func test_the_next_card_for_another_hero_gives_more() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TV-046", ALPHA), "")
	assert_eq(_play(s, 0, "TV-008", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 3000, "not for itself")
	assert_eq(_play(s, 0, "TV-009", BRAVO), "")
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), 9000)
	assert_eq(_play(s, 0, "TV-009", BRAVO), "")
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), 10000, "once")


func test_the_next_card_for_another_hero_is_free() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TV-047", ALPHA), "")
	assert_eq(_play(s, 0, "TV-008", ALPHA), "")
	assert_eq(s.player(0).energy, 8, "its own cards cost")
	assert_eq(_play(s, 0, "TV-050", BRAVO), "")
	assert_eq(s.player(0).energy, 3, "more than 4")
	assert_eq(_play(s, 0, "TV-049", BRAVO), "")
	assert_eq(s.player(0).energy, 3)
	assert_ne(_play(s, 0, "TV-049", BRAVO), "", "once")


func test_undoing_the_card_takes_back_what_waits() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	assert_eq(_play(s, 0, "TV-047", ALPHA), "")
	_undo(s, 0)
	assert_eq(engine.card_cost(s, s.player(0), catalog.get_card("TV-049"), s.hero(BRAVO)), 4)


func test_the_first_battle_card_for_that_hero_costs_more() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0)
	assert_eq(_play(s, 0, "TV-048", ALPHA), "")
	assert_eq(engine.card_cost(s, s.player(1), catalog.get_card("TV-008"), s.hero(ECHO)), 1, "not in this phase")
	_battle(s)
	assert_eq(_play(s, 1, "TV-008", ECHO), "")
	assert_eq(s.player(1).energy, 5)
	assert_eq(_play(s, 1, "TV-008", ECHO), "")
	assert_eq(s.player(1).energy, 4)


func test_an_assist_given_up_undoes_any_card_of_the_battle() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TV-051")
	_battle(s)
	var mine: Callable = func() -> Array: return engine.fx.usable_abilities(s, 0).filter(func(x: Dictionary) -> bool: return str(x["card"]) == "TV-051")
	s.to_act = 0
	var none: Array = mine.call()
	assert_eq(none.size(), 0)
	assert_eq(_play(s, 1, "TV-008", ECHO), "")
	assert_eq(_play(s, 1, "TV-001", ECHO), "")
	s.to_act = 0
	var can: Array = mine.call()
	assert_eq(can.size(), 1)
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": can[0]["hero"], "card": "TV-051", "index": can[0]["index"]})), "")
	assert_eq(JsonUtil.as_array(_ask(s)["cards"]), ["TV-008", "TV-001"])
	assert_eq(_choose(s, 0, 0), "")
	assert_eq(engine.stat(s, s.hero(ECHO), "pwr"), 2000)
	assert_eq(s.player(0).assists.size(), 0)
	assert_true(s.player(0).graveyard.has("TV-051"))


func test_twice_what_was_undone() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 0, ["TX-010", "TX-010"])
	assert_eq(_play(s, 0, "TV-052", ALPHA), "")
	assert_eq(_choose(s, 0, "TX-010"), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 2000, "nothing was undone")
	assert_eq(_play(s, 0, "TV-008", ALPHA), "")
	_undo(s, 1)
	assert_eq(_play(s, 0, "TV-052", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), 4000)


func test_a_friend_it_picks_gets_more() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_near(s, BRAVO, ALPHA, 1)
	s.hero(ALPHA).equipment = PackedStringArray(["TV-053"])
	assert_eq(_play(s, 0, "TV-054", ALPHA), "")
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), 6000)
	assert_eq(_events(s, "fx_buff").filter(func(e: Dictionary) -> bool: return str(e["card"]) == "TV-053").size(), 1, "once for a card")


func test_a_core_changes_hands() -> void:
	for take: bool in [true, false]:
		var s: GameState = _state()
		_battle(s, PackedStringArray([FOXTROT]))
		for i: int in 2:
			var c := CoreState.new()
			c.id = "core:%d" % i
			c.place = CoreState.ON_HERO
			c.holder = ECHO
			s.cores.append(c)
			s.hero(ECHO).cores.append(c.id)
		assert_eq(_play(s, 0, "TV-055", ALPHA), "")
		_stronger(s, ALPHA, 9000)
		_fight(s, null, true)
		assert_eq(JsonUtil.as_array(_ask(s)["options"]), [ECHO, ALPHA], "Foxtrot has none; its own hero is no")
		assert_eq(_choose(s, 0, ECHO if take else ALPHA), "")
		if take:
			assert_eq(JsonUtil.as_array(_ask(s)["options"]).size(), 2)
			assert_eq(_choose(s, 0, "core:1"), "")
		assert_eq(s.hero(ALPHA).cores.has("core:1"), take)
		assert_eq(s.hero(ECHO).cores.has("core:1"), not take)


func _carries(s: GameState, h: String, ids: Array, special: String = "") -> void:
	for id: String in ids:
		var c := CoreState.new()
		c.id = id
		c.kind = "kb"
		c.special = special
		c.place = CoreState.ON_HERO
		c.holder = h
		s.cores.append(c)
		s.hero(h).cores.append(id)


func _cores_on(s: GameState) -> Array:
	return [Array(s.hero(ALPHA).cores), Array(s.hero(ECHO).cores)]


func test_the_core_that_falls_is_caught() -> void:
	# One Core, two of them, and a catcher that carries all it can.
	var s: GameState = _spent_battle()
	_carries(s, ECHO, ["e1"])
	assert_eq(_play(s, 0, "TV-107", ALPHA), "")
	_until_hit(s)
	assert_eq(_cores_on(s), [["e1"], []])
	assert_eq(s.core("e1").holder, ALPHA)
	assert_eq(_events(s, "core_scattered").size(), 0, "it did not fly")

	s = _spent_battle()
	_carries(s, ECHO, ["e1", "e2"])
	assert_eq(_play(s, 0, "TV-107", ALPHA), "")
	_until_drop(s)
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 0, {"value": "e2"})), "")
	assert_eq(_cores_on(s), [["e2"], ["e1"]], "only the one that fell")

	s = _spent_battle()
	_carries(s, ECHO, ["e1", "e2"])
	_carries(s, ALPHA, ["a1", "a2"])
	assert_eq(_play(s, 0, "TV-107", ALPHA), "")
	_until_drop(s)
	assert_eq(engine.apply(s, Move.make(Move.CHOOSE, 0, {"value": "e1"})), "")
	s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
	assert_eq(str(_ask(s).get("why", "")), "let_go", "before the hit")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["a1", "a2", "e1"])
	assert_eq(_choose(s, 0, "a2"), "")
	assert_eq(_cores_on(s), [["a1", "e1"], ["e2"]])
	assert_eq(s.core("a2").place, CoreState.ON_FIELD)
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DAMAGE)


func test_no_core_is_caught_by_a_card_that_lost_or_was_undone() -> void:
	var s: GameState = _spent_battle(false)
	_carries(s, ECHO, ["e1"])
	_carries(s, ALPHA, ["a1"])
	assert_eq(_play(s, 0, "TV-107", ALPHA), "")
	_until_hit(s)
	assert_eq(JsonUtil.as_int(s.battles[0]["winner_team"]), 1)
	assert_eq(Array(s.hero(ALPHA).cores), [], "it lost: its own Core falls")
	assert_true(s.hero(ECHO).cores.has("e1"))

	s = _spent_battle()
	_carries(s, ECHO, ["e1"])
	assert_eq(_play(s, 0, "TV-107", ALPHA), "")
	_undo(s, 0)
	_until_hit(s)
	assert_eq(_events(s, "core_taken").size(), 0)
	assert_eq(Array(s.hero(ECHO).cores), [], "it falls as ever")


func _spent_battle(alpha_wins: bool = true) -> GameState:
	var s: GameState = _state()
	s.settings.core_rules = MatchSettings.CORES_SPENT
	_battle(s)
	_stronger(s, ALPHA if alpha_wins else ECHO, 9000)
	return s


## Passes until the Core that falls is asked about.
func _until_drop(s: GameState) -> void:
	for _i: int in 6:
		if not s.pending.is_empty():
			break
		engine.apply(s, Move.make(Move.PASS, s.to_act))
	assert_eq(str(s.pending[0]["type"]), RulesEngine.DECISION_DROP_CORE)


func test_all_assists_go() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.player(0).assists = PackedStringArray(["TV-022", "TV-007"])
	s.player(1).assists = PackedStringArray(["TV-022"])
	assert_eq(_play(s, 0, "TV-056", ALPHA), "")
	assert_eq(s.player(0).assists.size() + s.player(1).assists.size(), 0)
	assert_eq(s.player(1).graveyard, PackedStringArray(["TV-022"]))


func test_a_ko_brings_an_evolution() -> void:
	var s: GameState = _state()
	s.hero(ECHO).hp = 1
	s.player(0).deck = PackedStringArray(["TX-010", "TA-012", "TB-012"])
	_battle(s)
	# Another battle waits, so the turn is not over yet.
	_put(s, CHARLIE, 2, 14)
	_near(s, "p1:TB-003", CHARLIE, 0)
	s.battles.append({"heroes": [CHARLIE, "p1:TB-003"], "resolved": false})
	assert_eq(_play(s, 0, "TV-057", ALPHA), "")
	_stronger(s, ALPHA)
	_fight(s, null, true)
	assert_eq(str(_ask(s).get("why", "")), "search")
	assert_eq(JsonUtil.as_array(_ask(s)["cards"]), ["TA-012"], "Alpha's only")
	assert_eq(_choose(s, 0, 1), "")
	assert_true(s.player(0).hand.has("TA-012"))
	assert_eq(s.triggers.size(), 0)


func test_a_card_that_says_more_when_it_is_melted() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TV-058")
	s.hero(ALPHA).equipment = PackedStringArray(["TV-059", "TV-060"])
	_battle(s)
	_stronger(s, ALPHA)
	_fight(s, null, true)
	assert_eq(JsonUtil.as_array(_ask(s)["adds"]), [4, 2])
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(_choose(s, 0, 0), "", "Done")
	_fight(s)
	assert_eq(s.hero(ECHO).hp, 3, "3 + 2 + 2")
	assert_true(s.player(0).graveyard.has("TV-058"), "not back into the deck")
	assert_eq(s.player(0).assists.size(), 0)


# --- S3: a hero that would be KO'd ---------------------------------------------------------------

func test_a_friend_in_range_keeps_it_up() -> void:
	var s: GameState = _state()
	_near(s, BRAVO, ALPHA, 1)
	_put(s, CHARLIE, 1, 14)
	s.hero(BRAVO).hp = 2
	s.hero(CHARLIE).hp = 2
	_hand(s, 0, ["TV-070"])
	# Nobody has Charlie in range.
	engine.hero_damage(s, s.hero(CHARLIE), 4)
	assert_true(s.hero(CHARLIE).is_ko())
	engine.hero_damage(s, s.hero(BRAVO), 4)
	assert_false(s.hero(BRAVO).is_ko())
	assert_eq(JsonUtil.as_array(_ask(s)["options"]).size(), 2)
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(s.hero(BRAVO).hp, 5)
	assert_false(s.hero(BRAVO).has_status("dying"))
	assert_eq(s.player(0).energy, 8)
	assert_eq(s.pending.size(), 0)


## The question names cards of a hand: the other seats learn whose hero it is about, not what could save it.
func test_the_others_do_not_learn_what_could_save_it() -> void:
	var s: GameState = _state()
	_near(s, BRAVO, ALPHA, 1)
	s.hero(BRAVO).hp = 2
	_hand(s, 0, ["TV-070"])
	engine.hero_damage(s, s.hero(BRAVO), 4)
	for slot: int in [1, -1]:
		var seen: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), slot, catalog)["pending"])[0])
		assert_eq(str(seen["hero"]), BRAVO)
		assert_eq(JsonUtil.as_array(seen["options"]), [])
		assert_true(str(JsonUtil.as_dict(seen["resume"])["fx"]).contains("KO_REACT"), "the screen says who decides")
		assert_false(JSON.stringify(seen).contains("TV-070"))
		assert_false(JSON.stringify(seen).contains(catalog.get_card("TV-070").name))
	var own: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["pending"])[0])
	assert_eq(JsonUtil.as_array(JsonUtil.as_dict(JsonUtil.as_dict(own["resume"])["ctx"])["react"]), ["TV-070"], "whoever answers sees it")


func test_it_does_not_save_itself_and_may_be_let_fall() -> void:
	var s: GameState = _state()
	_put(s, BRAVO, 1, 14)
	_hand(s, 0, ["TV-070"])
	engine.hero_damage(s, s.hero(ALPHA), 20)
	assert_true(s.hero(ALPHA).is_ko(), "Bravo is far, and Blue")
	var t: GameState = _state()
	_near(t, BRAVO, ALPHA, 1)
	_hand(t, 0, ["TV-070"])
	engine.hero_damage(t, t.hero(BRAVO), 20)
	assert_eq(_choose(t, 0, 0), "")
	assert_true(t.hero(BRAVO).is_ko())
	assert_eq(t.player(0).hand.size(), 1)


func test_the_one_who_saves_pays_with_its_own_hp() -> void:
	var s: GameState = _state()
	_near(s, BRAVO, ALPHA, 1)
	_hand(s, 0, ["TV-071"])
	engine.hero_damage(s, s.hero(BRAVO), 20)
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(s.hero(BRAVO).hp, 1)
	assert_eq(s.hero(ALPHA).hp, 7)
	# With 3 HP it cannot.
	var t: GameState = _state()
	_near(t, BRAVO, ALPHA, 1)
	_hand(t, 0, ["TV-071"])
	t.hero(ALPHA).hp = 3
	engine.hero_damage(t, t.hero(BRAVO), 20)
	assert_true(t.hero(BRAVO).is_ko())


func test_saved_in_a_battle_it_goes_on() -> void:
	var s: GameState = _state()
	_put(s, CHARLIE, 1, 14)
	_put(s, BRAVO, 8, 10)
	_battle(s, PackedStringArray(), BRAVO)
	_near(s, ALPHA, BRAVO, 3)
	s.hero(BRAVO).hp = 1
	_hand(s, 0, ["TV-070"])
	_stronger(s, ECHO, 9000)
	_fight(s, 1)
	assert_eq(s.hero(BRAVO).hp, 5)
	assert_ne(s.phase, GameState.PHASE_BATTLE)
	assert_true(s.player(0).graveyard.has("TV-070"))


func test_the_form_goes_and_the_hero_stays() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).evolutions = PackedStringArray(["TV-072"])
	s.hero(ALPHA).hp = 4
	engine.hero_damage(s, s.hero(ALPHA), 9)
	assert_eq(s.hero(ALPHA).hp, 1)
	assert_eq(s.hero(ALPHA).evolutions.size(), 0)
	assert_true(s.player(0).graveyard.has("TV-072"))
	engine.hero_damage(s, s.hero(ALPHA), 1)
	assert_true(s.hero(ALPHA).is_ko(), "once")


func test_dmg_is_paid_from_the_hand() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).evolutions = PackedStringArray(["TV-073"])
	s.hero(ALPHA).hp = 12
	_hand(s, 0, ["TX-010", "TV-008", "TV-009", "TX-010", "TX-010"])
	engine.hero_damage(s, s.hero(ALPHA), 2)
	assert_eq(str(_ask(s)["kind"]), "cards")
	# A second hit before the answer: the first two cards are owed.
	engine.hero_damage(s, s.hero(ALPHA), 3)
	assert_eq(s.pending.size(), 2)
	assert_false(s.hero(ALPHA).is_ko())
	assert_ne(_choose(s, 0, ["TV-008"]), "", "both")
	assert_eq(_choose(s, 0, ["TV-008", "TV-009"]), "")
	assert_eq(_choose(s, 0, ["TX-010", "TX-010", "TX-010"]), "")
	assert_eq(s.player(0).hand.size(), 0)
	assert_eq(s.hero(ALPHA).hp, 12)


func test_too_few_cards_and_it_falls() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).evolutions = PackedStringArray(["TV-073"])
	s.hero(ALPHA).hp = 12
	_hand(s, 0, ["TX-010", "TV-008"])
	engine.hero_damage(s, s.hero(ALPHA), 3)
	assert_true(s.hero(ALPHA).is_ko())
	assert_eq(s.player(0).hand.size(), 0)
	# A card that says KO is no DMG.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	t.hero(ALPHA).evolutions = PackedStringArray(["TV-073"])
	_put(t, BRAVO, 1, 14)
	_hand(t, 0, ["TX-010", "TX-010", "TX-010"])
	engine.ko_hero(t, t.hero(ALPHA))
	assert_true(t.hero(ALPHA).is_ko())
	assert_eq(t.player(0).hand.size(), 3)


func test_ringed_out_by_its_own_card_gives_no_point() -> void:
	var s: GameState = _state()
	s.settings.win_rule = MatchSettings.WIN_POINTS
	_battle(s)
	assert_eq(_play(s, 0, "TV-074", ALPHA), "")
	_fight(s)
	assert_eq(s.hero(ALPHA).zone, HeroState.ZONE_STRIP)
	assert_eq(s.points_of(1), 0)
	assert_eq(s.pending.size(), 0)


# --- S4: on the map ------------------------------------------------------------------------------

func test_a_stage_is_unlocked() -> void:
	var s: GameState = _state()
	assert_ne(_play(s, 0, "TV-080", ALPHA), "")
	var gate: StageState = _stage(s, "TV-089", Hex.offset_to_axial(3, 5))
	assert_eq(engine.energy_needs(gate), 2)
	var plain: StageState = _stage(s, "TS-003", Hex.offset_to_axial(11, 5))
	assert_eq(_play(s, 0, "TV-080", ALPHA), "", "one that is locked: no question")
	assert_eq(engine.energy_needs(gate), 1)
	assert_false(plain.opened)
	plain.locked_until = s.turn + 1
	plain.cursed_by = 1
	plain.terrain_override = "Mud"
	assert_eq(_play(s, 0, "TV-080", ALPHA), "")
	assert_eq(plain.locked_until, -1)
	assert_eq(plain.cursed_by, -1)
	assert_eq(plain.terrain_override, "")
	assert_true(StageState.from_dict(plain.to_dict()).opened)


func test_a_claimed_stage_is_unlocked_too() -> void:
	var s: GameState = _state()
	var gate: StageState = _stage(s, "TV-089", Hex.offset_to_axial(3, 5))
	gate.claimed_by = 1
	assert_ne(_play(s, 0, "TV-080", ALPHA), "", "what it asked for Energy matters to nobody now")
	gate.cursed_by = 1
	gate.terrain_override = "Mud"
	assert_eq(_play(s, 0, "TV-080", ALPHA), "")
	assert_eq(gate.cursed_by, -1)
	assert_eq(gate.terrain_override, "")
	assert_eq(gate.claimed_by, 1, "still theirs")
	var glass: StageState = _stage(s, "TS-003", Hex.offset_to_axial(11, 5))
	glass.claimed_by = 1
	glass.terrain_override = "Mirror"
	assert_eq(_play(s, 0, "TV-080", ALPHA), "")
	assert_false(engine.whole_glass(glass))
	assert_eq(glass.claimed_by, 1)


func test_the_glass_of_an_unlocked_stage_breaks() -> void:
	var s: GameState = _state()
	var st: StageState = _stage(s, "TS-003", s.hero(ECHO).hex)
	st.terrain_override = "Mirror"
	engine._step_on_glass(s, s.hero(ECHO))
	st.glass_energy[1] = 3
	assert_eq(_play(s, 0, "TV-080", ALPHA), "")
	assert_eq(st.glass_energy.size(), 0)
	assert_eq(st.progress_of(1), 0)
	assert_eq(_events(s, "glass_broken").size(), 1)
	assert_null(engine.glass_under(s, s.hero(ECHO)))


func test_any_face_up_stage_turns_to_mud() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_stage(s, "TS-003", Hex.offset_to_axial(3, 5), false)
	assert_ne(_play(s, 0, "TV-081", ALPHA), "")
	var a: StageState = _stage(s, "TS-003", Hex.offset_to_axial(11, 5))
	var b: StageState = _stage(s, "TS-003", Hex.offset_to_axial(11, 11))
	assert_eq(_play(s, 0, "TV-081", ALPHA), "")
	assert_eq(_choose(s, 0, Hex.to_json(b.center)), "")
	assert_eq(engine.stage_terrain(b), Terrain.Type.MUD)
	assert_ne(engine.stage_terrain(a), Terrain.Type.MUD)


func test_two_heroes_move_the_same_way() -> void:
	var s: GameState = _state()
	_near(s, ECHO, ALPHA, 0)
	var a: Vector2i = s.hero(ALPHA).hex
	assert_eq(_play(s, 0, "TV-082", ALPHA), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]).size(), 7)
	assert_eq(_choose(s, 0, 1), "")
	assert_eq(s.hero(ALPHA).hex, a + Hex.DIRECTIONS[0] * 3)
	assert_eq(s.hero(ECHO).hex, a + Hex.DIRECTIONS[0] * 4)
	# A wall in front of the first stops it, and the other behind it.
	var t: GameState = _state()
	_near(t, ECHO, ALPHA, 0)
	var w := WallState.new()
	w.id = "wall:1"
	w.hexes = [a + Hex.DIRECTIONS[0] * 3]
	t.walls.append(w)
	assert_eq(_play(t, 0, "TV-082", ALPHA), "")
	assert_eq(_choose(t, 0, 0), "")
	assert_eq(t.hero(ECHO).hex, a + Hex.DIRECTIONS[0] * 2)
	assert_eq(t.hero(ALPHA).hex, a + Hex.DIRECTIONS[0])


func test_held_by_threads() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	_near(s, ECHO, ALPHA, 0, 5)
	assert_eq(_play(s, 0, "TV-083", ALPHA), "", "in range with the 2 it gets")
	assert_true(s.hero(ECHO).has_status("no_roll"))
	var at: Vector2i = s.hero(ECHO).hex
	assert_eq(_play(s, 0, "TV-088", ALPHA), "")
	assert_eq(s.hero(ECHO).hex, at)
	assert_eq(s.pending_knockbacks.size(), 0)
	engine._set_phase(s, GameState.PHASE_POSTROLL)
	assert_eq(engine.stat(s, s.hero(ALPHA), "rng"), 3, "until the Preroll phase ends")
	assert_ne(_play(s, 0, "TV-082", ALPHA), "", "out of range, and held")
	# Farther than that: not even with it.
	var t: GameState = _state(GameState.PHASE_PREROLL)
	_near(t, ECHO, ALPHA, 0, 6)
	assert_ne(_play(t, 0, "TV-083", ALPHA), "")


func test_a_battle_still_knocks_a_held_hero_back() -> void:
	var s: GameState = _state()
	_battle(s)
	s.hero(ECHO).statuses["held"] = s.turn
	var at: Vector2i = s.hero(ECHO).hex
	_stronger(s, ALPHA)
	_fight(s)
	assert_ne(s.hero(ECHO).hex, at)


func test_walls_round_the_stage_until_one_falls() -> void:
	var s: GameState = _state()
	_stage(s, "TS-003", s.hero(ALPHA).hex)
	_battle(s)
	assert_eq(_play(s, 0, "TV-084", ALPHA), "")
	assert_eq(s.walls.size(), 1)
	assert_eq(s.walls[0].hexes.size(), 12)
	assert_eq(s.walls[0].kind, "ring")
	assert_eq(WallState.from_dict(s.walls[0].to_dict()).until_ko, PackedStringArray([ALPHA, ECHO]))
	engine._expire_walls(s)
	assert_eq(s.walls.size(), 1)
	engine.hero_damage(s, s.hero(ECHO), 20)
	assert_eq(s.walls.size(), 0)
	# A third hero on the stage: nothing.
	var t: GameState = _state()
	_stage(t, "TS-003", t.hero(ALPHA).hex)
	_battle(t, PackedStringArray([BRAVO]))
	assert_eq(_play(t, 0, "TV-084", ALPHA), "")
	assert_eq(t.walls.size(), 0)


func test_a_ringed_out_opponent_takes_one_more() -> void:
	var s: GameState = _state()
	s.player(0).assists.append("TV-085")
	s.player(1).assists.append("TV-085")
	_hand(s, 1, [])
	engine.ring_out(s, s.hero(ECHO), "test", 0)
	engine._continue(s)
	assert_eq(s.hero(ECHO).hp, 8, "1 for the ring-out and 1 more")
	assert_eq(_told(s, "TV-085"), 1, "not its own side's")


func test_a_hit_from_close_by_costs_the_hitter() -> void:
	for far: int in [2, 3]:
		var s: GameState = _state()
		s.player(0).assists.append("TV-086")
		_near(s, ECHO, ALPHA, 0, far)
		engine.hero_damage(s, s.hero(ALPHA), 2, false, ECHO)
		engine._continue(s)
		assert_eq(s.hero(ECHO).hp, 9 if far == 2 else 10, "%d away" % far)
	var t: GameState = _state()
	t.player(0).assists.append("TV-086")
	_near(t, BRAVO, ALPHA, 1)
	_near(t, ECHO, ALPHA, 0)
	engine.hero_damage(t, t.hero(BRAVO), 2, false, ECHO)
	engine._continue(t)
	assert_eq(t.hero(ECHO).hp, 10, "Alpha was not the one hit")


func test_dmg_in_a_friends_range() -> void:
	for swords: int in [0, 1]:
		var s: GameState = _state()
		s.player(0).assists.append("TV-087")
		_put(s, ECHO, 8, 2)
		_put(s, FOXTROT, 8, 9)
		_put(s, BRAVO, 8, 3)
		s.player(0).graveyard = PackedStringArray(["TV-008"].slice(0, swords))
		_hand(s, 0, ["TV-008"])
		var a: Dictionary = engine.fx.usable_abilities(s, 0).filter(func(x: Dictionary) -> bool: return str(x["card"]) == "TV-087")[0]
		assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": a["hero"], "card": a["card"], "index": a["index"]})), "")
		assert_eq(s.pending.size(), 0, "only Echo is in Bravo's range")
		assert_eq(s.hero(ECHO).hp, 8 if swords == 1 else 9, "the discarded card counts")
		assert_eq(s.hero(FOXTROT).hp, 10)


# --- S5: hidden on the map -----------------------------------------------------------------------

## A blade of `id` at `hex`.
func _blade(s: GameState, id: String, hex: Vector2i) -> void:
	engine.hide_thing(s, "blade", s.hero(id), "TV-090", hex, 2, 2)


## What player 0 may use of that card now ({}: nothing).
func _ability(s: GameState, card: String) -> Dictionary:
	for a: Dictionary in engine.fx.usable_abilities(s, 0):
		if str(a["card"]) == card:
			return a
	return {}


func _rolls(s: GameState, id: String, end: Vector2i, touches: Array = []) -> RollOutcome:
	s.phase = GameState.PHASE_ROLL
	s.awaiting_roll = true
	return RollOutcome.from_dict({"thrower": id, "results": [{"ball": id, "thrown": true, "end_area": 0, "end_hex": Hex.to_json(end)}],
		"blade_touches": touches})


func test_a_blade_is_put_down_by_an_ability() -> void:
	var s: GameState = _state()
	s.hero(ALPHA).equipment = PackedStringArray(["TV-090"])
	var a: Dictionary = _ability(s, "TV-090")
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": a["hero"], "card": a["card"], "index": a["index"]})), "")
	assert_eq(s.player(0).energy, 8)
	var at: Array = JsonUtil.as_array(JsonUtil.as_array(_ask(s)["options"])[0])
	var for_other: Dictionary = NetProtocol.redact(s.to_dict(), 1, catalog)
	assert_eq(JsonUtil.as_array(JsonUtil.as_dict(JsonUtil.as_array(for_other["pending"])[0])["options"]).size(), 0)
	assert_eq(_choose(s, 0, at), "")
	assert_eq(s.hidden.size(), 1)
	assert_eq(JsonUtil.as_hex(s.hidden[0]["hex"]), JsonUtil.as_hex(at))
	assert_false(JsonUtil.as_dict(_events(s, "hidden_put")[0]).has("hex"), "the log does not say where")
	assert_true(_ability(s, "TV-090").is_empty(), "once a turn")


func test_the_other_seat_learns_that_it_lies_there_not_where() -> void:
	var s: GameState = _state()
	_blade(s, ALPHA, Hex.offset_to_axial(5, 5))
	engine.hide_thing(s, "bloom", s.hero(ALPHA), "TV-091", Hex.offset_to_axial(6, 6), 1)
	for slot: int in [1, -1]:
		var seen: Array = JsonUtil.as_array(NetProtocol.redact(s.to_dict(), slot, catalog)["hidden"])
		assert_eq(seen, [{"id": "hidden:1", "kind": "blade", "owner": 0, "hero": ALPHA, "card": "TV-090"}, {"id": "hidden:2", "kind": "bloom", "owner": 0, "hero": ALPHA, "card": "TV-091"}])
	assert_eq(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["hidden"]).size(), 2)
	assert_true(JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["hidden"])[0]).has("hex"))
	# What a guest holds is a state like any other.
	var guest: GameState = GameState.from_dict(NetProtocol.redact(s.to_dict(), 1, catalog))
	assert_eq(guest.hidden.size(), 2)
	engine.fx.usable_abilities(guest, 1)


func test_a_third_blade_replaces_the_oldest() -> void:
	var s: GameState = _state()
	for i: int in 3:
		_blade(s, ALPHA, Hex.offset_to_axial(3 + i, 5))
	_blade(s, ECHO, Hex.offset_to_axial(3, 9))
	assert_eq(engine.hidden_of(s, 0, "blade").map(func(x: Dictionary) -> String: return str(x["id"])), ["hidden:2", "hidden:3"])
	assert_eq(engine.hidden_of(s, 1, "blade").size(), 1)
	assert_eq(_events(s, "hidden_gone").size(), 1)
	assert_eq(GameState.from_dict(s.to_dict()).hidden, s.hidden)


func test_the_ball_that_touched_a_blade_takes_its_dmg_and_rolls_on() -> void:
	var s: GameState = _state()
	var there: Vector2i = Hex.offset_to_axial(8, 6)
	_blade(s, ALPHA, there)
	_blade(s, ALPHA, Hex.offset_to_axial(3, 3))
	var dealt: int = s.hero(ALPHA).dealt
	assert_eq(engine.apply_roll(s, _rolls(s, ECHO, Hex.offset_to_axial(8, 7), [{"id": "hidden:1", "ball": ECHO}])), "")
	assert_eq(s.hero(ECHO).hp, 8)
	assert_eq(s.hero(ECHO).hex, Hex.offset_to_axial(8, 7))
	assert_eq(s.hero(ALPHA).dealt, dealt + 2, "it counts as that hero's")
	assert_eq(s.hidden.size(), 1)
	assert_eq(_events(s, "blade_cut").size(), 1)


func test_a_ball_that_stops_on_a_blade_or_is_put_on_it() -> void:
	var s: GameState = _state()
	_blade(s, ALPHA, Hex.offset_to_axial(8, 6))
	assert_eq(engine.apply_roll(s, _rolls(s, ALPHA, Hex.offset_to_axial(8, 6))), "")
	assert_eq(s.hero(ALPHA).hp, 8, "friend or foe, its own hero too")
	var t: GameState = _state(GameState.PHASE_PREROLL)
	var at: Vector2i = t.hero(ALPHA).hex + Hex.DIRECTIONS[1]
	_blade(t, ECHO, at)
	assert_eq(_play(t, 0, "TV-093", ALPHA), "")
	assert_eq(_choose(t, 0, Hex.to_json(at)), "")
	assert_eq(t.hero(ALPHA).hp, 8)
	assert_eq(t.hero(ALPHA).hex, at)
	assert_eq(t.hidden.size(), 0)


func test_a_mark_to_move_to_instead_of_the_throw() -> void:
	var s: GameState = _state()
	assert_eq(_play(s, 0, "TV-091", ALPHA), "")
	var first: Array = JsonUtil.as_array(JsonUtil.as_array(_ask(s)["options"])[0])
	assert_eq(_choose(s, 0, first), "")
	s.to_act = 0
	assert_eq(_play(s, 0, "TV-091", ALPHA), "")
	assert_false(JsonUtil.as_array(_ask(s)["options"]).any(func(x: Variant) -> bool: return JsonUtil.as_hex(x) == JsonUtil.as_hex(first)), "not where one of its own lies")
	var to: Array = JsonUtil.as_array(JsonUtil.as_array(_ask(s)["options"])[1])
	assert_eq(_choose(s, 0, to), "")
	assert_eq(s.hidden.size(), 1, "one per player")
	assert_true(_ability(s, "TV-091").is_empty(), "in the Preroll phase")
	s.phase = GameState.PHASE_PREROLL
	s.to_act = 0
	s.choices = {0: false, 1: true}
	assert_true(_ability(s, "TV-091").is_empty(), "it Stays: nothing to do it instead of")
	s.choices = {0: true, 1: true}
	var a: Dictionary = _ability(s, "TV-091")
	assert_eq(JsonUtil.as_int(a["index"]), -1)
	assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": ALPHA, "card": a["card"], "index": -1})), "")
	assert_eq(s.hero(ALPHA).hex, JsonUtil.as_hex(to))
	assert_eq(s.hidden.size(), 0)
	assert_true(engine.no_roll(s, s.hero(ALPHA)))


func test_balls_do_not_touch_a_mark() -> void:
	var s: GameState = _state()
	engine.hide_thing(s, "bloom", s.hero(ALPHA), "TV-091", Hex.offset_to_axial(8, 6), 1)
	assert_eq(engine.apply_roll(s, _rolls(s, ECHO, Hex.offset_to_axial(8, 6))), "")
	assert_eq(s.hero(ECHO).hp, 10)
	assert_eq(s.hidden.size(), 1)
	assert_true(engine.bloom_for(s, s.hero(ALPHA)).is_empty())


func test_the_activated_heros_player_sees_every_mine() -> void:
	var s: GameState = _state()
	s.mines = [{"id": "mine:1", "owner": 1, "kind": "bomb", "core": "x", "shown": false}]
	assert_false(engine.sees_mines(s, 0))
	s.hero(BRAVO).equipment = PackedStringArray(["TV-092"])
	assert_false(engine.sees_mines(s, 0), "not while another hero is activated")
	s.hero(ALPHA).equipment = PackedStringArray(["TV-092"])
	assert_true(engine.sees_mines(s, 0))
	assert_false(engine.sees_mines(s, 1))
	assert_true(JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), 0, catalog)["mines"])[0]).has("kind"))
	assert_false(JsonUtil.as_dict(JsonUtil.as_array(NetProtocol.redact(s.to_dict(), -1, catalog)["mines"])[0]).has("kind"))


# --- S6: a token Evolution, a copy of the hero it KO'd ---------------------------------------------

## Alpha, Iron King with 3 DMG on it, Bravo beside it with its Evolution in hand.
func _kings() -> GameState:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.active[0] = BRAVO
	_near(s, BRAVO, ALPHA, 1)
	engine._evolve(s, s.hero(ALPHA), catalog.get_card("TV-094"))
	s.hero(ALPHA).hp -= 3
	s.hero(BRAVO).hp = 2
	return s


func test_a_form_needs_the_other_king() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.active[0] = BRAVO
	_near(s, BRAVO, ALPHA, 1)
	assert_ne(_play(s, 0, "TV-095", BRAVO), "")
	assert_eq(s.player(0).energy, 10)


func test_a_token_evolution_goes_on_the_other_king() -> void:
	var s: GameState = _kings()
	assert_eq(_play(s, 0, "TV-095", BRAVO), "")
	assert_eq(s.hero(BRAVO).hp, 10, "healed to full")
	assert_eq(engine.hero_name(s.hero(ALPHA)), "Alpha, Last Form")
	assert_eq(s.hero(ALPHA).evolutions, PackedStringArray(["TV-094", "TV-095-1"]))
	assert_eq(s.hero(ALPHA).hp, 7, "the DMG it had taken stays")
	engine.hero_damage(s, s.hero(ALPHA), 20)
	assert_true(s.hero(ALPHA).is_ko())
	assert_true(s.player(0).graveyard.has("TV-094"))
	assert_false(s.player(0).graveyard.has("TV-095-1"), "a token goes nowhere")


func test_it_becomes_a_copy_of_the_hero_it_kos() -> void:
	var s: GameState = _kings()
	assert_eq(_play(s, 0, "TV-095", BRAVO), "")
	var h: HeroState = s.hero(ALPHA)
	h.equipment = PackedStringArray(["TV-098"])
	var foe: CardDef = engine.stat_card(s.hero(ECHO))
	engine.hero_damage(s, s.hero(FOXTROT), 2, false, ALPHA)
	engine._continue(s)
	assert_eq(h.copy_card, "", "hurt, not KO'd")
	engine.hero_damage(s, s.hero(ECHO), 20, false, ALPHA)
	engine._continue(s)
	assert_eq(h.copy_card, foe.id)
	assert_eq(engine.hero_name(h), foe.name)
	assert_eq(engine.ability_card(s, h).effects.size(), foe.effects.size())
	assert_eq(engine.max_hp(s, h), foe.hp)
	assert_eq(h.hp, foe.hp - 3)
	assert_eq(engine.stat(s, h, "pwr"), foe.pwr + 1000)
	assert_eq(engine.tags_now(s, h), PackedStringArray(["Shade", "Dark Tag"]), "its only tags")
	assert_eq(h.equipment.size(), 1)
	assert_eq(foe.traits, engine.catalog.get_card(foe.id).traits, "the card itself is untouched")
	var back: HeroState = HeroState.from_dict(h.to_dict())
	assert_eq(engine.stat_card(back).name, foe.name)
	assert_eq(back.copy_tags, h.copy_tags)
	# KO'd, it is itself again.
	engine.hero_damage(s, h, 30)
	assert_eq(h.copy_card, "")
	assert_eq(engine.hero_name(h), "Alpha")


func test_a_combo_with_the_hero_gives_more() -> void:
	var s: GameState = _kings()
	assert_eq(_play(s, 0, "TV-095", BRAVO), "")
	s.player(0).assists = PackedStringArray(["TV-085", "TV-086"])
	s.to_act = 0
	var pwr: int = engine.stat(s, s.hero(BRAVO), "pwr")
	var dmg: int = engine.stat(s, s.hero(BRAVO), "dmg")
	assert_eq(engine.apply(s, Move.make(Move.TABLE_COMBO, 0, {"combo": "TV-096", "hero": BRAVO})), "")
	engine._set_phase(s, GameState.PHASE_POSTROLL)
	assert_eq(engine.stat(s, s.hero(BRAVO), "pwr"), pwr + 3000)
	assert_eq(engine.stat(s, s.hero(BRAVO), "dmg"), dmg + 2)


# --- What a hero does as it falls ---

func test_a_ko_d_loser_still_hits_everybody_that_was_in_its_range() -> void:
	var s: GameState = _state()
	_battle(s)
	_near(s, BRAVO, ALPHA, 2, engine.stat(s, s.hero(ALPHA), "rng"))
	_near(s, FOXTROT, ALPHA, 3, engine.stat(s, s.hero(ALPHA), "rng") + 1)
	var hp: Dictionary = {}
	for h: HeroState in s.heroes:
		hp[h.id] = h.hp
	s.hero(ALPHA).hp = 1
	assert_eq(_play(s, 0, "TV-100", ALPHA), "")
	_stronger(s, ECHO, 30000)
	_fight(s)
	assert_true(s.hero(ALPHA).is_ko())
	assert_eq(s.hero(ECHO).hp, JsonUtil.as_int(hp[ECHO]) - 3)
	assert_eq(s.hero(BRAVO).hp, JsonUtil.as_int(hp[BRAVO]) - 3, "friends too")
	assert_eq(s.hero(FOXTROT).hp, JsonUtil.as_int(hp[FOXTROT]), "out of its range")


func test_a_loser_that_lives_or_a_winner_keeps_quiet() -> void:
	for wins: bool in [true, false]:
		var s: GameState = _state()
		_battle(s)
		assert_eq(_play(s, 0, "TV-100", ALPHA), "")
		_stronger(s, ALPHA if wins else ECHO, 30000)
		_fight(s)
		assert_eq(_events(s, "triggered").filter(func(e: Dictionary) -> bool: return str(e.get("card", "")) == "TV-100").size(), 0)


# --- What was answered on 2026-12-29 ------------------------------------------------------------

func _give_core(s: GameState, h: HeroState) -> void:
	var c := CoreState.new()
	c.id = "g%d" % s.cores.size()
	c.place = CoreState.ON_HERO
	c.holder = h.id
	s.cores.append(c)
	h.cores.append(c.id)


func test_a_hero_that_takes_no_dmg_cannot_pay_with_it() -> void:
	var s: GameState = _state()
	_battle(s)
	assert_eq(_play(s, 0, "TV-034", ALPHA), "")
	var had: int = s.player(0).energy
	assert_ne(_play(s, 0, "TV-101", ALPHA), "")
	assert_eq(s.player(0).energy, had, "nothing was paid")
	s.hero(ALPHA).statuses.erase("no_dmg")
	var hp: int = s.hero(ALPHA).hp
	assert_eq(_play(s, 0, "TV-101", ALPHA), "")
	assert_eq(s.hero(ALPHA).hp, hp - 2)


func test_the_hand_pays_a_cost_whatever_the_hp() -> void:
	var s: GameState = _state()
	_battle(s)
	var h: HeroState = s.hero(ALPHA)
	h.evolutions = PackedStringArray(["TV-073"])
	h.hp = 1
	_hand(s, 0, ["TX-010"])
	assert_ne(_play(s, 0, "TV-101", ALPHA), "", "one other card is not two")
	_hand(s, 0, ["TX-010", "TX-010"])
	assert_eq(_play(s, 0, "TV-101", ALPHA), "")
	assert_eq(h.hp, 1)
	assert_eq(s.player(0).hand.size(), 0)


func test_an_ability_with_no_phase_works_in_each_once_a_turn() -> void:
	for phase: String in [GameState.PHASE_PREROLL, GameState.PHASE_POSTROLL]:
		var s: GameState = _state(phase)
		var h: HeroState = s.hero(ALPHA)
		h.equipment = PackedStringArray(["TV-102"])
		var mine: Callable = func() -> Array: return engine.fx.usable_abilities(s, 0).filter(func(x: Dictionary) -> bool: return str(x["card"]) == "TV-102")
		_hand(s, 0, ["TV-103", "TV-104"])
		assert_eq(JsonUtil.as_array(mine.call()).size(), 0, "no Core to give")
		_give_core(s, h)
		assert_eq(JsonUtil.as_array(mine.call()).size(), 1, phase)
		var energy: int = s.player(0).energy
		assert_eq(engine.apply(s, Move.make(Move.USE_ABILITY, 0, {"hero": ALPHA, "card": "TV-102", "index": 0})), "")
		if not s.pending.is_empty() and str(s.pending[0].get("kind", "")) == "card":
			_choose(s, 0, _ask(s)["options"][0])
		var gone: String = "TV-103" if phase == GameState.PHASE_PREROLL else "TV-104"
		assert_true(s.player(0).graveyard.has(gone), "the card of that phase")
		assert_eq(s.player(0).energy, energy)
		_give_core(s, h)
		_hand(s, 0, ["TV-103", "TV-104"])
		assert_eq(JsonUtil.as_array(mine.call()).size(), 0, "once a turn")
	assert_null(FxEffect.parse_line("ANYTIME: DRAW ME 1"))


func test_the_player_picks_which_undone_card() -> void:
	var s: GameState = _state()
	_battle(s)
	_hand(s, 0, ["TX-010"])
	assert_eq(_play(s, 0, "TV-008", ALPHA), "")
	assert_eq(_play(s, 0, "TV-101", ALPHA), "")
	_undo(s, 0)
	_undo(s, 1)
	var base: int = engine.stat(s, s.hero(ALPHA), "pwr")
	assert_eq(_play(s, 0, "TV-052", ALPHA), "")
	if str(_ask(s).get("prompt", "")) != "Which card's bonuses":
		assert_eq(_choose(s, 0, "TX-010"), "")
	assert_eq(JsonUtil.as_array(_ask(s)["options"]), ["TV-101", "TV-008"])
	assert_eq(_choose(s, 0, "TV-008"), "")
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), base + 2000)


func test_the_colour_of_equipment_from_the_graveyard() -> void:
	var s: GameState = _state(GameState.PHASE_PREROLL)
	s.player(0).graveyard = PackedStringArray(["TV-106"])
	assert_ne(_play(s, 0, "TV-043", ALPHA), "", "a red hero, a blue plate")
	s.player(0).graveyard = PackedStringArray(["TV-106", "TV-035"])
	assert_eq(_play(s, 0, "TV-043", ALPHA), "")
	assert_eq(s.hero(ALPHA).equipment, PackedStringArray(["TV-035"]))


func test_only_the_named_hero_s_ko_searches() -> void:
	for by: String in [ALPHA, BRAVO, ""]:
		var s: GameState = _state()
		_battle(s)
		s.player(0).deck = PackedStringArray(["TX-010", "TA-012"])
		assert_eq(_play(s, 0, "TV-105", ALPHA), "")
		engine.ko_hero(s, s.hero(ECHO), by)
		engine.fx.fire_triggers(s)
		assert_eq(_ask(s).has("why") if not s.pending.is_empty() else false, by == ALPHA, by)


func test_a_bonus_for_an_ally_is_never_for_the_hero_itself() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO]))
	for id: String in [ALPHA, BRAVO]:
		s.hero(id).equipment = PackedStringArray(["TV-112"])
	var a: int = engine.stat(s, s.hero(ALPHA), "pwr")
	var b: int = engine.stat(s, s.hero(BRAVO), "pwr")
	assert_eq(_play(s, 0, "TV-108", ALPHA), "")
	assert_true(s.pending.is_empty(), "one Ally with the tag: nothing to ask")
	assert_eq([engine.stat(s, s.hero(ALPHA), "pwr"), engine.stat(s, s.hero(BRAVO), "pwr")], [a, b + 5000])


func test_an_enemy_in_range_is_hit_outside_the_battle_too() -> void:
	var s: GameState = _state()
	_battle(s)
	var far: HeroState = _near(s, "p1:TB-002", ALPHA, 3, 1)
	var hp: int = far.hp
	assert_eq(_play(s, 0, "TV-109", ALPHA), "")
	_stronger(s, ECHO)
	_hand(s, 0, [])
	_fight(s, "p1:TB-002")
	assert_eq(far.hp, hp - 2, "it stood in range and was not in the battle")


func test_the_loser_s_card_hits_before_the_loser_flies() -> void:
	for two: bool in [false, true]:
		var s: GameState = _state()
		_battle(s)
		if two:
			_near(s, "p1:TB-002", ALPHA, 2, 1)
		assert_eq(_play(s, 0, "TV-109", ALPHA), "")
		_stronger(s, ECHO)
		_hand(s, 0, [])
		s.settings.knockback = "grid"
		_until_hit(s)
		var from: Vector2i = s.hero(ALPHA).hex
		assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, 0, {"target": ALPHA, "cards": []})), "")
		if two:
			assert_eq(s.hero(ALPHA).hex, from, "asked whom it hits before it flies")
			s = GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict()))))
			assert_eq(_choose(s, 0, "p1:TB-002"), "")
		assert_ne(s.hero(ALPHA).hex, from, "and then it flies")
		var order: Array = s.log.filter(func(e: Dictionary) -> bool: return ["damage", "knockback"].has(str(e.get("type", "")))).map(func(e: Dictionary) -> String: return str(e["type"]))
		assert_eq(order, ["damage", "damage", "knockback"])


func test_hp_set_at_the_end_of_the_turn_counts_as_lost() -> void:
	var s: GameState = _state()
	_battle(s)
	var a: HeroState = s.hero(ALPHA)
	a.lost = 0
	var hp: int = a.hp
	assert_eq(_play(s, 0, "TV-110", ALPHA), "")
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq([a.hp, a.lost], [1, hp - 1])


func test_a_nap_given_in_range_lasts_out_of_range() -> void:
	var s: GameState = _state(GameState.PHASE_POSTROLL)
	var b: HeroState = _near(s, BRAVO, ALPHA, 1, 7)
	b.hp = 3
	assert_ne(_play(s, 0, "TV-111", ALPHA), "", "no Ally in range")
	_near(s, BRAVO, ALPHA, 1, 1)
	assert_eq(_play(s, 0, "TV-111", ALPHA), "")
	_near(s, BRAVO, ALPHA, 1, 7)
	engine._set_phase(s, GameState.PHASE_END)
	assert_eq(b.hp, 5)


## "If you win this Battle, an Enemy in this Battle …" from a winner that cannot reach it (Marko 2026-12-30).
func test_a_win_out_of_reach_has_no_effect_on_the_enemy() -> void:
	for far: bool in [false, true]:
		for card: String in ["TV-113", "TV-114"]:
			var s: GameState = _state()
			_battle(s)
			assert_eq(_play(s, 0, card, ALPHA), "")
			_stronger(s, ALPHA)
			if far:
				s.hero(ALPHA).turn_bonus["rng"] = -9
			_hand(s, 1, [])
			_fight(s)
			assert_eq(s.hero(ECHO).has_status("stun" if card == "TV-113" else "no_roll"), not far, "%s, far %s" % [card, far])
			assert_eq(_events(s, "fx_missed").size(), 1 if far else 0)


func test_only_the_enemies_the_card_s_hero_reaches_are_on_offer() -> void:
	var s: GameState = _state()
	_battle(s, PackedStringArray([BRAVO, FOXTROT]))
	assert_eq(_play(s, 0, "TV-113", ALPHA), "")
	_stronger(s, ALPHA)
	s.hero(ALPHA).turn_bonus["rng"] = 1 - engine.stat(s, s.hero(ALPHA), "rng")
	s.hero(FOXTROT).hex = s.hero(ALPHA).hex + Hex.DIRECTIONS[2] * 3
	_hand(s, 1, [])
	_fight(s)
	assert_eq([s.hero(ECHO).has_status("stun"), s.hero(FOXTROT).has_status("stun")], [true, false])


func test_a_combo_reaches_as_far_as_any_of_its_side_and_the_winner_s_pick_needs_reach_too() -> void:
	for far: bool in [false, true]:
		var s: GameState = _state()
		_battle(s, PackedStringArray([BRAVO]))
		s.battles[0]["winner_team"] = 0
		s.hero(ALPHA).turn_bonus["rng"] = -9
		_near(s, BRAVO, ECHO, 1)
		if far:
			s.hero(BRAVO).turn_bonus["rng"] = -9
		s.deferred = [{"player": 0, "hero": ALPHA, "fx": "BATTLE IF WIN: KO ENEMY", "ctx": {"player": 0, "hero": ALPHA, "card": "TV-096"}}]
		engine.fx.on_battle_done(s, engine._battle_side(s, s.battles[0], true), engine._battle_heroes(s, s.battles[0]))
		assert_eq(s.hero(ECHO).is_ko(), not far)
		var t: GameState = _state()
		_battle(t)
		t.battles[0]["winner_team"] = 1
		if far:
			t.hero(ECHO).turn_bonus["rng"] = -9
		t.deferred = [{"player": 0, "hero": ALPHA, "fx": "BATTLE IF LOSE: KO ALL_FRIENDLY_IN_BATTLE PICK BY_OPP", "ctx": {"player": 0, "hero": ALPHA, "card": "TV-096"}}]
		engine.fx.on_battle_done(t, engine._battle_side(t, t.battles[0], true), engine._battle_heroes(t, t.battles[0]))
		assert_eq(t.hero(ALPHA).is_ko(), not far)


func test_a_bonus_for_being_three_points_behind() -> void:
	var s: GameState = _state()
	s.settings.win_rule = MatchSettings.WIN_POINTS
	var base: int = engine.stat(s, s.hero(ALPHA), "pwr")
	s.player(0).assists.append("TV-115")
	s.points = [{"turn": 1, "team": 1, "amount": 2, "by": "ko"}]
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), base)
	s.points.append({"turn": 1, "team": 1, "amount": 1, "by": "ring_out"})
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), base + 2000)
	s.points.append({"turn": 2, "team": 0, "amount": 1, "by": "ring_out"})
	assert_eq(engine.stat(s, s.hero(ALPHA), "pwr"), base)
	# CLASSIC: one claimed stage more.
	var t: GameState = _state()
	t.settings.win_rule = "classic"
	t.player(0).assists.append("TV-115")
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), base)
	_stage(t, "TS-003", Hex.offset_to_axial(2, 2)).claimed_by = 1
	assert_eq(engine.stat(t, t.hero(ALPHA), "pwr"), base + 2000)


## The form a card brings (FORM_ON) is in no deck: a record without it played the match again without the change, and a
## match carried on from it could not make it (2026-12-30).
func test_a_record_keeps_the_form_a_card_brings() -> void:
	assert_eq(Array(catalog.get_card("TV-095").tokens_made()), ["TV-095-1"])
	var used: Dictionary = MatchRecorder._used_cards(catalog, [{"heroes": ["TA-001"], "cards": {"TV-095": 1}}])
	assert_true(used.has("TV-095-1"))
