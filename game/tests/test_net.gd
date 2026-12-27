extends GutTest
## Host and client in one process over 127.0.0.1: version checks, lobby, a few moves,
## redaction, pause, reconnect. Needs real frames, so it waits with the tree.

const PORT: int = 7799

var catalog: CardCatalog
var host: NetHost
var client: NetClient
var client_state: GameState
var refusals: Array = []
var rejected: String = ""
var welcomed_slot: int = -1


func before_all() -> void:
	catalog = CardCatalog.from_json_text(FileAccess.get_file_as_string("res://tests/fixtures/cards.json"))


func after_each() -> void:
	if client != null:
		client.queue_free()
		client = null
	if host != null:
		host.queue_free()
		host = null
	await wait_frames(2)


func _deck(a: bool) -> Dictionary:
	var cores: Array = ["CR0-001", "CR0-002", "CR0-003", "CR0-004", "CR0-005", "CR0-006"]
	if a:
		return {"name": "A", "heroes": ["TA-001", "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": ["TS-001", "TS-002", "TS-003"], "cores": cores}
	# The guest deck passes the host check (DeckCode.check), as a real one would.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var b: Dictionary = DeckCode.random_deck(catalog, rng, PackedStringArray(["TB-001"]))
	return {"name": "B", "heroes": b["heroes"], "cards": b["cards"], "stages": ["TS-004", "TS-005", "TS-006"], "cores": cores}


func _start_host() -> void:
	host = NetHost.new(RulesEngine.new(catalog), "Host", "1.0", 1)
	host.settings.manual_setup = false
	add_child_autofree(host)
	assert_eq(host.listen(PORT), "")


func _start_client(name: String, game_version: String = "1.0", cards_version: int = 1) -> void:
	client = NetClient.new(name, game_version, cards_version)
	add_child_autofree(client)
	client.state_received.connect(func(s: GameState) -> void: client_state = s)
	client.move_refused.connect(func(m: Dictionary, why: String) -> void: refusals.append(why))
	client.rejected.connect(func(why: String) -> void: rejected = why)
	client.welcomed.connect(func(s: int) -> void: welcomed_slot = s)
	assert_eq(client.connect_to("127.0.0.1", PORT), "")


## The first ENet connection in a process can take a second or two: wait for it, then a bit more.
func _settle(seconds: float = 0.6) -> void:
	var waited: float = 0.0
	while client != null and client.link.peer != null and not client.link.connected and waited < 4.0:
		await wait_seconds(0.1)
		waited += 0.1
	await wait_seconds(seconds)


func test_version_mismatch_is_rejected() -> void:
	_start_host()
	_start_client("Old", "0.9", 1)
	await _settle()
	assert_true(rejected.begins_with("update the game"), "first: " + rejected)
	client.queue_free()
	client = null
	rejected = ""
	_start_client("Stale", "1.0", 2)
	await _settle()
	assert_true(rejected.begins_with("sync the shared folder"), "second: " + rejected)


func test_lobby_match_moves_and_redaction() -> void:
	_start_host()
	# With cores of the players' own: what is face down is hidden (mines: test_core_mines.gd).
	host.settings.core_rules = MatchSettings.CORES_WORN
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	await _settle()
	assert_eq(welcomed_slot, 1)
	assert_eq(host.seats.size(), 2)
	assert_eq(host.can_start(), "Guest has no deck")
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.can_start(), "")
	assert_eq(host.start(5), "")
	await _settle()
	assert_true(client.started)
	assert_not_null(client_state)
	assert_eq(client_state.phase, GameState.PHASE_MULLIGAN)
	# The client sees its own hand but not the host's, and no deck order.
	var mine: PlayerState = client_state.player(1)
	var theirs: PlayerState = client_state.player(0)
	assert_eq(mine.hand.size(), 5)
	assert_false(mine.hand.has(NetProtocol.PLACEHOLDER_CARD))
	assert_eq(theirs.hand.size(), 5)
	assert_true(theirs.hand[0] == NetProtocol.PLACEHOLDER_CARD)
	assert_true(mine.deck[0] == NetProtocol.PLACEHOLDER_CARD)
	assert_eq(mine.deck.size(), host.state().player(1).deck.size())
	for c: CoreState in client_state.cores:
		if c.owner == 1:
			assert_false(c.card_id.begins_with(NetProtocol.PLACEHOLDER_CARD), "its own cores are known to the guest")
		else:
			assert_true(c.card_id.begins_with(NetProtocol.PLACEHOLDER_CARD), "the other side's face-down cores are unknown")
	# A move for the wrong seat is refused; a right one is applied and comes back as state.
	client.send_move(Move.make(Move.MULLIGAN, 0, {"keep": true}))
	client.send_move(Move.make(Move.MULLIGAN, 1, {"keep": true}))
	await _settle()
	assert_eq(refusals, ["that is not your seat"])
	assert_true(host.state().player(1).mulligan_done)
	assert_true(client_state.player(1).mulligan_done)
	assert_eq(host.apply(Move.make(Move.MULLIGAN, 0, {"keep": true})), "")
	await _settle()
	assert_eq(client_state.phase, GameState.PHASE_START)
	# Pause from the client; the host may not be able to move; the client resumes.
	client.send_pause(true)
	await _settle(0.4)
	assert_true(host.paused)
	assert_eq(host.apply(Move.make(Move.SELECT, 0, {"hero": "p0:TA-001"})), "paused")
	client.send_pause(false)
	await _settle(0.4)
	assert_false(host.paused)
	assert_eq(host.apply(Move.make(Move.SELECT, 0, {"hero": "p0:TA-001"})), "")
	await _settle(0.4)
	# The host's Start pick stays hidden from the guest until both have picked (GDD 8).
	assert_eq(str(client_state.active.get(0, "")), "")
	assert_true(host.state().active.has(0))


