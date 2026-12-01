extends GutTest
## Zipper (GDD 10, JO1, 2026-11-30): two marks on empty hexes are a portal for every ball. A ball that enters one
## comes out of the other, keeping its speed and direction. One pair per player; they stay until the hero that
## placed them is KO'd; not on a stage.

## A flat endless table with one pair of Zippers.
class ZipWorld:
	extends BallWorld
	var links: Dictionary[Vector2i, Vector2i] = {}
	var others: Array[BallBody] = []

	func center(a: Vector2i) -> Vector3:
		var p: Vector2 = Hex.to_world(a, tuning.hex_size)
		return Vector3(p.x, 0.0, p.y)

	func on_zipper(pos: Vector3) -> bool:
		return links.has(hex_at(pos))

	func zipper_exit(pos: Vector3, ball: BallBody) -> Variant:
		if not on_zipper(pos):
			return null
		var here: Vector2i = hex_at(pos)
		var to: Vector3 = pos - center(here) + center(links[here])
		to.y = pos.y
		return BallWorld.zipper_landing(to, ball.linear_velocity, ball, others, tuning.hex_spacing())


var catalog: CardCatalog
var engine: RulesEngine
var tuning: PhysicsTuning

const ALPHA: String = "p0:TA-001"
const ECHO: String = "p1:TB-001"


func before_all() -> void:
	catalog = CardCatalog.from_json_text(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))
	engine = RulesEngine.new(catalog)
	tuning = PhysicsTuning.load_default()


func _state(knockback: String = "grid") -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.knockback = knockback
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
	e.hex = Hex.offset_to_axial(8, 2)
	return s


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


# --- the rules ------------------------------------------------------------------------------------

func test_a_pair_goes_on_two_empty_hexes_off_the_stages() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var one: Vector2i = a.hex + Hex.DIRECTIONS[0] * 2
	var two: Vector2i = a.hex + Hex.DIRECTIONS[3] * 4
	assert_ne(engine.place_zippers(s, 0, a.id, one, one), "", "two different hexes")
	assert_ne(engine.place_zippers(s, 0, a.id, a.hex, two), "", "a hero stands there")
	assert_ne(engine.place_zippers(s, 0, a.id, one, Vector2i(-40, -40)), "", "off the map (and the start zones are off it)")
	var st := StageState.new()
	st.id = "stage:test"
	st.placed = true
	st.center = a.hex + Hex.DIRECTIONS[1] * 5
	s.stages.append(st)
	assert_ne(engine.place_zippers(s, 0, a.id, one, st.center + Hex.DIRECTIONS[0]), "", "not on a stage")
	assert_eq(s.zippers.size(), 0)
	assert_eq(engine.place_zippers(s, 0, a.id, one, two), "")
	assert_eq(engine.zipper_links(s), {one: two, two: one})


func test_one_pair_per_player_and_they_go_when_their_hero_is_kod() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var e: HeroState = s.hero(ECHO)
	engine.place_zippers(s, 0, a.id, a.hex + Hex.DIRECTIONS[0] * 2, a.hex + Hex.DIRECTIONS[3] * 4)
	engine.place_zippers(s, 1, e.id, e.hex + Hex.DIRECTIONS[0] * 2, e.hex + Hex.DIRECTIONS[3] * 2)
	assert_eq(s.zippers.size(), 2)
	var fresh: Vector2i = a.hex + Hex.DIRECTIONS[1] * 3
	engine.place_zippers(s, 0, a.id, fresh, a.hex + Hex.DIRECTIONS[4] * 3)
	assert_eq(s.zippers.size(), 2, "a new pair replaces that player's old one")
	assert_true(engine.zipper_links(s).has(fresh))
	assert_false(engine.zipper_links(s).has(a.hex + Hex.DIRECTIONS[0] * 2))
	# They survive a save.
	var t: GameState = GameState.from_dict(s.to_dict())
	assert_eq(engine.zipper_links(t), engine.zipper_links(s))
	# Until the hero that placed them is KO'd.
	engine.hero_damage(s, a, 99, true)
	assert_true(a.is_ko())
	assert_eq(s.zippers.size(), 1)
	assert_eq(str(s.zippers[0].get("hero", "")), e.id)
	assert_eq(str(JsonUtil.as_dict(_events(s, "zippers_gone")[-1]).get("why", "")), "ko")


