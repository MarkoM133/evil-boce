extends GutTest
## A ghost ball (GDD 10, DQ2; Marko 2026-12-05 and 2026-12-09): this turn the hero's ball, when it is thrown, passes
## through the other balls and the walls and picks up no cores. It stops as any ball does; on a taken hex or in a
## wall it sits on the nearest free hex.

const ALPHA: String = "p0:TA-001"
const ECHO: String = "p1:TB-001"

const CARDS: Array = [
	{"id": "TZ-001", "name": "Shimmer", "type": "Action", "color": "Red", "cost": 1, "traits": ["General"], "fx": "PREROLL: STATUS SELF GHOST TURN"},
]

var catalog: CardCatalog
var engine: RulesEngine
var tuning: PhysicsTuning


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(CARDS)
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)
	tuning = PhysicsTuning.load_default()


# --- the rules ------------------------------------------------------------------------------------

## Alpha and Echo on the map, both to be thrown, the engine waiting for the roll; Alpha's player has played the card.
func _rolling() -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	var cards: Dictionary = {"TX-010": 40}
	var s: GameState = engine.start_match(settings, [
		{"heroes": ["TA-001", "TA-002", "TA-003"], "cards": cards, "stages": [], "cores": []},
		{"heroes": ["TB-001", "TB-002", "TB-003"], "cards": cards, "stages": [], "cores": []},
	], 3)
	var a: HeroState = s.hero(ALPHA)
	a.zone = HeroState.ZONE_MAP
	a.hex = Hex.offset_to_axial(8, 10)
	var e: HeroState = s.hero(ECHO)
	e.zone = HeroState.ZONE_MAP
	e.hex = Hex.offset_to_axial(8, 4)
	s.active = {0: ALPHA, 1: ECHO}
	s.choices = {0: true, 1: true}
	s.phase = GameState.PHASE_PREROLL
	s.to_act = 0
	s.round_over = false
	s.passed = PackedInt32Array()
	s.player(0).energy = 5
	s.player(0).hand.append("TZ-001")
	assert_eq(engine.apply(s, Move.make(Move.PLAY_CARD, 0, {"card": "TZ-001"})), "")
	s.phase = GameState.PHASE_ROLL
	s.aims = {0: {"dir": [0.0, -1.0], "power": 0.5}, 1: {"skip": true}}
	s.awaiting_roll = true
	return s


func _result(id: String, end_hex: Vector2i, thrown: bool = true) -> RollResult:
	var r := RollResult.new()
	r.ball_id = id
	r.thrown = thrown
	r.end_area = BallWorld.Area.MAP
	r.end_hex = end_hex
	return r


func test_the_card_reads_and_marks_the_hero_for_the_turn() -> void:
	assert_eq(catalog.get_card("TZ-001").unparsed.size(), 0)
	# The sentence is read from the card's text too.
	var worded: CardDef = CardDef.from_card({"id": "TZ-002", "name": "Shimmer", "type": "Action", "color": "Red", "cost": 1,
		"text": "Preroll Phase: This turn, when your Hero Rolls, their ball passes through other balls and Walls and doesn't pick up Cores."})
	assert_eq(worded.fx, "PREROLL: STATUS SELF GHOST TURN")
	assert_eq(worded.unparsed.size(), 0, ", ".join(worded.unparsed))
	var s: GameState = _rolling()
	assert_true(engine.ghost_roll(s, s.hero(ALPHA)))
	assert_false(engine.ghost_roll(s, s.hero(ECHO)))
	var saved: GameState = GameState.from_dict(s.to_dict())
	assert_true(engine.ghost_roll(saved, saved.hero(ALPHA)), "kept in a saved game")
	s.reset_turn_data()
	engine._end_phase(s)
	assert_false(engine.ghost_roll(s, s.hero(ALPHA)), "this turn only")


