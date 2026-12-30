class_name FxTextParser
extends RefCounted
## Reads card text written with the phrases from the card text guide and writes fx lines
## (FxEffect). Sentences it does not understand come back in `unparsed`; such a card needs a
## hand-written `fx` in the web app before it is playable.

const PHASES: Dictionary[String, String] = {
	"start": "START", "preroll": "PREROLL", "roll": "ROLL", "postroll": "POSTROLL", "battle": "BATTLE", "end": "END",
}
const STAT_WORDS: Dictionary[String, String] = {
	"power": "PWR", "pwr": "PWR", "[pwr]": "PWR",
	"dmg": "DMG", "damage": "DMG", "[dmg]": "DMG",
	"kb": "KB", "knockback": "KB", "[kb]": "KB",
	"range": "RNG", "rng": "RNG", "[rng]": "RNG",
	"hp": "HP", "[hp]": "HP",
}

static var _re: Dictionary[String, RegEx] = {}
## Traits of the sentence being parsed, in their original case ({Sword}, not {sword}).
static var _traits: PackedStringArray = PackedStringArray()
## "Create a Spark Token." / "Create 2 Spark Tokens." (Marko 2026-11-14): the names of the tokens the text being
## parsed makes, kept aside before the card's own name is read as SELF (a token may carry its maker's name).
static var _token_names: PackedStringArray = PackedStringArray()
## The hero a card that is not a hero's own speaks of by name: its first tag ("Hyunckel gets +2 Knockback" on an
## Assist tagged Hyunckel). Lower case for matching, and as written.
static var _named: String = ""
static var _named_spelt: String = ""
const TOKEN_SENTENCE: String = "(?i)\\b(create) (an?|\\d+) ([^.\\n|]+?) tokens?\\b"


## {"fx": String (one line per sentence), "unparsed": PackedStringArray}
static func parse(card: CardDef) -> Dictionary:
	var lines := PackedStringArray()
	var unparsed := PackedStringArray()
	var text: String = card.text.replace("\r", "")
	# The stage terrain line is data, not an effect.
	var kept := PackedStringArray()
	for l: String in text.split("\n"):
		if l.strip_edges().to_lower().begins_with("terrain:"):
			continue
		# A bonus line is a sentence of its own, even after a bare phase ("Battle Phase:").
		if _is_bonus(l.strip_edges()) and not kept.is_empty() and _rx("[.!?]\\s*$").search(kept[kept.size() - 1]) == null:
			kept[kept.size() - 1] = kept[kept.size() - 1].strip_edges() + "."
		# A line that opens with its phase is an effect of its own (Card Studio writes one effect per line), also
		# after a line with no full stop ("Battle Phase: +4 DMG").
		if _rx("^(?:\\[Range\\]\\s*)?(?:Start|Preroll|Roll|Postroll|Battle|End) Phase\\b").search(l.strip_edges()) != null and not kept.is_empty() \
				and not kept[kept.size() - 1].strip_edges().is_empty() and _rx("[.!?:]\\s*$").search(kept[kept.size() - 1]) == null:
			kept[kept.size() - 1] = kept[kept.size() - 1].strip_edges() + "."
		# A bare stat line ("+4 DMG") is a sentence of its own, whatever comes on the next line.
		if _rx("(?i)^(?:[+-]\\d+ " + STAT_WORD + "(?:,? and |, )?)+$").search(l.strip_edges()) != null:
			l = l.strip_edges() + "."
		kept.append(l)
	text = _spell_out_allies("\n".join(kept))
	if text.strip_edges().is_empty():
		return {"fx": "", "unparsed": unparsed}
	_token_names = PackedStringArray()
	var tk: RegExMatch = _rx(TOKEN_SENTENCE).search(text)
	while tk != null:
		var count: String = tk.get_string(2) if tk.get_string(2).is_valid_int() else "1"
		text = text.substr(0, tk.get_start()) + "%s token #%d x%s" % [tk.get_string(1), _token_names.size(), count] + text.substr(tk.get_end())
		_token_names.append(tk.get_string(3).strip_edges())
		tk = _rx(TOKEN_SENTENCE).search(text)
	_named = ""
	_named_spelt = ""
	if card.type != "Hero" and card.type != "Evolution" and not card.traits.is_empty() and card.traits[0].to_lower() != "general" \
			and not card.traits[0].contains("&"):
		_named_spelt = card.traits[0]
		_named = _named_spelt.to_lower()
	var self_name: String = card.hero if card.type == "Evolution" and not card.hero.is_empty() else card.name
	var t: String = _normalise(text, self_name, card.type == "Hero" or card.type == "Evolution")
	# Elbaph (2026-11-05): a duel in every battle on the stage; the winner picks one hero in it for the bonus.
	var duel: RegExMatch = _rx("(?i)each player reveals the top card of their deck\\. the player who revealed the higher[- ]cost card chooses one of their heroes in this battle\\. that hero gets \\+(\\d+) (\\w+)\\.?").search(t)
	if duel != null:
		t = t.substr(0, duel.get_start()) + "Duel for +%s %s." % [duel.get_string(1), duel.get_string(2)] + t.substr(duel.get_end())
	# Egghead (2026-11-05): the player with more Energy picks one of their heroes in the battle for the bonus.
	var rich: RegExMatch = _rx("(?i)the player with (?:more|the most) energy chooses one of their heroes in this battle\\. that hero gets \\+(\\d+) (\\w+)\\.?").search(t)
	if rich != null:
		t = t.substr(0, rich.get_start()) + "Most energy pick for +%s %s." % [rich.get_string(1), rich.get_string(2)] + t.substr(rich.get_end())
	# DQ1 stages (2026-11-22): the player with more Assists picks; each player shows a card from the hand.
	var helped: RegExMatch = _rx("(?i)the player with (?:more|the most) assists chooses one of their heroes in this battle\\.\\s+that hero gets \\+(\\d+) (\\w+)\\.?").search(t)
	if helped != null:
		t = t.substr(0, helped.get_start()) + "Most assists pick for +%s %s." % [helped.get_string(1), helped.get_string(2)] + t.substr(helped.get_end())
	var hands: RegExMatch = _rx("(?i)each player reveals a card from their hand\\.\\s+the player who reveal(?:s|ed) the higher[- ]cost card chooses one of their heroes in this battle\\.\\s+that hero gets \\+(\\d+) (\\w+)\\.?").search(t)
	if hands != null:
		t = t.substr(0, hands.get_start()) + "Hand duel for +%s %s." % [hands.get_string(1), hands.get_string(2)] + t.substr(hands.get_end())
	# "X gets +2 Knockback if you have more {A} than {B} cards in your graveyard, or +2 DMG if you have more {B} than {A}."
	# is two sentences, one for each side (2026-11-22).
	var either: RegExMatch = _rx("(?i)([^.]*?)(\\+\\d+ \\w+) if you have more (\\{[^}]+\\}) than (\\{[^}]+\\}) cards in your graveyard, or (\\+\\d+ \\w+) if you have more \\{[^}]+\\} than \\{[^}]+\\}(?: cards in your graveyard)?\\.?").search(t)
	if either != null:
		var who: String = either.get_string(1).strip_edges()
		t = t.substr(0, either.get_start()) + "%s %s if you have more %s than %s cards in your graveyard. %s %s if you have more %s than %s cards in your graveyard." % [
			who, either.get_string(2), either.get_string(3), either.get_string(4),
			who.substr(0, 1).to_upper() + who.substr(1), either.get_string(5), either.get_string(4), either.get_string(3)] + t.substr(either.get_end())
	# A colour bonus sentence ("Red Bonus: …", 2026-11-01) leans on the sentence before it.
	var prev: FxEffect = null
	var prev_sentence: String = ""
	var prev_line: int = -1
	# "Choose an Opponent's Hero in Range." names the target of the next sentence ("Knock them back 3 spaces.").
	var chosen: String = ""
	var chosen_head: String = ""
	for raw_sentence: String in _sentences(t):
		var sentence: String = raw_sentence
		var low: String = sentence.to_lower()
		# A sentence that only spells out a rule the fx word already holds (FULL_HIT: no cards from the hand).
		if _rx("^your opponent (?:can't|cannot|can not) discard cards to (?:reduce|lower|pay) (?:it|this|that|the damage)$").search(low) != null:
			continue
		var cm: RegExMatch = _rx("^((?:\\[range\\] )?(?:start|preroll|roll|postroll|battle|end)(?: phase)?(?: once per turn)?: )?choose (an opponent's hero|a friendly hero)( in range)?$").search(low)
		if cm != null:
			chosen = cm.get_string(2) + cm.get_string(3)
			chosen_head = sentence.substr(0, cm.get_string(1).length())
			continue
		if not chosen.is_empty():
			sentence = chosen_head + _rx("\\b(them|they|it)\\b").sub(sentence, chosen)
			low = sentence.to_lower()
			chosen = ""
			chosen_head = ""
		# A follow-on sentence adds to the effect before it (Marko 2026-11-05): "If he does, a friendly Hero in Range
		# heals 2 HP." (Giorno), "If an Opponent's Hero activates that Core this turn, they take 3 DMG." (Life Giver).
		var fm: RegExMatch = _rx("^if (?:he|she|it) does, (.*)$|^if (?:you|they) do, (.*)$").search(low)
		var trap: RegExMatch = _rx("^if an opponent's hero activates that core this turn,? (?:they take|it takes) (\\d+) dmg$").search(low)
		if prev != null and prev_line >= 0 and (fm != null or trap != null):
			var tail: FxEffect = null
			if trap != null:
				tail = FxEffect.new()
				tail.actions = [_act("TRAP_CORE", "", [trap.get_string(1)])]
			else:
				# Taken from the sentence as written, so a {Tag} in it keeps its spelling.
				var rest: String = sentence.substr(fm.get_start(1 if not fm.get_string(1).is_empty() else 2))
				tail = _parse_sentence(rest[0].to_upper() + rest.substr(1), card)
			if tail != null and not tail.actions.is_empty():
				prev.actions.append_array(tail.actions)
				prev.range = prev.range or tail.range
				lines[prev_line] = prev.to_fx()
				prev_sentence = sentence
				continue
		# Sentences that only finish what the one before said: the Assist that saves a hero goes to the graveyard, the
		# hero that gave the battle up is ringed out.
		if prev != null and prev.has_verb("SAVE_KO") and _rx("^then put this assist into the graveyard$").search(low) != null:
			continue
		if prev != null and prev.to_fx().contains("STATUS SELF FLEE") and _rx("^after the battle,? (?:they are|it is|self is|your hero is) ringed out$").search(low) != null:
			continue
		# "If an Opponent's Hero is ringed out in this Battle Phase, draw 1 card." after an Assist put itself into the
		# graveyard: armed by that.
		var out_draw: RegExMatch = _rx("^if an opponent's hero is ringed out in this battle phase, draw (\\d+|a) cards?$").search(low)
		if out_draw != null and prev != null and prev_line >= 0 and prev.has_verb("SACRIFICE"):
			prev.actions.append({"verb": "RING_OUT_DRAW", "target": "", "args": PackedStringArray([out_draw.get_string(1) if out_draw.get_string(1).is_valid_int() else "1"])})
			lines[prev_line] = prev.to_fx()
			continue
		# "This happens up to 3 times a turn." caps the PLAYED line before it.
		var cap: RegExMatch = _rx("^this happens up to (\\d+) times a turn$").search(low)
		if cap != null and prev != null and prev_line >= 0 and prev.when == "PLAYED":
			var capped: Array = Array(prev.cond_args)
			capped.append_array(["MAX", cap.get_string(1)])
			prev.set_cond("TAG" if prev.cond.is_empty() else prev.cond, capped if prev.cond == "TAG" else ["ANY", "MAX", cap.get_string(1)])
			lines[prev_line] = prev.to_fx()
			continue
		# "If Dai has 5 or less HP, his Evolution cards cost 2 Energy less and heal him 3 HP.": a cheaper Evolution
		# while he is that low, and a heal as one is played for him then.
		var low_evo: RegExMatch = _rx("^if self has (\\d+) (?:or less hp|hp or less), (?:his|her|its|their) evolution cards cost (\\d+) energy less and heal (?:him|her|it|them) (\\d+) hp$").search(low)
		if low_evo != null:
			lines.append("PASSIVE IF LOW_HP %s: COST ME -%s EVOLUTION FOR_SELF" % [low_evo.get_string(1), low_evo.get_string(2)])
			lines.append("PLAYED IF TAG ANY EVOLUTION FOR_SELF HP_BEFORE %s: HEAL SELF %s" % [low_evo.get_string(1), low_evo.get_string(3)])
			prev = null
			prev_line = -1
			continue
		# "Put 3 of them on the bottom of your deck": the cards the sentence before asked for (REQUIRE GRAVE {Tag}).
		var them: RegExMatch = _rx("^put (\\d+) of them on the (bottom|top) of your deck$").search(low)
		if them != null and prev != null and prev.has_verb("REQUIRE"):
			var need: PackedStringArray = prev.actions[0]["args"]
			if need.size() >= 2 and need[0] == "GRAVE":
				var back := FxEffect.new()
				back.when = "PLAY"
				back.actions = [{"verb": "RECYCLE", "target": "ME", "args": PackedStringArray([them.get_string(1), them.get_string(2).to_upper(), need[1]])}]
				lines.append(back.to_fx())
				continue
		var e: FxEffect = _parse_sentence(sentence, card, prev, prev_sentence)
		if e == null:
			unparsed.append(sentence)
		else:
			lines.append(e.to_fx())
		if not _is_bonus(sentence):
			prev = e
			prev_line = lines.size() - 1 if e != null else -1
			prev_sentence = sentence
	return {"fx": "\n".join(lines), "unparsed": unparsed}


