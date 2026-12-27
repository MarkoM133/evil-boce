class_name PlayerState
extends RefCounted
## One slot in a match: deck, hand, energy, what it brought and what it holds.

var slot: int = 0
var team: int = 0
var name: String = ""
## Card ids, top of the deck first.
var deck: PackedStringArray = PackedStringArray()
var hand: PackedStringArray = PackedStringArray()
## Token cards made this turn (GDD 10, 2026-11-14), open to everyone. Played like cards from the hand, but they
## are not in it: they are not counted, drawn, discarded or paid as damage, and the turn's end removes them.
var tokens: PackedStringArray = PackedStringArray()
var graveyard: PackedStringArray = PackedStringArray()
var energy: int = 0
## Assist card ids in play.
var assists: PackedStringArray = PackedStringArray()
## Table combos that stay in play (GDD 10, 2026-12-26): {"combo": card id, "hero": hero id}, while every card of
## the combo is still on the table (RulesEngine._prune_table_combos).
var table_combos: Array[Dictionary] = []
## Core ids waiting to be put back on the table (see CoreState.picked_by).
var inventory: PackedStringArray = PackedStringArray()
## Stage and core card ids this player brought (placed during setup).
var stage_cards: PackedStringArray = PackedStringArray()
var core_cards: PackedStringArray = PackedStringArray()
var mulligan_done: bool = false
var surrendered: bool = false
## All the energy this player put into stages over the match, over the goal and later lost included: breaks
## a tie when both sides reach their stages in the same End phase (Marko 2026-11-04).
var energy_invested: int = 0


## Everything the player may play as a card: the hand, then the tokens.
func playable_cards() -> PackedStringArray:
	var out: PackedStringArray = hand.duplicate()
	out.append_array(tokens)
	return out


func to_dict() -> Dictionary:
	return {
		"slot": slot,
		"team": team,
		"name": name,
		"deck": Array(deck),
		"hand": Array(hand),
		"tokens": Array(tokens),
		"graveyard": Array(graveyard),
		"energy": energy,
		"assists": Array(assists),
		"table_combos": table_combos.duplicate(true),
		"inventory": Array(inventory),
		"stage_cards": Array(stage_cards),
		"core_cards": Array(core_cards),
		"mulligan_done": mulligan_done,
		"surrendered": surrendered,
		"energy_invested": energy_invested,
	}


static func from_dict(d: Dictionary) -> PlayerState:
	var p := PlayerState.new()
	p.slot = JsonUtil.as_int(d.get("slot", 0))
	p.team = JsonUtil.as_int(d.get("team", p.slot), p.slot)
	p.name = str(d.get("name", ""))
	p.deck = JsonUtil.as_strings(d.get("deck", []))
	p.hand = JsonUtil.as_strings(d.get("hand", []))
	p.tokens = JsonUtil.as_strings(d.get("tokens", []))
	p.graveyard = JsonUtil.as_strings(d.get("graveyard", []))
	p.energy = JsonUtil.as_int(d.get("energy", 0))
	p.assists = JsonUtil.as_strings(d.get("assists", []))
	for x: Variant in JsonUtil.as_array(d.get("table_combos", [])):
		p.table_combos.append(JsonUtil.as_dict(x))
	p.inventory = JsonUtil.as_strings(d.get("inventory", []))
	p.stage_cards = JsonUtil.as_strings(d.get("stage_cards", []))
	p.core_cards = JsonUtil.as_strings(d.get("core_cards", []))
	p.mulligan_done = JsonUtil.as_bool(d.get("mulligan_done", false))
	p.surrendered = JsonUtil.as_bool(d.get("surrendered", false))
	p.energy_invested = JsonUtil.as_int(d.get("energy_invested", 0))
	return p
