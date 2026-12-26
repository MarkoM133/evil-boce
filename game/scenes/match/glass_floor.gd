class_name GlassFloor
extends Node3D
## The glass of a Mirror stage (GDD 6, Marko 2026-12-26, pick S1): the whole stage is one sheet of it, with the balls
## mirrored in it. The hero it protects has a ring in its player's colour under it; the energy that waits in the glass
## lies round it in 14 places. It breaks under a hit (the bits fly, the energy jumps out and dies) or gives way by itself
## (the bits drop, the energy goes over into the stage's edge). The match says when (RulesEngine's events), this only
## draws it, and frees itself once it is broken.

## How high over the table the glass lies; what stands on the stage is drawn that much higher (TerrainPhysics.height).
const TOP: float = TerrainPhysics.GLASS_TOP
const PLACES: int = 14
const RIM := Color("dff1fb")
## The energy is over in the stage's edge this long after the glass gave way.
const POURED: float = 0.5
const HEXES: String = """
uniform vec2 hx[7]; uniform float hs = 0.97;
bool inside(vec2 q) {
	for (int i = 0; i < 7; i++) {
		vec2 p = abs(q - hx[i]);
		if (max(p.x, p.x * 0.5 + p.y * 0.8660254) < hs * 0.8660254) { return true; }
	}
	return false;
}
"""
const GLASS: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
varying vec3 wp;
uniform float glow = 0.0;
uniform float fade = 1.0;
uniform float side = 0.0;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = fract((wp.x * 0.8 - wp.z * 0.7) / 4.2 - TIME * 0.10);
	float glare = smoothstep(0.0, 0.01, g) * (1.0 - smoothstep(0.10, 0.115, g))
		+ 0.55 * smoothstep(0.14, 0.15, g) * (1.0 - smoothstep(0.18, 0.19, g));
	vec3 col = mix(vec3(0.30, 0.50, 0.68), vec3(0.93, 0.98, 1.0), glare * 0.75);
	float a = 0.34 + glare * 0.26;
	if (side > 0.5) { col = vec3(0.80, 0.92, 1.0); a = 0.85; }
	ALBEDO = mix(col, vec3(1.0), glow);
	ALPHA = mix(a, 1.0, glow * 0.8) * fade;
}
"""
const CRACK: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
varying vec3 wp;
uniform vec2 at;
uniform float reach = 0.0;
%s
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (!inside(wp.xz) || distance(wp.xz, at) > reach) { discard; }
	ALBEDO = vec3(0.96, 0.99, 1.0);
	ALPHA = 0.92;
}
"""
## A ball seen in the glass: the same ball upside down under it, drawn only where one looks through the stage.
const UNDER: String = """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never;
uniform vec4 col : source_color;
uniform float top = 0.1;
uniform float fade = 1.0;
varying vec3 wp;
varying vec3 wn;
%s
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec3 ray = wp - CAMERA_POSITION_WORLD;
	float k = (top - CAMERA_POSITION_WORLD.y) / ray.y;
	vec3 p = CAMERA_POSITION_WORLD + ray * k;
	if (k > 1.0 || !inside(p.xz)) { discard; }
	ALBEDO = col.rgb * (0.45 + 0.5 * clamp(-wn.y, 0.0, 1.0));
	ALPHA = 0.55 * fade;
	vec4 cp = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p - ray * 0.003, 1.0);
	DEPTH = cp.z / cp.w;
}
"""

static var _shaders: Dictionary[String, Shader] = {}
static var _gems: Dictionary[String, Texture2D] = {}

## The stage's middle hex; the match draws the glass again when the stage has moved.
var center: Vector2i
## func() -> Array: the balls of the table, [[Node3D, radius, Color, shown], …].
var balls: Callable
var broken: bool = false
## Energy that lies in it now.
var count: int = 0

