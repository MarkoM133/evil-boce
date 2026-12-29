class_name NetClient
extends Node
## The client side of an online match (docs/net.md): says hello, sends moves, and renders
## whatever state the host sends. It never runs the rules engine for real; it keeps a
## RulesEngine only to read cards, stats and legal targets for the HUD.

signal welcomed(slot: int)
signal rejected(reason: String)
signal lobby_changed(players: Array, settings: Dictionary)
signal match_started(info: Dictionary)
signal state_received(state: GameState)
## The host's move timer: seconds left per slot, sent whenever one restarts.
signal clocks_received(clocks: Dictionary)
signal draft_changed(draft: Dictionary)
## Who starts: a seat threw its two balls.
signal dice_thrown(slot: int)
signal move_refused(move: Dictionary, reason: String)
signal balls_received(positions: Dictionary)
signal mines_received(core: String, mines: Array)
signal glass_received(hero: String, ball: String)
signal blade_received(id: String, ball: String, card: String, dmg: int)
signal roll_received(outcome: RollOutcome)
signal stream_speed_changed(speed: float)
signal paused_changed(paused: bool, by: int, name: String)
signal player_changed(slot: int, name: String, connected: bool)
signal match_over(summary: Dictionary, record: MatchRecord)
## The host took everyone back to the lobby after a match.
signal back_in_lobby
signal disconnected(reason: String)

var link: NetLink
var my_name: String = ""
var game_version: String = ""
var cards_version: int = 0
var slot: int = -1
var players: Array = []
var settings: Dictionary = {}
## The host's series (Best of 3) as last sent (LOBBY, OVER); {} for single games.
var series: Dictionary = {}
## The draft as the host last sent it (Draft mode); {} otherwise.
var draft: Dictionary = {}
## Seats whose who-starts balls are thrown in this match (they may come before the match scene is open).
var thrown: PackedInt32Array = PackedInt32Array()
var state: GameState
var started: bool = false
## Only watching (joined with spectate): slot -1, no moves.
var spectating: bool = false
## The host is streaming a replay (START with `replay`): watch only, hands open.
var replay_stream: bool = false
## The state last received is one the host's replay jumped to (nothing is animated on the way).
var stream_jump: bool = false
var _spectate: bool = false
var paused: bool = false
## Who paused it, for a match scene that opens while it is paused.
var paused_by_name: String = ""
## Why: "bug" while someone writes a bug report, else "".
var paused_why: String = ""
## The deck this guest sent last (the combo list shows the combos it can make).
var my_deck: Dictionary = {}


func _init(my_name_: String, game_version_: String, cards_version_: int) -> void:
	my_name = my_name_
	game_version = game_version_
	cards_version = cards_version_
	link = NetLink.new()
	link.name = "Link"
	add_child(link)
	link.received.connect(_on_message)
	link.peer_joined.connect(func(_id: int) -> void: _hello())
	link.peer_left.connect(func(_id: int) -> void: disconnected.emit("the host went away"))
	link.link_failed.connect(func(why: String) -> void: disconnected.emit(why))


func connect_to(address: String, port: int = NetProtocol.DEFAULT_PORT, spectate: bool = false) -> String:
	_spectate = spectate
	return link.join(address, port)


func _hello() -> void:
	link.send(1, {"t": NetProtocol.HELLO, "name": my_name, "game_version": game_version,
		"cards_version": cards_version, "net_version": NetProtocol.VERSION, "spectate": _spectate})


func send_move(m: Move) -> void:
	link.send(1, {"t": NetProtocol.MOVE, "move": m.to_dict()})


func send_deck(deck: Dictionary) -> void:
	my_deck = deck
	link.send(1, {"t": NetProtocol.DECK, "deck": deck})


func send_ready(ready: bool) -> void:
	link.send(1, {"t": NetProtocol.READY, "ready": ready})


func send_draft_pick(id: String) -> void:
	link.send(1, {"t": NetProtocol.DRAFT_PICK, "id": id})


## Kick (GDD 10, JO1): `hold` true holds my rolling ball (the host slows the table), false lets it go turned by `deg`.
func send_kick(hold: bool, deg: float = 0.0) -> void:
	link.send(1, {"t": NetProtocol.KICK, "hold": hold, "deg": snappedf(deg, 0.1)})


## Who starts: this player threw its two balls.
func send_dice() -> void:
	link.send(1, {"t": NetProtocol.DICE})


## `why`: "bug" while this player writes a bug report (F8), so the others see why.
func send_pause(on: bool, why: String = "") -> void:
	link.send(1, {"t": NetProtocol.PAUSE, "why": why} if on else {"t": NetProtocol.RESUME})


