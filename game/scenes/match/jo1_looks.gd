class_name JO1Looks
extends RefCounted
## What the Team Bucciarati set puts on the table, as Marko picked it through mockups (2026-11-30 / 12-01,
## docs/private/mockups/jo1-look/odabrano.md): Mirror B (silver edge), Virus Cloud B1 (poison tiles and floating
## spores), Zipper C2 (Sticky Fingers, opened wide), special cores A (the core chip with a sign) and Soft Wall A
## (a pillow). Pictures are drawn from SVG at run time, so no file has to sit in the shared folder.
##
## Ground pictures are flat quads a little over the felt. Their SVG works in world units on the ground plane:
## svg x = world x, svg y = world z.

const MIRROR_GLOW := Color("9fd2ff")
const MIRROR_CORE := Color("f2fbff")
const CLOUD_TILE := Color("5b1f8a")
const CLOUD_EDGE := Color("c77dff")
const CLOUD_INK := Color("1a0626")
const SOFT_TOP := Color("f3a7c8")
const SOFT_SIDE := Color("c77aa0")
const SOFT_PAD := Color("ffd1e5")
const SOFT_SEAM := Color("b05a85")
const SOFT_INK := Color("4a1630")
## Pixels per world unit for ground pictures.
const PPU: float = 160.0


# --- pictures -------------------------------------------------------------------------------------------

static func texture(svg: String) -> ImageTexture:
	var img := Image.new()
	img.load_svg_from_string(svg, 1.0)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


static func _pts(points: Array[Vector2]) -> String:
	var out: PackedStringArray = []
	for p: Vector2 in points:
		out.append("%.4f,%.4f" % [p.x, p.y])
	return " ".join(out)


## The corners of a hex around `c` (world x, z), scaled by `k`.
static func hex_corners(c: Vector2, size: float, k: float = 1.0) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in 6:
		out.append(c + Hex.corner(i, size * k))
	return out


## A flat picture on the ground, `body` in world units over the box lo..hi; `lift` over the felt.
static func ground(body: String, lo: Vector2, hi: Vector2, lift: float = 0.045) -> MeshInstance3D:
	var size: Vector2 = hi - lo
	var w: int = maxi(8, ceili(size.x * PPU))
	var h: int = maxi(8, ceili(size.y * PPU))
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%.4f %.4f %.4f %.4f">%s</svg>' % [
		w, h, lo.x, lo.y, size.x, size.y, body]
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	mi.mesh = plane
	mi.position = Vector3((lo.x + hi.x) * 0.5, lift, (lo.y + hi.y) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = texture(svg)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	mi.material_override = mat
	return mi


## A word on a coloured slanted chip, standing over the table and facing the camera (the mockups' tags).
static func tag(text: String, bg: Color, ink: Color, height: float = 0.5) -> Node3D:
	var root := Node3D.new()
	var label := Label3D.new()
	label.text = text
	label.font = UiTheme.display_bold()
	label.font_size = 64
	label.outline_size = 0
	label.modulate = ink
	label.pixel_size = height / 64.0 * 0.62
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 12
	# The chip behind the word: as wide as the word, measured with the same font.
	var width_px: float = UiTheme.display_bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	var w: float = width_px * label.pixel_size + height * 0.7
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="64" viewBox="0 0 %.2f 1"><polygon points="%s" fill="%s"/></svg>' % [
		int(64.0 * w / height), w / height, _pts([Vector2(0.18, 0), Vector2(w / height, 0), Vector2(w / height - 0.18, 1), Vector2(0, 1)]), _hex(bg)]
	var chip := Sprite3D.new()
	chip.texture = texture(svg)
	chip.pixel_size = height / 64.0
	chip.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chip.no_depth_test = true
	chip.render_priority = 11
	chip.shaded = false
	root.add_child(chip)
	root.add_child(label)
	return root


# --- Mirror B ---------------------------------------------------------------------------------------------

