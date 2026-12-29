class_name BladeField
extends RefCounted
## The hidden blades on the map (GDD 10b) while balls roll: it sees the first ball touch one and says so. The ball rolls
## on as if nothing were there; the DMG is the rules' business (RollOutcome.blade_touches). A ball that passes through
## everything touches none.

## A ball touched the blade; it is gone.
signal touched(blade: String, ball: String, at: Vector3)

var world: BallWorld
var _at: Dictionary[String, Vector3] = {}
var _hex: Dictionary[String, Vector2i] = {}
var _touches: Array[Dictionary] = []


func _init(world_: BallWorld) -> void:
	world = world_


func put(blade: String, hex: Vector2i, pos: Vector3) -> void:
	_at[blade] = Vector3(pos.x, 0.0, pos.z)
	_hex[blade] = hex


func has(blade: String) -> bool:
	return _at.has(blade)


## One physics step: every rolling ball against every blade.
func step(balls: Array[BallBody]) -> void:
	for b: BallBody in balls:
		if b.motion == BallBody.Motion.MOVING and not b.ghosting():
			touch(b.ball_id, b.global_position, b.radius())


## The ball is at `pos` now: the blades it touches there, each gone with it.
func touch(ball: String, pos: Vector3, radius: float) -> Array[String]:
	var out: Array[String] = []
	if world.area_at(pos) != BallWorld.Area.MAP:
		return out
	for blade: String in _at.keys():
		var at: Vector3 = _at[blade]
		if Vector2(at.x - pos.x, at.z - pos.z).length() >= radius + world.tuning.blade_reach:
			continue
		_at.erase(blade)
		_touches.append({"id": blade, "ball": ball, "hex": Hex.to_json(_hex[blade])})
		out.append(blade)
		touched.emit(blade, ball, at)
	return out


## Writes what the roll set off into its outcome.
func report(o: RollOutcome) -> void:
	o.blade_touches.append_array(_touches)
