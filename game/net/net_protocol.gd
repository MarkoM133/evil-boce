class_name NetProtocol
extends RefCounted
## What host and clients say to each other (docs/net.md). Every message is a Dictionary with
## "t" (type) sent as JSON over ENet; the host is the only authority and the only one that
## runs the rules engine, the physics and the bots. Clients render the state they are sent.

const VERSION: int = 1
const DEFAULT_PORT: int = 7777

# client -> host
const HELLO: String = "hello"          # {name, game_version, cards_version, net_version}
const MOVE: String = "move"            # {move: Move dict}
const PAUSE: String = "pause"          # {}
const RESUME: String = "resume"        # {}
const DECK: String = "deck"            # {deck: engine deck dict}  (lobby)
const READY: String = "ready"          # {ready: bool}            (lobby)
const DRAFT_PICK: String = "draft_pick" # {id}                      (draft: a hero or a card)
const DICE: String = "dice"            # {slot}                    (who starts: this seat threw its two balls; both ways)
const KICK: String = "kick"            # {hold: bool, deg}  (hold: my rolling ball is held; then let go, turned by deg)

# host -> client
const WELCOME: String = "welcome"      # {slot, name, players: [...], settings}
const REJECT: String = "reject"        # {reason}
const LOBBY: String = "lobby"          # {players: [{slot, name, ready, bot, connected}], settings, again}
const START: String = "start"          # {settings, players, seed, cards_version}
const STATE: String = "state"          # {state: redacted GameState dict, jump: a replay went there at once}
const REFUSED: String = "refused"      # {move: Move dict, reason}
const BALLS: String = "balls"          # {p: {hero id: [x, y, z]}}  (unreliable, during a roll)
const GLASS: String = "glass"          # {hero, ball}  (the ball has broken the glass the hero stands on: every screen shows it now)
const MINES: String = "mines"          # {core, mines: [{kind, owner}]}  (a ball has set them off: every screen shows them now)
const BLADE: String = "blade"          # {id, ball, card, dmg}  (a ball has run into a hidden blade: every screen shows it now)
const SPEED: String = "speed"          # {speed: 0 paused, 1, 2, 4}  (a replay watched together: the host's clock)
const ROLL: String = "roll"            # {outcome: RollOutcome dict}  (after a roll, for the paths)
const PAUSED: String = "paused"        # {by: slot, name}
const RESUMED: String = "resumed"      # {}
const PLAYER: String = "player"        # {slot, name, connected}  (someone came or went)
const OVER: String = "over"            # {summary, record: the full MatchRecord, nothing is hidden now}
const PING: String = "ping"            # {} every few seconds, so a dead link shows up
const CLOCK: String = "clock"          # {clocks: {slot: seconds left}}  (the move timer restarted for someone)
const DRAFT: String = "draft"          # {draft: DraftState dict}  (the draft moved on)

const PLACEHOLDER_CARD: String = "?"
## Packets longer than this go out gzipped, behind a 0x01 byte (JSON always starts with "{").
const COMPRESS_OVER: int = 8192
const COMPRESSED: int = 1


static func encode(msg: Dictionary) -> PackedByteArray:
	var raw: PackedByteArray = JSON.stringify(msg).to_utf8_buffer()
	if raw.size() <= COMPRESS_OVER:
		return raw
	var out := PackedByteArray([COMPRESSED])
	out.append_array(raw.compress(FileAccess.COMPRESSION_GZIP))
	return out


static func decode(bytes: PackedByteArray) -> Dictionary:
	if not bytes.is_empty() and bytes[0] == COMPRESSED:
		bytes = bytes.slice(1).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	return JsonUtil.as_dict(JSON.parse_string(bytes.get_string_from_utf8()))


## RulesEngine.sees_aims on a state dict: the seat played the card this turn and no seat of another team did.
static func _sees_aims(d: Dictionary, players: Dictionary, slot: int) -> bool:
	var peek: Array = JsonUtil.as_array(d.get("aim_peek", []))
	var teams: Dictionary[int, int] = {}
	for key: Variant in players:
		var p: Dictionary = JsonUtil.as_dict(players[key])
		var sl: int = JsonUtil.as_int(p.get("slot", -1))
		teams[sl] = JsonUtil.as_int(p.get("team", sl), sl)
	var mine: bool = false
	for x: Variant in peek:
		var who: int = JsonUtil.as_int(x)
		if who == slot:
			mine = true
		elif teams.get(who, who) != teams.get(slot, slot):
			return false
	return mine


