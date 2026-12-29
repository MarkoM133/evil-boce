class_name WallState
extends RefCounted
## A wall put down by a card: one or more hexes that block movement and knockback.

var id: String = ""
var hexes: Array[Vector2i] = []
## The turn at whose end the wall goes (-1: it stays for the match). A Soft Wall's own wall lasts the turn.
var until_turn: int = -1
## What it is made of, for the table to draw: "" stone, "line" the flames a player laid hex by hex (WALL_LINE).
var kind: String = ""


func covers(a: Vector2i) -> bool:
	return hexes.has(a)


func to_dict() -> Dictionary:
	var list: Array = []
	for a: Vector2i in hexes:
		list.append(Hex.to_json(a))
	var d: Dictionary = {"id": id, "hexes": list}
	if until_turn >= 0:
		d["until"] = until_turn
	if not kind.is_empty():
		d["kind"] = kind
	return d


static func from_dict(d: Dictionary) -> WallState:
	var w := WallState.new()
	w.id = str(d.get("id", ""))
	w.until_turn = JsonUtil.as_int(d.get("until", -1), -1)
	w.kind = str(d.get("kind", ""))
	for v: Variant in JsonUtil.as_array(d.get("hexes", [])):
		w.hexes.append(JsonUtil.as_hex(v))
	return w
