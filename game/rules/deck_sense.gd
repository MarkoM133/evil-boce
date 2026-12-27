class_name DeckSense
extends RefCounted
## Which cards belong together in a deck the game builds itself (Marko 2026-12-27: "it puts in cards that make no
## sense"). The first tag rule says what a deck MAY hold; this says what is worth holding with these three heroes:
## a card whose fx asks for tags, heroes or card types counts only as far as the deck has them. Nothing here names a
## card: it all comes from the fx lines, the tags and the costs, so a new set needs no change.
## The web app's Random fill has the same rules and numbers (js/deck-sense.js); change both together.
## DeckCode.random_deck and fill_deck use it; a deck a player builds is never judged by it.

## How many cards of a tag (or a type) in the deck make a line that asks for them worth having.
const NEED: Dictionary[String, int] = {"GRAVE": 8, "DIG": 8, "COST": 6, "TAG": 6, "NEXT_CARD": 3, "MELT": 4, "TRAIT_EQUIPPED": 4}
const NEED_OTHER: int = 5
const NEED_EQUIPMENT: int = 6
const NEED_EVOLUTION: int = 5
## Below this share of working lines a card is left out.
const FIT_MIN: float = 0.5
## A line that asks for cards the deck has fewer of than this share of its need does nothing.
const SHARE_MIN: float = 0.6
## Most copies, all cards together, in a deck of 40 (other sizes in proportion).
const CAPS: Dictionary[String, int] = {"Equipment": 8, "Assist": 6, "Evolution": 6, "general": 6, "costly": 5}
const COSTLY: int = 5
## Actions that fight in the Battle phase a deck of 40 looks for before the rest.
const FIGHTERS: int = 18
const ROUNDS: int = 6

var catalog: CardCatalog
var heroes: Array[CardDef] = []
var cards: Dictionary = {}
var size: int = 40
var rng: RandomNumberGenerator
var _deckable: Array[CardDef] = []
## Card id -> the heroes (ids) that take it, each with the Evolutions one of which it waits for ([] = none).
var _owners: Dictionary[String, Dictionary] = {}
var _banned: Dictionary[String, bool] = {}
## fit(…, true) by card id, good until the deck or the banned cards change.
var _hoped: Dictionary[String, float] = {}
static var _braces: RegEx
## _taken_by of the catalog last used: the tag rule walks the whole catalog for each card.
static var _taken: Dictionary[String, Dictionary] = {}
static var _taken_of: int = 0
## Card id -> the heroes its first tag names, and the combos it is part of.
static var _named: Dictionary[String, PackedStringArray] = {}
static var _combos: Dictionary[String, Array] = {}
## What the heroes could still take of a tag, type or name; good until a card is banned.
var _could: Dictionary[String, int] = {}


func _init(p_catalog: CardCatalog, p_heroes: Array[CardDef], p_cards: Dictionary, p_size: int,
		p_rng: RandomNumberGenerator) -> void:
	catalog = p_catalog
	heroes = p_heroes
	cards = p_cards
	size = p_size
	rng = p_rng
	for t: String in DeckCode.DECK_TYPES:
		_deckable.append_array(catalog.of_type(t))
	if _taken_of != catalog.get_instance_id():
		_taken_of = catalog.get_instance_id()
		_taken.clear()
		_named.clear()
		_combos.clear()
		for c: CardDef in _deckable:
			_named[c.id] = JsonUtil.as_strings(FirstTag.kind_of(catalog, c).get("heroes", []))
		for k: CardDef in catalog.of_type("Combo"):
			for id: String in k.ingredients:
				if not _combos.has(id):
					_combos[id] = []
				if not _combos[id].has(k):
					_combos[id].append(k)
	for h: CardDef in heroes:
		if not _taken.has(h.id):
			_taken[h.id] = _taken_by(h)
		var mine: Dictionary = _taken[h.id]
		for id: Variant in mine:
			if not _owners.has(str(id)):
				_owners[str(id)] = {}
			_owners[str(id)][h.id] = mine[id]


func _taken_by(h: CardDef) -> Dictionary:
	var out: Dictionary = {}
	var only: Array[CardDef] = [h]
	var evolutions: Array[CardDef] = catalog.of_type("Evolution").filter(func(e: CardDef) -> bool: return e.hero == h.name)
	for c: CardDef in _deckable:
		# The quick no: another colour, and nothing of the hero opens it.
		if c.type != "Evolution" and not c.plays_for_color(h.color) and not FirstTag.any_color(h, c) \
				and not evolutions.any(func(e: CardDef) -> bool: return FirstTag.any_color(e, c)):
			continue
		var v: Dictionary = FirstTag.deck_verdict(catalog, c, only)
		if JsonUtil.as_bool(v["ok"]):
			out[c.id] = []
			continue
		# Only an Evolution opens cards here. A card that hands out a tag ("Your Heroes gain {X}") would let the whole
		# pool of that tag into a deck whose heroes have nothing to do with it.
		var evos: Array = Array(JsonUtil.as_strings(v.get("needs", []))).filter(func(id: String) -> bool:
			return catalog.get_card(id).type == "Evolution")
		if not evos.is_empty():
			out[c.id] = evos
	return out


