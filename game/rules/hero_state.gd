class_name HeroState
extends RefCounted
## One hero in a match. Stats come from the card (or the top evolution) plus equipment and
## temporary bonuses, see RulesEngine.stat().

const ZONE_STRIP: String = "strip"
const ZONE_MAP: String = "map"
const ZONE_KO: String = "ko"
## Hidden inside its player's companion (GDD 10, 2026-11-21): off the table, as if not there.
const ZONE_SHELTER: String = "shelter"

var id: String = ""
var owner: int = 0
var card_id: String = ""
## Covers 7 hexes (WT 4+); set from the card when the hero is created.
var big: bool = false
var zone: String = ZONE_STRIP
## Centre hex while on the map.
var hex: Vector2i = Vector2i.ZERO
var hp: int = 0
## Core ids held (up to MatchSettings.core_slots).
var cores: PackedStringArray = PackedStringArray()
## Equipment card ids in play on this hero.
var equipment: PackedStringArray = PackedStringArray()
## Evolution card ids, level 1 first.
var evolutions: PackedStringArray = PackedStringArray()
## A temporary evolution on top of whatever level the hero has ("" = none), and the turn at whose end it
## goes (GDD 10, 2026-11-15). Not a level: `evolutions` stays what it was under it.
var temp_evo: String = ""
var temp_until: int = 0
## Status name -> turns left (-1 = until removed).
var statuses: Dictionary[String, int] = {}
## Who put each status on: status name -> player slot (CLEANSE takes off only what an opponent put on).
var status_from: Dictionary[String, int] = {}
## The hero whose card holds this one still ("stun … or until X is KO'd or ringed out"); "" when nobody.
var stun_by: String = ""
## Stat bonuses that end with the phase / with the turn: {"pwr": 2000, ...}.
var phase_bonus: Dictionary[String, int] = {}
var turn_bonus: Dictionary[String, int] = {}
## Swap bodies (GDD 10, JO1, 2026-11-30): the hero it swapped with, the card whose HP, DMG, Power, Range and
## Knockback it has meanwhile, and that body's weight. "" / 0 while it is in its own body.
var swap_with: String = ""
var body_card: String = ""
var body_wt: int = 0
## Turns this hero has been locked in a tied battle (0 = free).
var tie_turns: int = 0
## Ids of the heroes it is locked with.
var locked_with: PackedStringArray = PackedStringArray()
## What it did and went through in this match (2026-12-28): HP its DMG took off other heroes, HP it lost, paid ones
## too. A KO and coming back leave them as they are. `taken_turn`: the DMG it took this turn.
var dealt: int = 0
var lost: int = 0
var taken_turn: int = 0
## Tags it got for as long as it is not KO'd (GAIN_TAG … KEEP), and Equipment handed to it (HAND_OVER), which it wears
## whatever its card says.
var kept_tags: PackedStringArray = PackedStringArray()
var handed: PackedStringArray = PackedStringArray()
## The card of the hero it is a copy of ("" for none), that hero's weight, and the only tags it has meanwhile (BECOME_KOED).
var copy_card: String = ""
var copy_wt: int = 0
var copy_tags: PackedStringArray = PackedStringArray()


func is_on_map() -> bool:
	return zone == ZONE_MAP


func is_ko() -> bool:
	return zone == ZONE_KO


func is_hidden() -> bool:
	return zone == ZONE_SHELTER


func has_status(name: String) -> bool:
	return statuses.has(name)


func add_bonus(target: Dictionary[String, int], stat: String, amount: int) -> void:
	target[stat] = target.get(stat, 0) + amount


func to_dict() -> Dictionary:
	var d: Dictionary = _plain_dict()
	if not status_from.is_empty():
		d["status_from"] = status_from.duplicate()
	if not swap_with.is_empty():
		d["swap_with"] = swap_with
		d["body_card"] = body_card
		d["body_wt"] = body_wt
	if dealt != 0:
		d["dealt"] = dealt
	if lost != 0:
		d["lost"] = lost
	if taken_turn != 0:
		d["taken_turn"] = taken_turn
	if not kept_tags.is_empty():
		d["kept_tags"] = Array(kept_tags)
	if not handed.is_empty():
		d["handed"] = Array(handed)
	if not copy_card.is_empty():
		d["copy_card"] = copy_card
		d["copy_wt"] = copy_wt
		d["copy_tags"] = Array(copy_tags)
	return d


func _plain_dict() -> Dictionary:
	return {
		"id": id,
		"owner": owner,
		"card": card_id,
		"big": big,
		"zone": zone,
		"hex": Hex.to_json(hex),
		"hp": hp,
		"cores": Array(cores),
		"equipment": Array(equipment),
		"evolutions": Array(evolutions),
		"temp_evo": temp_evo,
		"temp_until": temp_until,
		"statuses": statuses.duplicate(),
		"stun_by": stun_by,
		"phase_bonus": phase_bonus.duplicate(),
		"turn_bonus": turn_bonus.duplicate(),
		"tie_turns": tie_turns,
		"locked_with": Array(locked_with),
	}


static func _int_dict(v: Variant, fallback: int) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	var d: Dictionary = JsonUtil.as_dict(v)
	for k: Variant in d:
		out[str(k)] = JsonUtil.as_int(d[k], fallback)
	return out


static func from_dict(d: Dictionary) -> HeroState:
	var h := HeroState.new()
	h.id = str(d.get("id", ""))
	h.owner = JsonUtil.as_int(d.get("owner", 0))
	h.card_id = str(d.get("card", ""))
	h.big = JsonUtil.as_bool(d.get("big", false))
	h.zone = str(d.get("zone", ZONE_STRIP))
	h.hex = JsonUtil.as_hex(d.get("hex", null))
	h.hp = JsonUtil.as_int(d.get("hp", 0))
	h.cores = JsonUtil.as_strings(d.get("cores", []))
	h.equipment = JsonUtil.as_strings(d.get("equipment", []))
	h.evolutions = JsonUtil.as_strings(d.get("evolutions", []))
	h.temp_evo = str(d.get("temp_evo", ""))
	h.temp_until = JsonUtil.as_int(d.get("temp_until", 0))
	h.statuses = _int_dict(d.get("statuses", {}), -1)
	h.stun_by = str(d.get("stun_by", ""))
	h.phase_bonus = _int_dict(d.get("phase_bonus", {}), 0)
	h.turn_bonus = _int_dict(d.get("turn_bonus", {}), 0)
	h.tie_turns = JsonUtil.as_int(d.get("tie_turns", 0))
	h.locked_with = JsonUtil.as_strings(d.get("locked_with", []))
	h.status_from = _int_dict(d.get("status_from", {}), -1)
	h.swap_with = str(d.get("swap_with", ""))
	h.body_card = str(d.get("body_card", ""))
	h.body_wt = JsonUtil.as_int(d.get("body_wt", 0))
	h.dealt = JsonUtil.as_int(d.get("dealt", 0))
	h.lost = JsonUtil.as_int(d.get("lost", 0))
	h.taken_turn = JsonUtil.as_int(d.get("taken_turn", 0))
	h.kept_tags = JsonUtil.as_strings(d.get("kept_tags", []))
	h.handed = JsonUtil.as_strings(d.get("handed", []))
	h.copy_card = str(d.get("copy_card", ""))
	h.copy_wt = JsonUtil.as_int(d.get("copy_wt", 0))
	h.copy_tags = JsonUtil.as_strings(d.get("copy_tags", []))
	return h
