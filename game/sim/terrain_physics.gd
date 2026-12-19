class_name TerrainPhysics
extends RefCounted
## What terrain does to a rolling ball, in map space (world x / z as a Vector2). Shared by the
## sim (ArenaWorld) and the bot's throw preview, so both see the same ground: Ice and Mud scale
## the slow-down, a Ramp hill pushes away from its top (and lifts the drawn ball), Wind pushes
## one way.


## Multiplier for the slow-down on hex `a`.
static func friction(tm: TerrainMap, tuning: PhysicsTuning, a: Vector2i) -> float:
	return tuning.terrain_factor(tm.at(a))


## Push on a rolling ball at `p` (m/s^2). `hill_only`: a ball that ignores terrain still rolls off a hill.
static func push(tm: TerrainMap, map: HexMap, tuning: PhysicsTuning, p: Vector2, hill_only: bool = false) -> Vector2:
	var a: Vector2i = map.from_world(p)
	match tm.at(a):
		Terrain.Type.WIND:
			if hill_only:
				return Vector2.ZERO
			return wind_vector(tm.dir_of(a)) * tuning.wind_accel
		Terrain.Type.RAMP:
			var off: Vector2 = p - map.to_world(tm.center_of(a))
			var r: float = hill_radius(map)
			if off.length() >= r:
				return Vector2.ZERO
			return off / r * tuning.hill_accel
	return Vector2.ZERO


## Ground height at `p` (a hill), for drawing.
static func height(tm: TerrainMap, map: HexMap, tuning: PhysicsTuning, p: Vector2) -> float:
	var a: Vector2i = map.from_world(p)
	if tm.at(a) != Terrain.Type.RAMP:
		return 0.0
	var k: float = (p - map.to_world(tm.center_of(a))).length() / hill_radius(map)
	return tuning.hill_height * maxf(0.0, 1.0 - k * k)


## A hill covers the 7-hex patch: its radius reaches the outer edge of the ring.
static func hill_radius(map: HexMap) -> float:
	return map.spacing() * 1.5


## Mirror (Marko 2026-11-30): a ball may not cross between hex `a` and hex `b` when one of them is the mirror
## petal of a Mirror stage (the hex in the patch's direction from its centre) and the other lies outside that
## stage. That is one of the stage's six sides, from outside and from inside alike.
static func mirror_blocks(tm: TerrainMap, a: Vector2i, b: Vector2i) -> bool:
	if a == b:
		return false
	return _mirror_side(tm, a, b) or _mirror_side(tm, b, a)


## Whether a ball whose centre goes from `p` to `q` (map space) crosses a mirror side. `reach` is the ball's radius: past
## each end of a side the mirror reaches on that far into the stage (at most half a hex edge), so a ball that
## skims the corner, through the neighbouring petal and out, still meets it. Between hexes alone it would slip by
## (playtest 2026-12-02: a throw along the side went out round its end).
static func mirror_crossed(tm: TerrainMap, map: HexMap, p: Vector2, q: Vector2, reach: float = 0.0) -> bool:
	if mirror_blocks(tm, map.from_world(p), map.from_world(q)):
		return true
	if reach <= 0.0:
		return false
	for stub: PackedVector2Array in mirror_stubs(tm, map, minf(reach, map.hex_size * 0.5)):
		if Geometry2D.segment_intersects_segment(p, q, stub[0], stub[1]) != null:
			return true
	return false


## The mirror side of every Mirror stage as world edges (x, z pairs): the edges between its petal and the hexes
## outside the stage, as the table draws them.
static func mirror_edges(tm: TerrainMap, map: HexMap) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var petals: Dictionary[Vector2i, Vector2i] = mirror_petals(tm)
	for c: Vector2i in petals:
		var at: Vector2 = map.to_world(petals[c])
		for d: int in 6:
			if Hex.distance(petals[c] + Hex.DIRECTIONS[d], c) <= 1:
				continue
			# Edge (corner d-1, corner d) faces DIRECTIONS[d] (Hex.corner).
			out.append(PackedVector2Array([at + Hex.corner(d + 5, map.hex_size), at + Hex.corner(d, map.hex_size)]))
	return out


## Short pieces that carry each mirror side on past its two ends, `length` long, into the neighbouring petals.
static func mirror_stubs(tm: TerrainMap, map: HexMap, length: float) -> Array[PackedVector2Array]:
	var edges: Array[PackedVector2Array] = mirror_edges(tm, map)
	var out: Array[PackedVector2Array] = []
	for e: PackedVector2Array in edges:
		for i: int in 2:
			var end: Vector2 = e[i]
			var shared: bool = false
			for f: PackedVector2Array in edges:
				if f != e and (f[0].distance_to(end) < 0.001 or f[1].distance_to(end) < 0.001):
					shared = true
			if not shared:
				out.append(PackedVector2Array([end, end + (end - e[1 - i]).normalized() * length]))
	return out


## Whether `petal` is the mirror petal of a Mirror stage that `other` is not part of.
static func _mirror_side(tm: TerrainMap, petal: Vector2i, other: Vector2i) -> bool:
	if tm.at(petal) != Terrain.Type.MIRROR:
		return false
	var c: Vector2i = tm.center_of(petal)
	if petal != c + Hex.DIRECTIONS[tm.dir_of(petal)]:
		return false
	return not (tm.at(other) == Terrain.Type.MIRROR and tm.center_of(other) == c)


## The petal hex of every Mirror stage on the map: centre -> petal.
static func mirror_petals(tm: TerrainMap) -> Dictionary[Vector2i, Vector2i]:
	var out: Dictionary[Vector2i, Vector2i] = {}
	for a: Vector2i in tm.cells:
		if tm.at(a) == Terrain.Type.MIRROR:
			var c: Vector2i = tm.center_of(a)
			out[c] = c + Hex.DIRECTIONS[tm.dir_of(a)]
	return out


## Unit (x, z) vector of a hex direction.
static func wind_vector(dir: int) -> Vector2:
	return Hex.to_world(Hex.DIRECTIONS[posmod(dir, 6)], 1.0).normalized()


## Where a lone ball thrown from `from` along `dir` at `power` (0..1) goes, ignoring other balls:
## the same slow-down and pushes as BallBody, stepped at `dt`; `pace` under 1 is a ball at half speed. Returns the points it passes
## (the last one is where it stops) and stops early once it leaves the map after entering it.
static func roll_path(tm: TerrainMap, map: HexMap, tuning: PhysicsTuning, wt: int, from: Vector2,
		dir: Vector2, power: float, dt: float = 1.0 / 60.0, ignores: bool = false, pace: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	var p: Vector2 = from
	var v: Vector2 = dir.normalized() * tuning.launch_speed(wt) * pow(clampf(power, 0.0, 1.0), tuning.power_exponent) * pace
	var entered: bool = map.contains(map.from_world(from))
	for _i: int in 2400:
		v += push(tm, map, tuning, p, ignores) * dt
		var speed: float = v.length()
		var drop: float = tuning.deceleration * pace * (1.0 if ignores else friction(tm, tuning, map.from_world(p))) * dt
		if speed <= drop or speed < tuning.stop_speed:
			break
		v *= (speed - drop) / speed
		# A mirror side sends it straight back the way it came.
		if not ignores and mirror_crossed(tm, map, p, p + v * dt, tuning.radius(wt)):
			v = -v
		p += v * dt
		out.append(p)
		var inside: bool = map.contains(map.from_world(p))
		if inside:
			entered = true
		elif entered:
			break
	return out
