class_name MineFx
extends Node3D
## Mines going off on the table (GDD 10a; Marko 2026-12-25, mine A and G1): the mine comes up out of the ground where
## the core lay, does what it does, and its name stands below on a plate in its owner's colour with a line in plain
## words. A GULP shuts over the core, and spits it out where it lies next. A core that is taken jumps into the ball.
## Only a look: the sim moves the balls and the rules do the damage.

## A GULP has gone down with the core; it may come up again elsewhere.
const EATEN: float = 1.15
## From a GULP coming up to the core lying still on its new space.
const SPAT: float = 0.9
## The whole of a mine, words too.
const LASTS: float = 2.7
const SAYS: Dictionary[String, String] = {"spikes": "2 DMG", "glue": "THE BALL STOPS", "spring": "BOUNCES BACK",
	"gulp": "THE CORE LANDS ELSEWHERE", "bomb": "2 DMG WITHIN 2 SPACES", "blast": "ALL WITHIN 2 FLY 3 SPACES"}
## Seconds from the touch to the mine doing it.
const DUE: Dictionary[String, float] = {"spikes": 0.06, "glue": 0.06, "spring": 0.03, "gulp": 0.12, "bomb": 0.14, "blast": 0.0}
const RINGS: Dictionary[String, Color] = {"spikes": Color.WHITE, "glue": Color("b5ff7a"), "spring": Color("ffc07a"),
	"gulp": Color("d9c4ff"), "bomb": Color("ffd27a"), "blast": Color("7be8ff")}
const SHAKES: Dictionary[String, float] = {"spikes": 0.35, "glue": 0.2, "spring": 0.3, "gulp": 0.3, "bomb": 0.8, "blast": 0.65}

## func(strength: float): the camera shakes.
var shake: Callable = Callable()

var _fx: CoreFx


func _init(fx: CoreFx) -> void:
	_fx = fx


## Everything in the air is gone (a replay jumped).
func clear() -> void:
	for c: Node in get_children():
		c.queue_free()


