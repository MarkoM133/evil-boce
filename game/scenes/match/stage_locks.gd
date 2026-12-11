class_name StageLocks
extends Node3D
## A locked stage on the table (Dark Incense, LOCK_STAGE; Marko's pick L2, 2026-12-11): the stage goes dark, two
## chains lie across it crossing over its middle hex, a padlock sits where they cross and a lilac tag says
## "LOCKED · n" (turns left, this one counted). Locking plays in: the dark fades in, the chains fall link by link one
## after the other, the padlock drops, bounces and snaps shut, the tag pops. Unlocking plays out: the padlock springs
## open and flies off, the chains fall apart towards the rims and fade, the dark goes.
## The match scene calls sync() after every redraw; only a change of what is locked builds anything.

const INK := Color("12091c")
const LILAC := Color("b9a6d6")
## How far each chain reaches from the middle hex, in hex sizes; links per chain.
const REACH: float = 2.7
const LINKS: int = 23
## Seconds: when the dark starts, between links, between the two chains.
const LOCK_START: float = 0.15
const LINK_STEP: float = 0.022
const CHAIN_GAP: float = 0.3

var arena: Arena
var hex_size: float = 1.0
## Stage id -> {"root": Node3D, "until": int, "turn": int}
var _shown: Dictionary = {}


func setup(arena_: Arena, hex_size_: float) -> void:
	arena = arena_
	hex_size = hex_size_


## Brings the table in line with the state. `animate`: play the lock and unlock (false while a game is loaded, a
## replay jumps or the scene redraws quietly).
func sync(state: GameState, animate: bool) -> void:
	var want: Dictionary = {}
	for st: StageState in state.stages:
		if st.placed and st.revealed and st.locked_until >= state.turn:
			want[st.id] = st
	for id: String in _shown.keys():
		var had: Dictionary = _shown[id]
		var st: StageState = want.get(id)
		if st != null and JsonUtil.as_int(had["until"]) == st.locked_until and JsonUtil.as_int(had["turn"]) == state.turn:
			continue
		_shown.erase(id)
		var old: Node3D = had["root"]
		# Still locked, the count changed: drawn again without a show. Over: it falls apart.
		if st == null and animate and is_instance_valid(old):
			_unlock(old)
		elif is_instance_valid(old):
			old.queue_free()
		if st != null:
			_shown[id] = {"root": _build(st, state, false), "until": st.locked_until, "turn": state.turn}
	for id: String in want:
		if _shown.has(id):
			continue
		var st: StageState = want[id]
		_shown[id] = {"root": _build(st, state, animate), "until": st.locked_until, "turn": state.turn}


func clear() -> void:
	for id: String in _shown:
		var root: Node3D = _shown[id]["root"]
		if is_instance_valid(root):
			root.queue_free()
	_shown.clear()


