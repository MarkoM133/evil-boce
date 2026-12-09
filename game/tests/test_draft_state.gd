extends GutTest
## The Draft mode (GDD 13): heroes in snake order with none shared, packs of the copy pool,
## only legal picks, skips, and decks filled to the size at the end.

const FIXTURE: String = "res://tests/fixtures/cards.json"

var catalog: CardCatalog
var rng := RandomNumberGenerator.new()


func before_each() -> void:
	catalog = CardCatalog.from_json_text(FileAccess.get_file_as_string(FIXTURE))
	rng.seed = 1


func _run(seed: int) -> DraftState:
	var d: DraftState = DraftState.start(catalog, seed, 0, 20)
	var guard: int = 0
	while d.phase != DraftState.PHASE_DONE and guard < 200:
		guard += 1
		var slot: int = d.waiting_on()
		var id: String = d.timeout_pick(slot, rng)
		assert_eq(d.pick(slot, id), "", "a timeout pick is legal")
	assert_eq(d.phase, DraftState.PHASE_DONE)
	return d


func test_heroes_go_in_snake_order_and_nobody_shares_one() -> void:
	var d: DraftState = DraftState.start(catalog, 3, 1)
	assert_eq(d.waiting_on(), 1, "the first picker")
	var order: PackedInt32Array = PackedInt32Array()
	for _i: int in 6:
		var slot: int = d.waiting_on()
		order.append(slot)
		assert_eq(d.pick(slot, d.options(slot)[0]), "")
	assert_eq(order, PackedInt32Array([1, 0, 0, 1, 1, 0]))
	assert_eq(d.phase, DraftState.PHASE_PACKS)
	assert_eq(PackedStringArray(d.heroes[0]).size(), 3)
	for id: String in d.heroes[0]:
		assert_false(PackedStringArray(d.heroes[1]).has(id), "no hero on both sides")
	assert_eq(d.pick(0, "TA-001"), "not your pick" if d.waiting_on() != 0 else "that card is not in the pack")


func test_only_legal_cards_and_the_rest_goes_to_the_other() -> void:
	var d: DraftState = DraftState.start(catalog, 5)
	while d.phase == DraftState.PHASE_HEROES:
		var slot: int = d.waiting_on()
		d.pick(slot, d.options(slot)[0])
	var slot: int = d.waiting_on()
	var before: int = d.current_pack().size()
	for id: String in d.options(slot):
		var c: CardDef = catalog.get_card(id)
		assert_true(c.is_colorless() or d._hero_colors(slot).has(c.color), "%s is of the picker's colours (or colorless)" % id)
	var id: String = d.options(slot)[0]
	var opened: int = d.pack_index
	assert_eq(d.pick(slot, id), "")
	# (When nobody can take what is left, the pack is over and the next one is open: then there is nothing to count.)
	if d.pack_index == opened:
		assert_eq(d.current_pack().size(), before - 1, "one card left the pack")
	assert_eq(JsonUtil.as_int(JsonUtil.as_dict(d.cards[slot]).get(id, 0)), 1)
	if d.waiting_on() >= 0 and d.current_pack().size() == before - 1:
		assert_ne(d.waiting_on(), slot, "the other picks next (unless it had to skip)")


func test_a_full_draft_gives_legal_decks_of_the_size() -> void:
	var d: DraftState = _run(7)
	for i: int in 2:
		var deck: Dictionary = d.decks()[i]
		var heroes: PackedStringArray = JsonUtil.as_strings(deck["heroes"])
		var cards: Dictionary = JsonUtil.as_dict(deck["cards"])
		assert_eq(heroes.size(), 3)
		var n: int = 0
		for k: Variant in cards:
			n += JsonUtil.as_int(cards[k])
		assert_eq(n, 20, "filled to the deck size")
		for e: String in DeckCode.check(catalog, heroes, cards, 20):
			fail_test("deck %d: %s" % [i, e])


