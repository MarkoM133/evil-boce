extends GutTest
## The six mines one plants from (MineHand) and what mines going off say (MineFx).


func _dealt(why: Dictionary[String, String]) -> MineHand:
	var h := MineHand.new()
	add_child_autofree(h)
	h.set_anchors_preset(Control.PRESET_TOP_LEFT)
	h.size = Vector2(1600, 900)
	h.deal(why)
	return h


func _click(h: MineHand, kind: String) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	h._cards[kind].gui_input.emit(e)


func test_every_mine_has_its_card_and_words() -> void:
	var h: MineHand = _dealt({})
	for kind: String in MatchSettings.MINE_KINDS:
		assert_true(h._cards.has(kind), kind)
		for words: Dictionary in [CoreLooks.MINE_NAMES, CoreLooks.MINE_SAYS, CoreLooks.LIFT, MineHand.DOES, MineFx.SAYS, MineFx.DUE] as Array[Dictionary]:
			assert_true(words.has(kind), kind)


func test_a_mine_that_may_not_be_planted_does_not_answer_a_click() -> void:
	var why: Dictionary[String, String] = {"spikes": "ON THE TABLE", "glue": "", "spring": "", "gulp": "", "bomb": "", "blast": ""}
	var h: MineHand = _dealt(why)
	watch_signals(h)
	_click(h, "spikes")
	assert_signal_not_emitted(h, "picked")
	_click(h, "glue")
	assert_signal_emitted_with_parameters(h, "picked", ["glue"])


func test_the_cards_lie_side_by_side_on_the_screen() -> void:
	var h: MineHand = _dealt({})
	for i: int in MatchSettings.MINE_KINDS.size():
		var at: Vector2 = h.rest(i)
		assert_lte(at.y + MineHand.CARD.y, h.size.y)
		if i > 0:
			assert_gt(at.x, h.rest(i - 1).x + MineHand.CARD.x)
	# Clear of the prompt in the corner.
	assert_lt(h.rest(5).x + MineHand.CARD.x, 1290.0)


func test_two_mines_say_their_damage_once_and_one_push() -> void:
	assert_eq(MineFx.lines(["bomb", "spikes"] as Array[String]), PackedStringArray([MineFx.SAYS["bomb"]]))
	assert_eq(MineFx.lines(["glue", "spring"] as Array[String]), PackedStringArray([MineFx.SAYS["spring"]]))
	assert_eq(MineFx.lines(["gulp", "blast"] as Array[String]), PackedStringArray([MineFx.SAYS["blast"], MineFx.SAYS["gulp"]]))