var _mid: Vector2
var _size: float = 1.0
## Where the hero on it stands; the middle of the stage while nobody does.
var _at: Vector2
var _cells: PackedVector2Array = PackedVector2Array()
var _sheet: MeshInstance3D
var _rim: MeshInstance3D
var _cracks: MeshInstance3D
var _crack_mat: ShaderMaterial
var _reach: float = 0.0
var _crack_tween: Tween
var _ring: MeshInstance3D
var _team: int = 0
var _places: Array[Sprite3D] = []
var _full: Array[Sprite3D] = []
var _under: Array[MeshInstance3D] = []


func setup(center_: Vector2i, mid: Vector2, size: float, balls_: Callable) -> void:
	center = center_
	balls = balls_
	_mid = mid
	_at = mid
	_size = size
	_cells = PackedVector2Array([mid])
	for i: int in 6:
		_cells.append(mid + Hex.corner(i, size) + Hex.corner(i + 1, size))
	_sheet = MeshInstance3D.new()
	_sheet.mesh = _flat(_cells)
	_sheet.position.y = TOP
	_sheet.material_override = _mat(GLASS)
	_add(_sheet)
	_rim = MeshInstance3D.new()
	_rim.mesh = _rim_mesh()
	var side: ShaderMaterial = _mat(GLASS)
	side.set_shader_parameter("side", 1.0)
	_rim.material_override = side
	_add(_rim)
	for i: int in PLACES:
		var e: Sprite3D = _gem(false, 0)
		e.position = _place(i)
		add_child(e)
		_places.append(e)


## It comes over the stage as that is turned up.
func appear() -> void:
	for mi: MeshInstance3D in [_sheet, _rim]:
		var mat: ShaderMaterial = mi.material_override
		create_tween().tween_method(func(k: float) -> void:
			mat.set_shader_parameter("fade", k)
			mat.set_shader_parameter("glow", 1.0 - k), 0.0, 1.0, 0.45)
	for i: int in PLACES:
		_places[i].scale = Vector3.ONE * 0.01
		var t: Tween = _places[i].create_tween()
		t.tween_interval(0.2 + i * 0.02)
		t.tween_property(_places[i], "scale", Vector3.ONE, 0.15)


