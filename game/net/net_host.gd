class_name NetHost
extends Node
## The host side of an online match (docs/net.md): owns the lobby, the MatchRecorder, the bots'
## seat and the one true state. Clients send moves; after every accepted one the host sends each
## client the state as that player may see it. The match scene on the host plays its own moves
## through `apply()` like the clients do, and feeds ball positions and roll outcomes.

signal lobby_changed
signal match_started
signal state_changed
signal paused_changed(paused: bool, by: int)
signal player_changed(slot: int, connected: bool)
signal draft_changed
## Who starts: a seat threw its two balls (`throw_dice`).
signal dice_thrown(slot: int)
## A guest holds (hold) or lets go of (turned by deg) its rolling ball: the match scene, which runs the table, kicks.
signal kick_received(slot: int, hold: bool, deg: float)

## In a series the deck of game one stays: only the stages and cores of a new deck are taken,
## and cards swapped with the sideboard when the swap is legal (MatchSeries.set_cards).
func _series_deck(slot: int, deck: Dictionary) -> Dictionary:
	if series == null or series.is_over() or series.games == 0 or deck.is_empty() or slot < 0 or slot >= series.decks.size():
		return deck
	var fixed: Dictionary = JsonUtil.as_dict(series.decks[slot])
	var want: Dictionary = JsonUtil.as_dict(deck.get("cards", {}))
	var have: Dictionary = JsonUtil.as_dict(fixed.get("cards", {}))
	if not want.is_empty() and (MatchSeries._swaps(have, want) > 0 or MatchSeries._swaps(want, have) > 0):
		if series.set_cards(engine.catalog, slot, want).is_empty():
			fixed = JsonUtil.as_dict(series.decks[slot])
	var out: Dictionary = deck.duplicate(true)
	out["deck_name"] = fixed.get("name", "")
	out["heroes"] = fixed.get("heroes", [])
	out["cards"] = fixed.get("cards", {})
	return out


## Why a deck a guest sent may not play, "" when it may (DeckCode.check, as the builder; a
## drafted match replaces the heroes and cards anyway).
func _deck_error(deck: Dictionary) -> String:
	if deck.is_empty() or settings.mode == "draft":
		return ""
	var errors: PackedStringArray = DeckCode.check(engine.catalog, JsonUtil.as_strings(deck.get("heroes", [])), JsonUtil.as_dict(deck.get("cards", {})))
	return "" if errors.is_empty() else "deck refused: " + errors[0]


## Seats at the table: 1v1 until 2v2 comes (step 4).
const MAX_SEATS: int = 2

var link: NetLink
var engine: RulesEngine
var recorder: MatchRecorder
## Seats whose who-starts balls are thrown in this match.
var thrown: PackedInt32Array = PackedInt32Array()
var settings: MatchSettings = MatchSettings.standard()
## The series (Best of 3) this table plays, null for single games; the decks of game one stay.
var series: MatchSeries
var _series_filed: bool = false
## The draft while it runs (Draft mode, start_draft); null otherwise.
var draft: DraftState
var _draft_seed: int = 0
## Spectators (GDD 2): peers that only watch; they get every state as nobody (all hands hidden).
var watchers: Array[int] = []
## Watching a replay together (GDD 2): the host plays it and streams every frame; nobody moves.
var streaming: bool = false
## The streamed replay and its last frame, for whoever comes in while it plays.
var _stream_record: MatchRecord
var _stream_state: Dictionary = {}
var game_version: String = ""
var cards_version: int = 0
## Seats: [{slot, name, peer (0 = host, -1 = bot), ready, bot, bot_level, deck, connected}]
var seats: Array[Dictionary] = []
var host_slot: int = 0
var started: bool = false
var paused: bool = false
var paused_by: int = -1
## Why it is paused, for the others' screens: "bug" while someone writes a bug report (F8), else "".
var paused_why: String = ""
## Paused because a player was missing: it goes on by itself once everyone is back.
var _auto_pause: bool = false
var _ping: float = 0.0


