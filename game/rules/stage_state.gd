class_name StageState
extends RefCounted
## One stage tile: 7 hexes around `center`, face down until a ball stops on it.

var id: String = ""
var card_id: String = ""
var owner: int = 0
var placed: bool = false
var center: Vector2i = Vector2i.ZERO
var revealed: bool = false
## Slot that claimed it, or -1.
var claimed_by: int = -1
## The heroes of the claiming side that stood on it when it was claimed (their logos fly on its flag);
## empty when none did (a claim held back and made later).
var claimed_heroes: PackedStringArray = PackedStringArray()
## The activated hero that chose Stay on this stage last turn, and that turn: a second Stay in
## a row by the same hero claims it (GDD 6).
var stay_hero: String = ""
var stay_turn: int = -1
## After a claim the terrain lingers through this turn, then goes.
var terrain_until_turn: int = -1
## Wind stages: the direction drawn when the stage was revealed (a Hex.DIRECTIONS index), -1 before.
var wind_dir: int = -1
## A terrain a card put on the stage in place of its own ("Fire"); "" while it has its own.
var terrain_override: String = ""
## The last turn that terrain lasts ("until the end of the next turn", DQ2); -1: for as long as the stage keeps one.
var terrain_override_until: int = -1
## The last turn the stage is locked (LOCK_STAGE, DQ2: heroes on it can't Roll, can't be in a battle, and no Energy
## goes into it); -1 when it is not.
var locked_until: int = -1
## The team whose card cursed the stage for the rest of the match (no Battle Phase cards for the other teams'
## heroes standing on it); -1 when none.
var cursed_by: int = -1
## The energy claim variant (MatchSettings.CLAIM_ENERGY): slot -> energy that player has put in.
var progress: Dictionary[int, int] = {}
## A Mirror stage is a sheet of glass (GDD 6, Marko 2026-12-26). The hero that stands on it: the first to stop there;
## "" while nobody has.
var glass_hero: String = ""
## The turn whose End phase the glass gives way in by itself; -1 while nobody stands on it.
var glass_until: int = -1
## It is gone: the stage is plain ground from now on.
var glass_broken: bool = false
## Slot -> the energy that waits in the glass: it goes into the stage when the glass gives way by itself and is lost
## when it breaks before that.
var glass_energy: Dictionary[int, int] = {}


func footprint() -> Array[Vector2i]:
	return Hex.spiral(center, 1)


func covers(a: Vector2i) -> bool:
	return placed and Hex.distance(a, center) <= 1


func is_claimed() -> bool:
	return claimed_by >= 0


## Energy `slot` has put into this stage (the energy claim variant).
func progress_of(slot: int) -> int:
	return progress.get(slot, 0)


## Energy of `slot` that waits in the glass.
func glass_energy_of(slot: int) -> int:
	return glass_energy.get(slot, 0)


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"id": id,
		"card": card_id,
		"owner": owner,
		"placed": placed,
		"center": Hex.to_json(center),
		"revealed": revealed,
		"claimed_by": claimed_by,
		"claimed_heroes": Array(claimed_heroes),
		"stay_hero": stay_hero,
		"stay_turn": stay_turn,
		"terrain_until_turn": terrain_until_turn,
		"wind_dir": wind_dir,
		"terrain_override": terrain_override,
		"terrain_override_until": terrain_override_until,
		"locked_until": locked_until,
		"cursed_by": cursed_by,
		"progress": _slots_dict(progress),
	}
	if not glass_hero.is_empty() or glass_broken:
		out["glass"] = {"hero": glass_hero, "until": glass_until, "broken": glass_broken, "energy": _slots_dict(glass_energy)}
	return out


static func _slots_dict(of: Dictionary[int, int]) -> Dictionary:
	var out: Dictionary = {}
	for slot: int in of:
		out[str(slot)] = of[slot]
	return out


static func from_dict(d: Dictionary) -> StageState:
	var s := StageState.new()
	s.id = str(d.get("id", ""))
	s.card_id = str(d.get("card", ""))
	s.owner = JsonUtil.as_int(d.get("owner", 0))
	s.placed = JsonUtil.as_bool(d.get("placed", false))
	s.center = JsonUtil.as_hex(d.get("center", null))
	s.revealed = JsonUtil.as_bool(d.get("revealed", false))
	s.wind_dir = JsonUtil.as_int(d.get("wind_dir", -1), -1)
	s.terrain_override = str(d.get("terrain_override", ""))
	s.terrain_override_until = JsonUtil.as_int(d.get("terrain_override_until", -1), -1)
	s.locked_until = JsonUtil.as_int(d.get("locked_until", -1), -1)
	s.cursed_by = JsonUtil.as_int(d.get("cursed_by", -1), -1)
	s.claimed_by = JsonUtil.as_int(d.get("claimed_by", -1), -1)
	s.claimed_heroes = JsonUtil.as_strings(d.get("claimed_heroes", []))
	s.stay_hero = str(d.get("stay_hero", ""))
	s.stay_turn = JsonUtil.as_int(d.get("stay_turn", -1), -1)
	s.terrain_until_turn = JsonUtil.as_int(d.get("terrain_until_turn", -1), -1)
	var pr: Dictionary = JsonUtil.as_dict(d.get("progress", {}))
	for k: Variant in pr:
		s.progress[str(k).to_int()] = JsonUtil.as_int(pr[k])
	var glass: Dictionary = JsonUtil.as_dict(d.get("glass", {}))
	s.glass_hero = str(glass.get("hero", ""))
	s.glass_until = JsonUtil.as_int(glass.get("until", -1), -1)
	s.glass_broken = JsonUtil.as_bool(glass.get("broken", false))
	var waits: Dictionary = JsonUtil.as_dict(glass.get("energy", {}))
	for k: Variant in waits:
		s.glass_energy[str(k).to_int()] = JsonUtil.as_int(waits[k])
	return s
