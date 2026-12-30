class_name CardDef
extends RefCounted
## The parts of a card the rules engine needs. Built from a cards.json record (or a
## placeholder); text effects are parsed elsewhere.

var id: String = ""
var name: String = ""
## "Hero", "Action", "Equipment", "Assist", "Evolution", "Stage", "Core".
var type: String = ""
var color: String = ""
## Colorless card (color "None", 2026-11-01): any hero may play it, the first tag still counts.
## bonus_colors: the colours whose hero gets the card's bonus (fx BONUS effects); at most two.
var bonus_colors: PackedStringArray = PackedStringArray()
var cost: int = 0
var wt: int = 2
## Whether the card names a weight of its own. A hero always weighs something (2 when it says nothing); an Evolution
## that names none leaves its hero's weight as it is (RulesEngine.weight).
var wt_set: bool = false
## Hero and Evolution stats.
var hp: int = 0
var dmg: int = 0
var pwr: int = 0
var rng: int = 0
var kb: int = 0
## Evolution level (1, 2, 3) and the hero it evolves (card name).
var evo: int = 0
var hero: String = ""
## A temporary evolution (GDD 10, 2026-11-15): how many turns it lasts, the turn it is played in counted
## (1 = gone at the end of that turn); 0 = an evolution that stays. It goes on any level of its hero.
var temp_turns: int = 0
## Core kind: "Buff", "Major" or "Debuff".
var kind: String = ""
const CORE_KINDS: Array[String] = ["Buff", "Major", "Debuff"]
## A core's family by the stat it changes; its face-down back shows it.
const CORE_FAMILIES: Dictionary[String, String] = {"pwr": "Power", "dmg": "Damage", "kb": "Knockback"}
## Flat stat bonus from the web app's `bonus` field ({"pwr": 2000, "kb": 1} ...). Equipment
## keeps it while equipped; an Action gives it until the end of the phase.
var bonus: Dictionary[String, int] = {}
## Stage terrain, from the `Terrain: X` line in the text.
var terrain: Terrain.Type = Terrain.Type.NONE
var text: String = ""
var traits: PackedStringArray = PackedStringArray()
## Hero cards: other names the first tag of a card may use for this hero (app field, besides the name).
var aliases: PackedStringArray = PackedStringArray()
## Ability names as the card shows them (underlined above the effect), in card order.
var ability_names: PackedStringArray = PackedStringArray()
## Effects in the fx language: the web app's `fx` field when set, else what FxTextParser read
## from the text. `fx_hand_written` says which. Sentences nobody understood are in `unparsed`.
## Combo (2026-11-07): the two cards (Action or Assist) that make it, the extra energy on top of their costs,
## and the set it came out with. Combo cards are never in a deck.
var ingredients: PackedStringArray = PackedStringArray()
var extra_cost: int = 0
## A Combo card's kind (Marko 2026-11-22): "solo" (the default: a card with no mark) = one hero plays both cards
## and gets the combo; "team" = two different heroes of the player play one each and both get it.
var combo_kind: String = "solo"
var introduced_in: String = ""
## Token (GDD 10, 2026-11-14): an Action another card or a hero ability makes (fx TOKEN). It is never in a deck,
## a pack or a graveyard: it waits beside the hand (PlayerState.tokens) and is gone at the end of the turn.
## Its id is its maker's with a number ("DQ1-010-1").
var token: bool = false
var fx: String = ""
var fx_hand_written: bool = false
var effects: Array[FxEffect] = []
var unparsed: PackedStringArray = PackedStringArray()


## A card the game can play: every sentence is understood (or an fx was written by hand).
func is_ready() -> bool:
	return unparsed.is_empty()


## Effects that fire or can be used in `when` (an fx WHEN word, e.g. "POSTROLL").
func effects_when(when: String) -> Array[FxEffect]:
	var out: Array[FxEffect] = []
	for e: FxEffect in effects:
		if e.when == when:
			out.append(e)
	return out


## A core's family ("Power", "Damage", "Knockback"), from the stat in its bonus; "" for others.
func core_family() -> String:
	for k: String in bonus:
		if CORE_FAMILIES.has(k):
			return CORE_FAMILIES[k]
	return ""


const COLORLESS: String = "None"


func is_colorless() -> bool:
	return color == COLORLESS


## Does a hero of this colour get the card's bonus?
func has_bonus_for(hero_color: String) -> bool:
	for c: String in bonus_colors:
		if c.to_lower() == hero_color.to_lower():
			return true
	return false


## May a hero of this colour play the card at all (colour only; the first tag is FirstTag's)?
func plays_for_color(hero_color: String) -> bool:
	return is_colorless() or color == hero_color


