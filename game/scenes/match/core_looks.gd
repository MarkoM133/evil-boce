class_name CoreLooks
extends RefCounted
## How the spent cores and the mines look on the table (GDD 10a), as picked through mockups on 2026-12-24/25: the
## ordinary cores B (a chip in the kind's own colour with one big sign), Bochet's cores S2 (bigger, purple, a gold rim
## and a column of light), the crystal a new one lies in for a turn, and a mine as a real thing under a raised core (A).
## The signs are drawn from SVG at run time, as in JO1Looks, so nothing has to sit in the shared folder.

## Chip radii on the table, and how near a ball's edge has to come to touch the core.
const RADIUS: float = 0.66
const RADIUS_BIG: float = 0.86
const REACH: float = 0.56
const REACH_BIG: float = 0.74

const PURPLE := Color("3b1d73")
const GOLD := Color("f4b62a")
const PALE_GOLD := Color("ffd36a")
const INK := Color("15110a")
## kind -> [ground, ink, rim]
const FACES: Dictionary[String, Array] = {
	"pwr": [Color("ffee00"), INK, INK],
	"dmg": [Color("e3120b"), Color.WHITE, Color.WHITE],
	"kb": [Color("2443e8"), Color.WHITE, Color.WHITE],
	"en": [INK, GOLD, GOLD],
}
const NAMES: Dictionary[String, String] = {
	"pwr": "+3000 POWER", "dmg": "+3 DMG", "kb": "+3 KB", "en": "+2 ENERGY",
	"again": "THROW AGAIN", "giant": "GIANT BALL", "wave": "SHOCKWAVE", "hand": "BOCHET'S HAND",
}

const MINE_NAMES: Dictionary[String, String] = {"spikes": "SPIKES", "glue": "GLUE", "spring": "SPRING", "gulp": "GULP", "bomb": "BOMB", "blast": "BLAST"}
const MINE_SAYS: Dictionary[String, String] = {
	"spikes": "2 DMG to the Hero that takes this Core",
	"glue": "The ball that takes this Core stops here",
	"spring": "The ball that takes this Core bounces back",
	"gulp": "Bochet swallows this Core and spits it out on a random space",
	"bomb": "2 DMG to everyone within 2 spaces",
	"blast": "Everyone within 2 spaces flies 3 spaces",
}

## The special cores and plates cards put on the map, by CoreState.special.
const SPECIAL_NAMES: Dictionary[String, String] = {
	CoreState.LADYBUG: "LADYBUG CORE", CoreState.ARROW: "ARROW CORE",
	CoreState.MEAT: "MEAT", CoreState.CURRY: "SPICY CURRY", CoreState.DESSERT: "DESSERT",
}

static var _faces: Dictionary[String, Texture2D] = {}
static var _icons: Dictionary[String, Texture2D] = {}


## A core of the spent cores' game as the box by the mouse names it: [what it is, its name, what it does].
static func words(c: CoreState) -> PackedStringArray:
	if c.is_meal():
		var gives: String = {CoreState.MEAT: "Heals %d HP" % RulesEngine.MEAL_HEAL, CoreState.CURRY: "+%d Power this turn" % RulesEngine.MEAL_POWER,
			CoreState.DESSERT: "Its player draws 1 card"}.get(c.special, "")
		return PackedStringArray(["MEAL", SPECIAL_NAMES[c.special], gives + ".\nEaten at once. Its cook serves a friendly Hero in Range."])
	if not c.special.is_empty():
		var does: String = "Heals the Hero that takes it %d HP." % RulesEngine.LADYBUG_HEAL if c.special == CoreState.LADYBUG else "Ends every body swap."
		return PackedStringArray(["SPECIAL CORE", SPECIAL_NAMES.get(c.special, ""), does + "\nUsed at once, then gone."])
	if is_big(c.kind):
		var what: String = {"again": "After its throw, the Hero throws once more.", "giant": "For one throw, the Hero's ball is WT 4.",
			"wave": "Every ball within %d spaces of the Hero flies %d." % [MatchSettings.WAVE_REACH, MatchSettings.WAVE_PUSH],
			"hand": "Bochet moves any ball up to %d spaces." % MatchSettings.HAND_REACH}.get(c.kind, "")
		return PackedStringArray(["BOCHET'S CORE", NAMES.get(c.kind, ""), what + ("\nIn its crystal: nobody can take it until the next turn." if c.locked else "\nUsed once, then gone.")])
	if not NAMES.has(c.kind):
		return PackedStringArray()
	return PackedStringArray(["CORE", NAMES[c.kind], "At once when spent." if c.kind == "en" else "When spent: until the end of the phase, or of the battle."])


