extends GutTest
## Who starts (InitiativeDice): a player at another computer throws there, and the dice wait for it.

const NAMES: Array[String] = ["Ana", "Ivo"]


func _dice(local: PackedInt32Array, remote: PackedInt32Array) -> InitiativeDice:
	var d := InitiativeDice.new()
	add_child_autofree(d)
	var colors: Array[Color] = [Color.BLUE, Color.RED]
	d.setup(7, 0, PackedStringArray(NAMES), colors, local, remote)
	return d


func test_the_other_player_throws_its_own_dice() -> void:
	var d: InitiativeDice = _dice(PackedInt32Array([0]), PackedInt32Array([1]))
	watch_signals(d)
	d._throw_next()
	assert_signal_emitted_with_parameters(d, "threw", [0])
	await wait_seconds(InitiativeDice.ROLL_TIME + InitiativeDice.OTHER_DELAY + 0.4)
	assert_eq(d._rolling[0], 0.0, "thrown here and settled")
	assert_eq(d._rolling[1], -1.0, "the other player has not thrown: its balls stay closed")
	assert_eq(d._result.text, "Waiting for Ivo to throw…")
	assert_signal_not_emitted(d, "finished")
	d.throw_remote(1)
	assert_signal_emit_count(d, "threw", 1, "a throw made elsewhere is not sent back")
	await wait_seconds(InitiativeDice.ROLL_TIME + 0.4)
	assert_eq(d._result.text, "ANA STARTS")


func test_the_other_player_may_throw_first() -> void:
	var d: InitiativeDice = _dice(PackedInt32Array([0]), PackedInt32Array([1]))
	d.throw_remote(1)
	await wait_seconds(InitiativeDice.ROLL_TIME + 0.4)
	assert_eq(d._rolling[0], -1.0, "mine wait for my click")
	assert_true(d._ask.visible)
	assert_eq(d._result.text, "")


func test_a_bot_still_throws_right_after() -> void:
	var d: InitiativeDice = _dice(PackedInt32Array([0]), PackedInt32Array())
	d._throw_next()
	await wait_seconds(InitiativeDice.OTHER_DELAY + 0.2)
	assert_ne(d._rolling[1], -1.0)


func test_a_slot_is_found_under_either_kind_of_key() -> void:
	var typed: Dictionary[int, bool] = {0: true, 1: false}
	assert_false(JsonUtil.as_bool(JsonUtil.by_slot(typed, 1, true)))
	assert_eq(JsonUtil.as_float(JsonUtil.by_slot({"0": 4.0}, 0)), 4.0)
	assert_eq(str(JsonUtil.by_slot({}, 0, "none")), "none")
