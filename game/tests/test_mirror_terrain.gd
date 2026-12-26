extends GutTest
## Mirror terrain (GDD 6, Marko 2026-12-26): the stage is a sheet of glass. The first hero to stop on it stands on the
## glass: a ball that rolls into it goes straight back the way it came and the glass breaks. Energy waits in the glass;
## it goes into the stage when the glass gives way by itself, in the End phase of the next turn, and is lost when the
## glass breaks before that.

const FIXTURE: String = "res://tests/fixtures/cards.json"
const A: String = "p0:TA-001"
const A2: String = "p0:TA-002"
const B: String = "p1:TB-001"

## A flat endless table with these balls on it.
class GlassWorld:
	extends BallWorld
	var bodies: Array[BallBody] = []

	func glass_ahead(ball: BallBody, from: Vector3, to: Vector3) -> BallBody:
		return BallWorld.glass_among(bodies, ball, from, to)


var tuning: PhysicsTuning
var engine: RulesEngine
var state: GameState
var stage: StageState


func before_all() -> void:
	tuning = PhysicsTuning.load_default()


func before_each() -> void:
	_start("energy")


func _start(claims: String) -> void:
	engine = RulesEngine.new(CardCatalog.from_json_text(FileAccess.get_file_as_string(FIXTURE)))
	var settings := MatchSettings.new()
	settings.manual_setup = false
	settings.knockback = "physics"
	settings.stage_claim = MatchSettings.CLAIM_RING if claims == "energy" else MatchSettings.CLAIM_STAY
	settings.stage_goal = 14
	var cards: Dictionary = {"TX-010": 40}
	state = engine.start_match(settings, [
		{"heroes": ["TA-001", "TA-002"], "cards": cards, "stages": ["TS-001"], "cores": []},
		{"heroes": ["TB-001", "TB-002"], "cards": cards, "stages": ["TS-006"], "cores": []},
	], 1)
	state.turn = 3
	stage = state.stage("stage:p0:1")
	stage.center = Vector2i(4, 8)
	stage.placed = true
	stage.revealed = false
	stage.terrain_override = "Mirror"
	state.stage("stage:p1:1").placed = false


func _stop(id: String, hex: Vector2i) -> void:
	var h: HeroState = state.hero(id)
	var was: StageState = engine.begin_move(state, h)
	h.zone = HeroState.ZONE_MAP
	h.hex = hex
	engine.arrive(state, h)
	engine.end_move(state, h, was, state.team_of(h.owner))


func _last(type: String) -> Dictionary:
	for i: int in range(state.log.size() - 1, -1, -1):
		if str(state.log[i].get("type", "")) == type:
			return state.log[i]
	return {}


func _bank(energy: int, turn: int) -> void:
	state.turn = turn
	state.player(0).energy = energy
	engine._bank_energy(state)


func test_the_name_parses_and_the_map_keeps_the_centre() -> void:
	assert_eq(Terrain.parse("Mirror"), Terrain.Type.MIRROR)
	assert_eq(CardDef.parse_terrain("In a Battle on this Stage, abilities do not work.\nTerrain: Mirror"), Terrain.Type.MIRROR)
	var map := HexMap.new(23, tuning.hex_size)
	var tm := TerrainMap.new()
	tm.set_patch(map.center_cell(), Terrain.Type.MIRROR, map)
	var back: TerrainMap = TerrainMap.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(tm.to_dict()))))
	for a: Vector2i in Hex.spiral(map.center_cell(), 1):
		assert_eq(back.at(a), Terrain.Type.MIRROR)
		assert_eq(back.center_of(a), map.center_cell())


func test_the_first_hero_to_stop_there_stands_on_the_glass() -> void:
	_stop(A, stage.center)
	assert_eq(engine.glass_heroes(state), PackedStringArray([A]))
	assert_eq(stage.glass_until, 4, "through the next turn")
	_stop(A2, stage.center + Hex.DIRECTIONS[0])
	assert_eq(engine.glass_heroes(state), PackedStringArray([A]), "whoever comes after stands beside it")


func test_energy_waits_in_the_glass_and_goes_into_the_stage_when_it_gives_way() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	assert_eq(stage.glass_energy_of(0), 5)
	assert_eq(stage.progress_of(0), 0, "not in the stage yet")
	assert_eq(state.player(0).energy, 0)
	assert_eq(state.player(0).energy_invested, 0)
	_bank(4, 4)
	assert_true(stage.glass_broken)
	assert_eq(str(_last("glass_gone")["energy"]), str({"0": 9}), "what waited and this turn's")
	assert_eq(stage.progress_of(0), 9)
	assert_eq(state.player(0).energy_invested, 9)
	assert_eq(engine.glass_heroes(state), PackedStringArray())