## The hero it protects stands at `at`; a ball of `radius`, its player's team `team`.
func hold(at: Vector2, radius: float, team: int) -> void:
	_team = team
	if _ring == null:
		_ring = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Palette.team(team).lightened(0.25)
		_ring.material_override = mat
		_add(_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 1.12
	torus.outer_radius = radius * 1.30
	torus.rings = 48
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.scale.y = 0.15
	_ring.position = Vector3(at.x, TOP + 0.02, at.y)
	if not at.is_equal_approx(_at):
		_at = at
		if _cracks != null:
			_cracks.queue_free()
			_cracks = null
		if _reach > 0.0:
			_crack(_reach, 0.0)


## So much energy lies in it. New energy drops in one by one unless `now`.
func energy(n: int, now: bool) -> void:
	var want: int = clampi(n, 0, PLACES)
	while count > want:
		count -= 1
		var gone: Sprite3D = _full.pop_back()
		gone.queue_free()
	var first: int = count
	while count < want:
		var g: Sprite3D = _gem(true, _team)
		add_child(g)
		_full.append(g)
		var at: Vector3 = _place(count) + Vector3(0, 0.02, 0)
		g.position = at
		if not now:
			g.position = at + Vector3(0, 2.4, 0)
			g.scale = Vector3.ONE * 0.01
			var t: Tween = g.create_tween()
			t.tween_interval((count - first) * 0.07)
			t.tween_property(g, "scale", Vector3.ONE * 1.25, 0.05)
			t.tween_property(g, "position", at, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			t.tween_property(g, "scale", Vector3.ONE, 0.12)
		count += 1


## The turn it gives way in has begun: the first cracks run out from under the hero.
func due(now: bool) -> void:
	if _reach <= 0.0:
		_crack(1.7 * _size, 0.0 if now else 0.6)


## Broken before its time: the bits fly away along `push`, the energy jumps out and goes dark.
func shatter(push: Vector2) -> void:
	if broken:
		return
	broken = true
	_crack(6.0 * _size, 0.06)
	await get_tree().create_timer(0.09).timeout
	_fall_apart(push, true)
	for i: int in _full.size():
		var g: Sprite3D = _full[i]
		var from: Vector3 = g.position
		var out: Vector2 = (Vector2(from.x, from.z) - _at).normalized().rotated(randf_range(-0.4, 0.4)) * randf_range(1.0, 2.2) + push * 0.4
		var to: Vector3 = from + Vector3(out.x, 0, out.y)
		var t: Tween = g.create_tween()
		t.tween_method(func(k: float) -> void:
			g.position = from.lerp(to, k) + Vector3(0, 5.0 * k * (1.0 - k), 0)
			g.rotation = Vector3(k * TAU, k * 5.0, 0), 0.0, 1.0, 0.55)
		t.tween_property(g, "modulate", Color(0.25, 0.25, 0.27), 0.18)
		t.tween_interval(0.25)
		t.tween_property(g, "scale", Vector3.ONE * 0.01, 0.25)
	_leave()


## It gives way by itself: the bits drop, and the energy goes over to `to` (points on the table, one for each).
func give_way(to: PackedVector2Array) -> void:
	if broken:
		return
	broken = true
	_crack(6.0 * _size, 0.25)
	await get_tree().create_timer(0.27).timeout
	_fall_apart(Vector2.ZERO, false)
	for i: int in _full.size():
		var g: Sprite3D = _full[i]
		var from: Vector3 = g.position
		var goal: Vector3 = Vector3(to[i].x, 0.12, to[i].y) if i < to.size() else from
		var t: Tween = g.create_tween()
		t.tween_interval(0.12 + i * 0.05)
		t.tween_method(func(k: float) -> void:
			g.position = from.lerp(goal, k) + Vector3(0, 2.4 * k * (1.0 - k), 0)
			g.scale = Vector3.ONE * lerpf(1.0, 0.7, k), 0.0, 1.0, 0.36)
		t.tween_property(g, "scale", Vector3.ONE * 0.01, 0.08)
	_leave()


func _leave() -> void:
	await get_tree().create_timer(2.0).timeout
	queue_free()


func _process(_delta: float) -> void:
	if broken or not balls.is_valid():
		return
	var shown: Array = balls.call()
	while _under.size() < shown.size():
		var mi := MeshInstance3D.new()
		mi.mesh = SphereMesh.new()
		var mat: ShaderMaterial = _mat(UNDER % HEXES, true)
		mat.set_shader_parameter("top", TOP)
		mat.render_priority = 2
		mi.material_override = mat
		mi.extra_cull_margin = 20.0
		_add(mi)
		_under.append(mi)
	for i: int in _under.size():
		var on: bool = false
		if i < shown.size():
			var b: Array = shown[i]
			var node: Node3D = b[0]
			var p: Vector3 = node.global_position
			on = JsonUtil.as_bool(b[3]) and Vector2(p.x, p.z).distance_to(_mid) < 5.0 * _size
			if on:
				var ball: SphereMesh = _under[i].mesh
				ball.radius = JsonUtil.as_float(b[1])
				ball.height = ball.radius * 2.0
				var col: Color = b[2]
				var mat: ShaderMaterial = _under[i].material_override
				mat.set_shader_parameter("col", col)
				_under[i].global_position = Vector3(p.x, 2.0 * TOP - p.y, p.z)
		_under[i].visible = on


# --- pieces ---------------------------------------------------------------------------------------------

func _add(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _place(i: int) -> Vector3:
	var p: Vector2 = _mid + Vector2.from_angle(TAU * (i + 0.5) / PLACES - PI * 0.5) * 1.86 * _size
	return Vector3(p.x, 0.055, p.y)


func _mat(code: String, hexes: bool = false) -> ShaderMaterial:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[code]
	if hexes:
		mat.set_shader_parameter("hx", _cells)
		mat.set_shader_parameter("hs", 0.97 * _size)
	return mat


## One energy: an empty place, or full in the team's colour.
func _gem(full: bool, team: int) -> Sprite3D:
	var key: String = "%s%d" % [full, team]
	if not _gems.has(key):
		_gems[key] = JO1Looks.texture('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96">'
			+ '<path d="M48 5L91 48L48 91L5 48Z" fill="%s" fill-opacity="%s" stroke="%s" stroke-width="7"/>%s</svg>' % [
				"#" + Palette.team(team).lightened(0.12).to_html(false) if full else "#0b1016", "1" if full else "0.35",
				"#ffffff" if full else "#cfe2ee", '<path d="M54 20L30 53H45L41 76L66 42H51Z" fill="#fff"/>' if full else ""])
	var s := Sprite3D.new()
	s.texture = _gems[key]
	s.axis = Vector3.AXIS_Y
	s.shaded = false
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.render_priority = 1
	s.pixel_size = 0.52 * _size / 96.0
	return s


## Flat hexes round `at`, one mesh.
func _flat(at: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for h: Vector2 in at:
		for k: int in 6:
			for v: Vector2 in [h, h + Hex.corner(k, _size), h + Hex.corner(k + 1, _size)]:
				st.add_vertex(Vector3(v.x, 0, v.y))
	return st.commit()


## The pale edge the glass has all round the stage.
func _rim_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for h: Vector2 in _cells:
		for k: int in 6:
			var a: Vector2 = h + Hex.corner(k, _size)
			var b: Vector2 = h + Hex.corner(k + 1, _size)
			var outer: bool = true
			for o: Vector2 in _cells:
				if o != h and ((a + b) * 0.5).distance_to(o) < 0.95 * _size:
					outer = false
			if not outer:
				continue
			var lo_a := Vector3(a.x, 0.02, a.y)
			var lo_b := Vector3(b.x, 0.02, b.y)
			var in_a: Vector2 = a.lerp(h, 0.05)
			var in_b: Vector2 = b.lerp(h, 0.05)
			var hi_a := Vector3(in_a.x, TOP + 0.012, in_a.y)
			var hi_b := Vector3(in_b.x, TOP + 0.012, in_b.y)
			for v: Vector3 in [lo_a, lo_b, hi_b, lo_a, hi_b, hi_a]:
				st.add_vertex(v)
	return st.commit()


## The cracks run out from under the hero as far as `far`.
func _crack(far: float, takes: float) -> void:
	if _cracks == null:
		_cracks = MeshInstance3D.new()
		_cracks.mesh = _crack_mesh()
		_crack_mat = _mat(CRACK % HEXES, true)
		_crack_mat.set_shader_parameter("at", _at)
		_crack_mat.set_shader_parameter("reach", 0.0)
		_crack_mat.render_priority = 3
		_cracks.material_override = _crack_mat
		_add(_cracks)
	var from: float = _reach if takes > 0.0 else far
	_reach = far
	if _crack_tween != null:
		_crack_tween.kill()
	_crack_mat.set_shader_parameter("reach", from)
	if takes > 0.0:
		_crack_tween = create_tween()
		_crack_tween.tween_method(func(k: float) -> void: _crack_mat.set_shader_parameter("reach", k), from, far, takes) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)


func _crack_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line: Callable = func(a: Vector2, b: Vector2, w: float) -> void:
		var s: Vector2 = (b - a).normalized().orthogonal() * w
		for v: Vector2 in [a - s, a + s, b + s, a - s, b + s, b - s]:
			st.add_vertex(Vector3(v.x, TOP + 0.02, v.y))
	var thick: float = 0.03 * _size
	var step: float = 0.42 * _size
	for i: int in 11:
		var d: float = TAU * (i + rng.randf_range(-0.3, 0.3)) / 11.0
		var p: Vector2 = _at
		for k: int in 12:
			var q: Vector2 = p + Vector2.from_angle(d + rng.randf_range(-0.5, 0.5)) * step
			line.call(p, q, thick * (1.0 - k / 16.0))
			if rng.randf() < 0.45:
				var turn: float = rng.randf_range(0.6, 1.3) * (1.0 if rng.randf() < 0.5 else -1.0)
				line.call(q, q + Vector2.from_angle(d + turn) * step * 1.3, thick * 0.6)
			p = q
	return st.commit()


## The sheet gives place to its bits, cut round the hero, and they fall: thrown up and away by a hit, else in place.
func _fall_apart(push: Vector2, hard: bool) -> void:
	_sheet.visible = false
	_rim.visible = false
	_cracks.visible = false
	if _ring != null:
		_ring.visible = false
	for mi: MeshInstance3D in _under:
		mi.visible = false
	for s: Sprite3D in _places:
		s.visible = false
	for q: PackedVector2Array in _bits():
		_drop(q, push, hard)


func _bits() -> Array[PackedVector2Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var n: int = 13
	var rings: Array[float] = [0.0, 0.45, 1.05, 1.9, 3.0, 5.0]
	var ways: Array[float] = []
	for i: int in n:
		ways.append(TAU * (i + rng.randf_range(-0.3, 0.3)) / n)
	var points: Array[PackedVector2Array] = []
	for r: int in rings.size():
		var row := PackedVector2Array()
		for i: int in n + 1:
			row.append(_at + Vector2.from_angle(ways[i % n] + (0.12 if r % 2 == 1 else -0.08)) * rings[r] * _size)
		points.append(row)
	var out: Array[PackedVector2Array] = []
	for r: int in rings.size() - 1:
		for i: int in n:
			var cell := PackedVector2Array([points[r][i], points[r + 1][i], points[r + 1][i + 1]])
			if r > 0:
				cell.append(points[r][i + 1])
			for h: Vector2 in _cells:
				var hex := PackedVector2Array()
				for k: int in 6:
					hex.append(h + Hex.corner(k, _size))
				for q: PackedVector2Array in Geometry2D.intersect_polygons(cell, hex):
					if q.size() >= 3:
						out.append(q)
	return out


func _drop(q: PackedVector2Array, push: Vector2, hard: bool) -> void:
	var mid := Vector2.ZERO
	for v: Vector2 in q:
		mid += v / q.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(1, q.size() - 1):
		for v: Vector2 in [q[0], q[i], q[i + 1]]:
			st.add_vertex(Vector3(v.x - mid.x, 0, v.y - mid.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat: ShaderMaterial = _mat(GLASS)
	mi.material_override = mat
	mi.position = Vector3(mid.x, TOP, mid.y)
	_add(mi)
	var d: float = mid.distance_to(_at)
	var out: Vector2 = (mid - _at).normalized() if d > 0.05 else Vector2.RIGHT
	var to: Vector2 = mid + out * randf_range(0.2, 1.1 if hard else 0.35) + (push * 0.5 if hard else Vector2.ZERO)
	var from: Vector3 = mi.position
	var hop: float = randf_range(0.5, 1.5) * (1.0 if hard else 0.45) * exp(-d * 0.18)
	var spin: Vector3 = Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5)) * (1.0 if hard else 0.35)
	var time: float = randf_range(0.42, 0.62)
	var wait: float = d * 0.035
	var flash: float = 0.9 if hard else 0.5
	mat.set_shader_parameter("glow", flash)
	var t: Tween = mi.create_tween().set_parallel()
	t.tween_method(func(k: float) -> void:
		mi.position = from.lerp(Vector3(to.x, 0.06, to.y), k) + Vector3(0, hop * 4.0 * k * (1.0 - k), 0)
		mi.rotation = spin * k
		mi.scale = Vector3.ONE * (1.0 - 0.45 * k), 0.0, 1.0, time).set_delay(wait)
	t.tween_method(func(k: float) -> void: mat.set_shader_parameter("glow", k), flash, 0.0, 0.25)
	t.tween_method(func(k: float) -> void: mat.set_shader_parameter("fade", k), 1.0, 0.0, 0.3).set_delay(wait + time * 0.75)
