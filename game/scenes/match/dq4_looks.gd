class_name DQ4Looks
extends RefCounted
## What the DQ4 mechanics look like on the table (the picks of 2026-12-28). Built from code, in the game's colours.

const STEEL := Color("e6f0f7")
const MOON := Color("c9b3ff")
const SILK := Color("f4e9ff")
const AMBER := Color("ffcf5a")

## A blade always turns its flat side to the camera, so three of them read as three from anywhere.
const _BLADE_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, world_vertex_coords;
uniform float flare = 1.0;
uniform float seen = 1.0;
varying vec2 at;
varying float half_w;
void vertex() {
	at = UV;
	half_w = UV2.x;
	vec3 c = (MODEL_MATRIX * vec4(0.0, UV.y, 0.0, 1.0)).xyz;
	vec3 axis = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	VERTEX = c + normalize(cross(axis, CAMERA_POSITION_WORLD - c)) * UV.x;
}
void fragment() {
	float d = half_w - abs(at.x);
	float inside = smoothstep(-0.006, 0.006, d);
	float rim = 1.0 - smoothstep(0.008, 0.026, abs(d));
	float out_glow = exp(-max(-d, 0.0) * 26.0) * (1.0 - inside);
	float bright = smoothstep(-0.008, 0.008, at.x - half_w * 0.10);
	vec3 steel = mix(vec3(0.09, 0.17, 0.50), vec3(0.95, 0.97, 1.0), bright);
	steel = mix(steel, vec3(0.70, 0.80, 1.0), rim * 0.8);
	ALBEDO = mix(vec3(0.45, 0.60, 1.0), steel, inside);
	ALPHA = clamp(inside * mix(0.92, 1.0, bright) + out_glow * 0.40 * flare, 0.0, 1.0) * seen;
}
"""
static var _blade_shader: Shader


static func glassy(c: Color, a: float, glow: float = 0.6) -> StandardMaterial3D:
	var k := StandardMaterial3D.new()
	k.albedo_color = Color(c, a)
	k.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	k.cull_mode = BaseMaterial3D.CULL_DISABLED
	k.emission_enabled = true
	k.emission = c
	k.emission_energy_multiplier = glow
	k.roughness = 0.15
	return k


## A long blade, both ends pointed, its middle at `mid`, along `dir`.
static func blade(mid: Vector3, dir: Vector3, length: float, wide: float) -> MeshInstance3D:
	if _blade_shader == null:
		_blade_shader = Shader.new()
		_blade_shader.code = _BLADE_SHADER
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 40
	# Room round the blade for its glow.
	var m: float = 0.34
	var ys := PackedFloat32Array()
	var ws := PackedFloat32Array()
	for i: int in n + 1:
		var y: float = lerpf(-length * 0.5 - m, length * 0.5 + m, float(i) / n)
		var t: float = y / length + 0.5
		var w: float
		if t <= 0.0:
			w = t * length
		elif t >= 1.0:
			w = (1.0 - t) * length
		else:
			w = wide * 0.5 * pow(sin(PI * pow(t, 1.35)), 0.95)
		ys.append(y)
		ws.append(w)
	for i: int in n:
		for k: Vector2i in [Vector2i(i, -1), Vector2i(i + 1, -1), Vector2i(i, 0), Vector2i(i, 0), Vector2i(i + 1, -1), Vector2i(i + 1, 0),
				Vector2i(i, 0), Vector2i(i + 1, 0), Vector2i(i, 1), Vector2i(i, 1), Vector2i(i + 1, 0), Vector2i(i + 1, 1)]:
			st.set_uv(Vector2(k.y * (maxf(ws[k.x], 0.0) + m), ys[k.x]))
			st.set_uv2(Vector2(ws[k.x], 0))
			st.add_vertex(Vector3(0, ys[k.x], 0))
	var mat := ShaderMaterial.new()
	mat.shader = _blade_shader
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = mid
	mi.extra_cull_margin = 4.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.basis = Basis(Quaternion(Vector3.UP, dir.normalized()))
	return mi


static func _dashed(hex_size: float, c: Color, k: float, fill: float) -> MeshInstance3D:
	return JO1Looks.ground('<polygon points="%s" fill="%s" fill-opacity="%.2f" stroke="%s" stroke-width="%.3f" stroke-linejoin="round" stroke-dasharray="%.2f %.2f"/>' % [
		JO1Looks._pts(JO1Looks.hex_corners(Vector2.ZERO, hex_size, k)), JO1Looks._hex(c), fill, JO1Looks._hex(c), 0.06 * hex_size, 0.2 * hex_size, 0.14 * hex_size],
		Vector2(-1.1, -1.1) * hex_size, Vector2(1.1, 1.1) * hex_size, 0.05)


## What a card hides on the map, as its text calls it ("Place a … on an empty space"), else the card's own name.
static func hidden_name(card: CardDef) -> String:
	if card == null:
		return "hidden blade"
	var says := RegEx.create_from_string("(?i)place an? (.+?) on an empty space").search(card.text)
	return says.get_string(1).trim_prefix("{").trim_suffix("}") if says != null else card.name


## A hidden blade, as its own player sees it (pick B1): three crossed over a dashed hex.
static func hidden_blade(hex_size: float) -> Node3D:
	var root := Node3D.new()
	root.add_child(_dashed(hex_size, STEEL, 0.88, 0.10))
	var up := Node3D.new()
	up.scale = Vector3.ONE * hex_size
	root.add_child(up)
	up.add_child(blade(Vector3(-0.05, 1.05, 0), Vector3(-0.60, -0.80, 0.0), 3.1, 0.30))
	up.add_child(blade(Vector3(-0.05, 0.85, 0.15), Vector3(-0.96, 0.26, 0.1), 2.6, 0.24))
	up.add_child(blade(Vector3(0.62, 1.15, -0.1), Vector3(0.36, -0.93, 0.1), 2.0, 0.19))
	return root


## A hidden mark, as its own player sees it (pick Z2): a flower round a moon, flat on the ground.
static func hidden_mark(hex_size: float) -> Node3D:
	var c: String = JO1Looks._hex(MOON)
	var petals: String = ""
	for i: int in 6:
		petals += '<ellipse cx="0" cy="-.5" rx=".17" ry=".27" fill="%s" fill-opacity=".85" transform="rotate(%d)"/>' % [c, i * 60]
	var root := Node3D.new()
	root.add_child(JO1Looks.ground('<g transform="scale(%.4f)"><polygon points="%s" fill="%s" fill-opacity=".12" stroke="%s" stroke-width=".05" stroke-dasharray=".2 .14"/>%s<path d="M.1 -.24 A.26 .26 0 1 0 .22 .12 A.2 .2 0 1 1 .1 -.24Z" fill="#fff3c4"/></g>' % [
		hex_size, JO1Looks._pts(JO1Looks.hex_corners(Vector2.ZERO, 1.0, 0.88)), c, c, petals], Vector2(-1.1, -1.1) * hex_size, Vector2(1.1, 1.1) * hex_size, 0.05))
	return root


## The blades stuck in a ball of radius `r` that ran into a hidden one.
static func stuck(r: float) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * (r / 0.6)
	# Each goes right through, so its two ends stick out on two sides.
	for i: int in 6:
		var a: float = PI * i / 6.0 + 0.2
		var dir := Vector3(cos(a), 0.5 * sin(a), -0.85 * sin(a)).normalized()
		root.add_child(blade(dir * (0.12 if i % 2 == 0 else -0.08), dir, 3.0 + 0.45 * (i % 3), 0.34 + 0.05 * (i % 2)))
	return root


## Threads round a ball of radius `r` that nothing moves, tied to the ground: its middle is the node's.
static func threads(r: float) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * (r / 0.6)
	var silk: StandardMaterial3D = glassy(SILK, 0.95, 0.9)
	for i: int in 6:
		var a: float = TAU * i / 6.0 + 0.3
		CoreLooks._tube(root, PackedVector3Array([Vector3(cos(a) * 1.5, -0.57, sin(a) * 1.5), Vector3(cos(a) * 0.45, 0.02, sin(a) * 0.45)]), 0.022, silk)
	for i: int in 5:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.625
		ring.outer_radius = 0.665
		ring.rings = 40
		ring.ring_segments = 6
		CoreLooks._bit(root, ring, silk, Vector3.ZERO).rotation = Vector3(0.4 + i * 0.6, i * 0.9, 0.5 * i)
	return root


## The jewel a hero is shut in (pick J1): amber all round the figure, with a light rim. The ball under it has radius `r`.
static func jewel(r: float) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * (r / 0.6)
	var amber: StandardMaterial3D = glassy(AMBER, 0.30, 0.2)
	amber.metallic = 0.3
	CoreLooks._bit(root, CoreLooks._ball(0.98), amber, Vector3(0, 0.62, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim := TorusMesh.new()
	rim.inner_radius = 0.94
	rim.outer_radius = 1.0
	rim.rings = 48
	CoreLooks._bit(root, rim, glassy(Color("fff0b8"), 0.9, 1.0), Vector3(0, 0.62, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