func test_a_grid_knockback_goes_through_a_zipper() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var start: Vector2i = a.hex
	var entry: Vector2i = start + Hex.DIRECTIONS[0] * 2
	var exit: Vector2i = start + Hex.DIRECTIONS[3] * 5
	engine.place_zippers(s, 1, ECHO, entry, exit)
	engine.knockback(s, a, 0, 4)
	# One step, onto the Zipper and out of the other one, then two more the same way.
	assert_eq(a.hex, exit + Hex.DIRECTIONS[0] * 2)
	# Knocked while standing on a Zipper: out of the other one first, then the steps.
	a.hex = entry
	engine.knockback(s, a, 0, 2)
	assert_eq(a.hex, exit + Hex.DIRECTIONS[0] * 2)
	# A hero standing on the other end is pushed on (Marko 2026-12-01): it starts to move on a Zipper, so it comes
	# out of this end and goes one hex on; the knocked hero comes out where it stood and stops there.
	a.hex = start
	var block: HeroState = s.hero("p0:TA-002")
	block.zone = HeroState.ZONE_MAP
	block.hex = exit
	engine.knockback(s, a, 0, 4)
	assert_eq(a.hex, exit, "it came out and stopped: it hit someone")
	assert_eq(block.hex, entry + Hex.DIRECTIONS[0], "pushed through the Zipper and one hex on")
	# One standing beside the exit, in the way of a hero that goes on: an ordinary stop, nobody is pushed.
	a.hex = start
	block.hex = exit + Hex.DIRECTIONS[0]
	engine.knockback(s, a, 0, 4)
	assert_eq(a.hex, exit)
	assert_eq(block.hex, exit + Hex.DIRECTIONS[0])


func test_a_grid_knockback_through_a_zipper_cannot_push_a_hero_that_has_no_way_to_go() -> void:
	var s: GameState = _state()
	var a: HeroState = s.hero(ALPHA)
	var start: Vector2i = a.hex
	var entry: Vector2i = start + Hex.DIRECTIONS[0] * 2
	var exit: Vector2i = start + Hex.DIRECTIONS[3] * 5
	engine.place_zippers(s, 1, ECHO, entry, exit)
	var block: HeroState = s.hero("p0:TA-002")
	block.zone = HeroState.ZONE_MAP
	block.hex = exit
	# Immune to Knockback: it does not move, and the knockback ends before the Zipper.
	block.statuses["immune_kb"] = -1
	engine.knockback(s, a, 0, 4)
	assert_eq(a.hex, start + Hex.DIRECTIONS[0])
	assert_eq(block.hex, exit)
	# Knocked while both stand on the two ends: the one at the other end cannot come out where the knocked hero
	# stands, so it is pushed one hex on from where it is, and the knocked hero comes out there.
	block.statuses.erase("immune_kb")
	a.hex = entry
	engine.knockback(s, a, 0, 3)
	assert_eq(block.hex, exit + Hex.DIRECTIONS[0])
	assert_eq(a.hex, exit, "out of the other end, and stopped there")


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


func _ball(world: ZipWorld, id: String, at: Vector3) -> BallBody:
	var ball := BallBody.new()
	add_child_autofree(ball)
	ball.setup(id, 2, world)
	ball.place(at)
	world.others.append(ball)
	return ball


## Throws `ball` along `dir` and waits for its roll to end.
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


func test_a_ball_that_rolls_onto_a_zipper_comes_out_of_the_other_one_the_same_way() -> void:
	_ground()
	var world := ZipWorld.new(tuning)
	var entry := Vector2i(4, 0)
	var exit := Vector2i(-6, 12)
	world.links = {entry: exit, exit: entry}
	var dir3: Vector3 = (world.center(entry) - world.center(Vector2i.ZERO)).normalized()
	var ball: BallBody = _ball(world, "a", world.center(Vector2i.ZERO))
	await wait_physics_frames(5)
	var r: RollResult = await _throw(ball, dir3, 0.55)
	assert_not_null(r)
	if r == null:
		return
	assert_eq(r.zips, 1, "through the Zipper once")
	var off: Vector3 = ball.global_position - world.center(exit)
	off.y = 0.0
	assert_gt(off.dot(dir3), tuning.hex_spacing(), "it rolled on from the other Zipper")
	assert_almost_eq(off.cross(dir3).length(), 0.0, tuning.hex_spacing() * 0.6, "the same way it was going")
	# What a throw of that strength covers is covered: nothing is lost or won in the Zipper.
	var plain: BallBody = _ball(ZipWorld.new(tuning), "plain", world.center(Vector2i(30, 30)))
	await wait_physics_frames(5)
	var from: Vector3 = plain.global_position
	await _throw(plain, dir3, 0.55)
	var whole: float = (plain.global_position - from).length()
	var split: float = (world.center(entry) - world.center(Vector2i.ZERO)).length() + off.dot(dir3)
	assert_almost_eq(split, whole, tuning.hex_spacing() * 1.2)


