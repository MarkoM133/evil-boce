class_name DQ3Looks
extends RefCounted
## What the DQ3 mechanics look like on the table (the picks of 2026-12-28). Built from code, in the game's colours.

const FLAME_LOW: float = 0.9
const FLAME_TALL: float = 2.3
const FLAME_GOLD := Color("e08a00")
const FLAME_TIP := Color("fff6c8")

const _FLAME_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 low : source_color = vec3(1.0, 0.85, 0.35);
uniform vec3 top : source_color = vec3(1.0, 0.98, 0.85);
uniform float seed = 0.0;
varying float hy;
varying float ang;
void vertex() {
	hy = VERTEX.y + 0.5;
	ang = atan(VERTEX.z, VERTEX.x) + seed;
}
void fragment() {
	float jag = 0.10 * sin(ang * 3.0 + TIME * 3.0) + 0.06 * sin(ang * 7.0 - TIME * 5.0);
	float edge = 0.86 + jag;
	float body = 1.0 - smoothstep(edge - 0.18, edge, hy);
	float rib = 0.86 + 0.14 * sin(ang * 9.0 + hy * 9.0 - TIME * 5.0);
	ALBEDO = mix(low, top, smoothstep(0.45, 0.95, hy / edge));
	ALPHA = body * mix(0.62, 0.9, smoothstep(0.55, 0.95, hy / edge)) * rib;
}
"""
static var _flame_shader: Shader
const RED := Color("ff3b4e")
const GAIN := Color("ffd24a")


## The hexes `cells` as one tinted field with its outline: `dash` dashed, with `fill` 0 only the outline.
static func zone(map: HexMap, cells: Array[Vector2i], c: Color, fill: float, width: float, dash: bool) -> MeshInstance3D:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var hs: float = map.to_world(Vector2i(1, 0)).distance_to(map.to_world(Vector2i.ZERO)) / sqrt(3.0)
	var col: String = JO1Looks._hex(c)
	var body: String = ""
	for a: Vector2i in cells:
		var p: Vector2 = map.to_world(a)
		lo = lo.min(p - Vector2(1.2, 1.2) * hs)
		hi = hi.max(p + Vector2(1.2, 1.2) * hs)
		var k: Array[Vector2] = JO1Looks.hex_corners(p, hs)
		if fill > 0.0:
			body += '<polygon points="%s" fill="%s" fill-opacity="%.2f"/>' % [JO1Looks._pts(k), col, fill]
		for i: int in 6:
			var mid: Vector2 = (k[i] + k[(i + 1) % 6]) * 0.5
			if not cells.has(map.from_world(p + (mid - p) * 2.0)):
				body += '<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="%s" stroke-width="%.3f" stroke-linecap="round"%s/>' % [
					k[i].x, k[i].y, k[(i + 1) % 6].x, k[(i + 1) % 6].y, col, width * hs, ' stroke-dasharray="%.2f %.2f"' % [0.3 * hs, 0.22 * hs] if dash else ""]
	return JO1Looks.ground(body, lo, hi, 0.055)


## The core over a hero that stands at 0 HP and will go off (pick C2): black, with glowing red rings round it.
static func last_core() -> Node3D:
	var root := Node3D.new()
	CoreLooks._bit(root, CoreLooks._ball(0.46), CoreLooks._mat(Color("0c0a10"), 0.2, 0.6), Vector3.ZERO)
	var hot: StandardMaterial3D = CoreLooks._mat(Color("ff4a2a"), 0.4, 0.0, 2.2)
	for i: int in 3:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.44
		ring.outer_radius = 0.493
		ring.rings = 32
		ring.ring_segments = 8
		CoreLooks._bit(root, ring, hot, Vector3.ZERO).rotation = Vector3(0.5 + i * 1.05, i * 1.1, 0.3 * i)
	return root


## Three letters Z going up beside a sleeping hero, small to smaller.
static func zzz() -> Node3D:
	var root := Node3D.new()
	for i: int in 3:
		var l := Label3D.new()
		l.text = "Z"
		l.font = UiTheme.display_bold()
		l.font_size = 64
		l.pixel_size = 0.0075 - i * 0.0014
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.modulate = Color("bfe0ff")
		l.outline_modulate = Color("101420")
		l.outline_size = 14
		l.no_depth_test = true
		l.render_priority = 10
		root.add_child(l)
	return root


## A small round light that shows through everything.
static func spark(c: Color, r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = r
	ball.height = r * 2.0
	ball.radial_segments = 12
	ball.rings = 6
	mi.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 8
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A wall of flame on one hex, `tall` high, its foot `ground` from the node's middle: walls a player laid stand tall
## (pick B), a wall round a stage stays low (pick C). `n` keeps neighbours from flickering in step.
static func flame(hex_size: float, tall: float, n: int, ground: float = 0.0, low: Color = FLAME_GOLD, tip: Color = FLAME_TIP) -> Node3D:
	if _flame_shader == null:
		_flame_shader = Shader.new()
		_flame_shader.code = _FLAME_SHADER
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.radial_segments = 6
	tube.rings = 1
	tube.top_radius = hex_size * 0.96
	tube.bottom_radius = hex_size * 0.96
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	mi.mesh = tube
	var mat := ShaderMaterial.new()
	mat.shader = _flame_shader
	mat.set_shader_parameter("low", low)
	mat.set_shader_parameter("top", tip)
	mat.set_shader_parameter("seed", n * 1.7)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = ground + tall * 0.5
	mi.scale.y = tall
	mi.rotation.y = PI / 6.0
	root.add_child(mi)
	var pts: Array[Vector2] = JO1Looks.hex_corners(Vector2.ZERO, hex_size, 0.96)
	var foot: MeshInstance3D = JO1Looks.ground('<polygon points="%s" fill="%s" fill-opacity="0.55" stroke="%s" stroke-width="0.06" stroke-linejoin="round"/>' % [
		JO1Looks._pts(pts), JO1Looks._hex(low), JO1Looks._hex(low)], Vector2(-1.1, -1.1) * hex_size, Vector2(1.1, 1.1) * hex_size, ground + 0.05)
	root.add_child(foot)
	return root