## The state as player `slot` may see it (GDD 11: of the opponent you see hand size, energy,
## deck size and the graveyard; aims are secret; face-down cores stay unknown).
## `catalog` gives a hidden core's family, so its back still shows (the other side sees it too).
static func redact(state_dict: Dictionary, slot: int, catalog: CardCatalog = null) -> Dictionary:
	var d: Dictionary = state_dict.duplicate(true)
	var players: Dictionary = JsonUtil.as_dict(d.get("players", {}))
	for key: Variant in players:
		var p: Dictionary = JsonUtil.as_dict(players[key])
		var other: bool = JsonUtil.as_int(p.get("slot", -1)) != slot
		# Nobody sees the order of a deck; the opponent's hand is just a count.
		p["deck"] = _blank(JsonUtil.as_array(p.get("deck", [])).size())
		if other:
			p["hand"] = _blank(JsonUtil.as_array(p.get("hand", [])).size())
		players[key] = p
	d["players"] = players
	var aims: Dictionary = JsonUtil.as_dict(d.get("aims", {}))
	# A seat that sees the others' aims this turn (GDD 10, JO1) gets them; everyone else only its own.
	var sees: bool = _sees_aims(d, players, slot)
	for key: Variant in aims:
		if str(key).to_int() != slot and not sees:
			aims[key] = {}
	d["aims"] = aims
	# Start: the others' hero and Roll / Stay stay secret until everyone has picked (GDD 8);
	# then the engine moves on to Preroll and everything shows.
	if str(d.get("phase", "")) == GameState.PHASE_START:
		for field: String in ["active", "choices"]:
			var picks: Dictionary = JsonUtil.as_dict(d.get(field, {}))
			for key: Variant in picks.keys():
				if str(key).to_int() != slot:
					picks.erase(key)
			d[field] = picks
	var cores: Dictionary = JsonUtil.as_dict(d.get("cores", {}))
	for key: Variant in cores:
		var c: Dictionary = JsonUtil.as_dict(cores[key])
		# Hidden from everyone but its owner (online playtest 2026-11-07: the guest saw its own cores as
		# "Core · ?"); the others get "?" + its family ("?Power"), so its back shows on their table too.
		if not JsonUtil.as_bool(c.get("face_up", false)) and str(c.get("place", "")) != CoreState.ON_HERO \
				and JsonUtil.as_int(c.get("owner", -1), -1) != slot:
			var card: CardDef = catalog.get_card(str(c.get("card", ""))) if catalog != null else null
			c["card"] = PLACEHOLDER_CARD + (card.core_family() if card != null else "")
			cores[key] = c
	d["cores"] = cores
	# A mine is a secret of its owner and of whoever looked under its core (Observation Haki): the others learn only that it lies somewhere (its id and whose
	# it is), not under which core nor of what kind.
	var sees_mines: bool = _sees_mines(state_dict, slot, catalog)
	var mines: Array = JsonUtil.as_array(d.get("mines", []))
	for i: int in mines.size():
		var mine: Dictionary = JsonUtil.as_dict(mines[i])
		if not sees_mines and not RulesEngine.mine_known(mine, slot) and not JsonUtil.as_bool(mine.get("shown", false)):
			mines[i] = {"id": mine.get("id", ""), "owner": mine.get("owner", -1), "shown": false}
	d["mines"] = mines
	# A hidden blade or mark: the others learn that it lies somewhere and which card of which hero put it there (they saw
	# that card do it), not where.
	d["hidden"] = JsonUtil.as_array(d.get("hidden", [])).map(func(v: Variant) -> Dictionary:
		var x: Dictionary = JsonUtil.as_dict(v)
		return x if JsonUtil.as_int(x.get("owner", -1), -1) == slot else {"id": x.get("id", ""), "kind": x.get("kind", ""), "owner": x.get("owner", -1), "hero": x.get("hero", ""), "card": x.get("card", "")})
	# Decisions of the others may list their hand (a discard): keep only that one is pending.
	var pending: Array = JsonUtil.as_array(d.get("pending", []))
	for i: int in pending.size():
		var dec: Dictionary = JsonUtil.as_dict(pending[i])
		if JsonUtil.as_int(dec.get("player", -1), -1) != slot and str(dec.get("kind", "")) == "card":
			dec["options"] = _blank(JsonUtil.as_array(dec.get("options", [])).size())
			pending[i] = dec
		# Several cards of the hand (a price, "discard any number"): not even how many could go.
		if JsonUtil.as_int(dec.get("player", -1), -1) != slot and str(dec.get("kind", "")) == "cards":
			dec["options"] = []
			dec["prompt"] = "Choosing cards"
			dec.erase("min")
			dec.erase("max")
			pending[i] = dec
		# Walls being laid: the others see them once they are confirmed, not where they could go.
		if JsonUtil.as_int(dec.get("player", -1), -1) != slot and str(dec.get("kind", "")) == "hexes":
			dec["options"] = []
			dec["prompt"] = "Placing walls"
			pending[i] = dec
		# Where a hidden thing could go says where the player's others lie: only that it is being put down.
		if JsonUtil.as_int(dec.get("player", -1), -1) != slot and str(dec.get("why", "")) == "hide":
			dec["options"] = []
			dec["prompt"] = "Hiding something on the map"
			pending[i] = dec
		# A look at cards of the deck (DIG, SCRY) is for the player who looks: the others learn only that it waits.
		if JsonUtil.as_int(dec.get("player", -1), -1) != slot and JsonUtil.as_bool(dec.get("private", false)):
			dec["options"] = _blank(JsonUtil.as_array(dec.get("options", [])).size())
			dec["cards"] = _blank(JsonUtil.as_array(dec.get("cards", [])).size())
			dec["prompt"] = "Looking at cards"
			# A search says nothing of what the deck holds, not even how many cards would do.
			if str(dec.get("why", "")) == "search":
				dec["options"] = []
				dec["cards"] = []
			dec.erase("fits")
			dec.erase("tag")
			pending[i] = dec
		# A roll offer lists cards from the hand of whoever it is for; the others see an empty
		# offer, not even how much is on it (everyone gets one, GDD 8).
		if JsonUtil.as_int(dec.get("player", -1), -1) != slot and str(dec.get("type", "")) == RulesEngine.DECISION_ROLL_OFFER:
			dec["cards"] = []
			dec["abilities"] = []
			pending[i] = dec
		if str(dec.get("type", "")) == FxRuntime.DECISION_CHOOSE:
			pending[i] = _choice_as_seen(dec, slot)
	d["pending"] = pending
	# What only its player knows (the card just drawn that may be played for less).
	d["turn_mods"] = JsonUtil.as_array(d.get("turn_mods", [])).filter(func(m: Variant) -> bool:
		var mod: Dictionary = JsonUtil.as_dict(m)
		return not JsonUtil.as_bool(mod.get("secret", false)) or JsonUtil.as_int(mod.get("player", -1), -1) == slot)
	return d