## Does the card carry this tag? Each part of a tag joined by "&" counts as that tag ("Mage & Brave Hero" is a
## {Mage} card and a {Brave Hero} card, Marko 2026-11-22).
func has_trait(t: String) -> bool:
	var want: String = t.strip_edges().to_lower()
	for x: String in traits:
		if x.to_lower() == want:
			return true
		if x.contains("&"):
			for part: String in x.split("&"):
				if part.strip_edges().to_lower() == want:
					return true
	return false


## Fills fx, effects and unparsed from the record's `fx` field or from the text.
func build_effects(fx_field: String) -> void:
	unparsed = PackedStringArray()
	if not fx_field.strip_edges().is_empty():
		fx = fx_field.strip_edges()
		fx_hand_written = true
		var bad := PackedStringArray()
		effects = FxEffect.parse_all(fx, bad)
		for b: String in bad:
			unparsed.append("fx: " + b)
		return
	var parsed: Dictionary = FxTextParser.parse(self)
	fx = str(parsed.get("fx", ""))
	fx_hand_written = false
	var refused := PackedStringArray()
	effects = FxEffect.parse_all(fx, refused)
	unparsed = JsonUtil.as_strings(parsed.get("unparsed", []))
	# A line the parser wrote but the fx language refuses (a TOKEN in the End phase): the card is not ready, rather
	# than playable with that effect silently gone.
	for b: String in refused:
		unparsed.append("fx: " + b)


## Card text holds stats as words. Card Studio keeps one token: a [KB] typed where the word "Knockback" would read
## as the verb ("their [KB] that turn"), so that the card still draws the icon. The game shows and reads the word.
static func plain_text(text: String) -> String:
	return text.replace("[KB]", "Knockback")


static func from_card(c: Dictionary) -> CardDef:
	var d := CardDef.new()
	d.id = str(c.get("id", ""))
	d.name = str(c.get("name", d.id))
	d.type = str(c.get("type", ""))
	d.color = str(c.get("color", "")) if c.get("color") != null else ""
	d.cost = JsonUtil.as_int(c.get("cost", 0))
	d.wt = maxi(1, JsonUtil.as_int(c.get("wt", 2), 2))
	d.wt_set = c.get("wt") != null
	var stats: Dictionary = JsonUtil.as_dict(c.get("stats", {}))
	d.hp = JsonUtil.as_int(stats.get("hp", 0))
	d.dmg = JsonUtil.as_int(stats.get("dmg", 0))
	d.pwr = JsonUtil.as_int(stats.get("pwr", 0))
	d.rng = JsonUtil.as_int(stats.get("rng", 0))
	d.kb = JsonUtil.as_int(stats.get("kb", 0))
	d.evo = JsonUtil.as_int(c.get("evo", 0))
	d.temp_turns = maxi(JsonUtil.as_int(c.get("tempTurns", 0)), 0) if d.type == "Evolution" else 0
	d.hero = str(c.get("hero", "")) if c.get("hero") != null else ""
	d.kind = str(c.get("kind", "")) if c.get("kind") != null else ""
	d.text = plain_text(str(c.get("text", ""))) if c.get("text") != null else ""
	d.traits = JsonUtil.as_strings(c.get("traits", []))
	d.bonus_colors = JsonUtil.as_strings(c.get("bonusColors", []))
	d.aliases = JsonUtil.as_strings(c.get("aliases", []))
	d.ability_names = JsonUtil.as_strings(c.get("abilityNames", []))
	d.ingredients = JsonUtil.as_strings(c.get("ingredients", []))
	d.extra_cost = JsonUtil.as_int(c.get("extraCost", 0))
	var combo_word: String = str(c.get("comboKind", "")).to_lower()
	d.combo_kind = combo_word if combo_word in ["team", "table"] else "solo"
	d.introduced_in = str(c.get("introducedIn", "")) if c.get("introducedIn") != null else ""
	var bonus: Dictionary = JsonUtil.as_dict(c.get("bonus", {}))
	for k: Variant in bonus:
		var v: int = JsonUtil.as_int(bonus[k])
		if v != 0:
			d.bonus[str(k)] = v
	# Cores from the web app say their kind (Buff, Major or Debuff) with a trait or in the
	# first line of their text (the card text guide, section 5).
	if d.type == "Core" and d.kind.is_empty():
		var first: String = d.text.strip_edges().split("\n")[0].strip_edges()
		for t: String in CORE_KINDS:
			if d.has_trait(t) or first.to_lower() == t.to_lower():
				d.kind = t
	d.terrain = parse_terrain(d.text)
	if d.terrain == Terrain.Type.NONE and c.has("terrain") and not has_terrain_line(d.text):
		d.terrain = Terrain.parse(str(c.get("terrain", "")))
	d.token = JsonUtil.as_bool(c.get("token", false))
	d.build_effects(str(c.get("fx", "")) if c.get("fx") != null else "")
	if d.token and d.type != "Action" and d.type != "Evolution":
		d.unparsed.append("token: only an Action or an Evolution can be a token")
	return d