const BONUS_HEAD: String = "^((?:Cyan|Yellow|Purple|Red|Blue|Green)(?:\\s*/\\s*(?:Cyan|Yellow|Purple|Red|Blue|Green))*)\\s+Bonus:\\s*(.*)$"
## "{Flazzard} Bonus: …" (Marko 2026-11-21): a bonus for the hero called that, or carrying that tag.
const TAG_BONUS_HEAD: String = "^\\{([^}]+)\\}\\s+Bonus:\\s*(.*)$"
const STAT_WORD: String = "(?:power|pwr|\\[pwr\\]|dmg|damage|\\[dmg\\]|kb|knockback|\\[kb\\]|range|rng|\\[rng\\]|hp|\\[hp\\])"


## "Ally" (Marko 2026-12-30) is another Hero of yours, never the Hero itself: read as the longer words the cards used
## before ("another friendly Hero"), so the sentences below read both. "One of your Heroes" may be the Hero itself.
## An Enemy is an Opponent's Hero.
const ALLY_WORDS: Dictionary[String, String] = {
	"\\benemies\\b": "Opponent's Heroes",
	"\\benemy\\b": "Opponent's Hero",
	"\\ban ally\\b": "another friendly Hero",
	"\\ballies\\b": "other friendly Heroes",
	"\\bally\\b": "other friendly Hero",
	"\\byours or not\\b": "friendly or not",
	"\\bone of your heroes (?=with \\{[^}]+\\} in this battle\\b|within \\d)": "a friendly Hero ",
}


static func _spell_out_allies(text: String) -> String:
	for w: String in ALLY_WORDS:
		text = _rx("(?i)" + w).sub(text, ALLY_WORDS[w], true)
	return text


static func _is_bonus(sentence: String) -> bool:
	return _rx(BONUS_HEAD).search(sentence) != null or _rx(TAG_BONUS_HEAD).search(sentence) != null