## Fills `cards` up to `size`; the copies already there stay. Short when what makes sense runs out.
func fill() -> void:
	var fixed: Dictionary = cards.duplicate()
	for i: int in ROUNDS:
		while total() < size:
			var c: CardDef = _draw(true)
			var most: int = _most(c) if c != null else 0
			if c == null:
				c = _draw(false)
				if c == null:
					break
				most = DeckCode.LIMITS[c.type]
			var room: int = mini(most - count(c.id), size - total())
			cards[c.id] = count(c.id) + mini(_copies(c), room)
			_hoped.clear()
		var out: Array[CardDef] = _misfits(fixed)
		if out.is_empty() or i == ROUNDS - 1:
			return
		for c: CardDef in out:
			_banned[c.id] = true
			cards.erase(c.id)
		_hoped.clear()
		_could.clear()


## How many cards that make sense these heroes could put in a deck.
func capacity() -> int:
	var n: int = 0
	var general: int = 0
	for c: CardDef in _deckable:
		if _owners.has(c.id) and fit(c, true) >= FIT_MIN:
			if _is_general(c):
				general += DeckCode.LIMITS[c.type]
			else:
				n += DeckCode.LIMITS[c.type]
	return n + mini(general, _cap("general"))


func count(id: String) -> int:
	return JsonUtil.as_int(cards.get(id, 0))


func total() -> int:
	var n: int = 0
	for id: Variant in cards:
		n += count(str(id))
	return n


## The share of the card's lines that do something with these heroes and this deck (0..1). `hope`: while the deck is
## being filled, what the heroes could still take counts too.
func fit(c: CardDef, hope: bool) -> float:
	if not hope:
		return _fit(c, false)
	if not _hoped.has(c.id):
		_hoped[c.id] = _fit(c, true)
	return _hoped[c.id]


func _fit(c: CardDef, hope: bool) -> float:
	var sum: float = 0.0
	var lines: int = 0
	if not c.bonus.is_empty():
		sum += 1.0
		lines += 1
	for line: String in c.fx.split("\n", false):
		var s: float = _line(c, line, hope)
		# "Play this card only if …" that the deck cannot count on: the rest of the card never happens.
		if line.contains("REQUIRE") and s < 0.9 and s >= 0.0:
			return 0.0
		if s >= 0.0:
			sum += s
			lines += 1
	return sum / lines if lines > 0 else 1.0


## One fx line: 0 (nothing to work with) .. 1, or -1 for a line that says nothing about the deck.
func _line(c: CardDef, line: String, hope: bool) -> float:
	var words: PackedStringArray = line.replace(":", " ").replace(";", " ").split(" ", false)
	if words.has("OWN_COST") or words.has("MIN_COST") or words.has("PERMANENT") or words.has("BAN_TAG") or line.strip_edges().ends_with(":"):
		return -1.0
	if words.has("GAIN_TAG"):
		return 0.0
	if words.has("BONUS") and c.color == "None" and not _has_bonus_color(c):
		# "Instead" swaps a line that works anyway for a better one.
		return -1.0 if words.has("INSTEAD") else 0.0
	if words.has("OPP_TAG"):
		return 0.25
	if words.has("OPP_EQUIPPED") or words.has("OPP_PLAYED") or words.has("REMOVE_EQUIP") \
			or (words.has("NEGATE_LAST") and line.contains("{")):
		return 0.5
	if words.has("COST") and words.has("ME"):
		if words.has("EQUIPMENT"):
			return _share(_count_type("Equipment", c, hope), NEED_EQUIPMENT)
		if words.has("EVOLUTION"):
			return _share(_count_type("Evolution", c, hope), NEED_EVOLUTION)
		if words.has("COMBO"):
			return _share(_combos_ready(hope), 2)
	if words.has("KEEP_TOKENS") or words.has("TOKEN") or (words.has("COST") and words.has("OPP")):
		return 1.0
	if _braces == null:
		_braces = RegEx.create_from_string("(\\w+) \\{([^}]+)\\}(?: (\\d+))?")
	var worst: float = 1.0
	# "{A} {B}" after one word is "A or B": they count together.
	var together: int = 0
	var need: int = 0
	var rest: String = line.replace("} {", "|")
	for m: RegExMatch in _braces.search_all(rest):
		var word: String = m.get_string(1)
		for tag: String in m.get_string(2).split("|"):
			if ["WITH", "FOR", "FROM", "ALLIES", "STOP_MOVES", "EQUIP_OTHER"].has(word):
				var want: int = maxi(1, m.get_string(3).to_int()) if word == "ALLIES" else (2 if word == "EQUIP_OTHER" else 1)
				worst = minf(worst, 1.0 if _heroes_with(tag, hope) >= want else 0.0)
			elif _card_named(tag):
				worst = minf(worst, 1.0 if _count_named(tag, hope) > 0 else 0.0)
			else:
				together += _count_tag(tag, c, hope)
				need = maxi(need, JsonUtil.as_int(NEED.get(word, NEED_OTHER)))
	return minf(worst, _share(together, need)) if need > 0 else worst