static func is_big(kind: String) -> bool:
	return MatchSettings.BOCHET_KINDS.has(kind)


static func reach(kind: String) -> float:
	return REACH_BIG if is_big(kind) else REACH


static func ground_color(kind: String) -> Color:
	if is_big(kind) or not FACES.has(kind):
		return PURPLE if is_big(kind) else Palette.MUTED
	var c: Color = FACES[kind][0]
	return c


# --- signs ------------------------------------------------------------------------------------------------------

## The sign of a kind as SVG in a box of -100..100, in `ink` on `ground` (what shows through it).
static func _sign(kind: String, ink: Color, ground: Color) -> String:
	var a: String = "#" + ink.to_html(false)
	var g: String = "#" + ground.to_html(false)
	var out: String = ""
	match kind:
		"pwr":
			out = '<g transform="rotate(45)" stroke-width="10"><path d="M-29 26L-29 -84L0 -113L29 -84L29 26Z"/><path d="M-50 28L50 28L50 46L-50 46Z"/>' \
				+ '<path d="M-64 20L-38 20L-38 54L-64 54Z"/><path d="M38 20L64 20L64 54L38 54Z"/><path d="M-14 40L14 40L14 92L-14 92Z"/>' \
				+ '<path d="M0 64L29 93L0 122L-29 93Z"/></g>'
		"dmg":
			out = '<g stroke-width="8"><path d="M-10 -58C-34 -82 -90 -76 -90 -22C-90 26 -34 50 2 84L6 58L-14 34L4 10L-18 -16L0 -40Z"/>' \
				+ '<path d="M22 -62C46 -82 90 -74 90 -22C90 18 60 38 32 62L28 28L46 4L22 -20L40 -42Z"/></g>'
		"kb":
			out = '<path stroke-width="8" d="M0 -90C20 -74 50 -66 78 -68Q86 -66 84 -50C84 12 72 62 0 92C-72 62 -84 12 -84 -50Q-86 -66 -78 -68C-50 -66 -20 -74 0 -90Z"/>'
		"en":
			out = '<path d="M0 -92L74 0L0 92L-74 0Z"/>'
		"again":
			out = '<circle cy="4" r="34"/><path d="M-51.6 -43.3A70 70 0 1 1 -41.2 60.6" fill="none" stroke-width="17"/><path d="M-80 -62L-26 -60L-56 -14Z"/>'
		"giant":
			out = '<circle cx="14" cy="-10" r="74"/><path d="M-62 -10L90 -10" stroke="%s" stroke-width="12"/><circle cx="14" cy="-10" r="20" fill="%s"/><circle cx="14" cy="-10" r="11"/><circle cx="-66" cy="68" r="20"/>' % [g, g]
		"wave":
			out = '<circle r="24"/>'
			for i: int in 6:
				out += '<g transform="rotate(%d)"><path d="M42 0L70 0" stroke-width="15"/><path d="M66 -20L94 0L66 20Z"/></g>' % (i * 60)
		"hand":
			out = '<path d="M-62 -88L62 -88L56 -28Q0 -6 -56 -28Z"/>'
			for f: Array in [[-50.0, -66.0, 52.0], [-18.0, -22.0, 78.0], [18.0, 22.0, 78.0], [50.0, 66.0, 52.0]]:
				var x: float = f[0]
				var bend: float = f[1]
				var tip: float = f[2]
				out += '<path d="M%.1f -36Q%.1f 20 %.1f %.1fQ%.1f 20 %.1f -36Z"/>' % [x - 13.0, bend - 16.0, bend * 0.8, tip + 14.0, bend + 12.0, x + 13.0]
	return '<g fill="%s" stroke="%s" stroke-width="0" stroke-linejoin="round" stroke-linecap="round">%s</g>' % [a, a, out]


