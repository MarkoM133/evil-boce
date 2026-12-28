extends GutTest
## The match on points (MatchSettings.WIN_POINTS, 2026-12-28): what the JSON scenarios leave out. Who scores for a KO,
## a ring-out and a KO at once, the setting for the cards a ring-out costs, and the answers the bot and the move
## timer give when a ring-out's point is asked about.

const FIXTURE: String = "res://tests/fixtures/cards.json"

var engine: RulesEngine
var state: GameState


func before_each() -> void:
	engine = RulesEngine.new(CardCatalog.from_json_text(FileAccess.get_file_as_string(FIXTURE)))
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.win_rule = MatchSettings.WIN_POINTS
	var cards: Dictionary = {"TX-010": 20, "TX-011": 20}
	state = engine.start_match(settings, [
		{"heroes": ["TA-001", "TA-002", "TA-003"], "cards": cards, "stages": ["TS-001", "TS-002", "TS-003"], "cores": []},
		{"heroes": ["TB-001", "TB-002", "TB-003"], "cards": cards, "stages": ["TS-004", "TS-005", "TS-006"], "cores": []},
	], 1)
	for slot: int in 2:
		assert_eq(engine.apply(state, Move.make(Move.MULLIGAN, slot, {"keep": true})), "")
	for id: String in ["p0:TA-001", "p1:TB-001"]:
		state.hero(id).zone = HeroState.ZONE_MAP
	state.hero("p0:TA-001").hex = Vector2i(4, 10)
	state.hero("p1:TB-001").hex = Vector2i(4, 5)


func test_standard_plays_for_points_and_old_records_stay_classic() -> void:
	assert_true(MatchSettings.standard().points(), "Standard is a match on points")
	assert_false(MatchSettings.new().points(), "settings without the key keep the classic win")
	assert_false(MatchSettings.from_dict({}).points(), "an old save or replay")
	var back: MatchSettings = MatchSettings.from_dict(MatchSettings.standard().to_dict())
	assert_true(back.points())
	assert_eq(back.points_to_win, 9)
	assert_eq(back.ring_out_cards, 3)


func test_a_ko_scores_for_the_other_side_whoever_did_it() -> void:
	# Its own player's doing (a card that costs the hero its life).
	engine.ko_hero(state, state.hero("p0:TA-001"), "p0:TA-001")
	assert_eq(state.points_of(1), MatchSettings.POINTS_KO)
	assert_eq(state.points_of(0), 0)
	# Nobody's doing (a mine).
	engine.hero_damage(state, state.hero("p1:TB-001"), 99, true, "mine")
	assert_eq(state.points_of(0), MatchSettings.POINTS_KO)
	assert_false(state.is_over(), "nobody is out of the match with every hero down")


func test_ring_out_and_ko_at_once_is_only_the_ko() -> void:
	var h: HeroState = state.hero("p1:TB-001")
	engine.ring_out(state, h, "knockback", 0)
	assert_eq(str(state.pending[0].get("type", "")), RulesEngine.DECISION_RING_OUT)
	# A mine it set off in the same roll does its DMG once every ball lies still.
	engine.hero_damage(state, h, 99, true, "mine")
	assert_true(h.is_ko())
	assert_eq(state.pending.size(), 0, "the ring-out's point is no longer asked about")
	assert_eq(state.points_of(0), MatchSettings.POINTS_KO, "only the KO counts")


func test_no_cards_setting_scores_at_once() -> void:
	state.settings.ring_out_cards = 0
	engine.ring_out(state, state.hero("p1:TB-001"), "knockback", 0)
	assert_eq(state.pending.size(), 0)
	assert_eq(state.points_of(0), MatchSettings.POINTS_RING_OUT)
	assert_eq(state.hero("p1:TB-001").hp, 10, "a ring-out on points costs no DMG")


func test_points_are_final_when_one_side_leads() -> void:
	state.points.append({"turn": 1, "team": 0, "amount": 9, "by": "stage"})
	state.points.append({"turn": 1, "team": 1, "amount": 10, "by": "stage"})
	engine._check_points(state)
	assert_true(state.is_over())
	assert_eq(state.winner, 1, "both over 9: the one with more")
	assert_eq(state.result, "points")


func test_timeout_lets_the_point_go() -> void:
	state.player(1).hand = PackedStringArray(["TX-010", "TX-010", "TX-011"])
	engine.ring_out(state, state.hero("p1:TB-001"), "knockback", 0)
	var rng := RandomNumberGenerator.new()
	assert_eq(MatchClock.waiting_on(engine, state), PackedInt32Array([1]))
	var m: Move = MatchClock.timeout_move(engine, state, 1, rng)
	assert_not_null(m)
	assert_eq(engine.apply(state, m), "")
	assert_eq(state.player(1).hand.size(), 3, "no card leaves the hand unasked")
	assert_eq(state.points_of(0), MatchSettings.POINTS_RING_OUT)


func test_bot_buys_off_the_point_that_would_lose_the_match() -> void:
	state.player(1).hand = PackedStringArray(["TX-010", "TX-010", "TX-011", "TX-011"])
	state.points.append({"turn": 1, "team": 0, "amount": 8, "by": "stage"})
	engine.ring_out(state, state.hero("p1:TB-001"), "knockback", 0)
	for level: Bot.Level in [Bot.Level.EASY, Bot.Level.HARD]:
		var bot := Bot.new(7, level)
		var s: GameState = GameState.from_dict(state.to_dict())
		var positions: Dictionary[String, Vector2] = {}
		var m: Move = bot.next_move(engine, s, 1, positions, PhysicsTuning.load_default())
		assert_not_null(m)
		assert_eq(engine.apply(s, m), "", "the bot's answer is legal")
		assert_eq(s.points_of(0), 8, "it paid: the point would have ended the match")
		assert_eq(s.player(1).hand.size(), 1)
		assert_false(s.is_over())


func test_bot_with_a_short_hand_lets_it_go() -> void:
	state.player(1).hand = PackedStringArray(["TX-010"])
	engine.ring_out(state, state.hero("p1:TB-001"), "knockback", 0)
	var bot := Bot.new(7, Bot.Level.HARD)
	var positions: Dictionary[String, Vector2] = {}
	var m: Move = bot.next_move(engine, state, 1, positions, PhysicsTuning.load_default())
	assert_not_null(m)
	assert_eq(engine.apply(state, m), "")
	assert_eq(state.points_of(0), MatchSettings.POINTS_RING_OUT)
