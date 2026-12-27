class_name MealFx
extends Node3D
## What happens to a meal that is touched (Marko 2026-12-26, picks E1 and P2). The food leaves its plate and floats
## over the ball until it has stopped and the hero stands; the hero eats it in three bites, and only then the number
## says what it gave. A cook that touches its own meal tosses the plate to a friend in a high arc: a friend that
## stands eats it there, one that still rolls takes the food along. Nobody near enough: the plate shakes and stays.
## Only pictures: the rules have settled all of it already (RulesEngine._take_meal).

## The hero has eaten everything it had.
signal fed(hero: String)

const HOVER: float = 1.45
const TOSS_TIME: float = 0.62
const TOSS_HIGH: float = 2.3
## A ball that has not moved for this long has stopped.
const STILL: float = 0.18
## A ball that stopped and still shows no figure after this long eats all the same.
const WAIT_MOST: float = 2.5
const BITES: Array[float] = [0.8, 0.68, 0.01]
const BITE_TIME: float = 0.16
const HEAL := Color("4ade5a")
const POWER := Color("ffee00")
const DRAW := Color("f3efe7")

## func(hero: String) -> BallBody and func(hero: String) -> BallView, null when it is not on the table.
var ball: Callable
var view: Callable
## func() -> float: 1 when the screen's down is +z, -1 for the flipped camera (the figure's mouth faces the viewer).
var front: Callable
## HP a hero really got from its meat, by id (the table says it as it draws the new HP).
var healed: Dictionary[String, int] = {}

## {"food", "kind", "hero", "from", "k", "still", "at", "eating"} in the order they were taken.
var _bag: Array[Dictionary] = []
## Plates in the air, by the hero they fly to.
var _coming: Dictionary[String, int] = {}
var _t: float = 0.0


## True while hero `id` has food over it or on its way.
func feeds(id: String) -> bool:
	return _coming.get(id, 0) > 0 or _bag.any(func(b: Dictionary) -> bool: return b["hero"] == id)


func clear() -> void:
	_bag.clear()
	_coming.clear()
	healed.clear()
	for c: Node in get_children():
		c.queue_free()


## Hero `id` ran over the meal at `at`.
func take(kind: String, at: Vector3, id: String) -> void:
	var plate: Node3D = _plate(kind, at)
	_carry(plate, kind, id)
	_drop_plate(plate, 0.0)


## The cook's meal goes from `at` to hero `id`.
func serve(kind: String, at: Vector3, id: String) -> void:
	var b: BallBody = ball.call(id)
	if b == null:
		return
	var plate: Node3D = _plate(kind, at)
	_coming[id] = _coming.get(id, 0) + 1
	var t: Tween = plate.create_tween().set_parallel()
	t.tween_method(func(k: float) -> void:
		if not is_instance_valid(b):
			return
		# Where the friend is now: it may still be rolling.
		var c: Vector3 = b.global_position
		var way := Vector3(at.x - c.x, 0, at.z - c.z).normalized()
		var to: Vector3 = Vector3(c.x, at.y, c.z) + way * (b.radius() + 0.62)
		plate.position = at.lerp(to, k) + Vector3.UP * sin(PI * k) * TOSS_HIGH, 0.0, 1.0, TOSS_TIME)
	t.tween_property(plate, "rotation:y", TAU, TOSS_TIME)
	t.chain().tween_callback(func() -> void:
		_coming[id] = _coming.get(id, 1) - 1
		_carry(plate, kind, id)
		_drop_plate(plate, 0.5))


## Nobody gets the meal: the token on the table shakes where it lies.
func shake(token: Node3D) -> void:
	var at: Vector3 = token.position
	var t: Tween = token.create_tween()
	t.tween_method(func(k: float) -> void:
		token.position = at + Vector3(sin(k * TAU * 4.0) * 0.12 * (1.0 - k), absf(sin(k * TAU * 2.0)) * 0.08 * (1.0 - k), 0)
		token.rotation.z = sin(k * TAU * 4.0) * 0.16 * (1.0 - k), 0.0, 1.0, 0.55)


func _plate(kind: String, at: Vector3) -> Node3D:
	var n: Node3D = MealLooks.meal(kind)
	n.position = at
	add_child(n)
	return n


## The food comes off its plate and belongs to hero `id` from now on.
func _carry(plate: Node3D, kind: String, id: String) -> void:
	var food: Node3D = plate.get_node("Food")
	var was: Transform3D = food.global_transform
	plate.remove_child(food)
	add_child(food)
	food.global_transform = was
	_bag.append({"food": food, "kind": kind, "hero": id, "from": food.position, "k": 0.0, "still": 0.0, "at": Vector3.INF, "eating": false})