## The sign alone on nothing, for the HUD.
static func icon(kind: String, ink: Color = Color.WHITE, ground: Color = INK) -> Texture2D:
	var key: String = "%s %s %s" % [kind, ink.to_html(), ground.to_html()]
	if not _icons.has(key):
		_icons[key] = JO1Looks.texture('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="-128 -128 256 256">%s</svg>' % _sign(kind, ink, ground))
	return _icons[key]


## The whole face of a chip: a hexagon with a rim, pointing up, 443 × 512.
static func face(kind: String) -> Texture2D:
	if _faces.has(kind):
		return _faces[kind]
	var big: bool = is_big(kind)
	var c: Array = [PURPLE, PALE_GOLD, GOLD] if big else FACES.get(kind, [Palette.SURFACE_2, Palette.FG, Palette.MUTED])
	var ground: Color = c[0]
	var ink: Color = c[1]
	var rim: Color = c[2]
	var body: String = ""
	for ring: Array in [[1.0, rim], [0.86 if big else 0.88, ground]]:
		var pts := PackedStringArray()
		var k: float = ring[0]
		for i: int in 6:
			var a: float = PI / 2.0 + TAU * i / 6.0
			pts.append("%.2f,%.2f" % [cos(a) * 256.0 * k, sin(a) * 256.0 * k])
		var col: Color = ring[1]
		body += '<polygon points="%s" fill="#%s"/>' % [" ".join(pts), col.to_html(false)]
	body += '<g transform="scale(%.2f)">%s</g>' % [1.3 if big else 1.35, _sign(kind, ink, ground)]
	_faces[kind] = JO1Looks.texture('<svg xmlns="http://www.w3.org/2000/svg" width="443" height="512" viewBox="-221.5 -256 443 512">%s</svg>' % body)
	return _faces[kind]


# --- on the table -----------------------------------------------------------------------------------------------

## A core as it lies on the table; one of Bochet's stands in its column of light.
static func token(kind: String, light: bool = true) -> Node3D:
	var big: bool = is_big(kind)
	var out: Node3D = _chip(kind, RADIUS_BIG if big else RADIUS)
	if big and light:
		out.add_child(_beam(0.62, 3.2))
	return out


static func _chip(kind: String, r: float) -> Node3D:
	var holder := Node3D.new()
	var side := CylinderMesh.new()
	side.top_radius = r
	side.bottom_radius = r
	side.height = 0.12
	side.radial_segments = 6
	side.rings = 1
	_bit(holder, side, _mat(PURPLE if is_big(kind) else Color("1b1f20"), 0.6), Vector3.ZERO)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i: int in 6:
		for j: int in [-1, i + 1, i]:
			if j < 0:
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(Vector3.ZERO)
			else:
				var a: float = PI / 2.0 + TAU * j / 6.0
				st.set_uv(Vector2(0.5 + cos(a) / sqrt(3.0), 0.5 + sin(a) * 0.5))
				st.add_vertex(Vector3(cos(a), 0, sin(a)) * r)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = face(kind)
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission_texture = face(kind)
	mat.emission_energy_multiplier = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var top: MeshInstance3D = _bit(holder, st.commit(), mat, Vector3(0, 0.062, 0))
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


static func _beam(r: float, height: float) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r * 1.05
	c.bottom_radius = r
	c.height = height
	c.radial_segments = 6
	c.cap_top = false
	c.cap_bottom = false
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_front, blend_add, depth_draw_never;\nvoid fragment() { float up = clamp(UV.y * 2.0, 0.0, 1.0); ALBEDO = vec3(1.0, 0.72, 0.2); ALPHA = 0.42 * up * up * up; }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.name = "Beam"
	mi.mesh = c
	mi.material_override = mat
	mi.position.y = height * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The pieces of the crystal a new core of Bochet's lies in until the next turn, each its own node (they fly apart
