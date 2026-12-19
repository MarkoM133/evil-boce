extends GutTest
## Mirror terrain (GDD 6, Marko 2026-11-30): one of a Mirror stage's six sides, drawn when the stage is revealed,
## sends a ball that tries to cross it straight back the way it came, from outside and from inside. The other five
## sides are open.

## A flat endless table with a terrain map on it.
class MirrorWorld:
	extends BallWorld
	var terrain: TerrainMap

	func mirror_between(from: Vector3, to: Vector3, _reach: float = 0.0) -> bool:
		return TerrainPhysics.mirror_blocks(terrain, hex_at(from), hex_at(to))


var tuning: PhysicsTuning
var map: HexMap

const SIDE: int = 0


func before_all() -> void:
	tuning = PhysicsTuning.load_default()
	map = HexMap.new(23, tuning.hex_size)


## A Mirror stage on the centre of the map with its mirror on side SIDE.
func _mirror() -> TerrainMap:
	var tm := TerrainMap.new()
	tm.set_patch(map.center_cell(), Terrain.Type.MIRROR, map, SIDE)
	return tm


func test_the_name_parses_and_the_map_keeps_centre_and_side() -> void:
	assert_eq(Terrain.parse("Mirror"), Terrain.Type.MIRROR)
	assert_eq(Terrain.name_of(Terrain.Type.MIRROR), "Mirror")
	assert_eq(CardDef.parse_terrain("In a Battle on this Stage, abilities do not work.\nTerrain: Mirror"), Terrain.Type.MIRROR)
	var tm := TerrainMap.new()
	tm.set_patch(map.center_cell(), Terrain.Type.MIRROR, map, 4)
	var back: TerrainMap = TerrainMap.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(tm.to_dict()))))
	for a: Vector2i in Hex.spiral(map.center_cell(), 1):
		assert_eq(back.at(a), Terrain.Type.MIRROR)
		assert_eq(back.center_of(a), map.center_cell())
		assert_eq(back.dir_of(a), 4)
	assert_eq(TerrainPhysics.mirror_petals(back), {map.center_cell(): map.center_cell() + Hex.DIRECTIONS[4]})


func test_only_the_edges_between_the_mirror_petal_and_the_outside_block() -> void:
	var tm: TerrainMap = _mirror()
	var c: Vector2i = map.center_cell()
	var petal: Vector2i = c + Hex.DIRECTIONS[SIDE]
	var blocked: int = 0
	for d: int in 6:
		var n: Vector2i = petal + Hex.DIRECTIONS[d]
		var outside: bool = Hex.distance(n, c) > 1
		assert_eq(TerrainPhysics.mirror_blocks(tm, petal, n), outside)
		assert_eq(TerrainPhysics.mirror_blocks(tm, n, petal), outside, "from outside and from inside alike")
		blocked += 1 if outside else 0
	assert_eq(blocked, 3, "three outer edges: one side of six")
	# Every other petal is open to the outside, and so is the way across the stage.
	for d: int in range(1, 6):
		var other: Vector2i = c + Hex.DIRECTIONS[d]
		for e: int in 6:
			assert_false(TerrainPhysics.mirror_blocks(tm, other, other + Hex.DIRECTIONS[e]))
	assert_false(TerrainPhysics.mirror_blocks(tm, c, petal))
	assert_false(TerrainPhysics.mirror_blocks(TerrainMap.new(), petal, petal + Hex.DIRECTIONS[SIDE]))


