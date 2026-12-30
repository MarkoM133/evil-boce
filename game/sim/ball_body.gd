class_name BallBody
extends RigidBody3D
## One ball in the physics sim. It slides without friction or spin and slows down at a
## constant rate (scaled by terrain). The collider is an upright cylinder of the ball's radius,
## so every ball-to-ball contact is horizontal and hits are plain billiards weighted by mass,
## whatever the sizes. The view draws a sphere and fakes the rolling. Every roll ends in a
## RollResult that only states facts; rules (ring-out on a strip, where the ball goes next)
## are decided by whoever listens. RollRunner gathers one roll's results into a RollOutcome.

signal motion_started(ball: BallBody, thrown: bool)
signal moved(delta: Vector3)
signal roll_finished(ball: BallBody, result: RollResult)
## A moving ball touched another ball or a wall; `strength` 0..1 of a full throw's speed (for sound).
signal bumped(ball: BallBody, wall: bool, strength: float)
## The ball left the table (`reason` as in RollResult.ring_out_reason).
signal went_out(ball: BallBody, reason: String)
## The glass this ball stood on (a Mirror stage) sent `by` back the way it came, and is broken now.
signal glass_struck(ball: BallBody, by: BallBody)

enum Motion { RESTING, MOVING, SNAPPING, OUT }

const LAYER_GROUND: int = 1
const LAYER_BALLS: int = 2
## Walls stand on a layer of their own, so a ball that passes through them still lies on the ground.
const LAYER_WALLS: int = 4
## A thrown ghost ball: no ball's mask names it, and its own names only the ground.
const LAYER_GHOST: int = 8
## What a ball that is not a ghost runs into.
const SOLID_MASK: int = LAYER_GROUND | LAYER_BALLS | LAYER_WALLS

var ball_id: String = ""
var wt: int = 2
var motion: Motion = Motion.RESTING
## Hex the ball rests on, or is snapping to.
var cell: Vector2i = Vector2i.ZERO
var world: BallWorld
var tuning: PhysicsTuning

var _cylinder: CylinderShape3D
var _result: RollResult
## Walls hit in this roll, each once (RollResult.walls_hit).
var _walls_seen: PackedStringArray = PackedStringArray()
var _entered_map: bool = false
var _last_map_hex: Vector2i = Vector2i.ZERO
var _slow_frames: int = 0
var _frame: int = 0
var _last_pos: Vector3 = Vector3.ZERO
var _grounded: bool = false
var _snap_tween: Tween
## An open ball (its figure out) is planted: a bump moves it at most planted_max_hexes, and the
## ball that hit it goes on with planted_hitter_keep of its speed (playtest 2026-10-30). The
## scene sets it; a throw or a knockback lifts it (launch).
var planted: bool = false
## The ball stands on the glass of a Mirror stage while a roll lasts (set by whoever runs the game): the first ball that
## runs into it goes straight back the way it came at the speed it has, this one stays where it is, and the glass is
## gone. A ball that ignores terrain runs into it as into any other.
var glass: bool = false
## A ball that ignores terrain (set by whoever runs the game): Ice, Mud and Wind do nothing to it, a hill still does.
var ignores_terrain: bool = false
## Half speed (GDD 10, JO1): the ball's pace, set by whoever runs the game. Under 1 it is thrown that much slower,
## starts that much slower when a hit wakes it, and slows down that much less: at 0.5 it goes half as far in the
## same time.
var pace: float = 1.0
## The ball only shows what happened elsewhere (a replay, a guest's table): whoever runs the game moves it, the physics
## never takes it over. It says MOVING while it is moved and RESTING once it has lain still (Marko 2026-12-17: a
## replay's balls stayed MOVING for good, so Evil Bochet never brought back the one he had caught).
var puppet: bool = false
## The ball sways as it rolls this turn (set by whoever runs the game): its heading swings from side to side about
## the way it was sent, so it snakes along instead of going straight.
var sway: bool = false
## How far to each side the heading of a swaying ball swings, and how many swings a second.
const SWAY_ANGLE: float = 0.42
const SWAY_HZ: float = 1.1
var _sway_t: float = 0.0
## A hit woke the ball: its first speed is cut to its pace in the next physics step.
var _pace_due: bool = false
## A ghost ball (set by whoever runs the game): while a throw of it lasts it passes through the other balls and the
## walls. It stops as any ball does, and the snap puts it on the nearest free hex. A knock moves it as usual.
var ghost: bool = false
## The throw that is under way is a ghost's (ghosting()).
var _ghosting: bool = false
## A kick waiting for the next physics step: the degrees to turn by (NAN: none).
var _kick_due: float = NAN
## The ball hit a soft wall (a wall body with the meta "soft"): it stops where it is in the next physics step.
var _stop_due: bool = false
## A mine under a core turns the ball back or throws it (turn_back, throw_away): the velocity it has from the next
## physics step on.
var _turn_due: bool = false
var _sent_due: bool = false
var _sent: Vector3 = Vector3.ZERO
## Velocity one and two physics steps back: by the time a contact is reported the step that
## made it is already solved, so the speed before the hit is the older one.
var _prev_velocity: Vector3 = Vector3.ZERO
var _last_velocity: Vector3 = Vector3.ZERO
## Horizontal speed the ball goes into the coming physics step with (see _hold_speed).
var _going: float = 0.0
## The physics frame it came to lie on its hex in, and how long after that its slide may still press on a neighbour.
var _settled_at: int = -1000
const SETTLED_FRAMES: int = 6
## The map is made of triangles and a ball touches many of them at once: a big one makes up to 85 contacts with the
## ground alone (measured 2026-12-30). At 8 there was no room left for the ball it touched, so nothing held it.
const MAX_CONTACTS: int = 128
var _wake_pos: Vector3 = Vector3.ZERO
## On a Zipper hex it has already come out of (or could not go through): no going back in until it has left that hex.
var _zipped: bool = false
## The ball came out of a Zipper in the last physics step: that jump is no rolling.
var _jumped: bool = false