## 0 → 1 past 1 and back.
static func pop(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 + 2.7 * pow(k - 1.0, 3.0) + 1.7 * pow(k - 1.0, 2.0)


## What the mines under one core do together, a line each: damage once (the bomb's says it all), one push.
static func lines(kinds: Array[String]) -> PackedStringArray:
	var out := PackedStringArray()
	for group: Array in [["bomb", "spikes"], ["blast", "spring", "glue"], ["gulp"]]:
		for kind: String in group:
			if kinds.has(kind):
				out.append(SAYS[kind])
				break
	return out


## The core at `at` jumps into the ball that `ball` (func() -> Vector3, its middle) follows.
func take(kind: String, at: Vector3, ball: Callable) -> void:
	var chip: Node3D = CoreLooks.token(kind, false)
	add_child(chip)
	var step: Callable = func(k: float) -> void:
		if not ball.is_valid():
			return
		var to: Vector3 = ball.call()
		chip.position = at.lerp(to, k * k) + Vector3(0, 2.6 * sin(k * PI), 0)
		chip.scale = Vector3.ONE * lerpf(1.0, 0.35, k * k)
		chip.rotation.y = k * TAU
	step.call(0.0)
	var t: Tween = chip.create_tween()
	t.tween_method(step, 0.0, 1.0, 0.42)
	t.tween_callback(chip.queue_free)


## The mines ([{"kind", "owner": its colour}]) under the core of `core_kind` at `at` go off. `ball` as in `take`,
## `reach` metres for the large ones, `far` and `down` as in CoreFx.spend.
func boom(mines: Array[Dictionary], core_kind: String, at: Vector3, ball: Callable, reach: float, far: float, down: Vector3) -> void:
	var ground := Vector3(at.x, 0.0, at.z)
	var kinds: Array[String] = []
	for m: Dictionary in mines:
		var kind: String = m["kind"]
		if not kinds.has(kind):
			kinds.append(kind)
			_one(kind, core_kind, ground, ball, reach)
	var loud: float = 0.0
	var due: float = 0.0
	for kind: String in kinds:
		loud = maxf(loud, SHAKES[kind])
		due = maxf(due, DUE[kind])
	_words(mines, kinds, ground, due, reach, far, down)
	_after(due, func() -> void:
		if shake.is_valid():
			shake.call(loud))


func _after(wait: float, what: Callable) -> void:
	var t: Tween = create_tween()
	t.tween_interval(maxf(wait, 0.001))
	t.tween_callback(what)


func _words(mines: Array[Dictionary], kinds: Array[String], at: Vector3, due: float, reach: float, far: float, down: Vector3) -> void:
	var size: float = far / 1.44
	var low: float = 3.6 if kinds.has("bomb") or kinds.has("blast") else 2.35
	var side: Vector3 = Vector3.UP.cross(down).normalized() * -1.0
	var all: Array[Node3D] = []
	# Two mines side by side, each name in its owner's colour.
	for i: int in mines.size():
		var kind: String = mines[i]["kind"]
		var color: Color = mines[i]["owner"]
		var t: Node3D = JO1Looks.tag(CoreLooks.MINE_NAMES[kind], color, Color.WHITE, 1.15 * size)
		add_child(t)
		t.position = at + Vector3(0, 0.15, 0) + down * low + side * (i - (mines.size() - 1) * 0.5) * 4.3 * size
		all.append(t)
	var says: PackedStringArray = lines(kinds)
	for i: int in says.size():
		var l: Label3D = CoreFx.text(says[i], 0.66 * size, Color("fff4e2"))
		add_child(l)
		l.position = at + Vector3(0, 0.15, 0) + down * (low + (1.05 + 0.8 * i) * size)
		all.append(l)
	for n: Node3D in all:
		n.scale = Vector3.ONE * 0.01
		var t: Tween = n.create_tween()
		t.tween_interval(maxf(due, 0.001))
		t.tween_property(n, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(LASTS - due - 0.38)
		t.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2)
		t.tween_callback(n.queue_free)


func _one(kind: String, core_kind: String, at: Vector3, ball: Callable, reach: float) -> void:
	var due: float = DUE[kind]
	var large: bool = MatchSettings.BIG_MINES.has(kind)
	var thing: Node3D = CoreLooks.mine(kind)
	add_child(thing)
	thing.position = at + Vector3(0, 0.02, 0)
	if kind == "gulp":
		_eat(thing, core_kind, at)
	else:
		_run(thing, 1.8 if not large else due + 0.06, func(a: float) -> void:
			var go: float = a - due
			var gone: float = smoothstep(0.0, 0.05, go) if large else smoothstep(1.55, 1.8, a)
			var s: float = maxf(pop(a / (0.1 if large else 0.16)) * (1.0 - gone), 0.01)
			thing.scale = Vector3.ONE * s
			if kind == "spikes":
				thing.scale.y = s * (1.0 + 1.5 * sin(clampf(a / 0.3, 0.0, 1.0) * PI))
			elif kind == "spring" and go > 0.0:
				thing.scale.y = s * maxf(1.0 + 1.1 * exp(-go * 5.0) * cos(go * 26.0), 0.15))
		_fx.ring(at + Vector3(0, 0.14, 0), 0.05, reach if large else 1.9, 0.42, due, RINGS[kind])
	if kind == "bomb":
		_after(due, func() -> void: _fire(at, reach))
	elif kind == "glue":
		_strands(at, ball)


func _run(n: Node, seconds: float, step: Callable) -> void:
	step.call(0.0)
	var t: Tween = n.create_tween()
	t.tween_method(step, 0.0, seconds, seconds)
	t.tween_callback(n.queue_free)


## Lumps of fire and soot out to the bomb's reach.
func _fire(at: Vector3, reach: float) -> void:
	var lump := SphereMesh.new()
	lump.radial_segments = 7
	lump.rings = 4
	var skins: Array[StandardMaterial3D] = []
	for c: Color in [Color("ffe08a"), Color("ff9d2e"), Color("e8452a"), Color("4a3f4d"), Color("2b2530")]:
		skins.append(CoreLooks._mat(c, 0.9, 0.0, 0.55 if skins.size() < 3 else 0.05))
	for i: int in 60:
		var m := MeshInstance3D.new()
		m.mesh = lump
		m.material_override = skins[i % 5]
		add_child(m)
		var a: float = TAU * fmod(i * 0.381966, 1.0)
		var out: float = (0.25 + 0.75 * fmod(i * 0.37, 1.0)) * reach * 0.82
		var up: float = fmod(i * 0.61, 1.0) * 2.4
		var big: float = 0.75 + 0.6 * fmod(i * 0.73, 1.0)
		var time: float = 0.34 + 0.09 * (i % 5)
		_run(m, time, func(s: float) -> void:
			var g: float = clampf(s / time, 0.0, 1.0)
			var o: float = out * (1.0 - pow(1.0 - g, 2.6))
			m.position = at + Vector3(cos(a) * o, 0.3 + up * 4.0 * g * (1.0 - g), sin(a) * o)
			m.rotation = Vector3(i, i * 2.0, g * 6.0)
			m.scale = Vector3.ONE * maxf(big * (1.0 - pow(g, 1.6)) * smoothstep(0.0, 0.12, g), 0.001))


## Glue up the sides of the ball.
func _strands(at: Vector3, ball: Callable) -> void:
	for i: int in 9:
		var m: MeshInstance3D = CoreLooks._bit(self, CoreLooks._ball(1.0), CoreLooks._mat(Color("7be03a"), 0.08), at)
		var way := Vector3(cos(TAU * i / 9.0), 0, sin(TAU * i / 9.0))
		var tall: float = 0.3 + 0.34 * absf(sin(i * 1.9))
		_run(m, 1.68, func(s: float) -> void:
			var g: float = maxf(pop((s - DUE["glue"]) / 0.2) * (1.0 - smoothstep(1.43, 1.68, s)), 0.01) if s > DUE["glue"] else 0.01
			if ball.is_valid():
				var b: Vector3 = ball.call()
				m.position = Vector3(b.x, 0.22, b.z) + way * (b.y + 0.12)
			m.scale = Vector3(0.24, tall, 0.24) * g)


## The mouth comes up under the core, shuts over it, chews and goes down.
func _eat(mouth: Node3D, core_kind: String, at: Vector3) -> void:
	var chip: Node3D = CoreLooks.token(core_kind, false)
	add_child(chip)
	_run(chip, 0.26, func(a: float) -> void:
		var t: float = smoothstep(0.03, 0.2, a)
		chip.position = at + Vector3(0, lerpf(0.06, 0.78, t), 0)
		chip.rotation = Vector3(PI * 0.5 * t, 0, 0)
		chip.scale = Vector3.ONE * lerpf(1.0, 0.8, t))
	_run(mouth, 0.98, func(a: float) -> void:
		var up: float = maxf(pop(a / 0.12), 0.01)
		CoreLooks.bite(mouth, smoothstep(0.13, 0.22, a))
		var chew: float = 0.09 * sin(maxf(a - 0.24, 0.0) * 30.0) * smoothstep(0.24, 0.3, a) * (1.0 - smoothstep(0.62, 0.7, a))
		mouth.scale = Vector3(up * (1.0 + chew), up * (1.0 - chew), up * (1.0 + chew))
		mouth.position.y = 0.02 - 2.6 * pow(smoothstep(0.78, 0.98, a), 1.4))


## After `wait` seconds the mouth comes up at `at` and throws the core out; `done` when the core lies there.
func spit(core_kind: String, at: Vector3, wait: float, far: float, done: Callable) -> void:
	_after(wait, func() -> void:
		var mouth: Node3D = CoreLooks.mine("gulp")
		add_child(mouth)
		_run(mouth, 0.66, func(e: float) -> void:
			CoreLooks.bite(mouth, 1.0 - smoothstep(0.1, 0.18, e) * (1.0 - smoothstep(0.38, 0.46, e)))
			mouth.position = at + Vector3(0, 0.02 - 2.6 * (1.0 - smoothstep(0.0, 0.1, e)) - 2.6 * smoothstep(0.5, 0.64, e), 0))
		var chip: Node3D = CoreLooks.token(core_kind, false)
		add_child(chip)
		_run(chip, SPAT, func(e: float) -> void:
			var j: float = clampf((e - 0.16) / 0.52, 0.0, 1.0)
			var b: float = clampf((e - 0.68) / 0.2, 0.0, 1.0)
			chip.visible = j > 0.0
			chip.position = at + Vector3(0, lerpf(0.1, 0.06, j) + 12.0 * j * (1.0 - j) + 1.6 * b * (1.0 - b), 0)
			chip.rotation = Vector3(TAU * j, 0, 0))
		_fx.landed(at, core_kind, far)
		_shaft(at)
		_after(SPAT, done))


## Light over the space where the core comes up, so that both players find it.
func _shaft(at: Vector3) -> void:
	var m := MeshInstance3D.new()
	var pipe: CylinderMesh = CoreLooks._cone(1.0, 1.0, 9.0, 32)
	pipe.cap_top = false
	pipe.cap_bottom = false
	m.mesh = pipe
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = "shader_type spatial; render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled; uniform float k = 0.0; varying float y; void vertex() { y = VERTEX.y / 9.0 + 0.5; } void fragment() { ALBEDO = vec3(0.62, 0.42, 1.0); ALPHA = k * pow(clamp(1.0 - y, 0.0, 1.0), 1.8) * 0.15; }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	m.material_override = mat
	add_child(m)
	m.position = at + Vector3(0, 4.5, 0)
	_run(m, 1.9, func(e: float) -> void: mat.set_shader_parameter("k", smoothstep(0.0, 0.15, e) * (1.0 - smoothstep(1.3, 1.9, e))))