## when it opens): one block over the core and spikes round it.
static func crystal() -> Array[Node3D]:
	var ice: StandardMaterial3D = _mat(Color(Color("9a6bff"), 0.22), 0.05, 0.1)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.emission_enabled = true
	ice.emission = Color("5a2fc0")
	ice.emission_energy_multiplier = 0.15
	var hard: StandardMaterial3D = ice.duplicate()
	hard.albedo_color = Color(Color("8f62f0"), 0.85)
	var out: Array[Node3D] = []
	var block := Node3D.new()
	_bit(block, _cone(1.08, 0.8, 0.5, 6), ice, Vector3(0, 0.25, 0))
	out.append(block)
	# [angle, how far out, thickness, height, tilt]
	for q: PackedFloat32Array in [PackedFloat32Array([0.35, 1.06, 0.26, 0.85, 0.5]), PackedFloat32Array([1.4, 1.12, 0.2, 0.55, 0.65]),
			PackedFloat32Array([2.45, 1.06, 0.27, 0.9, 0.5]), PackedFloat32Array([3.2, 1.1, 0.22, 0.72, 0.55]),
			PackedFloat32Array([4.1, 1.0, 0.30, 0.9, 0.45]), PackedFloat32Array([5.3, 1.06, 0.27, 0.95, 0.48])]:
		var one := Node3D.new()
		one.position = Vector3(cos(q[0]) * q[1], 0, sin(q[0]) * q[1])
		var lean := Basis(Vector3(sin(q[0]), 0, -cos(q[0])), -q[4])
		var foot := Vector3(0, q[3] * 0.28, 0)
		_bit(one, _cone(q[2], q[2] * 0.75, q[3] * 0.62, 5), hard, foot).basis = lean
		_bit(one, _cone(q[2] * 0.75, 0.0, q[3] * 0.4, 5), hard, foot + lean * Vector3(0, q[3] * 0.51, 0)).basis = lean
		out.append(one)
	return out


# --- mines ------------------------------------------------------------------------------------------------------

## How high the core lies on the mine.
const LIFT: Dictionary[String, float] = {"spikes": 0.2, "glue": 0.2, "spring": 0.74, "gulp": 0.42, "bomb": 0.86, "blast": 0.26}


