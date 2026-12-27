extends GutTest
## The small cards beside the hand (CoreHand): closed or spread, with one or four of them and with a short or a full
## hand, they keep off the hand's cards and the energy dial.

const SCREEN := Vector2(1600, 900)


func _hand(n: int, hand_left: float) -> CoreHand:
	var h := CoreHand.new()
	add_child_autofree(h)
	h.set_anchors_preset(Control.PRESET_TOP_LEFT)
	h.size = SCREEN
	h.hand_left = hand_left
	var list: Array[Dictionary] = []
	for i: int in n:
		list.append({"id": "c%d" % i, "kind": ["pwr", "en", "hand", "kb"][i], "title": "T", "note": "N", "ok": true, "dim": false})
	h.show_items(list)
	return h


func test_never_over_the_hand_or_the_dial() -> void:
	for hand_left: float in [335.0, 380.0, 400.0, 520.0]:
		for n: int in range(1, 5):
			var h: CoreHand = _hand(n, hand_left)
			var hand_top: float = SCREEN.y - MatchHud.HAND_HEIGHT + 30.0 + 16.0
			for i: int in n:
				var shut: Dictionary = h._spot(i, n, false)
				var mid: Vector2 = shut["mid"]
				var half: float = CoreHand.CARD.x * 0.5 * JsonUtil.as_float(shut["scale"])
				assert_lte(mid.x + half, hand_left, "%d cards, hand from %d" % [n, int(hand_left)])
				assert_gte(mid.x - half, 160.0, "%d cards clear of the dial" % n)
				if n > 2:
					var open_: Dictionary = h._spot(i, n, true)
					var up: Vector2 = open_["mid"]
					assert_lt(up.y + CoreHand.CARD.y * 0.5 + 6.0, hand_top, "the spread row stays above the hand")


func test_a_click_only_answers_with_its_own_card() -> void:
	var h: CoreHand = _hand(2, 520.0)
	watch_signals(h)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	h._cards["c1"].gui_input.emit(click)
	assert_signal_emitted_with_parameters(h, "used", ["c1"])


func test_the_other_sides_core_takes_longer_to_arrive() -> void:
	assert_eq(CoreHand.arrival(true, "pwr"), CoreHand.FLY_TIME)
	assert_gt(CoreHand.arrival(false, "pwr"), CoreHand.arrival(false, "wave"))
	assert_gt(CoreHand.arrival(false, "wave"), CoreHand.arrival(true, "wave"))


## A table combo (Marko 2026-12-27, pick T1): one card with the pictures of its cards side by side, and its price.
func test_a_table_combo_stands_there_as_a_card_with_a_price() -> void:
	var h: CoreHand = _hand(1, 520.0)
	var list: Array[Dictionary] = h.items.duplicate()
	var pics: Array[Texture2D] = [null, null, null]
	list.append({"id": "combo|X", "kind": "", "card": "X", "tex": null, "parts": pics, "cost": 3, "rim": Palette.GOLD, "title": "Three Of Them",
		"note": "TABLE COMBO", "ok": true, "dim": false})
	h.show_items(list)
	var face: Node = h._cards["combo|X"].get_child(0)
	var strips: Array[CoreHand.Strips] = []
	var prices: Array[CoreHand.Price] = []
	for n: Node in face.get_children():
		if n is CoreHand.Strips:
			strips.append(n)
		elif n is CoreHand.Price:
			prices.append(n)
	assert_eq(strips.size(), 1)
	assert_eq(strips[0].pics.size(), 3)
	assert_eq(prices.size(), 1)
	assert_eq(prices[0].cost, 3)
