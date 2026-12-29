class_name DQ3Fx
extends Node3D
## What the DQ3 mechanics put on the table over the heroes, drawn from the state: the Z's beside a hero that sleeps, the
## core over a hero on its last stand with the red dashed edge of what it will hit (pick C2), and the blast (pick C1).
## The Power taken from an undone card runs as sparks into the hero that took it (pick P7, `take_power`).

const BLAST_TIME: float = 1.3
const SPARKS: int = 40
const SPARK_TAIL: int = 4
const SPARK_TIME: float = 1.03

## Where a hero's ball and the top of its head are: Callable(hero id) -> [Vector3 ball, float radius, Vector3 head, bool shown].
var where: Callable
var map: HexMap
var _sleep: Dictionary[String, Node3D] = {}
var _stand: Dictionary[String, Node3D] = {}
var _edges: Dictionary[String, MeshInstance3D] = {}
var _edge_keys: Dictionary[String, String] = {}
var _seen: int = -1
var _t: float = 0.0
var _runs: Array[Dictionary] = []


func sync(state: GameState, engine: RulesEngine, quiet: bool) -> void:
	var asleep: Array[String] = []
	for m: Dictionary in state.lasting:
		if str(m.get("kind", "")) == "sleep":
			asleep.append(str(m.get("hero", "")))
	_keep(_sleep, asleep, DQ3Looks.zzz)
	var standing: Array[String] = []
	for h: HeroState in state.heroes:
		var stand: Dictionary = engine.last_stand(state, h)
		if stand.is_empty() or h.is_ko():
			continue
		standing.append(h.id)
		var reach: int = JsonUtil.as_int(stand.get("reach", 0))
		var key: String = "%s|%d" % [h.hex, reach] if h.is_on_map() else ""
		if _edge_keys.get(h.id, "") != key:
			_drop_edge(h.id)
			_edge_keys[h.id] = key
			if not key.is_empty():
				var edge: MeshInstance3D = DQ3Looks.zone(map, _around(h.hex, reach), DQ3Looks.RED, 0.0, 0.1, true)
				add_child(edge)
				_edges[h.id] = edge
	for id: String in _edge_keys.keys():
		if not standing.has(id):
			_drop_edge(id)
	_keep(_stand, standing, DQ3Looks.last_core)
	var n: int = state.log.size()
	if not quiet and _seen >= 0 and n >= _seen:
		for i: int in range(_seen, n):
			var e: Dictionary = state.log[i]
			if str(e.get("type", "")) == "last_stand_blast" and not JsonUtil.as_array(e.get("hex", [])).is_empty():
				_blast(JsonUtil.as_hex(e["hex"]), JsonUtil.as_int(e.get("reach", 0)))
	_seen = n
	_follow()