func test_the_throw_preview_comes_back_from_the_mirror_side_and_passes_the_others() -> void:
	var tm: TerrainMap = _mirror()
	var c: Vector2 = map.to_world(map.center_cell())
	var out: Vector2 = Hex.to_world(Hex.DIRECTIONS[SIDE], 1.0).normalized()
	# Thrown at the stage from 5 hexes out on the mirror's side.
	var from: Vector2 = c + out * 5.0 * tuning.hex_spacing()
	var path: PackedVector2Array = TerrainPhysics.roll_path(tm, map, tuning, 2, from, -out, 0.6)
	var entered: bool = false
	for p: Vector2 in path:
		if tm.at(map.from_world(p)) == Terrain.Type.MIRROR:
			entered = true
	assert_false(entered, "it never gets onto the stage through the mirror")
	var last: Vector2 = path[path.size() - 1]
	assert_gt((last - c).dot(out), 5.0 * tuning.hex_spacing(), "it came straight back past where it was thrown from")
	assert_almost_eq((last - c).cross(out), 0.0, 0.01, "along the same line")
	# The same throw on plain ground crosses the stage.
	var plain: PackedVector2Array = TerrainPhysics.roll_path(TerrainMap.new(), map, tuning, 2, from, -out, 0.6)
	assert_lt((plain[plain.size() - 1] - c).dot(out), 0.0)
	# From the opposite side the stage is open: the ball rolls on and off through nothing but the mirror, from inside.
	var back: PackedVector2Array = TerrainPhysics.roll_path(tm, map, tuning, 2, c - out * 5.0 * tuning.hex_spacing(), out, 0.6)
	var on_stage: bool = false
	for p: Vector2 in back:
		if tm.at(map.from_world(p)) == Terrain.Type.MIRROR:
			on_stage = true
	assert_true(on_stage, "it gets onto the stage")
	assert_lt((back[back.size() - 1] - c).dot(out), 2.0 * tuning.hex_spacing(), "and the mirror keeps it from leaving through that side")
	# A hero that ignores terrain rolls through.
	var free: PackedVector2Array = TerrainPhysics.roll_path(tm, map, tuning, 2, from, -out, 0.6, 1.0 / 60.0, true)
	assert_lt((free[free.size() - 1] - c).dot(out), 0.0)


func test_a_real_ball_thrown_at_the_mirror_side_comes_back() -> void:
	var world := MirrorWorld.new(tuning)
	world.terrain = TerrainMap.new()
	world.terrain.set_patch(Vector2i.ZERO, Terrain.Type.MIRROR, map, SIDE)
	var ground := StaticBody3D.new()
	ground.collision_layer = BallBody.LAYER_GROUND
	var gmat := PhysicsMaterial.new()
	gmat.friction = 0.0
	gmat.bounce = 1.0
	gmat.absorbent = true
	ground.physics_material_override = gmat
	var gshape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 1, 800)
	gshape.shape = box
	gshape.position = Vector3(0, -0.5, 0)
	ground.add_child(gshape)
	add_child_autofree(ground)
	var ball := BallBody.new()
	add_child_autofree(ball)
	ball.setup("test", 2, world)
	var out2: Vector2 = Hex.to_world(Hex.DIRECTIONS[SIDE], 1.0).normalized()
	var out := Vector3(out2.x, 0.0, out2.y)
	var start: Vector3 = out * 5.0 * tuning.hex_spacing()
	ball.place(start)
	await wait_physics_frames(5)
	var seen: Array[RollResult] = []
	ball.roll_finished.connect(func(_b: BallBody, r: RollResult) -> void: seen.append(r))
	ball.launch(-out, 0.6)
	for _i: int in 900:
		if not seen.is_empty():
			break
		await wait_physics_frames(1)
	assert_eq(seen.size(), 1, "the roll ended")
	if seen.is_empty():
		return
	assert_eq(seen[0].mirrors, 1, "the mirror sent it back once")
	assert_gt(ball.global_position.dot(out), start.dot(out), "it stopped behind where it was thrown from")
	for p: Vector3 in seen[0].path:
		assert_ne(world.terrain.at(world.hex_at(p)), Terrain.Type.MIRROR, "and was never on the stage")


