extends GutTest
## Bots with spent cores (GDD 10a): a core goes where it turns a battle, is kept where it does nothing, and another
## throw is taken by a ball that stopped nowhere.

const MINE: String = "p0:TA-001"    # 2000 PWR, 3 RNG
const THEIRS: String = "p1:TB-002"  # 2500 PWR

var catalog: CardCatalog
var engine: RulesEngine


func before_all() -> void:
	catalog = CardCatalog.from_json_text(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))
	engine = RulesEngine.new(catalog)


## A battle of MINE against THEIRS, 2000 against 2500, player 0 to act with no cards and one core of `kind`.
func _battle(kind: String) -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.core_rules = MatchSettings.CORES_SPENT
	settings.core_mines = false
	var s: GameState = engine.start_match(settings, [
		{"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	], 1)
	for p: PlayerState in s.players:
		p.mulligan_done = true
		p.hand = PackedStringArray()
	s.turn = 2
	s.active = {0: MINE, 1: THEIRS}
	for q: Array in [[MINE, Vector2i(4, 8)], [THEIRS, Vector2i(6, 8)]]:
		var id: String = q[0]
		s.hero(id).zone = HeroState.ZONE_MAP
		s.hero(id).hex = q[1]
	var c := CoreState.new()
	c.id = "core:t"
	c.kind = kind
	c.owner = -1
	c.place = CoreState.ON_HERO
	c.holder = MINE
	c.face_up = true
	s.cores.append(c)
	s.hero(MINE).cores.append(c.id)
	s.phase = GameState.PHASE_BATTLE
	s.battles = [{"heroes": [MINE, THEIRS], "winner_team": -1, "resolved": false}]
	s.battle_index = 0
	s.to_act = 0
	s.pending.clear()
	return s


func _move(s: GameState, level: Bot.Level) -> Move:
	var positions: Dictionary[String, Vector2] = {}
	return Bot.new(7, level).next_move(engine, s, 0, positions, PhysicsTuning.load_default())


func test_a_power_core_turns_a_battle_the_bot_is_losing() -> void:
	for level: Bot.Level in [Bot.Level.EASY, Bot.Level.HARD] as Array[Bot.Level]:
		var s: GameState = _battle("pwr")
		var m: Move = _move(s, level)
		assert_eq(m.type, Move.SPEND_CORE)
		assert_eq(engine.apply(s, m), "")


func test_a_special_core_is_not_spent_where_the_rules_refuse_it() -> void:
	assert_eq(_move(_battle("wave"), Bot.Level.HARD).type, Move.PASS)


func test_a_stat_core_is_kept_where_nothing_is_fought() -> void:
	var s: GameState = _battle("pwr")
	s.phase = GameState.PHASE_POSTROLL
	s.battles.clear()
	s.battle_index = -1
	assert_eq(_move(s, Bot.Level.HARD).type, Move.PASS)


func test_a_ball_that_stopped_nowhere_is_thrown_again() -> void:
	for far: bool in [true, false] as Array[bool]:
		var s: GameState = _battle("again")
		s.phase = GameState.PHASE_ROLL
		s.battles.clear()
		s.battle_index = -1
		if far:
			s.hero(THEIRS).hex = Vector2i(4, 0)
		s.pending = [{"type": RulesEngine.DECISION_ROLL_OFFER, "player": 0, "hero": MINE, "at": 0, "abilities": [], "cards": [], "cores": ["core:t"]}]
		assert_eq(_move(s, Bot.Level.EASY).type, Move.SPEND_CORE if far else Move.PASS)


func test_the_bot_picks_the_core_that_falls_off_whom_it_beat() -> void:
	for level: Bot.Level in [Bot.Level.EASY, Bot.Level.HARD] as Array[Bot.Level]:
		var s: GameState = _battle("pwr")
		var carried: Array[String] = []
		for kind: String in ["en", "dmg"]:
			var c := CoreState.new()
			c.id = "core:" + kind
			c.kind = kind
			c.owner = -1
			c.place = CoreState.ON_HERO
			c.holder = THEIRS
			c.face_up = true
			s.cores.append(c)
			s.hero(THEIRS).cores.append(c.id)
			carried.append(c.id)
		s.pending = [{"type": RulesEngine.DECISION_DROP_CORE, "player": 0, "battle": 0, "options": carried}]
		var m: Move = _move(s, level)
		assert_not_null(m, "a match against a bot stood still here")
		assert_eq(m.type, Move.CHOOSE)
		if level == Bot.Level.HARD:
			assert_eq(str(m.data["value"]), "core:dmg", "the one that would hurt it most")
		assert_eq(engine.apply(s, m), "")
