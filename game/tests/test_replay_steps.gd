extends GutTest
## Watching a replay: the phases of a record played again move by move (ReplaySteps).

var catalog: CardCatalog
var engine: RulesEngine


func before_all() -> void:
	catalog = CardCatalog.from_json_text(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))
	engine = RulesEngine.new(catalog)


## A match up to the postroll phase, through a file's worth of JSON as a saved replay is.
func _record() -> MatchRecord:
	var cores: Array = ["CR0-001", "CR0-002", "CR0-003", "CR0-004", "CR0-005", "CR0-006"]
	var decks: Array = [
		{"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 20, "TA-012": 2, "TA-040": 4}, "stages": ["TS-001", "TS-002", "TS-003"], "cores": cores},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-011": 20}, "stages": ["TS-004", "TS-005", "TS-006"], "cores": cores},
	]
	var settings := MatchSettings.new()
	settings.manual_setup = false
	var rec: MatchRecorder = MatchRecorder.start(engine, settings, decks, 7, [{"name": "A"}, {"name": "B"}], "0.1.0")
	# One hand is thrown back: the new one comes from the random state the record keeps.
	rec.apply(Move.make(Move.MULLIGAN, 0, {"keep": false}))
	rec.apply(Move.make(Move.MULLIGAN, 1, {"keep": true}))
	rec.apply(Move.make(Move.SELECT, 0, {"hero": "p0:TA-001", "roll": true}))
	rec.apply(Move.make(Move.SELECT, 1, {"hero": "p1:TB-001", "roll": true}))
	while not rec.state.round_over:
		rec.apply(Move.make(Move.PASS, rec.state.to_act))
	rec.apply(Move.make(Move.AIM, 0, {"dir": [0, -1], "power": 1.0}))
	rec.apply(Move.make(Move.AIM, 1, {"dir": [0, 1], "power": 1.0}))
	assert_true(rec.state.awaiting_roll)
	var o := RollOutcome.new()
	var i: int = 0
	for id: String in ["p0:TA-001", "p1:TB-001"]:
		var r := RollResult.new()
		r.ball_id = id
		r.thrown = true
		r.end_hex = Vector2i(5 + i * 4, 7)
		r.end_area = BallWorld.Area.MAP
		r.path = PackedVector3Array([Vector3.ZERO, Vector3(1, 0, 1)])
		o.results.append(r)
		i += 1
	assert_eq(rec.apply_roll(o), "")
	# Nobody adds anything to the roll: on to the next phase.
	for slot: int in [0, 1, 0, 1]:
		if rec.state.phase == GameState.PHASE_ROLL:
			rec.apply(Move.make(Move.PASS, slot))
	return MatchRecord.from_dict(JsonUtil.parse_record(JSON.stringify(rec.record.to_dict())))


func test_every_phase_plays_again_as_it_was() -> void:
	var rec: MatchRecord = _record()
	var rolls: int = 0
	for i: int in rec.frame_count() - 1:
		var steps: ReplaySteps = ReplaySteps.of(engine, rec, i)
		var n: int = 0
		assert_false(steps.begun())
		while not steps.next().is_empty():
			rolls += 1 if steps.next() == ReplaySteps.ROLL else 0
			steps.advance()
			n += 1
		assert_eq(steps.refused, "", str(rec.frames[i]["phase"]))
		assert_eq(steps.differs(), "", str(rec.frames[i]["phase"]))
		assert_eq(n, JsonUtil.as_array(rec.frames[i]["moves"]).size() + JsonUtil.as_array(rec.frames[i]["rolls"]).size())
		assert_eq(steps.state.phase, str(rec.frames[i + 1]["phase"]))
	assert_eq(rolls, 1, "the throw is a step of its own")


## Watching a phase leaves the record as it was: the second time it plays the same (a battle fought once came back
## as fought, and the cards of it were refused).
func test_the_record_stays_as_it_was() -> void:
	var rec: MatchRecord = _record()
	var battles: Array = [{"a": "p0:TA-001", "b": "p1:TB-001", "resolved": false}]
	JsonUtil.as_dict(rec.frames[0]["state"])["battles"] = battles
	var before: String = JSON.stringify(rec.to_dict())
	rec.state_at(0).battles[0]["resolved"] = true
	for i: int in rec.frame_count() - 1:
		var steps: ReplaySteps = ReplaySteps.of(engine, rec, i)
		while not steps.next().is_empty():
			steps.advance()
	assert_eq(JSON.stringify(rec.to_dict()), before)


## An old record may hold a move today's rules refuse: what is left of the phase is skipped (its throws are still
## shown) and the next phase is the recorded one.
func test_a_refused_move_goes_to_the_recorded_state() -> void:
	var rec: MatchRecord = _record()
	var at: int = -1
	for i: int in rec.frame_count():
		if not JsonUtil.as_array(rec.frames[i]["rolls"]).is_empty():
			at = i
	JsonUtil.as_array(rec.frames[at]["moves"]).push_front(Move.make(Move.SELECT, 0, {"hero": "nobody"}).to_dict())
	var steps: ReplaySteps = ReplaySteps.of(engine, rec, at)
	steps.advance()
	assert_ne(steps.refused, "")
	assert_eq(steps.next(), ReplaySteps.ROLL)
	steps.advance()
	assert_eq(steps.next(), "")
	assert_eq(steps.state.phase, str(JsonUtil.as_dict(rec.frames[at + 1]["state"])["phase"]))


## JSON reads numbers as floats: the random state lost its last digits, and a match carried on from its record drew
## other cards.
func test_the_random_state_survives_a_file() -> void:
	assert_eq(JsonUtil.as_int(JsonUtil.parse_record('{"a":{"rng_state":-8167762861771682513}}')["a"]["rng_state"]), -8167762861771682513)
	var s := GameState.new()
	s.rng_state = 8460356942056923137
	assert_eq(GameState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(s.to_dict())))).rng_state, 8460356942056923137)
