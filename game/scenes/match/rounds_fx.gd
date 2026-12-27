class_name RoundsFx
extends Node3D
## Fired rounds (Marko 2026-12-27, pick S2): they circle the hero that fired them until its battle is over. A won
## battle sends them into the losers one after another, any other end drops them on the floor.

## A round struck home.
signal hit(at: Vector3)

const RING := Vector2(1.25, 1.0)
const HIGH: float = 0.95
const SPIN: float = 4.5
const BIRTH: float = 0.1
const SHOT_TIME: float = 0.12
const SHOT_STEP: float = 0.07
## Decided, but nobody came to send them on: they fall after this long.
const WAIT_MOST: float = 9.0

## func(hero: String) -> BallBody, null when it is not on the table.
var ball: Callable

## {"node", "hero", "card", "age"} in the order they were fired; age is below 0 while it waits its turn.
var _all: Array[Dictionary] = []
var _t: float = 0.0
var _left: float = -1.0

static var _mats: Dictionary[String, StandardMaterial3D] = {}


## One more round for `hero`, from the play of `card`.
func add(hero: String, card: String) -> void:
	var node: Node3D = _round()
	node.visible = false
	add_child(node)
	var last: float = 0.0
	for r: Dictionary in _all:
		if r["hero"] == hero:
			last = minf(last, JsonUtil.as_float(r["age"]))
	_all.append({"node": node, "hero": hero, "card": card, "age": last - BIRTH})
	_left = -1.0


func count(hero: String) -> int:
	return _all.filter(func(r: Dictionary) -> bool: return r["hero"] == hero).size()


func is_empty() -> bool:
	return _all.is_empty()


## The battle is over: what still circles goes within WAIT_MOST, whoever says how.
func battle_over() -> void:
	if not _all.is_empty() and _left < 0.0:
		_left = WAIT_MOST


## The rounds of the `winners` fly at the `losers` in turn, everyone else's fall. Seconds until the last one is home.
func finish(winners: PackedStringArray, losers: PackedStringArray) -> float:
	var goals: Array[BallBody] = []
	for id: String in losers:
		var b: BallBody = ball.call(id)
		if b != null:
			goals.append(b)
	var n: int = 0
	for r: Dictionary in _all:
		var node: Node3D = r["node"]
		if winners.has(str(r["hero"])) and not goals.is_empty() and node.visible:
			_shoot(node, goals[n % goals.size()], SHOT_STEP * n)
			n += 1
		else:
			_fall(node)
	_all.clear()
	return SHOT_STEP * maxi(n - 1, 0) + SHOT_TIME if n > 0 else 0.0


## One round from hero `from` straight at hero `to` (a shot outside a battle).
func shoot_at(from: String, to: String) -> void:
	var a: BallBody = ball.call(from)
	var b: BallBody = ball.call(to)
	if a == null or b == null:
		return
	var node: Node3D = _round()
	add_child(node)
	node.position = a.global_position + Vector3(0, 0.8, 0)
	_shoot(node, b, 0.0)


func drop_all() -> void:
	finish(PackedStringArray(), PackedStringArray())


## `n` rounds of `card` round `hero` do not count (undone): that many fall. How many already fell is the caller's.
func drop(hero: String, card: String, n: int) -> void:
	for r: Dictionary in _all.duplicate():
		if n > 0 and r["hero"] == hero and r["card"] == card:
			_all.erase(r)
			var node: Node3D = r["node"]
			_fall(node)
			n -= 1


func clear() -> void:
	_all.clear()
	_left = -1.0
	for c: Node in get_children():
		c.queue_free()