func test_a_ball_that_rolls_into_it_breaks_the_glass_and_the_energy_is_lost() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	state.phase = GameState.PHASE_ROLL
	state.awaiting_roll = true
	state.hero(B).zone = HeroState.ZONE_MAP
	state.hero(B).hex = stage.center + Hex.DIRECTIONS[0] * 4
	var r := RollResult.new()
	r.ball_id = B
	r.thrown = true
	r.end_area = BallWorld.Area.MAP
	r.end_hex = stage.center + Hex.DIRECTIONS[0] * 6
	var o := RollOutcome.new()
	o.thrower = B
	o.add(r)
	o.glass_hits.append({"hero": A, "ball": B})
	o = RollOutcome.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(o.to_dict()))))
	assert_eq(engine.apply_roll(state, o), "")
	var e: Dictionary = _last("glass_broken")
	assert_eq(str(e["why"]), "hit")
	assert_eq(str(e["by"]), B)
	assert_eq(str(e["hero"]), A)
	assert_eq(str(e["energy"]), str({"0": 5}))
	assert_eq(state.hero(A).hex, stage.center, "it stays where it is")
	assert_eq(stage.progress_of(0), 0)
	assert_eq(stage.glass_energy.size(), 0)
	_bank(3, 3)
	assert_eq(stage.progress_of(0), 3, "from now on energy goes into the stage")


func test_it_breaks_when_its_hero_leaves_and_not_when_it_moves_on_the_stage() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	_stop(A, stage.center + Hex.DIRECTIONS[2])
	assert_false(stage.glass_broken)
	_stop(A, stage.center + Hex.DIRECTIONS[2] * 3)
	assert_true(stage.glass_broken)
	assert_eq(str(_last("glass_broken")["why"]), "left")
	_stop(A2, stage.center)
	assert_eq(engine.glass_heroes(state), PackedStringArray(), "a broken glass is nobody's")


func test_a_ko_breaks_it() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	state.hero(A).hp = 0
	engine.fall(state, state.hero(A), B)
	assert_true(stage.glass_broken)
	assert_eq(JsonUtil.as_int(_last("glass_broken")["by_team"]), 1)


func test_the_glass_breaks_at_once_under_a_hero_that_ignores_terrain() -> void:
	state.hero(A).statuses["ignore_terrain"] = -1
	if not engine.ignores_terrain(state, state.hero(A)):
		pending("no status that ignores terrain")
		return
	_stop(A, stage.center)
	assert_eq(engine.glass_heroes(state), PackedStringArray())
	assert_eq(str(_last("glass_broken")["why"]), "ignored")
	assert_false(engine.terrain(state).has(Terrain.Type.MIRROR), "plain ground")
	_bank(5, 3)
	assert_eq(stage.progress_of(0), 5, "its energy goes straight into the stage")
	_stop(A2, stage.center + Hex.DIRECTIONS[0])
	assert_eq(engine.glass_heroes(state), PackedStringArray(), "nobody gets it any more")


func test_a_hero_that_ignores_terrain_leaves_a_glass_somebody_stands_on() -> void:
	state.hero(A2).statuses["ignore_terrain"] = -1
	_stop(A, stage.center)
	_stop(A2, stage.center + Hex.DIRECTIONS[0])
	assert_eq(engine.glass_heroes(state), PackedStringArray([A]))


func test_a_locked_stage_keeps_the_glass() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	stage.locked_until = 4
	_bank(4, 4)
	assert_false(stage.glass_broken)
	_bank(0, 5)
	assert_eq(stage.progress_of(0), 5)


func test_an_opponent_beside_it_keeps_new_energy_out_but_not_what_waited() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	_stop(B, stage.center + Hex.DIRECTIONS[0])
	_bank(4, 4)
	assert_eq(stage.progress_of(0), 5)


func test_with_stay_claims_nobody_claims_while_the_glass_is_whole() -> void:
	_start("stay")
	_stop(A, stage.center)
	_stop(A2, stage.center + Hex.DIRECTIONS[0])
	engine._end_phase(state)
	assert_false(stage.is_claimed())
	engine._end_phase(state)
	assert_true(stage.glass_broken)
	assert_true(stage.is_claimed(), "two heroes on it")


