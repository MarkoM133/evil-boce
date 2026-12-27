class_name Move
extends RefCounted
## One thing a player asks the engine to do. Pure data, so it can be logged, replayed and
## sent over the network. `data` holds the type-specific fields listed below.

## Setup: {"stage": id, "hex": [q, r]} / {"core": id, "hex": [q, r]} / {"keep": bool}
const PLACE_STAGE: String = "place_stage"
const PLACE_CORE: String = "place_core"
const MULLIGAN: String = "mulligan"
## Select phase: {"hero": id} ("" when no hero can be activated).
const SELECT: String = "select"
## Preroll: {"roll": bool} for the activated hero.
## Roll: {"dir": [x, z], "power": 0..1}; the sim does the throw. {"skip": true}: a missed roll. {"walk": [q, r]}: a walk
## in place of the throw (RulesEngine.walk_options).
const AIM: String = "aim"
## Any card round.
const PASS: String = "pass"
## {"card": id, ...targets} (step 2b).
const PLAY_CARD: String = "play_card"
## Battle: the loser takes a hit: {"target": hero id, "cards": [card ids]}. At least half the
## damage (rounded up) lands on the hero; each card from the hand (optional) takes 1 DMG instead.
const DAMAGE_TO: String = "damage_to"
## {"core": id, "hex": [q, r]} for a core from the inventory.
const RETURN_CORE: String = "return_core"
## Spent cores (MatchSettings.CORES_SPENT): the hero spends a core it carries, in place of a card:
## {"hero": id, "core": id}; counts as an action in the card round. Bochet's hand also names the ball it moves and
## where to: {"target": hero id, "hex": [q, r]}. "Another throw" is spent as the answer to the roll offer.
const SPEND_CORE: String = "spend_core"
## Mines (spent cores): a mine of that kind under that core: {"core": id, "kind": MatchSettings.MINE_KINDS}. In the
## setup_mines phase by `setup_turn`, later as the answer to a plant_mine decision.
const PLANT_MINE: String = "plant_mine"
## An optional ability of a card in play: {"hero": id, "card": id, "index": n} (index among
## that card's effects); counts as an action in the card round.
const USE_ABILITY: String = "use_ability"
## A table combo (GDD 10, 2026-12-26): {"combo": id, "hero": the hero it is for, when its cards do not say}.
const TABLE_COMBO: String = "table_combo"
## Answer to a pending "choose" decision: {"value": hero id | [q, r] | core id | card id | branch index}.
const CHOOSE: String = "choose"
## End phase, energy claim variant: where the energy left goes when the player's heroes stand on
## more than one stage it may go into: {"split": {stage id: energy}}, adding up to all of it.
const STAGE_ENERGY: String = "stage_energy"
const SURRENDER: String = "surrender"

var type: String = ""
var player: int = 0
var data: Dictionary = {}


static func make(type_: String, player_: int, data_: Dictionary = {}) -> Move:
	var m := Move.new()
	m.type = type_
	m.player = player_
	m.data = data_
	return m


func str_arg(key: String, fallback: String = "") -> String:
	return str(data.get(key, fallback)) if data.has(key) else fallback


func hex_arg(key: String) -> Vector2i:
	return JsonUtil.as_hex(data.get(key, null))


func bool_arg(key: String, fallback: bool = false) -> bool:
	return JsonUtil.as_bool(data.get(key, fallback), fallback)


func to_dict() -> Dictionary:
	var d: Dictionary = {"type": type, "player": player}
	for k: Variant in data:
		d[k] = data[k]
	return d


static func from_dict(d: Dictionary) -> Move:
	var m := Move.new()
	m.type = str(d.get("type", ""))
	m.player = JsonUtil.as_int(d.get("player", 0))
	for k: Variant in d:
		if k != "type" and k != "player":
			m.data[k] = d[k]
	return m
