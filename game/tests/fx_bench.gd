extends GutTest
## What the tests of the fx language share: the fixture cards with a test's own ones on top (`cards()`), a match in the
## middle of a turn, and short ways to play, choose and fight.

var catalog: CardCatalog
var engine: RulesEngine

const ALPHA: String = "p0:TA-001"   # Red, RNG 3, {Haki}
const BRAVO: String = "p0:TA-002"   # Blue
const CHARLIE: String = "p0:TA-003" # Green
const ECHO: String = "p1:TB-001"    # Red
const FOXTROT: String = "p1:TB-002" # Cyan

const HERO: Dictionary = {"hp": 10, "dmg": 3, "pwr": 2000, "rng": 3, "kb": 2}


## The test's own cards.
func cards() -> Array:
	return []


func before_all() -> void:
	var doc: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/cards.json")))
	var list: Array = JsonUtil.as_array(doc.get("cards", []))
	list.append_array(cards())
	doc["cards"] = list
	catalog = CardCatalog.from_doc(doc)
	engine = RulesEngine.new(catalog)


func test_every_card_here_reads() -> void:
	for c: Dictionary in cards():
		var card: CardDef = catalog.get_card(str(c["id"]))
		assert_eq(card.unparsed.size(), 0, "%s: %s" % [card.id, ", ".join(card.unparsed)])
		if c.has("fx"):
			assert_gt(card.effects.size(), 0, card.id)


## The first hero activated in the middle of the map, Echo far away; player 0 to act in `phase` with energy.
func _state(phase: String = GameState.PHASE_POSTROLL, first: String = "TA-001") -> GameState:
	var settings := MatchSettings.new()
	settings.manual_setup = false
	var decks: Array = [
		{"name": "A", "heroes": [first, "TA-002", "TA-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
		{"name": "B", "heroes": ["TB-001", "TB-002", "TB-003"], "cards": {"TX-010": 40}, "stages": [], "cores": []},
	]
	var s: GameState = engine.start_match(settings, decks, 3)
	s.active = {0: "p0:" + first, 1: ECHO}
	_put(s, "p0:" + first, 8, 10)
	_put(s, ECHO, 8, 2)
	s.phase = phase
	s.to_act = 0
	s.round_over = false
	s.passed = PackedInt32Array()
	s.player(0).energy = 10
	s.player(1).energy = 10
	s.turn_snapshot.clear()
	for h: HeroState in s.heroes:
		s.turn_snapshot[h.id] = {"zone": h.zone, "hex": Hex.to_json(h.hex)}
	return s


func _put(s: GameState, id: String, col: int, row: int) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(col, row)
	return h


func _near(s: GameState, id: String, of: String, dir: int, far: int = 1) -> HeroState:
	var h: HeroState = s.hero(id)
	h.zone = HeroState.ZONE_MAP
	h.hex = s.hero(of).hex + Hex.DIRECTIONS[dir] * far
	return h


func _play(s: GameState, slot: int, card: String, hero: String = "", more: Dictionary = {}) -> String:
	s.player(slot).hand.append(card)
	s.to_act = slot
	var args: Dictionary = {"card": card}
	if not hero.is_empty():
		args["hero"] = hero
	args.merge(more)
	var err: String = engine.apply(s, Move.make(Move.PLAY_CARD, slot, args))
	if not err.is_empty():
		s.player(slot).hand.remove_at(s.player(slot).hand.find(card))
	return err


func _choose(s: GameState, slot: int, value: Variant) -> String:
	return engine.apply(s, Move.make(Move.CHOOSE, slot, {"value": value}))


func _ask(s: GameState) -> Dictionary:
	return s.pending[0] if not s.pending.is_empty() else {}


func _events(s: GameState, type: String) -> Array:
	return s.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)


## `lead` and Echo next to each other in a battle that is being fought; `also` join it. The lines that fire as a
## battle starts (a hero's own, an Assist's) have fired.
func _battle(s: GameState, also: PackedStringArray = PackedStringArray(), lead: String = ALPHA) -> void:
	_near(s, ECHO, lead, 0)
	var ids: Array = [lead, ECHO]
	var at: int = 1
	for id: String in also:
		_near(s, id, lead, at)
		ids.append(id)
		at += 1
	s.phase = GameState.PHASE_BATTLE
	s.battles = [{"heroes": ids, "resolved": false}]
	s.battle_index = 0
	s.round_over = false
	s.passed = PackedInt32Array()
	s.to_act = 0
	engine.fx.fire_phase(s, GameState.PHASE_BATTLE)
	engine.fx.fire_battle(s)


## Passes the card round and answers what the battle asks: damage on the first hero named, a choice with `pick`
## (the first option when null). `stop`: leaves the first choice unanswered, for the test to look at.
func _fight(s: GameState, pick: Variant = null, stop: bool = false) -> void:
	s.settings.knockback = "grid"
	for _i: int in 6:
		if s.phase != GameState.PHASE_BATTLE or s.round_over:
			break
		engine.apply(s, Move.make(Move.PASS, s.to_act))
	for _i: int in 40:
		if s.pending.is_empty() or s.phase != GameState.PHASE_BATTLE:
			break
		var d: Dictionary = s.pending[0]
		var who: int = JsonUtil.as_int(d.get("player", 0))
		if str(d.get("type", "")) == RulesEngine.DECISION_DAMAGE:
			assert_eq(engine.apply(s, Move.make(Move.DAMAGE_TO, who, {"target": str(JsonUtil.as_array(d.get("targets", []))[0]), "cards": []})), "")
		elif stop:
			return
		else:
			var value: Variant = pick if pick != null else (0 if str(d.get("kind", "")) == "option" else JsonUtil.as_array(d.get("options", []))[0])
			assert_eq(engine.apply(s, Move.make(Move.CHOOSE, who, {"value": value})), "")


func _stage(s: GameState, card: String, at: Vector2i, revealed: bool = true) -> StageState:
	var st := StageState.new()
	st.id = "stage:%s" % card
	st.card_id = card
	st.owner = 0
	st.placed = true
	st.revealed = revealed
	st.center = at
	s.stages.append(st)
	return st


func _stronger(s: GameState, id: String, by: int = 5000) -> void:
	var h: HeroState = s.hero(id)
	h.add_bonus(h.phase_bonus, "pwr", by)


func _triggered(s: GameState, card: String) -> bool:
	return _events(s, "triggered").any(func(e: Dictionary) -> bool: return str(e.get("card", "")) == card)


## How many times that card said it answered something.
func _told(s: GameState, card: String) -> int:
	return _events(s, "triggered").filter(func(e: Dictionary) -> bool: return str(e.get("card", "")) == card).size()


# --- Conditions -------------------------------------------------------------------------------------


func _hand(s: GameState, slot: int, cards: Array) -> void:
	s.player(slot).hand = PackedStringArray(cards)
