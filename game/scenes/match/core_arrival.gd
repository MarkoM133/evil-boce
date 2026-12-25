class_name CoreArrival
extends Node3D
## One of Bochet's cores comes onto the table (GDD 10a, pick L3c): a whirl opens in the middle, throws the core out, it
## circles wider and wider, drops on its space and rolls to rest like a coin, and the crystal closes on it. When the
## next turn begins the crystal bursts.

## Out of the whirl, down on the table, lying still, the crystal shut; the whole of it.
const OUT: float = 0.75
const DOWN: float = 3.5
const STILL: float = 4.45
const SHUT: float = 5.1
const LASTS: float = 7.0
## The crystal trembles, then flies apart.
const TREMBLE: float = 0.3
const BURST: float = 0.75

## func(strength: float): the camera shakes.
var shake: Callable = Callable()


func clear() -> void:
	for c: Node in get_children():
		c.queue_free()


## Core `kind` comes from the middle `from` down to `land`; `shut` is called when the crystal is closed, and the
## table's own core may stand there.
func fly(kind: String, from: Vector3, land: Vector3, far: float, down: Vector3, shut: Callable) -> void:
	var root := Node3D.new()
	add_child(root)
	var hole: MeshInstance3D = _whirl(4.4)
	root.add_child(hole)
	hole.position = from + Vector3(0, 0.05, 0)
	var chip: Node3D = CoreLooks.token(kind, false)
	root.add_child(chip)
	var strip := ImmediateMesh.new()
	root.add_child(_tail(strip))
	var been: Array[Vector3] = []
	var ice: Array[Node3D] = CoreLooks.crystal()
	var rest: Array[Transform3D] = []
	for piece: Node3D in ice:
		root.add_child(piece)
		piece.position += land + Vector3(0, 0.06, 0)
		rest.append(piece.transform)
		piece.visible = false
	var out: Vector3 = land - from
	var wide: float = Vector2(out.x, out.z).length()
	var aim: float = atan2(out.z, out.x)
	var said: Array[bool] = [false, false, false]
	var step: Callable = func(s: float) -> void:
		var open: float = (1.0 - pow(1.0 - clampf((s - 0.05) / 0.7, 0.0, 1.0), 3.0)) * (1.0 - smoothstep(1.55, 2.15, s))
		(hole.material_override as ShaderMaterial).set_shader_parameter("open", maxf(open, 0.001))
		hole.visible = open > 0.01
		chip.visible = s >= OUT
		if s >= OUT and s < STILL:
			# Round the whirl, fast at first; the last bit of the round is the fall.
			var e: float = 1.0 - pow(1.0 - clampf((s - OUT) / (DOWN - OUT), 0.0, 1.0), 1.55)
			var ang: float = aim - TAU * 2.75 * (1.0 - e)
			# A space near the middle still gets its wide round.
			var r: float = wide * smoothstep(0.02, 1.0, e) + maxf(5.0 - wide, 0.0) * sin(PI * e)
			var y: float = lerpf(-0.9, 2.9, 1.0 - pow(1.0 - clampf((s - OUT) / 0.4, 0.0, 1.0), 3.0))
			y = lerpf(y, 0.06, pow(clampf((s - DOWN + 0.4) / 0.4, 0.0, 1.0), 2.0))
			var lean: float = 0.5 * smoothstep(0.95, 1.35, s) * (1.0 - smoothstep(DOWN - 0.3, DOWN, s))
			var after: float = s - DOWN
			if after > 0.0:
				# One bounce, then it rolls round on its edge like a coin and lies flat.
				var hop: float = clampf(after / 0.24, 0.0, 1.0)
				lean = 0.3 * pow(1.0 - clampf(after / 0.9, 0.0, 1.0), 1.4)
				y = 0.06 + 2.8 * hop * (1.0 - hop) + 0.84 * sin(lean)
			var way: float = ang if after <= 0.0 else aim + after * 17.0
			chip.position = from + Vector3(cos(ang) * r, y, sin(ang) * r)
			chip.basis = Basis(Vector3(-sin(way), 0, cos(way)), lean) \
				* Basis(Vector3.UP, -TAU * 5.0 * (1.0 - pow(1.0 - clampf((s - OUT) / 3.4, 0.0, 1.0), 1.7)))
			been.push_front(chip.position)
			while been.size() > (13 if after <= 0.0 else maxi(been.size() - 2, 1)):
				been.pop_back()
			_draw_tail(strip, been, chip.position)
		elif s >= STILL:
			strip.clear_surfaces()
			chip.transform = Transform3D(Basis.IDENTITY, land + Vector3(0, 0.06, 0))
			for i: int in ice.size():
				var g: float = clampf((s - STILL - 0.02 - 0.045 * i) / 0.24, 0.0, 1.0)
				ice[i].visible = g > 0.0
				ice[i].transform = rest[i].scaled_local(Vector3.ONE * maxf(MineFx.pop(g), 0.01))
		if s >= OUT and not said[0]:
			said[0] = true
			_shake(0.25)
		if s >= DOWN and not said[1]:
			said[1] = true
			_shake(0.3)
		if s >= STILL and not said[2]:
			said[2] = true
			_words(kind, "LOCKED UNTIL NEXT TURN", land, far, down, LASTS - STILL)
	step.call(0.0)
	var t: Tween = root.create_tween()
	t.tween_method(step, 0.0, SHUT, SHUT)
	t.tween_callback(func() -> void:
		shut.call()
		root.queue_free())