func _init(engine_: RulesEngine, host_name: String, game_version_: String, cards_version_: int) -> void:
	engine = engine_
	game_version = game_version_
	cards_version = cards_version_
	link = NetLink.new()
	link.name = "Link"
	add_child(link)
	link.received.connect(_on_message)
	link.peer_left.connect(_on_peer_left)
	seats.append({"slot": 0, "name": host_name, "peer": 0, "ready": false, "bot": false, "bot_level": "", "deck": {}, "connected": true})


func listen(port: int = NetProtocol.DEFAULT_PORT) -> String:
	return link.host(port)


func state() -> GameState:
	return recorder.state if recorder != null else null


# --- lobby ----------------------------------------------------------------------------------

func seat_of_peer(peer: int) -> Dictionary:
	for s: Dictionary in seats:
		if JsonUtil.as_int(s.get("peer", -2)) == peer:
			return s
	return {}


func seat(slot: int) -> Dictionary:
	for s: Dictionary in seats:
		if JsonUtil.as_int(s.get("slot", -1)) == slot:
			return s
	return {}


## The host's own deck and readiness.
func set_my_deck(deck: Dictionary) -> void:
	seat(host_slot)["deck"] = _series_deck(host_slot, deck)
	_lobby()


func add_bot(level: String, deck: Dictionary) -> String:
	if seats.size() >= MAX_SEATS:
		return "the table is full"
	seats.append({"slot": seats.size(), "name": "Bot (%s)" % level.capitalize(), "peer": -1, "ready": true,
		"bot": true, "bot_level": level, "deck": deck, "connected": true})
	_lobby()
	return ""


## The host changes the match settings in the lobby; the guests have to press Ready again.
func set_settings(s: MatchSettings) -> void:
	if started:
		return
	settings = s
	for x: Dictionary in seats:
		if not JsonUtil.as_bool(x.get("bot", false)) and JsonUtil.as_int(x.get("slot", -1)) != host_slot:
			x["ready"] = false
	_lobby()


## After a match: everyone back to the lobby with the same seats and decks, not ready yet.
## Guests who left during the match lose their seat.
func back_to_lobby() -> void:
	recorder = null
	started = false
	paused = false
	paused_by = -1
	paused_why = ""
	var kept: Array[Dictionary] = []
	for x: Dictionary in seats:
		if JsonUtil.as_bool(x.get("connected", false)) or JsonUtil.as_bool(x.get("bot", false)):
			x["ready"] = JsonUtil.as_bool(x.get("bot", false))
			x["slot"] = kept.size()
			kept.append(x)
	seats = kept
	_lobby(true)


## Frees the bots' seats (lobby only), so a player can join.
func remove_bots() -> void:
	if started:
		return
	var kept: Array[Dictionary] = []
	for x: Dictionary in seats:
		if not JsonUtil.as_bool(x.get("bot", false)):
			x["slot"] = kept.size()
			kept.append(x)
	seats = kept
	_lobby()


func has_bot() -> bool:
	for x: Dictionary in seats:
		if JsonUtil.as_bool(x.get("bot", false)):
			return true
	return false


func can_start() -> String:
	if seats.size() < 2:
		return "nobody to play against"
	for s: Dictionary in seats:
		if JsonUtil.as_dict(s.get("deck", {})).is_empty():
			return "%s has no deck" % str(s.get("name", ""))
		if not JsonUtil.as_bool(s.get("bot", false)) and not JsonUtil.as_bool(s.get("ready", false)) \
				and JsonUtil.as_int(s.get("slot", -1)) != host_slot:
			return "%s is not ready" % str(s.get("name", ""))
	return ""


## Every player's seat has its player (bots always do).
func all_connected() -> bool:
	for s: Dictionary in seats:
		if not JsonUtil.as_bool(s.get("connected", false)) and not JsonUtil.as_bool(s.get("bot", false)):
			return false
	return true


