extends SceneTree
## Dev smoke test for what the Team Bucciarati mechanics do over the net: a host with the real match scene and a
## guest over 127.0.0.1 in one process (the guest is the bare NetClient: two match scenes would share one physics
## space). `--case=kick` (the default): the guest sees the host's aim and aims last, then holds its rolling ball,
## the host's table slows down, and the ball is let go turned. `--case=zipper`: the guest's ball goes through a
## pair of Zippers; the roll the guest gets and the record carry the jump.
## Run (real time, so no --fixed-fps: the link needs it): godot_console --headless --path game -s res://tools/net_jo1.gd -- --case=kick

const PORT: int = 7799

var db: CardDb
var host: NetHost
var client: NetClient
var scene: Node
var fails: int = 0
var refused: Array[String] = []
var balls_seen: int = 0
var rolls: Array[RollOutcome] = []


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print(("ok   " if ok else "FAIL ") + what)


## Real seconds, whatever the time scale is (the kick slows the table down).
func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _initialize() -> void:
	call_deferred("_go")


func _go() -> void:
	var which: String = "kick"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):
			which = arg.substr(7)
	db = CardDb.load_from(GameSettings.data_path())
	_check(db.is_ok(), "cards loaded: " + db.error)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	host = NetHost.new(RulesEngine.new(db.catalog), "Host", "0.1.0", db.version)
	host.settings.manual_setup = false
	root.add_child(host)
	_check(host.listen(PORT) == "", "host listens")
	host.set_my_deck(MatchLaunch.engine_deck(db.catalog, DeckCode.random_deck(db.catalog, rng), "Host", rng))
	client = NetClient.new("Guest", "0.1.0", db.version)
	root.add_child(client)
	client.move_refused.connect(func(_m: Dictionary, why: String) -> void: refused.append(why))
	client.balls_received.connect(func(_p: Dictionary) -> void: balls_seen += 1)
	client.roll_received.connect(func(o: RollOutcome) -> void: rolls.append(o))
	_check(client.connect_to("127.0.0.1", PORT) == "", "client connects")
	var waited: float = 0.0
	while not client.link.connected and waited < 4.0:
		await _wait(0.1)
		waited += 0.1
	await _wait(0.5)
	client.send_deck(MatchLaunch.engine_deck(db.catalog, DeckCode.random_deck(db.catalog, rng), "Guest", rng))
	client.send_ready(true)
	await _wait(0.4)
	var started: String = host.start(11)
	_check(started == "", "host starts: %s %s" % [started, str(refused)])
	if not started.is_empty():
		quit(1)
		return
	refused.clear()
	await _wait(0.5)
	MatchLaunch.config = {"net": {"role": "host", "node": host}, "settings": host.settings, "decks": [], "bots": PackedInt32Array(), "seed": 0}
	scene = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _wait(0.5)
	_check(str(scene.get("net_role")) == "host", "host scene up")
	if which == "zipper":
		await _zipper()
	else:
		await _kick()
	Engine.time_scale = 1.0
	print("net jo1 (%s): %d failures" % [which, fails])
	quit(1 if fails > 0 else 0)


## The table as a Roll phase about to be aimed: the guest's first hero up the table, the host's far to the side,
## everyone else in the start zones. Returns [guest hero, host hero].
func _table() -> Array[HeroState]:
	var s: GameState = host.state()
	for p: PlayerState in s.players:
		p.mulligan_done = true
	for h: HeroState in s.heroes:
		h.zone = HeroState.ZONE_STRIP
	var guest: HeroState = s.heroes_of(1)[0]
	guest.zone = HeroState.ZONE_MAP
	guest.hex = Hex.offset_to_axial(11, 5)
	var mine: HeroState = s.heroes_of(0)[0]
	mine.zone = HeroState.ZONE_MAP
	mine.hex = Hex.offset_to_axial(3, 18)
	s.pending.clear()
	s.pending_knockbacks.clear()
	s.battles.clear()
	s.turn = maxi(s.turn, 3)
	s.phase = GameState.PHASE_ROLL
	s.active = {0: mine.id, 1: guest.id}
	s.choices = {0: true, 1: true}
	s.aims = {}
	s.awaiting_roll = false
	s.rolled = false
	s.pending_rolls = PackedStringArray()
	return [guest, mine]


func _push_state() -> void:
	scene.call("_sync")
	host.call("_send_states")
	await _wait(0.4)


func _running() -> bool:
	var runner: RollRunner = scene.get("_runner")
	return runner != null and runner.is_running()