## The crystal over the core `kind` at `at` trembles and bursts; `open` as it does.
func burst(kind: String, at: Vector3, far: float, down: Vector3, open: Callable) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = at + Vector3(0, 0.06, 0)
	var chip: Node3D = CoreLooks.token(kind, false)
	root.add_child(chip)
	var ice: Array[Node3D] = CoreLooks.crystal()
	var rest: Array[Transform3D] = []
	for piece: Node3D in ice:
		root.add_child(piece)
		rest.append(piece.transform)
	var t: Tween = root.create_tween()
	t.tween_method(func(s: float) -> void: root.position.x = at.x + sin(s * 90.0) * 0.05, 0.0, TREMBLE, TREMBLE)
	t.tween_callback(func() -> void:
		root.position.x = at.x
		chip.hide()
		_shake(0.2)
		_words(kind, "", at, far, down, 1.6)
		open.call())
	t.tween_method(func(k: float) -> void:
		for i: int in ice.size():
			var from: Transform3D = rest[i]
			var a: float = TAU * i / ice.size() + 0.7
			var out := Vector3(from.origin.x, 0, from.origin.z)
			out = out.normalized() if out.length() > 0.15 else Vector3(cos(a), 0, sin(a)) * 0.4
			var q: float = k * 1.1
			ice[i].position = from.origin + out * 2.6 * q + Vector3(0, 3.6 * q - 5.4 * q * q, 0)
			ice[i].basis = Basis(Vector3(sin(a), 0.3, cos(a)).normalized(), q * 5.0) * from.basis * Basis.from_scale(Vector3.ONE * maxf(1.0 - k * 0.75, 0.02))
		, 0.0, 1.0, BURST)
	t.tween_callback(root.queue_free)


func _shake(k: float) -> void:
	if shake.is_valid():
		shake.call(k)


func _words(kind: String, low: String, at: Vector3, far: float, down: Vector3, stay: float) -> void:
	var size: float = far / 1.44
	var all: Array[Node3D] = [JO1Looks.tag(str(CoreLooks.NAMES.get(kind, "")), Color("2a1160"), Color("f3ecff"), size)]
	if not low.is_empty():
		all.append(JO1Looks.tag(low, Color("0d0b0a"), Color("dccbff"), 0.66 * size))
	for i: int in all.size():
		var n: Node3D = all[i]
		add_child(n)
		n.position = at + Vector3(0, 0.15, 0) + down * (1.2 + (0.55 + 0.85 * i) * size)
		n.scale = Vector3.ONE * 0.01
		var t: Tween = n.create_tween()
		t.tween_property(n, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(maxf(stay - 0.4, 0.1))
		t.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2)
		t.tween_callback(n.queue_free)


func _tail(strip: ImmediateMesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = strip
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a := StandardMaterial3D.new()
	a.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	a.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	a.vertex_color_use_as_albedo = true
	a.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = a
	return m


func _draw_tail(strip: ImmediateMesh, been: Array[Vector3], head: Vector3) -> void:
	strip.clear_surfaces()
	if been.size() < 3:
		return
	strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in been.size():
		var t: float = 1.0 - float(i) / (been.size() - 1)
		var way: Vector3 = been[maxi(i - 1, 0)] - been[mini(i + 1, been.size() - 1)]
		var side: Vector3 = Vector3(-way.z, 0, way.x).normalized() * 0.62 * t
		# Clear of the core itself: it starts just behind it.
		var behind: float = smoothstep(0.7, 1.5, been[i].distance_to(head))
		for d: float in [-1.0, 1.0]:
			strip.surface_set_color(Color(0.5, 0.26, 0.95, 0.42 * t * behind))
			strip.surface_add_vertex(been[i] + side * d - Vector3(0, 0.12, 0))
	strip.surface_end()


static func _whirl(half: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(half * 2.0, half * 2.0)
	m.mesh = pl
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float ns(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
float fb(vec2 p) { return ns(p) * 0.5 + ns(p*2.1) * 0.3 + ns(p*4.3) * 0.2; }
uniform float open = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + (1.0 - r) * 3.6 - TIME * 2.2;
	vec2 q = vec2(cos(a), sin(a)) * r * 3.2;
	float n = fb(q + vec2(TIME * 0.12, 0.0));
	float s = smoothstep(0.36, 0.72, n) * smoothstep(open, open * 0.72, r);
	float hole = smoothstep(open * 0.55, 0.0, r);
	ALBEDO = mix(mix(vec3(0.05, 0.01, 0.13), vec3(0.62, 0.36, 1.0), smoothstep(0.45, 0.8, n)), vec3(0.02, 0.0, 0.05), hole * 0.8);
	ALPHA = max(s * 0.92, hole * 0.95);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	m.material_override = mat
	return m