## Carries on a saved online match this computer hosted (online playtest 2026-11-07: there was no
## way back to it). The seats come from the record, the host's by its name; the others are empty
## until their player joins under the name they played with, and the match waits paused until
## everyone is back, then goes on by itself.
func resume_match(record: MatchRecord) -> String:
	if record == null or record.frame_count() == 0 or record.finished:
		return "no match to continue"
	if not record.play_on_error().is_empty():
		return record.play_on_error()
	var cards: String = cards_mismatch(record)
	if not cards.is_empty():
		return cards
	var my_name: String = str(seat(host_slot).get("name", ""))
	var me: int = -1
	for i: int in record.players.size():
		if str(record.players[i].get("name", "")) == my_name:
			me = i
	if me < 0:
		return "you hosted this match as someone else; use that name"
	engine = RulesEngine.new(record.catalog())
	settings = MatchSettings.from_dict(record.settings)
	host_slot = me
	seats = []
	for i: int in record.players.size():
		var p: Dictionary = record.players[i]
		var bot: bool = JsonUtil.as_bool(p.get("bot", false))
		seats.append({"slot": i, "name": str(p.get("name", "")), "peer": 0 if i == me else (-1 if bot else -2), "ready": true,
			"bot": bot, "bot_level": str(p.get("bot_level", "")), "deck": JsonUtil.as_dict(record.decks[i]) if i < record.decks.size() else {},
			"connected": i == me or bot})
	series = null
	recorder = MatchRecorder.resume(engine, record)
	started = true
	match_started.emit()
	if not all_connected():
		_wait_for_all()
	return ""


## "Continue from here" online (GDD 2; Marko 2026-11-13): the replay the host is showing everyone becomes a new
## match from its frame `frame`, played by the people at the table. Seat i of the lobby plays seat i of the record
## with the record's deck; a seat of the record nobody sits in stays a bot if it was one, else the match cannot
## start. The original replay is untouched (the recorder branches it). Guests get START and their states.
func continue_from(record: MatchRecord, frame: int) -> String:
	if record == null or frame < 0 or frame >= record.frame_count():
		return "no such moment in the replay"
	if record.state_at(frame).is_over():
		return "the match is over there; step back a little"
	if not record.play_on_error().is_empty():
		return record.play_on_error()
	var cards: String = cards_mismatch(record)
	if not cards.is_empty():
		return cards
	if seats.size() > record.players.size():
		return "more players here than that match had"
	var next: Array[Dictionary] = []
	for i: int in record.players.size():
		var p: Dictionary = record.players[i]
		var deck: Dictionary = JsonUtil.as_dict(record.decks[i]) if i < record.decks.size() else {}
		if i < seats.size():
			var s: Dictionary = seats[i].duplicate()
			if not JsonUtil.as_bool(s.get("connected", false)) and not JsonUtil.as_bool(s.get("bot", false)):
				return "%s is not here" % str(s.get("name", ""))
			s["slot"] = i
			s["deck"] = deck
			s["ready"] = true
			next.append(s)
		elif JsonUtil.as_bool(p.get("bot", false)):
			next.append({"slot": i, "name": str(p.get("name", "")), "peer": -1, "ready": true, "bot": true,
				"bot_level": str(p.get("bot_level", "easy")), "deck": deck, "connected": true})
		else:
			return "%s's seat needs a player: someone joins, or add a bot in the lobby" % str(p.get("name", ""))
	streaming = false
	_stream_record = null
	_stream_state = {}
	engine = RulesEngine.new(record.catalog())
	settings = MatchSettings.from_dict(record.settings)
	seats = next
	series = null
	_series_filed = false
	recorder = MatchRecorder.resume(engine, record, frame)
	# The people at the table now, in the new record and on the table.
	for i: int in seats.size():
		var who: String = str(seats[i].get("name", ""))
		if i < recorder.record.players.size():
			recorder.record.players[i]["name"] = who
			recorder.record.players[i]["bot"] = JsonUtil.as_bool(seats[i].get("bot", false))
			recorder.record.players[i]["bot_level"] = str(seats[i].get("bot_level", ""))
		var ps: PlayerState = recorder.state.player(i)
		if ps != null:
			ps.name = who
	started = true
	if paused:
		set_paused(false, host_slot)
	link.broadcast({"t": NetProtocol.START, "settings": settings.to_dict(), "players": recorder.record.players,
		"seed": recorder.record.seed, "cards_version": cards_version})
	match_started.emit()
	_send_states()
	return ""


