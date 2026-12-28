extends RefCounted
## Looks for things a ball can run into that are not there: asks the physics itself what is solid on every hex of a
## match scene and compares it with the state and with what is drawn. Used by tools/soak.gd (--solid=1).

## A redraw frees the old bodies at the end of the frame and an animation may hold a picture back for a moment: only
## what stays wrong for this many looks (EVERY frames apart) counts.
const PATIENCE: int = 5
const EVERY: int = 6

var problems: Array[String] = []
var walls_seen: int = 0
var walls_gone: int = 0
var checks: int = 0
var glass_seen: int = 0
var _frame: int = 0
var _since: Dictionary[String, int] = {}
var _told: Dictionary[String, bool] = {}
var _had: Dictionary[Vector2i, bool] = {}


func look(node: Node, state: GameState) -> void:
	_frame += 1
	if _frame % EVERY != 0:
		return
	var wrong: Dictionary[String, bool] = {}
	var arena: Arena = node.get("arena")
	var bodies: Dictionary[String, BallBody] = node.get("_bodies")
	var views: Dictionary[String, BallView] = node.get("_views")
	var comps: Dictionary[String, BallBody] = node.get("_comp_bodies")
	var extra: BallBody = node.get("_extra")
	var bochet: Bochet = node.get("_bochet")
	if arena == null or arena.map == null:
		return
	checks += 1
	var want: Dictionary[Vector2i, bool] = {}
	for w: WallState in state.walls:
		for a: Vector2i in w.hexes:
			want[a] = true
			if not _had.has(a):
				walls_seen += 1
	for a: Vector2i in _had:
		if not want.has(a):
			walls_gone += 1
	_had = want
	var probe := CylinderShape3D.new()
	probe.radius = 0.1
	probe.height = 0.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.collision_mask = BallBody.LAYER_WALLS | BallBody.LAYER_BALLS | BallBody.LAYER_GHOST
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for a: Vector2i in arena.map.cells():
		q.transform = Transform3D(Basis.IDENTITY, arena.hex_center(a) + Vector3(0, 0.6, 0))
		var wall_here: bool = false
		for hit: Dictionary in space.intersect_shape(q, 8):
			var what: Object = hit["collider"]
			if what is BallBody:
				var b: BallBody = what
				var h: HeroState = state.hero(b.ball_id)
				if h != null:
					if h.is_ko():
						wrong["%s is knocked out and still solid on %s" % [h.id, a]] = true
					elif h.is_hidden():
						wrong["%s is inside a companion and still solid on %s" % [h.id, a]] = true
					elif bodies.get(h.id) != b:
						wrong["a second ball of %s on %s" % [h.id, a]] = true
					elif not b.is_visible_in_tree() or not views[h.id].is_visible_in_tree():
						wrong["%s is solid and not drawn on %s" % [h.id, a]] = true
				elif b != extra and comps.get(b.ball_id) != b:
					wrong["a ball that is gone (%s) is solid on %s" % [b.ball_id, a]] = true
				elif b != extra and not b.is_visible_in_tree():
					wrong["the companion %s is solid and not drawn on %s" % [b.ball_id, a]] = true
			elif what is StaticBody3D and (what as StaticBody3D).is_in_group("walls"):
				wall_here = true
				if not want.has(a):
					wrong["a wall that is gone is solid on %s" % a] = true
			else:
				wrong["something unknown (%s) is solid on %s" % [what, a]] = true
		if want.has(a) and not wall_here:
			wrong["the wall on %s is not solid" % a] = true
	# Terrain pushes and slows a ball: what the physics has must be what the rules have.
	var engine: RulesEngine = node.get("engine")
	var ground: ArenaWorld = node.get("world")
	var rules: TerrainMap = engine.terrain(state)
	for a: Vector2i in arena.map.cells():
		if ground.terrain.at(a) != rules.at(a):
			wrong["terrain %d on %s where the rules have %d" % [ground.terrain.at(a), a, rules.at(a)]] = true
	# Glass turns a ball back without a body: a ball that stands on it must stand on glass that is drawn.
	var panes: Dictionary[String, GlassFloor] = node.get("_glass")
	for id: String in bodies:
		if not bodies[id].glass:
			continue
		var under: StageState = state.stage_at(state.hero(id).hex)
		if under == null or not panes.has(under.id) or not panes[under.id].is_visible_in_tree():
			wrong["%s turns balls back with no glass to see" % id] = true
		else:
			glass_seen += 1
	# The balls on the start strips too.
	for id: String in bodies:
		var own: BallBody = bodies[id]
		# (Not one Evil Bochet has: it falls beside the table, or lies on its start spot while he brings the picture.)
		var carried: bool = bochet != null and bochet.holds(id) and not state.hero(id).is_on_map()
		if own.in_play() and own.motion != BallBody.Motion.OUT and not carried and not (own.is_visible_in_tree() and views[id].is_visible_in_tree()):
			wrong["%s is solid and not drawn" % id] = true
		if own.in_play() and state.hero(id).is_ko():
			wrong["%s is knocked out and still solid" % id] = true
	for text: String in _since.keys():
		if not wrong.has(text):
			_since.erase(text)
	for text: String in wrong:
		_since[text] = _since.get(text, 0) + 1
		if _since[text] >= PATIENCE and not _told.has(text):
			_told[text] = true
			problems.append("turn %d %s: %s" % [state.turn, state.phase, text])