func setup(id: String, wt_: int, world_: BallWorld) -> void:
	ball_id = id
	world = world_
	tuning = world_.tuning
	collision_layer = LAYER_BALLS
	collision_mask = SOLID_MASK
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	axis_lock_angular_z = true
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = MAX_CONTACTS
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	var mat := PhysicsMaterial.new()
	mat.friction = 0.0
	# Bounces add up per contact, so each ball carries half of the ball-to-ball bounce.
	mat.bounce = tuning.ball_bounce * 0.5
	physics_material_override = mat
	_cylinder = CylinderShape3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = _cylinder
	add_child(shape)
	body_entered.connect(_on_body_entered)
	set_wt(wt_)


## Out of play (a KO) the ball is nothing to the others: it touches no ball and none touches it.
## Clearing only the layer is not enough: its mask still names the balls, and the physics engine
## pairs two bodies when either one's mask names the other (Marko 2026-11-09: a thrown ball
## stopped dead two hexes on, against a KO hero's ball that was no longer drawn).
func set_in_play(on: bool) -> void:
	_ghosting = false
	collision_layer = LAYER_BALLS if on else 0
	collision_mask = SOLID_MASK if on else 0
	if not on:
		planted = false
		freeze = true


func in_play() -> bool:
	return collision_layer != 0


## Whether the ball is in a throw that passes through balls and walls (it picks up nothing on the way either).
func ghosting() -> bool:
	return _ghosting


func _set_ghosting(on: bool) -> void:
	if _ghosting == on or not in_play():
		return
	_ghosting = on
	collision_layer = LAYER_GHOST if on else LAYER_BALLS
	collision_mask = LAYER_GROUND if on else SOLID_MASK


func radius() -> float:
	return tuning.radius(wt)


## When this ball started to roll, in seconds since the roll began (whoever runs the roll says it).
func started_at(seconds: float) -> void:
	if _result != null:
		_result.start_at = seconds


func is_big() -> bool:
	return tuning.is_big(wt)