## The silver edge of a Mirror stage: a bright line on the ground along each mirror edge, a soft glow round it,
## and small sparkles that come and go along it. `edges` are pairs of world points (x, z).
static func mirror(edges: Array[PackedVector2Array]) -> Node3D:
	var root := Node3D.new()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for e: PackedVector2Array in edges:
		for p: Vector2 in e:
			lo = lo.min(p)
			hi = hi.max(p)
	lo -= Vector2(0.3, 0.3)
	hi += Vector2(0.3, 0.3)
	var body: String = ""
	for e: PackedVector2Array in edges:
		body += '<line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="%s" stroke-opacity=".45" stroke-width=".26" stroke-linecap="round"/>' % [
			e[0].x, e[0].y, e[1].x, e[1].y, _hex(MIRROR_GLOW)]
	for e: PackedVector2Array in edges:
		body += '<line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="%s" stroke-width=".1" stroke-linecap="round"/>' % [
			e[0].x, e[0].y, e[1].x, e[1].y, _hex(MIRROR_CORE)]
	root.add_child(ground(body, lo, hi, 0.05))
	var sparkles := Sparkles.new()
	sparkles.edges = edges
	root.add_child(sparkles)
	return root


## The four-pointed sparkles along a mirror edge: each grows and fades on its own beat, then moves along.
class Sparkles extends Node3D:
	var edges: Array[PackedVector2Array] = []
	var _stars: Array[Sprite3D] = []
	var _phase: Array[float] = []
	var _t: float = 0.0
	static var _tex: Texture2D

	func _ready() -> void:
		if _tex == null:
			_tex = JO1Looks.texture('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="-1 -1 2 2">'
				+ '<path d="M0 -1L.22 -.22L1 0L.22 .22L0 1L-.22 .22L-1 0L-.22 -.22Z" fill="#fff"/></svg>')
		var n: int = maxi(2, edges.size() * 2)
		for i: int in n:
			var s := Sprite3D.new()
			s.texture = _tex
			s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			s.shaded = false
			s.pixel_size = 0.0035
			s.modulate = Color(1, 1, 1, 0)
			add_child(s)
			_stars.append(s)
			_phase.append(float(i) / n + randf() * 0.2)
			_place(i)

	func _place(i: int) -> void:
		var e: PackedVector2Array = edges[i % edges.size()]
		var p: Vector2 = e[0].lerp(e[1], randf_range(0.15, 0.85))
		_stars[i].position = Vector3(p.x, 0.12 + randf() * 0.12, p.y)

	func _process(delta: float) -> void:
		_t += delta / 1.6
		for i: int in _stars.size():
			var k: float = fposmod(_t + _phase[i], 1.0)
			var was: float = fposmod(_t - delta / 1.6 + _phase[i], 1.0)
			if k < was:
				_place(i)
			var a: float = sin(k * PI)
			_stars[i].modulate.a = a
			_stars[i].scale = Vector3.ONE * (0.4 + a * 0.8)


# --- Virus Cloud B1 ----------------------------------------------------------------------------------------

## A Virus Cloud: its hexes tinted poison purple, a bright rim round the outside, spores rising off the ground,
## and how many turns it has left. `cells` are world centres of its hexes (the centre first).
static func cloud(cells: Array[Vector2], size: float, turns_left: int) -> Node3D:
	var root := Node3D.new()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var body: String = ""
	for c: Vector2 in cells:
		var k: Array[Vector2] = hex_corners(c, size, 0.96)
		body += '<polygon points="%s" fill="%s" fill-opacity=".5"/>' % [_pts(k), _hex(CLOUD_TILE)]
		for p: Vector2 in hex_corners(c, size):
			lo = lo.min(p)
			hi = hi.max(p)
	# The rim: every hex edge that has no cloud hex on its other side.
	for c: Vector2 in cells:
		for i: int in 6:
			var mid_out: Vector2 = c + (Hex.corner(i, size) + Hex.corner(i + 5, size)) * 0.5 * 2.0
			var shared: bool = false
			for o: Vector2 in cells:
				if o.distance_to(mid_out) < size * 0.2:
					shared = true
					break
			if not shared:
				var a: Vector2 = c + Hex.corner(i + 5, size)
				var b: Vector2 = c + Hex.corner(i, size)
				body += '<line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="%s" stroke-width=".07" stroke-linecap="round"/>' % [
					a.x, a.y, b.x, b.y, _hex(CLOUD_EDGE)]
	lo -= Vector2(0.1, 0.1)
	hi += Vector2(0.1, 0.1)
	root.add_child(ground(body, lo, hi, 0.05))
	var spores := Spores.new()
	spores.cells = cells
	spores.size = size
	root.add_child(spores)
	var t: Node3D = tag("VIRUS · %d" % turns_left, CLOUD_EDGE, CLOUD_INK)
	t.position = Vector3(cells[0].x, 0.55, cells[0].y)
	root.add_child(t)
	return root