func test_the_same_seed_drafts_the_same_packs_and_the_dict_round_trips() -> void:
	var a: DraftState = DraftState.start(catalog, 11)
	var b: DraftState = DraftState.start(catalog, 11)
	while a.phase == DraftState.PHASE_HEROES:
		var slot: int = a.waiting_on()
		var id: String = a.options(slot)[0]
		a.pick(slot, id)
		b.pick(slot, id)
	assert_eq(a.current_pack(), b.current_pack())
	var back: DraftState = DraftState.from_dict(a.to_dict(), catalog)
	assert_eq(back.current_pack(), a.current_pack())
	assert_eq(back.waiting_on(), a.waiting_on())
	assert_eq(back.to_dict(), a.to_dict())


func test_the_public_dict_shows_the_open_pack_only() -> void:
	var d: DraftState = DraftState.start(catalog, 11)
	while d.phase == DraftState.PHASE_HEROES:
		var slot: int = d.waiting_on()
		d.pick(slot, d.options(slot)[0])
	var pub: Dictionary = d.public_dict()
	var packs: Array = JsonUtil.as_array(pub["packs"])
	assert_eq(packs.size(), d.packs.size())
	for i: int in packs.size():
		if i == d.pack_index:
			assert_eq(JsonUtil.as_strings(packs[i]), d.current_pack(), "the open pack is there")
		else:
			assert_true(JsonUtil.as_array(packs[i]).is_empty(), "pack %d stays face down" % i)
	assert_eq(JsonUtil.as_int(pub["rng_state"]), 0, "no rng state goes out")
	var seen: DraftState = DraftState.from_dict(pub, catalog)
	assert_eq(seen.options(seen.waiting_on()), d.options(d.waiting_on()), "a guest sees the same picks")


func test_packs_take_the_set_pack_size_and_the_set_of_the_pool() -> void:
	assert_eq(DraftState.pool_set(PackedStringArray(["OP1-001", "OP1-020"])), "OP1")
	assert_eq(DraftState.pool_set(PackedStringArray(["OP1-001", "JO1-002"])), "default")
	assert_eq(DraftState.pool_set(PackedStringArray()), "default")
	catalog.set_sets({"sets": [{"code": "OP1", "packSize": 6}], "default": {"packSize": 7}})
	var d: DraftState = DraftState.start(catalog, 5, 0, 20)
	var guard: int = 0
	while d.phase == DraftState.PHASE_HEROES and guard < 20:
		guard += 1
		var slot: int = d.waiting_on()
		d.pick(slot, d.timeout_pick(slot, rng))
	assert_eq(d.phase, DraftState.PHASE_PACKS)
	var want: int = 6 if d.pack_set == "OP1" else 7
	assert_eq(d.pack_size, want, "the pack size of the pool's set")
	assert_true(d.current_pack().size() <= want)
	var back: DraftState = DraftState.from_dict(d.to_dict(), catalog)
	assert_eq([back.pack_set, back.pack_size], [d.pack_set, d.pack_size], "sent to the guests")


## A set's series groups its heroes in the picker: sets of one series share it, a set that names none stands by its
## own name, and a set the list does not know by its code.
func test_a_sets_series_groups_its_cards() -> void:
	var catalog := CardCatalog.new()
	catalog.set_sets({"sets": [
		{"code": "OP1", "name": "One Piece", "packSize": 10},
		{"code": "DQ1", "name": "Disciples of Avan", "packSize": 10, "series": " Dragon Quest "},
		{"code": "JO1", "name": "JoJo", "packSize": 10, "series": ""},
		{"code": "DQ2", "name": "Dragon Knights", "packSize": 10, "series": "Dragon Quest"},
	]})
	assert_eq(catalog.series_of("DQ1-001"), "Dragon Quest")
	assert_eq(catalog.series_of("DQ2-004"), "Dragon Quest")
	assert_eq(catalog.series_of("OP1-001"), "One Piece")
	assert_eq(catalog.series_of("JO1-003"), "JoJo")
	assert_eq(catalog.series_of("NR1-001"), "NR1")
	assert_eq(catalog.series_order(), PackedStringArray(["One Piece", "Dragon Quest", "JoJo"]))
	# The list read again without the series: nothing of it stays.
	catalog.set_sets({"sets": [{"code": "DQ1", "name": "Disciples of Avan", "packSize": 10}]})
	assert_eq(catalog.series_of("DQ1-001"), "Disciples of Avan")