func test_who_starts_waits_for_both_players() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	await _settle()
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.start(5), "")
	await _settle()
	assert_eq(host.thrown.size(), 0)
	# The host throws: the guest hears it, and the guest's own balls are still closed.
	host.throw_dice(0)
	await _settle(0.3)
	assert_eq(client.thrown, PackedInt32Array([0]))
	assert_eq(host.thrown, PackedInt32Array([0]))
	# The guest throws, twice by mistake: it counts once, on both screens.
	client.send_dice()
	client.send_dice()
	await _settle(0.3)
	assert_eq(host.thrown, PackedInt32Array([0, 1]))
	assert_eq(client.thrown, PackedInt32Array([0, 1]))


func test_reconnect_keeps_the_seat_and_pauses_meanwhile() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	await _settle()
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.start(9), "")
	await _settle()
	client.link.close()
	client.queue_free()
	client = null
	await _settle()
	assert_true(host.paused, "a drop pauses the match")
	assert_false(JsonUtil.as_bool(host.seat(1).get("connected", true)))
	client_state = null
	_start_client("Guest")
	await _settle()
	assert_eq(welcomed_slot, 1, "same name, same seat")
	assert_true(client.started)
	assert_not_null(client_state)
	assert_true(JsonUtil.as_bool(host.seat(1).get("connected", false)))
	# Everyone is back: the pause the drop made goes by itself (online playtest 2026-11-07).
	await _settle(0.4)
	assert_false(host.paused, "the match goes on once everyone is back")
	assert_false(client.paused)


## A bug report (F8) pauses for everyone; no menu entry can end it (Marko 2026-12-17), so it has to end by itself
## when its player drops, and the host closing its own box must not let the match run on without a player.
func test_a_bug_report_pause_never_stays_when_someone_drops() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	await _settle()
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.start(9), "")
	await _settle()
	# The guest writes a report and drops with the box open.
	client.send_pause(true, "bug")
	await _settle(0.4)
	assert_eq(host.paused_why, "bug")
	client.link.close()
	client.queue_free()
	client = null
	await _settle()
	assert_true(host.paused)
	assert_eq(host.paused_why, "wait", "now it waits for the player, not for the report")
	_start_client("Guest")
	await _settle(0.8)
	assert_false(host.paused, "back: the match goes on")
	# The host writes one while the guest drops: closing the box waits for the guest.
	host.set_paused(true, host.host_slot, "bug")
	client.link.close()
	client.queue_free()
	client = null
	await _settle()
	assert_eq(host.paused_why, "bug")
	host.set_paused(false, host.host_slot)
	assert_true(host.paused, "not without the guest")
	_start_client("Guest")
	await _settle(0.8)
	assert_false(host.paused)
	assert_false(client.paused)