func test_the_glass_survives_a_save() -> void:
	_stop(A, stage.center)
	_bank(5, 3)
	var back: StageState = StageState.from_dict(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(stage.to_dict()))))
	assert_eq(back.glass_hero, A)
	assert_eq(back.glass_until, 4)
	assert_false(back.glass_broken)
	assert_eq(back.glass_energy_of(0), 5)


# --- the balls ------------------------------------------------------------------------------------------

func _table() -> GlassWorld:
	var world := GlassWorld.new(tuning)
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
	return world


func _ball(world: GlassWorld, id: String, at: Vector3, wt: int = 2) -> BallBody:
	var b := BallBody.new()
	add_child_autofree(b)
	b.setup(id, wt, world)
	b.place(at)
	world.bodies.append(b)
	return b


func _run(runner: RollRunner, throws: Array[Dictionary]) -> RollOutcome:
	var seen: Array[RollOutcome] = []
	runner.finished.connect(func(o: RollOutcome) -> void: seen.append(o), CONNECT_ONE_SHOT)
	runner.start_many(throws)
	for _i: int in 900:
		if not seen.is_empty():
			break
		await wait_physics_frames(1)
	return seen[0] if not seen.is_empty() else null


func test_a_ball_thrown_at_the_one_on_glass_comes_straight_back_once() -> void:
	var world: GlassWorld = _table()
	var held: BallBody = _ball(world, "held", Vector3.ZERO, 1)
	var hits: BallBody = _ball(world, "hits", Vector3(5, 0, 0.3), 4)
	held.glass = true
	var runner := RollRunner.new()
	add_child_autofree(runner)
	runner.watch(held)
	await wait_physics_frames(5)
	var o: RollOutcome = await _run(runner, [{"ball": hits, "dir": Vector3.LEFT, "power": 0.6}])
	assert_not_null(o, "the roll ended")
	if o == null:
		return
	assert_eq(o.glass_hits, [{"hero": "held", "ball": "hits"}] as Array[Dictionary])
	assert_eq(Array(o.moved_ids()), ["hits"], "the one on glass did not stir")
	assert_almost_eq(held.global_position.x, 0.0, 0.001)
	assert_gt(hits.global_position.x, 5.0, "past where it was thrown from")
	assert_almost_eq(hits.global_position.z, 0.3, 0.01, "along the same line")
	assert_eq(o.results[0].mirrors, 1)
	assert_eq(Array(o.results[0].collisions), ["held"])
	assert_false(held.glass, "the glass is gone")
	# The next one hits it like any ball.
	hits.place(Vector3(5, 0, 0))
	await wait_physics_frames(5)
	o = await _run(runner, [{"ball": hits, "dir": Vector3.LEFT, "power": 0.6}])
	assert_true(o.moved_ids().has("held"))


func test_a_ball_that_ignores_terrain_knocks_the_one_on_glass_away() -> void:
	var world: GlassWorld = _table()
	var held: BallBody = _ball(world, "held", Vector3.ZERO)
	var hits: BallBody = _ball(world, "hits", Vector3(4, 0, 0))
	held.glass = true
	hits.ignores_terrain = true
	var runner := RollRunner.new()
	add_child_autofree(runner)
	runner.watch(held)
	await wait_physics_frames(5)
	var o: RollOutcome = await _run(runner, [{"ball": hits, "dir": Vector3.LEFT, "power": 0.6}])
	assert_true(o.moved_ids().has("held"))
	assert_eq(o.glass_hits.size(), 0)


func test_two_balls_at_once_only_the_first_comes_back() -> void:
	var world: GlassWorld = _table()
	var held: BallBody = _ball(world, "held", Vector3.ZERO)
	var one: BallBody = _ball(world, "one", Vector3(3, 0, 0))
	var two: BallBody = _ball(world, "two", Vector3(-6, 0, 0))
	held.glass = true
	var runner := RollRunner.new()
	add_child_autofree(runner)
	runner.watch(held)
	await wait_physics_frames(5)
	var o: RollOutcome = await _run(runner, [{"ball": one, "dir": Vector3.LEFT, "power": 0.6}, {"ball": two, "dir": Vector3.RIGHT, "power": 0.8}])
	assert_eq(o.glass_hits, [{"hero": "held", "ball": "one"}] as Array[Dictionary])
	assert_true(o.moved_ids().has("held"), "the second one hits it")
