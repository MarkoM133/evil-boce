class_name DQ4Fx
extends Node3D
## What the DQ4 mechanics put on the table, drawn from the state: the hidden blades and marks this screen may see, the
## threads of a hero nothing moves, the jewel of a hero that is shut away, and a ball cut by a hidden blade.

const CUT_TIME: float = 0.9
const APPEAR_TIME: float = 0.25

## Where a hero's ball is: Callable(hero id) -> [Vector3 ball, float radius, Vector3 head, bool shown] (as DQ3Fx.where).
var where: Callable
var map: HexMap
var _things: Dictionary[String, Node3D] = {}
var _threads: Dictionary[String, Node3D] = {}
var _jewels: Dictionary[String, Node3D] = {}
## Blades already shown cutting, so the log does not show them again once the roll is over.
var _cuts: Dictionary[String, bool] = {}
var _seen: int = -1


## Whether the hero is shut away: it can neither be activated nor fight nor put Energy.
static func shut_away(h: HeroState) -> bool:
	return h.is_on_map() and h.has_status("stun") and h.has_status("no_battle") and h.has_status("no_energy")


## `shown`: the hidden things this screen may see (GameState.hidden entries with their hex).
func sync(state: GameState, engine: RulesEngine, shown: Array[Dictionary], hex_size: float, quiet: bool) -> void:
	var ids: Dictionary[String, bool] = {}
	for x: Dictionary in shown:
		var id: String = str(x.get("id", ""))
		ids[id] = true
		if _things.has(id) or _cuts.has(id):
			continue
		var node: Node3D = DQ4Looks.hidden_blade(hex_size) if str(x.get("kind", "")) == "blade" else DQ4Looks.hidden_mark(hex_size)
		var at: Vector2 = map.to_world(JsonUtil.as_hex(x["hex"]))
		node.position = Vector3(at.x, 0, at.y)
		add_child(node)
		_things[id] = node
		if not quiet:
			node.scale = Vector3.ONE * 0.01
			node.create_tween().tween_property(node, "scale", Vector3.ONE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for id: String in _things.keys():
		if not ids.has(id):
			_things[id].queue_free()
			_things.erase(id)
	var tied: Array[String] = []
	var shut: Array[String] = []
	for h: HeroState in state.heroes:
		if h.is_ko() or not h.is_on_map():
			continue
		if shut_away(h):
			shut.append(h.id)
		if engine.held(state, h):
			tied.append(h.id)
	_keep(_threads, tied, DQ4Looks.threads)
	_keep(_jewels, shut, DQ4Looks.jewel)
	var n: int = state.log.size()
	if quiet or _seen < 0 or n < _seen:
		_cuts.clear()
	else:
		for i: int in range(_seen, n):
			var e: Dictionary = state.log[i]
			# A hero a card put on a hidden blade: no ball rolled into it, so nothing has shown it yet.
			if str(e.get("type", "")) == "blade_cut" and not str(e.get("hero", "")).is_empty():
				cut(str(e.get("id", "")), str(e["hero"]))
		if n > _seen:
			_cuts.clear()
	_seen = n
	_process(0.0)


func _keep(have: Dictionary[String, Node3D], want: Array[String], make: Callable) -> void:
	for id: String in have.keys():
		if not want.has(id):
			have[id].queue_free()
			have.erase(id)
	for id: String in want:
		var w: Array = where.call(id)
		var r: float = w[1]
		if have.has(id) and not is_equal_approx(JsonUtil.as_float(have[id].get_meta("r", 0.0)), r):
			have[id].queue_free()
			have.erase(id)
		if not have.has(id):
			var made: Node3D = make.call(r)
			made.set_meta("r", r)
			add_child(made)
			have[id] = made


func _process(_delta: float) -> void:
	for set_: Dictionary[String, Node3D] in [_threads, _jewels]:
		for id: String in set_:
			var w: Array = where.call(id)
			set_[id].position = w[0]
			set_[id].visible = w[3]


## The ball of `hero` has run into the hidden blade `id`: blades stand in it for a moment. False when it was shown already.
func cut(id: String, hero: String) -> bool:
	if _cuts.has(id):
		return false
	_cuts[id] = true
	if _things.has(id):
		_things[id].queue_free()
		_things.erase(id)
	var w: Array = where.call(hero)
	var r: float = w[1]
	var node: Node3D = DQ4Looks.stuck(r)
	add_child(node)
	node.position = w[0]
	var full: Vector3 = node.scale
	node.scale = full * 1.6
	var t: Tween = node.create_tween()
	t.tween_method(func(_k: float) -> void:
		var now: Array = where.call(hero)
		node.position = now[0], 0.0, 1.0, CUT_TIME)
	t.parallel().tween_property(node, "scale", full, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for b: Node in node.get_children():
		var mat: ShaderMaterial = (b as MeshInstance3D).material_override
		t.parallel().tween_method(func(k: float) -> void: mat.set_shader_parameter("seen", k), 1.0, 0.0, 0.3).set_delay(CUT_TIME - 0.3)
	t.tween_callback(node.queue_free)
	return true