func set_wt(value: int) -> void:
	wt = clampi(value, 1, tuning.max_wt)
	var r: float = radius()
	_cylinder.radius = r
	_cylinder.height = 2.0 * r
	mass = tuning.mass(wt)
	if motion == Motion.RESTING and is_inside_tree():
		global_position.y = radius()


## Teleports the ball to rest at `pos` (ground level is y = 0).
func place(pos: Vector3) -> void:
	_kill_snap()
	_set_ghosting(false)
	freeze = puppet
	linear_velocity = Vector3.ZERO
	global_position = Vector3(pos.x, radius(), pos.z)
	_last_pos = global_position
	cell = world.hex_at(global_position)
	motion = Motion.RESTING
	_result = null


## Slingshot throw. `power` 0..1, `dir` is flattened onto the table.
func launch(dir: Vector3, power: float) -> void:
	var p: float = clampf(power, 0.0, 1.0)
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	_kill_snap()
	freeze = false
	planted = false
	glass = false
	_set_ghosting(ghost)
	_begin(true, p)
	sleeping = false
	linear_velocity = flat * tuning.launch_speed(wt) * pow(p, tuning.power_exponent) * pace
	_going = horizontal_speed()


## Kick (GDD 10, JO1): turns a rolling ball by `deg` degrees (to its left when positive, seen from above), at the
## speed it has. False when it is not rolling or was kicked already in this roll.
func kick(deg: float) -> bool:
	if motion != Motion.MOVING or _result == null or _result.kicked:
		return false
	_kick_due = deg
	_result.kicked = true
	_result.kick_deg = deg
	return true


## Glue under a core: the ball stops where it is, in the next physics step.
func halt() -> void:
	if motion == Motion.MOVING:
		_stop_due = true


## A spring under a core: the ball goes straight back the way it came, at the speed it has.
func turn_back() -> void:
	if motion == Motion.MOVING:
		_turn_due = true


## A blast: from now on the ball rolls along `dir`, as hard as takes it `hexes` hexes on open ground, whatever it was
## doing. An open hero's ball flies like any other, as with a knockback.
func throw_away(dir: Vector3, hexes: float) -> void:
	if not in_play() or motion == Motion.OUT:
		return
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.RIGHT
	var p: float = clampf(hexes / tuning.full_power_hexes(wt), 0.0, 1.0)
	_sent = flat * tuning.launch_speed(wt) * pow(p, tuning.power_exponent) * pace
	planted = false
	if motion == Motion.MOVING:
		_sent_due = true
		return
	_kill_snap()
	freeze = false
	sleeping = false
	_slow_frames = 0
	_last_pos = global_position
	if motion == Motion.SNAPPING and _result != null:
		motion = Motion.MOVING
	else:
		_begin(false, 0.0)
	linear_velocity = _sent
	_going = horizontal_speed()


func is_grounded() -> bool:
	return _grounded


func horizontal_speed() -> float:
	return Vector2(linear_velocity.x, linear_velocity.z).length()


## Re-runs the snap, e.g. after the ball changed size.
func resnap() -> void:
	if motion == Motion.RESTING:
		_result = RollResult.new()
		_result.ball_id = ball_id
		_result.start_hex = cell
		_start_snap()


## A ball that slides onto its hex is moved by hand, so to the physics it is a body of endless mass on the move: one that
## already lies against it was batted off, up to eleven hexes (Marko 2026-12-30). Touching it makes no ball faster.
## A new contact is worked out as a hit (_hit_settling). What the slide pressed together comes apart in the first steps
## after it, so they count too, for both.
func _hold_speed(state: PhysicsDirectBodyState3D) -> void:
	var v: Vector3 = state.linear_velocity
	var speed: float = Vector2(v.x, v.z).length()
	if speed <= _going or motion == Motion.SNAPPING:
		return
	var pressed: bool = false
	for i: int in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as BallBody
		if other == null:
			continue
		# A third ball really hits it: that is a hit like any other.
		if other.motion == Motion.MOVING:
			return
		pressed = pressed or other.settling() or (settling() and other.motion == Motion.RESTING)
	if pressed:
		var k: float = _going / speed
		state.linear_velocity = Vector3(v.x * k, v.y, v.z * k)