func test_a_ball_standing_on_the_other_zipper_is_pushed_by_the_one_that_comes_out() -> void:
	_ground()
	var world := ZipWorld.new(tuning)
	var entry := Vector2i(4, 0)
	var exit := Vector2i(-6, 12)
	world.links = {entry: exit, exit: entry}
	var dir3: Vector3 = (world.center(entry) - world.center(Vector2i.ZERO)).normalized()
	var ball: BallBody = _ball(world, "a", world.center(Vector2i.ZERO))
	var sitter: BallBody = _ball(world, "sitter", world.center(exit))
	await wait_physics_frames(5)
	var r: RollResult = await _throw(ball, dir3, 0.55)
	assert_not_null(r)
	if r == null:
		return
	for _i: int in 600:
		if sitter.motion == BallBody.Motion.RESTING:
			break
		await wait_physics_frames(1)
	assert_eq(r.zips, 1, "it went through")
	assert_true(r.collisions.has("sitter"), "and hit the ball that stood there")
	var pushed: Vector3 = sitter.global_position - world.center(exit)
	pushed.y = 0.0
	assert_gt(pushed.dot(dir3), tuning.hex_spacing(), "which was pushed on, the way the first one was going")
	assert_lt((ball.global_position - world.center(exit)).length(), (world.center(entry) - world.center(exit)).length() * 0.5,
		"the one that came out stayed on that side")


func test_a_ball_thrown_from_a_zipper_starts_out_of_the_other_one() -> void:
	_ground()
	var world := ZipWorld.new(tuning)
	var entry := Vector2i(4, 0)
	var exit := Vector2i(-6, 12)
	world.links = {entry: exit, exit: entry}
	var ball: BallBody = _ball(world, "a", world.center(entry))
	await wait_physics_frames(5)
	var r: RollResult = await _throw(ball, Vector3(1, 0, 0), 0.3)
	assert_not_null(r)
	if r == null:
		return
	assert_eq(r.zips, 1, "whichever way it is thrown, it goes through at once, and only once")
	var off: Vector3 = ball.global_position - world.center(exit)
	assert_gt(off.x, tuning.hex_spacing(), "it rolled on from the other Zipper, the way it was thrown")
	assert_almost_eq(off.z, 0.0, tuning.hex_spacing() * 0.6)
	# A ball that came out of a Zipper and stopped on its hex goes back through it when it is thrown again.
	ball.place(world.center(exit))
	await wait_physics_frames(5)
	var back: RollResult = await _throw(ball, Vector3(-1, 0, 0), 0.2)
	assert_not_null(back)
	if back != null:
		assert_eq(back.zips, 1)
		assert_lt(ball.global_position.x, world.center(entry).x)


# --- half speed on the table (GDD 10, JO1: "their ball moves at half speed") ---------------------------

func test_a_real_ball_at_half_pace_goes_half_as_far_thrown_or_hit() -> void:
	_ground()
	var world := ZipWorld.new(tuning)
	var whole: BallBody = _ball(world, "whole", world.center(Vector2i(0, 0)))
	var half: BallBody = _ball(world, "half", world.center(Vector2i(0, 12)))
	half.pace = 0.5
	await wait_physics_frames(5)
	var from_whole: Vector3 = whole.global_position
	var from_half: Vector3 = half.global_position
	var r: RollResult = await _throw(whole, Vector3(1, 0, 0), 0.7)
	var slow: RollResult = await _throw(half, Vector3(1, 0, 0), 0.7)
	assert_not_null(r)
	assert_not_null(slow)
	var far: float = (whole.global_position - from_whole).length()
	assert_almost_eq((half.global_position - from_half).length(), far * 0.5, tuning.hex_spacing() * 0.7, "thrown: half the way")
	if r != null and slow != null:
		assert_almost_eq(slow.duration, r.duration, r.duration * 0.25, "in about the same time: it is slower, not stopped sooner")
	# Hit by another ball: the same hit carries a slowed ball half as far.
	var d_plain: float = await _hit_distance(world, Vector2i(0, 24), 1.0)
	var d_slow: float = await _hit_distance(world, Vector2i(0, 36), 0.5)
	assert_gt(d_plain, tuning.hex_spacing(), "the hit moved it")
	assert_almost_eq(d_slow, d_plain * 0.5, d_plain * 0.3)