func _share(have: int, need: int) -> float:
	var s: float = clampf(float(have) / (need * _scale()), 0.0, 1.0)
	return s if s >= SHARE_MIN else 0.0


func _scale() -> float:
	return size / 40.0


func _cap(what: String) -> int:
	return maxi(2, roundi(CAPS[what] * _scale()))


## Copies of cards like that: in the deck, and (hoping) half of those the heroes could still take.
func _count_where(what: String, ok: Callable, hope: bool) -> int:
	var n: int = 0
	for id: Variant in cards:
		var c: CardDef = catalog.get_card(str(id))
		if c != null and JsonUtil.as_bool(ok.call(c)):
			n += count(c.id)
	if not hope:
		return n
	if not _could.has(what):
		var could: int = 0
		for id: String in _owners:
			var c: CardDef = catalog.get_card(id)
			if not _banned.has(id) and JsonUtil.as_bool(ok.call(c)):
				could += DeckCode.LIMITS[c.type]
		_could[what] = could
	return maxi(n, _could[what] / 2)


func _count_tag(tag: String, but: CardDef, hope: bool) -> int:
	return _count_where("tag %s but %s" % [tag, but.id], func(c: CardDef) -> bool: return c.id != but.id and c.has_trait(tag), hope)


func _count_type(type: String, but: CardDef, hope: bool) -> int:
	return _count_where("type %s but %s" % [type, but.id], func(c: CardDef) -> bool: return c.id != but.id and c.type == type, hope)


func _count_named(name: String, hope: bool) -> int:
	return _count_where("name " + name, func(c: CardDef) -> bool: return c.name == name, hope)


func _card_named(name: String) -> bool:
	return _deckable.any(func(c: CardDef) -> bool: return c.name == name)


## Heroes called that, or carrying the tag on their card or on an Evolution of theirs in the deck.
func _heroes_with(tag: String, hope: bool) -> int:
	var n: int = 0
	for h: CardDef in heroes:
		if FirstTag.aliases_of(h).has(FirstTag.norm(tag)) or h.has_trait(tag) or catalog.of_type("Evolution").any(func(e: CardDef) -> bool:
				return e.hero == h.name and e.has_trait(tag) and (hope or count(e.id) > 0)):
			n += 1
	return n


func _combos_ready(hope: bool) -> int:
	var n: int = 0
	for k: CardDef in catalog.of_type("Combo"):
		if Array(k.ingredients).all(func(id: String) -> bool: return count(id) > 0 or (hope and _owners.has(id) and not _banned.has(id))):
			n += 1
	return n


func _is_general(c: CardDef) -> bool:
	return not c.traits.is_empty() and FirstTag.norm(c.traits[0]) == FirstTag.GENERAL


func _has_bonus_color(c: CardDef) -> bool:
	return heroes.any(func(h: CardDef) -> bool: return c.bonus_colors.has(h.color) and _needs(c, h) != null)


func _fights(c: CardDef) -> bool:
	return c.type == "Action" and (not c.bonus.is_empty() or not c.effects_when("BATTLE").is_empty())


func _open_for(c: CardDef, h: CardDef) -> bool:
	var needs: Variant = _needs(c, h)
	if needs == null:
		return false
	var list: Array = needs
	return list.is_empty() or list.any(func(id: String) -> bool: return count(id) > 0)


