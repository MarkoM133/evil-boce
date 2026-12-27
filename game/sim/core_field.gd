class_name CoreField
extends RefCounted
## The spent cores (GDD 10a) while balls roll. It knows where each core lies at every moment, sees a ball touch one, asks
## the rules what that does (RulesEngine.core_touch) and does it to the balls: a ball with no room for the core pushes
## it ahead of itself, glue stops the ball, a spring sends it straight back at the speed it came with, a blast throws
## every ball within reach. What happened goes into the RollOutcome; the damage is the rules' business.
##
## Whoever only shows a roll (a replay, an online guest) uses the same with balls that are puppets: `touch` moves and
## takes the cores, and there is nobody to throw.

## A ball took the core; `info` is what RulesEngine.core_touch said.
signal taken(core: String, ball: String, info: Dictionary)
## A cook's ball touched its own meal and the hero of ball `to` gets it (meals, GDD 10): the meal is off the table.
signal served(core: String, ball: String, to: String)
## A cook's ball touched its own meal with no friend near enough: it stays where it lies (once a roll for each meal).
signal left(core: String, ball: String)
## The core slid ahead of a ball and lies at `to` now.
signal pushed(core: String, to: Vector3)
## A ball pushed the core over the edge of the map.
signal over_the_edge(core: String)

var world: BallWorld
## func(core: String, ball: String, taken: int) -> Dictionary: RulesEngine.core_touch.
var rule: Callable
## func(ball: String) -> bool: whether a blast moves this ball (RulesEngine.blast_moves).
var blast_moves: Callable
## Whether a core can lie at this point (no wall there); without it, anywhere on the map.
var open_ground: Callable

var _at: Dictionary[String, Vector3] = {}
var _reach: Dictionary[String, float] = {}
var _moved: Dictionary[String, bool] = {}
var _gone_over: Dictionary[String, bool] = {}
## Cores each ball has taken in this roll and still has.
var _with: Dictionary[String, int] = {}
var _takes: Array[Dictionary] = []
## The balls of the step being worked (who is near a cook as it touches its meal), and the meals already left.
var _balls: Array[BallBody] = []
var _left: Dictionary[String, bool] = {}
## Who got each meal the cook touched, when the roll is only shown and its outcome says so: core -> ball.
var told: Dictionary[String, String] = {}


func _init(world_: BallWorld, rule_: Callable, blast_moves_: Callable = Callable(), open_ground_: Callable = Callable()) -> void:
	world = world_
	rule = rule_
	blast_moves = blast_moves_
	open_ground = open_ground_


## A core lies at `pos`; a ball touches it when its edge is within `reach` of the middle.
func put(core: String, pos: Vector3, reach: float) -> void:
	_at[core] = Vector3(pos.x, 0.0, pos.z)
	_reach[core] = reach


func has(core: String) -> bool:
	return _at.has(core)


func position_of(core: String) -> Vector3:
	return _at.get(core, Vector3.ZERO)


## One physics step: every rolling ball against every core.
func step(balls: Array[BallBody]) -> void:
	_balls = balls
	for b: BallBody in balls:
		# A ghost ball picks up nothing on its way.
		if b.motion == BallBody.Motion.MOVING and not b.ghosting():
			for t: Dictionary in touch(b.ball_id, b.global_position, b.radius()):
				_work(b, t, balls)


## The balls of the table, for whoever only shows a roll (`step` is given them).
func watch(balls: Array[BallBody]) -> void:
	_balls = balls


