class_name BallWorld
extends RefCounted
## What a ball needs to know about the ground under it. The default is an endless flat map
## with no terrain and no snapping (used by tools/measure_throws.gd).

enum Area { MAP, STRIP, VOID }

## How far from the ball on glass another one turns back, so that the physics never sees them touch.
const GLASS_GAP: float = 0.03

var tuning: PhysicsTuning


func _init(tuning_: PhysicsTuning) -> void:
	tuning = tuning_


func area_at(_pos: Vector3) -> Area:
	return Area.MAP


## Team whose start strip is under `pos`, or -1.
func strip_at(_pos: Vector3) -> int:
	return -1


## Multiplier for the rolling slow-down at this point.
func friction_factor_at(_pos: Vector3) -> float:
	return 1.0


## Extra horizontal acceleration on a rolling ball here (hill slope, wind), m/s^2 as (x, z).
func push_at(_pos: Vector3, _hill_only: bool = false) -> Vector2:
	return Vector2.ZERO


## Where a ball at `pos` comes out when it has rolled onto a Zipper (the same spot on the other Zipper's hex, see
## zipper_landing), or null: no Zipper there, or no room to come out.
func zipper_exit(_pos: Vector3, _ball: BallBody) -> Variant:
	return null


## A ball comes out of a Zipper at `to`, rolling along `dir`. With a ball standing there (Marko 2026-11-30: "it
## comes out on the other side and pushes the ball there") it comes out just behind that ball, as far back along
## its own way as it takes to touch it, and the hit that follows is an ordinary one. Null when even that spot is
## taken by another ball, or lies more than two hexes back.
static func zipper_landing(to: Vector3, dir: Vector3, ball: BallBody, others: Array[BallBody], spacing: float) -> Variant:
	var at: Vector3 = to
	var flat := Vector3(dir.x, 0.0, dir.z)
	var moved: bool = false
	for b: BallBody in others:
		if b == ball or not b.in_play():
			continue
		var reach: float = b.radius() + ball.radius() + 0.02
		var off := Vector2(at.x - b.global_position.x, at.z - b.global_position.z)
		if off.length() >= reach:
			continue
		if moved or flat.length() < 0.001:
			return null
		# Back along its way until the two just touch: |off - d * t| = reach, the larger root.
		var d := Vector2(flat.x, flat.z).normalized()
		var along: float = off.dot(d)
		var t: float = along + sqrt(maxf(along * along - (off.length_squared() - reach * reach), 0.0))
		if t > spacing * 2.0:
			return null
		at -= Vector3(d.x, 0.0, d.y) * t
		moved = true
	if moved:
		for b: BallBody in others:
			if b == ball or not b.in_play():
				continue
			if Vector2(at.x - b.global_position.x, at.z - b.global_position.z).length() < b.radius() + ball.radius() + 0.01:
				return null
	return at


## Whether `pos` lies on a Zipper hex.
func on_zipper(_pos: Vector3) -> bool:
	return false


## The ball standing on a Mirror stage's glass that `ball` would run into on its way from `from` to `to`, or null.
func glass_ahead(_ball: BallBody, _from: Vector3, _to: Vector3) -> BallBody:
	return null


## The same among `others`: a resting ball on glass whose edge the rolling one reaches while it comes closer.
static func glass_among(others: Array[BallBody], ball: BallBody, from: Vector3, to: Vector3) -> BallBody:
	for b: BallBody in others:
		if b == ball or not b.glass or not b.in_play() or b.motion != BallBody.Motion.RESTING:
			continue
		var at := Vector2(b.global_position.x, b.global_position.z)
		var a := Vector2(from.x, from.z)
		var z := Vector2(to.x, to.z)
		if (at - a).dot(z - a) <= 0.0:
			continue
		if Geometry2D.get_closest_point_to_segment(at, a, z).distance_to(at) <= b.radius() + ball.radius() + GLASS_GAP:
			return b
	return null


## Height of the ground here (a hill), for drawing the ball on top of it.
func height_at(_pos: Vector3) -> float:
	return 0.0


func hex_at(pos: Vector3) -> Vector2i:
	return Hex.from_world(Vector2(pos.x, pos.z), tuning.hex_size)


## Where a ball that just stopped should slide to.
func snap_point(ball: BallBody) -> Vector3:
	return ball.global_position