func test_a_ghost_ball_that_stops_on_a_taken_hex_sits_on_the_nearest_free_one() -> void:
	var s: GameState = _rolling()
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = s.hero(ECHO)
	var o := RollOutcome.new()
	o.thrower = ALPHA
	# The ghost's result comes first, as the sim gives it: it is still put down last.
	o.add(_result(ALPHA, e.hex))
	assert_eq(engine.apply_roll(s, o), "")
	assert_eq(e.hex, Hex.offset_to_axial(8, 4), "the hero it stopped inside stays")
	assert_eq(Hex.distance(a.hex, e.hex), 1, "next to it")
	assert_true(s.is_free(a.hex, a.big, a))
	# A hero that moved off the hex in the same roll has left it free.
	var t: GameState = _rolling()
	t.aims = {0: {"dir": [0.0, -1.0], "power": 0.5}, 1: {"dir": [1.0, 0.0], "power": 0.5}}
	var te: HeroState = t.hero(ECHO)
	var was: Vector2i = te.hex
	var p := RollOutcome.new()
	p.add(_result(ALPHA, was))
	p.add(_result(ECHO, was + Hex.DIRECTIONS[0] * 3))
	assert_eq(engine.apply_roll(t, p), "")
	assert_eq(t.hero(ALPHA).hex, was)
	# In a wall: out of it.
	var u: GameState = _rolling()
	var wall := WallState.new()
	wall.id = "wall:test"
	var in_wall: Vector2i = Hex.offset_to_axial(8, 7)
	wall.hexes = [in_wall, in_wall + Hex.DIRECTIONS[0]]
	u.walls.append(wall)
	var q := RollOutcome.new()
	q.add(_result(ALPHA, in_wall))
	assert_eq(engine.apply_roll(u, q), "")
	var ua: HeroState = u.hero(ALPHA)
	assert_false(u.wall_at(ua.hex))
	assert_eq(Hex.distance(ua.hex, in_wall), 1)


func test_a_ghost_ball_picks_up_no_cores_when_thrown_and_does_when_knocked() -> void:
	var s: GameState = _rolling()
	var a: HeroState = s.hero(ALPHA)
	a.hp = 5
	var core := CoreState.new()
	core.id = "core:test"
	core.special = CoreState.LADYBUG
	core.place = CoreState.ON_FIELD
	core.face_up = true
	core.hex = a.hex + Hex.DIRECTIONS[1]
	s.cores.append(core)
	var o := RollOutcome.new()
	var r: RollResult = _result(ALPHA, a.hex + Hex.DIRECTIONS[1] * 3)
	r.cores_picked = PackedStringArray([core.id])
	o.add(r)
	assert_eq(engine.apply_roll(s, o), "")
	assert_eq(a.hp, 5)
	assert_eq(core.place, CoreState.ON_FIELD, "it lies where it lay")
	assert_eq(Array(r.cores_picked), [core.id], "the sim's result is not rewritten")
	# Knocked back the same turn it is a ball like any other.
	s.settings.knockback = "physics"
	engine.knockback(s, a, 4, 2, 1)
	var back := RollOutcome.new()
	var kr: RollResult = _result(ALPHA, core.hex, false)
	kr.cores_picked = PackedStringArray([core.id])
	back.add(kr)
	assert_eq(engine.apply_knockback(s, back), "")
	assert_eq(a.hp, 7, "the Ladybug healed it")


# --- the table --------------------------------------------------------------------------------------

func _ground() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = BallBody.LAYER_GROUND
	var gmat := PhysicsMaterial.new()
	gmat.friction = 0.0
	gmat.bounce = 1.0
	gmat.absorbent = true
	ground.physics_material_override = gmat
	var gshape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 1, 800)
	gshape.shape = box
	gshape.position = Vector3(0, -0.5, 0)
	ground.add_child(gshape)
	add_child_autofree(ground)