## The card as a cards.json record (what from_card reads), for replays that carry their cards.
func to_record() -> Dictionary:
	var rec: Dictionary = {"id": id, "name": name, "type": type, "cost": cost, "text": text,
		"traits": Array(traits)}
	# An Evolution's weight only when it names one: without it the hero keeps its own.
	if type != "Evolution" or wt_set:
		rec["wt"] = wt
	if not aliases.is_empty():
		rec["aliases"] = Array(aliases)
	if not color.is_empty():
		rec["color"] = color
	if not bonus_colors.is_empty():
		rec["bonusColors"] = Array(bonus_colors)
	if type == "Hero" or type == "Evolution":
		rec["stats"] = {"hp": hp, "dmg": dmg, "pwr": pwr, "rng": rng, "kb": kb}
	if evo > 0:
		rec["evo"] = evo
		if temp_turns > 0:
			rec["tempTurns"] = temp_turns
	if not hero.is_empty():
		rec["hero"] = hero
	if not kind.is_empty():
		rec["kind"] = kind
	if not ability_names.is_empty():
		rec["abilityNames"] = Array(ability_names)
	if not bonus.is_empty():
		rec["bonus"] = bonus.duplicate()
	if type == "Combo":
		rec["ingredients"] = Array(ingredients)
		rec["extraCost"] = extra_cost
		if combo_kind != "solo":
			rec["comboKind"] = combo_kind
		if not introduced_in.is_empty():
			rec["introducedIn"] = introduced_in
	if terrain != Terrain.Type.NONE and parse_terrain(text) == Terrain.Type.NONE:
		rec["terrain"] = Terrain.name_of(terrain)
	if token:
		rec["token"] = true
	if fx_hand_written:
		rec["fx"] = fx
	return rec


## Whether the card text has a `Terrain: X` line ("Terrain: None" is a terrain too: no stand-in
## from the app field or the placeholders).
static func has_terrain_line(text: String) -> bool:
	for line: String in text.split("\n"):
		if line.strip_edges().to_lower().begins_with("terrain:"):
			return true
	return false


## Finds a `Terrain: X` line in card text.
static func parse_terrain(text: String) -> Terrain.Type:
	for line: String in text.split("\n"):
		var s: String = line.strip_edges()
		if s.to_lower().begins_with("terrain:"):
			return Terrain.parse(s.substr(8))
	return Terrain.Type.NONE


## A TOKEN the text parser wrote by name ("Create a Spark Token." gives TOKEN ME {Spark}) gets the id of the token
## card with that name. A name no token card has, or that several have, leaves the card not ready.
func resolve_tokens(catalog: CardCatalog) -> void:
	for e: FxEffect in effects:
		_resolve_in(catalog, e.actions, e)


func _resolve_in(catalog: CardCatalog, actions: Array, e: FxEffect) -> void:
	for x: Variant in actions:
		if not x is Dictionary:
			continue
		var a: Dictionary = x
		var args: PackedStringArray = JsonUtil.as_strings(a.get("args", []))
		if str(a.get("verb", "")) == "TOKEN" and not args.is_empty() and args[0].begins_with("{"):
			var named: String = args[0].trim_prefix("{").trim_suffix("}")
			var tid: String = catalog.token_named(named, id)
			if tid.is_empty():
				var why: String = "no token card named \"%s\" (or several)" % named
				if not unparsed.has(why):
					unparsed.append(why)
			else:
				fx = fx.replace(args[0], tid)
				e.line = e.line.replace(args[0], tid)
				args[0] = tid
				a["args"] = args
		for branch: Variant in JsonUtil.as_array(a.get("branches", [])):
			_resolve_in(catalog, JsonUtil.as_array(branch), e)


## Ids of the token cards this card's effects make (fx TOKEN, also inside CHOOSE branches).
func tokens_made() -> PackedStringArray:
	var out := PackedStringArray()
	for e: FxEffect in effects:
		_tokens_in(e.actions, out)
	return out


static func _tokens_in(actions: Array, out: PackedStringArray) -> void:
	for x: Variant in actions:
		var a: Dictionary = JsonUtil.as_dict(x)
		var args: PackedStringArray = JsonUtil.as_strings(a.get("args", []))
		# A token card is named first, a token form (FORM_ON {Card name} <id>) second.
		var at: int = {"TOKEN": 0, "FORM_ON": 1}.get(str(a.get("verb", "")), -1)
		if at >= 0 and args.size() > at and not out.has(args[at]):
			out.append(args[at])
		for branch: Variant in JsonUtil.as_array(a.get("branches", [])):
			_tokens_in(JsonUtil.as_array(branch), out)


func is_hero() -> bool:
	return type == "Hero"


## The name of the card's `n`-th ability (0 = first), or "" when the card names none.
func ability_name(n: int) -> String:
	return ability_names[n] if n >= 0 and n < ability_names.size() else ""