func _drop_plate(plate: Node3D, wait: float) -> void:
	var t: Tween = plate.create_tween()
	t.tween_interval(wait + 0.001)
	t.tween_property(plate, "position:y", plate.position.y + 0.55, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(plate, "rotation:x", TAU, 0.34)
	t.parallel().tween_property(plate, "scale", Vector3.ONE * 0.01, 0.16).set_delay(0.2)
	t.tween_callback(plate.queue_free)


func _process(delta: float) -> void:
	if _bag.is_empty():
		return
	_t += delta
	var seen: Dictionary[String, int] = {}
	for b: Dictionary in _bag.duplicate():
		var id: String = b["hero"]
		var food: Node3D = b["food"]
		var body: BallBody = ball.call(id)
		var i: int = seen.get(id, 0)
		seen[id] = i + 1
		if body == null or not body.visible:
			# Its hero has left the table: nobody eats this one.
			if not JsonUtil.as_bool(b["eating"]):
				_bag.erase(b)
				_fall(food, str(b["kind"]))
			continue
		if JsonUtil.as_bool(b["eating"]):
			continue
		var c: Vector3 = body.global_position
		var was: Vector3 = b["at"]
		b["still"] = JsonUtil.as_float(b["still"]) + delta if was != Vector3.INF and c.distance_to(was) < 0.004 else 0.0
		b["at"] = c
		var of: int = _bag.filter(func(x: Dictionary) -> bool: return x["hero"] == id).size()
		var v: BallView = view.call(id)
		var up: float = HOVER + (body.radius() * 2.0 + 0.3 if v != null and v.is_open() else 0.0)
		var k: float = minf(JsonUtil.as_float(b["k"]) + delta * 3.6, 1.0)
		b["k"] = k
		var from: Vector3 = b["from"]
		var to: Vector3 = c + Vector3(0.95 * (i - (of - 1) * 0.5), up + 0.08 * sin(_t * 9.0 + i), 0)
		var goal: Vector3 = from.lerp(to, k) + Vector3.UP * sin(PI * k) * 0.6
		food.position = goal if k < 1.0 else food.position.lerp(goal, 1.0 - exp(-delta * 16.0))
		if i == 0 and k >= 1.0 and JsonUtil.as_float(b["still"]) >= STILL \
				and ((v != null and v.is_open() and JsonUtil.as_float(b["still"]) > STILL + 0.3) or JsonUtil.as_float(b["still"]) > WAIT_MOST):
			b["eating"] = true
			_eat(b, body, v)


## Three bites in front of the figure's mouth, and what it gave.
func _eat(b: Dictionary, body: BallBody, v: BallView) -> void:
	var food: Node3D = b["food"]
	var kind: String = b["kind"]
	var id: String = b["hero"]
	var side: float = front.call()
	var mouth: Vector3 = body.global_position + Vector3(0, body.radius() + 0.55, 0.55 * side)
	var from: Vector3 = food.position
	var whole: Vector3 = food.scale
	var t: Tween = food.create_tween()
	t.tween_method(func(k: float) -> void: food.position = from.lerp(mouth, k) + Vector3.UP * sin(PI * k) * 0.4, 0.0, 1.0, 0.24)
	var left: float = 1.0
	for bite: float in BITES:
		left *= bite
		var now: float = left
		t.tween_callback(func() -> void:
			food.scale = whole * now
			_crumbs(mouth, kind, 7)
			if v != null and is_instance_valid(v):
				v.chew())
		t.tween_interval(BITE_TIME)
	t.tween_callback(func() -> void:
		food.queue_free()
		_bag.erase(b)
		if v != null and is_instance_valid(v):
			_say(v, id, kind)
		if not feeds(id):
			fed.emit(id))


func _say(v: BallView, id: String, kind: String) -> void:
	match kind:
		CoreState.MEAT:
			var hp: int = healed.get(id, 0)
			healed.erase(id)
			v.float_text("+%d HP" % hp if hp > 0 else "FULL HP", HEAL)
		CoreState.CURRY:
			v.float_text("+%d POWER" % RulesEngine.MEAL_POWER, POWER)
		CoreState.DESSERT:
			v.float_text("DRAW 1", DRAW)


func _crumbs(at: Vector3, kind: String, n: int) -> void:
	for i: int in n:
		var c: MeshInstance3D = MealLooks.crumb(kind, i, randf_range(0.06, 0.11))
		c.position = at
		add_child(c)
		var a: float = TAU * randf()
		var far: Vector3 = Vector3(cos(a), 0, sin(a)) * randf_range(0.35, 0.9)
		var t: Tween = c.create_tween()
		t.tween_method(func(k: float) -> void:
			c.position = at + far * k + Vector3.UP * (3.1 * k * (1.0 - k) - at.y * k * 0.9), 0.0, 1.0, randf_range(0.42, 0.62))
		t.tween_property(c, "scale", Vector3.ZERO, 0.12)
		t.tween_callback(c.queue_free)


func _fall(food: Node3D, kind: String) -> void:
	_crumbs(food.position, kind, 7)
	food.queue_free()