func _process(delta: float) -> void:
	if _all.is_empty():
		return
	_t += delta
	if _left >= 0.0:
		_left -= delta
		if _left < 0.0:
			drop_all()
			return
	var at: Dictionary[String, int] = {}
	for r: Dictionary in _all:
		var id: String = r["hero"]
		var i: int = at.get(id, 0)
		at[id] = i + 1
		var node: Node3D = r["node"]
		var age: float = JsonUtil.as_float(r["age"]) + delta
		r["age"] = age
		var b: BallBody = ball.call(id)
		node.visible = age > 0.0 and b != null and b.visible
		if not node.visible:
			continue
		var k: float = minf(age / 0.15, 1.0)
		var g: float = _t * SPIN + TAU * i / count(id)
		var wide: float = maxf(b.radius() / 0.6, 1.0)
		node.position = b.global_position + Vector3(cos(g) * RING.x * wide * k, HIGH + 0.1 * sin(_t * 7.0 + i), sin(g) * RING.y * wide * k)
		node.rotation = Vector3(0, -g - PI / 2.0, 0)
		node.scale = Vector3.ONE * maxf(k, 0.05)


func _shoot(node: Node3D, at: BallBody, wait: float) -> void:
	var t: Tween = node.create_tween()
	t.tween_interval(wait + 0.001)
	t.tween_callback(func() -> void:
		if not is_instance_valid(at):
			node.queue_free()
			return
		var goal: Vector3 = at.global_position + Vector3(randf_range(-0.25, 0.25), 0.8 + randf_range(-0.3, 0.3), 0)
		if node.global_position.distance_to(goal) > 0.05:
			node.look_at(goal, Vector3.UP)
			node.rotate_object_local(Vector3.UP, PI / 2.0)
		node.scale = Vector3(1.8, 1, 1)
		_puff(node.global_position, Color("ffe08a"), 0.12, 0.1)
		var fly: Tween = node.create_tween()
		fly.tween_property(node, "global_position", goal, SHOT_TIME)
		fly.tween_callback(func() -> void:
			_puff(goal, Color("ffb347"), 0.1, 0.12)
			hit.emit(goal)
			node.queue_free()))


func _fall(node: Node3D) -> void:
	if not node.visible:
		node.queue_free()
		return
	var from: Vector3 = node.position
	var out: Vector3 = Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
	var turn: Vector3 = node.rotation + Vector3(randf_range(-3, 3), randf_range(-3, 3), 0)
	var was: Vector3 = node.rotation
	var t: Tween = node.create_tween()
	t.tween_method(func(k: float) -> void:
		node.position = Vector3(from.x, lerpf(from.y, 0.1, k * k), from.z) + out * k
		node.rotation = was.lerp(turn, k), 0.0, 1.0, 0.4)
	t.tween_method(func(k: float) -> void: node.position.y = 0.1 + 0.25 * sin(PI * k), 0.0, 1.0, 0.18)
	t.tween_interval(0.5)
	t.tween_property(node, "scale", Vector3.ONE * 0.01, 0.2)
	t.tween_callback(node.queue_free)


static func _round() -> Node3D:
	var n := Node3D.new()
	var case := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.1
	cy.bottom_radius = 0.1
	cy.height = 0.26
	cy.radial_segments = 16
	case.mesh = cy
	case.rotation.z = -PI / 2.0
	case.material_override = _mat(Color("ffc23a"), 0.5)
	n.add_child(case)
	var tip := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.1
	sp.height = 0.3
	sp.radial_segments = 16
	sp.rings = 8
	tip.mesh = sp
	tip.rotation.z = -PI / 2.0
	tip.position.x = 0.13
	tip.material_override = _mat(Color("d9843a"), 0.3)
	n.add_child(tip)
	return n


static func _mat(c: Color, glow: float) -> StandardMaterial3D:
	var key: String = c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = 0.3
		m.roughness = 0.35
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


func _puff(at: Vector3, c: Color, r: float, secs: float) -> void:
	var b := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = r
	sp.height = r * 2.0
	b.mesh = sp
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 3.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b.material_override = m
	add_child(b)
	b.global_position = at
	var t: Tween = b.create_tween().set_parallel()
	t.tween_property(b, "scale", Vector3.ONE * 2.1, secs)
	t.tween_property(m, "albedo_color:a", 0.0, secs)
	t.chain().tween_callback(b.queue_free)
