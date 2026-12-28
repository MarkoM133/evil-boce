extends GutTest
## Settings that change how input reads (rebound keys) and the remembered match rules. Works on
## an in-memory config.


func before_each() -> void:
	GameSettings.use_memory()


func after_all() -> void:
	# The next reader loads the real file again.
	GameSettings.in_memory = false
	GameSettings._cfg = null


func test_recent_hosts_newest_first_one_per_address() -> void:
	GameSettings.remember_host("A", "100.1.1.1", 10)
	GameSettings.remember_host("B", "100.2.2.2", 20)
	GameSettings.remember_host("A again", " 100.1.1.1 ", 30)
	var list: Array = GameSettings.recent_hosts()
	assert_eq(list.size(), 2)
	assert_eq(str(JsonUtil.as_dict(list[0])["name"]), "A again")
	assert_eq(str(JsonUtil.as_dict(list[0])["address"]), "100.1.1.1")
	assert_eq(str(JsonUtil.as_dict(list[1])["name"]), "B")
	for i: int in 10:
		GameSettings.remember_host("X", "100.9.9.%d" % i, 40 + i)
	assert_eq(GameSettings.recent_hosts().size(), GameSettings.RECENT_HOSTS)


func test_the_name_fits_the_match_column() -> void:
	GameSettings.set_player_name("  Sixteen letters and more ")
	assert_eq(GameSettings.player_name(), "Sixteen letters")
	GameSettings._config().set_value("online", "name", "Saved before the limit was")
	assert_eq(GameSettings.player_name(), "Saved before the", "an older, longer name is cut")


func test_ago_text() -> void:
	assert_eq(GameSettings.ago_text(5), "just now")
	assert_eq(GameSettings.ago_text(600), "10 min ago")
	assert_eq(GameSettings.ago_text(7200), "2 h ago")
	assert_eq(GameSettings.ago_text(90000), "yesterday")
	assert_eq(GameSettings.ago_text(172800), "2 days ago")
	assert_eq(GameSettings.ago_text(1209600), "2 weeks ago")


func test_default_keys_read_as_themselves() -> void:
	assert_eq(GameSettings.logical_key(KEY_ESCAPE), KEY_ESCAPE)
	assert_eq(GameSettings.logical_key(KEY_SPACE), KEY_SPACE)
	assert_eq(GameSettings.logical_key(KEY_O), KEY_O)


func test_a_rebound_key_reads_as_the_default_and_frees_the_old_one() -> void:
	GameSettings.set_key("pass", KEY_ENTER)
	assert_eq(GameSettings.logical_key(KEY_ENTER), KEY_SPACE)
	assert_eq(GameSettings.logical_key(KEY_SPACE), KEY_NONE, "Space no longer passes")
	assert_eq(GameSettings.logical_key(KEY_ESCAPE), KEY_ESCAPE)
	GameSettings.reset_keys()
	assert_eq(GameSettings.logical_key(KEY_SPACE), KEY_SPACE)


func test_display_defaults() -> void:
	assert_false(GameSettings.fullscreen())
	assert_eq(GameSettings.resolution(), Vector2i(1600, 900))
	assert_eq(GameSettings.quality(), "medium")
	GameSettings.set_value("display", "quality", "extreme")
	assert_eq(GameSettings.quality(), "medium", "unknown values fall back")
	assert_almost_eq(GameSettings.volume("Music"), 0.8, 0.001)


func test_effects_start_on_and_switch_off() -> void:
	for e: String in GameSettings.EFFECTS:
		assert_true(GameSettings.effect(e), e + " is on by default")
	GameSettings.set_value("effects", "bochet", false)
	assert_false(GameSettings.effect("bochet"))
	assert_true(GameSettings.effect("slow_mo"), "one switch at a time")


func test_match_rules_start_as_standard() -> void:
	assert_eq(GameSettings.match_rules("local").to_dict(), MatchSettings.standard().to_dict())


func test_match_rules_keep_only_the_changes() -> void:
	var s: MatchSettings = MatchSettings.standard()
	s.start_hand = 6
	s.map_size = 15
	GameSettings.set_match_rules("local", s)
	var stored: Dictionary = JsonUtil.as_dict(GameSettings._config().get_value("match_rules", "local"))
	assert_eq(stored, {"start_hand": 6, "map_size": 15})
	var back: MatchSettings = GameSettings.match_rules("local")
	assert_eq(back.start_hand, 6)
	assert_eq(back.map_size, 15)
	assert_eq(back.range_delta, MatchSettings.standard().range_delta)
	assert_eq(GameSettings.match_rules("online").start_hand, MatchSettings.standard().start_hand)


func test_ultra_counts_as_high() -> void:
	GameSettings.set_value("display", "quality", "ultra")
	assert_eq(GameSettings.quality(), "ultra")
	assert_true(GameSettings.quality_at_least("high"), "Ultra turns on what High does")
	GameSettings.set_value("display", "quality", "medium")
	assert_false(GameSettings.quality_at_least("high"))