## A ball at pace `pace` rests on `at`; another is thrown straight into it. How far the resting one went.
func _hit_distance(world: ZipWorld, at: Vector2i, pace: float) -> float:
	var target: BallBody = _ball(world, "target%d" % at.y, world.center(at))
	target.pace = pace
	var hitter: BallBody = _ball(world, "hitter%d" % at.y, world.center(at + Vector2i(-3, 0)))
	await wait_physics_frames(5)
	var from: Vector3 = target.global_position
	var dir: Vector3 = (from - hitter.global_position).normalized()
	await _throw(hitter, dir, 0.8)
	for _i: int in 600:
		if target.motion == BallBody.Motion.RESTING:
			break
		await wait_physics_frames(1)
	return (target.global_position - from).length()


# --- kick on the table (GDD 10, JO1: the ball turns up to 30 degrees and keeps its speed) -----------------

func test_a_kicked_ball_turns_and_keeps_its_speed_once() -> void:
	_ground()
	var world := ZipWorld.new(tuning)
	var ball: BallBody = _ball(world, "a", world.center(Vector2i.ZERO))
	await wait_physics_frames(5)
	assert_false(ball.kick(20.0), "a resting ball cannot be kicked")
	var seen: Array[RollResult] = []
	ball.roll_finished.connect(func(_b: BallBody, r: RollResult) -> void: seen.append(r))
	ball.launch(Vector3(1, 0, 0), 0.8)
	await wait_physics_frames(20)
	var before := Vector2(ball.linear_velocity.x, ball.linear_velocity.z)
	assert_true(ball.kick(30.0))
	assert_false(ball.kick(-30.0), "once a roll")
	await wait_physics_frames(2)
	var after := Vector2(ball.linear_velocity.x, ball.linear_velocity.z)
	assert_almost_eq(absf(rad_to_deg(before.angle_to(after))), 30.0, 1.0, "turned by 30 degrees")
	assert_lt(after.y, 0.0, "to its left: away from the camera when it rolls to the right")
	assert_almost_eq(after.length(), before.length(), before.length() * 0.06, "at the speed it had")
	for _i: int in 900:
		if not seen.is_empty():
			break
		await wait_physics_frames(1)
	assert_eq(seen.size(), 1)
	if seen.is_empty():
		return
	assert_true(seen[0].kicked)
	assert_almost_eq(seen[0].kick_deg, 30.0, 0.01)
	assert_lt(ball.global_position.z, -tuning.hex_spacing(), "it ended off the line it was thrown along")


# --- a soft wall on the table (GDD 10, JO1: "balls that hit it stop instead of bouncing") ----------------

func _wall(at: Vector3, soft: bool) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = BallBody.LAYER_GROUND
	body.collision_mask = 0
	body.add_to_group("walls")
	body.set_meta("wall", "w")
	body.set_meta("soft", soft)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = tuning.hex_size * 0.92
	cyl.height = 1.2
	shape.shape = cyl
	body.add_child(shape)
	add_child_autofree(body)
	body.global_position = at + Vector3(0, 0.6, 0)


func test_a_ball_that_hits_a_soft_wall_stops_there_and_a_plain_wall_sends_it_back() -> void:
	_ground()
	var world := ZipWorld.new(tuning)
	var gap: float = tuning.hex_spacing() * 6.0
	# A plain wall: the ball bounces back a good way.
	var plain: BallBody = _ball(world, "plain", Vector3(0, 0, 0))
	_wall(Vector3(gap, 0, 0), false)
	await wait_physics_frames(5)
	var r: RollResult = await _throw(plain, Vector3(1, 0, 0), 0.9)
	assert_not_null(r)
	var back: float = gap - plain.global_position.x
	assert_gt(back, tuning.hex_spacing() * 2.5, "it came back off the wall")
	# A soft one: it stops where it hit.
	var soft: BallBody = _ball(world, "soft", Vector3(0, 0, 40))
	_wall(Vector3(gap, 0, 40), true)
	await wait_physics_frames(5)
	var r2: RollResult = await _throw(soft, Vector3(1, 0, 0), 0.9)
	assert_not_null(r2)
	assert_lt(gap - soft.global_position.x, tuning.hex_spacing() * 1.6, "it stopped at the wall")
	if r2 != null:
		assert_eq(r2.walls_hit, 1)