func settling() -> bool:
	return motion == Motion.SNAPPING or (motion == Motion.RESTING and Engine.get_physics_frames() - _settled_at <= SETTLED_FRAMES)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_hold_speed(state)
	_prev_velocity = _last_velocity
	_last_velocity = state.linear_velocity
	_grounded = false
	for i: int in state.get_contact_count():
		if absf(state.get_contact_local_normal(i).y) > 0.6:
			_grounded = true
			break
	if not _grounded or motion == Motion.SNAPPING:
		return
	# A Zipper (GDD 10, JO1): a rolling ball that enters one comes out of the other, same speed, same direction.
	if motion == Motion.MOVING:
		if not world.on_zipper(state.transform.origin):
			_zipped = false
		elif not _zipped:
			_zipped = true
			var exit: Variant = world.zipper_exit(state.transform.origin, self)
			if exit != null:
				var to: Vector3 = exit
				if _result != null:
					# Both ends go into the path, so whoever plays it back sees where the jump is.
					_result.path.append(state.transform.origin)
					_result.path.append(to)
					_result.zips += 1
				var t: Transform3D = state.transform
				t.origin = to
				state.transform = t
				_jumped = true
	var v: Vector3 = state.linear_velocity
	if _stop_due:
		_stop_due = false
		state.linear_velocity = Vector3(0.0, minf(v.y, 0.0), 0.0)
		return
	if _turn_due or _sent_due:
		v = Vector3(_sent.x, v.y, _sent.z) if _sent_due else Vector3(-v.x, v.y, -v.z)
		_turn_due = false
		_sent_due = false
		if _result != null:
			_result.path.append(state.transform.origin)
	if not is_nan(_kick_due):
		var turned: Vector2 = Vector2(v.x, v.z).rotated(-deg_to_rad(_kick_due))
		_kick_due = NAN
		v = Vector3(turned.x, v.y, turned.y)
		if _result != null:
			_result.path.append(state.transform.origin)
	if _pace_due:
		_pace_due = false
		v = Vector3(v.x * pace, v.y, v.z * pace)
	# The table is flat: nothing should push a ball upwards. Hills and wind are pushes along
	# the ground, and only on rolling balls, so a ball at rest stays put.
	v.y = minf(v.y, 0.0)
	if motion == Motion.MOVING:
		var push: Vector2 = world.push_at(state.transform.origin, ignores_terrain) * state.step
		v.x += push.x
		v.z += push.y
		if sway:
			# The heading is SWAY_ANGLE * sin(TAU * SWAY_HZ * t) off the way it would go: each step turns it by the change.
			var turn: float = SWAY_ANGLE * TAU * SWAY_HZ * cos(TAU * SWAY_HZ * _sway_t) * state.step
			_sway_t += state.step
			var swung: Vector2 = Vector2(v.x, v.z).rotated(turn)
			v.x = swung.x
			v.z = swung.y
	var speed: float = Vector2(v.x, v.z).length()
	if speed <= 0.0:
		state.linear_velocity = v
		return
	var drop: float = tuning.deceleration * pace * (1.0 if ignores_terrain else world.friction_factor_at(state.transform.origin)) * state.step
	var k: float = maxf(0.0, speed - drop) / speed
	if planted and motion == Motion.MOVING:
		# Only as fast as still stops within the planted distance from where it was bumped.
		var gone: float = Vector2(state.transform.origin.x - _wake_pos.x, state.transform.origin.z - _wake_pos.z).length()
		var left: float = maxf(0.0, tuning.planted_max_hexes * tuning.hex_spacing() - gone)
		var most: float = sqrt(2.0 * tuning.deceleration * pace * left)
		if speed * k > most:
			k = most / speed
	var out := Vector3(v.x * k, v.y, v.z * k)
	# Glass (GDD 6): the ball would touch the one standing on it in this step, so it turns round before the physics
	# makes a hit of it and goes straight back the way it came, at the speed it has.
	if motion == Motion.MOVING and not ignores_terrain and not _ghosting:
		var at: Vector3 = state.transform.origin
		var on_glass: BallBody = world.glass_ahead(self, at, at + Vector3(out.x, 0.0, out.z) * state.step)
		if on_glass != null:
			out = Vector3(-out.x, out.y, -out.z)
			on_glass.glass = false
			if _result != null:
				_result.mirrors += 1
				_result.collisions.append(on_glass.ball_id)
				_result.path.append(at)
			on_glass.glass_struck.emit.call_deferred(on_glass, self)
	state.linear_velocity = out