## Glowing spores that rise slowly out of the cloud's hexes and fade, then start again somewhere else.
class Spores extends Node3D:
	var cells: Array[Vector2] = []
	var size: float = 1.0
	var _spores: Array[Sprite3D] = []
	var _phase: Array[float] = []
	var _speed: Array[float] = []
	var _base: Array[Vector3] = []
	var _t: float = 0.0
	static var _tex: Texture2D

	func _ready() -> void:
		if _tex == null:
			_tex = JO1Looks.texture('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="-1 -1 2 2">'
				+ '<defs><radialGradient id="g"><stop offset="0" stop-color="#f1dcff"/><stop offset=".45" stop-color="#d9a8ff" stop-opacity=".8"/>'
				+ '<stop offset="1" stop-color="#d9a8ff" stop-opacity="0"/></radialGradient></defs><circle r="1" fill="url(#g)"/></svg>')
		for i: int in cells.size() * 3 + 1:
			var s := Sprite3D.new()
			s.texture = _tex
			s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			s.shaded = false
			s.pixel_size = randf_range(0.0035, 0.0075)
			s.modulate = Color(1, 1, 1, 0)
			add_child(s)
			_spores.append(s)
			_phase.append(randf())
			_speed.append(randf_range(0.18, 0.3))
			_base.append(Vector3.ZERO)
			_place(i)

	func _place(i: int) -> void:
		var c: Vector2 = cells[i % cells.size()]
		var p: Vector2 = c + Vector2(randf_range(-0.6, 0.6), randf_range(-0.55, 0.55)) * size
		_base[i] = Vector3(p.x, 0.08, p.y)

	func _process(delta: float) -> void:
		_t += delta
		for i: int in _spores.size():
			var k: float = fposmod(_t * _speed[i] + _phase[i], 1.0)
			var was: float = fposmod((_t - delta) * _speed[i] + _phase[i], 1.0)
			if k < was:
				_place(i)
			_spores[i].position = _base[i] + Vector3(sin((_t + _phase[i] * 7.0) * 1.3) * 0.05, k * 0.9, 0)
			_spores[i].modulate.a = sin(k * PI) * 0.95


# --- Zipper C2 -----------------------------------------------------------------------------------------------

## A Zipper on a hex, Sticky Fingers style: silver teeth across the hex, closed at both ends and opened wide in
## the middle over a black hole, the pull in its owner's colour at the start of the opening.
static func zipper(c: Vector2, size: float, owner: Color) -> MeshInstance3D:
	var a: Vector2 = c + Vector2(-0.8, 0.32) * size
	var b: Vector2 = c + Vector2(0.8, -0.32) * size
	var u: Vector2 = (b - a).normalized()
	var n := Vector2(-u.y, u.x)
	var ang: float = rad_to_deg(atan2(u.y, u.x))
	var w: float = 0.68 * size
	var o0: float = 0.16
	var o1: float = 0.84
	var m1: Vector2 = a.lerp(b, o0)
	var m2: Vector2 = a.lerp(b, o1)
	var q1: Vector2 = c + n * w
	var q2: Vector2 = c - n * w
	var body: String = '<path d="M%.4f %.4fQ%.4f %.4f %.4f %.4fQ%.4f %.4f %.4f %.4fZ" fill="#000"/>' % [
		m1.x, m1.y, q1.x, q1.y, m2.x, m2.y, q2.x, q2.y, m1.x, m1.y]
	var t: float = 0.01
	var tooth: float = 0.085 * size
	while t < 0.995:
		var k: float = sin((t - o0) / (o1 - o0) * PI) if t > o0 and t < o1 else 0.0
		for sgn: float in [1.0, -1.0]:
			var q: Vector2 = a.lerp(b, t) + n * sgn * (0.045 * size + k * w * 0.5)
			body += '<rect x="%.4f" y="%.4f" width="%.4f" height="%.4f" fill="#d7dde6" stroke="#4a5260" stroke-width=".02" transform="rotate(%.2f %.4f %.4f)"/>' % [
				q.x - tooth / 2, q.y - tooth / 2, tooth, tooth, ang + (0.0 if sgn > 0 else 45.0), q.x, q.y]
		t += 0.03
	# The pull: a small slider on the line and its tab in the owner's colour.
	body += '<g transform="translate(%.4f %.4f) rotate(%.2f) scale(%.4f)">' % [m1.x, m1.y, ang - 90.0, size / 40.0]
	body += '<rect x="-4" y="-4" width="8" height="8" fill="#c9ced6" stroke="#111" stroke-width="1"/>'
	body += '<rect x="-5" y="3" width="10" height="17" rx="3" fill="%s" stroke="#e8eefc" stroke-width="1.6"/><circle cy="15" r="2.2" fill="#e8eefc"/></g>' % _hex(owner)
	var lo: Vector2 = c - Vector2(size, size)
	var hi: Vector2 = c + Vector2(size, size)
	return ground(body, lo, hi, 0.055)