## The thing itself, at the core's hex on the ground.
static func mine(kind: String) -> Node3D:
	var n := Node3D.new()
	var steel: StandardMaterial3D = _mat(Color("d9dde2"), 0.3, 0.35)
	var dark: StandardMaterial3D = _mat(Color("1d1b22"), 0.5)
	match kind:
		"spikes":
			_bit(n, _cone(0.86, 0.8, 0.12, 6), dark, Vector3(0, 0.06, 0))
			for i: int in 12:
				var a: float = TAU * i / 12.0
				var p := Vector3(cos(a), 0, sin(a))
				_bit(n, _cone(0.11, 0.0, 0.52, 8), steel, p * 0.82 + Vector3(0, 0.3, 0)).basis = Basis(Quaternion(Vector3.UP, (p * 0.55 + Vector3.UP).normalized()))
		"glue":
			var slime: StandardMaterial3D = _mat(Color("7be03a"), 0.08)
			slime.clearcoat_enabled = true
			_bit(n, _ball(0.8), slime, Vector3(0, 0.02, 0)).scale = Vector3(1, 0.3, 1)
			for q: Vector3 in [Vector3(0.0, 0.72, 0.34), Vector3(0.9, 0.8, 0.24), Vector3(1.7, 0.7, 0.36), Vector3(2.7, 0.82, 0.26),
					Vector3(3.5, 0.72, 0.34), Vector3(4.4, 0.8, 0.28), Vector3(5.4, 0.74, 0.32)]:
				_bit(n, _ball(q.z), slime, Vector3(cos(q.x) * q.y, 0.03, sin(q.x) * q.y)).scale = Vector3(1, 0.5, 1)
			for q: Vector2 in [Vector2(0.5, 0.17), Vector2(1.5, 0.22), Vector2(2.4, 0.15), Vector2(4.0, 0.2), Vector2(5.2, 0.17)]:
				_bit(n, _ball(q.y), slime, Vector3(cos(q.x) * 0.6, 0.3, sin(q.x) * 0.6)).scale = Vector3(1, 0.7, 1)
		"spring":
			_bit(n, _cone(0.84, 0.84, 0.08, 6), _mat(Color("ff8a1f"), 0.5), Vector3(0, 0.04, 0))
			var pts := PackedVector3Array()
			for i: int in 57:
				var a: float = TAU * i / 16.0
				pts.append(Vector3(cos(a) * 0.68, 0.12 + 0.62 * i / 56.0, sin(a) * 0.68))
			_tube(n, pts, 0.055, steel)
		"gulp":
			_mouth(n)
		"bomb":
			_bit(n, _ball(0.86), _mat(Color("17161b"), 0.25, 0.2), Vector3(0, 0.36, 0)).scale = Vector3(1, 0.62, 1)
			var band := TorusMesh.new()
			band.inner_radius = 0.83
			band.outer_radius = 0.93
			_bit(n, band, _mat(Color("d9cfbd"), 0.4, 0.0, 0.25), Vector3(0, 0.34, 0))
			_bit(n, _cone(0.17, 0.17, 0.2, 16), _mat(Color("4a4752"), 0.4, 0.4), Vector3(0.72, 0.66, -0.36)).rotation = Vector3(-0.35, 0, -0.75)
			_tube(n, PackedVector3Array([Vector3(0.78, 0.74, -0.39), Vector3(0.9, 0.95, -0.44), Vector3(1.0, 1.02, -0.36), Vector3(1.06, 1.12, -0.24)]), 0.045, _mat(Color("d8b98a"), 0.8))
			_bit(n, _ball(0.13), _mat(Color("ffb02e"), 0.5, 0.0, 2.5), Vector3(1.08, 1.18, -0.2))
		"blast":
			_bit(n, _cone(0.7, 0.62, 0.2, 6), dark, Vector3(0, 0.1, 0))
			var glow: StandardMaterial3D = _mat(Color("39d6ff"), 0.4, 0.0, 0.7)
			for i: int in 6:
				var a: float = TAU * i / 6.0
				var pr := PrismMesh.new()
				pr.size = Vector3(0.5, 0.34, 0.12)
				_bit(n, pr, glow, Vector3(cos(a), 0, sin(a)) * 0.86 + Vector3(0, 0.12, 0)).basis = \
					Basis(Vector3(-sin(a), 0, cos(a)), Vector3(cos(a), 0, sin(a)), Vector3.UP).orthonormalized()
	return n


