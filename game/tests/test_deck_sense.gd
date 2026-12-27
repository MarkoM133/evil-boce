extends GutTest
## Decks the game builds hold cards that do something with their heroes (DeckSense). All cards here are made up.

const SEEDS: int = 12


func _card(id: String, type: String, first_tag: String, more: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"id": id, "name": id, "type": type, "color": "None", "cost": 2, "traits": [first_tag], "text": "", "bonus": {}, "fx": ""}
	d.merge(more, true)
	return d


func _hero(id: String, color: String, tags: Array) -> Dictionary:
	return {"id": id, "name": id, "type": "Hero", "color": color, "hp": 10, "dmg": 1, "pwr": 1000, "rng": 1, "kb": 1, "traits": tags, "text": ""}


## Three heroes with plenty of plain cards of their own, and `extra`.
func _catalog(extra: Array) -> CardCatalog:
	var list: Array = [_hero("Ana", "Red", ["Sailor"]), _hero("Bo", "Blue", ["Sailor"]), _hero("Cy", "Green", ["Monk"])]
	for h: String in ["Ana", "Bo", "Cy"]:
		for i: int in 5:
			list.append(_card("%s-%d" % [h, i], "Action", h, {"bonus": {"pwr": 2000}, "fx": "BATTLE:"}))
	list.append_array(extra)
	return CardCatalog.from_doc({"version": 1, "cards": list}, false)


## The card's copies in each of the decks drawn from that catalog.
func _copies(catalog: CardCatalog, id: String) -> Array[int]:
	var out: Array[int] = []
	for s: int in SEEDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var d: Dictionary = DeckCode.random_deck(catalog, rng)
		assert_eq(DeckCode.check(catalog, JsonUtil.as_strings(d["heroes"]), JsonUtil.as_dict(d["cards"])), PackedStringArray(), "a full, legal deck")
		out.append(JsonUtil.as_int(JsonUtil.as_dict(d["cards"]).get(id, 0)))
	return out


func _sum(list: Array[int]) -> int:
	var n: int = 0
	for x: int in list:
		n += x
	return n


func test_a_discount_for_cards_nobody_has_stays_out() -> void:
	var c: CardCatalog = _catalog([_card("Smith", "Assist", "General", {"cost": 8, "fx": "PASSIVE: COST ME -2 {Moon Metal}"})])
	assert_eq(_sum(_copies(c, "Smith")), 0)


func test_the_same_discount_comes_in_with_cards_for_it() -> void:
	var extra: Array = [_card("Smith", "Assist", "General", {"fx": "PASSIVE: COST ME -1 {Moon Metal}"})]
	for i: int in 5:
		extra.append(_card("Moon-%d" % i, "Action", "Sailor", {"traits": ["Sailor", "Moon Metal"], "bonus": {"pwr": 3000}, "fx": "BATTLE:"}))
	assert_gt(_sum(_copies(_catalog(extra), "Smith")), 0)


func test_a_card_that_hands_out_a_tag_does_not_open_that_tags_cards() -> void:
	# "Knight" is a tag of a hero the player does not have.
	var c: CardCatalog = _catalog([_hero("Dee", "Yellow", ["Knight"]),
		_card("Banner", "Assist", "General", {"cost": 8, "fx": "PASSIVE: GAIN_TAG ALL_FRIENDLY {Knight}"}),
		_card("Joust", "Action", "Knight", {"cost": 1, "bonus": {"pwr": 9000}, "fx": "BATTLE:"})])
	for s: int in SEEDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var d: Dictionary = DeckCode.random_deck(c, rng, PackedStringArray(["Ana", "Bo", "Cy"]))
		var cards: Dictionary = d["cards"]
		assert_false(cards.has("Banner") or cards.has("Joust"), str(cards))


func test_a_card_that_needs_a_graveyard_it_cannot_have_stays_out() -> void:
	var c: CardCatalog = _catalog([_card("Rite", "Action", "Monk", {"bonus": {"pwr": 9000}, "fx": "BATTLE: REQUIRE GRAVE {Ghost} 5"})])
	assert_eq(_sum(_copies(c, "Rite")), 0)


func test_what_an_evolution_opens_comes_only_with_it() -> void:
	var c: CardCatalog = _catalog([
		_card("Cy, Awake", "Evolution", "Awake", {"hero": "Cy", "color": "Green", "evo": 1, "hp": 10, "pwr": 3000}),
		_card("Third Eye", "Action", "Awake", {"color": "Green", "bonus": {"pwr": 6000}, "fx": "BATTLE:"})])
	var eyes: int = 0
	for s: int in SEEDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var cards: Dictionary = DeckCode.random_deck(c, rng)["cards"]
		if cards.has("Third Eye"):
			eyes += 1
			assert_true(cards.has("Cy, Awake"))
	assert_gt(eyes, 0)


func test_dear_cards_come_in_ones_and_twos() -> void:
	var c: CardCatalog = _catalog([_card("Comet", "Action", "Ana", {"cost": 8, "bonus": {"pwr": 12000}, "fx": "BATTLE:"})])
	for n: int in _copies(c, "Comet"):
		assert_true(n <= 2, "%d copies" % n)


func test_filling_a_saved_deck_keeps_its_cards() -> void:
	var c: CardCatalog = _catalog([_card("Smith", "Assist", "General", {"cost": 8, "fx": "PASSIVE: COST ME -2 {Moon Metal}"})])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var d: Dictionary = DeckCode.fill_deck(c, {"heroes": ["Ana", "Bo", "Cy"], "cards": {"Smith": 2}}, 40, rng)
	assert_eq(JsonUtil.as_int(JsonUtil.as_dict(d["cards"]).get("Smith", 0)), 2)
	assert_eq(DeckCode.check(c, PackedStringArray(["Ana", "Bo", "Cy"]), JsonUtil.as_dict(d["cards"])), PackedStringArray())