## Why a recorded match cannot be played on online, or "": it was played on other cards than the ones everyone
## has now (Marko 2026-11-13, A). The host would play by the record's cards and the guests' screens by today's
## (costs, stats, what may be played); watching it together still works.
func cards_mismatch(record: MatchRecord) -> String:
	if record.cards_version == cards_version:
		return ""
	return "this match was played on cards v%d and the cards are v%d now: it can be continued online only on the same cards" % [record.cards_version, cards_version]


func start(seed: int) -> String:
	var why: String = can_start()
	if not why.is_empty():
		return why
	var decks: Array = []
	var players: Array = []
	for s: Dictionary in seats:
		decks.append(JsonUtil.as_dict(s["deck"]))
		players.append({"name": s["name"], "bot": s["bot"], "bot_level": s["bot_level"], "deck_name": JsonUtil.as_dict(s["deck"]).get("deck_name", "")})
	# A series (GDD 13): game one fixes the decks, every game hands the first move to the last loser.
	if settings.series_wins > 1:
		if series == null or series.is_over():
			series = MatchSeries.new(settings.series_wins)
			for d: Variant in decks:
				var dd: Dictionary = JsonUtil.as_dict(d)
				series.decks.append({"name": str(dd.get("deck_name", "")), "heroes": dd.get("heroes", []), "cards": dd.get("cards", {})})
				var side: Dictionary = JsonUtil.as_dict(dd.get("sideboard", {}))
				if not MatchSeries.sideboard_error(engine.catalog, JsonUtil.as_strings(dd.get("heroes", [])), side).is_empty():
					side = {}
				series.sideboards.append(side)
		settings.first_initiative = series.next_initiative()
	else:
		series = null
		settings.first_initiative = -1
	_series_filed = false
	thrown.clear()
	recorder = MatchRecorder.start(engine, settings, decks, seed, players, game_version)
	started = true
	link.broadcast({"t": NetProtocol.START, "settings": settings.to_dict(), "players": recorder.record.players,
		"seed": seed, "cards_version": cards_version})
	match_started.emit()
	_send_states()
	return ""


func _lobby(again: bool = false) -> void:
	var msg: Dictionary = {"t": NetProtocol.LOBBY, "players": public_seats(), "settings": settings.to_dict(), "again": again,
		"series": series.to_dict() if series != null else {}}
	link.broadcast(msg)
	lobby_changed.emit()


func public_seats() -> Array:
	var out: Array = []
	for s: Dictionary in seats:
		out.append({"slot": s["slot"], "name": s["name"], "ready": s["ready"], "bot": s["bot"], "connected": s["connected"],
			"has_deck": not JsonUtil.as_dict(s["deck"]).is_empty(),
			"shown": JsonUtil.as_dict(JsonUtil.as_dict(s["deck"]).get("shown", {}))})
	return out


# --- the match --------------------------------------------------------------------------------

## A move from the host's own seat (or a bot): applied and broadcast like a client's.
func apply(m: Move) -> String:
	if recorder == null:
		return "no match"
	if paused:
		return "paused"
	var err: String = recorder.apply(m)
	if err.is_empty():
		_send_states()
	return err


func apply_roll(o: RollOutcome) -> String:
	var err: String = recorder.apply_roll(o)
	if err.is_empty():
		link.broadcast({"t": NetProtocol.ROLL, "outcome": o.to_dict()})
		_send_states()
	return err


func apply_knockback(o: RollOutcome) -> String:
	var err: String = recorder.apply_knockback(o)
	if err.is_empty():
		link.broadcast({"t": NetProtocol.ROLL, "outcome": o.to_dict()})
		_send_states()
	return err


## Ball positions while the physics runs on the host (unreliable, ~20 Hz).
func send_balls(positions: Dictionary) -> void:
	link.broadcast_fast({"t": NetProtocol.BALLS, "p": positions})