func _around(at: Vector2i, reach: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for a: Vector2i in Hex.spiral(at, reach):
		if map.contains(a):
			out.append(a)
	return out


func _drop_edge(id: String) -> void:
	if _edges.has(id):
		_edges[id].queue_free()
		_edges.erase(id)
	_edge_keys.erase(id)


func _keep(have: Dictionary[String, Node3D], want: Array[String], make: Callable) -> void:
	for id: String in have.keys():
		if not want.has(id):
			have[id].queue_free()
			have.erase(id)
	for id: String in want:
		if not have.has(id):
			var made: Node3D = make.call()
			add_child(made)
			have[id] = made


func _process(delta: float) -> void:
	_t += delta
	_follow()
	for i: int in range(_runs.size() - 1, -1, -1):
		if not _run_sparks(_runs[i], delta):
			_runs.remove_at(i)


func _follow() -> void:
	for id: String in _sleep:
		var w: Array = where.call(id)
		var node: Node3D = _sleep[id]
		node.visible = w[3]
		var head: Vector3 = w[2]
		var r: float = w[1]
		for i: int in node.get_child_count():
			# Each goes up a little and comes again, one after the other.
			var k: float = fposmod(_t * 0.45 - i * 0.22, 1.0)
			var z: Label3D = node.get_child(i)
			z.position = head + Vector3(r * 0.75 + i * 0.36 + k * 0.1, 0.12 + i * 0.42 + k * 0.22, 0)
			z.modulate.a = clampf(minf(k * 6.0, (1.0 - k) * 4.0), 0.35, 1.0)
	for id: String in _stand:
		var w: Array = where.call(id)
		var head: Vector3 = w[2]
		_stand[id].visible = w[3]
		_stand[id].position = head + Vector3(0, 0.62, 0)
		_stand[id].rotation.y = _t * 1.4
		# It beats, as something about to go off does.
		_stand[id].scale = Vector3.ONE * (1.0 + 0.07 * pow(maxf(sin(_t * 5.0), 0.0), 3.0))
		if _edges.has(id):
			_edges[id].visible = w[3]


## C1: what it hits lights up red, the core swells and bursts, and a ring runs out to the edge.
func _blast(at: Vector2i, reach: int) -> void:
	var k: float = GameSettings.anim_scale()
	var field: MeshInstance3D = DQ3Looks.zone(map, _around(at, reach), DQ3Looks.RED, 0.16, 0.13, false)
	add_child(field)
	var fm: StandardMaterial3D = field.material_override
	var middle: Vector2 = map.to_world(at)
	var core: Node3D = DQ3Looks.last_core()
	core.position = Vector3(middle.x, 1.9, middle.y)
	add_child(core)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.94
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	var hot: StandardMaterial3D = CoreLooks._mat(Color("ff6a3a"), 0.4, 0.0, 2.6)
	hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = hot
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(middle.x, 0.25, middle.y)
	ring.visible = false
	add_child(ring)
	var far: float = map.to_world(at + Vector2i(reach, 0)).distance_to(middle) + 0.8
	var t: Tween = create_tween()
	t.tween_property(core, "scale", Vector3.ONE * 2.1, 0.32 * k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(core, "position:y", 0.9, 0.32 * k).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		core.visible = false
		ring.visible = true
		burst.emit())
	t.tween_method(func(f: float) -> void:
		ring.scale = Vector3(lerpf(0.6, far, f), 1.0 + 3.0 * (1.0 - f), lerpf(0.6, far, f))
		hot.albedo_color.a = 1.0 - f * f, 0.0, 1.0, 0.42 * k).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(fm, "albedo_color:a", 0.0, (BLAST_TIME - 0.74) * k)
	t.tween_callback(func() -> void:
		field.queue_free()
		core.queue_free()
		ring.queue_free())


signal burst


## P7: sparks run from `from` (the undone card) into hero `id`; `landed` is called when the last one is in.
func take_power(from: Vector3, id: String, landed: Callable) -> void:
	var bits: Array[Array] = []
	for i: int in SPARKS:
		var r: float = 0.05 + 0.045 * float(i * 7 % 5) / 4.0
		var c: Color = DQ3Looks.GAIN if i % 3 > 0 else Color.WHITE
		var tail: Array[MeshInstance3D] = []
		for j: int in SPARK_TAIL:
			var s: MeshInstance3D = DQ3Looks.spark(Color(c, 1.0 - j * 0.24), r * (1.0 - j * 0.18))
			s.visible = false
			add_child(s)
			tail.append(s)
		bits.append([tail, 0.55 * i / SPARKS, Vector3(0.35 * sin(i * 5.1), 0.7 * sin(i * 2.4), 0.3), 0.55 + 0.45 * sin(i * 1.7)])
	_runs.append({"bits": bits, "from": from, "hero": id, "for": 0.0, "landed": landed})


func _run_sparks(run: Dictionary, delta: float) -> bool:
	var t: float = JsonUtil.as_float(run["for"]) + delta / maxf(GameSettings.anim_scale(), 0.01)
	run["for"] = t
	var from: Vector3 = run["from"]
	var w: Array = where.call(str(run["hero"]))
	var ball: Vector3 = w[0]
	var to: Vector3 = ball + Vector3(0, 0.9, 0)
	var bits: Array[Array] = run["bits"]
	var over: bool = t >= SPARK_TIME
	for b: Array in bits:
		var tail: Array[MeshInstance3D] = b[0]
		var late: float = b[1]
		var off: Vector3 = b[2]
		var high: float = b[3]
		for j: int in tail.size():
			if over:
				tail[j].queue_free()
				continue
			var u: float = clampf((t - late - j * 0.018) / 0.42, 0.0, 1.0)
			tail[j].visible = u > 0.0 and u < 1.0
			u = smoothstep(0.0, 1.0, u)
			tail[j].position = (from + off).lerp(to, u) + Vector3(0, sin(PI * u) * high, 0.2)
	if over:
		var landed: Callable = run["landed"]
		landed.call()
	return not over