## The next card: for the hero the deck has least for, now and then one anybody can use. Null when none is left.
func _draw(caps: bool) -> CardDef:
	var order: Array[CardDef] = heroes.duplicate()
	var load_of: Dictionary[String, float] = {}
	for h: CardDef in heroes:
		load_of[h.id] = rng.randf()
	var used: Dictionary[String, int] = {}
	var fighters: int = 0
	var wanted: Dictionary[String, bool] = {}
	for key: Variant in cards:
		var c: CardDef = catalog.get_card(str(key))
		if c == null:
			continue
		var n: int = count(c.id)
		used[c.type] = JsonUtil.as_int(used.get(c.type, 0)) + n
		if _is_general(c):
			used["general"] = JsonUtil.as_int(used.get("general", 0)) + n
		if c.cost >= COSTLY:
			used["costly"] = JsonUtil.as_int(used.get("costly", 0)) + n
		if _fights(c):
			fighters += n
		var mine: Array = heroes.filter(func(h: CardDef) -> bool: return _open_for(c, h))
		if not _is_general(c):
			for h: CardDef in mine:
				load_of[h.id] += float(n) / mine.size()
		for t: String in _tags_asked(c):
			wanted[t] = true
	order.sort_custom(func(a: CardDef, b: CardDef) -> bool: return load_of[a.id] < load_of[b.id])
	var general: bool = rng.randf() < 0.12
	for pass_: int in 2:
		for h: CardDef in order:
			var from: Array[CardDef] = []
			var weights: Array[float] = []
			var sum: float = 0.0
			for c: CardDef in _deckable:
				if _banned.has(c.id) or count(c.id) >= (_most(c) if caps else DeckCode.LIMITS[c.type]) or _is_general(c) != general or not _open_for(c, h):
					continue
				if caps and ((CAPS.has(c.type) and JsonUtil.as_int(used.get(c.type, 0)) >= _cap(c.type)) \
						or (_is_general(c) and JsonUtil.as_int(used.get("general", 0)) >= _cap("general")) \
						or (c.cost >= COSTLY and JsonUtil.as_int(used.get("costly", 0)) >= _cap("costly"))):
					continue
				var w: float = _weight(c, h, wanted, fighters)
				if w > 0.0:
					from.append(c)
					weights.append(w)
					sum += w
			var at: float = rng.randf() * sum
			for i: int in from.size():
				at -= weights[i]
				if at <= 0.0 or i == from.size() - 1:
					return from[i]
		general = not general
	return null


func _weight(c: CardDef, h: CardDef, wanted: Dictionary[String, bool], fighters: int) -> float:
	var f: float = fit(c, true)
	if f < FIT_MIN:
		return 0.0
	var w: float = f * f
	if _named[c.id].has(h.name):
		w *= 1.6
	if not c.bonus_colors.is_empty():
		w *= 1.5 if c.bonus_colors.has(h.color) else 0.4
	if c.cost >= COSTLY:
		w *= 0.5
	if _fights(c) and fighters < FIGHTERS * _scale():
		w *= 2.0
	# What an Evolution in the deck opened is why it is there.
	var needs: Array = _needs(c, h)
	if not needs.is_empty():
		w *= 3.0
	# Every hero wants an Evolution, and one kind of it is plenty.
	if c.type == "Evolution":
		w *= 0.2 if cards.keys().any(func(id: Variant) -> bool: return catalog.get_card(str(id)).hero == c.hero) else 4.0
	for t: String in c.traits:
		if wanted.has(t):
			w *= 1.8
			break
	var combos: Array = _combos.get(c.id, [])
	for k: CardDef in combos:
		if Array(k.ingredients).all(func(id: String) -> bool: return id == c.id or count(id) > 0):
			w *= 2.5
			break
	return w


## Tags of the player's own cards the card asks for, so cards that carry them come more often.
func _tags_asked(c: CardDef) -> PackedStringArray:
	var out := PackedStringArray()
	if c.fx.contains("{") and not c.fx.contains("GAIN_TAG"):
		for part: String in c.fx.split("{").slice(1):
			out.append(part.get_slice("}", 0))
	return out


## Most copies of one card: the dear, the narrow and the general ones come in ones and twos.
func _most(c: CardDef) -> int:
	var few: bool = c.cost >= COSTLY or _is_general(c) or (fit(c, true) < 0.75 and not c.fx.contains("COPIES"))
	return 2 if few else DeckCode.LIMITS[c.type]


## Copies at once: a deck of threes and fours plays better than forty single cards.
func _copies(c: CardDef) -> int:
	if c.fx.contains("COPIES"):
		return 4
	if c.type != "Action":
		return 2 if c.cost < COSTLY and rng.randf() < 0.75 else 1
	if _most(c) <= 2:
		return rng.randi_range(1, 2)
	return rng.randi_range(2, 4)


## Cards the finished deck gives nothing to work with, and those whose Evolution is not in it.
func _misfits(fixed: Dictionary) -> Array[CardDef]:
	var out: Array[CardDef] = []
	for id: Variant in cards:
		var c: CardDef = catalog.get_card(str(id))
		if c == null or fixed.has(id) or c.type == "Evolution":
			continue
		if fit(c, false) < FIT_MIN or not heroes.any(func(h: CardDef) -> bool: return _open_for(c, h)):
			out.append(c)
	return out


## The Evolutions one of which must be in the deck before the hero takes the card ([] = none), null when it never does.
func _needs(c: CardDef, h: CardDef) -> Variant:
	var by: Dictionary = _owners[c.id] if _owners.has(c.id) else {}
	return by.get(h.id)