## The ball `ball` has just rolled into the hero on the glass of a Mirror stage and broken it.
func send_glass(hero: String, ball: String) -> void:
	link.broadcast({"t": NetProtocol.GLASS, "hero": hero, "ball": ball})


## A ball has just set off the mines under `core` ([{"kind", "owner"}]). A guest does not know the mines of the others,
## and its balls are about to show what they did.
func send_mines(core: String, mines: Array) -> void:
	link.broadcast({"t": NetProtocol.MINES, "core": core, "mines": mines})


## The ball `ball` has just run into the hidden blade `id`: a guest does not know where the others hid theirs.
func send_blade(id: String, ball: String, card: String, dmg: int) -> void:
	link.broadcast({"t": NetProtocol.BLADE, "id": id, "ball": ball, "card": card, "dmg": dmg})


## Who starts: `slot` threw its balls; every screen shows it (Marko 2026-12-15: the dice of a player who had not
## thrown yet went by themselves). The throw itself comes from the seed, so this carries no numbers.
func throw_dice(slot: int) -> void:
	if thrown.has(slot):
		return
	thrown.append(slot)
	link.broadcast({"t": NetProtocol.DICE, "slot": slot})
	dice_thrown.emit(slot)


func set_paused(on: bool, by: int, why: String = "") -> String:
	if on == paused:
		return ""
	if not on and paused_by != by and by != host_slot:
		return "only %s or the host can resume" % str(seat(paused_by).get("name", "?"))
	if not on and started and recorder != null and not streaming and not recorder.state.is_over() and not all_connected():
		# Someone dropped meanwhile: the match waits for them instead.
		_wait_for_all()
		return ""
	_auto_pause = false
	paused = on
	paused_by = by if on else -1
	paused_why = why if on else ""
	if on:
		link.broadcast(_paused_msg())
	else:
		link.broadcast({"t": NetProtocol.RESUMED})
	paused_changed.emit(on, by)
	return ""


## The match stands until every seat is back, then goes on by itself (_welcome). Takes over a pause whose player
## dropped: nobody else could end it (the menu has no pause of its own, Marko 2026-12-17).
func _wait_for_all() -> void:
	paused = true
	paused_by = host_slot
	paused_why = "wait"
	_auto_pause = true
	link.broadcast(_paused_msg())
	paused_changed.emit(true, host_slot)


func _paused_msg() -> Dictionary:
	return {"t": NetProtocol.PAUSED, "by": paused_by, "name": str(seat(paused_by).get("name", "")), "why": paused_why}


func _send_states() -> void:
	if recorder == null:
		return
	var full: Dictionary = recorder.state.to_dict()
	for s: Dictionary in seats:
		var p: int = JsonUtil.as_int(s.get("peer", -1))
		if p > 0 and JsonUtil.as_bool(s.get("connected", false)):
			link.send(p, {"t": NetProtocol.STATE, "state": NetProtocol.redact(full, JsonUtil.as_int(s["slot"]), engine.catalog)})
	for p: int in watchers:
		link.send(p, {"t": NetProtocol.STATE, "state": NetProtocol.redact(full, -1, engine.catalog)})
	if recorder.state.is_over():
		if series != null and not _series_filed:
			_series_filed = true
			series.record(recorder.state.winner)
		link.broadcast({"t": NetProtocol.OVER, "summary": recorder.record.summary(), "record": recorder.record.to_dict(),
			"series": series.to_dict() if series != null else {}})
	state_changed.emit()


## The move timer, to every guest: seconds left per slot (the host keeps the time, GDD 8).
func send_clocks(clocks: Dictionary) -> void:
	link.broadcast({"t": NetProtocol.CLOCK, "clocks": clocks})


# --- the draft ----------------------------------------------------------------------------

## The Draft mode (GDD 13): the host runs the DraftState, bots pick at random, every pick goes
## out as DRAFT, and when it is done the drafted decks replace the seats' heroes and cards
## (stages and cores stay as picked) and the match starts.
func start_draft(seed: int) -> String:
	var why: String = can_start()
	if not why.is_empty():
		return why
	draft = DraftState.start(engine.catalog, seed, absi(seed) % 2, settings.deck_size)
	_draft_seed = seed
	_bot_drafts()
	_send_draft()
	return ""