func _physics_process(delta: float) -> void:
	_going = horizontal_speed()
	var pos: Vector3 = global_position
	var step: Vector3 = pos - _last_pos
	_last_pos = pos
	if puppet:
		_slow_frames = 0 if step.length() > tuning.wake_speed * delta else _slow_frames + 1
		motion = Motion.MOVING if _slow_frames < tuning.rest_frames else Motion.RESTING
		return
	if _jumped:
		_jumped = false
		step = Vector3.ZERO
	match motion:
		Motion.RESTING:
			if horizontal_speed() > tuning.wake_speed:
				_pace_due = pace < 1.0
				_begin(false, 0.0)
		Motion.MOVING:
			if step.length_squared() > 0.0:
				moved.emit(step)
			_track(pos, delta)
		Motion.OUT:
			if step.length_squared() > 0.0:
				moved.emit(step)


func _begin(thrown: bool, power: float) -> void:
	var pos: Vector3 = global_position
	_wake_pos = pos
	_sway_t = 0.0
	_walls_seen = PackedStringArray()
	_stop_due = false
	_turn_due = false
	_sent_due = false
	_result = RollResult.new()
	_result.ball_id = ball_id
	_result.thrown = thrown
	_result.power = power
	_result.start_hex = world.hex_at(pos)
	_result.path.append(pos)
	_entered_map = world.area_at(pos) == BallWorld.Area.MAP
	# A ball that starts to move on a Zipper goes through it at once, whichever way it is thrown or hit (Marko
	# 2026-11-30): its first physics step takes it to the other one.
	_zipped = false
	_last_map_hex = _result.start_hex
	_slow_frames = 0
	_frame = 0
	motion = Motion.MOVING
	motion_started.emit(self, thrown)


func _track(pos: Vector3, delta: float) -> void:
	_result.duration += delta
	_frame += 1
	if _frame % tuning.path_sample_every == 0:
		_result.path.append(pos)
	var area: BallWorld.Area = world.area_at(pos)
	if area == BallWorld.Area.MAP:
		_entered_map = true
		_last_map_hex = world.hex_at(pos)
	elif area == BallWorld.Area.STRIP:
		if _entered_map and _result.strip_entered < 0:
			_result.strip_entered = world.strip_at(pos)
	else:
		_go_out("edge")
		return
	if pos.y < tuning.fell_below_y:
		_go_out("fell")
		return
	if _grounded and horizontal_speed() < tuning.stop_speed:
		_slow_frames += 1
		if _slow_frames >= tuning.rest_frames:
			_start_snap()
	else:
		_slow_frames = 0


func _go_out(reason: String) -> void:
	_set_ghosting(false)
	motion = Motion.OUT
	_result.ring_out = true
	_result.ring_out_reason = reason
	_result.end_area = BallWorld.Area.VOID
	_result.end_hex = _last_map_hex
	_result.path.append(global_position)
	went_out.emit(self, reason)
	roll_finished.emit(self, _result)


func _start_snap() -> void:
	motion = Motion.SNAPPING
	linear_velocity = Vector3.ZERO
	var pos: Vector3 = global_position
	var target: Vector3 = world.snap_point(self)
	target.y = pos.y
	cell = world.hex_at(target)
	if target.distance_to(pos) < 0.01:
		_on_snapped()
		return
	freeze = true
	_snap_tween = create_tween()
	var time: float = tuning.snap_duration(target.distance_to(pos))
	# The usual small settle eases out; a long way starts gently too, or it reads as a jump.
	var long_way: bool = time > tuning.snap_time
	_snap_tween.tween_property(self, "global_position", target, time) \
		.set_trans(Tween.TRANS_SINE if long_way else Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_IN_OUT if long_way else Tween.EASE_OUT)
	_snap_tween.tween_callback(_on_snapped)


