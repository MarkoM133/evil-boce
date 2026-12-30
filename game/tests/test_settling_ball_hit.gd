extends GutTest
## A ball hit while it slides onto its hex (Marko 2026-12-21, online: a ball thrown at 44 % touched one that had just
## stopped and flew off the table three times as fast as it came). The ball that settles is frozen and moved by hand,
## so the physics took it for a body of endless mass on the move. It is a ball at rest: the one that hits it never
## leaves faster than it came, and the one it hit rolls on.

var tuning: PhysicsTuning


## A world whose ball "a" settles a good way from where it stopped, as a ball does that stopped between two hexes
## (the first time it settles; after that every ball settles where it stops).
class SlideWorld extends BallWorld:
	var to: Vector3 = Vector3.ZERO
	var slid: bool = false

	func snap_point(ball: BallBody) -> Vector3:
		if ball.ball_id != "a" or slid:
			return ball.global_position
		slid = true
		return to


func before_all() -> void:
	tuning = PhysicsTuning.load_default()


## The game's own map: a flat box makes a handful of contacts, its triangles make dozens (Marko 2026-12-30: the tests on a
## box passed while the table still batted balls away).
func _ground() -> void:
	var arena := Arena.new()
	add_child_autofree(arena)
	arena.build(HexMap.new(23), tuning)


func _ball(world: BallWorld, id: String, at: Vector3, wt: int = 2) -> BallBody:
	var ball := BallBody.new()
	add_child_autofree(ball)
	ball.setup(id, wt, world)
	ball.place(at)
	return ball


func test_a_ball_that_hits_a_settling_ball_does_not_leave_faster_than_it_came() -> void:
	_ground()
	var world := SlideWorld.new(tuning)
	var a: BallBody = _ball(world, "a", Vector3.ZERO)
	var slide: float = tuning.hex_spacing() * 0.45
	world.to = Vector3(slide, 0.0, 0.0)
	var reach: float = a.radius() * 2.0
	var b: BallBody = _ball(world, "b", Vector3(slide + reach + tuning.hex_spacing() * 3.0, 0.0, 0.0))
	await wait_physics_frames(5)
	b.launch(Vector3(-1, 0, 0), 0.45)
	var came: float = 0.0
	var fastest_after: float = 0.0
	var settling: bool = false
	var hit: bool = false
	for _i: int in 600:
		await wait_physics_frames(1)
		var gap: float = b.global_position.x - a.global_position.x - reach
		if not settling and gap < slide * 0.8:
			# The other ball is nearly there as this one starts to slide towards it.
			settling = true
			came = b.horizontal_speed()
			a.resnap()
		elif settling:
			hit = hit or gap < 0.05
			if hit:
				fastest_after = maxf(fastest_after, b.horizontal_speed())
		if settling and hit and a.motion == BallBody.Motion.RESTING and b.motion == BallBody.Motion.RESTING:
			break
	assert_true(settling and hit, "the two met while the one settled")
	assert_gt(came, 1.0, "it came rolling")
	assert_lt(fastest_after, came + 0.05, "it left no faster than it came (%.2f against %.2f)" % [fastest_after, came])
	assert_eq(a.motion, BallBody.Motion.RESTING, "the ball that was hit comes to rest again")
	assert_eq(b.motion, BallBody.Motion.RESTING)


## Marko 2026-12-30: the ball already lay against the one that settled, so there was no new contact to work out, and it was
## batted across the table.
func test_a_ball_that_lies_against_a_settling_ball_is_not_batted_away() -> void:
	_ground()
	for speed: float in [0.0, 1.0]:
		var world := SlideWorld.new(tuning)
		var a: BallBody = _ball(world, "a", Vector3.ZERO)
		var b: BallBody = _ball(world, "b", Vector3(0.0, 0.0, a.radius() * 2.0 + 0.01))
		await wait_physics_frames(5)
		world.to = Vector3(-0.35, 0.0, 0.5)
		if speed > 0.0:
			b._begin(false, 0.0)
			b.linear_velocity = Vector3(-speed, 0.0, -speed * 0.2)
			await wait_physics_frames(2)
		a.resnap()
		var from: Vector3 = b.global_position
		var top: float = 0.0
		for _i: int in 90:
			await wait_physics_frames(1)
			top = maxf(top, b.horizontal_speed())
		assert_lt(top, speed + 0.05, "no faster than it was")
		assert_lt((b.global_position - from).length(), tuning.hex_spacing(), "and it stays about where it was")
		a.set_in_play(false)
		b.set_in_play(false)


## A world whose ball "a" always goes home to the middle, in mud, as a hero that stands on a stage does.
class HomeWorld extends BallWorld:
	func snap_point(ball: BallBody) -> Vector3:
		return Vector3(0.0, ball.global_position.y, 0.0) if ball.ball_id == "a" else ball.global_position

	func friction_factor_at(pos: Vector3) -> float:
		return tuning.mud_factor if Vector2(pos.x, pos.z).length() < 2.6 else 1.0


## Marko 2026-12-30: a ball stopped against a big open one it had pushed, and was batted across the map as that one slid
## back onto its hex.
func test_a_big_ball_sliding_home_does_not_bat_away_the_one_that_pushed_it() -> void:
	_ground()
	for power: float in [0.25, 0.3, 0.35]:
		for aside: float in [0.0, -0.4, -0.8]:
			var world := HomeWorld.new(tuning)
			var a: BallBody = _ball(world, "a", Vector3.ZERO, 4)
			a.planted = true
			var from := Vector3(0.43, 0.0, 0.9) * 4.5
			var b: BallBody = _ball(world, "b", from)
			await wait_physics_frames(3)
			b.launch((Vector3(aside, 0.0, 0.0) - from).normalized(), power)
			var slowest: float = INF
			var gained: float = 0.0
			for i: int in 400:
				await wait_physics_frames(1)
				var v: float = b.horizontal_speed()
				slowest = minf(slowest, v)
				gained = maxf(gained, v - slowest)
				if i > 60 and a.motion == BallBody.Motion.RESTING and b.motion == BallBody.Motion.RESTING:
					break
			var tag: String = "power %.2f, %.1f aside" % [power, aside]
			assert_almost_eq(a.global_position.x, 0.0, 0.01, "%s: the big one is home" % tag)
			assert_lt(gained, 0.3, "%s: it never speeds up again" % tag)
			a.set_in_play(false)
			b.set_in_play(false)