## The ball is at `pos` now. Takes and pushes what it touches there and returns what it took:
## [{"core", "at": where it lay, "info"}].
func touch(ball: String, pos: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world.area_at(pos) != BallWorld.Area.MAP:
		return out
	for core: String in _at.keys():
		var at: Vector3 = _at[core]
		var apart := Vector2(at.x - pos.x, at.z - pos.z)
		var least: float = radius + _reach[core]
		if apart.length() >= least:
			continue
		var info: Dictionary = rule.call(core, ball, _with.get(ball, 0))
		match str(info.get("what", "over")):
			"take":
				if not JsonUtil.as_bool(info.get("gone", false)):
					_with[ball] = _with.get(ball, 0) + 1
				_at.erase(core)
				_takes.append({"core": core, "ball": ball, "near": []})
				out.append({"core": core, "at": at, "info": info})
				taken.emit(core, ball, info)
			"serve":
				var to: String = told[core] if told.has(core) else _guest(pos, info)
				if to.is_empty():
					if not _left.has(core):
						_left[core] = true
						left.emit(core, ball)
					continue
				_at.erase(core)
				_takes.append({"core": core, "ball": ball, "near": [], "to": to})
				served.emit(core, ball, to)
			"push":
				_push(core, pos, apart, least)
	return out


## The friendly ball nearest to the cook at `pos`, within its reach in hexes ("" when there is none). With no balls
## to look at (a puppet roll) the rules decide when the outcome is applied.
func _guest(pos: Vector3, info: Dictionary) -> String:
	var friends: Array = JsonUtil.as_array(info.get("friends", []))
	var reach: int = JsonUtil.as_int(info.get("reach", 0))
	var from: Vector2i = world.hex_at(pos)
	var best: String = ""
	var best_far: float = INF
	for b: BallBody in _balls:
		if not friends.has(b.ball_id) or not b.visible or not b.in_play() or b.motion == BallBody.Motion.OUT \
				or world.area_at(b.global_position) != BallWorld.Area.MAP:
			continue
		if Hex.distance(from, world.hex_at(b.global_position)) > reach:
			continue
		var far: float = Vector2(b.global_position.x - pos.x, b.global_position.z - pos.z).length()
		if far < best_far:
			best_far = far
			best = b.ball_id
	return best


func _push(core: String, from: Vector3, apart: Vector2, least: float) -> void:
	var way: Vector2 = apart.normalized() if apart.length() > 0.001 else Vector2.RIGHT
	var to := Vector3(from.x + way.x * least, 0.0, from.z + way.y * least)
	if world.area_at(to) != BallWorld.Area.MAP:
		_at.erase(core)
		_gone_over[core] = true
		over_the_edge.emit(core)
		return
	# Against a wall it stays where it is and the ball rolls over it.
	if open_ground.is_valid() and not JsonUtil.as_bool(open_ground.call(to)):
		return
	_at[core] = to
	_moved[core] = true
	pushed.emit(core, to)


func _work(b: BallBody, t: Dictionary, balls: Array[BallBody]) -> void:
	var at: Vector3 = t["at"]
	var info: Dictionary = t["info"]
	var near: Array[BallBody] = _near(at, b, balls)
	if not JsonUtil.as_array(info.get("kinds", [])).is_empty():
		_takes[_takes.size() - 1]["near"] = near.map(func(o: BallBody) -> String: return o.ball_id)
	match str(info.get("ball", "")):
		"stop":
			b.halt()
		"bounce":
			b.turn_back()
		"blast":
			for o: BallBody in near:
				if blast_moves.is_valid() and not JsonUtil.as_bool(blast_moves.call(o.ball_id)):
					continue
				var way := Vector3(o.global_position.x - at.x, 0.0, o.global_position.z - at.z)
				o.throw_away(way if way.length() > 0.001 else -o.linear_velocity, float(MatchSettings.MINE_PUSH))


## The balls on the map whose nearest edge lies within a large mine's reach of `at`, and the one that touched it.
func _near(at: Vector3, toucher: BallBody, balls: Array[BallBody]) -> Array[BallBody]:
	var out: Array[BallBody] = []
	var most: float = MatchSettings.MINE_REACH * world.tuning.hex_spacing()
	for b: BallBody in balls:
		if b != toucher and (not b.visible or not b.in_play() or b.motion == BallBody.Motion.OUT or world.area_at(b.global_position) != BallWorld.Area.MAP):
			continue
		if b == toucher or Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length() - b.radius() <= most:
			out.append(b)
	return out


## Writes the roll's cores into its outcome.
func report(o: RollOutcome) -> void:
	for t: Dictionary in _takes:
		var r: RollResult = o.result_for(str(t["ball"]))
		if r != null:
			r.cores_picked.append(str(t["core"]))
			o.core_touches.append(t)
	for core: String in _moved:
		if _at.has(core):
			o.cores_moved[core] = Hex.to_json(world.hex_at(_at[core]))
	for core: String in _gone_over:
		o.cores_moved[core] = []