func test_in_a_match_the_side_is_drawn_at_the_reveal_and_stops_a_grid_knockback() -> void:
	var catalog := CardCatalog.from_json_text(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))
	var engine := RulesEngine.new(catalog)
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.knockback = "grid"
	var cards: Dictionary = {"TX-010": 40}
	var s: GameState = engine.start_match(settings, [
		{"heroes": ["TA-001"], "cards": cards, "stages": ["TS-001", "TS-002", "TS-003"], "cores": []},
		{"heroes": ["TB-001"], "cards": cards, "stages": ["TS-004", "TS-005", "TS-006"], "cores": []},
	], 2)
	var st: StageState = s.stages[0]
	var was: Terrain.Type = catalog.get_card(st.card_id).terrain
	catalog.get_card(st.card_id).terrain = Terrain.Type.MIRROR
	var h: HeroState = s.hero("p0:TA-001")
	h.zone = HeroState.ZONE_MAP
	h.hex = st.center
	engine.reveal_stage(s, st, h)
	assert_between(st.wind_dir, 0, 5, "one of the six sides, drawn now and kept with the stage")
	var tm: TerrainMap = engine.terrain(s)
	assert_eq(tm.at(st.center), Terrain.Type.MIRROR)
	var petal: Vector2i = st.center + Hex.DIRECTIONS[st.wind_dir]
	assert_eq(TerrainPhysics.mirror_petals(tm), {st.center: petal})
	# Knocked from the centre towards the mirror side: onto the petal, and no further.
	engine.knockback(s, h, st.wind_dir, 3)
	assert_eq(h.hex, petal, "the mirror side keeps it on the stage")
	# Knocked the other way it leaves the stage.
	h.hex = st.center
	engine.knockback(s, h, (st.wind_dir + 3) % 6, 3)
	assert_eq(Hex.distance(h.hex, st.center), 3)
	catalog.get_card(st.card_id).terrain = was


## Playtest 2026-12-02: a throw along the mirror side went round its end, from the petal through the neighbouring
## petal and out, and never crossed between the petal and the outside. The mirror reaches past its ends by the
## ball's radius (half a hex edge at most), so that ball comes back; a ball well clear of the end goes out.
func test_a_ball_that_skims_the_end_of_the_mirror_comes_back() -> void:
	var tm: TerrainMap = _mirror()
	var edges: Array[PackedVector2Array] = TerrainPhysics.mirror_edges(tm, map)
	assert_eq(edges.size(), 3, "the side is three hex edges")
	var stubs: Array[PackedVector2Array] = TerrainPhysics.mirror_stubs(tm, map, 0.4)
	assert_eq(stubs.size(), 2, "one past each end")
	var c: Vector2i = map.center_cell()
	var petal: Vector2i = c + Hex.DIRECTIONS[SIDE]
	var stub: PackedVector2Array = stubs[0]
	var end: Vector2 = stub[0]
	var along: Vector2 = (stub[1] - end).normalized()
	# The neighbouring petal and the hex outside that meet the petal at this end.
	var mid: Vector2i = map.from_world(end + along * 0.3)
	assert_eq(Hex.distance(mid, c), 1, "the piece past the end lies in the neighbouring petal")
	assert_ne(mid, petal)
	# From the end, the neighbouring petal fills 60 degrees either way of the piece; past one of its edges lies the
	# petal, past the other the outside.
	var turn: float = deg_to_rad(80.0)
	if Hex.distance(map.from_world(end + along.rotated(turn) * 0.25), c) <= 1:
		turn = -turn
	var m: Vector2 = end + along.rotated(-turn * 0.4) * 0.12
	var q: Vector2 = end + along.rotated(turn) * 0.25
	assert_eq(map.from_world(m), mid, "first in the neighbouring petal")
	assert_gt(Hex.distance(map.from_world(q), c), 1, "then outside")
	assert_false(TerrainPhysics.mirror_blocks(tm, mid, map.from_world(q)), "hex by hex the way is open")
	assert_true(TerrainPhysics.mirror_crossed(tm, map, m, q, tuning.radius(2)), "but the ball meets the mirror's end")
	assert_false(TerrainPhysics.mirror_crossed(tm, map, m, q, 0.0), "a point would slip by")
	# Out of the neighbouring petal through the middle of its outer edge: open, as every other side.
	var far: Vector2 = map.to_world(mid)
	assert_false(TerrainPhysics.mirror_crossed(tm, map, far, map.to_world(map.from_world(q)), tuning.radius(3)))
	# The throw preview: thrown from inside the petal past the end of the side, it comes back.
	var from: Vector2 = end + along.rotated(-turn) * 0.3
	assert_eq(map.from_world(from), petal)
	var path: PackedVector2Array = TerrainPhysics.roll_path(tm, map, tuning, 2, from, q - from, 0.5)
	var outside: Vector2i = map.from_world(q)
	for pt: Vector2 in path:
		assert_ne(map.from_world(pt), outside, "never out round the mirror's end")