## A bonus sentence: the colours, then what the bonus is. "This card costs N less to play" is
## OWN_COST; "+N STAT" a buff on the card's hero; "It also …" an extra effect; "It … N …
## instead" the sentence before with its number swapped, replacing it (INSTEAD). Anything else
## is read as a sentence of its own. The effect takes the WHEN and flags of the sentence before.
static func _parse_bonus(colors: String, rest: String, card: CardDef, prev: FxEffect, prev_sentence: String) -> FxEffect:
	var names: PackedStringArray = colors.split("/", false)
	var e: FxEffect = null
	var low: String = rest.strip_edges().trim_suffix(".").strip_edges().to_lower()
	var instead: bool = low.ends_with(" instead")
	if instead:
		low = low.trim_suffix(" instead").strip_edges()
	var m: RegExMatch = _rx("^this card costs (\\d+) (?:energy )?(less|more)(?: to play)?$").search(low)
	if m != null:
		e = FxEffect.new()
		e.when = "PLAY"
		e.actions = [_act("OWN_COST", "", [("-" if m.get_string(2) == "less" else "") + m.get_string(1)])]
	elif _rx("^[+-]\\d+ " + STAT_WORD + "$").search(low) != null:
		var who: String = "the equipped hero gains " if card.type == "Equipment" else "self gains "
		e = FxEffect.new()
		e.when = "PASSIVE" if card.type == "Equipment" or card.type == "Assist" else (prev.when if prev != null else "PLAY")
		e.actions = _clause(who + low)
	elif low == "do not pay the additional cost" and prev != null and prev.has_verb("COST_DAMAGE"):
		# "Do not pay the additional cost" (2026-11-21): the cost in the sentence before is not paid.
		e = FxEffect.new()
		e.when = prev.when
		e.actions = [_act("COST_DAMAGE", "", ["0"])]
		instead = true
	elif instead and low.begins_with("it ") and prev != null:
		# "It heals 4 HP instead": the sentence before, its one number replaced by this one.
		var nums: Array[RegExMatch] = _rx("[+-]?\\d+").search_all(low)
		var old: Array[RegExMatch] = _rx("[+-]?\\d+").search_all(prev_sentence)
		if nums.size() == 1 and old.size() == 1:
			var swapped: String = prev_sentence.substr(0, old[0].get_start()) + nums[0].get_string() + prev_sentence.substr(old[0].get_end())
			e = _parse_sentence(swapped, card)
	else:
		var text: String = rest.strip_edges().trim_suffix(".").strip_edges()
		if instead:
			text = _rx("\\s+instead$").sub(text, "")
		# "It also …", "You also …": the extra effect; "It" is the card's hero.
		text = _rx("^(It|You|They|SELF) also ").sub(text, "$1 ")
		# "… gets an additional +1000 Power" (Marko 2026-11-05): more on top of the sentence before, with its
		# condition; the same as "It also gains +1000 Power".
		var additional: bool = _rx("\\b(gets?|gains?|takes?|heals?) an additional ").search(rest) != null
		text = _rx("\\b(gets?|gains?|takes?|heals?) an additional ").sub(text, "$1 ")
		# "They move 1 additional space" (Taunt): the same pull or push as the sentence before, N more.
		var mv: RegExMatch = _rx("^they move (\\d+) additional spaces?$").search(text.to_lower())
		if mv != null and prev != null and not prev.actions.is_empty() and str(prev.actions[prev.actions.size() - 1]["verb"]) == "KNOCKBACK":
			var pargs: PackedStringArray = prev.actions[prev.actions.size() - 1]["args"]
			var away: bool = pargs.size() < 2 or pargs[1] != "TOWARDS"
			text = ("Knockback an opponent's hero %s spaces away from you" if away else "Make an opponent's hero move %s spaces towards you") % mv.get_string(1)
			additional = true
		if text.to_lower().begins_with("it "):
			text = "SELF " + text.substr(3)
		# "They …" in a bonus line is the hero the sentence before picked.
		var they: bool = text.to_lower().begins_with("they ")
		e = _parse_sentence(text, card)
		if e != null and they and prev != null and not prev.actions.is_empty():
			var last: Dictionary = prev.actions[prev.actions.size() - 1]
			for a: Dictionary in e.actions:
				if FxEffect.HERO_TARGETS.has(str(a["target"])) and FxEffect.HERO_TARGETS.has(str(last["target"])):
					a["target"] = last["target"]
		if e != null and additional and prev != null and e.actions.size() == 1 and not prev.actions.is_empty():
			var last: Dictionary = prev.actions[prev.actions.size() - 1]
			var a: Dictionary = e.actions[0]
			var pa: PackedStringArray = last["args"]
			var aa: PackedStringArray = a["args"]
			if a["verb"] == last["verb"] and a["target"] == last["target"] and ["ENEMY", "FRIENDLY"].has(str(a["target"])) \
					and pa.size() == aa.size() and pa.size() >= 1 and pa[0].is_valid_int() and aa[0].is_valid_int():
				aa[0] = str(pa[0].to_int() + aa[0].to_int())
				a["args"] = aa
				instead = true
		if e != null and prev != null and _rx("^(?:\\[Range\\] ?)?(Start|Preroll|Roll|Postroll|Battle|End)").search(text) == null:
			e.when = prev.when
			e.range = prev.range
			e.once = prev.once
			if e.cond.is_empty():
				e.cond = prev.cond
				e.cond_arg = prev.cond_arg
	if e == null or e.actions.is_empty():
		return null
	e.bonus = true
	if names.size() == 1:
		var colour: String = names[0].strip_edges().to_upper()
		if not (card.bonus_colors.size() == 1 and card.bonus_colors[0].to_upper() == colour):
			e.bonus_color = colour
	# A bonus that lasts as long as the sentence before ("… this turn" / "They take 1 less DMG from each source").
	if prev != null and not prev.actions.is_empty():
		var prev_args: PackedStringArray = prev.actions[prev.actions.size() - 1]["args"]
		if prev_args.has("TURN"):
			for a: Dictionary in e.actions:
				var args: PackedStringArray = a["args"]
				if ["DAMAGE_MOD", "BUFF", "STATUS"].has(str(a["verb"])) and not args.has("TURN"):
					args.append("TURN")
					a["args"] = args
	e.instead = instead
	if instead and prev != null:
		e.when = prev.when
	return e


## The card's own name becomes SELF. A {Tag} is never touched ("{Avan Style}" on Avan, "{Brave Hero}" on Hero
## Trainer), and only a Hero or an Evolution is also called by one word of its name ("Giorno may …"): on any other
## card a word of the name is just a word ("Place a Wall" on Boulder Wall).
static func _normalise(text: String, self_name: String, by_word: bool = true) -> String:
	var t: String = text
	var tags := PackedStringArray()
	var tag: RegExMatch = _rx("\\{[^}]+\\}").search(t)
	while tag != null:
		t = t.substr(0, tag.get_start()) + "\u0001%d\u0002" % tags.size() + t.substr(tag.get_end())
		tags.append(tag.get_string())
		tag = _rx("\\{[^}]+\\}").search(t)
	if not self_name.is_empty():
		var first: String = self_name.split(",")[0].strip_edges()
		t = t.replace(self_name + "'s", "SELF's").replace(self_name, "SELF")
		if first != self_name:
			t = t.replace(first + "'s", "SELF's").replace(first, "SELF")
		# The first name alone ("Giorno may …", cards name the hero only on Hero and Evolution cards, 2026-11-05).
		for word: String in (first.split(" ") if by_word else PackedStringArray()):
			if word != first and word.length() >= 4:
				t = _rx("\\b" + word + "\\b").sub(t, "SELF", true)
	for i: int in tags.size():
		t = t.replace("\u0001%d\u0002" % i, tags[i])
	t = t.replace("\n- ", " | ").replace("\n", " ")
	t = _rx("\\s+").sub(t, " ", true).strip_edges()
	return t


static func _sentences(t: String) -> PackedStringArray:
	var out := PackedStringArray()
	# A sentence may open with a {Tag} ("{Wind} cards played for the equipped Hero …").
	for s: String in _rx("(?<=[.!?])\\s+(?=[A-Z\\[{])").sub(t, "\n", true).split("\n"):
		var x: String = s.strip_edges().trim_suffix(".").strip_edges()
		if not x.is_empty():
			out.append(x)
	return out