func _build(st: StageState, state: GameState, animate: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Lock_%s" % st.id.replace(":", "_")
	add_child(root)
	var cells: Array[Vector2] = []
	for a: Vector2i in st.footprint():
		cells.append(arena.map.to_world(a))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var dark: String = ""
	for c: Vector2 in cells:
		for p: Vector2 in JO1Looks.hex_corners(c, hex_size):
			lo = lo.min(p)
			hi = hi.max(p)
		dark += '<polygon points="%s" fill="#1b1026" fill-opacity=".4"/>' % JO1Looks._pts(JO1Looks.hex_corners(c, hex_size, 0.97))
	lo -= Vector2(0.2, 0.2)
	hi += Vector2(0.2, 0.2)
	var tint: MeshInstance3D = JO1Looks.ground(dark, lo, hi, 0.06)
	tint.name = "Dark"
	root.add_child(tint)
	# The links: one oval stamped along each chain, every other one turned across.
	var chains := Node3D.new()
	chains.name = "Chains"
	root.add_child(chains)
	var stamps: Array[MeshInstance3D] = []
	for rx: float in [0.17, 0.11]:
		var body: String = ('<ellipse cx="0" cy="0" rx="%.3f" ry=".09" fill="none" stroke="#1b1026" stroke-width=".1"/>'
			+ '<ellipse cx="0" cy="0" rx="%.3f" ry=".09" fill="none" stroke="#d8d0e4" stroke-width=".055"/>') % [rx, rx]
		stamps.append(JO1Looks.ground(body, Vector2(-0.25, -0.16), Vector2(0.25, 0.16), 0.0))
	var mid: Vector2 = arena.map.to_world(st.center)
	var reach: float = hex_size * REACH
	for ci: int in 2:
		var ang: float = PI * (0.25 if ci == 0 else 0.75)
		var d := Vector2(cos(ang), sin(ang))
		for k: int in LINKS:
			var t: float = lerpf(-reach, reach, float(k) / float(LINKS - 1))
			var p: Vector2 = mid + d * t
			var link: MeshInstance3D = stamps[k % 2].duplicate()
			link.material_override = (stamps[k % 2].material_override as StandardMaterial3D).duplicate()
			link.position = Vector3(p.x, 0.07 + 0.006 * ci, p.y)
			link.rotation.y = -(ang + (PI * 0.5 if k % 2 == 1 else 0.0))
			link.set_meta("order", float(k) * LINK_STEP + CHAIN_GAP * ci)
			link.set_meta("out", Vector3(d.x, 0.0, d.y) * signf(t if absf(t) > 0.01 else 1.0))
			chains.add_child(link)
	for s: MeshInstance3D in stamps:
		s.free()
	var mid3: Vector3 = arena.hex_center(st.center)
	var lock := Sprite3D.new()
	lock.name = "Padlock"
	lock.texture = JO1Looks.texture(padlock_svg(false))
	lock.pixel_size = 0.0045
	lock.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lock.no_depth_test = true
	lock.render_priority = 12
	lock.shaded = false
	lock.position = mid3 + Vector3(0.0, 0.45, 0.0)
	root.add_child(lock)
	var left: int = maxi(1, st.locked_until - state.turn + 1)
	var tag: Node3D = JO1Looks.tag("LOCKED · %d" % left, LILAC, INK)
	tag.name = "Tag"
	tag.position = mid3 + Vector3(0.0, 0.55, hex_size * 1.6)
	root.add_child(tag)
	if animate:
		_lock_in(root)
	return root


## The lock plays in (see the class).
func _lock_in(root: Node3D) -> void:
	var tint: MeshInstance3D = root.get_node("Dark")
	var tmat: StandardMaterial3D = tint.material_override
	tmat.albedo_color.a = 0.0
	var tw: Tween = root.create_tween()
	tw.tween_interval(LOCK_START)
	tw.tween_property(tmat, "albedo_color:a", 1.0, 0.35)
	for node: Node in root.get_node("Chains").get_children():
		var link := node as MeshInstance3D
		var land: float = link.position.y
		link.visible = false
		link.position.y = 1.1
		link.scale = Vector3.ONE * 1.5
		var order: float = link.get_meta("order", 0.0)
		var lt: Tween = root.create_tween()
		lt.tween_interval(LOCK_START + 0.15 + order)
		lt.tween_callback(func() -> void: link.visible = true)
		lt.tween_property(link, "position:y", land, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		lt.parallel().tween_property(link, "scale", Vector3.ONE, 0.16)
	var drop: float = LOCK_START + 0.15 + CHAIN_GAP + LINK_STEP * LINKS + 0.15
	var lock: Sprite3D = root.get_node("Padlock")
	var rest: float = lock.position.y
	lock.visible = false
	lock.position.y = rest + 3.15
	var pt: Tween = root.create_tween()
	pt.tween_interval(drop)
	pt.tween_callback(func() -> void: lock.visible = true)
	pt.tween_property(lock, "position:y", rest, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	pt.tween_property(lock, "scale", Vector3.ONE * 1.3, 0.08)
	pt.tween_property(lock, "scale", Vector3.ONE, 0.14)
	var tag: Node3D = root.get_node("Tag")
	tag.scale = Vector3.ONE * 0.01
	var gt: Tween = root.create_tween()
	gt.tween_interval(drop + 0.6)
	gt.tween_property(tag, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The lock plays out (see the class), then the node goes.
func _unlock(root: Node3D) -> void:
	var start: float = 0.2
	var lock: Sprite3D = root.get_node("Padlock")
	var pt: Tween = root.create_tween()
	pt.tween_interval(start)
	pt.tween_property(lock, "scale", Vector3.ONE * 1.25, 0.1)
	pt.tween_callback(func() -> void: lock.texture = JO1Looks.texture(padlock_svg(true)))
	pt.tween_property(lock, "scale", Vector3.ONE, 0.1)
	pt.tween_property(lock, "position:y", lock.position.y + 1.15, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pt.parallel().tween_property(lock, "modulate:a", 0.0, 0.45)
	for node: Node in root.get_node("Chains").get_children():
		var link := node as MeshInstance3D
		var mat: StandardMaterial3D = link.material_override
		var out: Vector3 = link.get_meta("out")
		var order: float = link.get_meta("order", 0.0)
		var lt: Tween = root.create_tween()
		lt.tween_interval(start + 0.25 + absf(order - 0.25) * 0.15)
		lt.tween_property(link, "position", link.position + out * 0.55 + Vector3(0, -0.02, 0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lt.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.45)
	var tmat: StandardMaterial3D = (root.get_node("Dark") as MeshInstance3D).material_override
	var ft: Tween = root.create_tween()
	ft.tween_interval(start + 0.45)
	ft.tween_property(tmat, "albedo_color:a", 0.0, 0.5)
	ft.parallel().tween_property(root.get_node("Tag"), "scale", Vector3.ONE * 0.01, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	ft.tween_callback(root.queue_free)


## The padlock, shut or sprung open.
static func padlock_svg(open: bool) -> String:
	var shackle: String = "M16 32 V12 a16 16 0 0 1 32 0 V16" if open else "M16 32 V20 a16 16 0 0 1 32 0 V32"
	return ('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="148" viewBox="0 -8 64 82">'
		+ '<path d="%s" fill="none" stroke="#1b1026" stroke-width="12"/>' % shackle
		+ '<path d="%s" fill="none" stroke="#d8cfe6" stroke-width="7"/>' % shackle
		+ '<rect x="4" y="30" width="56" height="42" rx="7" fill="#1b1026"/><rect x="7" y="33" width="50" height="36" rx="5" fill="#b9a6d6"/>'
		+ '<circle cx="32" cy="47" r="5" fill="#1b1026"/><rect x="29.5" y="49" width="5" height="11" rx="2" fill="#1b1026"/></svg>')