# --- special cores A -----------------------------------------------------------------------------------------

## The sign on a special core's top, on the dark of the chip: the ladybug (Ladybug Core) or the Arrow.
static func core_sign(kind: String) -> Texture2D:
	var body: String = ""
	if kind == "ladybug":
		var r: float = 0.74
		body = '<g transform="translate(0 .05)"><circle r="%.3f" fill="#d8322a" stroke="#1b1b1b" stroke-width="%.3f"/>' % [r, r * 0.12]
		body += '<path d="M%.3f %.3fA%.3f %.3f 0 0 1 %.3f %.3f" fill="#1b1b1b"/>' % [-r * 0.55, -r * 0.62, r * 0.62, r * 0.5, r * 0.55, -r * 0.62]
		body += '<line x1="0" y1="%.3f" x2="0" y2="%.3f" stroke="#1b1b1b" stroke-width="%.3f"/>' % [-r * 0.55, r * 0.95, r * 0.1]
		for d: Vector2 in [Vector2(-0.45, -0.05), Vector2(0.45, -0.05), Vector2(-0.38, 0.45), Vector2(0.38, 0.45)]:
			body += '<circle cx="%.3f" cy="%.3f" r="%.3f" fill="#1b1b1b"/>' % [d.x * r, d.y * r, r * 0.16]
		body += "</g>"
	else:
		var r: float = 0.72
		body = '<g transform="rotate(-18)"><path d="M0 %.3fL%.3f %.3fL%.3f %.3fL%.3f %.3fL0 %.3fL%.3f %.3fL%.3f %.3fL%.3f %.3fZ" fill="#e8b53a" stroke="#3a2a06" stroke-width="%.3f" stroke-linejoin="round"/>' % [
			-r, r * 0.5, -r * 0.05, r * 0.22, -r * 0.12, r * 0.3, r * 0.55, r * 0.9, -r * 0.3, r * 0.55, -r * 0.22, -r * 0.12, -r * 0.5, -r * 0.05, r * 0.08]
		body += '<line x1="0" y1="%.3f" x2="0" y2="%.3f" stroke="#fff2c4" stroke-width="%.3f"/><ellipse cy="%.3f" rx="%.3f" ry="%.3f" fill="#2f6b3a"/></g>' % [
			-r * 0.8, r * 0.7, r * 0.07, r * 0.3, r * 0.14, r * 0.2]
	return texture('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="-1 -1 2 2"><rect x="-1" y="-1" width="2" height="2" fill="#1b1f20"/>%s</svg>' % body)


# --- Soft Wall A ------------------------------------------------------------------------------------------------

## The pillow on top of a wall that is soft this turn: a padded pink top with a stitched seam. `radius` is the
## wall's, `height` its height; the node sits at the wall's centre.
static func soft_pad(radius: float, height: float) -> Node3D:
	var root := Node3D.new()
	var pad := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.bottom_radius = radius * 0.86
	m.top_radius = radius * 0.7
	m.height = 0.12
	m.radial_segments = 6
	m.rings = 1
	pad.mesh = m
	pad.rotation.y = PI / 6.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SOFT_PAD
	mat.roughness = 0.95
	pad.material_override = mat
	pad.position.y = height * 0.5 + 0.06
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pad)
	# The seam: a dashed hexagon drawn on the pad's top.
	var k: Array[Vector2] = hex_corners(Vector2.ZERO, radius * 0.6)
	k.append(k[0])
	var seam: MeshInstance3D = ground('<polyline points="%s" fill="none" stroke="%s" stroke-width=".035" stroke-dasharray=".08 .065" stroke-linejoin="round"/>' % [
		_pts(k), _hex(SOFT_SEAM)], Vector2(-radius, -radius), Vector2(radius, radius), height * 0.5 + 0.121)
	root.add_child(seam)
	var t: Node3D = tag("SOFT · THIS TURN", SOFT_PAD, SOFT_INK, 0.44)
	t.position = Vector3(0, height * 0.5 + 0.55, 0)
	root.add_child(t)
	return root
