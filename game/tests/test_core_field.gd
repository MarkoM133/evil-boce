extends GutTest
## CoreField on real balls (GDD 10a): a ball takes a core as it touches it, pushes one it has no room for, and the
## mines under a core move the balls at that moment: glue stops, a spring sends the ball straight back at the speed it
## came with, a blast throws every ball within two hexes, and a chain is possible.

var tuning: PhysicsTuning
var world: EdgeWorld
var field: CoreField
var runner: RollRunner
var balls: Array[BallBody] = []
var outcome: RollOutcome
## core -> what the rules say when a ball touches it.
var says: Dictionary[String, Dictionary] = {}


## A flat map that ends at x = 12.
class EdgeWorld extends BallWorld:
	func area_at(pos: Vector3) -> Area:
		return Area.MAP if pos.x < 12.0 else Area.STRIP


func before_all() -> void:
	tuning = PhysicsTuning.load_default()


func before_each() -> void:
	balls.clear()
	says.clear()
	outcome = null
	world = EdgeWorld.new(tuning)
	field = CoreField.new(world,
		func(core: String, _ball: String, _taken: int) -> Dictionary: return says.get(core, {"what": "take", "ball": "", "gone": false, "kinds": []}),
		func(ball: String) -> bool: return ball != "still")
	runner = RollRunner.new()
	add_child_autofree(runner)
	runner.finished.connect(func(o: RollOutcome) -> void: outcome = o)
	var ground := StaticBody3D.new()
	ground.collision_layer = BallBody.LAYER_GROUND
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 1, 800)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _ball(id: String, at: Vector3) -> BallBody:
	var b := BallBody.new()
	add_child_autofree(b)
	b.setup(id, 2, world)
	b.place(at)
	balls.append(b)
	runner.watch(b)
	return b


func _roll(b: BallBody, dir: Vector3, power: float) -> void:
	runner.start(b, dir, power)
	for i: int in 900:
		await wait_physics_frames(1)
		if outcome != null:
			break
		field.step(balls)
	assert_not_null(outcome, "the roll ended")
	field.report(outcome)


func _mine(core: String, kinds: Array) -> void:
	says[core] = {"what": "take", "ball": RulesEngine.mine_push(kinds), "gone": kinds.has("gulp"), "kinds": kinds}


func test_a_ball_takes_the_core_it_touches_and_rolls_on() -> void:
	var a: BallBody = _ball("a", Vector3.ZERO)
	field.put("c1", Vector3(4, 0, 0), 0.56)
	field.put("c2", Vector3(4, 0, 6), 0.56)
	await _roll(a, Vector3.RIGHT, 0.4)
	assert_eq(outcome.result_for("a").cores_picked, PackedStringArray(["c1"]))
	assert_eq(outcome.core_touches.size(), 1)
	assert_gt(a.global_position.x, 5.0)
	assert_true(field.has("c2"))


func test_glue_stops_the_ball_at_the_core() -> void:
	var a: BallBody = _ball("a", Vector3.ZERO)
	field.put("c1", Vector3(5, 0, 0), 0.56)
	_mine("c1", ["glue"])
	await _roll(a, Vector3.RIGHT, 0.6)
	assert_almost_eq(a.global_position.x, 5.0 - a.radius() - 0.56, 0.35)


func test_a_spring_sends_it_straight_back_as_fast_as_it_came() -> void:
	var a: BallBody = _ball("a", Vector3.ZERO)
	field.put("c1", Vector3(5, 0, 0), 0.56)
	_mine("c1", ["spring"])
	await _roll(a, Vector3.RIGHT, 0.4)
	# As far in all as without it: there and back.
	var far: float = 0.4 * tuning.full_power_hexes(2) * tuning.hex_spacing()
	assert_almost_eq(outcome.result_for("a").path_length(), far, 0.8)
	assert_almost_eq(a.global_position.z, 0.0, 0.05)
	assert_lt(a.global_position.x, 4.0)


func test_a_blast_throws_every_ball_near_by_three_hexes_and_leaves_an_immune_one() -> void:
	var a: BallBody = _ball("a", Vector3.ZERO)
	var near: BallBody = _ball("near", Vector3(5, 0, 2.4))
	var still: BallBody = _ball("still", Vector3(5, 0, -2.4))
	var away: BallBody = _ball("away", Vector3(5, 0, -7))
	field.put("c1", Vector3(5, 0, 0), 0.56)
	_mine("c1", ["blast"])
	await _roll(a, Vector3.RIGHT, 0.5)
	var three: float = 3.0 * tuning.hex_spacing()
	assert_almost_eq(near.global_position.z, 2.4 + three, 0.7)
	assert_almost_eq(a.global_position.x, 5.0 - a.radius() - 0.56 - three, 0.8)
	assert_almost_eq(still.global_position.z, -2.4, 0.01)
	assert_almost_eq(away.global_position.z, -7.0, 0.01)
	var ids: Array = outcome.core_touches[0]["near"]
	ids.sort()
	assert_eq(ids, ["a", "near", "still"])
	assert_gt(outcome.result_for("near").start_at, 0.1, "its path starts when the mine went off")