func apply_draft_pick(slot: int, id: String) -> String:
	if draft == null:
		return "no draft running"
	var err: String = draft.pick(slot, id)
	if not err.is_empty():
		return err
	_bot_drafts()
	_send_draft()
	return ""


func _bot_drafts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _draft_seed + draft.hero_picks * 31 + draft.pack_index * 7
	var guard: int = 0
	while draft.phase != DraftState.PHASE_DONE and guard < 100:
		guard += 1
		var s: Dictionary = seat(draft.waiting_on())
		if s.is_empty() or not JsonUtil.as_bool(s.get("bot", false)):
			break
		draft.pick(draft.waiting_on(), Bot.draft_pick(engine.catalog, draft, draft.waiting_on(), rng))


func _send_draft() -> void:
	link.broadcast({"t": NetProtocol.DRAFT, "draft": draft.public_dict()})
	draft_changed.emit()
	if draft.phase == DraftState.PHASE_DONE:
		_finish_draft()


func _finish_draft() -> void:
	var drafted: Array[Dictionary] = draft.decks()
	for s: Dictionary in seats:
		var slot: int = JsonUtil.as_int(s.get("slot", -1), -1)
		if slot < 0 or slot >= drafted.size():
			continue
		var deck: Dictionary = JsonUtil.as_dict(s["deck"]).duplicate(true)
		deck["deck_name"] = "Draft"
		deck["heroes"] = drafted[slot]["heroes"]
		deck["cards"] = drafted[slot]["cards"]
		s["deck"] = deck
	draft = null
	if not start(_draft_seed + 1).is_empty():
		_lobby(true)


## Watching a replay together: the host's match scene plays a record and sends every frame
## (STATE, with the hands open: the match is over) and every roll (ROLL, for the paths) to all
## guests, who show them like a spectator would. START carries `replay`; the end takes everyone
## back to the lobby.
func stream_start(record: MatchRecord) -> void:
	streaming = true
	started = true
	_stream_record = record
	_stream_state = {}
	link.broadcast(_stream_start_message())


func _stream_start_message() -> Dictionary:
	return {"t": NetProtocol.START, "settings": _stream_record.settings, "players": _stream_record.players,
		"seed": _stream_record.seed, "cards_version": cards_version, "replay": true}


func stream_state(s: GameState, jump: bool = false) -> void:
	if streaming:
		_stream_state = s.to_dict()
		link.broadcast({"t": NetProtocol.STATE, "state": _stream_state, "jump": jump})


func stream_speed(speed: float) -> void:
	if streaming:
		link.broadcast({"t": NetProtocol.SPEED, "speed": speed})


func stream_roll(o: RollOutcome) -> void:
	if streaming:
		link.broadcast({"t": NetProtocol.ROLL, "outcome": o.to_dict()})


func stream_end() -> void:
	if not streaming:
		return
	streaming = false
	started = false
	_stream_record = null
	_stream_state = {}
	if paused:
		set_paused(false, host_slot)
	# Seats of players who left while the replay played go now, as in the lobby.
	for s: Dictionary in seats.duplicate():
		if not JsonUtil.as_bool(s.get("connected", true)) and not JsonUtil.as_bool(s.get("bot", false)):
			seats.erase(s)
	for i: int in seats.size():
		seats[i]["slot"] = i
	_lobby(true)


## Someone coming in while a replay plays: the replay START and the frame it is on.
func _send_stream(peer: int) -> void:
	link.send(peer, _stream_start_message())
	if not _stream_state.is_empty():
		link.send(peer, {"t": NetProtocol.STATE, "state": _stream_state})