## What of a waiting choice of an effect a seat gets. The one who answers: all but the cards the others have picked to
## show, which open together (SHOW_CARD). The others: who decides, about which hero and card, and how much of the effect
## is done. The rest of what the effect remembers can name cards of a hand (the ones that answer a KO, the picks so far).
static func _choice_as_seen(dec: Dictionary, slot: int) -> Dictionary:
	var resume: Dictionary = JsonUtil.as_dict(dec.get("resume", {}))
	var ctx: Dictionary = JsonUtil.as_dict(resume.get("ctx", {}))
	resume.erase("chosen")
	if JsonUtil.as_int(dec.get("player", -1), -1) == slot:
		if ctx.get("shown") is Dictionary:
			var shown: Dictionary = ctx["shown"]
			for key: Variant in shown:
				if str(key).to_int() != slot:
					shown[key] = PLACEHOLDER_CARD
	else:
		var open: Dictionary = {}
		for key: String in ["player", "hero", "card", "stage", "battle"]:
			if ctx.has(key):
				open[key] = ctx[key]
		resume["ctx"] = open
		# "Play <card>": what is offered against a KO comes from the hand, and how much of it is a secret too.
		if str(resume.get("fx", "")).contains("KO_REACT"):
			dec["options"] = []
	dec["resume"] = resume
	return dec


## Does a card in play show this seat every mine now (SEE_MINES)?
static func _sees_mines(full: Dictionary, slot: int, catalog: CardCatalog) -> bool:
	if slot < 0 or catalog == null or JsonUtil.as_array(full.get("mines", [])).is_empty():
		return false
	return RulesEngine.new(catalog).sees_mines(GameState.from_dict(full), slot)


static func _blank(n: int) -> Array:
	var out: Array = []
	for _i: int in n:
		out.append(PLACEHOLDER_CARD)
	return out
