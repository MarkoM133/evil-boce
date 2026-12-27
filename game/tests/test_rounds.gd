extends GutTest
## Rounds of a gun (Marko 2026-12-27): tokens fired any number at once lie as one pile with a cylinder over it (R1),
## and the fired ones circle their hero until the battle is over (S2).

var drum: RoundDrum
var fx: RoundsFx
var balls: Dictionary[String, BallBody] = {}


func before_each() -> void:
	drum = RoundDrum.new()
	drum.pile = Vector2(400, 700)
	add_child_autofree(drum)
	balls.clear()
	for id: String in ["me", "foe"]:
		var b := BallBody.new()
		b.ball_id = id
		b.tuning = PhysicsTuning.load_default()
		b.freeze = true
		add_child_autofree(b)
		balls[id] = b
	balls["foe"].global_position = Vector3(5, 0, 0)
	fx = RoundsFx.new()
	fx.ball = func(id: String) -> BallBody: return balls.get(id)
	add_child_autofree(fx)


func test_a_click_takes_a_round_out_and_puts_it_back() -> void:
	drum.load_rounds(6)
	await wait_seconds(0.6)
	assert_eq(drum.count(), 6)
	assert_true(drum.press(drum.chamber(2)))
	assert_eq(drum.count(), 5)
	assert_false(drum.rounds[2])
	assert_true(drum.press(drum.chamber(2)))
	assert_eq(drum.count(), 6)
	assert_false(drum.press(Vector2(10, 10)), "a click elsewhere is not its business")


func test_fire_says_how_many_are_in() -> void:
	watch_signals(drum)
	drum.load_rounds(3)
	await wait_seconds(0.6)
	drum.toggle(0)
	assert_true(drum.press(drum._fire_rect().get_center()))
	assert_signal_emitted_with_parameters(drum, "fired", [2])
	drum.toggle(1)
	assert_eq(drum.count(), 2, "nothing changes while it fires")
	await wait_for_signal(drum.closed, 2.0)
	assert_signal_emit_count(drum, "fired", 1)


func test_an_empty_cylinder_does_not_fire() -> void:
	watch_signals(drum)
	drum.load_rounds(2)
	drum.toggle(0)
	drum.toggle(1)
	drum.fire()
	assert_signal_not_emitted(drum, "fired")


func test_many_rounds_have_a_chamber_each_and_none_overlap() -> void:
	drum.load_rounds(10)
	await wait_seconds(0.6)
	for i: int in 10:
		assert_eq(drum.chamber_at(drum.chamber(i)), i)


func test_the_winners_rounds_strike_and_the_others_fall() -> void:
	watch_signals(fx)
	for _i: int in 3:
		fx.add("me", "T")
	fx.add("foe", "T")
	await wait_seconds(0.5)
	assert_eq(fx.count("me"), 3)
	assert_gt(fx.finish(PackedStringArray(["me"]), PackedStringArray(["foe"])), 0.0)
	assert_true(fx.is_empty())
	await wait_seconds(0.5)
	assert_signal_emit_count(fx, "hit", 3)


func test_a_lost_battle_and_an_undone_round_only_fall() -> void:
	watch_signals(fx)
	for _i: int in 3:
		fx.add("me", "T")
	await wait_seconds(0.4)
	fx.drop("me", "T", 1)
	assert_eq(fx.count("me"), 2)
	assert_eq(fx.finish(PackedStringArray(["foe"]), PackedStringArray(["me"])), 0.0)
	await wait_seconds(0.4)
	assert_signal_not_emitted(fx, "hit")