func _on_message(_peer: int, msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		NetProtocol.WELCOME:
			slot = JsonUtil.as_int(msg.get("slot", -1), -1)
			my_name = str(msg.get("name", my_name))
			spectating = slot < 0
			players = JsonUtil.as_array(msg.get("players", []))
			settings = JsonUtil.as_dict(msg.get("settings", {}))
			series = JsonUtil.as_dict(msg.get("series", {}))
			welcomed.emit(slot)
		NetProtocol.REJECT:
			rejected.emit(str(msg.get("reason", "")))
		NetProtocol.LOBBY:
			players = JsonUtil.as_array(msg.get("players", []))
			settings = JsonUtil.as_dict(msg.get("settings", {}))
			series = JsonUtil.as_dict(msg.get("series", {}))
			var slot_now: int = _my_slot()
			if slot_now >= 0:
				slot = slot_now
			if started and JsonUtil.as_bool(msg.get("again", false)):
				started = false
				replay_stream = false
				paused = false
				state = null
				back_in_lobby.emit()
			elif not draft.is_empty() and JsonUtil.as_bool(msg.get("again", false)):
				# The draft was called off (a player left).
				draft = {}
				back_in_lobby.emit()
			lobby_changed.emit(players, settings)
		NetProtocol.START:
			started = true
			draft = {}
			thrown.clear()
			settings = JsonUtil.as_dict(msg.get("settings", {}))
			replay_stream = JsonUtil.as_bool(msg.get("replay", false))
			match_started.emit(msg)
		NetProtocol.STATE:
			state = GameState.from_dict(JsonUtil.as_dict(msg.get("state", {})))
			stream_jump = JsonUtil.as_bool(msg.get("jump", false))
			state_received.emit(state)
		NetProtocol.DICE:
			var threw: int = JsonUtil.as_int(msg.get("slot", -1), -1)
			if threw >= 0 and not thrown.has(threw):
				thrown.append(threw)
				dice_thrown.emit(threw)
		NetProtocol.CLOCK:
			clocks_received.emit(JsonUtil.as_dict(msg.get("clocks", {})))
		NetProtocol.DRAFT:
			draft = JsonUtil.as_dict(msg.get("draft", {}))
			draft_changed.emit(draft)
		NetProtocol.REFUSED:
			move_refused.emit(JsonUtil.as_dict(msg.get("move", {})), str(msg.get("reason", "")))
		NetProtocol.BALLS:
			balls_received.emit(JsonUtil.as_dict(msg.get("p", {})))
		NetProtocol.GLASS:
			glass_received.emit(str(msg.get("hero", "")), str(msg.get("ball", "")))
		NetProtocol.MINES:
			mines_received.emit(str(msg.get("core", "")), JsonUtil.as_array(msg.get("mines", [])))
		NetProtocol.BLADE:
			blade_received.emit(str(msg.get("id", "")), str(msg.get("ball", "")), str(msg.get("card", "")), JsonUtil.as_int(msg.get("dmg", 0)))
		NetProtocol.SPEED:
			stream_speed_changed.emit(clampf(JsonUtil.as_float(msg.get("speed", 1.0), 1.0), 0.0, 4.0))
		NetProtocol.ROLL:
			roll_received.emit(RollOutcome.from_dict(JsonUtil.as_dict(msg.get("outcome", {}))))
		NetProtocol.PAUSED:
			paused = true
			paused_by_name = str(msg.get("name", ""))
			paused_why = str(msg.get("why", ""))
			paused_changed.emit(true, JsonUtil.as_int(msg.get("by", -1), -1), paused_by_name)
		NetProtocol.RESUMED:
			paused = false
			paused_by_name = ""
			paused_why = ""
			paused_changed.emit(false, -1, "")
		NetProtocol.PLAYER:
			player_changed.emit(JsonUtil.as_int(msg.get("slot", -1), -1), str(msg.get("name", "")), JsonUtil.as_bool(msg.get("connected", false)))
		NetProtocol.OVER:
			var rec: Dictionary = JsonUtil.as_dict(msg.get("record", {}))
			series = JsonUtil.as_dict(msg.get("series", {}))
			match_over.emit(JsonUtil.as_dict(msg.get("summary", {})), MatchRecord.from_dict(rec) if not rec.is_empty() else null)


## Seats may be renumbered when the host goes back to the lobby; find mine by name.
func _my_slot() -> int:
	for p: Variant in players:
		var d: Dictionary = JsonUtil.as_dict(p)
		if str(d.get("name", "")) == my_name and not JsonUtil.as_bool(d.get("bot", false)):
			return JsonUtil.as_int(d.get("slot", -1), -1)
	return -1
