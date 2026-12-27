class_name CoreState
extends RefCounted
## One core token. Where it is: "field" (on a hex), "hero" (in a hero's slots), "inventory"
## (waiting for its owner to put it back) or "unplaced" (setup not done yet).

const ON_FIELD: String = "field"
const ON_HERO: String = "hero"
const IN_INVENTORY: String = "inventory"
const UNPLACED: String = "unplaced"

## Special cores (GDD 10, JO1, 2026-11-30): put on the field by a card, face up, with no card of their own. They
## take no slot and never go to the inventory: the first hero that picks one up (or activates it) uses it, and it
## is gone. Ladybug heals that hero 2 HP; Arrow ends every body swap.
const LADYBUG: String = "ladybug"
const ARROW: String = "arrow"
## Meals (GDD 10, 2026-12-26): special cores a cook's card puts on the table. Whoever touches one first eats it:
## Meat heals that hero, Spicy Curry gives it Power for the turn, Dessert lets its player draw. `cook` is the hero
## that made it, `owner` that hero's player: the cook does not eat its own meal, it serves it (RulesEngine.meal_guest).
const MEAT: String = "meat"
const CURRY: String = "curry"
const DESSERT: String = "dessert"
const MEALS: Array[String] = [MEAT, CURRY, DESSERT]

var id: String = ""
var card_id: String = ""
## Slot of the player who brought it.
var owner: int = 0
var place: String = UNPLACED
var hex: Vector2i = Vector2i.ZERO
var face_up: bool = false
## Hero holding it (place == ON_HERO).
var holder: String = ""
## Hero that picked it up when it went to the inventory; it must come back within that
## hero's range. Empty when it fell off a KO'd or ringed-out hero (anywhere on the owner's half).
var picked_by: String = ""
## LADYBUG or ARROW for a special core; "" for a core from a card.
var special: String = ""
## With MatchSettings.CORES_SPENT: what the core gives when it is spent ("pwr", "dmg", "kb", "en"), or which of
## Bochet's cores it is (MatchSettings.BOCHET_KINDS). Such a core is the game's own: it has no card and no owner
## (-1), and lies face up. "" for a core from a card.
var kind: String = ""
## One of Bochet's cores in its crystal: it lies on its hex, balls roll over it and nobody can take it, until the
## turn after the one it fell in begins.
var locked: bool = false
## The hero this core fell from in the battle being fought (it lost and the winner knocked the core off): that hero
## does not pick it up again while the battle's knockbacks fly. "" otherwise.
var fell_from: String = ""
## A core of the table a card turned into a special one (`special` says which): once that is used, the core is
## itself again and lands on a random hex.
var turned: bool = false
## The hero that cooked this meal ("" for any other core).
var cook: String = ""


func to_dict() -> Dictionary:
	var d: Dictionary = _plain_dict()
	if not special.is_empty():
		d["special"] = special
	if not kind.is_empty():
		d["kind"] = kind
	if not fell_from.is_empty():
		d["fell_from"] = fell_from
	if locked:
		d["locked"] = true
	if turned:
		d["turned"] = true
	if not cook.is_empty():
		d["cook"] = cook
	return d


func is_meal() -> bool:
	return MEALS.has(special)


## One of Bochet's cores (used once and gone; lost for good when its hero loses it).
func is_bochet() -> bool:
	return MatchSettings.BOCHET_KINDS.has(kind)


func _plain_dict() -> Dictionary:
	return {
		"id": id,
		"card": card_id,
		"owner": owner,
		"place": place,
		"hex": Hex.to_json(hex),
		"face_up": face_up,
		"holder": holder,
		"picked_by": picked_by,
	}


static func from_dict(d: Dictionary) -> CoreState:
	var c := CoreState.new()
	c.id = str(d.get("id", ""))
	c.card_id = str(d.get("card", ""))
	c.owner = JsonUtil.as_int(d.get("owner", 0))
	c.place = str(d.get("place", UNPLACED))
	c.hex = JsonUtil.as_hex(d.get("hex", null))
	c.face_up = JsonUtil.as_bool(d.get("face_up", false))
	c.holder = str(d.get("holder", ""))
	c.picked_by = str(d.get("picked_by", ""))
	c.special = str(d.get("special", ""))
	c.kind = str(d.get("kind", ""))
	c.fell_from = str(d.get("fell_from", ""))
	c.locked = JsonUtil.as_bool(d.get("locked", false))
	c.turned = JsonUtil.as_bool(d.get("turned", false))
	c.cook = str(d.get("cook", ""))
	return c