func _on_snapped() -> void:
	_snap_tween = null
	_set_ghosting(false)
	freeze = false
	linear_velocity = Vector3.ZERO
	motion = Motion.RESTING
	_settled_at = Engine.get_physics_frames()
	var pos: Vector3 = global_position
	_last_pos = pos
	cell = world.hex_at(pos)
	if _result == null:
		return
	_result.end_hex = cell
	_result.end_area = world.area_at(pos)
	_result.path.append(pos)
	roll_finished.emit(self, _result)


## This rolling ball touched one that is sliding onto its hex. That one is frozen and moved by hand, so the physics
## took it for a body of endless mass on the move and batted this ball away (Marko 2026-12-21: a ball thrown at 44 %
## left three times as fast as it came, and off the table). It is a ball at rest: the hit is worked out here as one
## between two balls, from the speed this one came with, and the ball it hit rolls on from where it is.
func _hit_settling(other: BallBody) -> void:
	var came := Vector3(_prev_velocity.x, 0.0, _prev_velocity.z)
	var n := Vector3(other.global_position.x - global_position.x, 0.0, other.global_position.z - global_position.z)
	if n.length_squared() < 0.000001:
		n = came
	if n.length_squared() < 0.000001:
		return
	n = n.normalized()
	var closing: float = maxf(came.dot(n), 0.0)
	var share: float = (1.0 + tuning.ball_bounce) * closing / (mass + other.mass)
	linear_velocity = Vector3(came.x, linear_velocity.y, came.z) - n * share * other.mass
	other._kill_snap()
	other._roll_on.call_deferred(n * share * mass, ball_id)


## Hit while it slid onto its hex (see _hit_settling): it rolls on with `v` and settles again when it stops.
func _roll_on(v: Vector3, by: String) -> void:
	if motion != Motion.SNAPPING:
		return
	freeze = false
	sleeping = false
	_slow_frames = 0
	_last_pos = global_position
	if _result == null:
		_begin(false, 0.0)
	motion = Motion.MOVING
	if not _result.collisions.has(by):
		_result.collisions.append(by)
	linear_velocity = v
	_going = horizontal_speed()


func _kill_snap() -> void:
	if _snap_tween != null:
		_snap_tween.kill()
		_snap_tween = null


func _on_body_entered(body: Node) -> void:
	if _result == null or motion != Motion.MOVING:
		return
	var hit: float = clampf(Vector2(_prev_velocity.x, _prev_velocity.z).length() / maxf(tuning.launch_speed(wt), 0.001), 0.0, 1.0)
	if body is BallBody:
		var other := body as BallBody
		if not other.in_play():
			return
		bumped.emit(self, false, hit)
		if not _result.collisions.has(other.ball_id):
			_result.collisions.append(other.ball_id)
		if other.motion == Motion.SNAPPING:
			_hit_settling(other)
		# A planted ball barely gives: the one that hit it goes on with part of its speed.
		if other.planted and not planted:
			linear_velocity = Vector3(_prev_velocity.x, linear_velocity.y, _prev_velocity.z) * tuning.planted_hitter_keep
	elif body.is_in_group("walls"):
		# One hit per wall (GDD 10): a wall is several bodies, one per hex, that share a "wall"
		# meta; a seam, a scrape or a bounce back into the same wall is still one hit.
		var key: String = str(body.get_meta("wall")) if body.has_meta("wall") else str(body.get_instance_id())
		if not _walls_seen.has(key):
			bumped.emit(self, true, hit)
			_walls_seen.append(key)
			_result.walls_hit += 1
		# A soft wall (Soft Wall, GDD 10): the ball stops where it hit instead of bouncing.
		if body.has_meta("soft") and body.get_meta("soft"):
			_stop_due = true