## GULP is Bochet's own mouth lying open under the core: two jaws with his teeth, his eyes on the lower one. The jaws
## are kept as the meta "jaws" for `bite`.
static func _mouth(n: Node3D) -> void:
	var skin: StandardMaterial3D = _mat(Color("4b2f92"), 0.55, 0.0, 0.12)
	var deep: StandardMaterial3D = _mat(Color("6e0d18"), 0.6, 0.0, 0.15)
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	deep.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tooth: StandardMaterial3D = _mat(Bochet.TOOTH, 0.35, 0.0, 0.1)
	var pair: Array[Node3D] = []
	for q: float in [1.0, -1.0]:
		var jaw := Node3D.new()
		jaw.position = Vector3(0, 0.12, q * 0.1)
		n.add_child(jaw)
		var lip := PackedVector2Array()
		var gum := PackedVector2Array()
		for i: int in 19:
			var a: float = PI * i / 18.0
			lip.append(Vector2(cos(a) * 1.12, sin(a) * 1.05 * q))
			gum.append(Vector2(cos(a) * 0.93, sin(a) * 0.86 * q))
		_bit(jaw, _plate(lip, 0.2), skin, Vector3.ZERO)
		_bit(jaw, _plate(gum, 0.04), deep, Vector3(0, 0.11, 0))
		for i: int in 7:
			var a: float = PI * (i + (0.5 if q > 0.0 else 0.95)) / 7.4
			_bit(jaw, _cone(0.13, 0.0, 0.42, 10), tooth, Vector3(cos(a) * 0.98, 0.27, sin(a) * 0.92 * q)).basis = \
				Basis(Quaternion(Vector3.UP, Vector3(-cos(a) * 0.22, 1, -sin(a) * 0.22 * q).normalized()))
		if q > 0.0:
			var brow := Node3D.new()
			brow.position = Vector3(0, -0.11, 0.55)
			brow.rotation.x = PI * 0.5
			jaw.add_child(brow)
			for e: float in [-1.0, 1.0]:
				var eye := Node3D.new()
				eye.position = Vector3(0.4 * e, 0, 0)
				eye.scale = Vector3.ONE * 0.34
				brow.add_child(eye)
				Bochet._cut(eye, Bochet.disc(Vector2.ZERO, 1.0, 26), Bochet.EYE, 0.02, 0.3, 0.36 * e)
				Bochet._cut(eye, Bochet.disc(Vector2.ZERO, 0.6, 20), Bochet.IRIS, 0.05, 0.3, 0.36 * e)
				Bochet._cut(eye, Bochet.lens(Vector2(0, -0.62), Vector2(0, 0.62), 0.5, 7), Bochet.PUPIL, 0.08, 0.3, 0.36 * e)
		pair.append(jaw)
	n.set_meta("jaws", pair)


## A GULP's jaws: 0 lying open under the core, 1 shut over it.
static func bite(n: Node3D, k: float) -> void:
	if not n.has_meta("jaws"):
		return
	var pair: Array[Node3D] = n.get_meta("jaws")
	pair[0].rotation.x = -1.36 * k
	pair[1].rotation.x = 1.36 * k


# --- parts ------------------------------------------------------------------------------------------------------

static func _mat(c: Color, rough: float = 0.45, metal: float = 0.0, glow: float = 0.0) -> StandardMaterial3D:
	var a := StandardMaterial3D.new()
	a.albedo_color = c
	a.roughness = rough
	a.metallic = metal
	if glow > 0.0:
		a.emission_enabled = true
		a.emission = c
		a.emission_energy_multiplier = glow
	return a


static func _bit(to: Node3D, mesh: Mesh, a: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = a
	mi.position = at
	to.add_child(mi)
	return mi


static func _cone(low: float, top: float, height: float, sides: int = 24) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = low
	c.top_radius = top
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return c


static func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s


static func _tube(to: Node3D, pts: PackedVector3Array, r: float, a: Material) -> void:
	var joint: SphereMesh = _ball(r)
	for i: int in pts.size() - 1:
		var d: Vector3 = pts[i + 1] - pts[i]
		_bit(to, _cone(r, r, d.length() + r * 0.5, 10), a, (pts[i] + pts[i + 1]) * 0.5).basis = Basis(Quaternion(Vector3.UP, d.normalized()))
		_bit(to, joint, a, pts[i + 1])


## A flat plate cut to `pts` (x, z), `high` thick, round its own middle height.
static func _plate(pts: PackedVector2Array, high: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = pts.size()
	var h: float = high * 0.5
	var mid := Vector2.ZERO
	for p: Vector2 in pts:
		mid += p / n
	for up: float in [1.0, -1.0]:
		st.set_normal(Vector3(0, up, 0))
		for i: int in range(1, n - 1):
			for p: Vector2 in [pts[0], pts[i], pts[i + 1]]:
				st.add_vertex(Vector3(p.x, h * up, p.y))
	for i: int in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var o: Vector2 = (b - a).orthogonal().normalized()
		if o.dot((a + b) * 0.5 - mid) < 0.0:
			o = -o
		st.set_normal(Vector3(o.x, 0, o.y))
		for v: Vector3 in [Vector3(a.x, h, a.y), Vector3(b.x, h, b.y), Vector3(b.x, -h, b.y), Vector3(a.x, h, a.y), Vector3(b.x, -h, b.y), Vector3(a.x, -h, a.y)]:
			st.add_vertex(v)
	return st.commit()