static func _parse_sentence(sentence: String, card: CardDef, prev: FxEffect = null, prev_sentence: String = "") -> FxEffect:
	var e := FxEffect.new()
	var s: String = sentence
	var bm: RegExMatch = _rx(BONUS_HEAD).search(s)
	if bm != null:
		return _parse_bonus(bm.get_string(1), bm.get_string(2), card, prev, prev_sentence)
	bm = _rx(TAG_BONUS_HEAD).search(s)
	if bm != null:
		var tagged: FxEffect = _parse_bonus("", bm.get_string(2), card, prev, prev_sentence)
		if tagged != null:
			tagged.bonus_tag = bm.get_string(1).strip_edges()
		return tagged
	_traits = PackedStringArray()
	for tm: RegExMatch in _rx("\\{([^}]+)\\}").search_all(s):
		_traits.append(tm.get_string(1))
	if s.begins_with("[Range] ") or s.begins_with("[Range]"):
		e.range = true
		s = s.trim_prefix("[Range]").strip_edges()
	var m: RegExMatch = _rx("^(Start|Preroll|Roll|Postroll|Battle|End)(?: Phase)?( Once Per Turn)?:\\s*(.*)$").search(s)
	if m != null:
		e.when = PHASES[m.get_string(1).to_lower()]
		e.once = not m.get_string(2).is_empty()
		s = m.get_string(3).strip_edges()
	elif card.type == "Action":
		e.when = "PLAY"
	else:
		e.when = "PASSIVE"
	var low: String = s.to_lower()
	# The phase the sentence names, for a line that watches cards being played (read before "m" is used again).
	var in_phase: Array = ["PHASE", e.when] if m != null else []
	# "Battle Phase: If Hyunckel would take 5 or less DMG, you may put this Assist into the graveyard instead."
	m = _rx("^if (.+?) would take (\\d+) (?:or less dmg|dmg or less), you may put this assist into the graveyard instead$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		e.when = "PASSIVE"
		e.actions = [_act("SHIELD", _subject(m.get_string(1)), [m.get_string(2)])]
		return e
	# Cards in play that watch for a card being played (2026-11-22): the line is PLAYED, IF TAG says which card.
	var watch: Array = []
	m = _rx("^whenever you play an? \\{([^}]+)\\} card, (.*)$").search(low)
	if m != null:
		watch = [_trait_case("{%s}" % m.get_string(1))]
		low = m.get_string(2)
	m = _rx("^whenever you play your (first|second|third|fourth|fifth) \\{([^}]+)\\} card in a turn, (.*)$").search(low)
	if m != null:
		watch = [_trait_case("{%s}" % m.get_string(2)), "NTH", str(["first", "second", "third", "fourth", "fifth"].find(m.get_string(1)) + 1)]
		low = m.get_string(3)
	m = _rx("^the first \\{([^}]+)\\} card you play in a turn gets (?:an additional )?(\\+\\d+ \\S+)$").search(low)
	if m != null:
		watch = [_trait_case("{%s}" % m.get_string(1)), "NTH", "1"]
		low = "the hero it was played for gets " + m.get_string(2)
	m = _rx("^\\{([^}]+)\\} cards played for (?:self|the equipped hero) gets? (?:an additional )?(\\+\\d+ \\S+)$").search(low)
	if m != null:
		watch = [_trait_case("{%s}" % m.get_string(1)), "FOR_SELF"]
		low = "the hero it was played for gets " + m.get_string(2)
	m = _rx("^if an opponent's hero is in range, your opponent's cards give (\\d+) less power(?: for (?:each|every) (.+))?$").search(low)
	if m != null:
		watch = ["ANY", "OPP", "IN_RANGE"]
		low = "weaken card " + m.get_string(1) + ("" if m.get_string(2).is_empty() else " per " + m.get_string(2))
	if not watch.is_empty():
		e.when = "PLAYED"
		watch.append_array(in_phase)
		e.set_cond("TAG", watch)
	m = _rx("^if self has (\\d+) (?:or less hp|hp or less), (.*)$").search(low)
	if m != null:
		e.set_cond("LOW_HP", [m.get_string(1)])
		low = m.get_string(2)
	# "When you play this card, …" (an Assist that brings a companion, 2026-11-21): runs as the card enters play.
	m = _rx("^when you play this (?:card|evolution|equipment|assist), (.*)$").search(low)
	if m != null:
		e.when = "PLAY"
		low = m.get_string(1)
	m = _rx("^when this stage is revealed, (.*)$").search(low)
	if m != null:
		e.when = "REVEAL"
		low = m.get_string(1)
	# A stage's battle effect: "In a Battle on this Stage, …" (fires at the start of every battle fought on it).
	m = _rx("^in a battle on this stage, (.*)$").search(low)
	if m != null:
		e.when = "BATTLE"
		low = m.get_string(1)
	m = _rx("^while (?:self|the equipped hero) is activated, (.*)$").search(low)
	if m != null:
		e.when = "PASSIVE"
		e.cond = "ACTIVATED"
		low = m.get_string(1)
	# "If the equipped Hero is activated, lose 1 Energy." (Enma, 2026-11-05)
	m = _rx("^if the equipped hero is activated, (.*)$").search(low)
	if m != null:
		e.cond = "ACTIVATED"
		low = m.get_string(1)
	# "If the Opponent's Hero in this Battle has a {Sword} equipped, …" (Mihawk)
	m = _rx("^if (?:the|an) opponent's hero(?: in this battle)? (?:has|is equipped with) an? \\{([^}]+)\\}(?: equipped)?, (.*)$").search(low)
	if m != null:
		e.cond = "OPP_EQUIPPED"
		e.cond_arg = _trait_case("{%s}" % m.get_string(1))
		low = m.get_string(2)
	# Range rule B (Marko 2026-11-05): range is written next to its target. "If an Opponent's Hero is
	# in Range, …" makes the whole card need an enemy in range; "a Core in Range", "an Opponent's Hero in Range" …
	# set RANGE and read on without it. Group phrases ("all other Heroes in Range") keep their own target word.
	m = _rx("^if an opponent's hero is in range, (.*)$").search(low)
	if m != null:
		e.range = true
		low = m.get_string(1)
	# "Your Opponent in Range chooses one:" (Soul Pocus): an enemy hero must be in range to play the card.
	if low.begins_with("your opponent in range chooses"):
		e.range = true
		low = low.replace("your opponent in range chooses", "your opponent chooses")
	var rr: RegEx = _rx("\\b(an opponent's hero|another friendly hero|a friendly hero|a core|that core|a wall on an empty space|a wall) in (?:range|your hero's range)\\b")
	if rr.search(low) != null:
		e.range = true
		low = rr.sub(low, "$1", true)
	m = _rx("^if you win this battle, (.*)$").search(low)
	if m != null:
		e.cond = "WIN"
		low = m.get_string(1)
	# Conditions that came with DQ1 (2026-11-22).
	m = _rx("^if there are at least (\\d+) opponent's heroes in this battle, (.*)$").search(low)
	if m != null:
		e.set_cond("OPP_COUNT", [m.get_string(1)])
		low = m.get_string(2)
	m = _rx("^if an opponent's hero(?: in this battle)? has (\\d+) power or more, (.*)$").search(low)
	if m != null:
		e.set_cond("OPP_PWR", [m.get_string(1)])
		low = m.get_string(2)
	m = _rx("^(.*?),? if an opponent's hero(?: in this battle)? has (\\d+) power or more$").search(low)
	if m != null:
		e.set_cond("OPP_PWR", [m.get_string(2)])
		low = m.get_string(1)
	m = _rx("^(.*?),? if you have more \\{([^}]+)\\} than \\{([^}]+)\\} cards in your graveyard$").search(low)
	if m != null:
		e.set_cond("GRAVE_MORE", [_trait_case("{%s}" % m.get_string(2)), _trait_case("{%s}" % m.get_string(3))])
		low = m.get_string(1)
	m = _rx("^(.*?),? if your opponent played an? \\{([^}]+)\\}(?: or \\{([^}]+)\\})? card (this turn|in this battle)$").search(low)
	if m != null:
		var played: Array = ["TURN" if m.get_string(4) == "this turn" else "BATTLE", _trait_case("{%s}" % m.get_string(2))]
		if not m.get_string(3).is_empty():
			played.append(_trait_case("{%s}" % m.get_string(3)))
		e.set_cond("OPP_PLAYED", played)
		low = m.get_string(1)
	m = _rx("^if after playing this card you have the same power as your opponent, (.*)$").search(low)
	if m != null:
		e.set_cond("PWR_TIED")
		low = m.get_string(1)
	m = _rx("^whenever (?:self|your hero) wins a battle with another friendly hero in it, (.*)$").search(low)
	if m != null:
		e.when = "BATTLE"
		e.set_cond("WIN_ALLY")
		low = m.get_string(1)
	m = _rx("^if you lose this battle and (?:your hero|self) falls below (\\d+) hp, (.*)$").search(low)
	if m != null:
		e.set_cond("LOSE_BELOW", [m.get_string(1)])
		low = m.get_string(2)
	# A condition that can change while the battle is fought (the opponent's power, what they played) is asked all
	# the time, not once as the phase starts: on a card that stays in play the line is a passive of the battle.
	if card.type != "Action" and card.type != "Combo" and e.when == "BATTLE" and ["OPP_PWR", "OPP_PLAYED"].has(e.cond):
		e.when = "PASSIVE"
	# "gets an additional +2000 Power" outside a bonus line is just the bonus.
	low = _rx("\\b(gets?|gains?) an additional ").sub(low, "$1 ")
	m = _rx("^if self (?:is|was) activated(?: this turn)?, (.*)$").search(low)
	if m != null:
		e.cond = "ACTIVATED"
		low = m.get_string(1)
	m = _rx("^(.*?),? if the equipped hero is activated$").search(low)
	if m != null:
		e.cond = "ACTIVATED"
		low = m.get_string(1)
	# ", friendly or not" only spells out what ALL_OTHER_IN_RANGE already means (Fugo).
	low = _rx(",? friendly or not$").sub(low, "")
	if low.begins_with("self may ") or low.begins_with("you may ") or low.begins_with("may "):
		e.optional = true
		low = _rx("^(?:self |you )?may (?:choose to )?").sub(low, "")
	elif low.contains(" may "):
		e.optional = true
		low = low.replace(" may ", " ")
	# An Action needs no OPTIONAL: playing the card is the "may" (fx-keywords).
	if card.type == "Action":
		e.optional = false
	if low.is_empty():
		return e
	var actions: Array[Dictionary] = _clause(low)
	if actions.is_empty():
		return null
	e.actions = actions
	# A cost change on a card that stays in play holds all the time, whatever phase the sentence opens with
	# ("Battle Phase: Your {Fire} cards that cost 3 cost 1 Energy less").
	if card.type != "Action" and card.type != "Combo" and PHASES.values().has(e.when) and actions.size() == 1 \
			and str(actions[0]["verb"]) == "COST" and not JsonUtil.as_strings(actions[0]["args"]).has("TURN"):
		e.when = "PASSIVE"
	return e


## Actions for one clause; [] when nothing matched. Clauses joined by "and" or "," are read
## one by one when the whole does not match.
static func _clause(low: String) -> Array[Dictionary]:
	var direct: Array[Dictionary] = _match(low)
	if not direct.is_empty():
		return direct
	var tail: String = ""
	var m: RegExMatch = _rx("^(.*?)( until the end of the turn| this turn)$").search(low)
	var body: String = low
	if m != null:
		body = m.get_string(1)
		tail = m.get_string(2)
	for sep: String in [" and ", ", "]:
		if not body.contains(sep):
			continue
		var parts: PackedStringArray = body.split(sep)
		var all: Array[Dictionary] = []
		for p: String in parts:
			var sub: Array[Dictionary] = _match(p.strip_edges() + tail)
			if sub.is_empty():
				all.clear()
				break
			all.append_array(sub)
		if not all.is_empty():
			return all
	return []


static func _match(low: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m: RegExMatch

	# Opponent chooses between two lists.
	m = _rx("^your opponent chooses(?: one)?: \\| (.*) \\| (.*)$").search(low)
	if m != null:
		var a: Array[Dictionary] = _clause(m.get_string(1).strip_edges().trim_suffix("."))
		var b: Array[Dictionary] = _clause(m.get_string(2).strip_edges().trim_suffix("."))
		if a.is_empty() or b.is_empty():
			return out
		out.append({"verb": "CHOOSE", "target": "OPP", "args": PackedStringArray(), "branches": [a, b]})
		return out

	# "Play this card only if you have at least 3 {Avan Style} cards in your graveyard." (2026-11-22)
	m = _rx("^play this card only (?:if|while) (.+)$").search(low)
	if m != null:
		var need: String = m.get_string(1)
		var g: RegExMatch = _rx("^you have at least (\\d+) \\{([^}]+)\\} cards? in your graveyard$").search(need)
		if g != null:
			return [_act("REQUIRE", "", ["GRAVE", "{%s}" % g.get_string(2), g.get_string(1)])]
		if _rx("^(?:your hero|self) is on a stage$").search(need) != null:
			return [_act("REQUIRE", "", ["ON_STAGE"])]
		if _rx("^you claimed a stage last turn$").search(need) != null:
			return [_act("REQUIRE", "", ["CLAIMED_LAST_TURN"])]
		return out
	m = _rx("^this card costs (\\d+) (?:energy )?(less|more)(?: to play)?$").search(low)
	if m != null:
		return [_act("OWN_COST", "", [("-" if m.get_string(2) == "less" else "") + m.get_string(1)])]

	# "As an additional cost, take 3 DMG." or "…, your Hero takes 3 DMG." (Marko 2026-11-05).
	m = _rx("^as an additional cost, (?:take|your hero takes|self takes) (\\d+) dmg$").search(low)
	if m != null:
		return [_act("COST_DAMAGE", "", [m.get_string(1)])]

	# Heroes picked out by a tag (2026-11-22): "A friendly Hero with {Brave Hero} in this Battle gets +5000 Power",
	# "Your {Dark Army} Heroes in this Battle get +3000 Power".
	m = _rx("^a friendly hero with \\{([^}]+)\\} in this battle (?:gets?|gains?) \\+(\\d+) (\\S+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(3)):
		return [_act("BUFF", "ALL_FRIENDLY_IN_BATTLE", [STAT_WORDS[m.get_string(3)], m.get_string(2), "PICK", "WITH", "{%s}" % m.get_string(1)])]
	m = _rx("^another friendly hero with \\{([^}]+)\\} in this battle (?:gets?|gains?) \\+(\\d+) (\\S+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(3)):
		return [_act("BUFF", "FRIENDLY", [STAT_WORDS[m.get_string(3)], m.get_string(2), "WITH", "{%s}" % m.get_string(1)])]
	m = _rx("^your \\{([^}]+)\\} heroes in this battle (?:gets?|gains?) \\+(\\d+) (\\S+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(3)):
		return [_act("BUFF", "ALL_FRIENDLY_IN_BATTLE", [STAT_WORDS[m.get_string(3)], m.get_string(2), "WITH", "{%s}" % m.get_string(1)])]
	# "Each of your {Dark Army} Heroes may pay 1 HP to get +2000 Power" (the "may" is already taken off): the ones in
	# the battle that can spare it pay, and get the bonus.
	m = _rx("^each of your \\{([^}]+)\\} heroes pays? (\\d+) hp to (?:gets?|gains?) \\+(\\d+) (\\S+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(4)):
		return [_act("PAY_HP", "ALL_FRIENDLY_IN_BATTLE", [m.get_string(2), "WITH", "{%s}" % m.get_string(1)]),
			_act("BUFF", "PAID", [STAT_WORDS[m.get_string(4)], m.get_string(3)])]
	# Tags gained in the match: "The equipped Hero gains {Mage}", "Your Heroes gain {Brave Hero} until the end of the turn",
	# "the equipped Hero gets +2 Range and gains {Mage} until the end of the turn".
	m = _rx("^(.*?)\\s*(?:gets?|gains?) \\+(\\d+) (\\S+) and gains? \\{([^}]+)\\}( until the end of the turn| this turn)?$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(3)) and not _subject(m.get_string(1)).is_empty():
		var both: String = _subject(m.get_string(1))
		var lasts: Array = ["TURN"] if not m.get_string(5).is_empty() else []
		return [_act("BUFF", both, [STAT_WORDS[m.get_string(3)], m.get_string(2)] + lasts), _act("GAIN_TAG", both, ["{%s}" % m.get_string(4)] + lasts)]
	m = _rx("^(.*?)\\s*gains? \\{([^}]+)\\}( until the end of the turn| this turn)?$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		return [_act("GAIN_TAG", _subject(m.get_string(1)), ["{%s}" % m.get_string(2)] + (["TURN"] if not m.get_string(3).is_empty() else []))]
	if _rx("^(?:you )?put this assist into the graveyard$").search(low) != null:
		return [_act("SACRIFICE", "", [])]
	if _rx("^the first time one of your heroes would be ko'd, they stay at 1 hp instead$").search(low) != null:
		return [_act("SAVE_KO", "ALL_FRIENDLY", [])]
	m = _rx("^(.*?)\\s*loses this battle without taking dmg$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		return [_act("STATUS", _subject(m.get_string(1)), ["FLEE", "TURN"])]
	m = _rx("^(.*?)\\s*heals? (\\d+) hp at the end of the turn$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		return [_act("HEAL_LATER", _subject(m.get_string(1)), [m.get_string(2)])]
	# Moves that do not walk (2026-11-22).
	m = _rx("^(?:your hero|self) moves? to an empty space up to (\\d+) spaces? away$").search(low)
	if m != null:
		return [_act("TELEPORT", "SELF", [m.get_string(1)])]
	if _rx("^(?:they|your hero|self) (?:cannot|can't) roll this turn$").search(low) != null:
		return [_act("STATUS", "SELF", ["NO_ROLL", "TURN"])]
	if _rx("^move another friendly hero to an empty space on a stage in range$").search(low) != null:
		return [_act("TELEPORT", "FRIENDLY", ["STAGE"])]
	m = _rx("^(?:your hero|self) moves? (\\d+) spaces? towards the nearest opponent's hero$").search(low)
	if m != null:
		return [_act("APPROACH", "", [m.get_string(1)])]
	if _rx("^at the end of the turn, return (?:your hero|self) to where (?:they were|it was|he was|she was) at the start of the battle phase$").search(low) != null:
		return [_act("RETURN_LATER", "SELF", [])]
	m = _rx("^knock(?:back)? each hero on (?:it|this stage) (?:back )?(\\d+) spaces? in a random direction$").search(low)
	if m != null:
		return [_act("KNOCKBACK", "EACH_HERO", [m.get_string(1), "RANDOM"])]
	# Stages.
	m = _rx("^remove (\\d+) of your opponent's energy from (?:that|this|the) stage$").search(low)
	if m != null:
		return [_act("DRAIN_STAGE", "", [m.get_string(1)])]
	if _rx("^for the rest of the match, your opponent (?:can't|cannot) play battle phase cards for their heroes standing on (?:this|that) stage$").search(low) != null:
		return [_act("CURSE_STAGE", "", [])]
	if _rx("^reveal one of your opponent's stages(?: in range)?$").search(low) != null:
		return [_act("REVEAL_STAGE", "", [])]
	# The opponent's last card, undone.
	m = _rx("^if the last battle phase card your opponent played (?:is|was) an? \\{([^}]+)\\} card, put it into the graveyard$").search(low)
	if m != null:
		return [_act("NEGATE_LAST", "", ["{%s}" % m.get_string(1)])]
	m = _rx("^if the last battle phase card your opponent played was played for a hero with (\\d+) (?:or more range|range or more), put it into the graveyard$").search(low)
	if m != null:
		return [_act("NEGATE_LAST", "", ["RANGE", m.get_string(1)])]
	# Assists taken and gained.
	if _rx("^put one of your opponent's assists into their graveyard$").search(low) != null:
		return [_act("REMOVE_ASSIST", "OPP", [])]
	if _rx("^gain the assist you removed from your opponent$").search(low) != null:
		return [_act("GAIN_ASSIST", "", [])]
	m = _rx("^equip this to another friendly hero(?: with \\{([^}]+)\\})?$").search(low)
	if m != null:
		return [_act("EQUIP_OTHER", "", ["{%s}" % m.get_string(1)] if not m.get_string(1).is_empty() else [])]
	# Evolutions with a catch.
	if _rx("^if self rolls, this evolution goes to the graveyard$").search(low) != null:
		return [_act("STATUS", "SELF", ["BRITTLE"])]
	if _rx("^no cards can be played for self$").search(low) != null:
		return [_act("STATUS", "SELF", ["NO_CARDS"])]
	if _rx("^if this evolution is removed, self is ko'd$").search(low) != null:
		return [_act("STATUS", "SELF", ["KO_IF_REMOVED"])]
	if _rx("^as an additional cost, deactivate a core on (?:your hero|self)$").search(low) != null:
		return [_act("DEACTIVATE_CORE", "SELF", ["1"])]
	m = _rx("^pay (\\d+) energy$").search(low)
	if m != null:
		return [_act("PAY", "", [m.get_string(1)])]
	# "Another friendly Hero has 0 Power and cannot take DMG this turn" (Kaclang).
	m = _rx("^(.*?)\\s*has 0 power and (?:cannot|can't) take dmg this turn$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		return [_act("STATUS", _subject(m.get_string(1)), ["STONE", "TURN"])]
	# "KO an Opponent's Hero with 1 HP" / "Your Hero is KO'd during the End Phase".
	m = _rx("^ko (.+?)(?: with (\\d+) hp(?: or less)?)?$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		return [_act("KO", _subject(m.get_string(1)), ["HP", m.get_string(2)] if not m.get_string(2).is_empty() else [])]
	m = _rx("^(.*?)\\s*is ko'd during the end phase$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		return [_act("STATUS", _subject(m.get_string(1)), ["DOOMED", "TURN"])]
	# "… cannot be activated next turn" / "… for 2 turns, or until Flazzard is KO'd or ringed out" (the hero whose
	# card it is; then it ends early when that hero leaves the map).
	m = _rx("^(.*?)\\s*(?:cannot|can't) be activated (?:next turn|for (\\d+) turns?)(,? or until .+ is ko'd or ringed out)?$").search(low)
	if m != null and not _subject(m.get_string(1)).is_empty():
		var still: Array = ["STUN", str((m.get_string(2).to_int() if not m.get_string(2).is_empty() else 1) + 1)]
		if not m.get_string(3).is_empty():
			still.append("LINKED")
		return [_act("STATUS", _subject(m.get_string(1)), still)]

	# Stat bonuses: "<subject> gains +2000 Power [and +1 DMG] [for every X] [until the end of the turn]"
	m = _rx("^(.*?)(?:gains?|has|have|gets?)?\\s*((?:[+-]\\d+ (?:power|pwr|\\[pwr\\]|dmg|damage|\\[dmg\\]|kb|knockback|\\[kb\\]|range|rng|\\[rng\\]|hp|\\[hp\\])(?:,? and |, )?)+)(?: for (?:every|each) (.+?))?( until the end of the turn| this turn)?$").search(low)
	if m != null:
		var target: String = _subject(m.get_string(1))
		if not target.is_empty():
			var per: PackedStringArray = _counter(m.get_string(3))
			if m.get_string(3).is_empty() or not per.is_empty():
				var dur: bool = not m.get_string(4).is_empty()
				for pair: RegExMatch in _rx("([+-]\\d+) (power|pwr|\\[pwr\\]|dmg|damage|\\[dmg\\]|kb|knockback|\\[kb\\]|range|rng|\\[rng\\]|hp|\\[hp\\])").search_all(m.get_string(2)):
					var args: Array = [STAT_WORDS[pair.get_string(2)], pair.get_string(1).trim_prefix("+")]
					if dur:
						args.append("TURN")
					if not per.is_empty():
						args.append("PER")
						args.append_array(per)
					out.append(_act("BUFF", target, args))
				return out

	# "takes -1 DMG from all sources", "takes 1 less DMG from each source" (Kaido, 2026-11-05)
	m = _rx("^(.*?)\\s*takes? (?:([+-]\\d+) dmg from (?:all|each|every) sources?|(\\d+) (less|more) dmg(?: from (?:all|each|every) sources?)?)( this turn)?$").search(low)
	if m != null:
		var target: String = _subject(m.get_string(1))
		if not target.is_empty():
			var n: String = m.get_string(2).trim_prefix("+") if not m.get_string(2).is_empty() else ("-" if m.get_string(4) == "less" else "") + m.get_string(3)
			var args: Array = [n]
			if not m.get_string(5).is_empty():
				args.append("TURN")
			return [_act("DAMAGE_MOD", target, args)]

	m = _rx("^(.*?)\\s*takes? (\\d+ dmg|dmg)( that (?:can't|cannot) be (?:reduced|blocked))?$").search(low)
	if m != null:
		var target: String = _subject(m.get_string(1))
		if not target.is_empty():
			var n: String = m.get_string(2).trim_suffix(" dmg")
			var args: Array = [n.to_upper()]
			if not m.get_string(3).is_empty():
				args.append("TRUE")
			return [_act("DAMAGE", target, args)]

	m = _rx("^(?:deactivate a core to )?(.*?)\\s*heals? (\\d+) hp$").search(low)
	if m == null:
		# "heal a friendly Hero 2 HP": verb first, then the target.
		m = _rx("^(?:deactivate a core to )?heal (.+?) (\\d+) hp$").search(low)
	if m != null:
		var target: String = _subject(m.get_string(1))
		if not target.is_empty():
			if low.begins_with("deactivate a core to "):
				out.append(_act("DEACTIVATE_CORE", "SELF", ["1"]))
			out.append(_act("HEAL", target, [m.get_string(2)]))
			return out

	m = _rx("^(.*?)\\s*moves? (?:up to )?(\\d+) spaces?$").search(low)
	if m != null:
		# Only the card's own hero moves for now; group moves need per-hero choices.
		if _subject(m.get_string(1)) == "SELF":
			return [_act("MOVE", "SELF", [m.get_string(2)])]

	# "Knockback an Opponent's Hero 3 spaces, away from your Hero" / "Knock an Opponent's Hero back 3 spaces"
	m = _rx("^knock(?:back)? an opponent's hero (?:back )?(\\d+) spaces?(?:,? (?:in the opposite direction of your hero|away from (?:your hero|you)))?$").search(low)
	if m != null:
		return [_act("KNOCKBACK", "ENEMY", [m.get_string(1), "AWAY"])]
	# "Swap your Hero with another friendly Hero that is in an Opponent's Hero's Range" (Intercept)
	m = _rx("^swap your hero with (?:another|a) friendly hero( that is in an opponent's hero's range)?$").search(low)
	if m != null:
		return [_act("SWAP", "FRIENDLY", ["ENGAGED"] if not m.get_string(1).is_empty() else [])]
	# "Move a Core up to 2 spaces" (Life Giver); the trap sentence after it adds TRAP_CORE.
	m = _rx("^move a core up to (\\d+) spaces?$").search(low)
	if m != null:
		return [_act("PICK_CORE", "", []), _act("MOVE_CORE", "", [m.get_string(1)])]
	m = _rx("^most energy pick for \\+(\\d+) (\\w+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(2)):
		return [_act("BUFF", "MOST_ENERGY", [STAT_WORDS[m.get_string(2)], m.get_string(1), "PICK"])]
	m = _rx("^most assists pick for \\+(\\d+) (\\w+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(2)):
		return [_act("BUFF", "MOST_ASSISTS", [STAT_WORDS[m.get_string(2)], m.get_string(1), "PICK"])]
	m = _rx("^hand duel for \\+(\\d+) (\\w+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(2)):
		return [_act("DUEL_HAND", "", [STAT_WORDS[m.get_string(2)], m.get_string(1), "PICK"])]
	m = _rx("^duel for \\+(\\d+) (\\w+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(2)):
		return [_act("DUEL_TOP", "", [STAT_WORDS[m.get_string(2)], m.get_string(1), "PICK"])]
	# "Opponent's Heroes in Range can't claim a Stage this turn" (Conqueror's Haki, 2026-11-05)
	if _rx("^(?:your )?opponent's heroes in range (?:can't|cannot) claim a stage this turn$").search(low) != null:
		return [_act("NO_CLAIM", "ALL_ENEMY_IN_RANGE", [])]
	if _rx("^(?:your )?opponent's heroes (?:can't|cannot) claim a stage this turn$").search(low) != null:
		return [_act("NO_CLAIM", "OPP", [])]
	# "deactivate a Core to play a {Sword} Equipment with a cost of 3 or less without paying its cost" (Zoro)
	# The cost may name Energy ("a cost of 2 Energy or less"), the kind of card may be left out ("a {Mage} card"), and
	# the cost may be the verb ("that costs 3 Energy or less": the form of the text guide since 2026-12-09).
	m = _rx("^(?:deactivate a core to )?play an? (?:\\{([^}]+)\\} )?(?:(action|equipment|assist)|card)?(?: card)? ?(?:with a cost of|that costs?) (\\d+)(?: energy)? or less (?:without paying its cost|for free)$").search(low)
	if m != null:
		var args: Array = [m.get_string(3)]
		if not m.get_string(1).is_empty():
			args.append("{%s}" % m.get_string(1))
		if not m.get_string(2).is_empty():
			args.append(m.get_string(2).capitalize())
		if low.begins_with("deactivate a core to "):
			out.append(_act("DEACTIVATE_CORE", "SELF", ["1"]))
		out.append(_act("FREE_PLAY", "", args))
		return out
	m = _rx("^make an opponent's hero move (\\d+) spaces? towards (?:you|your hero)$").search(low)
	if m != null:
		return [_act("KNOCKBACK", "ENEMY", [m.get_string(1), "TOWARDS"])]

	m = _rx("^(.*?)\\s*(?:is )?immune to knockback( this turn)?$").search(low)
	if m != null:
		var target: String = _subject(m.get_string(1))
		if not target.is_empty():
			return [_act("STATUS", target, ["IMMUNE_KB", "TURN"])]

	# "Move a Stage you are standing on up to 5 spaces (It may be placed outside of the central area but not in 3
	# space of another Stage)." (MOVE_STAGE, DQ2): the brackets say what the verb does anyway.
	m = _rx("^move (?:a|the) stage (?:you are|your hero is|self is) standing on up to (\\d+) spaces?(?:\\s*\\(.*\\))?$").search(low)
	if m != null:
		return [_act("MOVE_STAGE", "", [m.get_string(1)])]

	# "This turn, when your Hero Rolls, their ball passes through other balls and Walls and doesn't pick up Cores."
	# (GHOST, DQ2).
	if _rx("^(?:this turn,? )?when (?:your hero|self) rolls,? (?:their|its|his|her) ball passes through other balls and walls and (?:doesn't|does not) pick up cores$").search(low) != null:
		return [_act("STATUS", "SELF", ["GHOST", "TURN"])]

	# "Flazzard ignores Terrain, except Ramp" / "The Terrain of a Stage your Hero stands on becomes Fire" (2026-11-22).
	m = _rx("^(.*?)\\s*ignores? terrain,? except ramps?$").search(low)
	if m != null:
		var target: String = _subject(m.get_string(1))
		if not target.is_empty():
			return [_act("STATUS", target, ["IGNORE_TERRAIN"])]
	m = _rx("^the terrain of (?:a|the) stage (?:your hero|self) stands on becomes (ice|mud|ramp|wind|fire)(?: terrain)?$").search(low)
	if m != null:
		return [_act("TERRAIN", "", [m.get_string(1).to_upper()])]

	# Companions (GDD 10, 2026-11-21): "place Coco Jumbo next to your Hero", "A friendly Hero within 1 space may
	# pay 1 Energy to hide inside" (the "may" is already taken off), "It moves up to 2 spaces in a random direction".
	if _rx("^place .+ next to your hero$").search(low) != null:
		return [_act("COMPANION", "", [])]
	m = _rx("^a friendly hero within (\\d+) spaces? (?:pays? (\\d+) energy to )?hides? inside$").search(low)
	if m != null:
		return [_act("HIDE", "", [m.get_string(1), m.get_string(2)] if not m.get_string(2).is_empty() else [m.get_string(1)])]
	m = _rx("^it moves (?:up to )?(\\d+) spaces? in a random direction$").search(low)
	if m != null:
		return [_act("WANDER", "", [m.get_string(1)])]

	m = _rx("^place a wall(?: on an empty space)?(?: \\(line of (\\d+)\\))?$").search(low)
	if m != null:
		return [_act("WALL", "", [m.get_string(1)] if not m.get_string(1).is_empty() else [])]
	if low == "reveal a core":
		return [_act("REVEAL_CORE", "", [])]
	if low == "activate a core":
		return [_act("ACTIVATE_CORE", "", [])]
	m = _rx("^deactivate (?:a core|up to (\\d+) cores)$").search(low)
	if m != null:
		# "up to N": the player picks how many (UPTO); PER COUNT after it counts the ones taken.
		return [_act("DEACTIVATE_CORE", "SELF", [m.get_string(1), "UPTO"] if not m.get_string(1).is_empty() else ["1"])]

	# Energy: "gain 2 Energy" / "lose 2 Energy" (2026-11-05; charge / discharge still read), "they lose …" is the opponent.
	m = _rx("^(?:you |they |your opponent )?(?:must )?(gain|lose|charge|discharge) (\\d+) energy$").search(low)
	if m != null:
		var who: String = "OPP" if low.begins_with("they ") or low.begins_with("your opponent ") else "ME"
		var verb: String = "CHARGE" if m.get_string(1) in ["gain", "charge"] else "DISCHARGE"
		return [_act(verb, who, [m.get_string(2)])]

	# "Your {Haki} cards cost 1 less to play", "Your Equipment cards cost 1 Energy less", "Your {Fire} and {Explosion}
	# cards that cost 3 cost 1 Energy less" (2026-11-22: several tags, a card type, a printed cost).
	m = _rx("^your (?:\\{([^}]+)\\}(?: (?:and|or) \\{([^}]+)\\})? )?(equipment |evolution |action |assist )?cards(?: that cost (\\d+)(?: energy)?)? cost (\\d+) (?:energy )?(less|more)(?: to play)?$").search(low)
	if m != null:
		var cost_args: Array = [("-" if m.get_string(6) == "less" else "") + m.get_string(5)]
		for g: int in [1, 2]:
			if not m.get_string(g).is_empty():
				cost_args.append("{%s}" % m.get_string(g))
		if not m.get_string(3).is_empty():
			cost_args.append(m.get_string(3).strip_edges().to_upper())
		if not m.get_string(4).is_empty():
			cost_args.append_array(["COSTS", m.get_string(4)])
		return [_act("COST", "ME", cost_args)]
	m = _rx("^your combos cost (\\d+) (?:energy )?(less|more)$").search(low)
	if m != null:
		return [_act("COST", "ME", [("-" if m.get_string(2) == "less" else "") + m.get_string(1), "COMBO"])]
	# "{Mage} cards played for Dai cost 1 Energy less", "{Fire} and {Explosion} cards played for Hadlar that cost 3 Energy
	# cost 1 Energy less" (2026-12-30).
	m = _rx("^\\{([^}]+)\\}(?: (?:and|or) \\{([^}]+)\\})? cards played for (?:self|the equipped hero)(?: that cost (\\d+)(?: energy)?)? cost (\\d+) (?:energy )?(less|more)$").search(low)
	if m != null:
		var for_args: Array = [("-" if m.get_string(5) == "less" else "") + m.get_string(4), "{%s}" % m.get_string(1)]
		if not m.get_string(2).is_empty():
			for_args.append("{%s}" % m.get_string(2))
		if not m.get_string(3).is_empty():
			for_args.append_array(["COSTS", m.get_string(3)])
		for_args.append("FOR_SELF")
		return [_act("COST", "ME", for_args)]
	# Healing (2026-11-22).
	m = _rx("^cards played for (self|the equipped hero) heal an additional (\\d+) hp$").search(low)
	if m != null:
		return [_act("HEAL_MOD", "SELF" if m.get_string(1) == "self" else "EQUIPPED", [m.get_string(2), "BY"])]
	m = _rx("^whenever a hero on this stage is healed, they heal an additional (\\d+) hp$").search(low)
	if m != null:
		return [_act("HEAL_MOD", "EACH_HERO", [m.get_string(1)])]
	m = _rx("^(.*?)\\s*heals? to full hp$").search(low)
	if m != null:
		var full: String = _subject(m.get_string(1))
		if not full.is_empty():
			return [_act("HEAL", full, ["FULL"])]
	# Cards played later (2026-11-22).
	m = _rx("^the next \\{([^}]+)\\} card you play this turn gets (?:an additional )?\\+(\\d+) (\\S+)$").search(low)
	if m != null and STAT_WORDS.has(m.get_string(3)):
		return [_act("NEXT_CARD", "", ["{%s}" % m.get_string(1), STAT_WORDS[m.get_string(3)], m.get_string(2)])]
	# "... give 1000 less Power for each 4 {Dark Army} cards in your graveyard" (Hyunckel, 2026-12-02): PER as on BUFF.
	m = _rx("^weaken card (\\d+)(?: per (.+))?$").search(low)
	if m != null:
		var weaken: Array = [m.get_string(1)]
		if not m.get_string(2).is_empty():
			var per_w: PackedStringArray = _counter(m.get_string(2))
			if per_w.is_empty():
				return []
			weaken.append("PER")
			weaken.append_array(per_w)
		return [_act("WEAKEN_CARD", "", weaken)]
	m = _rx("^(?:then )?put (\\d+|a) cards? from your hand (?:to|on) the bottom of your deck$").search(low)
	if m != null:
		for _i: int in (m.get_string(1).to_int() if m.get_string(1).is_valid_int() else 1):
			out.append(_act("BOTTOM", "ME", ["1"]))
		return out
	m = _rx("^your opponent's cards (?:have \\+(\\d+) cost|cost (\\d+) (?:energy )?more)$").search(low)
	if m != null:
		return [_act("COST", "OPP", [m.get_string(1) if not m.get_string(1).is_empty() else m.get_string(2)])]
	# "All of your Opponent's Battle Phase cards cost 2 more Energy this turn" / "… cost 2 Energy more this turn"
	m = _rx("^(?:all of )?your opponent's (\\w+) phase cards cost (\\d+) (?:more energy|energy more)( this turn)?$").search(low)
	if m != null:
		var args: Array = [m.get_string(2), m.get_string(1).to_upper()]
		if not m.get_string(3).is_empty():
			args.append("TURN")
		return [_act("COST", "OPP", args)]

	m = _rx("^(?:you )?roll (?:the activated hero|self|him|her|this hero) (?:again|one additional time)(?: when activated)?$").search(low)
	if m != null:
		return [_act("ROLL_AGAIN", "", [])]
	m = _rx("^(?:you may )?(?:reverse (?:the|this) roll|return (?:the activated hero|self|him|her|this hero) to where (?:it|he|she) (?:was|stood) before (?:the|this) roll)$").search(low)
	if m != null:
		return [_act("REVERSE_ROLL", "", [])]

	if low == "your opponent must discard a card":
		return [_act("DISCARD", "OPP", ["1"])]
	# The token is named here; CardCatalog puts its card id in once every card is loaded (CardDef.resolve_tokens).
	m = _rx("^(?:then )?(?:you )?create token #(\\d+) x(\\d+)$").search(low)
	if m != null and m.get_string(1).to_int() < _token_names.size():
		var made: Array = ["{%s}" % _token_names[m.get_string(1).to_int()]]
		if m.get_string(2).to_int() > 1:
			made.append(m.get_string(2))
		return [_act("TOKEN", "ME", made)]
	m = _rx("^(?:you )?draw (\\d+|a) cards?$").search(low)
	if m != null:
		return [_act("DRAW", "ME", [m.get_string(1) if m.get_string(1).is_valid_int() else "1"])]
	if _rx("^remove (?:an|the top) evolution from (?:your|the|an) opponent's hero(?: in this battle)?$").search(low) != null:
		return [_act("REMOVE_EVO", "ENEMY", [])]
	# "After your Hero's roll, you may roll them again" (Gomu Gomu no Rocket; "may" was read above)
	if _rx("^after (?:your hero's|self's|the activated hero's|their) roll,? (?:you )?roll (?:them|him|her|it|again|self|the activated hero) ?(?:again)?$").search(low) != null:
		return [_act("ROLL_AGAIN", "", [])]
	m = _rx("^your opponent cannot (?:take|claim) a stage this turn$").search(low)
	if m != null:
		return [_act("NO_CLAIM", "OPP", [])]
	# "the Opponent's Hero in this Battle takes all of the damage" (Divine Departure, 2026-11-05).
	m = _rx("^(?:your |the )?opponent's hero(?: in this battle)? takes all (?:of )?(?:this battle's |the )?(?:battle )?(?:damage|dmg)$").search(low)
	if m != null:
		return [_act("FULL_HIT", "OPP", [])]
	return out


## Target for a sentence subject; "" when the subject is unknown.
static func _subject(raw: String) -> String:
	var s: String = raw.strip_edges().trim_suffix(",").strip_edges()
	if not _named.is_empty() and s == _named:
		return "NAMED"
	match s:
		"", "self", "this hero", "your hero", "he", "she", "you", "self's", "i":
			return "SELF"
		"the equipped hero", "equipped hero":
			return "EQUIPPED"
		"an opponent's hero", "your opponent's hero", "their hero", "the opponent's hero", "they", \
				"an opponent's hero in this battle", "your opponent's hero in this battle", "the opponent's hero in this battle":
			return "ENEMY"
		"a friendly hero", "friendly hero", "another friendly hero":
			return "FRIENDLY"
		"your hero or another friendly hero", "your hero or a friendly hero", "self or another friendly hero", \
				"he or another friendly hero", "she or another friendly hero":
			return "SELF_OR_FRIENDLY"
		"the hero it was played for":
			return "CARD_HERO"
		"all friendly heroes", "all friendly characters", "friendly heroes", "your heroes", "each of your heroes", "all of your heroes":
			return "ALL_FRIENDLY"
		"all other heroes in range", "all other heroes in self's range":
			return "ALL_OTHER_IN_RANGE"
		"all friendly heroes in range", "all friendly characters in self's range", "all friendly heroes in self's range", "all friendly characters in range", \
				"other friendly heroes in range", "other friendly heroes in self's range", "all other friendly heroes in range", "all other friendly heroes in self's range":
			return "ALL_FRIENDLY_IN_RANGE"
		"each of your heroes in this battle", "all of your heroes in this battle", "your heroes in this battle", "all your heroes in this battle", "each of your heroes in the battle":
			return "ALL_FRIENDLY_IN_BATTLE"
		"each hero", "all heroes", "each hero on this stage", "all heroes on this stage", "every hero on this stage", "each hero on it":
			return "EACH_HERO"
		"the hero with more hp", "the hero on this stage with the most hp", "the hero with the most hp on this stage":
			return "MOST_HP"
		"the hero with more power", "the hero on this stage with the most power", "the hero with the most power on this stage":
			return "MOST_PWR"
		"the hero whose player has more energy", "the hero whose player has the most energy":
			return "MOST_ENERGY"
	return ""


## PER counter for "for every X"; [] when unknown.
static func _counter(raw: String) -> PackedStringArray:
	var s: String = raw.strip_edges()
	if s.is_empty():
		return PackedStringArray()
	var m: RegExMatch = _rx("^\\{([^}]+)\\} (?:equipped|they have equipped|equipped to them)$").search(s)
	if m != null:
		return PackedStringArray(["TRAIT_EQUIPPED", "{%s}" % m.get_string(1)])
	m = _rx("^equipped \\{([^}]+)\\}(?: they have)?$").search(s)
	if m != null:
		return PackedStringArray(["TRAIT_EQUIPPED", "{%s}" % m.get_string(1)])
	if _rx("^activated core(?: they have)?$").search(s) != null:
		return PackedStringArray(["CORES"])
	# "for each deactivated Core" after "deactivate up to N Cores": how many were taken.
	if _rx("^deactivated core$").search(s) != null:
		return PackedStringArray(["COUNT"])
	m = _rx("^(\\d+) missing hp$").search(s)
	if m != null:
		return PackedStringArray(["MISSING_HP", m.get_string(1)])
	if _rx("^(?:charged )?energy(?: their player has)?$").search(s) != null:
		return PackedStringArray(["ENERGY"])
	# DQ1 (2026-11-22): opponents in the battle, the hero's HP, cards of a tag in the graveyard.
	if _rx("^opponent's hero in (?:this|the) battle$").search(s) != null:
		return PackedStringArray(["OPP_IN_BATTLE"])
	if _rx("^hp (?:they have|(?:he|she|it) has|self has)$").search(s) != null:
		return PackedStringArray(["HP"])
	if _rx("^(?:hp (?:they are|(?:he|she|it) is|self is) missing|missing hp)$").search(s) != null:
		return PackedStringArray(["MISSING_HP", "1"])
	m = _rx("^(?:(\\d+) )?\\{([^}]+)\\} cards? in your graveyard$").search(s)
	if m != null:
		return PackedStringArray(["GRAVE", _trait_case("{%s}" % m.get_string(2)), m.get_string(1) if not m.get_string(1).is_empty() else "1"])
	# "friendly Hero who has 5 or less HP" / "with 5 HP or less"; "other" leaves the hero itself out.
	m = _rx("^(other )?friendly (?:character|hero) (?:who has (\\d+) (?:or less hp|hp or less)|with (\\d+) hp or less)$").search(s)
	if m != null:
		var n: String = m.get_string(2) if not m.get_string(2).is_empty() else m.get_string(3)
		return PackedStringArray(["LOW_HP_OTHER_FRIENDLY" if not m.get_string(1).is_empty() else "LOW_HP_FRIENDLY", n])
	return PackedStringArray()


static func _act(verb: String, target: String, args: Array) -> Dictionary:
	var packed := PackedStringArray()
	for a: Variant in args:
		packed.append(_trait_case(str(a)))
	# A hero spoken of by name: the player's heroes called that (or carrying it as a tag).
	if target == "NAMED":
		packed.append_array(PackedStringArray(["WITH", "{%s}" % _named_spelt]))
		return {"verb": verb, "target": "ALL_FRIENDLY", "args": packed}
	return {"verb": verb, "target": target, "args": packed}


## "{sword}" back to "{Sword}" as the card wrote it.
static func _trait_case(token: String) -> String:
	if not token.begins_with("{"):
		return token
	var name: String = token.trim_prefix("{").trim_suffix("}")
	for t: String in _traits:
		if t.to_lower() == name.to_lower():
			return "{%s}" % t
	return token


static func _rx(pattern: String) -> RegEx:
	if not _re.has(pattern):
		var r := RegEx.new()
		r.compile(pattern)
		_re[pattern] = r
	return _re[pattern]