func _kick() -> void:
	var s: GameState = host.state()
	var heroes: Array[HeroState] = _table()
	var guest: HeroState = heroes[0]
	host.engine.allow_kick(s, guest)
	host.engine.reveal_aims(s, 1)
	await _push_state()
	_check(client.state != null and client.state.phase == GameState.PHASE_ROLL, "the guest is in the Roll phase")
	# The guest sees the aims, so it aims last.
	client.send_move(Move.make(Move.AIM, 1, {"dir": [0.0, 1.0], "power": 0.8}))
	await _wait(0.4)
	_check(refused.size() == 1 and refused[0].contains("aims first"), "the guest's aim is refused until the host has aimed (%s)" % str(refused))
	scene.call("_apply", Move.make(Move.AIM, 0, {"dir": [1.0, 0.0], "power": 0.3}))
	await _wait(0.4)
	var seen: Dictionary = client.state.aims.get(0, {})
	_check(JsonUtil.as_array(seen.get("dir", [])).size() == 2, "the guest's state holds the host's aim (%s)" % str(seen))
	client.send_move(Move.make(Move.AIM, 1, {"dir": [0.0, 1.0], "power": 0.8}))
	var waited: float = 0.0
	while not _running() and waited < 6.0:
		await _wait(0.1)
		waited += 0.1
	_check(_running(), "the roll is flying on the host (after %.1f s)" % waited)
	await _wait(0.35)
	# The guest holds its ball: the host's table slows down.
	var before_balls: int = balls_seen
	client.send_kick(true)
	await _wait(0.5)
	_check(is_equal_approx(Engine.time_scale, 0.1), "the host's table runs slow while the guest holds (time scale %s)" % Engine.time_scale)
	_check(str(scene.get("_kick_id")) == guest.id, "the host holds the guest's ball (%s)" % str(scene.get("_kick_id")))
	# Over this in-process link only some of the unreliable position packets arrive (about 6 a second in an ordinary
	# roll too), so this only says how many came; the state after the roll is what the guest must have.
	print("info ball position packets that reached the guest while it held the ball: %d in half a second" % (balls_seen - before_balls))
	client.send_kick(false, 20.0)
	await _wait(0.4)
	_check(is_equal_approx(Engine.time_scale, 1.0), "let go: the table runs at full speed again")
	waited = 0.0
	while s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "kicked").is_empty() and waited < 15.0:
		await _wait(0.2)
		waited += 0.2
	var said: Array = s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "kicked")
	_check(said.size() == 1 and str(JsonUtil.as_dict(said[0]).get("hero", "")) == guest.id, "the rules say the guest's ball was kicked (%s)" % str(said))
	if not said.is_empty():
		_check(is_equal_approx(JsonUtil.as_float(JsonUtil.as_dict(said[0]).get("deg", 0.0)), 20.0), "by the 20 degrees the guest asked for")
	await _wait(0.6)
	_check(not host.engine.can_kick(client.state, client.state.hero(guest.id)), "the guest's state: the kick is used up")
	_check(client.state.hero(guest.id).hex == guest.hex and client.state.hero(guest.id).zone == guest.zone, "the guest has the ball where the host has it")
	var kicked_roll: bool = false
	for o: RollOutcome in rolls:
		var r: RollResult = o.result_for(guest.id)
		if r != null and r.kicked:
			kicked_roll = true
	_check(kicked_roll, "the roll the guest got says the ball was kicked")
	_check(JSON.stringify(host.recorder.record.to_dict()).contains("\"kicked\":true"), "the record keeps the kick")


func _zipper() -> void:
	var s: GameState = host.state()
	var heroes: Array[HeroState] = _table()
	var guest: HeroState = heroes[0]
	var entry: Vector2i = Hex.offset_to_axial(11, 9)
	var exit: Vector2i = Hex.offset_to_axial(4, 9)
	_check(host.engine.place_zippers(s, 1, guest.id, entry, exit) == "", "a pair of Zippers on the table")
	await _push_state()
	_check(client.state.zippers.size() == 1, "the guest's state has the Zippers")
	scene.call("_apply", Move.make(Move.AIM, 0, {"dir": [1.0, 0.0], "power": 0.3}))
	client.send_move(Move.make(Move.AIM, 1, {"dir": [0.0, 1.0], "power": 0.6}))
	var waited: float = 0.0
	while not _running() and waited < 6.0:
		await _wait(0.1)
		waited += 0.1
	_check(_running(), "the roll is flying on the host (after %.1f s)" % waited)
	waited = 0.0
	while (not s.rolled or _running()) and waited < 15.0:
		await _wait(0.2)
		waited += 0.2
	await _wait(0.8)
	var mine: RollResult = null
	for o: RollOutcome in rolls:
		if o.result_for(guest.id) != null:
			mine = o.result_for(guest.id)
	_check(mine != null, "the guest got the roll")
	print("info the guest got %d ball position packets for a roll of %.1f s" % [balls_seen, mine.duration if mine != null else 0.0])
	if mine != null:
		_check(mine.zips == 1, "the roll says the ball went through a Zipper once (%d)" % mine.zips)
		var tuning: PhysicsTuning = PhysicsTuning.load_default()
		var jumps: int = 0
		for i: int in range(1, mine.path.size()):
			if Vector2(mine.path[i].x - mine.path[i - 1].x, mine.path[i].z - mine.path[i - 1].z).length() > tuning.hex_spacing() * 2.5:
				jumps += 1
		_check(jumps == 1, "its path has the one jump the guest and the replay play as a jump (%d)" % jumps)
	var col: int = Hex.axial_to_offset(guest.hex).x
	_check(guest.is_on_map() and absi(col - 4) <= 1, "on the host the ball came out of the other Zipper and rolled on (column %d, row %d)" % [col, Hex.axial_to_offset(guest.hex).y])
	_check(Hex.axial_to_offset(guest.hex).y > 9, "down the table, the way it was thrown")
	_check(client.state.hero(guest.id).hex == guest.hex, "the guest has the ball where the host has it")
	_check(JSON.stringify(host.recorder.record.to_dict()).contains("\"zips\":1"), "the record keeps the jump")