## A spectator: slot -1, the lobby and every state with both hands hidden, never a move.
func _welcome_watcher(peer: int, name: String) -> void:
	if not watchers.has(peer):
		watchers.append(peer)
	link.send(peer, {"t": NetProtocol.WELCOME, "slot": -1, "name": name, "players": public_seats(), "settings": settings.to_dict()})
	if streaming:
		_send_stream(peer)
	elif started:
		link.send(peer, {"t": NetProtocol.START, "settings": settings.to_dict(), "players": recorder.record.players,
			"seed": recorder.record.seed, "cards_version": cards_version})
		link.send(peer, {"t": NetProtocol.STATE, "state": NetProtocol.redact(recorder.state.to_dict(), -1, engine.catalog)})
		if paused:
			link.send(peer, _paused_msg())
	else:
		link.send(peer, {"t": NetProtocol.LOBBY, "players": public_seats(), "settings": settings.to_dict(), "again": false,
			"series": series.to_dict() if series != null else {}})


# --- messages ---------------------------------------------------------------------------------

func _on_message(peer: int, msg: Dictionary) -> void:
	var t: String = str(msg.get("t", ""))
	if t == NetProtocol.HELLO:
		_on_hello(peer, msg)
		return
	var s: Dictionary = seat_of_peer(peer)
	if s.is_empty() and watchers.has(peer):
		return
	if s.is_empty():
		link.send(peer, {"t": NetProtocol.REJECT, "reason": "say hello first"})
		return
	var slot: int = JsonUtil.as_int(s["slot"])
	match t:
		NetProtocol.DRAFT_PICK:
			var why: String = apply_draft_pick(slot, str(msg.get("id", "")))
			if not why.is_empty():
				link.send(peer, {"t": NetProtocol.REFUSED, "move": {"draft_pick": msg.get("id", "")}, "reason": why})
		NetProtocol.DECK:
			if started:
				return
			var deck: Dictionary = JsonUtil.as_dict(msg.get("deck", {}))
			var bad: String = _deck_error(deck)
			if not bad.is_empty():
				# A deck the rules refuse never sits at the table; the guest hears why.
				link.send(peer, {"t": NetProtocol.REFUSED, "move": {"t": NetProtocol.DECK}, "reason": bad})
				s["deck"] = {}
				_lobby()
				return
			s["deck"] = _series_deck(JsonUtil.as_int(s.get("slot", -1)), deck)
			_lobby()
		NetProtocol.READY:
			if started:
				return
			s["ready"] = JsonUtil.as_bool(msg.get("ready", false))
			_lobby()
		NetProtocol.MOVE:
			if recorder == null:
				return
			var m: Move = Move.from_dict(JsonUtil.as_dict(msg.get("move", {})))
			if m.player != slot:
				link.send(peer, {"t": NetProtocol.REFUSED, "move": m.to_dict(), "reason": "that is not your seat"})
				return
			if paused:
				link.send(peer, {"t": NetProtocol.REFUSED, "move": m.to_dict(), "reason": "paused"})
				return
			var err: String = recorder.apply(m)
			if err.is_empty():
				_send_states()
			else:
				link.send(peer, {"t": NetProtocol.REFUSED, "move": m.to_dict(), "reason": err})
		NetProtocol.DICE:
			if recorder != null:
				throw_dice(slot)
		NetProtocol.KICK:
			if recorder != null and not paused:
				kick_received.emit(slot, JsonUtil.as_bool(msg.get("hold", false)), JsonUtil.as_float(msg.get("deg", 0.0)))
		NetProtocol.PAUSE:
			# Only words the game knows travel on (no free text from a guest on the others' screens).
			set_paused(true, slot, "bug" if str(msg.get("why", "")) == "bug" else "")
		NetProtocol.RESUME:
			var why: String = set_paused(false, slot)
			if not why.is_empty():
				link.send(peer, {"t": NetProtocol.REFUSED, "reason": why})
		NetProtocol.PING:
			pass