func test_a_ball_with_no_room_pushes_the_core_ahead_and_over_the_edge() -> void:
	var a: BallBody = _ball("a", Vector3.ZERO)
	field.put("c1", Vector3(3, 0, 0), 0.56)
	says["c1"] = {"what": "push"}
	await _roll(a, Vector3.RIGHT, 0.3)
	assert_almost_eq(field.position_of("c1").x, a.global_position.x + a.radius() + 0.56, 0.1)
	var lies: Array = outcome.cores_moved["c1"]
	assert_eq(lies, Hex.to_json(world.hex_at(field.position_of("c1"))))
	assert_eq(outcome.core_touches.size(), 0)
	outcome = null
	a.place(Vector3(6, 0, 0))
	field.put("c1", Vector3(10, 0, 0), 0.56)
	await _roll(a, Vector3.RIGHT, 0.6)
	lies = outcome.cores_moved["c1"]
	assert_eq(lies, [])


func test_a_ball_thrown_by_a_blast_sets_off_the_next_mine() -> void:
	var a: BallBody = _ball("a", Vector3.ZERO)
	_ball("b", Vector3(5, 0, 2.4))
	field.put("c1", Vector3(5, 0, 0), 0.56)
	field.put("c2", Vector3(5, 0, 5.5), 0.56)
	_mine("c1", ["blast"])
	_mine("c2", ["bomb"])
	await _roll(a, Vector3.RIGHT, 0.5)
	assert_eq(outcome.core_touches.map(func(t: Dictionary) -> String: return "%s %s" % [t["core"], t["ball"]]), ["c1 a", "c2 b"])


func test_an_outcome_keeps_the_start_of_a_path() -> void:
	var r := RollResult.new()
	r.ball_id = "b"
	r.start_at = 1.25
	assert_eq(RollResult.from_dict(r.to_dict()).start_at, 1.25)
	r.start_at = 0.0
	assert_false(r.to_dict().has("start_at"))


## Meals (GDD 10, 2026-12-26): a cook's ball does not take its own meal. The nearest friendly ball within its reach
## gets it; with nobody that near the meal stays and the ball rolls over it.
func test_a_cook_serves_the_nearest_friend_within_reach() -> void:
	var cook: BallBody = _ball("cook", Vector3.ZERO)
	_ball("near", Vector3(4, 0, 3))
	_ball("far", Vector3(4, 0, -9))
	says["meal"] = {"what": "serve", "friends": ["near", "far"], "reach": 3}
	field.put("meal", Vector3(4, 0, 0), 0.56)
	var got: Array = []
	field.served.connect(func(core: String, ball: String, to: String) -> void: got.append([core, ball, to]))
	await _roll(cook, Vector3.RIGHT, 0.4)
	assert_eq(got, [["meal", "cook", "near"]])
	assert_false(field.has("meal"))
	assert_eq(outcome.result_for("cook").cores_picked, PackedStringArray(["meal"]))
	assert_eq(str(outcome.core_touches[0]["to"]), "near")
	assert_gt(cook.global_position.x, 5.0, "the cook rolls on")


func test_a_meal_stays_when_no_friend_is_within_reach() -> void:
	var cook: BallBody = _ball("cook", Vector3.ZERO)
	_ball("far", Vector3(4, 0, -20))
	_ball("foe", Vector3(4, 0, 3))
	says["meal"] = {"what": "serve", "friends": ["far"], "reach": 3}
	field.put("meal", Vector3(4, 0, 0), 0.56)
	var shook: Array = []
	field.left.connect(func(core: String, _ball: String) -> void: shook.append(core))
	await _roll(cook, Vector3.RIGHT, 0.4)
	assert_eq(shook, ["meal"], "once, however long the ball lies over it")
	assert_true(field.has("meal"))
	assert_eq(outcome.result_for("cook").cores_picked.size(), 0)
	assert_eq(outcome.core_touches.size(), 0)



## A replay knows who got the meal: the outcome says it, not the balls.
func test_a_shown_roll_gives_the_meal_to_whom_its_outcome_says() -> void:
	_ball("near", Vector3(4, 0, 3))
	says["meal"] = {"what": "serve", "friends": ["near", "far"], "reach": 3}
	field.put("meal", Vector3(4, 0, 0), 0.56)
	field.told["meal"] = "far"
	var got: Array = []
	field.served.connect(func(_core: String, _by: String, to: String) -> void: got.append(to))
	field.touch("cook", Vector3(4, 0, 0), 0.6)
	assert_eq(got, ["far"])


## Hidden blades (GDD 10b): the ball that rolls over one touches it once and goes exactly as far as without it.
func test_a_ball_rolls_on_over_a_hidden_blade() -> void:
	var blades := BladeField.new(world)
	var a: BallBody = _ball("a", Vector3.ZERO)
	blades.put("hidden:1", Vector2i(2, 0), Vector3(4, 0, 0))
	blades.put("hidden:2", Vector2i(2, 3), Vector3(4, 0, 6))
	runner.start(a, Vector3.RIGHT, 0.4)
	for i: int in 900:
		await wait_physics_frames(1)
		if outcome != null:
			break
		blades.step(balls)
	assert_not_null(outcome)
	blades.report(outcome)
	assert_eq(outcome.blade_touches, [{"id": "hidden:1", "ball": "a", "hex": Hex.to_json(Vector2i(2, 0))}] as Array[Dictionary])
	assert_gt(a.global_position.x, 5.0)
	assert_true(blades.has("hidden:2"))
	assert_eq(RollOutcome.from_dict(outcome.to_dict()).blade_touches.size(), 1)