## A host that left its online match carries it on from the record: it waits paused, the guest joins
## under its old name, gets its old seat and the state, and the match goes on (online playtest 2026-11-07).
func test_the_host_carries_on_a_saved_match() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	await _settle()
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.start(11), "")
	await _settle()
	var saved: MatchRecord = MatchRecord.from_dict(host.recorder.record.to_dict())
	var phase: String = host.state().phase
	client.link.close()
	client.queue_free()
	client = null
	host.link.close()
	host.queue_free()
	host = null
	await wait_frames(4)
	host = NetHost.new(RulesEngine.new(catalog), "Somebody", "1.0", 1)
	add_child_autofree(host)
	assert_eq(host.listen(PORT), "")
	assert_eq(host.resume_match(saved), "you hosted this match as someone else; use that name")
	host.queue_free()
	host = null
	await wait_frames(4)
	host = NetHost.new(RulesEngine.new(catalog), "Host", "1.0", 1)
	add_child_autofree(host)
	assert_eq(host.listen(PORT), "")
	var other_cards: MatchRecord = MatchRecord.from_dict(saved.to_dict())
	other_cards.cards_version = 99
	assert_string_contains(host.resume_match(other_cards), "cards v99")
	assert_false(host.started)
	assert_eq(host.resume_match(saved), "")
	assert_true(host.started)
	assert_true(host.paused, "it waits for the guest")
	assert_eq(host.state().phase, phase)
	client_state = null
	welcomed_slot = -1
	_start_client("Guest")
	await _settle()
	assert_eq(welcomed_slot, 1, "the old seat")
	assert_true(client.started)
	assert_not_null(client_state)
	assert_eq(client_state.phase, phase)
	await _settle(0.4)
	assert_false(host.paused, "everyone is back, the match goes on")


func test_big_packets_are_gzipped_and_come_back_the_same() -> void:
	var list: Array = []
	for i: int in 2000:
		list.append({"id": "p0:OP1-%03d" % (i % 999), "n": i})
	var big: Dictionary = {"t": "x", "list": list}
	var bytes: PackedByteArray = NetProtocol.encode(big)
	assert_eq(bytes[0], NetProtocol.COMPRESSED)
	assert_lt(bytes.size(), JSON.stringify(big).length() / 4)
	assert_eq(JSON.stringify(NetProtocol.decode(bytes)), JSON.stringify(JsonUtil.as_dict(JSON.parse_string(JSON.stringify(big)))))
	var small: PackedByteArray = NetProtocol.encode({"t": "ping"})
	assert_eq(small.get_string_from_utf8(), "{\"t\":\"ping\"}")


func test_a_guest_cannot_take_the_hosts_name() -> void:
	_start_host()
	_start_client("Host")
	await _settle()
	assert_true(rejected.begins_with("the host is called Host too"), rejected)


func test_settings_unready_the_guest_and_the_end_brings_the_record_and_the_lobby() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	var over: Array = []
	var back: Array = []
	client.match_over.connect(func(_s: Dictionary, r: MatchRecord) -> void: over.append(r))
	client.back_in_lobby.connect(func() -> void: back.append(true))
	await _settle()
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.can_start(), "")
	var s: MatchSettings = MatchSettings.standard()
	s.map_size = 17
	s.manual_setup = false
	host.set_settings(s)
	await _settle(0.4)
	assert_eq(host.can_start(), "Guest is not ready", "new settings: ready again")
	assert_eq(JsonUtil.as_int(client.settings.get("map_size", 0)), 17)
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.start(3), "")
	await _settle()
	client.send_move(Move.make(Move.SURRENDER, 1))
	await _settle()
	assert_true(host.state().is_over())
	assert_eq(over.size(), 1)
	var rec: MatchRecord = over[0]
	assert_not_null(rec, "the guest gets the whole record")
	assert_eq(rec.frame_count(), host.recorder.record.frame_count())
	# Nothing is hidden in it any more: the host's hand is real.
	assert_false(rec.state_at(0).player(0).hand.has(NetProtocol.PLACEHOLDER_CARD))
	host.back_to_lobby()
	await _settle(0.4)
	assert_eq(back.size(), 1)
	assert_false(client.started)
	assert_false(host.started)
	assert_eq(host.can_start(), "Guest is not ready")
	assert_eq(client.slot, 1)


func test_a_bot_seat_can_be_freed_for_a_player() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	assert_eq(host.add_bot("easy", _deck(false)), "")
	assert_eq(host.add_bot("easy", _deck(false)), "the table is full")
	_start_client("Guest")
	await _settle()
	assert_true(rejected.begins_with("the table is full"), rejected)
	client.queue_free()
	client = null
	rejected = ""
	host.remove_bots()
	assert_false(host.has_bot())
	_start_client("Guest")
	await _settle()
	assert_eq(rejected, "")
	assert_eq(welcomed_slot, 1)


