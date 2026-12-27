extends GutTest
## A ball that sways as it rolls (BallBody.sway): its heading swings from side to side, so it leaves the straight line
## it was thrown along and comes back across it, and still gets about as far.

var tuning: PhysicsTuning
var world: BallWorld
var runner: RollRunner
var outcome: RollOutcome


func before_all() -> void:
	tuning = PhysicsTuning.load_default()


func before_each() -> void:
	outcome = null
	world = BallWorld.new(tuning)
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


## Rolls a ball along +x and returns [how far it got along x, its largest and smallest z on the way].
func _roll(sway: bool) -> PackedFloat64Array:
	var b := BallBody.new()
	add_child_autofree(b)
	b.setup("a", 2, world)
	b.place(Vector3.ZERO)
	b.sway = sway
	runner.watch(b)
	runner.start(b, Vector3.RIGHT, 0.7)
	var most: float = 0.0
	var least: float = 0.0
	for i: int in 1200:
		await wait_physics_frames(1)
		most = maxf(most, b.global_position.z)
		least = minf(least, b.global_position.z)
		if outcome != null:
			break
	assert_not_null(outcome, "the roll ended")
	return PackedFloat64Array([b.global_position.x, most, least])


func test_a_plain_ball_rolls_straight() -> void:
	var got: PackedFloat64Array = await _roll(false)
	assert_gt(got[0], 5.0)
	assert_almost_eq(got[1], 0.0, 0.05)
	assert_almost_eq(got[2], 0.0, 0.05)


func test_a_swaying_ball_snakes_along_its_line() -> void:
	var straight: PackedFloat64Array = await _roll(false)
	outcome = null
	var got: PackedFloat64Array = await _roll(true)
	assert_gt(got[1] - got[2], 0.5, "it leaves the line")
	assert_gt(got[0], straight[0] * 0.75, "and still gets most of the way")
	assert_lt(got[1] - got[2], straight[0] * 0.5, "without wandering off")
