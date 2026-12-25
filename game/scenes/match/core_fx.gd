class_name CoreFx
extends Node3D
## What a spent core does on the table (GDD 10a; Marko 2026-12-25, picks T1 to T4 and U1 to U4): it bursts into its
## hero's ball with who spent it and what it gives in words by the ball, the shockwave's rings, the rings where the
## core comes down again. The HUD flies the small card there first (CoreHand.fly); every wait here is from the moment
## the core was spent.

## From the core reaching the ball to the core leaving it for the table.
const STAYS: float = 1.15
## The waves start this long after the core is in the ball, and the balls fly with them.
const WAVE_AFTER: float = 0.14
## Bochet's hand comes this long after it, when the words are gone.
const HAND_AFTER: float = 1.2
const WORDS := {"pwr": "+3000 PWR", "dmg": "+3 DMG", "kb": "+3 KB", "en": "+2 ENERGY"}
const SPECIAL_WORDS := {"wave": ["SHOCKWAVE", "ALL WITHIN 2 FLY 3 SPACES"], "giant": ["GIANT BALL", "WT 4 FOR THIS THROW"],
	"again": ["THROW AGAIN", "ONE MORE THROW"], "hand": ["BOCHET'S HAND", "MOVES ANY BALL UP TO 3 SPACES"]}
const TONES: Dictionary[String, Color] = {"pwr": Color("ffe94a"), "dmg": Color("ff4a3f"), "kb": Color("5f7bff"), "en": Color("ffc34a")}
const PURPLE := Color("9b6bff")
const MINE := Color("9cc4ff")
const THEIRS := Color("ff9a8f")

var _hoop: ArrayMesh


static func tone(kind: String) -> Color:
	return TONES.get(kind, PURPLE)


## Core `kind` goes into the ball at `at` (radius `r`) after `wait` seconds. `who` spent it, `ours` or theirs, in the
## colour `side`; `far` 1 near the camera, more when it stands back; `down` points down the screen along the table.
func spend(kind: String, at: Vector3, r: float, who: String, ours: bool, side: Color, wait: float, far: float, down: Vector3) -> void:
	await get_tree().create_timer(wait).timeout
	if not is_inside_tree():
		return
	_burst(at, r, tone(kind), far)
	var words: Array[Node3D] = []
	var gap: float = 0.85
	if SPECIAL_WORDS.has(kind):
		var w: Array = SPECIAL_WORDS[kind]
		words = [JO1Looks.tag(str(w[0]), side, Color.WHITE, 0.95 * far), text(str(w[1]), 0.55 * far, Color("fff4e2"))]
		gap = 0.95
	else:
		words = [text("%s SPENDS A CORE" % who.to_upper(), 0.3 * far, MINE if ours else THEIRS), text(str(WORDS.get(kind, "")), 0.72 * far, tone(kind).lightened(0.35))]
	for i: int in words.size():
		var n: Node3D = words[i]
		add_child(n)
		n.position = at + Vector3(0, 0.1, 0) + down * (r + 0.35 + (0.25 + gap * i) * far)
		n.scale = Vector3.ONE * 0.01
		var t: Tween = n.create_tween()
		t.tween_property(n, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# Out of the way before the hand goes for its ball.
		t.tween_interval(HAND_AFTER - 0.35 if kind == "hand" else 1.35)
		t.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2)
		t.tween_callback(n.queue_free)


## The rings of a shockwave that reaches `reach` metres.
func wave(at: Vector3, reach: float) -> void:
	var tones: Array[Color] = [Color("d9c4ff"), PURPLE, Color("6a3df0")]
	for i: int in 3:
		_ring(at + Vector3(0, 0.14 + 0.02 * i, 0), 0.05, reach, 0.55, 0.13 * i, tones[i])


## A core is down on the table: two rings say where.
func landed(at: Vector3, kind: String, far: float) -> void:
	for i: int in 2:
		_ring(at + Vector3(0, 0.12, 0), 0.9, 2.4 * far, 0.8, 0.28 * i, tone(kind).lightened(0.3))


func _ring(at: Vector3, from: float, to: float, time: float, wait: float, color: Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _hoop_mesh()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a := StandardMaterial3D.new()
	a.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	a.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	a.cull_mode = BaseMaterial3D.CULL_DISABLED
	a.albedo_color = color
	m.material_override = a
	add_child(m)
	m.position = at
	m.scale = Vector3.ONE * from
	m.visible = false
	var t: Tween = m.create_tween()
	t.tween_interval(maxf(wait, 0.001))
	t.tween_callback(m.show)
	t.tween_property(m, "scale", Vector3.ONE * to, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(a, "albedo_color:a", 0.0, time)
	t.tween_callback(m.queue_free)


func _burst(at: Vector3, r: float, color: Color, far: float) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	var mats: Array[StandardMaterial3D] = []
	for c: Color in [color, Color.WHITE]:
		var a := StandardMaterial3D.new()
		a.albedo_color = c
		a.emission_enabled = true
		a.emission = c
		a.emission_energy_multiplier = 0.9
		mats.append(a)
	for i: int in 24:
		var m := MeshInstance3D.new()
		m.mesh = ball
		m.material_override = mats[1 if i % 3 == 0 else 0]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		var a: float = TAU * fmod(i * 0.381966, 1.0)
		var rise: float = (0.6 + 1.3 * fmod(i * 0.61, 1.0)) * 1.2
		var fly: Callable = func(g: float) -> void:
			m.position = at + Vector3(cos(a) * (r + 1.3 * g), r + rise * sin(g * PI), sin(a) * (r + 1.3 * g))
			m.scale = Vector3.ONE * maxf(0.11 * far * (1.0 - g), 0.001)
		fly.call(0.0)
		var t: Tween = m.create_tween()
		t.tween_method(fly, 0.0, 1.0, 0.4 + 0.02 * (i % 6))
		t.tween_callback(m.queue_free)


## Plain words over the table, always on top: no plate behind them, so they never look like a button.
static func text(words: String, height: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font = UiTheme.display_bold()
	l.font_size = 72
	l.outline_size = 20
	l.outline_modulate = Color(0, 0, 0, 0.92)
	l.modulate = color
	l.pixel_size = height / 72.0
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 14
	l.outline_render_priority = 13
	return l


## A flat ring of outer radius 1.
func _hoop_mesh() -> ArrayMesh:
	if _hoop != null:
		return _hoop
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 64:
		var a0: float = TAU * i / 64.0
		var a1: float = TAU * (i + 1) / 64.0
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		for v: Vector3 in [p0 * 0.86, p0, p1, p0 * 0.86, p1, p1 * 0.86]:
			st.add_vertex(v)
	_hoop = st.commit()
	return _hoop