## A client introduces itself: version checks, then a seat (the old one when it comes back).
func _on_hello(peer: int, msg: Dictionary) -> void:
	if JsonUtil.as_int(msg.get("net_version", 0)) != NetProtocol.VERSION or str(msg.get("game_version", "")) != game_version:
		link.send(peer, {"t": NetProtocol.REJECT, "reason": "update the game (host has v%s)" % game_version})
		return
	if JsonUtil.as_int(msg.get("cards_version", -1)) != cards_version:
		link.send(peer, {"t": NetProtocol.REJECT, "reason": "sync the shared folder and join again (cards v%d, host has v%d)" % [JsonUtil.as_int(msg.get("cards_version", -1)), cards_version]})
		return
	var name: String = str(msg.get("name", "")).strip_edges()
	if name.is_empty():
		name = "Player %d" % (seats.size() + 1)
	if JsonUtil.as_bool(msg.get("spectate", false)):
		_welcome_watcher(peer, name)
		return
	if name == str(seat(host_slot).get("name", "")):
		link.send(peer, {"t": NetProtocol.REJECT, "reason": "the host is called %s too; pick another name" % name})
		return
	var s: Dictionary = {}
	for x: Dictionary in seats:
		if str(x.get("name", "")) == name and not JsonUtil.as_bool(x.get("bot", false)) and JsonUtil.as_int(x.get("slot", -1)) != host_slot:
			s = x
	if s.is_empty():
		if started:
			link.send(peer, {"t": NetProtocol.REJECT, "reason": "the match has started; use the name you joined with"})
			return
		if seats.size() >= MAX_SEATS:
			link.send(peer, {"t": NetProtocol.REJECT, "reason": "the table is full"})
			return
		s = {"slot": seats.size(), "name": name, "peer": peer, "ready": false, "bot": false, "bot_level": "", "deck": {}, "connected": true}
		seats.append(s)
	elif JsonUtil.as_bool(s.get("connected", false)) and JsonUtil.as_int(s.get("peer", -1)) != peer:
		link.send(peer, {"t": NetProtocol.REJECT, "reason": "someone with that name is already here"})
		return
	s["peer"] = peer
	s["connected"] = true
	var slot: int = JsonUtil.as_int(s["slot"])
	link.send(peer, {"t": NetProtocol.WELCOME, "slot": slot, "name": name, "players": public_seats(), "settings": settings.to_dict(),
		"series": series.to_dict() if series != null else {}})
	if streaming:
		_send_stream(peer)
	elif started:
		link.send(peer, {"t": NetProtocol.START, "settings": settings.to_dict(), "players": recorder.record.players,
			"seed": recorder.record.seed, "cards_version": cards_version})
		link.send(peer, {"t": NetProtocol.STATE, "state": NetProtocol.redact(recorder.state.to_dict(), slot, engine.catalog)})
		if paused:
			link.send(peer, _paused_msg())
		link.broadcast({"t": NetProtocol.PLAYER, "slot": slot, "name": name, "connected": true})
		player_changed.emit(slot, true)
		if _auto_pause and paused and all_connected():
			set_paused(false, host_slot)
	else:
		_lobby()


## A client dropped: in a match the game pauses and waits (GDD 11), in the lobby the seat goes.
func _on_peer_left(peer: int) -> void:
	if watchers.has(peer):
		watchers.erase(peer)
		return
	var s: Dictionary = seat_of_peer(peer)
	if s.is_empty():
		return
	s["connected"] = false
	s["peer"] = -2
	var slot: int = JsonUtil.as_int(s["slot"])
	if streaming:
		# Nobody plays a replay: no pause; the seat goes when the replay ends (stream_end).
		return
	if started:
		link.broadcast({"t": NetProtocol.PLAYER, "slot": slot, "name": s["name"], "connected": false})
		player_changed.emit(slot, false)
		if not paused or paused_by == slot:
			_wait_for_all()
	else:
		seats.erase(s)
		for i: int in seats.size():
			seats[i]["slot"] = i
		# A player who leaves between the games of a series ends it: a newcomer starts afresh.
		if series != null and not series.is_over():
			series = null
		if draft != null:
			# A player left mid-draft: the draft is off and everyone goes back to the lobby.
			draft = null
			_lobby(true)
		else:
			_lobby()


func _process(delta: float) -> void:
	_ping += RealTime.step(delta)
	if _ping >= 3.0:
		_ping = 0.0
		link.broadcast({"t": NetProtocol.PING})