## "Continue from here" online (GDD 2): the replay the host shows everyone becomes a match from the frame it is on,
## played by the people at the table; the replay itself is left as it was.
func test_a_replay_watched_together_is_played_on_from_its_frame() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	_start_client("Guest")
	await _settle()
	client.send_deck(_deck(false))
	client.send_ready(true)
	await _settle(0.4)
	assert_eq(host.start(11), "")
	await _settle()
	assert_eq(host.apply(Move.make(Move.MULLIGAN, 0, {"keep": true})), "")
	client.send_move(Move.make(Move.MULLIGAN, 1, {"keep": true}))
	await _settle(0.4)
	# The match as a replay: other names in it, as if it had been played by other people.
	var replay: MatchRecord = MatchRecord.from_dict(host.recorder.record.to_dict())
	replay.players[0]["name"] = "Then A"
	replay.players[1]["name"] = "Then B"
	var frames: int = replay.frame_count()
	host.back_to_lobby()
	await _settle(0.4)
	assert_false(host.started)
	host.stream_start(replay)
	host.stream_state(replay.state_at(0))
	await _settle(0.4)
	assert_true(client.replay_stream)
	assert_false(client.stream_jump)
	# The guests' tables keep the host's clock (0: paused) and know a jump from the next move.
	var speeds: Array[float] = []
	client.stream_speed_changed.connect(func(s: float) -> void: speeds.append(s))
	host.stream_speed(0.0)
	host.stream_speed(4.0)
	host.stream_state(replay.state_at(0), true)
	await _settle(0.4)
	assert_eq(speeds, [0.0, 4.0] as Array[float])
	assert_true(client.stream_jump)
	assert_eq(host.continue_from(replay, frames + 3), "no such moment in the replay")
	# Played on other cards than everyone has now: not online (Marko 2026-11-13, A).
	replay.cards_version = 99
	assert_string_contains(host.continue_from(replay, 0), "cards v99")
	assert_true(host.streaming, "the replay goes on as it was")
	replay.cards_version = 1
	client_state = null
	assert_eq(host.continue_from(replay, 0), "")
	await _settle(0.4)
	assert_true(host.started)
	assert_false(host.streaming)
	assert_true(client.started)
	assert_false(client.replay_stream, "a match now, not a replay")
	assert_not_null(client_state)
	assert_eq(client_state.phase, host.state().phase)
	assert_eq(host.state().player(0).name, "Host", "the people at the table, not the replay's")
	assert_eq(host.state().player(1).name, "Guest")
	assert_eq(str(host.recorder.record.players[1]["name"]), "Guest")
	assert_true(client_state.player(0).hand[0] == NetProtocol.PLACEHOLDER_CARD, "hands are hidden again")
	assert_false(client_state.player(1).hand.has(NetProtocol.PLACEHOLDER_CARD))
	assert_eq(replay.frame_count(), frames, "the replay is untouched")
	assert_eq(str(replay.players[1]["name"]), "Then B")
	# The guest plays its seat.
	client.send_move(Move.make(Move.MULLIGAN, 1, {"keep": true}))
	await _settle(0.4)
	assert_true(host.state().player(1).mulligan_done)


func test_continuing_a_replay_needs_someone_in_every_seat() -> void:
	_start_host()
	host.set_my_deck(_deck(true))
	assert_eq(host.add_bot("easy", _deck(false)), "")
	assert_eq(host.start(7), "")
	var with_bot: MatchRecord = MatchRecord.from_dict(host.recorder.record.to_dict())
	var two_people: MatchRecord = MatchRecord.from_dict(with_bot.to_dict())
	two_people.players[1]["bot"] = false
	two_people.players[1]["name"] = "Someone"
	host.back_to_lobby()
	host.remove_bots()
	assert_eq(host.seats.size(), 1)
	host.stream_start(two_people)
	assert_eq(host.continue_from(two_people, 0), "Someone's seat needs a player: someone joins, or add a bot in the lobby")
	assert_true(host.streaming, "refused: the replay goes on")
	# A seat that was a bot's stays a bot.
	assert_eq(host.continue_from(with_bot, 0), "")
	assert_eq(host.seats.size(), 2)
	assert_true(JsonUtil.as_bool(host.seats[1]["bot"]))
	assert_true(host.started)