## A wall hex as the match scene builds it.
func _wall(at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = BallBody.LAYER_WALLS
	body.collision_mask = 0
	body.add_to_group("walls")
	body.set_meta("wall", "wall:test")
	body.set_meta("soft", false)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = tuning.hex_size * 0.92
	cyl.height = 1.2
	shape.shape = cyl
	body.add_child(shape)
	add_child_autofree(body)
	body.global_position = Vector3(at.x, 0.6, at.z)


func _ball(world: BallWorld, id: String, at: Vector3) -> BallBody:
	var ball := BallBody.new()
	add_child_autofree(ball)
	ball.setup(id, 2, world)
	ball.place(at)
	return ball


func _throw(ball: BallBody, dir: Vector3, power: float) -> RollResult:
	var seen: Array[RollResult] = []
	var on_done: Callable = func(_b: BallBody, r: RollResult) -> void: seen.append(r)
	ball.roll_finished.connect(on_done)
	ball.launch(dir, power)
	for _i: int in 900:
		if not seen.is_empty():
			break
		await wait_physics_frames(1)
	ball.roll_finished.disconnect(on_done)
	return seen[0] if not seen.is_empty() else null


func test_a_thrown_ghost_ball_passes_through_a_ball_and_a_wall() -> void:
	_ground()
	var world := BallWorld.new(tuning)
	var step: float = tuning.hex_spacing()
	var dir := Vector3(1, 0, 0)
	var ghost: BallBody = _ball(world, "g", Vector3.ZERO)
	var other: BallBody = _ball(world, "o", dir * step * 2.0)
	_wall(dir * step * 4.0)
	ghost.ghost = true
	await wait_physics_frames(5)
	var stood: Vector3 = other.global_position
	var r: RollResult = await _throw(ghost, dir, 0.8)
	assert_not_null(r)
	if r == null:
		return
	assert_eq(r.collisions.size(), 0, "it touched no ball")
	assert_eq(r.walls_hit, 0, "and no wall")
	assert_almost_eq(other.global_position.distance_to(stood), 0.0, 0.01, "the ball in its way did not move")
	assert_gt(ghost.global_position.x, step * 5.0, "it went on past the wall")
	assert_almost_eq(ghost.global_position.z, 0.0, 0.05, "straight")
	assert_false(ghost.ghosting(), "solid again once it has stopped")
	assert_eq(ghost.collision_layer, BallBody.LAYER_BALLS)


func test_the_same_throw_without_the_card_is_stopped() -> void:
	_ground()
	var world := BallWorld.new(tuning)
	var step: float = tuning.hex_spacing()
	var dir := Vector3(1, 0, 0)
	var ball: BallBody = _ball(world, "g", Vector3.ZERO)
	var other: BallBody = _ball(world, "o", dir * step * 2.0)
	_wall(dir * step * 6.0)
	await wait_physics_frames(5)
	var stood: Vector3 = other.global_position
	var r: RollResult = await _throw(ball, dir, 0.8)
	assert_not_null(r)
	if r == null:
		return
	assert_true(r.collisions.has("o"))
	assert_gt(other.global_position.distance_to(stood), 0.1, "the ball in its way was hit")
	# And a wall still stops a ball that is not a ghost.
	var lone: BallBody = _ball(world, "w", Vector3(0, 0, step * 8.0))
	_wall(Vector3(step * 3.0, 0, step * 8.0))
	await wait_physics_frames(5)
	var w: RollResult = await _throw(lone, dir, 0.8)
	assert_not_null(w)
	if w == null:
		return
	assert_eq(w.walls_hit, 1)
	assert_lt(lone.global_position.x, step * 3.0, "it did not get past the wall")


func test_a_knock_moves_a_ghost_ball_as_any_other() -> void:
	_ground()
	var world := BallWorld.new(tuning)
	var step: float = tuning.hex_spacing()
	var dir := Vector3(1, 0, 0)
	var thrower: BallBody = _ball(world, "t", Vector3.ZERO)
	var ghost: BallBody = _ball(world, "g", dir * step * 2.0)
	ghost.ghost = true
	await wait_physics_frames(5)
	var stood: Vector3 = ghost.global_position
	var r: RollResult = await _throw(thrower, dir, 0.8)
	assert_not_null(r)
	if r == null:
		return
	assert_true(r.collisions.has("g"), "a ghost that is not being thrown is solid")
	assert_gt(ghost.global_position.distance_to(stood), 0.1)
