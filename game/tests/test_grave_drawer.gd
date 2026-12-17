extends GutTest
## The graveyard's drawer: its cards by tag, and the words of the gold mark.

var catalog: CardCatalog


func before_all() -> void:
	catalog = CardCatalog.from_doc(JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))))


func test_the_counted_tag_comes_first_and_every_card_stands_once() -> void:
	# TA-012 carries {Haki} and {Gear Second}, TA-049 only {Haki}.
	var cards: Array[String] = ["TX-010", "TA-049", "TA-012", "TX-010", "TX-010"]
	var got: Array[Dictionary] = GraveDrawer.groups(cards, PackedStringArray(["Gear Second"]), catalog)
	assert_eq(str(got[0]["tag"]), "Gear Second")
	assert_eq(str(got[0]["cards"]), str(["TA-012"]))
	var all: Array[String] = []
	for g: Dictionary in got:
		var ids: Array[String] = g["cards"]
		all.append_array(ids)
	all.sort()
	cards.sort()
	assert_eq(all, cards)


func test_without_a_counted_tag_the_biggest_group_comes_first() -> void:
	var cards: Array[String] = ["TX-010", "TA-012", "TA-049", "TA-012"]
	var got: Array[Dictionary] = GraveDrawer.groups(cards, PackedStringArray(), catalog)
	assert_eq(str(got[0]["tag"]), "Haki")
	assert_eq(str(got[0]["cards"]), str(["TA-012", "TA-049", "TA-012"]), "in the order they lay")
	assert_eq(GraveDrawer.groups([] as Array[String], PackedStringArray(["Haki"]), catalog).size(), 0)


func test_the_words_of_the_gold_mark() -> void:
	var hud := MatchHud.new()
	hud.local_slots = PackedInt32Array([0])
	var w: Dictionary = {"tag": "Dark Army", "n": 9, "need": 4, "times": 2, "other": "", "other_n": 0,
		"verb": "WEAKEN_CARD", "stat": "", "amount": 2000}
	assert_eq(hud.grave_mark_words(w, 0), PackedStringArray(["DARK ARMY 9", "THEIR CARDS −2000 PWR"]))
	assert_eq(hud.grave_mark_words(w, 1), PackedStringArray(["DARK ARMY 9", "YOUR CARDS −2000 PWR"]))
	w.merge({"n": 3, "times": 0, "amount": 0}, true)
	assert_eq(hud.grave_mark_words(w, 0), PackedStringArray(["DARK ARMY 3", "3 / 4"]))
	w["n"] = 0
	assert_eq(hud.grave_mark_words(w, 0), PackedStringArray(), "no such card yet: no mark")
	w.merge({"n": 5, "times": 1, "other": "Avan Style", "other_n": 2, "verb": "BUFF", "stat": "DMG", "amount": 2}, true)
	assert_eq(hud.grave_mark_words(w, 0), PackedStringArray(["DARK ARMY 5  >  AVAN STYLE 2", "+2 DMG"]))
	w["times"] = 0
	assert_eq(hud.grave_mark_words(w, 0), PackedStringArray(), "the other line of the comparison speaks then")
	hud.free()
