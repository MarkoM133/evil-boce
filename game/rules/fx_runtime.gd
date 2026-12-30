class_name FxRuntime
extends RefCounted
## Runs FxEffects against a GameState: triggered effects at phase start, optional abilities,
## Action cards as they are played, deferred "if you win" effects, stage reveals, and the
## passive modifiers the engine asks about (stats, damage taken, card cost).
##
## A running effect that needs a choice pushes a "choose" decision onto state.pending with
## everything it needs to carry on (the fx line, the action index, the choices so far), so a
## saved state resumes cleanly. Context `ctx`: {"player": slot, "hero": self hero id or "",
## "card": card id, "stage": stage id or ""}.

const DECISION_CHOOSE: String = "choose"

var engine: RulesEngine


## Set while OPP_PWR reads the opponents' power (see cond_holds).
var _pwr_guard: bool = false
## Set by an action that handed the rest of its effect on to an effect of its own (_hand_on): run() stops there.
var _handed_on: bool = false
## The effects of an opponent's card run for the player who copied it (COPY_LAST): what the card asks as a price is not
## asked again.
var _copying: bool = false


func _init(engine_: RulesEngine) -> void:
	engine = engine_


# =====================================================================================
# Sources: every card in play that can carry effects
# =====================================================================================

## {"card": CardDef, "hero": HeroState or null, "player": slot, "stage": StageState or null}
func sources(s: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var order: PackedInt32Array = PackedInt32Array()
	var slot: int = s.initiative
	for _i: int in s.players.size():
		order.append(slot)
		slot = (slot + 1) % s.players.size()
	for sl: int in order:
		for h: HeroState in s.heroes_of(sl):
			# A hero hidden in a companion is off the table: its ability and equipment do nothing meanwhile.
			if h.is_ko() or h.is_hidden():
				continue
			# The ability it has now: its own card's, or this turn one a card gave it in its place (COPY_ABILITY).
			var card: CardDef = engine.ability_card(s, h)
			# Its ability does not work while its own Virus Cloud is on the map.
			if card != null and not engine.ability_off(s, h):
				out.append({"card": card, "hero": h, "player": sl, "stage": null})
			for eid: String in h.equipment:
				var e: CardDef = engine.catalog.get_card(eid)
				# Equipment a temporary form does not fit stays on, without its effect.
				if e != null and engine.equipment_works(h, eid):
					out.append({"card": e, "hero": h, "player": sl, "stage": null})
		for aid: String in s.player(sl).assists:
			var a: CardDef = engine.catalog.get_card(aid)
			if a != null:
				out.append({"card": a, "hero": null, "player": sl, "stage": null})
		# A table combo that stays is a card in play on its hero.
		for held: Dictionary in s.player(sl).table_combos:
			var combo: CardDef = engine.catalog.get_card(str(held.get("combo", "")))
			var wearer: HeroState = s.hero(str(held.get("hero", "")))
			var there: bool = wearer != null and not wearer.is_ko() and not wearer.is_hidden()
			# One that lasts while named cards are in play needs no hero.
			if combo != null and (there or not RulesEngine.combo_lasts_with(combo).is_empty()):
				out.append({"card": combo, "hero": wearer if there else null, "player": sl, "stage": null})
	for st: StageState in s.stages:
		if st.placed and st.revealed and not st.is_claimed():
			var c: CardDef = engine.catalog.get_card(st.card_id)
			if c != null:
				out.append({"card": c, "hero": null, "player": -1, "stage": st})
	return out


static func _ctx_of(src: Dictionary) -> Dictionary:
	var h: HeroState = src["hero"]
	var st: StageState = src["stage"]
	var card: CardDef = src["card"]
	return {"player": src["player"], "hero": h.id if h != null else "", "card": card.id, "stage": st.id if st != null else ""}


# =====================================================================================
# Triggers and abilities
# =====================================================================================

## Fires every non-optional effect whose WHEN is this phase (heroes, equipment, assists).
func fire_phase(s: GameState, phase: String) -> void:
	var when: String = phase.to_upper()
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		if src["stage"] != null:
			continue
		# An assist's Battle effect is about "your Hero" in a battle: it fires per battle.
		if when == "BATTLE" and src["hero"] == null:
			continue
		for e: FxEffect in card.effects_when(when):
			# A walk in place of the throw is not fired: its player picks it where an aim goes (RulesEngine.walk_options).
			if e.optional or e.has_verb("WALK"):
				continue
			var ctx: Dictionary = _ctx_of(src)
			if not cond_ok(s, ctx, e):
				continue
			if e.before_hits():
				continue  # read off the table as the battle is won (won_first)
			if e.waits_for_battle() and not e.arms_on_play():
				s.deferred.append({"player": ctx["player"], "hero": ctx["hero"], "fx": e.line, "ctx": ctx})
				continue
			# A hero's own ability that fires by itself ("If Fugo is activated…"): the HUD shows its
			# name when the card gives one.
			if card.type == "Hero" or card.type == "Evolution":
				s.event("triggered", {"hero": ctx["hero"], "card": card.id, "index": card.effects.find(e)})
			run(s, ctx, e)


## An Equipment or a form that goes on in the middle of the Battle phase was not there as the phase began (fire_phase):
## what it says about the end of a battle ("Whenever the equipped Hero wins a Battle, …") starts to wait now. `instead`
## is the card whose ability the new form replaces: what that one still waited for is gone with it.
func arm_worn(s: GameState, h: HeroState, card: CardDef, instead: CardDef = null) -> void:
	if s.phase != GameState.PHASE_BATTLE or h == null or card == null:
		return
	if instead != null:
		for i: int in range(s.deferred.size() - 1, -1, -1):
			var d: Dictionary = s.deferred[i]
			if str(d.get("hero", "")) == h.id and str(JsonUtil.as_dict(d.get("ctx", {})).get("card", "")) == instead.id:
				s.deferred.remove_at(i)
	for src: Dictionary in sources(s):
		if src["hero"] != h or src["card"] != card:
			continue
		var ctx: Dictionary = _ctx_of(src)
		for e: FxEffect in card.effects_when("BATTLE"):
			if e.optional or not e.waits_for_battle() or not cond_ok(s, ctx, e):
				continue
			# Taken off and put on again in one phase, it still counts once.
			var waits: bool = s.deferred.any(func(d: Dictionary) -> bool: return str(d.get("hero", "")) == h.id and str(d.get("fx", "")) == e.line \
				and str(JsonUtil.as_dict(d.get("ctx", {})).get("card", "")) == card.id)
			if e.arms_on_play():
				run(s, ctx, e)
			elif not waits:
				s.deferred.append({"player": ctx["player"], "hero": ctx["hero"], "fx": e.line, "ctx": ctx})


## A battle starts: assists' Battle effects run with "your Hero" = that player's hero in it.
func fire_battle(s: GameState) -> void:
	if s.battle_index < 0 or s.battle_index >= s.battles.size():
		return
	var ids: PackedStringArray = JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", []))
	for src: Dictionary in sources(s):
		if src["hero"] != null or src["stage"] != null:
			continue
		var slot: int = JsonUtil.as_int(src["player"])
		var mine: HeroState = null
		for id: String in ids:
			var h: HeroState = s.hero(id)
			if h != null and h.owner == slot:
				mine = h
				break
		if mine == null:
			continue
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("BATTLE"):
			if e.optional:
				continue
			var ctx: Dictionary = {"player": slot, "hero": mine.id, "card": card.id, "stage": ""}
			if not cond_ok(s, ctx, e):
				continue
			if e.before_hits():
				continue
			# "Whenever you win a Battle …" on an Assist waits for this battle's end, as a hero's own line does.
			if e.waits_for_battle() and not e.arms_on_play():
				ctx["battle"] = s.battle_index
				s.deferred.append({"player": slot, "hero": mine.id, "fx": e.line, "ctx": ctx})
				continue
			run(s, ctx, e)
	# A stage's BATTLE effect fires at the start of every battle fought on it (a hero of the battle stands on
	# it; Elbaph, Marko 2026-11-05). The context carries the battle, so DUEL_TOP duels the players in it.
	for src: Dictionary in sources(s):
		var st: StageState = src["stage"]
		if st == null:
			continue
		var fought_on_it: bool = false
		for id: String in ids:
			var h: HeroState = s.hero(id)
			if h != null and h.is_on_map() and st.covers(h.hex):
				fought_on_it = true
		if not fought_on_it:
			continue
		var stage_card: CardDef = src["card"]
		for e: FxEffect in stage_card.effects_when("BATTLE"):
			var ctx: Dictionary = _ctx_of(src)
			ctx["battle"] = s.battle_index
			if cond_ok(s, ctx, e):
				run(s, ctx, e)


## DUEL_TOP: who duels (the players in the battle the context names, else those with heroes on the
## stage), their top cards, and the winner (-1 on a tie or when nobody can show a card).
func _duel(s: GameState, ctx: Dictionary) -> Dictionary:
	var st: StageState = s.stage(str(ctx.get("stage", "")))
	var heroes: Array[HeroState] = []
	if ctx.has("battle"):
		var index: int = JsonUtil.as_int(ctx.get("battle", -1), -1)
		if index >= 0 and index < s.battles.size():
			for id: String in JsonUtil.as_strings(s.battles[index].get("heroes", [])):
				var h: HeroState = s.hero(id)
				if h != null and h.is_on_map():
					heroes.append(h)
	elif st != null:
		heroes = s.heroes_on_stage(st)
	var slots: Array[int] = []
	for h: HeroState in heroes:
		if not slots.has(h.owner):
			slots.append(h.owner)
	var tops: Array = []
	var best: int = -1
	var best_cost: int = -1
	var tie: bool = false
	for sl: int in slots:
		var p: PlayerState = s.player(sl)
		if p.deck.is_empty():
			continue
		var top: CardDef = engine.catalog.get_card(p.deck[0])
		var cost: int = top.cost if top != null else 0
		tops.append({"player": sl, "card": p.deck[0], "cost": cost})
		if cost > best_cost:
			best_cost = cost
			best = sl
			tie = false
		elif cost == best_cost:
			tie = true
	var mine: Array = []
	for h: HeroState in heroes:
		if best >= 0 and not tie and h.owner == best:
			mine.append(h.id)
	return {"winner": best if not tie else -1, "tie": tie and best >= 0, "tops": tops, "heroes": mine}


## The winner's "after winning, may deal no DMG" ability (HOLD_HIT), if it has one.
func hold_hit_effect(s: GameState, h: HeroState) -> FxEffect:
	var card: CardDef = engine.ability_card(s, h)
	if card == null:
		return null
	for e: FxEffect in card.effects:
		if e.when == "BATTLE" and e.cond == "WIN" and e.has_verb("HOLD_HIT"):
			return e
	return null


## FULL_HIT (2026-11-05): does this winner's hit land whole on the loser's hero this turn?
func full_hit(s: GameState, w: HeroState) -> bool:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "full_hit" and str(m.get("hero", "")) == w.id:
			return true
	return false


## Asks the winner's owner whether to hold the hit (a "choose" decision).
func offer_hold_hit(s: GameState, h: HeroState) -> void:
	var e: FxEffect = FxEffect.parse_line("BATTLE: CHOOSE ME [NOOP] [HOLD_HIT SELF]")
	run(s, {"player": h.owner, "hero": h.id, "card": h.card_id, "stage": ""}, e)


## Optional abilities `slot` could use now: [{"hero", "card", "index", "effect": FxEffect}].
func usable_abilities(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var when: String = s.phase.to_upper()
	for src: Dictionary in sources(s):
		if src["player"] != slot or src["stage"] != null:
			continue
		var card: CardDef = src["card"]
		var h: HeroState = src["hero"]
		# A hero's ability is used by that hero acting: the activated hero, or in the Battle
		# phase a hero in the battle being fought (playtest 2026-10-30: Zoro's ability came up
		# while Kaido was the activated hero).
		if h != null and not _hero_acts(s, h):
			continue
		for i: int in card.effects.size():
			var e: FxEffect = card.effects[i]
			if not e.optional or (e.when != when and e.when != "ANYTIME") or e.waits_for_battle():
				continue
			var key: String = "%s|%s|%d" % [h.id if h != null else "", card.id, i]
			if e.once and s.abilities_used.has(key):
				continue
			var ctx: Dictionary = _ability_ctx(s, src)
			if not cond_ok(s, ctx, e):
				continue
			# Not offered when its first step cannot start (Zoro without a core to deactivate).
			if not first_error(s, ctx, e).is_empty():
				continue
			# Nor when it would do nothing (Marko 2026-12-19: Mista's "deactivate up to 2 Cores" came up with none).
			if _comes_to_nothing(s, ctx, e):
				continue
			out.append({"hero": h.id if h != null else "", "card": card.id, "index": i, "effect": e, "key": key})
	# A hidden mark the activated hero may move to instead of its throw. It is no line of a card in play: the index is -1.
	var goes: HeroState = s.active_hero(slot)
	var bloom: Dictionary = engine.bloom_for(s, goes)
	if not bloom.is_empty():
		var there := FxEffect.new()
		there.when = "PREROLL"
		there.optional = true
		there.actions = [{"verb": "GO_TO_BLOOM", "target": "", "args": PackedStringArray([str(bloom["id"])])}]
		there.line = there.to_fx()
		out.append({"hero": goes.id, "card": str(bloom.get("card", "")), "index": -1, "effect": there, "key": "%s|%s|-1" % [goes.id, bloom.get("card", "")]})
	return out


## Has the hero a passive line with that word that holds now?
func passive_word(s: GameState, h: HeroState, verb: String) -> bool:
	for src: Dictionary in sources(s):
		if src["hero"] != h or src["stage"] != null:
			continue
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("PASSIVE"):
			if e.has_verb(verb) and cond_ok(s, _ctx_of(src), e):
				return true
	return false


## An ability that would do nothing (Marko 2026-12-19), so it is not offered: one that starts with "deactivate up to n
## Cores" while its hero has no core (0 is all it could pick, and what follows counts those cores), one whose only
## gain is healing while every hero it could heal is at full HP (Big Mom, Giorno: a Core spent for nothing), and one
## that only makes the next card this turn cheaper with no card in the hand it would save on (Marko 2026-12-27). A card
## played that way still plays (its other words may do something).
func _comes_to_nothing(s: GameState, ctx: Dictionary, e: FxEffect) -> bool:
	if e.actions.is_empty():
		return false
	var a: Dictionary = e.actions[0]
	var args: PackedStringArray = a["args"]
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var upto: bool = str(a["verb"]) == "DEACTIVATE_CORE" and args.has("UPTO")
	if upto and (me == null or me.cores.is_empty()):
		return true
	if str(a["verb"]) == "PAY_UPTO" and s.player(JsonUtil.as_int(ctx.get("player", 0))).energy <= 0:
		return true
	if only_a_discount(e) and not _saves_on_hand(s, ctx, e):
		return true
	# "Deactivate up to n. If 1, … If 2, …": each step counts for what its hero has the cores for.
	var most: int = mini(maxi(args[0].to_int(), _core_limit(s, ctx, me)), me.cores.size()) if upto else 0
	var staged: bool = upto and e.actions.any(func(x: Dictionary) -> bool: return JsonUtil.as_strings(x["args"]).has("IF_COUNT"))
	var heals: bool = false
	for x: Dictionary in e.actions:
		var verb: String = str(x["verb"])
		var words: PackedStringArray = x["args"]
		var need_at: int = words.find("IF_COUNT")
		if need_at >= 0 and need_at + 1 < words.size() and words[need_at + 1].to_int() > most:
			continue
		if verb == "SCATTER_CORES":
			continue
		if staged and verb != "HEAL" and verb != "DEACTIVATE_CORE" and verb != "PAY":
			# A step for a hero somebody picks counts when there is one to pick.
			if not FxEffect.PICKED_TARGETS.has(str(x["target"])) or not _hero_options(s, ctx, e, str(x["target"]), verb).is_empty():
				return false
			heals = true
			continue
		if verb == "HEAL":
			heals = true
			var target: String = str(x["target"])
			if FxEffect.PICKED_TARGETS.has(target):
				for id: Variant in _hero_options(s, ctx, e, target, verb):
					if _wounded(s, s.hero(str(id))):
						return false
			else:
				for h: HeroState in _targets(s, ctx, e, target, null):
					if _wounded(s, h):
						return false
		elif not ["DEACTIVATE_CORE", "PAY"].has(verb):
			return false
	return heals


## An effect that pays and then only makes its player's next card this turn cheaper.
func only_a_discount(e: FxEffect) -> bool:
	var any: bool = false
	for a: Dictionary in e.actions:
		var args: PackedStringArray = a["args"]
		if str(a["verb"]) == "COST" and str(a["target"]) == "ME" and args[0].to_int() < 0 and args.has("NEXT"):
			any = true
		elif not ["DEACTIVATE_CORE", "PAY"].has(str(a["verb"])):
			return false
	return any


## Is there a card in the hand that discount fits, that one of the heroes acting now may be given and that costs more
## than 1 as it is? (A sword of another hero alone is no reason to spend a core.)
func _saves_on_hand(s: GameState, ctx: Dictionary, e: FxEffect) -> bool:
	var p: PlayerState = s.player(JsonUtil.as_int(ctx.get("player", -1)))
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for a: Dictionary in e.actions:
		if str(a["verb"]) != "COST":
			continue
		var args: PackedStringArray = a["args"]
		for cid: String in p.hand:
			var c: CardDef = engine.catalog.get_card(cid)
			if c != null and _cost_fits(s, p.slot, args, c, me, null) and not engine.playable_heroes(s, p.slot, c).is_empty() \
					and engine.card_cost(s, p, c) > maxi(1, min_cost(c)):
				return true
	return false


func _wounded(s: GameState, h: HeroState) -> bool:
	return h != null and h.hp < engine.max_hp(s, h)


## The context of an ability: an Assist has no hero of its own, so "your Hero" in its text is the player's hero that
## acts now (the first one in the battle being fought, else the activated one).
func _ability_ctx(s: GameState, src: Dictionary) -> Dictionary:
	var ctx: Dictionary = _ctx_of(src)
	if src["hero"] == null and JsonUtil.as_int(src["player"]) >= 0:
		ctx["hero"] = _acting_hero(s, JsonUtil.as_int(src["player"]))
	return ctx


func _acting_hero(s: GameState, slot: int) -> String:
	var acting: Array[HeroState] = engine.card_context_heroes(s, slot)
	return acting[0].id if not acting.is_empty() else ""


## equipment_saves: its Evolution went and it stays at 1 HP.
const SAVED_BY_FORM: int = 2


## An Equipment on the hero that answers its KO, the one put on first: SAVE_KO EQUIPPED (1 HP, the Equipment goes to
## the graveyard) or LAST_STAND (0 HP, and the end of the turn is armed). The HP it stays at, -1 when none does.
func equipment_saves(s: GameState, h: HeroState) -> int:
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		# The Equipment it wears, or its Evolution ("If X would be KO'd, remove this Evolution and he stays at 1 HP").
		var form: bool = engine.top_evolution(h) == card.id
		if src["hero"] != h or not (form or h.equipment.has(card.id)):
			continue
		for e: FxEffect in card.effects_when("PASSIVE"):
			if not cond_ok(s, _ctx_of(src), e):
				continue
			for a: Dictionary in e.actions:
				if str(a["verb"]) == "LAST_STAND":
					var args: PackedStringArray = a["args"]
					s.turn_mods.append({"kind": "last_stand", "hero": h.id, "reach": args[0].to_int(), "amount": args[1].to_int(), "card": card.id})
					return 0
				if str(a["verb"]) == "SAVE_KO" and ["EQUIPPED", "SELF"].has(str(a["target"])) and form:
					h.hp = 1
					engine.remove_evolution(s, h)
					return SAVED_BY_FORM
				if str(a["verb"]) == "SAVE_KO" and ["EQUIPPED", "SELF"].has(str(a["target"])):
					h.equipment.remove_at(h.equipment.find(card.id))
					if h.handed.has(card.id):
						h.handed.remove_at(h.handed.find(card.id))
					engine.to_grave(s, h.owner, card.id)
					s.event("equipment_removed", {"card": card.id, "hero": h.id, "why": "saved"})
					engine._resize(s, h)
					return 1
	return -1


## SAVE_KO: an Assist of the hero's player keeps it up at 1 HP and goes to the graveyard for it. True when one did.
func save_from_ko(s: GameState, h: HeroState) -> bool:
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		if src["hero"] != null or src["stage"] != null:
			continue
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) == "SAVE_KO" and _passive_applies(s, src, str(a["target"]), h) and cond_ok(s, _ctx_of(src), e):
					if engine.discard_assist(s, JsonUtil.as_int(src["player"]), card.id, "saved a hero"):
						return true
	return false


## The card in play by which DMG to `h` is paid from the hand (HAND_FIRST), or "".
func hand_first(s: GameState, h: HeroState) -> String:
	for src: Dictionary in sources(s):
		if src["hero"] != h:
			continue
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("PASSIVE"):
			if e.has_verb("HAND_FIRST") and cond_ok(s, _ctx_of(src), e):
				return card.id
	return ""


## Its player picks the n cards the hand pays with (at once when there is nothing to pick).
func ask_hand_pays(s: GameState, h: HeroState, n: int, card: String) -> void:
	run(s, {"player": h.owner, "hero": h.id, "card": card, "stage": ""}, FxEffect.parse_line("BATTLE: HAND_PAYS %d" % n))


## How many cards of the hand are already owed that way, by choices not answered yet.
func hand_owed(s: GameState, slot: int) -> int:
	var owed: int = 0
	for d: Dictionary in s.pending:
		if str(d.get("why", "")) == "hand_pays" and JsonUtil.as_int(d.get("player", -1), -1) == slot:
			owed += JsonUtil.as_int(d.get("min", 0))
	return owed


## SHIELD: before a battle hit of `amount` is dealt to one of `targets`, each Assist of their player that may go to
## the graveyard in its place is offered ("If X would take 5 or less DMG, you may put this Assist into the graveyard
## instead"). A yes keeps the next such hit off that hero.
func offer_shields(s: GameState, targets: Array, amount: int) -> void:
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		if src["hero"] != null or src["stage"] != null:
			continue
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "SHIELD":
					continue
				var args: PackedStringArray = a["args"]
				if amount > args[0].to_int():
					continue
				var ctx: Dictionary = _ctx_of(src)
				_narrow(ctx, args, "SHIELD")
				for id: Variant in targets:
					var h: HeroState = s.hero(str(id))
					if h == null or h.owner != JsonUtil.as_int(src["player"]) or not _passive_applies(s, src, str(a["target"]), h) or not _narrowed(s, ctx, h):
						continue
					var offer: FxEffect = FxEffect.parse_line("BATTLE: CHOOSE ME [NOOP] [SACRIFICE; PREVENT %s %d]" % [h.id, amount])
					run(s, {"player": h.owner, "hero": h.id, "card": card.id, "stage": ""}, offer)
					break


## BUFF … DMG n VS_HALF: "if they win against a Hero with half their HP or less, they get +n DMG". When every loser
## the hero's hit may land on is that low it is a plain bonus (false: the BUFF goes on). Otherwise the low ones alone
## take n more, whoever of them the hit goes to (_deal_hits asks hit_more), or nobody does.
func _only_vs_half(s: GameState, ctx: Dictionary, me: HeroState, n: int) -> bool:
	if me == null:
		return true
	var low: Array = []
	var others: bool = false
	for l: HeroState in battle_enemies(s, ctx):
		if not engine.in_range(s, me, l) or l.has_status("flee"):
			continue
		if l.hp * 2 <= engine.max_hp(s, l):
			low.append(l.id)
		else:
			others = true
	if low.is_empty():
		return true
	if not others:
		return false
	s.turn_mods.append({"kind": "hit_more", "hero": me.id, "amount": n, "on": low, "battle": s.battle_index})
	s.event("fx_buff", {"card": ctx.get("card", ""), "stat": "DMG", "amount": n, "against": low})
	return true


## How much harder `w` hits `id` than the other losers of this battle (0 for most).
func hit_more(s: GameState, w: HeroState, id: String) -> int:
	var n: int = 0
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "hit_more" and str(m.get("hero", "")) == w.id and JsonUtil.as_int(m.get("battle", -1), -1) == s.battle_index \
				and JsonUtil.as_array(m.get("on", [])).has(id):
			n += JsonUtil.as_int(m.get("amount", 0))
	return n


## Whether `h` acts now: in the Battle phase it is in the battle being fought, else it is the
## activated hero.
func _hero_acts(s: GameState, h: HeroState) -> bool:
	if s.phase == GameState.PHASE_BATTLE:
		if s.battle_index < 0 or s.battle_index >= s.battles.size():
			return false
		return JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])).has(h.id)
	return s.active.get(h.owner, "") == h.id


## Runs one optional ability; "" or why not.
func use_ability(s: GameState, slot: int, hero_id: String, card_id: String, index: int) -> String:
	for a: Dictionary in usable_abilities(s, slot):
		if str(a["hero"]) == hero_id and str(a["card"]) == card_id and JsonUtil.as_int(a["index"]) == index:
			var e: FxEffect = a["effect"]
			if e.once:
				s.abilities_used.append(str(a["key"]))
			var ctx: Dictionary = {"player": slot, "hero": hero_id if not hero_id.is_empty() else _acting_hero(s, slot), "card": card_id, "stage": ""}
			s.event("ability", {"hero": hero_id, "card": card_id, "index": index})
			# A card in play of an opponent may stop an ability that would move a hero near its own.
			if engine.stop_offer(s, slot, ctx, [e], {"what": "ability", "fx": e.line, "ctx": ctx}):
				return ""
			# An Assist's "your Hero" with two of the player's heroes acting (both in the battle): the player picks.
			if hero_id.is_empty() and engine.card_context_heroes(s, slot).size() > 1 and e.to_fx().contains(" SELF"):
				var asked := FxEffect.new()
				asked.when = e.when
				asked.range = e.range
				asked.actions = [{"verb": "PICK_SELF", "target": "", "args": PackedStringArray()}]
				asked.actions.append_array(e.actions)
				asked.line = asked.to_fx()
				return run(s, ctx, asked)
			return run(s, ctx, e)
	return "that ability cannot be used now"


## A card was just played by `slot` for `target` (null for an Assist), its own effects done. First the "next {Tag}
## card" bonuses armed earlier this turn, then every PLAYED line of the cards in play whose TAG filter fits.
## `info`: {"hp_before": the hero's HP before the card, "pwr_gain": the Power the card gave it}.
## `watchers`: the sources as they were when the card was played (empty: as they are now).
func on_card_played(s: GameState, slot: int, card: CardDef, target: HeroState, info: Dictionary, watchers: Array[Dictionary] = []) -> void:
	var plays: int = s.turn_plays.size()
	var left: Array[Dictionary] = []
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "next_card" or JsonUtil.as_int(m.get("player", -1)) != slot or JsonUtil.as_int(m.get("play", 0)) >= plays \
				or target == null or (str(m.get("tag", "")) != "ANY" and not card.has_trait(str(m.get("tag", "")))) or not _still_for(s, m, target):
			left.append(m)
			continue
		target.add_bonus(target.phase_bonus, str(m.get("stat", "pwr")), JsonUtil.as_int(m.get("amount", 0)))
		engine.note_card_bonus(s, str(m.get("stat", "pwr")), JsonUtil.as_int(m.get("amount", 0)))
		s.event("fx_buff", {"card": m.get("card", ""), "stat": str(m.get("stat", "pwr")).to_upper(), "amount": m.get("amount", 0)})
	s.turn_mods = left
	for src: Dictionary in (watchers if not watchers.is_empty() else sources(s)):
		var src_card: CardDef = src["card"]
		# A card never answers its own play.
		if src["stage"] != null or src_card.id == card.id:
			continue
		for index: int in src_card.effects.size():
			var e: FxEffect = src_card.effects[index]
			if e.when != "PLAYED" or not _played_matches(s, src, e, slot, card, target, info):
				continue
			var ctx: Dictionary = _ctx_of(src)
			if not cond_ok(s, ctx, e):
				continue
			# MAX n: at most n times a turn.
			var owner: HeroState = src["hero"]
			var key: String = "played|%s|%s|%d" % [owner.id if owner != null else str(src["player"]), src_card.id, index]
			var cap: int = _tag_word(e, "MAX")
			# ONCE on such a line is MAX 1 ("Once Per Turn: When …").
			if cap == 0 and e.once:
				cap = 1
			if cap > 0 and s.abilities_used.count(key) >= cap:
				continue
			s.abilities_used.append(key)
			ctx["card_hero"] = target.id if target != null else ""
			ctx["played"] = card.id
			ctx["pwr_gain"] = JsonUtil.as_int(info.get("pwr_gain", 0))
			# The card answers by itself, so it says so first (playtest 2026-11-26: Avan asked for a card to the
			# bottom of the deck and nothing said why). "cause" is the card that was played.
			s.event("triggered", {"hero": ctx["hero"], "player": ctx["player"], "card": src_card.id, "index": index, "cause": card.id})
			run(s, ctx, e)


## The number after a word of a TAG condition ("NTH 3", "MAX 3", "HP_BEFORE 5"); 0 when the word is not there.
static func _tag_word(e: FxEffect, word: String) -> int:
	var at: int = e.cond_args.find(word)
	return e.cond_args[at + 1].to_int() if e.cond == "TAG" and at >= 0 and at + 1 < e.cond_args.size() else 0


## Does a PLAYED line watch for this play? IF TAG <{Tag}|ANY> [TYPE] [NTH n] [MAX n] [PHASE P] [FOR_SELF] [OPP]
## [IN_RANGE] [HP_BEFORE n] [HP_COST] [FOR {Name}]. Without OPP it is about cards its own player plays.
## A combo was activated for those heroes: the PLAYED lines of cards in play that ask for one (TYPE COMBO: "Whenever you
## activate a combo with X, …") run, once for each such hero. Outside a battle what they give lasts as long as the
## combo's own bonus does, to the end of the turn.
func on_combo(s: GameState, slot: int, combo: CardDef, heroes: Array[HeroState]) -> void:
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		if src["stage"] != null or card.id == combo.id:
			continue
		for index: int in card.effects.size():
			var e: FxEffect = card.effects[index]
			if e.when != "PLAYED" or not e.cond_args.has("COMBO"):
				continue
			for h: HeroState in heroes:
				var ctx: Dictionary = _ctx_of(src)
				if not _played_matches(s, src, e, slot, combo, h, {}) or not cond_ok(s, ctx, e):
					continue
				ctx["card_hero"] = h.id
				ctx["played"] = combo.id
				ctx["whole_turn"] = s.phase != GameState.PHASE_BATTLE
				s.event("triggered", {"hero": ctx["hero"], "player": ctx["player"], "card": card.id, "index": index, "cause": combo.id})
				run(s, ctx, e)


func _played_matches(s: GameState, src: Dictionary, e: FxEffect, slot: int, card: CardDef, target: HeroState, info: Dictionary) -> bool:
	var mine: int = JsonUtil.as_int(src["player"])
	var owner: HeroState = src["hero"]
	var args: PackedStringArray = e.cond_args if e.cond == "TAG" else PackedStringArray()
	if args.has("OPP"):
		if s.team_of(slot) == s.team_of(mine):
			return false
	elif slot != mine:
		return false
	var tag: String = args[0] if not args.is_empty() and args[0].begins_with("{") else ""
	var type: String = ""
	var phase: String = ""
	for i: int in args.size():
		if FxEffect.TYPE_WORDS.has(args[i]):
			type = args[i]
		if args[i] == "PHASE" and i + 1 < args.size():
			phase = args[i + 1]
	if not _play_fits(card, tag, type) or (not phase.is_empty() and s.phase.to_upper() != phase):
		return false
	if args.has("FOR_SELF") and (owner == null or target != owner):
		return false
	if args.has("IN_RANGE") and (owner == null or target == null or not engine.in_range(s, owner, target)):
		return false
	if args.has("HP_BEFORE") and JsonUtil.as_int(info.get("hp_before", 0)) > _tag_word(e, "HP_BEFORE"):
		return false
	# HP_COST: the card made its hero pay DMG as an additional cost ("a card with an additional cost of DMG").
	if args.has("HP_COST") and JsonUtil.as_int(info.get("hp_cost", 0)) <= 0:
		return false
	# FOR {Name}: played for a hero called that or carrying the tag (an Assist's line about one hero).
	var for_at: int = args.find("FOR")
	if for_at >= 0 and for_at + 1 < args.size() and (target == null or not engine.hero_is(s, target, args[for_at + 1].trim_prefix("{").trim_suffix("}"))):
		return false
	var nth: int = _tag_word(e, "NTH")
	if nth > 0:
		# The n-th such card the player plays this turn (in that phase, when the line names one).
		var n: int = 0
		for x: Dictionary in s.turn_plays:
			if JsonUtil.as_int(x.get("player", -1)) != slot or (not phase.is_empty() and str(x.get("phase", "")).to_upper() != phase):
				continue
			# FOR_SELF: the n-th one played for that hero.
			if args.has("FOR_SELF") and str(x.get("hero", "")) != owner.id:
				continue
			if _play_fits(engine.catalog.get_card(str(x.get("card", ""))), tag, type):
				n += 1
		if n != nth:
			return false
	return true


static func _play_fits(card: CardDef, tag: String, type: String) -> bool:
	if card == null:
		return false
	if not tag.is_empty() and not card.has_trait(tag.trim_prefix("{").trim_suffix("}")):
		return false
	return type.is_empty() or card.type.to_upper() == type


## Tags passives in play give `h` ("PASSIVE: GAIN_TAG EQUIPPED {Mage}").
func passive_tags(s: GameState, h: HeroState) -> PackedStringArray:
	var out := PackedStringArray()
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "GAIN_TAG":
					continue
				var args: PackedStringArray = a["args"]
				# No condition is asked here: a tag bonus asks for tags, and would ask for itself.
				if _passive_applies(s, src, str(a["target"]), h):
					out.append(args[0].trim_prefix("{").trim_suffix("}"))
	return out


## The hero of the player on the map a HAND_OVER speaks of ({Name}), never SELF; null when it is not there.
func _heir(s: GameState, me: HeroState, player: int, who: String) -> HeroState:
	for h: HeroState in s.heroes_of(player):
		if h != me and h.is_on_map() and engine.hero_is(s, h, who):
			return h
	return null


## Hexes a TELEPORT may put `who` on: any free hex up to n away from it, or (STAGE) a free hex of a placed stage
## that `me` reaches. What lies in between does not matter.
func _teleport_options(s: GameState, me: HeroState, who: HeroState, arg: String) -> Array:
	var out: Array = []
	if who == null or not who.is_on_map() or engine.held(s, who):
		return out
	if arg == "STAGE":
		for st: StageState in s.stages:
			if not st.placed:
				continue
			for a: Vector2i in st.footprint():
				if s.is_free(a, who.big, who) and me != null and engine.reaches_hex(s, me, a):
					out.append(Hex.to_json(a))
		return out
	for a: Vector2i in Hex.spiral(who.hex, arg.to_int()):
		if a != who.hex and s.is_free(a, who.big, who):
			out.append(Hex.to_json(a))
	return out


## Free hexes for SELF right next to another friendly hero on the map with the tag (TELEPORT SELF BESIDE), from the
## start zone too.
func _beside_options(s: GameState, me: HeroState, tag: String) -> Array:
	var out: Array = []
	if me == null or me.is_ko() or me.is_hidden():
		return out
	for h: HeroState in s.heroes:
		if h == me or not h.is_on_map() or not s.same_team(h, me) or not engine.hero_is(s, h, tag):
			continue
		var far: int = 1 + (1 if me.big else 0) + (1 if h.big else 0)
		for a: Vector2i in Hex.spiral(h.hex, far):
			var hex: Array = Hex.to_json(a)
			if Hex.distance(a, h.hex) == far and s.is_free(a, me.big, me) and not out.has(hex):
				out.append(hex)
	return out


## The different Evolutions in the player's graveyard that hero of theirs could be given now, newest first.
func _grave_evolutions(s: GameState, player: int, who: String) -> Array:
	var h: HeroState = _heir(s, null, player, who)
	if h == null:
		return []
	return _grave_cards(s, player).filter(func(cid: String) -> bool:
		var c: CardDef = engine.catalog.get_card(cid)
		return c != null and c.type == "Evolution" and engine.evolve_error(s, h, c).is_empty())


## Energy of the player's opponents in all the stages nobody has claimed, the part that waits in the glass too.
func _opp_energy(s: GameState, player: int) -> int:
	var n: int = 0
	for st: StageState in s.stages:
		n += _drain_all(s, st, player, false)
	return n


## Takes that energy out of one stage (`take` false: only counts it). A claimed stage keeps what it has.
func _drain_all(s: GameState, st: StageState, player: int, take: bool = true) -> int:
	var n: int = 0
	if st.is_claimed():
		return 0
	for p: PlayerState in s.players:
		if s.team_of(p.slot) == s.team_of(player):
			continue
		n += st.progress_of(p.slot) + st.glass_energy_of(p.slot)
		if take:
			st.progress.erase(p.slot)
			st.glass_energy.erase(p.slot)
	return n


func _put_hero(s: GameState, who: HeroState, to: Vector2i, team: int) -> void:
	if who == null or (to == who.hex and who.is_on_map()) or engine.held(s, who):
		return
	var was: StageState = engine.begin_move(s, who)
	var out: Dictionary = {"hero": who.id, "hex": Hex.to_json(to), "by": "fx"}
	if not who.is_on_map():
		out["from"] = who.zone
		who.zone = HeroState.ZONE_MAP
	who.hex = to
	s.event("moved", out)
	engine.arrive(s, who)
	engine.land_on_cores(s, who)
	engine.end_move(s, who, was, team)


## Centres of the face-down stages of the opponents that `me` reaches.
func _hidden_stages(s: GameState, me: HeroState, player: int) -> Array:
	var out: Array = []
	if me == null:
		return out
	for st: StageState in s.stages:
		if not st.placed or st.revealed or s.team_of(st.owner) == s.team_of(player):
			continue
		for a: Vector2i in st.footprint():
			if engine.reaches_hex(s, me, a):
				out.append(Hex.to_json(st.center))
				break
	return out


## The last Battle Phase card an opponent played in the battle being fought, as the battle keeps it; {} when there
## is none, it was undone already, or it is not the kind the action asks for ({Tag}: a card with that tag;
## RANGE n: played for a hero with n Range or more; COSTS_UPTO n: printed cost). A card played after it covers it.
func _last_opp_card(s: GameState, ctx: Dictionary, args: PackedStringArray) -> Dictionary:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return {}
	var team: int = s.team_of(JsonUtil.as_int(ctx.get("player", 0)))
	var played: Array = JsonUtil.as_array(s.battles[s.battle_index].get("played", []))
	for i: int in range(played.size() - 1, -1, -1):
		var x: Dictionary = played[i]
		var c: CardDef = engine.catalog.get_card(str(x.get("card", "")))
		if s.team_of(JsonUtil.as_int(x.get("player", 0))) == team or c == null or c.type != "Action":
			continue
		return x if _undoable(s, x, c, args) else {}
	return {}


## Every Battle Phase card of an opponent in this battle that can still be undone (NEGATE_LAST … PICK), oldest first.
func _opp_cards(s: GameState, ctx: Dictionary, args: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return out
	for x: Dictionary in JsonUtil.as_array(s.battles[s.battle_index].get("played", [])):
		var c: CardDef = engine.catalog.get_card(str(x.get("card", "")))
		if c != null and c.type == "Action" and s.team_of(JsonUtil.as_int(x.get("player", 0))) != s.team_of(JsonUtil.as_int(ctx.get("player", 0))) and _undoable(s, x, c, args):
			out.append(x)
	return out


## The last card `slot` played in this battle that an opponent undid.
func _undone_cards(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return out
	var played: Array = JsonUtil.as_array(s.battles[s.battle_index].get("played", []))
	for i: int in range(played.size() - 1, -1, -1):
		var x: Dictionary = played[i]
		if JsonUtil.as_int(x.get("player", -1), -1) == slot and JsonUtil.as_bool(x.get("negated", false)) \
				and not out.any(func(o: Dictionary) -> bool: return str(o.get("card", "")) == str(x.get("card", ""))):
			out.append(x)
	return out


## What the cards in play add for a friendly hero that a card played for `by` picks (TARGET_BUFF): once for a card.
func note_aimed(s: GameState, by: HeroState, at: HeroState, cid: String) -> void:
	if by == null or at == null or at == by or not s.same_team(by, at) or s.turn_plays.is_empty():
		return
	var play: Dictionary = s.turn_plays[-1]
	var aimed: Array = JsonUtil.as_array(play.get("aimed", []))
	if str(play.get("card", "")) != cid or str(play.get("hero", "")) != by.id or aimed.has(at.id):
		return
	for src: Dictionary in sources(s):
		if src["hero"] != by:
			continue
		var from: CardDef = src["card"]
		for e: FxEffect in from.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "TARGET_BUFF" or not cond_ok(s, _ctx_of(src), e):
					continue
				var args: PackedStringArray = a["args"]
				at.add_bonus(at.turn_bonus, args[0].to_lower(), args[1].to_int())
				s.event("fx_buff", {"hero": at.id, "card": from.id, "stat": args[0], "amount": args[1].to_int()})
				aimed.append(at.id)
	play["aimed"] = aimed


## The cards in `slot`'s hand that can be played for `h` (its colour and first tag; what they cost and when is not asked).
func hand_for(s: GameState, slot: int, h: HeroState) -> Array:
	var out: Array = []
	for cid: String in s.player(slot).hand:
		var c: CardDef = engine.catalog.get_card(cid)
		if c == null or not engine.plays_for(s, c, h) or (c.type == "Evolution" and engine.catalog.get_card(h.card_id).name != c.hero):
			continue
		var v: Dictionary = FirstTag.play_verdict(engine.catalog, c, engine.catalog.get_card(h.card_id), engine.stat_card(h), engine.gained_tags(s, h))
		if JsonUtil.as_bool(v["ok"]):
			out.append(cid)
	return out


## The Equipment in `slot`'s graveyard that can go on `h` now.
func _grave_equipment(s: GameState, slot: int, h: HeroState) -> Array:
	var out: Array = []
	if h == null:
		return out
	for cid: String in s.player(slot).graveyard:
		var c: CardDef = engine.catalog.get_card(cid)
		if c == null or c.type != "Equipment" or out.has(cid):
			continue
		var copy: GameState = GameState.from_dict(s.to_dict())
		if engine.equip_from_grave(copy, copy.hero(h.id), cid).is_empty():
			out.append(cid)
	return out


## What the Equipment `cid` adds when the card `by` puts it into the graveyard (MELTED {Name} <STAT> <n>), as [stat, n];
## empty when it says nothing about it.
func _melted_word(cid: String, by: CardDef) -> Array:
	var c: CardDef = engine.catalog.get_card(cid)
	if c != null:
		for e: FxEffect in c.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				var args: PackedStringArray = a["args"]
				if str(a["verb"]) == "MELTED" and _named(by, args[0]):
					return [args[1].to_lower(), args[2].to_int()]
	return []


## Is the played card `x` still counting, and the kind the words ask for?
func _undoable(s: GameState, x: Dictionary, c: CardDef, args: PackedStringArray) -> bool:
	if JsonUtil.as_bool(x.get("negated", false)):
		return false
	for a: String in args:
		if a.begins_with("{") and not c.has_trait(a.trim_prefix("{").trim_suffix("}")):
			return false
	# Not _word_after: these words may come first.
	var most: int = args.find("COSTS_UPTO")
	if most >= 0 and most + 1 < args.size() and c.cost > args[most + 1].to_int():
		return false
	var least_range: int = args.find("RANGE")
	if least_range >= 0 and least_range + 1 < args.size():
		var for_hero: HeroState = s.hero(str(x.get("hero", "")))
		return for_hero != null and engine.stat(s, for_hero, "rng") >= args[least_range + 1].to_int()
	return true


## The Assist the player took off an opponent this turn and may still gain: {"card", "from"}.
func _gulped(s: GameState, player: int) -> Dictionary:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "gulped" and JsonUtil.as_int(m.get("player", -1)) == player \
				and s.player(JsonUtil.as_int(m.get("from", 0))).graveyard.has(str(m.get("card", ""))):
			return m
	return {}


## DUEL_HAND once every card is shown: {"winner": slot or -1, "heroes": the winner's heroes in the battle,
## "shown": [{player, card, cost}]}. The higher cost wins, a tie nobody; an empty hand shows 0.
func _shown_result(s: GameState, ctx: Dictionary) -> Dictionary:
	var shown: Dictionary = JsonUtil.as_dict(ctx.get("shown", {}))
	var list: Array = []
	var best: int = -1
	var best_cost: int = -1
	var tie: bool = false
	for key: Variant in shown:
		var c: CardDef = engine.catalog.get_card(str(shown[key]))
		var cost: int = c.cost if c != null else 0
		list.append({"player": str(key).to_int(), "card": str(shown[key]), "cost": cost})
		if cost > best_cost:
			best_cost = cost
			best = str(key).to_int()
			tie = false
		elif cost == best_cost:
			tie = true
	var heroes: Array = []
	if best >= 0 and not tie:
		for id: String in _battle_ids(s, {"battle": ctx.get("battle", s.battle_index)}):
			var h: HeroState = s.hero(id)
			if h != null and h.is_on_map() and h.owner == best:
				heroes.append(h.id)
	return {"winner": best if not tie else -1, "heroes": heroes, "shown": list}


## The words of an action that narrow its heroes: WITH {Tag} (a hero called that or carrying the tag) and HP <n>
## (a hero with n HP or less). Kept in the context while the action is worked out.
## DQ2 (2026-12-09): WEARS {Tag} (a hero with an Equipment that has the tag), HURT (a hero that took DMG in the
## battle being fought). DQ3 (2026-12-28): ALONE (the only hero of its side in that battle). DQ4 (2026-12-29): HALF
## (half its HP or less). `verb`: a BUFF's first two words are its stat and amount, and a number after PER HP is
## the counter's, so neither is an "HP <n>" limit.
static func _narrow(ctx: Dictionary, args: PackedStringArray, verb: String = "") -> void:
	var w: int = args.find("WITH")
	ctx["with"] = args[w + 1] if w >= 0 and w + 1 < args.size() else ""
	var hp: int = args.find("HP", 2 if verb == "BUFF" else 0)
	if hp > 0 and args[hp - 1] == "PER":
		hp = -1
	ctx["max_hp"] = args[hp + 1].to_int() if hp >= 0 and hp + 1 < args.size() and args[hp + 1].is_valid_int() else -1
	var wears: int = args.find("WEARS")
	ctx["wears"] = args[wears + 1] if wears >= 0 and wears + 1 < args.size() else ""
	ctx["hurt"] = args.has("HURT")
	ctx["alone"] = args.has("ALONE")
	ctx["half"] = args.has("HALF")
	var within: int = args.find("WITHIN")
	ctx["within"] = args[within + 1].to_int() if within >= 0 and within + 1 < args.size() else 0
	var near: int = args.find("REACHED_BY")
	ctx["reached_by"] = args[near + 1] if near >= 0 and near + 1 < args.size() else ""
	ctx["equip"] = args[0] if verb == "REMOVE_EQUIP" and not args.is_empty() else ""


func _narrowed(s: GameState, ctx: Dictionary, h: HeroState) -> bool:
	var with: String = str(ctx.get("with", ""))
	if not with.is_empty() and not engine.hero_is(s, h, with):
		return false
	var wears: String = str(ctx.get("wears", ""))
	if not wears.is_empty() and engine.equipment_with(h, wears).is_empty():
		return false
	if JsonUtil.as_bool(ctx.get("hurt", false)):
		var fought: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
		if fought < 0 or fought >= s.battles.size() or JsonUtil.as_int(JsonUtil.as_dict(s.battles[fought].get("took", {})).get(h.id, 0)) <= 0:
			return false
	if JsonUtil.as_bool(ctx.get("alone", false)) and not _alone(s, h, JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)):
		return false
	if JsonUtil.as_bool(ctx.get("half", false)) and h.hp * 2 > engine.max_hp(s, h):
		return false
	var cap: int = JsonUtil.as_int(ctx.get("max_hp", -1), -1)
	return cap < 0 or h.hp <= cap


## Is `h` in that battle with no other hero of its side?
func _alone(s: GameState, h: HeroState, index: int) -> bool:
	var ids: PackedStringArray = _battle_ids(s, {"hero": h.id, "battle": index})
	return ids.has(h.id) and _allies_in(s, h, ids) == 0


## Heroes of `h`'s side among those ids, on the map, `h` not counted.
func _allies_in(s: GameState, h: HeroState, ids: PackedStringArray) -> int:
	var n: int = 0
	for id: String in ids:
		var o: HeroState = s.hero(id)
		if o != null and o != h and o.is_on_map() and s.same_team(o, h):
			n += 1
	return n


## HEAL_MOD: how much more `h` heals from the effect the context names. A plain HEAL_MOD is about the heroes its
## target names ("Whenever a Hero on this Stage is healed, they heal an additional 1 HP"); with BY it is about the
## healer: heals from cards played for the hero whose passive it is ("Cards played for X heal an additional 1 HP").
func heal_mod(s: GameState, ctx: Dictionary, h: HeroState) -> int:
	var total: int = 0
	var by: CardDef = engine.catalog.get_card(str(ctx.get("card", "")))
	var played: bool = by != null and str(ctx.get("stage", "")).is_empty() and by.type != "Hero" and by.type != "Stage" and by.type != "Core"
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		var src_ctx: Dictionary = _ctx_of(src)
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "HEAL_MOD" or not cond_ok(s, src_ctx, e):
					continue
				var args: PackedStringArray = a["args"]
				var owner: HeroState = src["hero"]
				if args.has("ABILITY"):
					# "The equipped Hero's ability heals 1 additional HP": the healer is that hero, by its own card.
					var own: CardDef = engine.ability_card(s, owner) if owner != null else null
					if own != null and str(ctx.get("hero", "")) == owner.id and str(ctx.get("card", "")) == own.id:
						total += args[0].to_int()
				elif args.has("BY"):
					if played and owner != null and str(ctx.get("hero", "")) == owner.id:
						total += args[0].to_int()
				elif args.size() > 1 and args[1].begins_with("{"):
					# "Your {Tag} cards heal an additional 1 HP": the healer is a card of that player with the tag.
					if played and JsonUtil.as_int(ctx.get("player", -1), -1) == JsonUtil.as_int(src["player"]) and by.has_trait(args[1].trim_prefix("{").trim_suffix("}")):
						total += args[0].to_int()
				elif _passive_applies(s, src, str(a["target"]), h):
					total += args[0].to_int()
	return total


## A stage just turned face up.
func on_reveal(s: GameState, st: StageState, by: HeroState) -> void:
	var card: CardDef = engine.catalog.get_card(st.card_id)
	if card == null:
		return
	var ctx: Dictionary = {"player": by.owner, "hero": by.id, "card": card.id, "stage": st.id}
	for e: FxEffect in card.effects_when("REVEAL"):
		run(s, ctx, e)


## CLAIMED on a stage's card: "The player who claims this Stage …".
func on_claim(s: GameState, st: StageState, slot: int) -> void:
	var card: CardDef = engine.catalog.get_card(st.card_id)
	if card == null:
		return
	var by: String = st.claimed_heroes[0] if not st.claimed_heroes.is_empty() else ""
	var ctx: Dictionary = {"player": slot, "hero": by, "card": card.id, "stage": st.id}
	for e: FxEffect in card.effects_when("CLAIMED"):
		if cond_ok(s, ctx, e):
			run(s, ctx, e)


## TO_HAND: does a card in play of that player bring this one back to the hand, when it would go from play to the
## graveyard? The card that does, "" with none.
func brings_back(s: GameState, slot: int, cid: String) -> String:
	var gone: CardDef = engine.catalog.get_card(cid)
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		if gone == null or JsonUtil.as_int(src["player"]) != slot:
			continue
		for e: FxEffect in card.effects_when("PASSIVE"):
			if not e.has_verb("TO_HAND") or not cond_ok(s, _ctx_of(src), e):
				continue
			for a: Dictionary in e.actions:
				var names: PackedStringArray = a["args"]
				if str(a["verb"]) == "TO_HAND" and Array(names).any(func(n: String) -> bool: return _named(gone, n)):
					return card.id
	return ""


## SEARCH: the different cards of the player's deck it may take, in the order of their ids (never the deck's).
func _search_fits(s: GameState, player: int, args: PackedStringArray) -> Array:
	var wanted: PackedStringArray = PackedStringArray(["0"])
	for w: String in args:
		if w != "ANY":
			wanted.append(w)
	var out: Array = []
	for cid: String in s.player(player).deck:
		var c: CardDef = engine.catalog.get_card(cid)
		if c != null and not out.has(cid) and _cost_filter_ok(wanted, c):
			out.append(cid)
	out.sort()
	return out


## WIN_FIRST ("If you win this Battle, you may …", 2026-12-27) and LOSE_FIRST ("If X loses a Battle, before DMG is
## dealt, …", 2026-12-29): what may happen once the winner is named and before the hits: lines of the cards in play, then
## of cards played for this battle, each once a battle and only when a hit reaches somebody. SELF is the card's own hero,
## for an Assist its player's activated hero when that one fits, else the first that does. WIN_FIRST is for a winner whose
## own hit lands, unless the line is about its whole side; LOSE_FIRST for any loser. [{"key", "ctx", "fx": FxEffect}]
func won_first(s: GameState, b: Dictionary, winners: Array[HeroState], losers: Array[HeroState]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hitting: Array[HeroState] = []
	for w: HeroState in winners:
		if losers.any(func(l: HeroState) -> bool: return engine.in_range(s, w, l) and not l.has_status("flee")):
			hitting.append(w)
	if hitting.is_empty():
		return out
	var asked: Array = JsonUtil.as_array(b.get("asked_first", []))
	for src: Dictionary in sources(s):
		if src["stage"] != null:
			continue
		var card: CardDef = src["card"]
		for i: int in card.effects.size():
			var e: FxEffect = card.effects[i]
			if e.when != "BATTLE" or not e.before_hits():
				continue
			var able: Array[HeroState] = _able_first(e, hitting, winners, losers)
			var me: HeroState = src["hero"]
			if me == null:
				for w: HeroState in able:
					if w.owner == JsonUtil.as_int(src["player"]) and (me == null or str(s.active.get(w.owner, "")) == w.id):
						me = w
			if me == null or not able.has(me):
				continue
			var ctx: Dictionary = {"player": src["player"], "hero": me.id, "card": card.id, "stage": "", "battle": s.battle_index, "first": true}
			var key: String = "%d|%s|%s|%d" % [src["player"], src["hero"].id if src["hero"] != null else "", card.id, i]
			if not asked.has(key) and cond_ok(s, ctx, e) and _also_holds(s, ctx, e) and first_error(s, ctx, e).is_empty():
				out.append({"key": key, "ctx": ctx, "fx": e})
	for i: int in s.deferred.size():
		var d: Dictionary = s.deferred[i]
		var e: FxEffect = FxEffect.parse_line(str(d.get("fx", "")))
		var me: HeroState = s.hero(str(d.get("hero", "")))
		if e == null or not e.before_hits() or not _able_first(e, hitting, winners, losers).has(me):
			continue
		var ctx: Dictionary = JsonUtil.as_dict(d.get("ctx", {})).duplicate(true)
		ctx["battle"] = s.battle_index
		ctx["first"] = true
		var key: String = "played|%d" % i
		if not asked.has(key) and _also_holds(s, ctx, e) and first_error(s, ctx, e).is_empty():
			out.append({"key": key, "ctx": ctx, "fx": e})
	return out


## The heroes a line that runs before the hits may be for.
func _able_first(e: FxEffect, hitting: Array[HeroState], winners: Array[HeroState], losers: Array[HeroState]) -> Array[HeroState]:
	if e.cond == "LOSE_FIRST":
		return losers
	var about_all: bool = not e.actions.is_empty() and str(e.actions[0]["target"]).begins_with("ALL_")
	return winners if about_all else hitting


## Runs those one after another. True while one of them waits for an answer.
func run_won_first(s: GameState, b: Dictionary, winners: Array[HeroState], losers: Array[HeroState]) -> bool:
	for _i: int in 16:
		var due: Array[Dictionary] = won_first(s, b, winners, losers)
		if due.is_empty():
			return false
		var one: Dictionary = due[0]
		var asked: Array = JsonUtil.as_array(b.get("asked_first", []))
		asked.append(one["key"])
		b["asked_first"] = asked
		var e: FxEffect = one["fx"]
		# Bare from here on: the battle is won, nothing is left to wait for.
		var now: FxEffect = FxEffect.parse_line(e.line)
		now.set_cond("")
		now.line = now.to_fx()
		var ctx: Dictionary = one["ctx"]
		run(s, ctx, now)
		if not s.pending.is_empty():
			return true
	return false


## What the asked hero's hit is now and what each card put away would add to it, for the question of a MELT before the
## hit: {"hit", "adds": one a card of `ore`}. The card's own DMG goes with it.
func _melt_hit(s: GameState, ctx: Dictionary, e: FxEffect, a: Dictionary, ore: Array) -> Dictionary:
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var each: int = 0
	for x: Dictionary in e.actions.slice(e.actions.find(a) + 1):
		var words: PackedStringArray = x["args"]
		if str(x["verb"]) == "BUFF" and words.has("COUNT") and words[0] == "DMG":
			each += words[1].to_int()
	var args: PackedStringArray = a["args"]
	var bare: int = engine.stat(s, me, "dmg")
	var adds: Array = []
	for x: Variant in ore:
		var pair: Array = x
		var wearer: HeroState = s.hero(str(pair[0]))
		var worn: PackedStringArray = wearer.equipment.duplicate()
		wearer.equipment.remove_at(wearer.equipment.find(str(pair[1])))
		var without: int = engine.stat(s, me, "dmg")
		wearer.equipment = worn
		var word: Array = _melted_word(str(pair[1]), engine.catalog.get_card(str(ctx.get("card", ""))))
		adds.append(each * _melt_worth(str(pair[1]), args) + without - bare + (JsonUtil.as_int(word[1]) if not word.is_empty() and str(word[0]) == "dmg" else 0))
	return {"hit": bare + each * JsonUtil.as_int(ctx.get("count", 0)), "adds": adds}


## A card put away counts once, one with the second tag twice.
func _melt_worth(cid: String, args: PackedStringArray) -> int:
	var c: CardDef = engine.catalog.get_card(cid)
	return 2 if args.size() > 1 and c != null and c.has_trait(args[1].trim_prefix("{").trim_suffix("}")) else 1


## Whether `h` stands in the range the KO'd hero of `ctx` had where it fell (ctx.fell: [hex, range, big]).
static func _reached_as_it_fell(ctx: Dictionary, h: HeroState) -> bool:
	var at: Array = JsonUtil.as_array(ctx.get("fell", []))
	if at.size() < 3 or not h.is_on_map():
		return false
	return Hex.distance(JsonUtil.as_hex(at[0]), h.hex) - (1 if JsonUtil.as_bool(at[2]) else 0) - (1 if h.big else 0) <= JsonUtil.as_int(at[1])


## After a battle: deferred "if you win" effects of the winners run, the losers' are dropped.
func on_battle_done(s: GameState, winners: Array[HeroState], members: Array[HeroState]) -> void:
	var keep: Array[Dictionary] = []
	var due: Array[Dictionary] = []
	var fell: Dictionary = {}
	if s.battle_index >= 0 and s.battle_index < s.battles.size():
		fell = JsonUtil.as_dict(s.battles[s.battle_index].get("fell", {}))
	for d: Dictionary in s.deferred:
		var h: HeroState = s.hero(str(d.get("hero", "")))
		if h != null and h.is_ko() and fell.has(h.id) and str(d.get("fx", "")).contains(" LOSE_BELOW ") \
				and not winners.any(func(w: HeroState) -> bool: return s.same_team(w, h)):
			# "If you lose this Battle and your Hero has 0 HP": it is out by now, and it still goes off where it fell.
			var last: Dictionary = d.duplicate(true)
			var its: Dictionary = JsonUtil.as_dict(last.get("ctx", {}))
			its["fell"] = fell[h.id]
			last["ctx"] = its
			due.append(last)
		elif h == null or not members.has(h):
			keep.append(d)
		else:
			due.append(d)
	s.deferred = keep
	var reached: Dictionary = {}
	for w: HeroState in winners:
		reached[w.id] = members.filter(func(o: HeroState) -> bool: return not winners.has(o) and engine.in_range(s, w, o)).map(func(o: HeroState) -> String: return o.id)
	for d: Dictionary in due:
		var h: HeroState = s.hero(str(d.get("hero", "")))
		var e: FxEffect = FxEffect.parse_line(str(d.get("fx", "")))
		if e == null:
			continue
		var won: bool = winners.has(h)
		var holds: bool = false
		match e.cond:
			"WIN":
				holds = won
			"WIN_ALLY":
				# "… wins a Battle with another friendly Hero in it".
				for o: HeroState in members:
					if won and o != h and s.same_team(o, h):
						holds = true
			"LOSE_BELOW":
				# "If you lose this Battle and your Hero falls below N HP": its HP once the hits have landed.
				holds = not won and h.hp < e.cond_arg.to_int()
			"LOSE":
				holds = not won
			"WIN_HALF":
				# "… win a Battle against an Opponent's Hero with half their HP or less": the HP on the table as the
				# winner was named, before this battle's hits (Marko 2026-12-09).
				var then: Dictionary = {}
				for b: Dictionary in s.battles:
					if JsonUtil.as_strings(b.get("heroes", [])).has(h.id):
						then = JsonUtil.as_dict(b.get("hp_then", {}))
				for o: HeroState in members:
					var was: Array = JsonUtil.as_array(then.get(o.id, []))
					if won and not s.same_team(o, h) and was.size() == 2 and JsonUtil.as_int(was[0]) * 2 <= JsonUtil.as_int(was[1]):
						holds = true
		if holds and not e.also.is_empty():
			# What stands after an AND is asked now, with the battle over.
			var now: Dictionary = JsonUtil.as_dict(d.get("ctx", {})).duplicate()
			now["battle"] = s.battle_index
			holds = _also_holds(s, now, e)
		if holds:
			# It waited for the battle, so by now nothing on the table says where it comes from: name the card.
			var ctx: Dictionary = JsonUtil.as_dict(d.get("ctx", {}))
			var from: CardDef = engine.catalog.get_card(str(ctx.get("card", "")))
			if from != null:
				var at: int = -1
				for i: int in from.effects.size():
					if from.effects[i].line == str(d.get("fx", "")):
						at = i
				s.event("triggered", {"hero": h.id, "player": h.owner, "card": from.id, "index": at, "after": "battle"})
			# "If you win this Battle, an Enemy in this Battle …": no hit without reach, and no effect either (Marko
			# 2026-12-30). The reach is that of the card's hero; for a Combo or an Assist, of any winner.
			var by_loser: bool = not won and _only_on(e, ["ALL_FRIENDLY_IN_BATTLE"]) and str(d.get("fx", "")).contains(" BY_OPP")
			if won or by_loser:
				var struck: Array = []
				for w: HeroState in winners:
					if w == h or by_loser or (from != null and (from.type == "Combo" or from.type == "Assist") and s.same_team(w, h)):
						struck.append_array(JsonUtil.as_array(reached[w.id]))
				ctx["missed"] = members.filter(func(o: HeroState) -> bool: return not winners.has(o) and not struck.has(o.id)).map(func(o: HeroState) -> String: return o.id)
				if struck.is_empty() and (by_loser or _only_on(e, ["ENEMY", "ALL_ENEMY_IN_BATTLE"])):
					s.event("fx_missed", {"hero": h.id, "player": h.owner, "card": ctx.get("card", "")})
					continue
			e.set_cond("")
			run(s, ctx, e)


## Does every step of the effect go to one of these targets?
static func _only_on(e: FxEffect, targets: Array) -> bool:
	return not e.range and not e.actions.is_empty() and e.actions.all(func(a: Dictionary) -> bool: return targets.has(str(a.get("target", ""))))


## Does the effect count now? Its IF condition and BONUS, and, for an effect that an INSTEAD
## effect right after it replaces, whether that replacement holds (then this one does not).
func cond_ok(s: GameState, ctx: Dictionary, e: FxEffect) -> bool:
	if not _holds(s, ctx, e):
		return false
	if e.instead:
		return true
	var card: CardDef = engine.catalog.get_card(str(ctx.get("card", "")))
	if card == null:
		return true
	for i: int in card.effects.size() - 1:
		if card.effects[i].line == e.line:
			var next: FxEffect = card.effects[i + 1]
			if next.instead and next.when == e.when and _holds(s, ctx, next):
				return false
			break
	return true


## A colorless card's colour bonus: the hero in the context is one of the card's bonus colours
## (or the colour the effect names).
func bonus_ok(s: GameState, ctx: Dictionary, e: FxEffect) -> bool:
	var card: CardDef = engine.catalog.get_card(str(ctx.get("card", "")))
	var hero: HeroState = s.hero(str(ctx.get("hero", "")))
	if card == null or hero == null:
		return false
	var hc: CardDef = engine.catalog.get_card(hero.card_id)
	if hc == null:
		return false
	# A tag bonus ("{Flazzard} Bonus:", Marko 2026-11-21): the hero is called that (name or alias), or the card it
	# plays as now carries the tag, read as the first tag is.
	if not e.bonus_tag.is_empty():
		return engine.hero_is(s, hero, e.bonus_tag)
	if not e.bonus_color.is_empty():
		return hc.color.to_upper() == e.bonus_color
	return card.has_bonus_for(hc.color)


## This card's own cost change (OWN_COST) when played for `hero` (null: no hero, so no bonus).
func own_cost(s: GameState, p: PlayerState, card: CardDef, hero: HeroState) -> int:
	var total: int = 0
	var ctx: Dictionary = {"player": p.slot, "hero": hero.id if hero != null else "", "card": card.id, "stage": ""}
	for e: FxEffect in card.effects:
		if not (e.has_verb("OWN_COST") or e.has_verb("TRADE_IN")) or not cond_ok(s, ctx, e):
			continue
		for a: Dictionary in e.actions:
			var args: PackedStringArray = a["args"]
			if str(a["verb"]) == "OWN_COST":
				# PER GRAVE {Tag} [n]: for each n such cards in the player's graveyard.
				var per: int = args.find("PER")
				var times: int = 1
				if per >= 0 and per + 2 < args.size() and args[per + 1] == "GRAVE":
					@warning_ignore("integer_division")
					times = grave_count(s, p.slot, args[per + 2]) / maxi(args[per + 3].to_int() if per + 3 < args.size() else 1, 1)
				total += args[0].to_int() * times
			# "… this card costs 2 Energy less" for a card traded in: counted while there is one to trade (the play
			# itself asks whether its player does).
			elif str(a["verb"]) == "TRADE_IN" and not engine.trade_ways(s, p, card, hero).is_empty():
				total += args[1].to_int()
	return total


func _holds(s: GameState, ctx: Dictionary, e: FxEffect) -> bool:
	if e.bonus and not bonus_ok(s, ctx, e):
		return false
	if e.waits_for_battle():
		return true
	var args: PackedStringArray = e.cond_args
	if args.is_empty() and not e.cond_arg.is_empty():
		args = PackedStringArray([e.cond_arg])
	return cond_holds(s, ctx, e.cond, args) and _also_holds(s, ctx, e)


## The conditions after an AND, all of them.
func _also_holds(s: GameState, ctx: Dictionary, e: FxEffect) -> bool:
	for more: Dictionary in e.also:
		if not cond_holds(s, ctx, str(more["cond"]), JsonUtil.as_strings(more["args"])):
			return false
	return true


## Does the condition hold now for the card and hero the context names? Also what REQUIRE asks.
func cond_holds(s: GameState, ctx: Dictionary, cond: String, args: PackedStringArray) -> bool:
	var arg0: String = args[0] if not args.is_empty() else ""
	var player: int = JsonUtil.as_int(ctx.get("player", -1), -1)
	match cond:
		"":
			return true
		"OPP_COUNT":
			# ONLY: exactly that many.
			return _enough(battle_enemies(s, ctx).size(), args)
		"OPP_PWR":
			# Asked while a power is being worked out, it does not hold: two such passives never chase each other.
			if _pwr_guard:
				return false
			_pwr_guard = true
			var strong: bool = false
			for h: HeroState in battle_enemies(s, ctx):
				if engine.stat(s, h, "pwr") >= arg0.to_int():
					strong = true
			_pwr_guard = false
			return strong
		"GRAVE":
			return grave_count(s, player, arg0) >= maxi(args[1].to_int() if args.size() > 1 else 1, 1)
		"GRAVE_MORE":
			return args.size() >= 2 and grave_count(s, player, args[0]) > grave_count(s, player, args[1])
		"OPP_PLAYED":
			return _opp_played(s, ctx, args)
		"PWR_TIED":
			var mine: int = 0
			var theirs: Dictionary[int, int] = {}
			for id: String in _battle_ids(s, ctx):
				var h: HeroState = s.hero(id)
				if h == null or not h.is_on_map():
					continue
				var t: int = s.team_of(h.owner)
				if t == s.team_of(player):
					mine += engine.stat(s, h, "pwr")
				else:
					theirs[t] = JsonUtil.as_int(theirs.get(t, 0)) + engine.stat(s, h, "pwr")
			return theirs.values().has(mine)
		"LOW_HP":
			var low: HeroState = s.hero(str(ctx.get("hero", "")))
			return low != null and low.hp <= arg0.to_int()
		"ON_STAGE":
			return engine.stage_under(s, s.hero(str(ctx.get("hero", "")))) != null
		"CLAIMED_LAST_TURN":
			# A claim keeps the stage's terrain through the turn after it: that stamp says when it was.
			return not _claimed_last_turn(s, player, true).is_empty()
		"TAG":
			# The filter of a PLAYED line: on_card_played checks it against the card.
			return true
		"ACTIVATED":
			var hero_id: String = str(ctx.get("hero", ""))
			return not hero_id.is_empty() and s.active.get(JsonUtil.as_int(ctx.get("player", -1)), "") == hero_id
		"STAYS":
			return engine.stays(s, s.hero(str(ctx.get("hero", ""))))
		# DQ2 (2026-12-09).
		"HAS_EVO":
			var evolved: HeroState = s.hero(str(ctx.get("hero", "")))
			return evolved != null and (not evolved.evolutions.is_empty() or not evolved.temp_evo.is_empty())
		"OPP_TAG":
			for h: HeroState in battle_enemies(s, ctx):
				if engine.hero_has_tag(s, h, arg0):
					return true
			return false
		"TWO_ON_ONE":
			# "… in a Battle with another friendly Hero against only 1 Opponent's Hero".
			var friends: int = 0
			for id: String in _battle_ids(s, ctx):
				var f: HeroState = s.hero(id)
				if f != null and f.is_on_map() and s.team_of(f.owner) == s.team_of(player):
					friends += 1
			return friends >= 2 and battle_enemies(s, ctx).size() == 1
		"NO_BATTLE":
			var idle: HeroState = s.hero(str(ctx.get("hero", "")))
			return idle != null and not engine.in_a_battle(s, idle)
		"PUT_ENERGY":
			# Asked as the player's Energy goes into the stage the hero stands on (on_energy_put), and at no other time.
			return JsonUtil.as_bool(ctx.get("put_energy", false))
		"KO_LAST_TURN":
			return engine.ko_count(s, player, s.turn - 1) > 0
		"IN_PLAY":
			# Every card named is in play on the player's side (an Assist, or on one of its heroes).
			for name: String in args:
				if not in_play(s, player, name):
					return false
			return not args.is_empty()
		"ALLIES":
			# At least n of the player's heroes with the tag are in the battle (the context's, else the one fought).
			var with_tag: int = 0
			for id: String in _battle_ids(s, ctx):
				var ally: HeroState = s.hero(id)
				if ally != null and ally.is_on_map() and s.team_of(ally.owner) == s.team_of(player) and (arg0 == "ANY" or engine.hero_is(s, ally, arg0)):
					with_tag += 1
			return with_tag >= maxi(args[1].to_int() if args.size() > 1 else 1, 1)
		"GRAVE_CARD":
			if player < 0 or player >= s.players.size():
				return false
			# GRAVE_CARD {Name} [n]: n copies of it.
			var copies: int = 0
			for cid: String in s.player(player).graveyard:
				if _named(engine.catalog.get_card(cid), arg0):
					copies += 1
			return copies >= maxi(args[1].to_int() if args.size() > 1 else 1, 1)
		# DQ4 (2026-12-29).
		"ALONE":
			var lone: HeroState = s.hero(str(ctx.get("hero", "")))
			return lone != null and _alone(s, lone, JsonUtil.as_int(ctx.get("battle", s.battle_index), -1))
		"OPP_IN_RANGE":
			var looker: HeroState = s.hero(str(ctx.get("hero", "")))
			if looker == null or not looker.is_on_map():
				return false
			return _enough(s.heroes.filter(func(h: HeroState) -> bool: return h.is_on_map() and not s.same_team(h, looker) and engine.in_range(s, looker, h)).size(), args)
		"OPP_HALF":
			return battle_enemies(s, ctx).any(func(h: HeroState) -> bool: return h.hp * 2 <= engine.max_hp(s, h))
		"OPP_CLAIMED_LAST_TURN":
			return not _claimed_last_turn(s, player, false).is_empty()
		# DQ3 (2026-12-28).
		"SAME_STAGE":
			# At least n of the player's heroes on one stage; ALL: every hero it has, and at least n.
			var own: Array[HeroState] = s.heroes_of(player)
			var on: Dictionary[String, int] = {}
			for h: HeroState in own:
				var under: StageState = engine.stage_under(s, h)
				if under != null:
					on[under.id] = on.get(under.id, 0) + 1
			var need: int = maxi(arg0.to_int(), 1)
			if args.has("ALL"):
				need = maxi(need, own.size())
			return on.values().any(func(k: int) -> bool: return k >= need)
		"FEWER_STAGES":
			var claimed_mine: int = 0
			var claimed_theirs: Dictionary[int, int] = {}
			for st: StageState in s.stages:
				if not st.is_claimed():
					continue
				var holder: int = s.team_of(st.claimed_by)
				if holder == s.team_of(player):
					claimed_mine += 1
				else:
					claimed_theirs[holder] = claimed_theirs.get(holder, 0) + 1
			return claimed_theirs.values().any(func(k: int) -> bool: return k > claimed_mine)
		"OPP_LEADS":
			# CLASSIC has no points: there a claimed stage counts what it is worth in a match for points.
			var worth: Callable = func(team: int) -> int:
				if s.settings.points():
					return s.points_of(team)
				return MatchSettings.POINTS_STAGE * s.stages.filter(func(st: StageState) -> bool: return st.is_claimed() and s.team_of(st.claimed_by) == team).size()
			var own: int = JsonUtil.as_int(worth.call(s.team_of(player)))
			return s.players.any(func(p: PlayerState) -> bool: return p.team != s.team_of(player) and JsonUtil.as_int(worth.call(p.team)) - own >= maxi(arg0.to_int(), 1))
		"QUIET_TURN":
			return s.battles.is_empty()
		"WEARS":
			return not engine.equipment_with(s.hero(str(ctx.get("hero", ""))), arg0).is_empty()
		"FULL_HP":
			var whole: HeroState = s.hero(str(ctx.get("hero", "")))
			return whole != null and not whole.is_ko() and whole.hp >= engine.max_hp(s, whole)
		"IN_START":
			var waiting: HeroState = s.hero(str(ctx.get("hero", "")))
			return waiting != null and waiting.zone == HeroState.ZONE_STRIP
		"WON_LAST_TURN":
			for w: Dictionary in s.wins:
				var champion: HeroState = s.hero(str(w.get("hero", "")))
				if JsonUtil.as_int(w.get("turn", -1), -1) == s.turn - 1 and champion != null and champion.owner == player \
						and (arg0.is_empty() or engine.hero_is(s, champion, arg0)):
					return true
			return false
		"FOR":
			# Whose doing or whose hit a card in play watches for: SELF is that hero, by name or tag.
			var watched_hero: HeroState = s.hero(str(ctx.get("hero", "")))
			return watched_hero != null and engine.hero_is(s, watched_hero, arg0)
		"IN_FORM":
			return _in_form(s, player, arg0) != null
		"KO_BY_SELF":
			# On a DEALT line: the hit KO'd that hero.
			return not _koed_by(s, ctx).is_empty()
		"HIT_WITHIN":
			# The hero that dealt the DMG was up to n hexes away as it landed.
			var blow: Dictionary = JsonUtil.as_dict(ctx.get("hit", {}))
			return blow.has("far") and JsonUtil.as_int(blow["far"]) <= arg0.to_int()
		"FACE_OFF":
			# SELF and exactly one opponent's hero are the only heroes on the stage it stands on.
			var duellist: HeroState = s.hero(str(ctx.get("hero", "")))
			var ground: StageState = engine.stage_under(s, duellist) if duellist != null and duellist.is_on_map() else null
			if ground == null:
				return false
			var there: Array[HeroState] = s.heroes_on_stage(ground)
			return there.size() == 2 and there.has(duellist) and not s.same_team(there[0], there[1])
		"BY_OPP":
			# The DMG that set a HURT line off was an opponent's doing. PHASE <P>: taken in that phase.
			var hit: Dictionary = JsonUtil.as_dict(ctx.get("hit", {}))
			var hit_team: int = JsonUtil.as_int(hit.get("team", -1), -1)
			var in_phase: int = args.find("PHASE")
			if in_phase >= 0 and in_phase + 1 < args.size() and str(hit.get("phase", "")).to_upper() != args[in_phase + 1]:
				return false
			return hit_team >= 0 and hit_team != s.team_of(player)
		"FALLEN":
			return engine.fallen_count(s, player, arg0) >= maxi(args[1].to_int() if args.size() > 1 else 1, 1)
		"OPP_EQUIPPED":
			# In a battle only the heroes in it count, else every enemy on the map.
			var team: int = s.team_of(JsonUtil.as_int(ctx.get("player", 0)))
			var in_battle := PackedStringArray()
			if s.phase == GameState.PHASE_BATTLE and s.battle_index >= 0 and s.battle_index < s.battles.size():
				in_battle = JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", []))
			for h: HeroState in s.heroes:
				if s.team_of(h.owner) == team or not h.is_on_map():
					continue
				if not in_battle.is_empty() and not in_battle.has(h.id):
					continue
				for eid: String in h.equipment:
					var c: CardDef = engine.catalog.get_card(eid)
					# Without a tag (or ANY): any Equipment at all.
					if c != null and (arg0.is_empty() or arg0 == "ANY" or c.has_trait(arg0.trim_prefix("{").trim_suffix("}"))):
						return true
			return false
		"COPIES":
			# This card played this many times by the player in this phase (this one included).
			var n: int = 0
			for ev: Dictionary in s.log:
				if JsonUtil.as_int(ev.get("turn", -1)) == s.turn and str(ev.get("phase", "")) == s.phase \
						and str(ev.get("type", "")) == "action" and str(ev.get("card", "")) == str(ctx.get("card", "")) \
						and JsonUtil.as_int(ev.get("player", -1)) == JsonUtil.as_int(ctx.get("player", -2)):
					n += 1
			return n >= maxi(arg0.to_int(), 1)
	return false


## n or more of them (1 without a number), or with ONLY exactly n.
static func _enough(have: int, args: PackedStringArray) -> bool:
	var want: int = maxi(args[0].to_int() if not args.is_empty() else 1, 1)
	return have == want if args.has("ONLY") else have >= want


## The stages the player (`own`), or an opponent, claimed last turn. A claim keeps the stage's terrain through the turn
## after it: that stamp says when it was.
func _claimed_last_turn(s: GameState, player: int, own: bool) -> Array[StageState]:
	return s.stages.filter(func(st: StageState) -> bool:
		return st.is_claimed() and st.terrain_until_turn == s.turn \
			and (st.claimed_by == player if own else s.team_of(st.claimed_by) != s.team_of(player)))


## Does a passive of a card on `h` (its own, an Evolution, an Equipment) say this of `card`: ANY_COLOR or BAN_TAG
## with a tag the card carries?
func tag_passive(s: GameState, h: HeroState, verb: String, card: CardDef) -> bool:
	for src: Dictionary in sources(s):
		if src["hero"] != h:
			continue
		var from: CardDef = src["card"]
		for e: FxEffect in from.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				var args: PackedStringArray = a["args"]
				if str(a["verb"]) == verb and card.has_trait(args[0].trim_prefix("{").trim_suffix("}")) and cond_ok(s, _ctx_of(src), e):
					return true
	return false


const MOVERS: Array[String] = ["KNOCKBACK", "MOVE", "SWAP", "TELEPORT", "REWIND", "JOIN", "REVERSE_ROLL", "MOVE_STAGE", "MOVE_PAIR", "GO_TO_BLOOM"]

## The heroes these effects of `ctx`'s card could move, as far as can be told before anything is picked: every
## hero a moving action could be pointed at.
func could_move(s: GameState, ctx: Dictionary, effects: Array) -> Array[HeroState]:
	var out: Array[HeroState] = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for e: FxEffect in effects:
		if e.when == "PASSIVE" or e.when == "REVEAL" or FxEffect.TRIGGER_WHENS.has(e.when) or not cond_ok(s, ctx, e):
			continue
		var last: Array[HeroState] = []
		for a: Dictionary in e.actions:
			var verb: String = str(a["verb"])
			var target: String = str(a["target"])
			var aimed: Array[HeroState] = []
			if FxEffect.PICKED_TARGETS.has(target):
				for id: Variant in _hero_options(s, ctx, e, target, verb):
					aimed.append(s.hero(str(id)))
			elif target == "LAST":
				aimed = last
			elif FxEffect.HERO_TARGETS.has(target):
				aimed = _targets(s, ctx, e, target, null, verb)
			if not aimed.is_empty():
				last = aimed
			if not MOVERS.has(verb):
				continue
			if me != null and ["SWAP", "JOIN", "REVERSE_ROLL", "MOVE_PAIR", "GO_TO_BLOOM"].has(verb):
				aimed = aimed + ([me] as Array[HeroState])
			if verb == "MOVE_STAGE" and me != null and engine.stage_under(s, me) != null:
				for h: HeroState in s.heroes:
					if h.is_on_map() and engine.stage_under(s, h) == engine.stage_under(s, me):
						aimed.append(h)
			for h: HeroState in aimed:
				if h != null and h.is_on_map() and not out.has(h):
					out.append(h)
	return out


## The hero whose meals a MEAL action makes: SELF, or with FOR {Name} the player's hero on the map called that.
func _cook(s: GameState, ctx: Dictionary, args: PackedStringArray) -> HeroState:
	return _hero_after(s, ctx, args, "FOR")


## SELF, or the player's hero on the map called what follows `word` in the action (null when it is not there).
func _hero_after(s: GameState, ctx: Dictionary, args: PackedStringArray, word: String) -> HeroState:
	var at: int = args.find(word)
	if at < 0 or at + 1 >= args.size():
		return s.hero(str(ctx.get("hero", "")))
	for h: HeroState in s.heroes_of(JsonUtil.as_int(ctx.get("player", -1), -1)):
		if h.is_on_map() and engine.hero_is(s, h, args[at + 1]):
			return h
	return null


## Is the card called that ("{Red Blade}")? Upper and lower case are the same.
static func _named(card: CardDef, name: String) -> bool:
	return card != null and card.name.strip_edges().to_lower() == name.trim_prefix("{").trim_suffix("}").strip_edges().to_lower()


## A card called that is in play on the player's side: one of its Assists, or an Equipment or Evolution on one of
## its heroes.
func in_play(s: GameState, slot: int, name: String) -> bool:
	if slot < 0 or slot >= s.players.size():
		return false
	for aid: String in s.player(slot).assists:
		if _named(engine.catalog.get_card(aid), name):
			return true
	for h: HeroState in s.heroes_of(slot):
		if h.is_ko():
			continue
		var worn: PackedStringArray = h.equipment.duplicate()
		worn.append_array(h.evolutions)
		worn.append(h.temp_evo)
		for cid: String in worn:
			if _named(engine.catalog.get_card(cid), name):
				return true
	return false


## The player's Energy just went into `st`: "If X puts Energy into a Stage, …" (END IF PUT_ENERGY) runs for each of
## its heroes on that stage whose card says so.
func on_energy_put(s: GameState, slot: int, st: StageState) -> void:
	for src: Dictionary in sources(s):
		var h: HeroState = src["hero"]
		if h == null or h.owner != slot or not h.is_on_map() or not st.covers(h.hex) or h.has_status("no_energy"):
			continue
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("END"):
			if e.cond != "PUT_ENERGY":
				continue
			var ctx: Dictionary = _ctx_of(src)
			ctx["put_energy"] = true
			if cond_ok(s, ctx, e):
				s.event("triggered", {"hero": h.id, "player": slot, "card": card.id, "index": card.effects.find(e)})
				run(s, ctx, e)


## Hero `h` spent a core or deactivated one: the CORE_USED lines that watch it run, with SELF = that hero. A stage's
## line is for a hero standing on it, a line of a card on the hero for that hero, an Assist's for its player's
## heroes. ONCE on such a line is once a turn for each player (a stage is shared; a card in play has one player).
func on_core_used(s: GameState, h: HeroState) -> void:
	if h == null:
		return
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		var st: StageState = src["stage"]
		var on: HeroState = src["hero"]
		if st != null:
			if not h.is_on_map() or not st.covers(h.hex):
				continue
		elif on != null:
			if on != h:
				continue
		elif JsonUtil.as_int(src["player"]) != h.owner:
			continue
		for index: int in card.effects.size():
			var e: FxEffect = card.effects[index]
			if e.when != "CORE_USED":
				continue
			var ctx: Dictionary = {"player": h.owner, "hero": h.id, "card": card.id, "stage": st.id if st != null else ""}
			if not cond_ok(s, ctx, e):
				continue
			var key: String = "core_used|%s|%d|%d" % [st.id if st != null else card.id, h.owner, index]
			if e.once:
				if s.abilities_used.has(key):
					continue
				s.abilities_used.append(key)
			s.event("triggered", {"hero": h.id, "player": h.owner, "card": card.id, "index": index, "stage": ctx["stage"]})
			run(s, ctx, e)


## Does a card in play have a line for this kind of moment?
func watched(s: GameState, when: String) -> bool:
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		if src["stage"] == null and card.effects.any(func(e: FxEffect) -> bool: return e.when == when):
			return true
	return false


## The cards in play answer what happened (GameState.triggers): the oldest first, for each every line that watches it,
## the player with the initiative first. One at a time: when a line asks something, the rest wait for the answer, so
## nobody picks from what is no longer there.
func fire_triggers(s: GameState) -> void:
	while not s.triggers.is_empty() and s.pending.is_empty() and s.pending_knockbacks.is_empty() and not s.is_over():
		if str(s.triggers[0].get("when", "")) == "HIT_BACK":
			var back: Dictionary = s.triggers[0]
			s.triggers.pop_front()
			engine.return_hit(s, back)
		elif str(s.triggers[0].get("when", "")) == "KO_SEARCH":
			var due: Dictionary = s.triggers[0]
			s.triggers.pop_front()
			var look: FxEffect = FxEffect.parse_line("BATTLE: SEARCH ME " + " ".join(JsonUtil.as_strings(due.get("args", []))))
			run(s, {"player": due["player"], "hero": "", "card": due.get("card", ""), "stage": ""}, look)
		elif not _fire_next(s, s.triggers[0]):
			s.triggers.pop_front()


## The next line that answers `t` and has not yet; false when there is none left.
func _fire_next(s: GameState, t: Dictionary) -> bool:
	var done: Array = JsonUtil.as_array(t.get("done", []))
	var copies: Dictionary[String, int] = {}
	for src: Dictionary in sources(s):
		if src["stage"] != null:
			continue
		var card: CardDef = src["card"]
		var on: HeroState = src["hero"]
		var where: String = "%s|%s" % [on.id if on != null else str(src["player"]), card.id]
		var copy: int = copies.get(where, 0)
		copies[where] = copy + 1
		for index: int in card.effects.size():
			var e: FxEffect = card.effects[index]
			if e.when != str(t.get("when", "")):
				continue
			var key: String = "%s|%d|%d" % [where, copy, index]
			if done.has(key):
				continue
			var ctx: Dictionary = _trigger_ctx(s, t, src)
			if ctx.is_empty():
				continue
			done.append(key)
			t["done"] = done
			var once: String = "trigger|" + key
			if not cond_ok(s, ctx, e) or (e.once and s.abilities_used.has(once)):
				return true
			var told: Dictionary = {"hero": ctx["hero"], "player": ctx["player"], "card": card.id, "index": index}
			var line: FxEffect = _asking(e) if e.optional else e
			if not first_error(s, ctx, line).is_empty():
				return true
			if e.once:
				s.abilities_used.append(once)
			if e.optional and line.actions[0]["verb"] != "CHOOSE":
				# "may": it is told only once the player said yes.
				ctx["told"] = told
			else:
				s.event("triggered", told)
			run(s, ctx, line)
			return true
	return false


## Whom a line of the card in play `src` is for when it answers `t`: the hero that dealt or took the hit (its own card,
## or one of its player's Assists), the card's own hero for a discard. Empty when it is none of its business.
func _trigger_ctx(s: GameState, t: Dictionary, src: Dictionary) -> Dictionary:
	var on: HeroState = src["hero"]
	var slot: int = JsonUtil.as_int(src["player"])
	var card: CardDef = src["card"]
	if str(t["when"]) == "DISCARDED":
		return _ctx_of(src) if JsonUtil.as_int(t.get("player", -1), -1) == slot else {}
	if str(t["when"]) == "RINGED_OUT":
		# "Whenever an Opponent's Hero is ringed out, they take …": LAST is that hero.
		var out_hero: HeroState = s.hero(str(t.get("to", "")))
		if out_hero == null or out_hero.is_ko() or s.team_of(out_hero.owner) == s.team_of(slot):
			return {}
		var rung: Dictionary = _ctx_of(src)
		rung["last"] = [out_hero.id]
		return rung
	var who: HeroState = s.hero(str(t.get("by" if str(t["when"]) == "DEALT" else "to", "")))
	if who == null or who.is_ko() or who.is_hidden() or who.owner != slot or (on != null and on != who):
		return {}
	return {"player": slot, "hero": who.id, "card": card.id, "stage": "",
		"hit": {"by": t.get("by", ""), "to": t.get("to", ""), "team": t.get("team", -1), "phase": t.get("phase", ""), "far": t.get("far", 99)}}


## An OPTIONAL line that fires by itself, as a question: where a hero or a hex is picked anyway, "no" is one of the
## answers (MAY: the hero itself, its own hex); else a yes or no first.
func _asking(e: FxEffect) -> FxEffect:
	var ask := FxEffect.new()
	ask.when = e.when
	ask.range = e.range
	ask.cond = e.cond
	ask.cond_arg = e.cond_arg
	ask.cond_args = e.cond_args
	ask.also = e.also
	var first: Dictionary = e.actions[0].duplicate(true)
	if (str(first["verb"]) == "MOVE" and str(first["target"]) == "SELF") or ["ENEMY", "FRIENDLY", "OTHER"].has(str(first["target"])):
		var words: PackedStringArray = first["args"]
		words.append("MAY")
		first["args"] = words
		ask.actions.append(first)
		for i: int in range(1, e.actions.size()):
			ask.actions.append(e.actions[i])
	else:
		ask.actions.append({"verb": "CHOOSE", "target": "ME", "args": PackedStringArray(), "branches": [e.actions.duplicate(true), [{"verb": "NOOP", "target": "", "args": PackedStringArray()}]]})
	ask.line = ask.to_fx()
	return ask


## MAY on an action that picks a hero ("he may deal 1 DMG to another Hero in Range"): always asked, SELF for nobody.
func _may_pick(s: GameState, ctx: Dictionary, e: FxEffect, a: Dictionary, answer: Variant) -> Dictionary:
	if answer != null:
		return {}
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var options: Array = _hero_options(s, ctx, e, str(a["target"]), str(a["verb"]))
	if me == null or options.is_empty():
		return {"error": "no hero it could work on"}
	options.append(me.id)
	var card: CardDef = engine.catalog.get_card(str(ctx.get("card", "")))
	return {"player": JsonUtil.as_int(ctx.get("player", 0)), "kind": "hero", "options": options, "none": me.id,
		"prompt": "%s: pick a hero, or nobody" % (card.name if card != null else "")}


## Is `answer` the "no" of an action with MAY?
func _declined(s: GameState, ctx: Dictionary, a: Dictionary, answer: Variant) -> bool:
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	if me == null or answer == null:
		return true
	return JsonUtil.as_hex(answer) == me.hex if str(a["verb"]) == "MOVE" else str(answer) == me.id


## Heroes of the battle the context is about: the one it names, else the one being fought, as long as the
## context's hero is in it. Empty outside a battle.
func _battle_ids(s: GameState, ctx: Dictionary) -> PackedStringArray:
	if s.phase != GameState.PHASE_BATTLE:
		return PackedStringArray()
	var index: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
	if index < 0 or index >= s.battles.size():
		return PackedStringArray()
	var ids: PackedStringArray = JsonUtil.as_strings(s.battles[index].get("heroes", []))
	var hero_id: String = str(ctx.get("hero", ""))
	if not hero_id.is_empty() and not ids.has(hero_id):
		return PackedStringArray()
	return ids


## The opponents' heroes in that battle.
func battle_enemies(s: GameState, ctx: Dictionary) -> Array[HeroState]:
	var out: Array[HeroState] = []
	var team: int = s.team_of(JsonUtil.as_int(ctx.get("player", 0)))
	for id: String in _battle_ids(s, ctx):
		var h: HeroState = s.hero(id)
		if h != null and h.is_on_map() and s.team_of(h.owner) != team:
			out.append(h)
	return out


## Cards with that tag in the player's graveyard.
func grave_count(s: GameState, slot: int, tag: String) -> int:
	var n: int = 0
	if slot < 0 or slot >= s.players.size():
		return 0
	for cid: String in s.player(slot).graveyard:
		var c: CardDef = engine.catalog.get_card(cid)
		if c != null and c.has_trait(tag.trim_prefix("{").trim_suffix("}")):
			n += 1
	return n


## What cards count for `h` over the match ("for each 5 DMG he dealt / HP he lost during this match") and what that gives
## it now, once there is something to count: [{card, counts "DEALT" | "LOST", n, stat, amount}].
func match_tally(s: GameState, h: HeroState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for src: Dictionary in sources(s):
		if src["hero"] != h:
			continue
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects:
			if e.actions.is_empty() or str(e.actions[0].get("verb", "")) != "BUFF":
				continue
			var args: PackedStringArray = JsonUtil.as_strings(e.actions[0].get("args", []))
			var at: int = args.find("PER")
			if at < 2 or at + 2 >= args.size() or not args[at + 1] in ["DEALT", "LOST"]:
				continue
			var n: int = h.dealt if args[at + 1] == "DEALT" else h.lost
			if n <= 0:
				continue
			@warning_ignore("integer_division")
			var times: int = n / maxi(args[at + 2].to_int(), 1)
			out.append({"card": card, "counts": args[at + 1], "n": n, "stat": args[0].to_lower(), "amount": args[1].to_int() * times})
	return out


## What in play counts `slot`'s graveyard, in the order of sources(): the mark beside the pile and the gold cards in it.
## A card in a hand is not here, it would tell the other side what is held. Each:
##   "card" CardDef, "hero" its hero's id or "", "tag" the counted tag and "n" how many there are;
##   "times" how often the effect holds now (0: not yet), "need" how many cards one time takes;
##   "other" and "other_n" the tag it is compared with (GRAVE_MORE), else "" and 0;
##   "verb", "stat" (of a BUFF) and "amount" (all times together, 0 when the verb has no number).
func grave_watch(s: GameState, slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for src: Dictionary in sources(s):
		if JsonUtil.as_int(src["player"]) != slot:
			continue
		var card: CardDef = src["card"]
		var hero: HeroState = src["hero"]
		for e: FxEffect in card.effects:
			if e.actions.is_empty():
				continue
			var act: Dictionary = e.actions[0]
			var args: PackedStringArray = JsonUtil.as_strings(act.get("args", []))
			var at: int = args.find("PER")
			var tag: String = ""
			var other: String = ""
			var need: int = 1
			var per: bool = at >= 0 and at + 2 < args.size() and args[at + 1] == "GRAVE"
			if per:
				tag = args[at + 2]
				need = maxi(args[at + 3].to_int() if at + 3 < args.size() else 1, 1)
			else:
				for one: Dictionary in e.conds():
					var words: PackedStringArray = one["args"]
					if str(one["cond"]) == "GRAVE" and not words.is_empty():
						tag = words[0]
						need = maxi(words[1].to_int() if words.size() > 1 else 1, 1)
					elif str(one["cond"]) == "GRAVE_MORE" and words.size() >= 2:
						tag = words[0]
						other = words[1]
				if tag.is_empty():
					continue
			var n: int = grave_count(s, slot, tag)
			var other_n: int = grave_count(s, slot, other) if not other.is_empty() else 0
			@warning_ignore("integer_division")
			var times: int = n / need
			if not per:
				times = int(n > other_n) if not other.is_empty() else int(n >= need)
			var verb: String = str(act.get("verb", ""))
			var number: String = args[1 if verb == "BUFF" else 0] if args.size() > (1 if verb == "BUFF" else 0) else ""
			out.append({"card": card, "hero": hero.id if hero != null else "",
				"tag": tag.trim_prefix("{").trim_suffix("}"), "n": n, "need": need, "times": times,
				"other": other.trim_prefix("{").trim_suffix("}"), "other_n": other_n,
				"verb": verb, "stat": args[0] if verb == "BUFF" else "",
				"amount": number.to_int() * times if number.is_valid_int() else 0})
	return out


## OPP_PLAYED <TURN|BATTLE> {Tag} [{Tag}…]: an opponent played a card with one of the tags this turn, or in the
## battle the context is about.
func _opp_played(s: GameState, ctx: Dictionary, args: PackedStringArray) -> bool:
	var team: int = s.team_of(JsonUtil.as_int(ctx.get("player", 0)))
	var in_battle: bool = not args.is_empty() and args[0] == "BATTLE"
	var index: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
	if in_battle and _battle_ids(s, ctx).is_empty():
		return false
	for x: Dictionary in s.turn_plays:
		if s.team_of(JsonUtil.as_int(x.get("player", 0))) == team:
			continue
		if in_battle and JsonUtil.as_int(x.get("battle", -1), -1) != index:
			continue
		var c: CardDef = engine.catalog.get_card(str(x.get("card", "")))
		for tag: String in args:
			if c != null and tag.begins_with("{") and c.has_trait(tag.trim_prefix("{").trim_suffix("}")):
				return true
	return false


## A bonus line that says "instead" right after a bare phase line replaces the card's stat box for the hero it
## holds for ("Battle Phase: / Yellow Bonus: Your Hero gets +1000 Power for each Opponent's Hero … instead").
func box_replaced(s: GameState, slot: int, target: HeroState, card: CardDef) -> bool:
	var ctx: Dictionary = {"player": slot, "hero": target.id if target != null else "", "card": card.id, "stage": ""}
	for i: int in range(1, card.effects.size()):
		var e: FxEffect = card.effects[i]
		if e.instead and card.effects[i - 1].actions.is_empty() and card.effects[i - 1].when == e.when and _holds(s, ctx, e):
			return true
	return false


# =====================================================================================
# Passive modifiers
# =====================================================================================

## Stat bonus `key` that passive effects in play give hero `h`.
func passive_stat(s: GameState, h: HeroState, key: String) -> int:
	var total: int = 0
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		var ctx: Dictionary = _ctx_of(src)
		for e: FxEffect in card.effects_when("PASSIVE"):
			if not cond_ok(s, ctx, e):
				continue
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "BUFF":
					continue
				var args: PackedStringArray = a["args"]
				if args[0].to_lower() != key:
					continue
				if not _passive_applies(s, src, str(a["target"]), h):
					continue
				# "A Hero on this Stage that Stays this turn gets …".
				if args.has("STAYS") and not engine.stays(s, h):
					continue
				# "Your {Dark Army} Heroes get …", "If X has a {Weapon} equipped, he gets …" (WITH, WEARS).
				if args.has("WITH") or args.has("WEARS") or args.has("ALONE"):
					_narrow(ctx, args, "BUFF")
					if not _narrowed(s, ctx, h):
						continue
				total += args[1].to_int() * _per(s, src, h, args)
	return total


## A status a passive in play gives `h` ("STATUS SELF IMMUNE_KB", "STATUS SELF IGNORE_TERRAIN"): it holds while the
## card is in play, whatever duration the line names.
func passive_status(s: GameState, h: HeroState, name: String) -> bool:
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		var ctx: Dictionary = _ctx_of(src)
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "STATUS":
					continue
				var args: PackedStringArray = a["args"]
				if args[0] == name and _passive_applies(s, src, str(a["target"]), h) and cond_ok(s, ctx, e):
					return true
	return false


## Damage-taken change for `h`: passive DAMAGE_MOD plus this turn's.
## `by_team`: the team whose doing the DMG is, for the ones that ask (BY_OPP), -1 when nobody's.
func damage_mod(s: GameState, h: HeroState, by_team: int = -1) -> int:
	var by_opp: bool = by_team >= 0 and by_team != s.team_of(h.owner)
	var total: int = 0
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		var ctx: Dictionary = _ctx_of(src)
		for e: FxEffect in card.effects_when("PASSIVE"):
			if not cond_ok(s, ctx, e):
				continue
			for a: Dictionary in e.actions:
				if str(a["verb"]) == "DAMAGE_MOD" and _passive_applies(s, src, str(a["target"]), h):
					var args: PackedStringArray = a["args"]
					if by_opp or not args.has("BY_OPP"):
						total += args[0].to_int()
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "dmg_taken" and str(m.get("hero", "")) == h.id:
			# One for a single battle ("If you lose this Battle, your Hero takes 3 less DMG").
			if not m.has("battle") or (s.phase == GameState.PHASE_BATTLE and JsonUtil.as_int(m["battle"]) == s.battle_index):
				total += JsonUtil.as_int(m.get("amount", 0))
	return total


## DMG_CAP: the most DMG `h` may have this turn, -1 without one.
func dmg_cap(s: GameState, h: HeroState) -> int:
	var least: int = -1
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "dmg_cap" and str(m.get("hero", "")) == h.id and (least < 0 or JsonUtil.as_int(m["max"]) < least):
			least = JsonUtil.as_int(m["max"])
	return least


## WALK: how far a card in play lets `h` walk in place of its throw (the most any of them says), 0 when none does.
func walk_reach(s: GameState, h: HeroState) -> int:
	var most: int = 0
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		var ctx: Dictionary = _ctx_of(src)
		for e: FxEffect in card.effects_when("ROLL"):
			if not e.has_verb("WALK") or not cond_ok(s, ctx, e):
				continue
			for a: Dictionary in e.actions:
				var args: PackedStringArray = a["args"]
				if str(a["verb"]) == "WALK" and _passive_applies(s, src, str(a["target"]), h):
					most = maxi(most, args[0].to_int())
	return most


## Cost change for player `p` playing `card` now, for `hero` (null: no hero named; then "cards played for X" does
## not count).
func cost_mod(s: GameState, p: PlayerState, card: CardDef, hero: HeroState = null) -> int:
	var total: int = 0
	for u: Dictionary in cost_uses(s, p, card, hero):
		# A free card beats any discount.
		total += -100 if JsonUtil.as_bool(u.get("free", false)) else JsonUtil.as_int(u.get("amount", 0))
	return total


## Everything that changes what `card` costs `p` now, for `hero`: [{"amount", and what is used up when the card is
## played: "once" (the key of a once-per-turn passive), "mod" (a turn's one-card change), "lasting" (one that
## outlived its turn)}]. A price that is set ("costs 1 Energy") comes with "set" in place of "amount".
func cost_uses(s: GameState, p: PlayerState, card: CardDef, hero: HeroState = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for src: Dictionary in sources(s):
		var src_card: CardDef = src["card"]
		var ctx: Dictionary = _ctx_of(src)
		for index: int in src_card.effects.size():
			var e: FxEffect = src_card.effects[index]
			if e.when != "PASSIVE" or not (e.has_verb("COST") or e.has_verb("SET_COST")):
				continue
			# "Once Per Turn" on a cost line: one card a turn gets it (the first it fits while its condition holds).
			var owner: HeroState = src["hero"]
			var key: String = "cost|%s|%s|%d" % [owner.id if owner != null else str(src["player"]), src_card.id, index]
			if e.once and s.abilities_used.has(key):
				continue
			if not cond_ok(s, ctx, e):
				continue
			for a: Dictionary in e.actions:
				if str(a["verb"]) != "COST" and str(a["verb"]) != "SET_COST":
					continue
				var args: PackedStringArray = a["args"]
				var on: StageState = src["stage"]
				var use: Dictionary = {"set" if str(a["verb"]) == "SET_COST" else "amount": args[0].to_int()}
				if e.once:
					use["once"] = key
				if args.has("FIRST"):
					use["first"] = key
				if on != null:
					# A stage: cards played for a hero that stands on it ("Evolutions played for Heroes on this Stage cost …").
					if hero != null and hero.is_on_map() and on.covers(hero.hex) and _cost_fits(s, p.slot, args, card, hero, null, key):
						out.append(use)
					continue
				var mine: bool = JsonUtil.as_int(src["player"]) == p.slot
				if (str(a["target"]) == "ME") != mine:
					continue
				if _cost_fits(s, p.slot, args, card, hero, owner, key):
					out.append(use)
	for m: Dictionary in s.turn_mods:
		if JsonUtil.as_int(m.get("player", -1)) != p.slot or not ["cost", "set_cost"].has(str(m.get("kind", ""))):
			continue
		# For the one card just drawn (DRAW_PLAY).
		if m.has("only") and str(m["only"]) != card.id:
			continue
		if not _still_for(s, m, hero):
			continue
		var m_args: PackedStringArray = JsonUtil.as_strings(m.get("args", []))
		if not _cost_fits(s, p.slot, m_args, card, hero, null):
			continue
		var use: Dictionary = {"set": JsonUtil.as_int(m.get("set", 1))} if str(m.get("kind", "")) == "set_cost" else {"amount": JsonUtil.as_int(m.get("amount", 0))}
		if JsonUtil.as_bool(m.get("free", false)):
			use = {"amount": 0, "free": true, "mod": m}
		if m_args.has("NEXT") or use.has("set"):
			use["mod"] = m
		out.append(use)
	# What outlived its turn and waits to be used (a battle's prize): the first card it fits takes it.
	for m: Dictionary in s.lasting:
		if str(m.get("kind", "")) != "cost" or JsonUtil.as_int(m.get("player", -1)) != p.slot:
			continue
		if _cost_fits(s, p.slot, JsonUtil.as_strings(m.get("args", [])), card, hero, null):
			out.append({"amount": JsonUtil.as_int(m.get("amount", 0)), "lasting": m})
	return out


## The marks of what waits for the next card in this battle for another hero than `me`; `hero` ties it to the card that
## set it, so undoing that card takes it back (RulesEngine.WAITING_MODS).
func _for_another(s: GameState, me: HeroState) -> Dictionary:
	var id: String = me.id if me != null else ""
	return {"not_hero": id, "hero": id, "battle": s.battle_index}


## The cards in the player's graveyard called one of these names, each once.
func _named_in_grave(s: GameState, slot: int, names: PackedStringArray) -> Array:
	var out: Array = []
	for cid: String in s.player(slot).graveyard:
		if not out.has(cid) and Array(names).any(func(n: String) -> bool: return _named(engine.catalog.get_card(cid), n)):
			out.append(cid)
	return out


## Is what waits for a later card (NEXT_CARD, COST … NEXT, TAX) for a card played for `hero` now? OTHER: in the same
## battle, for another hero than the one that set it; TAX: for that hero alone.
func _still_for(s: GameState, m: Dictionary, hero: HeroState) -> bool:
	if m.has("not_hero") and (hero == null or hero.id == str(m["not_hero"]) or s.phase != GameState.PHASE_BATTLE or JsonUtil.as_int(m.get("battle", -1), -1) != s.battle_index):
		return false
	return not m.has("for_hero") or (hero != null and hero.id == str(m["for_hero"]))


## The card was played and paid for: what its price used up is gone (`uses` as cost_uses gave them before).
func spend_cost_uses(s: GameState, uses: Array[Dictionary]) -> void:
	for u: Dictionary in uses:
		if u.has("once") and not s.abilities_used.has(str(u["once"])):
			s.abilities_used.append(str(u["once"]))
		if u.has("mod"):
			s.turn_mods.erase(u["mod"])
		if u.has("lasting"):
			s.lasting.erase(u["lasting"])


## The price a "costs N Energy" effect sets for this card now (SET_COST), -1 when none does.
func set_cost(s: GameState, p: PlayerState, card: CardDef, hero: HeroState = null) -> int:
	var least: int = -1
	for u: Dictionary in cost_uses(s, p, card, hero):
		if u.has("set") and (least < 0 or JsonUtil.as_int(u["set"]) < least):
			least = JsonUtil.as_int(u["set"])
	return least


## Is a cost change with these words for this card, played now by `slot` for `hero`? On top of what the card
## itself says (_cost_filter_ok): FOR {Name} (cards played for a hero called that or carrying the tag), IN <PHASE>
## (only while the game is in that phase), FIRST (no earlier card this turn fitted the same words and saved Energy
## by them; `key` names the line asking, for the cards it took nothing off), PART {Tag} (a combo with a card that has
## the tag among those it is made of). `owner`: the hero whose card the line
## is on, for FOR_SELF.
func _cost_fits(s: GameState, slot: int, args: PackedStringArray, card: CardDef, hero: HeroState, owner: HeroState, key: String = "") -> bool:
	if not _cost_filter_ok(args, card, owner != null and owner == hero):
		return false
	var for_tag: String = _word_after(args, "FOR")
	if not for_tag.is_empty() and (hero == null or not engine.hero_is(s, hero, for_tag)):
		return false
	var in_phase: String = _word_after(args, "IN")
	if not in_phase.is_empty() and s.phase.to_upper() != in_phase:
		return false
	var part: String = _word_after(args, "PART")
	if not part.is_empty() and not Array(card.ingredients).any(func(id: String) -> bool:
			var made_of: CardDef = engine.catalog.get_card(id)
			return made_of != null and made_of.has_trait(part.trim_prefix("{").trim_suffix("}"))):
		return false
	if args.has("FIRST"):
		for x: Dictionary in s.turn_plays:
			if JsonUtil.as_int(x.get("player", -1)) != slot:
				continue
			if not key.is_empty() and JsonUtil.as_strings(x.get("waived", [])).has(key):
				continue
			var earlier: CardDef = engine.catalog.get_card(str(x.get("card", "")))
			var for_hero: HeroState = s.hero(str(x.get("hero", "")))
			if earlier == null or not _cost_filter_ok(args, earlier, owner != null and owner == for_hero):
				continue
			if not for_tag.is_empty() and (for_hero == null or not engine.hero_is(s, for_hero, for_tag)):
				continue
			if not in_phase.is_empty() and str(x.get("phase", "")).to_upper() != in_phase:
				continue
			return false
	return true


## The word after `word`, "" without it. The first word is an amount and is not looked at.
static func _word_after(args: PackedStringArray, word: String) -> String:
	var at: int = args.find(word, 1)
	return args[at + 1] if at >= 1 and at + 1 < args.size() else ""


## The words after a COST amount say which cards it is for: {Tag}s (one of them is enough), a card type
## (EQUIPMENT, COMBO, …), COSTS <n> (cards whose printed cost is n), FOR_SELF (cards played for the hero whose
## card this is: `for_source`), a phase (cards with an effect of that phase).
static func _cost_filter_ok(args: PackedStringArray, card: CardDef, for_source: bool = false) -> bool:
	var tags: int = 0
	var tag_hit: bool = false
	var i: int = 0
	while i + 1 < args.size():
		i += 1
		var f: String = args[i]
		if f == "TURN":
			continue
		# FOR {Name} and IN <PHASE> are about the hero and the moment, not the card (_cost_fits); NOT {Tag}: a card
		# without the tag ("cards that are not {Mage} cards").
		if f == "FOR" or f == "IN" or f == "PART":
			i += 1
			continue
		if f == "NOT":
			i += 1
			if i < args.size() and card.has_trait(args[i].trim_prefix("{").trim_suffix("}")):
				return false
			continue
		if f.begins_with("{"):
			tags += 1
			if card.has_trait(f.trim_prefix("{").trim_suffix("}")):
				tag_hit = true
		elif f == "FOR_SELF":
			if not for_source:
				return false
		elif f == "COSTS":
			i += 1
			if i >= args.size() or card.cost != args[i].to_int():
				return false
		elif f == "COSTS_UPTO":
			i += 1
			if i >= args.size() or card.cost > args[i].to_int():
				return false
		elif f == "OF":
			i += 1
			if i >= args.size() or FirstTag.norm(card.hero) != FirstTag.norm(args[i].trim_prefix("{").trim_suffix("}")):
				return false
		elif FxEffect.TYPE_WORDS.has(f):
			if card.type.to_upper() != f:
				return false
		elif FxEffect.WHENS.has(f):
			var ok: bool = false
			for e: FxEffect in card.effects:
				if e.when == f:
					ok = true
			if not ok:
				return false
	return tags == 0 or tag_hit


## Does a passive action with this target reach hero `h`?
func _passive_applies(s: GameState, src: Dictionary, target: String, h: HeroState) -> bool:
	var owner: HeroState = src["hero"]
	var st: StageState = src["stage"]
	var slot: int = JsonUtil.as_int(src["player"])
	match target:
		"SELF", "EQUIPPED":
			return owner == h
		"ALL_FRIENDLY":
			return slot >= 0 and s.team_of(h.owner) == s.team_of(slot)
		"ALL_ENEMY":
			return slot >= 0 and s.team_of(h.owner) != s.team_of(slot)
		"ALL_FRIENDLY_IN_RANGE":
			return owner != null and owner != h and s.same_team(owner, h) and _in_range_flat(s, owner, h)
		"ALL_OTHER_IN_RANGE":
			return owner != null and owner != h and _in_range_flat(s, owner, h)
		"ALL_ENEMY_IN_RANGE":
			return owner != null and not s.same_team(owner, h) and _in_range_flat(s, owner, h)
		"ALL_FRIENDLY_IN_BATTLE":
			# A passive on it holds while the hero fights the battle being fought.
			if slot < 0 or s.battle_index < 0 or s.battle_index >= s.battles.size():
				return false
			return s.team_of(h.owner) == s.team_of(slot) and JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])).has(h.id)
		"EACH_HERO", "ALL_HEROES":
			if st != null:
				return h.is_on_map() and st.covers(h.hex)
			return true
		"MOST_ENERGY":
			var pool: Array[HeroState] = []
			for o: HeroState in s.heroes:
				if o.is_on_map() and (st == null or st.covers(o.hex)):
					pool.append(o)
			return pool.has(h) and _richest_owner(s, pool) == h.owner
	return false


## Range from flat stats (card + equipment), so passives never ask about passives.
func _in_range_flat(s: GameState, a: HeroState, b: HeroState) -> bool:
	if not a.is_on_map() or not b.is_on_map():
		return false
	var gap: int = Hex.distance(a.hex, b.hex) - (1 if a.big else 0) - (1 if b.big else 0)
	return gap <= engine.stat_flat(s, a, "rng")


## Multiplier from "PER <COUNTER> [arg]" at the end of a BUFF; 1 without PER.
func _per(s: GameState, src: Dictionary, h: HeroState, args: PackedStringArray) -> int:
	var i: int = args.find("PER")
	if i < 0:
		return 1
	var counter: String = args[i + 1] if i + 1 < args.size() else ""
	var arg: String = args[i + 2] if i + 2 < args.size() else ""
	match counter:
		"TRAIT_EQUIPPED":
			var n: int = 0
			for eid: String in h.equipment:
				var c: CardDef = engine.catalog.get_card(eid)
				if c != null and c.has_trait(arg.trim_prefix("{").trim_suffix("}")):
					n += 1
			return n
		"CORES":
			return h.cores.size()
		"MISSING_HP":
			var step: int = maxi(arg.to_int(), 1)
			@warning_ignore("integer_division")
			var n: int = (engine.stat_flat(s, h, "hp") - h.hp) / step
			return maxi(n, 0)
		"ENERGY":
			return s.player(h.owner).energy
		"LOW_HP_FRIENDLY", "LOW_HP_OTHER_FRIENDLY":
			# OTHER leaves out the hero whose effect it is ("every other friendly Hero", Marko 2026-11-05).
			var limit: int = arg.to_int()
			var source: HeroState = src.get("hero")
			var n: int = 0
			for o: HeroState in s.heroes_of(h.owner):
				if counter == "LOW_HP_OTHER_FRIENDLY" and o == source:
					continue
				if not o.is_ko() and o.hp <= limit:
					n += 1
			return n
		"COUNT":
			# How many things the effect's earlier action did (e.g. cores deactivated).
			return JsonUtil.as_int(src.get("count", 0))
		"DEALT", "LOST":
			# "for each 5 DMG he dealt / 5 HP he lost during this match".
			@warning_ignore("integer_division")
			return (h.dealt if counter == "DEALT" else h.lost) / maxi(arg.to_int(), 1)
		"TAKEN_TURN":
			@warning_ignore("integer_division")
			return h.taken_turn / maxi(arg.to_int(), 1)
		"ALLY_IN_BATTLE":
			return _allies_in(s, h, _battle_ids(s, {"hero": h.id}))
		"OPP_IN_BATTLE":
			return battle_enemies(s, {"player": h.owner, "hero": h.id}).size()
		"HP":
			# "for each HP they have"; with a number, for each n HP ("for each 2 HP they have", DQ2).
			@warning_ignore("integer_division")
			return h.hp / maxi(arg.to_int(), 1)
		"OPP_HP":
			# "for each 2 HP the Opponent's Hero in this Battle with the most HP has": its HP now.
			var most: int = 0
			for o: HeroState in battle_enemies(s, {"player": h.owner, "hero": h.id}):
				most = maxi(most, o.hp)
			@warning_ignore("integer_division")
			return most / maxi(arg.to_int(), 1)
		"OPP_DMG":
			# "the DMG of all Opponent's Heroes in this Battle".
			var all_dmg: int = 0
			for o: HeroState in battle_enemies(s, {"player": h.owner, "hero": h.id}):
				all_dmg += engine.stat(s, o, "dmg")
			return all_dmg
		"OPP_CORES":
			# "each Core on an Opponent's Hero in this Battle": one hero, the one with the most.
			var most_cores: int = 0
			for o: HeroState in battle_enemies(s, {"player": h.owner, "hero": h.id}):
				most_cores = maxi(most_cores, o.cores.size())
			return most_cores
		"ALL_GRAVES":
			# PER ALL_GRAVES <TYPE> [n]: one for each n cards of that type in the graveyards of all players.
			var of_type: int = 0
			for p: PlayerState in s.players:
				for cid: String in p.graveyard:
					var gc: CardDef = engine.catalog.get_card(cid)
					if gc != null and gc.type.to_upper() == arg:
						of_type += 1
			@warning_ignore("integer_division")
			return of_type / maxi(args[i + 3].to_int() if i + 3 < args.size() else 1, 1)
		"GRAVE":
			# PER GRAVE {Tag} [n]: one for each n cards with the tag in the hero's player's graveyard.
			var each: int = maxi(args[i + 3].to_int() if i + 3 < args.size() else 1, 1)
			@warning_ignore("integer_division")
			return grave_count(s, h.owner, arg) / each
	return 1


# =====================================================================================
# Running an effect
# =====================================================================================

## Why the effect cannot start now ("" when it can): an action with no target, hex, core or card
## (Zoro: no core to deactivate, or no Sword Equipment to play). Actions after PICK_CORE work on
## the picked core, so they are not checked ahead.
func first_error(s: GameState, ctx: Dictionary, e: FxEffect) -> String:
	for a: Dictionary in e.actions:
		var err: String = str(_needed_choice(s, ctx, e, a, null).get("error", ""))
		if not err.is_empty():
			break_reach(ctx)
			return err
		# "+2 Range …; an Opponent's Hero in Range …": what comes after is asked with the range it will have then.
		if str(a["verb"]) == "BUFF" and str(a["target"]) == "SELF" and JsonUtil.as_strings(a["args"])[0] == "RNG":
			ctx["longer"] = JsonUtil.as_int(ctx.get("longer", 0)) + JsonUtil.as_strings(a["args"])[1].to_int()
		if str(a["verb"]) == "PICK_CORE":
			break
	break_reach(ctx)
	return ""


static func break_reach(ctx: Dictionary) -> void:
	ctx.erase("longer")


## Runs the effect's actions from `start`. `chosen` maps action index -> the player's answer.
## Returns "" when done or waiting on a choice, or an error (nothing changed) for a bad target.
func run(s: GameState, ctx: Dictionary, e: FxEffect, start: int = 0, chosen: Dictionary = {}) -> String:
	for i: int in range(start, e.actions.size()):
		var a: Dictionary = e.actions[i]
		var answer: Variant = chosen.get(str(i), null)
		var may: bool = JsonUtil.as_strings(a["args"]).has("MAY")
		var need: Dictionary = _may_pick(s, ctx, e, a, answer) if may and ["ENEMY", "FRIENDLY", "OTHER"].has(str(a["target"])) \
			else _needed_choice(s, ctx, e, a, answer)
		if not need.is_empty():
			if need.has("error"):
				return str(need["error"])
			need["type"] = DECISION_CHOOSE
			if str(a["verb"]) == "CHOOSE":
				need["effects"] = _branch_effects(s, ctx, e, a)
			need["resume"] = {"ctx": ctx, "fx": e.line, "action": i, "chosen": chosen.duplicate()}
			s.pending.append(need)
			return ""
		if may and (ctx.has("told") or ["ENEMY", "FRIENDLY", "OTHER"].has(str(a["target"]))):
			if _declined(s, ctx, a, answer):
				return ""
			if ctx.has("told"):
				s.event("triggered", JsonUtil.as_dict(ctx["told"]))
				ctx.erase("told")
		if ["FRIENDLY", "SELF_OR_FRIENDLY"].has(str(a["target"])):
			var by: HeroState = s.hero(str(ctx.get("hero", "")))
			for h: HeroState in _targets(s, ctx, e, str(a["target"]), answer, str(a["verb"])):
				note_aimed(s, by, h, str(ctx.get("card", "")))
		var err: String = _do(s, ctx, e, a, answer)
		if not err.is_empty():
			return err
		if _handed_on:
			_handed_on = false
			return ""
		if s.is_over():
			return ""
	return ""


const SHOWN_VERBS: PackedStringArray = ["CHARGE", "DISCHARGE", "DRAW", "DISCARD", "HEAL", "DAMAGE"]


## What each branch of a CHOOSE would do, for the window that asks (Marko 2026-12-26, pick C2), one entry a branch:
## {"rows": [...], "error": why it cannot be done}. A row is what changes for one side, tried on a copy of the state:
## {"player" or "hero", "what": ENERGY | CARDS | HP, "from", "to"}, or {"heroes", "what", "by"} when the hero is picked
## after it. No rows: the branch does something numbers do not say, the option's sentence stands for it.
func _branch_effects(s: GameState, ctx: Dictionary, e: FxEffect, a: Dictionary) -> Array:
	var out: Array = []
	for branch: Variant in JsonUtil.as_array(a.get("branches", [])):
		var sub: FxEffect = _branch(e, branch)
		var one: Dictionary = {"rows": []}
		out.append(one)
		for b: Dictionary in sub.actions:
			var err: String = str(_needed_choice(s, ctx.duplicate(true), sub, b, null).get("error", ""))
			if not err.is_empty():
				one["error"] = err
				break
			if str(b["verb"]) == "PICK_CORE":
				break
		if one.has("error") or sub.actions.any(func(b: Dictionary) -> bool: return not SHOWN_VERBS.has(str(b["verb"]))):
			continue
		var rows: Array = _tried_rows(GameState.from_dict(s.to_dict()), ctx.duplicate(true), sub)
		# The side that chooses stands first.
		var asked: int = JsonUtil.as_int(ctx.get("player", 0))
		if str(a["target"]) != "ME":
			asked = engine.other_slot(s, asked)
		var own: Array = rows.filter(func(r: Dictionary) -> bool: return _row_slot(s, r) == asked)
		var rest: Array = rows.filter(func(r: Dictionary) -> bool: return _row_slot(s, r) != asked)
		one["rows"] = own + rest
	return out


func _row_slot(s: GameState, r: Dictionary) -> int:
	if r.has("player"):
		return r["player"]
	return s.hero(str(r["hero"] if r.has("hero") else r["heroes"][0])).owner


func _tried_rows(s: GameState, ctx: Dictionary, sub: FxEffect) -> Array:
	var rows: Array = []
	var player: int = JsonUtil.as_int(ctx.get("player", 0))
	for b: Dictionary in sub.actions:
		var verb: String = str(b["verb"])
		var target: String = str(b["target"])
		var args: PackedStringArray = b["args"]
		var need: Dictionary = _needed_choice(s, ctx, sub, b, null)
		if verb == "HEAL" or verb == "DAMAGE":
			if not need.is_empty():
				if str(need.get("kind", "")) != "hero" or not args[0].is_valid_int():
					return []
				rows.append({"heroes": need["options"], "what": "HP", "by": args[0].to_int() * (1 if verb == "HEAL" else -1)})
				continue
			var had: Dictionary[String, int] = {}
			for h: HeroState in _targets(s, ctx, sub, target, null, verb):
				had[h.id] = h.hp
			if not _do(s, ctx, sub, b, null).is_empty():
				return []
			for id: String in had:
				rows.append({"hero": id, "what": "HP", "from": had[id], "to": maxi(s.hero(id).hp, 0)})
			continue
		var p: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
		var energy: bool = verb == "CHARGE" or verb == "DISCHARGE"
		var from: int = p.energy if energy else p.hand.size()
		var to: int = maxi(from - 1, 0)
		if verb != "DISCARD":
			if not _do(s, ctx, sub, b, null).is_empty():
				return []
			to = p.energy if energy else p.hand.size()
		rows.append({"player": p.slot, "what": "ENERGY" if energy else "CARDS", "from": from, "to": to})
	return rows


## An action that needs several answers runs as an effect of its own: `steps` first (one answer each), then
## whatever the effect still had after the action. The effect it came from stops (the steps may wait for a player).
func _hand_on(s: GameState, ctx: Dictionary, e: FxEffect, a: Dictionary, steps: Array[Dictionary]) -> String:
	var sub := FxEffect.new()
	sub.when = e.when
	sub.range = e.range
	sub.actions = steps
	var at: int = e.actions.find(a)
	if at >= 0:
		sub.actions.append_array(e.actions.slice(at + 1))
	sub.line = sub.to_fx()
	var err: String = run(s, ctx, sub)
	_handed_on = true
	return err


## The different cards of a graveyard, newest first.
func _grave_cards(s: GameState, slot: int) -> Array:
	var out: Array = []
	var grave: PackedStringArray = s.player(slot).graveyard
	for i: int in range(grave.size() - 1, -1, -1):
		if not out.has(grave[i]):
			out.append(grave[i])
	return out


## Cards of the player's graveyard with the tag (every copy), newest first.
func _grave_with(s: GameState, slot: int, tag: String) -> Array:
	var out: Array = []
	var grave: PackedStringArray = s.player(slot).graveyard
	for i: int in range(grave.size() - 1, -1, -1):
		var c: CardDef = engine.catalog.get_card(grave[i])
		if c != null and c.has_trait(tag.trim_prefix("{").trim_suffix("}")):
			out.append(grave[i])
	return out


## What a waiting PAY_HP question asks in all, for the window that shows every hero at once: {"heroes": those not
## answered yet, the one asked now first, "hp": what each pays, "stat", "amount": what the ones that pay get}
## ("stat" is "" when it is not a plain bonus). {} when the decision is no such question.
static func pay_question(decision: Dictionary) -> Dictionary:
	if str(decision.get("type", "")) != DECISION_CHOOSE:
		return {}
	var r: Dictionary = JsonUtil.as_dict(decision.get("resume", {}))
	if not str(r.get("fx", "")).contains("PAY_HP_ASK"):
		return {}
	var e: FxEffect = FxEffect.parse_line(str(r.get("fx", "")))
	var at: int = JsonUtil.as_int(r.get("action", 0))
	if e == null or at >= e.actions.size() or str(e.actions[at]["verb"]) != "PAY_HP_ASK":
		return {}
	var heroes := PackedStringArray()
	var out: Dictionary = {"hp": 0, "stat": "", "amount": 0}
	for i: int in range(at, e.actions.size()):
		var args: PackedStringArray = e.actions[i]["args"]
		match str(e.actions[i]["verb"]):
			"PAY_HP_ASK":
				heroes.append(args[0])
				out["hp"] = args[1].to_int()
			"BUFF":
				if str(e.actions[i]["target"]) == "PAID" and str(out["stat"]).is_empty() and args.size() >= 2 and args[1].is_valid_int():
					out["stat"] = args[0].to_lower()
					out["amount"] = args[1].to_int()
	out["heroes"] = heroes
	return out


## What each card or Energy picked in this question gives, for the window that asks it: {"stat", "amount", "target"} of
## the BUFF … PER COUNT that follows it, {} when nothing there can be shown as numbers.
static func gain_per_count(decision: Dictionary) -> Dictionary:
	var r: Dictionary = JsonUtil.as_dict(decision.get("resume", {}))
	var e: FxEffect = FxEffect.parse_line(str(r.get("fx", "")))
	if e == null:
		return {}
	for i: int in range(JsonUtil.as_int(r.get("action", 0)) + 1, e.actions.size()):
		var args: PackedStringArray = e.actions[i]["args"]
		var per: int = args.find("PER")
		if str(e.actions[i]["verb"]) == "BUFF" and per >= 0 and per + 1 < args.size() and args[per + 1] == "COUNT" and args[1].is_valid_int():
			return {"stat": args[0].to_lower(), "amount": args[1].to_int(), "target": str(e.actions[i]["target"])}
	return {}


## Continues an effect after a `choose` answer.
func resume(s: GameState, decision: Dictionary, value: Variant) -> String:
	var r: Dictionary = JsonUtil.as_dict(decision.get("resume", {}))
	var e: FxEffect = FxEffect.parse_line(str(r.get("fx", "")))
	if e == null:
		return "cannot resume effect"
	var options: Array = JsonUtil.as_array(decision.get("options", []))
	var picked: Variant = null
	if str(decision.get("kind", "")) == "cards":
		# Several cards at once: a list, each card as often as it is offered.
		if not (value is Array or value is PackedStringArray):
			return "pick a list of cards"
		var several: PackedStringArray = JsonUtil.as_strings(value)
		var left: Array = options.duplicate()
		for cid: String in several:
			if not left.has(cid):
				return "%s is not one of the cards offered" % cid
			left.erase(cid)
		var least: int = JsonUtil.as_int(decision.get("min", 0))
		var most: int = JsonUtil.as_int(decision.get("max", options.size()))
		if several.size() < least or several.size() > most:
			return "pick %s" % (str(least) + " cards" if least == most else "%d to %d cards" % [least, most])
		picked = Array(several)
	elif str(decision.get("kind", "")) == "hexes":
		# Several hexes at once, each once; `connected`: in one piece.
		var spots: Array = []
		for v: Variant in JsonUtil.as_array(value):
			var at: Array = options.filter(func(o: Variant) -> bool: return _same_option(o, v))
			if at.is_empty():
				return "that is not one of the spaces offered"
			if spots.has(at[0]):
				return "each space once"
			spots.append(at[0])
		if spots.size() < JsonUtil.as_int(decision.get("min", 0)) or spots.size() > JsonUtil.as_int(decision.get("max", options.size())):
			return "pick %d to %d spaces" % [decision.get("min", 0), decision.get("max", options.size())]
		if JsonUtil.as_bool(decision.get("connected", false)) and not Hex.connected(spots.map(func(v: Variant) -> Vector2i: return JsonUtil.as_hex(v))):
			return "they have to be connected"
		picked = spots
	elif str(decision.get("kind", "")) == "option":
		# Branches are answered by index.
		var i: int = JsonUtil.as_int(value, -1)
		if i >= 0 and i < options.size():
			picked = i
	else:
		for o: Variant in options:
			if _same_option(o, value):
				picked = o
	if picked == null:
		return "pick one of the offered options"
	var chosen: Dictionary = JsonUtil.as_dict(r.get("chosen", {})).duplicate()
	var index: int = JsonUtil.as_int(r.get("action", 0))
	chosen[str(index)] = picked
	return run(s, JsonUtil.as_dict(r.get("ctx", {})), e, index, chosen)


## Loose equality: JSON numbers arrive as floats, hexes as [q, r].
static func _same_option(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		var x: Array = a
		var y: Array = b
		if x.size() != y.size():
			return false
		for i: int in x.size():
			if not _same_option(x[i], y[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(JsonUtil.as_float(a), JsonUtil.as_float(b))
	return str(a) == str(b)


## Cards of the player's hand a cost may be paid with ("discard 3 Battle Phase cards"): `f` is the action's words. As a
## play is checked the card itself is still in the hand (`in_hand`) and is not one of them.
func _cost_cards(s: GameState, ctx: Dictionary, f: PackedStringArray) -> Array:
	var out: Array = Array(s.player(JsonUtil.as_int(ctx.get("player", 0))).hand)
	if JsonUtil.as_bool(ctx.get("in_hand", false)):
		out.erase(str(ctx.get("card", "")))
	var of_phase: String = _word_after(f, "PHASE")
	return out.filter(func(cid: String) -> bool:
		var c: CardDef = engine.catalog.get_card(cid)
		return of_phase.is_empty() or (c != null and _cost_filter_ok(PackedStringArray(["", of_phase]), c)))


## Cards of the player's hand a DISCARD_ANY may take.
func _any_cards(s: GameState, player: int, args: PackedStringArray) -> Array:
	var hand: Array = Array(s.player(player).hand)
	return _with_tag(hand, args[0]) if not args.is_empty() and args[0].begins_with("{") else hand


## The most a PAY_UPTO can take now: nothing for a hero that is in no battle, whose Battle Phase line would do nothing.
func _most_paid(s: GameState, me: HeroState, player: int, e: FxEffect, args: PackedStringArray) -> int:
	if e.when == "BATTLE" and me != null and not engine.in_a_battle(s, me):
		return 0
	return mini(args[0].to_int(), s.player(player).energy)


## The choice action `a` still needs: {} when none, {"error": ...} when it cannot be done,
## else a decision {"player", "kind", "options", "prompt"}.
func _needed_choice(s: GameState, ctx: Dictionary, e: FxEffect, a: Dictionary, answer: Variant) -> Dictionary:
	if answer != null:
		return {}
	var verb: String = str(a["verb"])
	var target: String = str(a["target"])
	var args: PackedStringArray = a["args"]
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var player: int = JsonUtil.as_int(ctx.get("player", 0))
	if args.has("BONUS") and not _play_bonus(s, ctx):
		return {}
	if not _count_ok(ctx, args):
		return {}
	_narrow(ctx, args, verb)
	# A group narrowed to nobody ("Your {Dark Army} Heroes in this Battle …" with none there): not played, as the
	# effect's first step.
	if (args.has("WITH") or verb == "PAY_HP") and e.actions.find(a) == 0 and FxEffect.HERO_TARGETS.has(target) \
			and not ["SELF", "EQUIPPED", "ENEMY", "FRIENDLY", "OTHER", "SELF_OR_FRIENDLY", "LAST"].has(target) and _targets(s, ctx, e, target, null, verb).is_empty():
		return {"error": "no hero it could work on"}
	# "Opponent's Heroes in Range" with nobody there: the card is not played (Marko 2026-11-07,
	# Conqueror's Haki), as with an effect on the opponent that needs an enemy in range. Only as the
	# effect's first step, so a later step of a card already let through is not refused.
	if target == "ALL_ENEMY_IN_RANGE" and e.actions.find(a) == 0 and _targets(s, ctx, e, target, null, verb).is_empty():
		return {"error": "no enemy hero in range"}
	# The same for "All other friendly Heroes in Range" (Marko 2026-12-21: a card that moves them was played with
	# nobody there, and did nothing for its Energy).
	if target == "ALL_FRIENDLY_IN_RANGE" and e.when != "PASSIVE" and e.actions.find(a) == 0 and _targets(s, ctx, e, target, null, verb).is_empty():
		return {"error": "no other friendly hero in range"}
	# PICK on a hero group (2026-11-05): one of the group, picked by the owner of its heroes (the card's player
	# when the group spans players). "the player with more Energy chooses one of their Heroes in this Battle".
	if args.has("PICK") and verb != "DUEL_TOP" and FxEffect.HERO_TARGETS.has(target) and not ["SELF", "EQUIPPED", "ENEMY", "FRIENDLY", "OTHER", "SELF_OR_FRIENDLY", "LAST"].has(target):
		var group: Array[HeroState] = _targets(s, ctx, e, target, null, verb)
		if group.size() <= 1:
			return {}
		var ids: Array = []
		var owners: Array[int] = []
		for h: HeroState in group:
			ids.append(h.id)
			if not owners.has(h.owner):
				owners.append(h.owner)
		var who: int = owners[0] if owners.size() == 1 else player
		# BY_OPP: the opponent of the card's player picks, not the card's player (DQ2).
		if args.has("BY_OPP"):
			who = engine.other_slot(s, player)
		# Says what it is for (Marko 2026-11-08: "Pick a hero" alone, with the battle camera on two
		# heroes, read as if something were missing): the bonus and the card that gives it.
		var card: CardDef = engine.catalog.get_card(str(ctx.get("card", "")))
		var prompt: String = "Pick a hero"
		if verb == "BUFF" and args.size() >= 2:
			prompt = "Who gets +%s %s?" % [args[1], args[0]]
		elif verb == "KO":
			prompt = "Which hero is KO'd?"
		if card != null:
			prompt += " · %s" % card.name
		return {"player": who, "kind": "hero", "options": ids, "prompt": prompt}
	match verb:
		# Team Bucciarati (2026-11-30).
		"JOIN":
			var hosts: Array = _hero_options(s, ctx, e, target, verb).filter(func(id: Variant) -> bool: return not _join_hexes(s, me, s.hero(str(id))).is_empty())
			if me == null or hosts.is_empty():
				return {"error": "no friendly hero to move next to"}
			if hosts.size() > 1:
				return {"player": player, "kind": "hero", "options": hosts, "prompt": "Move next to whom"}
		"JOIN_HEX":
			var beside: Array = _join_hexes(s, me, s.hero(args[0]))
			if beside.is_empty():
				return {"error": "no free space next to that hero"}
			if beside.size() > 1:
				return {"player": player, "kind": "hex", "options": beside, "prompt": "Where to"}
		"SOFT_WALL":
			var soft: Array = _soft_wall_options(s, ctx, e)
			if soft.is_empty():
				return {"error": "no wall in reach and no room for one"}
			return {"player": player, "kind": "hex", "options": soft, "prompt": "Which wall, or where a new one goes"}
		"KO_REACT":
			var falling: HeroState = s.hero(args[0])
			if falling == null or falling.is_ko():
				return {}
			var answers: Array = engine.ko_reactions(s, falling)
			if answers.is_empty():
				return {}
			# Each with the hero it is played for: the falling one, or one that saves it (SAVE FRIENDLY).
			ctx["react"] = answers.map(func(x: Array) -> Variant: return x[0])
			ctx["react_by"] = answers.map(func(x: Array) -> Variant: return x[1])
			var names: Array = ["Let %s fall" % engine.hero_name(falling)]
			for x: Array in answers:
				var saver: HeroState = s.hero(str(x[1]))
				names.append("Play %s%s" % [_card_title(str(x[0])), " (%s)" % engine.hero_name(saver) if saver != falling else ""])
			return {"player": falling.owner, "kind": "option", "hero": falling.id, "options": names,
				"prompt": "%s would be KO'd" % engine.hero_name(falling)}
		"DISCARD_PICK":
			var seen: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			if seen.hand.size() > 1:
				return {"player": player, "kind": "card", "options": Array(seen.hand), "prompt": "Which card do they discard"}
		"KB_DIR":
			var flying: HeroState = s.hero(args[0])
			if flying == null or not flying.is_on_map():
				return {}
			return {"player": player, "kind": "option", "hero": flying.id,
				"options": ["Away from the winner", "Right", "Down-right", "Down-left", "Left", "Up-left", "Up-right"],
				"prompt": "Which way is %s knocked back?" % engine.hero_name(flying)}
		"COPY_LAST":
			if _last_opp_card(s, ctx, PackedStringArray()).is_empty():
				return {"error": "no card of the opponent to copy"}
		"ZIPPERS":
			if me == null or not me.is_on_map():
				return {"error": "needs a hero on the map"}
			if _zipper_options(s, ctx, args[0].to_int()).size() < 2:
				return {"error": "no room for two Zippers"}
		"ZIPPER_HEX":
			var zips: Array = _zipper_options(s, ctx, args[0].to_int())
			if zips.is_empty():
				return {"error": "no room for a Zipper"}
			return {"player": player, "kind": "hex", "options": zips, "prompt": "Place the other Zipper" if ctx.has("zip_a") else "Place a Zipper"}
		"SHOT":
			var shooter: HeroState = _hero_after(s, ctx, args, "FROM")
			if shooter == null or not shooter.is_on_map():
				return {"error": "needs a hero on the map"}
			var in_line: Array = engine.shot_targets(s, shooter).map(func(h: HeroState) -> String: return h.id)
			if in_line.is_empty():
				return {"error": "no hero in a straight line"}
			return {"player": player, "kind": "hero", "options": in_line, "from": shooter.id, "prompt": "Aim the shot"}
		"MEAL":
			var cook: HeroState = _cook(s, ctx, args)
			# A random meal that has no cook on the map or no room is simply not made.
			if args[0] == "RANDOM":
				return {}
			if cook == null or not cook.is_on_map():
				return {"error": "needs a hero on the map"}
			if engine.meals_of(s, player).size() >= RulesEngine.MEAL_CAP:
				return {"error": "you already have %d Meals on the table" % RulesEngine.MEAL_CAP}
			if engine.meal_spots(s, cook).is_empty():
				return {"error": "no empty space in reach"}
		"MEAL_PICK":
			return {"player": player, "kind": "option", "options": ["Meat", "Spicy Curry", "Dessert"], "meals": CoreState.MEALS.duplicate(),
				"prompt": "Which Meal"}
		"MEAL_HEX":
			var plates: Array = engine.meal_spots(s, me).map(func(x: Vector2i) -> Variant: return Hex.to_json(x)) if me != null else []
			if plates.is_empty():
				return {}
			return {"player": player, "kind": "hex", "options": plates, "meal": ctx.get("meal", ""), "prompt": "Place the Meal"}
		"CLOUD", "LADYBUG":
			# LADYBUG CORE: a core of the table becomes the Ladybug Core ("Turn a Core in Range into a Ladybug Core.").
			if verb == "LADYBUG" and args.has("CORE"):
				var plain: Array = _core_options(s, ctx, e, false).filter(func(id: Variant) -> bool: return engine.turn_core_error(s.core(str(id))).is_empty())
				if plain.is_empty():
					return {"error": "no core in reach"}
				if plain.size() == 1:
					return {}
				return {"player": player, "kind": "core", "options": plain, "prompt": "Which core becomes a Ladybug Core"}
			var spots: Array = _spot_options(s, ctx, e, verb)
			if spots.is_empty():
				return {"error": "no empty space in reach"}
			return {"player": player, "kind": "hex", "options": spots, "prompt": "Place the Virus Cloud" if verb == "CLOUD" else "Place the Ladybug Core"}
		"SWAP_BODIES":
			if _body_options(s, ctx, e).size() < 2:
				return {"error": "needs two heroes that can swap bodies"}
		"BODY":
			var bodies: Array = _body_options(s, ctx, e)
			if bodies.is_empty():
				return {"error": "no hero that can swap bodies"}
			if bodies.size() > 1:
				return {"player": player, "kind": "hero", "options": bodies, "prompt": "And with whom" if ctx.has("body_a") else "Who swaps bodies"}
		"PAY_HP_ASK":
			var asked: HeroState = s.hero(args[0])
			if asked != null:
				return {"player": asked.owner, "kind": "option", "options": ["Don't pay", "Pay %s HP" % args[1]],
					"prompt": "%s: pay %s HP?" % [engine.hero_name(asked), args[1]]}
		"PICK_SELF":
			var acting: Array[HeroState] = engine.card_context_heroes(s, player)
			if acting.size() > 1:
				return {"player": player, "kind": "hero", "options": acting.map(func(h: HeroState) -> Variant: return h.id), "prompt": "Which hero"}
		"RECYCLE":
			# PICK: "you may put a card from your graveyard on top of your deck": any one card of it, or none. The
			# graveyard is open, so the window is too.
			if args.has("PICK"):
				var grave: Array = _grave_cards(s, player if target == "ME" else engine.other_slot(s, player))
				if grave.is_empty():
					return {}
				var put: Array = ["Take none"]
				for gid: Variant in grave:
					put.append("Take %s" % _card_title(str(gid)))
				return {"player": player, "kind": "option", "options": put, "cards": grave, "fits": range(grave.size()), "grave": true,
					"prompt": "A card from your graveyard may go %s" % ("on the bottom of your deck" if args.has("BOTTOM") else "on top of your deck")}
		"RECYCLE_PICK":
			var pick_from: int = player if target == "ME" else engine.other_slot(s, player)
			var with_tag: Array = _grave_with(s, pick_from, args[1] if args.size() > 1 else "")
			if with_tag.size() > 1:
				return {"player": pick_from, "kind": "card", "options": with_tag,
					"prompt": "Which card goes %s" % ("on the bottom of your deck" if args[0] == "BOTTOM" else "back into your deck")}
		"TELEPORT":
			if target == "SELF":
				var to: Array = _beside_options(s, me, args[1]) if args[0] == "BESIDE" and args.size() > 1 else _teleport_options(s, me, me, args[0])
				if to.is_empty():
					return {"error": "no free space to move to"}
				return {"player": player, "kind": "hex", "options": to, "prompt": "Where to"}
			# FRIENDLY: who moves, and there must be a hex for someone.
			var movers: Array = _hero_options(s, ctx, e, target, verb).filter(func(id: Variant) -> bool: return not _teleport_options(s, me, s.hero(str(id)), args[0]).is_empty())
			if movers.is_empty():
				return {"error": "no hero to move, or nowhere to move it"}
			if movers.size() > 1:
				return {"player": player, "kind": "hero", "options": movers, "prompt": "Who moves"}
		"TELEPORT_ID":
			var spots: Array = _teleport_options(s, me, s.hero(args[0]), args[1])
			if spots.is_empty():
				return {"error": "no free space to move to"}
			return {"player": player, "kind": "hex", "options": spots, "prompt": "Where to"}
		"GO_HOME":
			if me == null or not me.is_on_map():
				return {"error": "your hero is not on the map"}
			if engine.held(s, me):
				return {"error": "no card or ability can move it this turn"}
		"BLADE", "BLOOM":
			var empties: Array = _hiding_places(s, me, player, e.range)
			if empties.is_empty():
				return {"error": "no empty space in range"}
			return {"player": player, "kind": "hex", "options": empties, "why": "hide", "prompt": "Where to hide it"}
		"UNLOCK_STAGE":
			var shut_ones: Array = engine.locked_stages(s).map(func(st: StageState) -> Variant: return Hex.to_json(st.center))
			if shut_ones.is_empty():
				return {"error": "no stage to unlock"}
			if shut_ones.size() > 1:
				return {"player": player, "kind": "hex", "options": shut_ones, "prompt": "Which stage"}
		"MOVE_PAIR":
			if me == null or not me.is_on_map() or engine.held(s, me):
				return {"error": "your hero cannot be moved"}
			var pulled: Array = _hero_options(s, ctx, e, target, verb)
			if pulled.is_empty():
				return {"error": "no hero to target"}
			if pulled.size() > 1:
				return {"player": player, "kind": "hero", "options": pulled, "prompt": "Which hero moves with yours"}
		"PAIR_DIR":
			var dragged: HeroState = s.hero(args[0])
			if dragged == null or not dragged.is_on_map() or me == null:
				return {}
			return {"player": player, "kind": "option", "why": "pair_dir", "hero": dragged.id,
				"options": ["Away from your hero", "Right", "Down-right", "Down-left", "Left", "Up-left", "Up-right"],
				"prompt": "Which way do %s and %s move?" % [engine.hero_name(me), engine.hero_name(dragged)]}
		"WALL_LINE":
			var most_walls: int = JsonUtil.as_int(ctx.get("count", 0))
			var ground: Array = _wall_options(s, ctx, e) if most_walls > 0 else []
			if not ground.is_empty():
				return {"player": player, "kind": "hexes", "options": ground, "min": 1, "max": mini(most_walls, ground.size()), "connected": true,
					"why": "wall", "prompt": "Place up to %d Wall%s, connected" % [most_walls, "" if most_walls == 1 else "s"]}
		"GRAVE_EVO":
			var forms: Array = _grave_evolutions(s, player, args[0])
			if forms.size() > 1:
				return {"player": player, "kind": "card", "options": forms, "why": "grave_evo", "prompt": "Which Evolution"}
		"DRAIN_STAGE", "CURSE_STAGE":
			if verb == "DRAIN_STAGE" and args[0] == "ALL":
				return {} if _opp_energy(s, player) > 0 else {"error": "your opponent has no Energy in a stage"}
			if engine.stage_under(s, me) == null:
				return {"error": "your hero is not on a stage"}
		"REVEAL_STAGE":
			var hidden: Array = _hidden_stages(s, me, player)
			if hidden.is_empty():
				return {"error": "no face-down stage of an opponent in range"}
			if hidden.size() > 1:
				return {"player": player, "kind": "hex", "options": hidden, "prompt": "Which stage"}
		"NEGATE_LAST":
			if args.has("PICK"):
				var theirs_played: Array[Dictionary] = _opp_cards(s, ctx, args)
				if theirs_played.is_empty():
					return {"error": "no card of the opponent to undo"}
				if theirs_played.size() == 1:
					return {}
				return {"player": player, "kind": "option", "cards": theirs_played.map(func(x: Dictionary) -> Variant: return x["card"]),
					"options": theirs_played.map(func(x: Dictionary) -> Variant: return "%s (%s)" % [_card_title(str(x["card"])), engine.hero_name(s.hero(str(x["hero"])))]),
					"fits": range(theirs_played.size()), "why": "undo", "prompt": "Which card goes into the graveyard"}
			if _last_opp_card(s, ctx, args).is_empty():
				return {"error": "no card of the opponent to undo"}
		"HAND_PAYS":
			var purse: PackedStringArray = s.player(player).hand
			var bill: int = args[0].to_int()
			if purse.size() > bill:
				return {"player": player, "kind": "cards", "options": Array(purse), "min": bill, "max": bill, "why": "hand_pays",
					"prompt": "Discard %d card%s in place of the DMG" % [bill, "" if bill == 1 else "s"]}
		"RETRIEVE":
			var returns: Array = _named_in_grave(s, player, args)
			if returns.is_empty():
				return {"error": "no such card in your graveyard"}
			if returns.size() > 1:
				return {"player": player, "kind": "card", "options": returns, "prompt": "Which card goes to your hand"}
		"UNDONE_BONUS":
			var undone: Array = _undone_cards(s, player).map(func(x: Dictionary) -> String: return str(x.get("card", "")))
			if undone.size() > 1 and me != null:
				return {"player": player, "kind": "card", "options": undone, "prompt": "Which card's bonuses"}
		"COST_DAMAGE":
			if me != null and args[0].to_int() > 0 and engine.takes_no_dmg(s, me):
				return {"error": "that hero can't take DMG, so it can't pay with it"}
		"GRAVE_EQUIP":
			var gear: Array = _grave_equipment(s, player, me)
			if gear.is_empty():
				return {"error": "no Equipment in your graveyard that can go on it"}
			if gear.size() > 1:
				return {"player": player, "kind": "card", "options": gear, "prompt": "Which Equipment"}
		"TAKE_CORE":
			var robbed: HeroState = s.hero(args[0])
			if robbed != null and robbed.cores.size() > 1:
				return {"player": player, "kind": "core", "options": Array(robbed.cores), "why": "take", "hero": robbed.id, "prompt": "Which Core"}
		"REMOVE_ASSIST":
			var theirs: PackedStringArray = s.player(engine.other_slot(s, player)).assists
			if theirs.is_empty():
				return {"error": "the opponent has no Assist"}
			if theirs.size() > 1:
				return {"player": player, "kind": "card", "options": Array(theirs), "prompt": "Which Assist"}
		"GAIN_ASSIST":
			if _gulped(s, player).is_empty():
				return {"error": "no Assist was removed this turn"}
			if s.player(player).assists.size() >= s.settings.assist_limit:
				return {"error": "no room for another Assist"}
		"SHOW_CARD":
			var show_hand: PackedStringArray = s.player(args[0].to_int()).hand
			if show_hand.size() > 1:
				return {"player": args[0].to_int(), "kind": "card", "options": Array(show_hand), "prompt": "Show a card from your hand"}
		"DUEL_SHOWN":
			var shown: Dictionary = _shown_result(s, ctx)
			var mine: Array = JsonUtil.as_array(shown.get("heroes", []))
			if args.has("PICK") and mine.size() > 1:
				return {"player": JsonUtil.as_int(shown.get("winner", -1)), "kind": "hero", "options": mine, "prompt": "Who gets +%s %s?" % [args[1], args[0]]}
		"SACRIFICE":
			if not s.player(player).assists.has(str(ctx.get("card", ""))) and (me == null or not me.equipment.has(str(ctx.get("card", "")))):
				return {"error": "that card is not in play"}
		"PAY":
			if s.player(player).energy < args[0].to_int():
				return {"error": "not enough energy (%d, costs %s)" % [s.player(player).energy, args[0]]}
		"COST_DISCARD":
			var price: int = args[0].to_int()
			if _copying:
				return {}
			var payable: Array = _cost_cards(s, ctx, args)
			if payable.size() < price:
				var what: String = _word_after(args, "PHASE")
				return {"error": "needs %d%s card%s to discard" % [price, "" if what.is_empty() else " %s Phase" % what.capitalize(), "" if price == 1 else "s"]}
			if payable.size() == price:
				return {}
			return {"player": player, "kind": "cards", "options": payable, "min": price, "max": price, "why": "cost", "prompt": "Discard %d card%s" % [price, "" if price == 1 else "s"]}
		"DISCARD_ANY":
			var loose: Array = _any_cards(s, player, args)
			if loose.is_empty():
				return {}
			return {"player": player, "kind": "cards", "options": loose, "min": 0, "max": loose.size(), "why": "any", "prompt": "Discard any number of cards"}
		"HAND_OVER":
			if _heir(s, me, player, args[0]) == null:
				return {"error": "%s is not on the map" % args[0].trim_prefix("{").trim_suffix("}")}
		"KEEP_GEAR":
			var wears: HeroState = s.hero(args[0])
			var room: int = s.settings.equipment_limit
			if wears != null and wears.equipment.size() > room:
				return {"player": player, "kind": "cards", "options": Array(wears.equipment), "min": room, "max": room, "why": "keep",
					"hero": wears.id, "prompt": "Which %d Equipment stay" % room}
		"LET_CORE_GO":
			var carries: HeroState = s.hero(args[0])
			if carries != null and carries.cores.size() > s.settings.core_cap():
				return {"player": player, "kind": "core", "options": Array(carries.cores), "why": "let_go", "hero": carries.id, "prompt": "Which Core does it let go"}
		"PAY_UPTO":
			var most_paid: int = _most_paid(s, me, player, e, args)
			if most_paid <= 0:
				return {}
			return {"player": player, "kind": "number", "options": range(most_paid + 1), "prompt": "Pay up to %d Energy" % most_paid}
		"DIG_TAKE":
			var shown: Array = JsonUtil.as_array(ctx.get("shown", []))
			if shown.size() > 1:
				return {"player": player, "kind": "card", "options": shown, "prompt": "Which card goes to your hand"}
		"PAY_HP":
			# Somebody has to be able to spare it.
			var can_pay: bool = false
			for h: HeroState in _targets(s, ctx, e, target, null, verb):
				if h.hp > args[0].to_int():
					can_pay = true
			if not can_pay:
				return {"error": "no hero can pay %s HP" % args[0]}
		"DAMAGE", "HEAL", "KNOCKBACK", "STATUS", "REMOVE_EVO", "BUFF", "DAMAGE_MOD", "KO", "GAIN_TAG", "RETURN_LATER", \
				"INFECT", "SLOW", "KICK", "REWIND", "CLEANSE", "SLEEP", "GRUDGE", "COPY_STATS", "REMOVE_EQUIP", "COPY_ABILITY", "SET_HP_LATER", "DMG_CAP", "TAX", "STEAL_CORE", "SHOW_HAND":
			if FxEffect.PICKED_TARGETS.has(target):
				var options: Array = _hero_options(s, ctx, e, target, verb)
				if options.is_empty():
					# A step that hangs on how many went before it (IF_COUNT) is left out with nobody to work on: what
					# came before it already happened.
					return {} if args.has("IF_COUNT") or args.has("IF_NONE") else {"error": "no hero to target"}
				if options.size() == 1:
					return {}
				return {"player": player, "kind": "hero", "options": options, "prompt": "Choose a hero for %s" % verb.to_lower().replace("_", " ")}
		# DQ2 (2026-12-09).
		"UNEQUIP":
			var worn: Array = engine.removable_equipment(s.hero(args[0]), args[1])
			if worn.size() > 1:
				return {"player": player, "kind": "card", "options": worn, "prompt": "Which Equipment comes off"}
		"REVIVE":
			# Points: a knocked-out hero comes back by itself as the turn ends; these cards wait for a new effect
			# (Marko 2026-12-28).
			if s.settings.points():
				return {"error": "not in a match on points: a KO'd hero comes back by itself"}
			var fallen: Array[HeroState] = _fallen(s, player)
			if fallen.is_empty():
				return {"error": "no KO'd hero to revive"}
			if fallen.size() > 1:
				return {"player": player, "kind": "option", "options": fallen.map(func(h: HeroState) -> Variant: return "Revive %s" % engine.hero_name(h)),
					"prompt": "Who comes back?"}
		"DIG":
			# Its player looks at the cards (nobody else does) and may take one with the tag.
			var seen: Array = _top_cards(s, player, args[0].to_int())
			if seen.is_empty():
				return {}
			var take: Array = ["Take none"]
			# Where in "cards" each "Take ..." stands: the window marks those cards.
			var fits: Array = []
			for i: int in seen.size():
				if not _with_tag([seen[i]], args[1]).is_empty():
					take.append("Take %s" % _card_title(str(seen[i])))
					fits.append(i)
			if args.has("SHOW_ANY"):
				return {"player": player, "kind": "cards", "options": fits.map(func(i: int) -> Variant: return seen[i]), "min": 0, "max": fits.size(), "why": "show",
					"private": true, "cards": seen, "fits": fits, "tag": args[1].trim_prefix("{").trim_suffix("}"), "prompt": "Show any number of %s cards" % args[1]}
			return {"player": player, "kind": "option", "options": take, "private": true, "cards": seen, "fits": fits, "tag": args[1].trim_prefix("{").trim_suffix("}"),
				"prompt": "The top %d: %s" % [seen.size(), ", ".join(seen.map(func(cid: Variant) -> Variant: return _card_title(str(cid))))]}
		"SEARCH":
			var found: Array = _search_fits(s, player, args)
			if found.is_empty():
				return {}
			var takes: Array = ["Take none"]
			for cid: Variant in found:
				takes.append("Take %s" % _card_title(str(cid)))
			return {"player": player, "kind": "option", "options": takes, "private": true, "why": "search", "cards": found, "fits": range(found.size()),
				"tag": args[0].trim_prefix("{").trim_suffix("}") if args[0].begins_with("{") else "", "prompt": "Search your deck"}
		"SCRY":
			var deck: PackedStringArray = s.player(player).deck
			if deck.is_empty():
				return {}
			return {"player": player, "kind": "option", "options": ["Keep it on top", "Put it on the bottom"], "private": true, "cards": [deck[0]],
				"prompt": "The top card of your deck: %s" % _card_title(deck[0])}
		"LOCK_STAGE":
			if engine.stage_under(s, me) == null:
				return {"error": "your hero is not on a stage"}
		"MOVE_STAGE":
			# Any stage it stands on, a claimed one too; not a locked one.
			var mine: StageState = s.stage_at(me.hex) if me != null and me.is_on_map() else null
			if mine == null or not mine.placed:
				return {"error": "your hero is not on a stage"}
			if mine.locked_until >= s.turn:
				return {"error": "the stage is locked"}
			var centres: Array = []
			for mid: Vector2i in engine.stage_move_options(s, mine, args[0].to_int()):
				centres.append(Hex.to_json(mid))
			if centres.is_empty():
				return {"error": "nowhere to move the stage"}
			return {"player": player, "kind": "hex", "options": centres, "stage": mine.id, "prompt": "Move the stage up to %s: click where its middle goes" % args[0]}
		"MELT":
			var ore: Array = _meltable(s, player, args)
			if ore.is_empty():
				# Nothing (more) to put away: the first time that is "cannot be used", later it is simply done.
				return {} if ctx.has("melted") else {"error": "no equipped %s card" % args[0]}
			var bars: Array = ["Done"]
			for x: Variant in ore:
				var pair: Array = x
				bars.append("%s (%s)" % [_card_title(str(pair[1])), engine.hero_name(s.hero(str(pair[0])))])
			var asks: Dictionary = {"player": player, "kind": "option", "options": bars, "prompt": "Put a %s card into the graveyard?" % args[0]}
			# Before a won battle's hit it says what the hit is now and what each card does to it.
			if ctx.has("first") and me != null:
				var hit: Dictionary = _melt_hit(s, ctx, e, a, ore)
				asks["hit"] = hit["hit"]
				asks["adds"] = hit["adds"]
				asks["prompt"] = "%s hits for %d DMG. Put a %s card into the graveyard?" % [engine.hero_name(me), hit["hit"], args[0]]
				for i: int in ore.size():
					bars[i + 1] = "%s: %+d DMG" % [bars[i + 1], hit["adds"][i]]
			return asks
		"TUCK":
			if not ctx.has("spent") and not s.player(player).assists.has(str(ctx.get("card", ""))):
				return {"error": "that card is not in play"}
		"DISCARD_FOR_LAST":
			var undo: Dictionary = _last_opp_card(s, ctx, PackedStringArray())
			if undo.is_empty():
				return {"error": "no card of the opponent to undo"}
			if s.player(player).hand.size() < _half_cost(undo):
				return {"error": "needs %d cards to discard" % _half_cost(undo)}
		"MOVE":
			if target != "SELF":
				# A group move runs as one MOVE_ID per hero (see _do).
				return {}
			if me == null:
				return {"error": "move needs a hero"}
			# PER: so many spaces for each counted thing (PER GRAVE {Tag} 4: a space for each four such cards); MAY: the
			# hero may stay (its own hex is an answer too).
			var reach: int = args[0].to_int() * (_per(s, {"hero": me, "stage": null, "player": player, "count": ctx.get("count", 0)}, me, args) if args.has("PER") else 1)
			var hexes: Array = _move_options(s, me, reach)
			if args.has("MAY"):
				if hexes.is_empty():
					return {}
				hexes.push_front(Hex.to_json(me.hex))
			if hexes.is_empty():
				return {"error": "nowhere to move"}
			return {"player": player, "kind": "hex", "options": hexes, "prompt": "Move %s up to %d%s" % [me.id, reach, " (or click it to stay)" if args.has("MAY") else ""]}
		"MOVE_ID":
			var who: HeroState = s.hero(args[0])
			if who == null or not who.is_on_map():
				return {}
			# "may": the hero's own hex means it stays.
			var hexes: Array = [Hex.to_json(who.hex)]
			hexes.append_array(_move_options(s, who, args[1].to_int()))
			return {"player": who.owner, "kind": "hex", "options": hexes, "prompt": "Move %s up to %s (or click it to stay)" % [who.id, args[1]]}
		"PICK_CORE":
			var cores: Array = _core_options(s, ctx, e, false)
			if cores.is_empty():
				return {"error": "no core in reach"}
			if cores.size() == 1:
				return {}
			return {"player": player, "kind": "core", "options": cores, "prompt": "Choose a core"}
		"MOVE_CORE":
			var c: CoreState = s.core(str(ctx.get("core", "")))
			if c == null or c.place != CoreState.ON_FIELD:
				return {"error": "no core to move"}
			var hexes: Array = []
			for cell: Vector2i in Hex.spiral(c.hex, args[0].to_int()):
				if cell != c.hex and s.map().contains(cell) and engine.core_move_error(s, c, cell).is_empty():
					hexes.append(Hex.to_json(cell))
			if hexes.is_empty():
				return {"error": "the core cannot move"}
			return {"player": player, "kind": "hex", "options": hexes, "prompt": "Move the core up to %s" % args[0]}
		"COST", "NO_CLAIM", "DISCHARGE":
			# [Range] on an effect that names the opponent, not a hero (Conqueror's Haki,
			# Observation Killing): an enemy hero has to be in range (playtest 2026-10-30).
			# Only as the effect's first step: inside a chosen branch the card was already let through.
			if target == "OPP" and e.range and e.actions.find(a) == 0 and not _enemy_in_range(s, me, player):
				return {"error": "no enemy hero in range"}
		"FREE_PLAY":
			var options: Array = _free_play_options(s, player, args, me)
			if options.is_empty():
				return {"error": "no card to play for free"}
			return {"player": player, "kind": "card", "options": options, "prompt": "Play a card for free"}
		"SWAP":
			var options: Array = _hero_options(s, ctx, e, "FRIENDLY", verb) if not engine.held(s, me) else []
			if args.has("ENGAGED"):
				options = options.filter(func(id: Variant) -> bool: return _engaged(s, s.hero(str(id))))
			if options.is_empty():
				return {"error": "no friendly hero to swap with"}
			if options.size() == 1:
				return {}
			return {"player": player, "kind": "hero", "options": options, "prompt": "Swap places with"}
		"COMPANION":
			var spots: Array[Vector2i] = engine.companion_spots(s, engine.companion_hero(s, player, str(ctx.get("hero", ""))))
			if spots.is_empty():
				return {"error": "no free space on the map"}
			if spots.size() == 1:
				return {}
			return {"player": player, "kind": "hex", "options": spots.map(func(a: Vector2i) -> Variant: return Hex.to_json(a)), "prompt": "Place the companion"}
		"HIDE":
			var comp: CompanionState = _own_companion(s, ctx)
			if comp == null:
				return {"error": "no companion on the table"}
			if not comp.inside.is_empty():
				return {"error": "a hero is already inside"}
			var price: int = args[1].to_int() if args.size() > 1 else 0
			if s.player(player).energy < price:
				return {"error": "not enough energy (%d, costs %d)" % [s.player(player).energy, price]}
			var near: Array[HeroState] = engine.shelter_candidates(s, comp, args[0].to_int())
			if near.is_empty():
				return {"error": "no hero of yours next to the companion"}
			if near.size() == 1:
				return {}
			return {"player": player, "kind": "hero", "options": near.map(func(h: HeroState) -> Variant: return h.id), "prompt": "Who hides inside"}
		"REQUIRE":
			if not cond_holds(s, ctx, args[0], args.slice(1)):
				return {"error": _require_error(args)}
		"TERRAIN":
			if Terrain.parse(args[0]) == Terrain.Type.NONE:
				return {"error": "unknown terrain"}
			if args.has("PICK"):
				var grounds: Array = _face_up_stages(s)
				if grounds.is_empty():
					return {"error": "no face-up stage"}
				return {"player": player, "kind": "hex", "options": grounds, "prompt": "Which stage"} if grounds.size() > 1 else {}
			# ENEMY (DQ2): a stage an opponent's hero of this battle stands on; with none the card is still played
			# and the terrain part does nothing. With several such stages the player picks.
			if args.has("ENEMY"):
				var under_foes: Array = _enemy_stages(s, ctx)
				if under_foes.size() > 1:
					return {"player": player, "kind": "hex", "options": under_foes, "prompt": "Which stage"}
				return {}
			if engine.stage_under(s, me) == null:
				return {"error": "your hero is not on a stage"}
		"WALL":
			var hexes: Array = _wall_options(s, ctx, e)
			if hexes.is_empty():
				return {"error": "no room for a wall"}
			return {"player": player, "kind": "hex", "options": hexes, "prompt": "Place the wall"}
		"REVEAL_CORE", "ACTIVATE_CORE":
			var cores: Array = _core_options(s, ctx, e, verb == "REVEAL_CORE", verb == "ACTIVATE_CORE")
			if cores.is_empty():
				return {"error": "no core in reach"}
			# With spent cores it looks under all of them at once.
			if verb == "REVEAL_CORE" and s.settings.spent_cores():
				return {}
			if cores.size() == 1:
				return {}
			return {"player": player, "kind": "core", "options": cores, "prompt": "Choose a core"}
		"DEACTIVATE_CORE":
			if args.has("UPTO"):
				# "up to n": the player picks how many (0 is allowed).
				var most: int = mini(maxi(args[0].to_int(), _core_limit(s, ctx, me)), me.cores.size() if me != null else 0)
				var labels: Array = ["Do nothing"]
				for k: int in range(1, most + 1):
					labels.append("Deactivate %d Core%s" % [k, "" if k == 1 else "s"])
				if most == 0:
					return {}
				return {"player": player, "kind": "option", "options": labels, "prompt": "How many?"}
			if me == null or me.cores.is_empty():
				return {"error": "no core to deactivate"}
			if me.cores.size() == 1:
				return {}
			return {"player": player, "kind": "core", "options": Array(me.cores), "prompt": "Choose a core to deactivate"}
		"DISCARD", "BOTTOM":
			var who: int = player if target == "ME" else engine.other_slot(s, player)
			var hand: PackedStringArray = s.player(who).hand
			if hand.is_empty():
				return {}
			if hand.size() == 1:
				return {}
			return {"player": who, "kind": "card", "options": Array(hand), "prompt": "Discard a card" if verb == "DISCARD" else "Put a card on the bottom of your deck"}
		"DUEL_TOP":
			# PICK: the winner chooses one of their heroes (in the battle, else on the stage); one needs no pick.
			if args.has("PICK"):
				var d: Dictionary = _duel(s, ctx)
				var mine: Array = JsonUtil.as_array(d.get("heroes", []))
				if mine.size() > 1:
					return {"player": JsonUtil.as_int(d.get("winner", -1)), "kind": "hero", "options": mine, "prompt": "Who gets +%s %s?" % [args[1], args[0]]}
		"CHOOSE":
			if e.range and target == "OPP" and not _enemy_in_range(s, me, player):
				return {"error": "no enemy hero in range"}
			var who: int = player if target == "ME" else engine.other_slot(s, player)
			var labels: Array = []
			for branch: Variant in JsonUtil.as_array(a.get("branches", [])):
				var parts := PackedStringArray()
				for b: Variant in JsonUtil.as_array(branch):
					var words: String = FxEffect.describe(JsonUtil.as_dict(b), target != "ME")
					parts.append(words.left(1).to_upper() + words.substr(1))
				labels.append(". ".join(parts))
			return {"player": who, "kind": "option", "options": labels, "prompt": "Choose one"}
	return {}


## IF_NONE / IF_COUNT <n> as an action's last words: it runs only when the action before it counted nothing, or at
## least n ("If you find none, draw 1 card."; "If she deactivates 2, …"). The count is what DEACTIVATE_CORE, MELT and
## REVEAL_CORE leave behind (PER COUNT reads the same number).
static func _count_ok(ctx: Dictionary, args: PackedStringArray) -> bool:
	var n: int = JsonUtil.as_int(ctx.get("count", 0))
	if args.has("IF_NONE") and n > 0:
		return false
	var at: int = args.find("IF_COUNT")
	return at < 0 or at + 1 >= args.size() or n >= args[at + 1].to_int()


## Performs action `a` (choices already made).
func _do(s: GameState, ctx: Dictionary, e: FxEffect, a: Dictionary, answer: Variant) -> String:
	var verb: String = str(a["verb"])
	var target: String = str(a["target"])
	var args: PackedStringArray = a["args"]
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var player: int = JsonUtil.as_int(ctx.get("player", 0))
	# BONUS as an action's last word: it counts only for a hero of the card's bonus colour.
	if args.has("BONUS") and not _play_bonus(s, ctx):
		return ""
	if not _count_ok(ctx, args):
		return ""
	_narrow(ctx, args, verb)
	# The hero a one-hero target picked is what LAST means for the actions after it.
	if FxEffect.PICKED_TARGETS.has(target):
		var picked_now: Array = []
		for h: HeroState in _targets(s, ctx, e, target, answer, verb):
			picked_now.append(h.id)
		ctx["last"] = picked_now
	match verb:
		# Team Bucciarati (2026-11-30).
		"HIT_ALL":
			if me != null:
				var not_at: int = args.find("NOT_DMG")
				s.turn_mods.append({"kind": "hit_all", "hero": me.id, "not_dmg": args[not_at + 1].to_int() if not_at >= 0 and not_at + 1 < args.size() else -1})
			return ""
		"AIM_KNOCKBACK":
			if me != null:
				s.turn_mods.append({"kind": "aim_kb", "hero": me.id, "player": player})
			return ""
		"KB_DIR":
			var fought: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
			if fought >= 0 and fought < s.battles.size() and answer != null:
				var dirs: Dictionary = JsonUtil.as_dict(s.battles[fought].get("kb_dirs", {}))
				# The first option keeps the usual way (away from the winner); the six after it are the directions.
				if JsonUtil.as_int(answer) > 0:
					dirs[args[0]] = JsonUtil.as_int(answer) - 1
				s.battles[fought]["kb_dirs"] = dirs
			return ""
		"MIN_COST", "CORE_LIMIT", "SILENCE", "KB_BONUS", "KO_DRAW", "ENERGY_NEEDS", "TO_HAND", "SALVO", "KEEP_TOKENS", "ANY_COLOR", "BAN_TAG", "STOP_MOVES", "SEE_MINES":
			# Read where they count (RulesEngine.salvo, token_cap, plays_for, banned_by, _stop_offer).
			return ""
		# DQ2 (2026-12-09).
		"PERMANENT", "TRADE_IN":
			# Read where they count: RulesEngine.permanent, own_cost and the play itself.
			return ""
		"WALK":
			# Read where it counts: the hero's player picks the walk where an aim goes (RulesEngine.walk_options), in
			# secret, and it is made as the throws go off (_reveal_walks).
			return ""
		"REMOVE_EQUIP":
			var which: Array[Dictionary] = []
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				var worn: Array = engine.removable_equipment(h, args[0])
				if args.has("ALL") or worn.size() == 1:
					for cid: Variant in worn:
						engine.remove_equipment(s, h, str(cid))
				elif worn.size() > 1:
					which.append({"verb": "UNEQUIP", "target": "", "args": PackedStringArray([h.id, args[0]])})
			if not which.is_empty():
				return _hand_on(s, ctx, e, a, which)
			return ""
		"UNEQUIP":
			var bare: HeroState = s.hero(args[0])
			var worn: Array = engine.removable_equipment(bare, args[1])
			if bare != null and not worn.is_empty():
				engine.remove_equipment(s, bare, str(answer) if answer != null and worn.has(str(answer)) else str(worn[0]))
			return ""
		"REVIVE":
			var fallen: Array[HeroState] = _fallen(s, player)
			if fallen.is_empty():
				return "no KO'd hero to revive"
			engine.revive(s, fallen[clampi(JsonUtil.as_int(answer, 0), 0, fallen.size() - 1)], args[0].to_int())
			return ""
		"DIG":
			var pl: PlayerState = s.player(player)
			var seen: Array = _top_cards(s, player, args[0].to_int())
			var fit: Array = _with_tag(seen, args[1])
			# SHOW_ANY: the cards shown are open to everyone, then one of them goes to the hand (DIG_TAKE).
			if args.has("SHOW_ANY"):
				ctx["shown"] = JsonUtil.as_array(answer) if answer != null else []
				ctx["dug"] = seen.size()
				ctx["count"] = JsonUtil.as_array(ctx["shown"]).size()
				for cid: Variant in JsonUtil.as_array(ctx["shown"]):
					s.event("card_shown", {"player": player, "card": cid, "cost": engine.catalog.get_card(str(cid)).cost, "found": true})
				var take_one: Array[Dictionary] = [{"verb": "DIG_TAKE", "target": "", "args": PackedStringArray()}]
				return _hand_on(s, ctx, e, a, take_one)
			var took: int = JsonUtil.as_int(answer, 0) - 1
			for _n: int in seen.size():
				pl.deck.remove_at(0)
			if took >= 0 and took < fit.size():
				seen.erase(fit[took])
				pl.hand.append(str(fit[took]))
				# "reveal": everyone sees the card that was taken.
				s.event("card_shown", {"player": player, "card": fit[took], "cost": engine.catalog.get_card(str(fit[took])).cost, "found": true})
			var rest: PackedStringArray = PackedStringArray(seen)
			engine.shuffle(s, rest)
			pl.deck.append_array(rest)
			s.event("dug", {"player": player, "seen": seen.size() + (1 if took >= 0 and took < fit.size() else 0), "took": took >= 0 and took < fit.size(), "card": ctx.get("card", "")})
			return ""
		"SEARCH":
			var seeker: PlayerState = s.player(player)
			var all: Array = _search_fits(s, player, args)
			var which: int = JsonUtil.as_int(answer, 0) - 1
			var got: String = str(all[which]) if which >= 0 and which < all.size() else ""
			if not got.is_empty():
				seeker.deck.remove_at(seeker.deck.find(got))
				seeker.hand.append(got)
				s.event("card_shown", {"player": player, "card": got, "cost": engine.catalog.get_card(got).cost, "found": true})
				# "You may play it this turn without paying its cost."
				if args.has("FREE"):
					s.turn_mods.append({"kind": "cost", "player": player, "free": true, "args": ["0"], "only": got, "card": ctx.get("card", "")})
			var left: PackedStringArray = seeker.deck
			engine.shuffle(s, left)
			seeker.deck = left
			s.event("searched", {"player": player, "took": not got.is_empty(), "card": ctx.get("card", "")})
			return ""
		"DIG_TAKE":
			var dig_p: PlayerState = s.player(player)
			var under: Array = _top_cards(s, player, JsonUtil.as_int(ctx.get("dug", 0)))
			for _n: int in under.size():
				dig_p.deck.remove_at(0)
			var open: Array = JsonUtil.as_array(ctx.get("shown", []))
			var kept: String = str(answer) if answer != null else (str(open[0]) if not open.is_empty() else "")
			if under.has(kept):
				under.erase(kept)
				dig_p.hand.append(kept)
			var others: PackedStringArray = PackedStringArray(under)
			engine.shuffle(s, others)
			dig_p.deck.append_array(others)
			ctx.erase("shown")
			s.event("dug", {"player": player, "seen": JsonUtil.as_int(ctx.get("dug", 0)), "took": not kept.is_empty(), "card": ctx.get("card", "")})
			ctx.erase("dug")
			return ""
		"COST_DISCARD":
			if _copying:
				return ""
			var paid_with: Array = JsonUtil.as_array(answer) if answer != null else _cost_cards(s, ctx, args)
			engine.discard_cards(s, player, PackedStringArray(paid_with), "cost")
			return ""
		"DISCARD_ANY":
			var thrown: PackedStringArray = JsonUtil.as_strings(answer) if answer != null else PackedStringArray()
			engine.discard_cards(s, player, thrown, "any")
			ctx["count"] = thrown.size()
			return ""
		"PAY_UPTO":
			var spent: int = clampi(JsonUtil.as_int(answer, 0) if answer != null else 0, 0, s.player(player).energy)
			ctx["count"] = spent
			if spent > 0:
				s.player(player).energy -= spent
				s.event("paid", {"player": player, "energy": spent, "card": ctx.get("card", "")})
			return ""
		"SHUFFLE_THIS":
			var own: PlayerState = s.player(player)
			var lies: int = own.graveyard.rfind(str(ctx.get("card", "")))
			if lies >= 0 and not _copying:
				own.graveyard.remove_at(lies)
				own.deck.append(str(ctx.get("card", "")))
				engine.shuffle(s, own.deck)
				s.event("card_shuffled", {"player": player, "card": ctx.get("card", "")})
			return ""
		"DRAW_PLAY":
			var drawer: PlayerState = s.player(player)
			var had: int = drawer.hand.size()
			engine.draw(s, drawer, 1)
			if drawer.hand.size() > had and not _with_tag([drawer.hand[-1]], args[0]).is_empty():
				# What was drawn is its player's secret until it is played: the mark is hidden from the others.
				s.turn_mods.append({"kind": "set_cost", "player": player, "set": args[1].to_int(), "args": [args[1]], "only": drawer.hand[-1], "secret": true,
					"card": ctx.get("card", "")})
			return ""
		"SCRY":
			var sp: PlayerState = s.player(player)
			if sp.deck.is_empty():
				return ""
			var down: bool = JsonUtil.as_int(answer, 0) == 1
			if down:
				var top_card: String = sp.deck[0]
				sp.deck.remove_at(0)
				sp.deck.append(top_card)
			s.event("scried", {"player": player, "bottom": down, "card": ctx.get("card", "")})
			return ""
		"SET_HP_LATER":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				s.turn_mods.append({"kind": "end_hp", "hero": h.id, "hp": args[0].to_int()})
			return ""
		"SET_COST":
			var payer_slot: int = player if target == "ME" else engine.other_slot(s, player)
			if e.when == "PASSIVE":
				return ""
			var set_mod: Dictionary = {"kind": "set_cost", "player": payer_slot, "set": args[0].to_int(), "args": Array(args), "card": ctx.get("card", "")}
			if args.has("LATER"):
				# Next turn's first card that fits; IF_KO: only if its player KO'd an opponent's hero this turn (asked as
				# the next turn begins).
				set_mod["turn"] = s.turn + 1
				set_mod["if_ko"] = args.has("IF_KO")
				s.lasting.append(set_mod)
			else:
				s.turn_mods.append(set_mod)
			return ""
		"TALLY":
			var tally_key: String = "%d|%s" % [player, str(ctx.get("card", ""))]
			var count: int = JsonUtil.as_int(s.counters.get(tally_key, 0)) + 1
			s.counters[tally_key] = count
			s.event("tally", {"player": player, "card": ctx.get("card", ""), "count": count, "of": args[0].to_int()})
			if count < args[0].to_int():
				# Not there yet: the rest of the line waits for the n-th time.
				_handed_on = true
			else:
				s.counters.erase(tally_key)
			return ""
		"MOVE_STAGE":
			var carried: StageState = s.stage_at(me.hex) if me != null and me.is_on_map() else null
			if carried == null or answer == null:
				return "your hero is not on a stage"
			engine.move_stage(s, carried, JsonUtil.as_hex(answer), str(ctx.get("card", "")))
			return ""
		"LOCK_STAGE":
			var shut: StageState = engine.stage_under(s, me)
			if shut == null:
				return "your hero is not on a stage"
			shut.locked_until = s.turn + maxi(args[0].to_int(), 1) - 1
			s.event("stage_locked", {"stage": shut.id, "until": shut.locked_until, "card": ctx.get("card", "")})
			return ""
		"COPY_ABILITY":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				var theirs: CardDef = engine.ability_card(s, h)
				if me == null or h == me or theirs == null:
					continue
				s.turn_mods = s.turn_mods.filter(func(m: Dictionary) -> bool: return str(m.get("kind", "")) != "ability" or str(m.get("hero", "")) != me.id)
				s.turn_mods.append({"kind": "ability", "hero": me.id, "card": theirs.id, "from": h.id})
				s.event("ability_copied", {"hero": me.id, "from": h.id, "card": theirs.id})
			return ""
		"MELT":
			var ore: Array = _meltable(s, player, args)
			var picked: int = JsonUtil.as_int(answer, 0) - 1 if answer != null else -1
			if picked < 0 or picked >= ore.size():
				# Done. With nothing put away the rest does not happen ("If you do, …").
				if JsonUtil.as_int(ctx.get("count", 0)) <= 0:
					_handed_on = true
				return ""
			var gone: Array = ore[picked]
			var from_hero: HeroState = s.hero(str(gone[0]))
			from_hero.equipment.remove_at(from_hero.equipment.find(str(gone[1])))
			engine.to_grave(s, from_hero.owner, str(gone[1]))
			engine.clamp_hp(s, from_hero)
			s.event("equipment_removed", {"card": gone[1], "hero": from_hero.id, "why": "sacrificed"})
			engine._resize(s, from_hero)
			# A card with the second tag counts twice.
			ctx["count"] = JsonUtil.as_int(ctx.get("count", 0)) + _melt_worth(str(gone[1]), args)
			ctx["melted"] = true
			# "If X puts this into the graveyard, your Hero gets … and X goes to the graveyard."
			var word: Array = _melted_word(str(gone[1]), engine.catalog.get_card(str(ctx.get("card", ""))))
			if not word.is_empty():
				if me != null:
					me.add_bonus(me.phase_bonus, str(word[0]), JsonUtil.as_int(word[1]))
					s.event("fx_buff", {"hero": me.id, "card": gone[1], "stat": str(word[0]).to_upper(), "amount": word[1]})
				if engine.discard_assist(s, player, str(ctx.get("card", "")), "melted"):
					ctx["spent"] = true
			return _hand_on(s, ctx, e, a, [a])
		"DISCARD_PART":
			for part: String in args:
				for cid: String in s.player(player).assists.duplicate():
					if _named(engine.catalog.get_card(cid), part):
						engine.discard_assist(s, player, cid, "combo")
				for h: HeroState in s.heroes_of(player):
					for cid: String in h.equipment.duplicate():
						if _named(engine.catalog.get_card(cid), part):
							engine.remove_equipment(s, h, cid)
			return ""
		"TUCK":
			var tp: PlayerState = s.player(player)
			var tucked: String = str(ctx.get("card", ""))
			var at_assist: int = tp.assists.find(tucked)
			if at_assist < 0 and ctx.has("spent"):
				return ""
			if at_assist < 0:
				return "that card is not in play"
			tp.assists.remove_at(at_assist)
			s.counters.erase("%d|%s" % [player, tucked])
			tp.deck.insert(clampi(args[0].to_int() - 1, 0, tp.deck.size()), tucked)
			s.event("assist_gone", {"card": tucked, "player": player, "why": "tucked"})
			return ""
		"BATTLE_PRIZE":
			s.lasting.append({"kind": "battle_prize", "amount": args[0].to_int(), "args": Array(args), "card": ctx.get("card", "")})
			s.event("battle_prize", {"card": ctx.get("card", ""), "amount": args[0].to_int()})
			return ""
		"DISCARD_FOR_LAST":
			var undo: Dictionary = _last_opp_card(s, ctx, PackedStringArray())
			if undo.is_empty():
				return "no card of the opponent to undo"
			var price: Array[Dictionary] = []
			for _n: int in _half_cost(undo):
				price.append({"verb": "DISCARD", "target": "ME", "args": PackedStringArray(["1"])})
			if price.is_empty():
				return ""
			return _hand_on(s, ctx, e, a, price)
		"JOIN":
			var hosts: Array = _hero_options(s, ctx, e, target, verb).filter(func(id: Variant) -> bool: return not _join_hexes(s, me, s.hero(str(id))).is_empty())
			var host: String = str(answer) if answer != null else (str(hosts[0]) if not hosts.is_empty() else "")
			if not hosts.has(host):
				return "no friendly hero to move next to"
			var join_steps: Array[Dictionary] = [{"verb": "JOIN_HEX", "target": "", "args": PackedStringArray([host, args[0] if not args.is_empty() else "0"])}]
			return _hand_on(s, ctx, e, a, join_steps)
		"JOIN_HEX":
			var friend: HeroState = s.hero(args[0])
			var beside: Array = _join_hexes(s, me, friend)
			var to: Variant = answer if answer != null else (beside[0] if not beside.is_empty() else null)
			if to == null:
				return "no free space next to that hero"
			_put_hero(s, me, JsonUtil.as_hex(to), s.team_of(player))
			var both: int = args[1].to_int() if args.size() > 1 else 0
			if both != 0:
				s.turn_mods.append({"kind": "pair", "a": me.id, "b": friend.id, "pwr": both})
			return ""
		"DRAW_LATER":
			var late: int = player if target == "ME" else engine.other_slot(s, player)
			s.turn_mods.append({"kind": "late_draw", "player": late, "amount": args[0].to_int(),
				"hero": me.id if me != null and args.has("NO_BATTLE") else ""})
			return ""
		"SOFT_WALL":
			if answer == null:
				return "pick a wall, or a hex for one"
			return engine.soften_wall(s, JsonUtil.as_hex(answer))
		"KO_REACT":
			var falling: HeroState = s.hero(args[0])
			if falling == null or falling.is_ko():
				return ""
			var answers: Array = JsonUtil.as_array(ctx.get("react", []))
			var picked: int = JsonUtil.as_int(answer, 0) if answer != null else 0
			var by: String = args[1] if args.size() > 1 and args[1] != "-" else ""
			if picked <= 0 or picked > answers.size():
				engine.fall(s, falling, by)
				return ""
			var savers: Array = JsonUtil.as_array(ctx.get("react_by", []))
			var why: String = engine.play_reaction(s, falling.owner, str(answers[picked - 1]), s.hero(str(savers[picked - 1])) if picked <= savers.size() else falling, falling)
			if not why.is_empty():
				return why
			# Saved (a form that stays at 0 HP), or the card did its thing and the hero falls; another such card
			# in the hand is offered first.
			engine.settle_fall(s, falling, by)
			return ""
		"DISCARD_PICK":
			var seen: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			for _n: int in maxi(args[0].to_int(), 1):
				if seen.hand.is_empty():
					break
				var gone: String = str(answer) if answer != null and seen.hand.has(str(answer)) else seen.hand[0]
				engine.discard_cards(s, seen.slot, PackedStringArray([gone]), "", str(player))
			return ""
		"COPY_STATS":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				if me == null or h == me:
					continue
				for key: String in ["dmg", "pwr", "rng", "kb"]:
					me.add_bonus(me.turn_bonus, key, engine.stat(s, h, key) - engine.stat(s, me, key))
				s.event("stats_copied", {"hero": me.id, "from": h.id})
			return ""
		"COPY_LAST":
			var copied: Dictionary = _last_opp_card(s, ctx, PackedStringArray())
			var theirs: CardDef = engine.catalog.get_card(str(copied.get("card", "")))
			if theirs == null:
				return "no card of the opponent to copy"
			s.event("card_copied", {"card": theirs.id, "hero": me.id if me != null else "", "player": player})
			# Only what the card does: no cost, no stat box, and its colour and first tag are not asked.
			_copying = true
			engine._run_play_effects(s, player, me, theirs, JsonUtil.as_int(ctx.get("battle", s.battle_index), -1))
			_copying = false
			return ""
		"CLEANSE":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				engine.cleanse(s, h)
			return ""
		"ZIPPERS":
			ctx.erase("zip_a")
			var zip_steps: Array[Dictionary] = []
			for _n: int in 2:
				zip_steps.append({"verb": "ZIPPER_HEX", "target": "", "args": PackedStringArray([args[0]])})
			return _hand_on(s, ctx, e, a, zip_steps)
		"ZIPPER_HEX":
			if answer == null:
				return "pick a hex for the Zipper"
			if not ctx.has("zip_a"):
				ctx["zip_a"] = Hex.to_json(JsonUtil.as_hex(answer))
				return ""
			var first_zip: Vector2i = JsonUtil.as_hex(ctx["zip_a"])
			ctx.erase("zip_a")
			return engine.place_zippers(s, player, me.id if me != null else "", first_zip, JsonUtil.as_hex(answer))
		"CLOUD":
			if answer == null:
				return "pick a hex for the Virus Cloud"
			return engine.place_cloud(s, player, JsonUtil.as_hex(answer), me.id if me != null else "")
		"LADYBUG":
			if args.has("CORE"):
				var plain: Array = _core_options(s, ctx, e, false).filter(func(id: Variant) -> bool: return engine.turn_core_error(s.core(str(id))).is_empty())
				if plain.is_empty():
					return "no core in reach"
				return engine.turn_core(s, s.core(str(answer) if answer != null and plain.has(str(answer)) else str(plain[0])), CoreState.LADYBUG)
			if answer == null or engine.place_special_core(s, CoreState.LADYBUG, JsonUtil.as_hex(answer)) == null:
				return "that hex will not do"
			return ""
		"ARROW_CORE":
			engine.place_arrow_core(s)
			return ""
		"SHOT":
			var shooter: HeroState = _hero_after(s, ctx, args, "FROM")
			var hit: HeroState = s.hero(str(answer)) if answer != null else null
			if shooter == null or hit == null or not engine.shot_targets(s, shooter).has(hit):
				return "pick a hero in a straight line"
			s.event("shot", {"from": shooter.id, "hero": hit.id, "card": ctx.get("card", ""), "amount": args[0].to_int()})
			engine.hero_damage(s, hit, args[0].to_int(), false, "", str(ctx.get("card", "")), s.team_of(player))
			return ""
		"MEAL":
			var cook: HeroState = _cook(s, ctx, args)
			if cook == null or not cook.is_on_map():
				return ""
			if args[0] == "RANDOM":
				engine.random_meal(s, cook)
				return ""
			# As many as there is room for under the cap; each is a pick of the meal, then of its hex.
			var room: int = mini(args[0].to_int(), RulesEngine.MEAL_CAP - engine.meals_of(s, player).size())
			var meal_steps: Array[Dictionary] = []
			for _n: int in maxi(room, 0):
				meal_steps.append({"verb": "MEAL_PICK", "target": "", "args": PackedStringArray()})
				meal_steps.append({"verb": "MEAL_HEX", "target": "", "args": PackedStringArray()})
			ctx["hero"] = cook.id
			return _hand_on(s, ctx, e, a, meal_steps)
		"MEAL_PICK":
			var which: int = JsonUtil.as_int(answer, 0)
			ctx["meal"] = CoreState.MEALS[clampi(which, 0, CoreState.MEALS.size() - 1)]
			return ""
		"MEAL_HEX":
			if me == null or answer == null:
				return ""
			if engine.place_meal(s, me, str(ctx.get("meal", CoreState.MEAT)), JsonUtil.as_hex(answer)) == null:
				return "that hex will not do"
			return ""
		"SEE_AIMS":
			engine.reveal_aims(s, player)
			return ""
		"INFECT":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				engine.infect(s, h, player)
			return ""
		"SLOW":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				engine.slow_hero(s, h, player)
			return ""
		"EXTRA_BALL":
			return engine.roll_extra_ball(s, player, args[0].to_int(), str(ctx.get("card", "")))
		"SWAY":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				engine.sway_hero(s, h, player)
			return ""
		"LEAP":
			var aim: Dictionary = JsonUtil.as_dict(s.aims.get(player, {}))
			if me == null or not me.is_on_map() or not aim.has("leapt"):
				return "a leap is made where an aim goes"
			engine.leap(s, me, JsonUtil.as_hex(aim["leapt"]), args[1].to_int(), s.team_of(player), args[2].to_int() if args.size() > 2 else 0, str(ctx.get("card", "")))
			return ""
		"KICK":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				engine.allow_kick(s, h)
			return ""
		"REWIND":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				var back: String = engine.rewind(s, h, s.team_of(player))
				if not back.is_empty():
					return back
			return ""
		"SWAP_BODIES":
			ctx.erase("body_a")
			var body_steps: Array[Dictionary] = []
			for _n: int in 2:
				body_steps.append({"verb": "BODY", "target": "", "args": PackedStringArray()})
			return _hand_on(s, ctx, e, a, body_steps)
		"BODY":
			var fit: Array = _body_options(s, ctx, e)
			var body: String = str(answer) if answer != null else (str(fit[0]) if not fit.is_empty() else "")
			if not fit.has(body):
				return "that hero cannot swap bodies"
			if not ctx.has("body_a"):
				ctx["body_a"] = body
				return ""
			var first_body: HeroState = s.hero(str(ctx["body_a"]))
			ctx.erase("body_a")
			return engine.swap_bodies(s, first_body, s.hero(body))
		"OWN_COST", "REQUIRE", "HEAL_MOD", "SAVE_KO", "SHIELD", "LAST_STAND":
			return ""
		"REBIRTH":
			for h: HeroState in _targets(s, ctx, e, target, answer):
				s.turn_mods.append({"kind": "rebirth", "hero": h.id, "battle": JsonUtil.as_int(ctx.get("battle", s.battle_index), -1), "card": ctx.get("card", "")})
			return ""
		"SLEEP":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				engine.fall_asleep(s, h, {"what": args[0].to_lower(), "amount": args[1].to_int(), "not_in_start": args.has("NOT_IN_START"),
					"card": ctx.get("card", "")})
			return ""
		"MARK_HITTERS":
			if me != null:
				s.turn_mods.append({"kind": "mark_hitters", "hero": me.id, "player": player, "pwr": args[0].to_int(), "dmg": args[1].to_int(),
					"until": s.turn + args[2].to_int() - 1, "battle": JsonUtil.as_int(ctx.get("battle", s.battle_index), -1), "card": ctx.get("card", "")})
			return ""
		"GRUDGE":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				if me != null:
					s.turn_mods.append({"kind": "grudge", "hero": me.id, "against": h.id, "pwr": args[0].to_int(), "card": ctx.get("card", "")})
					s.event("grudge", {"hero": me.id, "against": h.id, "card": ctx.get("card", "")})
			return ""
		"HAND_OVER":
			var heir: HeroState = _heir(s, me, player, args[0])
			if heir == null:
				return "that hero is not on the map"
			ctx["last"] = [heir.id]
			engine.hand_over(s, me, heir, str(ctx.get("card", "")))
			# Too many now: the player says what stays.
			var sort_out: Array[Dictionary] = []
			if heir.equipment.size() > s.settings.equipment_limit:
				sort_out.append({"verb": "KEEP_GEAR", "target": "", "args": PackedStringArray([heir.id])})
			for _n: int in maxi(heir.cores.size() - s.settings.core_cap(), 0):
				sort_out.append({"verb": "LET_CORE_GO", "target": "", "args": PackedStringArray([heir.id])})
			return "" if sort_out.is_empty() else _hand_on(s, ctx, e, a, sort_out)
		"KEEP_GEAR":
			var wearer: HeroState = s.hero(args[0])
			if wearer != null and answer != null:
				var stays_on: PackedStringArray = JsonUtil.as_strings(answer)
				for cid: String in wearer.equipment.duplicate():
					if not stays_on.has(cid):
						engine.remove_equipment(s, wearer, cid)
			return ""
		"LET_CORE_GO":
			if answer != null:
				engine.let_core_go(s, s.hero(args[0]), str(answer))
			return ""
		"HIT_BACK":
			if me != null:
				s.turn_mods.append({"kind": "hit_back", "hero": me.id, "times": args[0].to_int(),
					"battle": JsonUtil.as_int(ctx.get("battle", s.battle_index), -1), "card": ctx.get("card", "")})
			return ""
		"CATCH_CORE":
			if me != null:
				s.turn_mods.append({"kind": "catch_core", "hero": me.id, "battle": JsonUtil.as_int(ctx.get("battle", s.battle_index), -1),
					"card": ctx.get("card", "")})
			return ""
		"EQUIP_OTHER":
			return ""
		"TELEPORT":
			if target == "SELF":
				if me == null or answer == null:
					return "nowhere to move"
				_put_hero(s, me, JsonUtil.as_hex(answer), s.team_of(player))
				return ""
			# FRIENDLY: the hero picked (or the only one that can go), then its hex.
			var movers: Array = _hero_options(s, ctx, e, target, verb).filter(func(id: Variant) -> bool: return not _teleport_options(s, me, s.hero(str(id)), args[0]).is_empty())
			var mover: String = str(answer) if answer != null else (str(movers[0]) if not movers.is_empty() else "")
			if mover.is_empty():
				return "no hero to move"
			var hop := FxEffect.new()
			hop.when = e.when
			hop.actions = [{"verb": "TELEPORT_ID", "target": "", "args": PackedStringArray([mover, args[0]])}]
			hop.line = hop.to_fx()
			return run(s, ctx, hop)
		"TELEPORT_ID":
			if answer != null:
				_put_hero(s, s.hero(args[0]), JsonUtil.as_hex(answer), s.team_of(player))
		"APPROACH":
			# Step by step towards the nearest opponent of its battle, until next to it or nothing nearer is free.
			var foes: Array[HeroState] = battle_enemies(s, ctx)
			if me == null or not me.is_on_map() or foes.is_empty():
				return ""
			var foe: HeroState = foes[0]
			for f: HeroState in foes:
				if Hex.distance(me.hex, f.hex) < Hex.distance(me.hex, foe.hex):
					foe = f
			var at: Vector2i = me.hex
			for _step: int in args[0].to_int():
				var here: int = Hex.distance(at, foe.hex)
				if here <= 1 + (1 if me.big else 0) + (1 if foe.big else 0):
					break
				var better: Vector2i = at
				for n: Vector2i in Hex.neighbors(at):
					if s.is_free(n, me.big, me) and Hex.distance(n, foe.hex) < Hex.distance(better, foe.hex):
						better = n
				if better == at:
					break
				at = better
			_put_hero(s, me, at, s.team_of(player))
		"RETURN_LATER":
			for h: HeroState in _targets(s, ctx, e, target, answer):
				s.turn_mods.append({"kind": "return", "hero": h.id})
		"GO_HOME":
			engine.go_home(s, me, s.team_of(player))
			return ""
		"WALL_LINE":
			if answer == null:
				return ""
			var line := WallState.new()
			line.id = engine.free_wall_id(s)
			for at: Variant in JsonUtil.as_array(answer):
				line.hexes.append(JsonUtil.as_hex(at))
			line.until_turn = s.turn + args[0].to_int() - 1
			line.kind = "line"
			s.walls.append(line)
			s.event("wall", {"id": line.id, "hex": Hex.to_json(line.hexes[0]), "hexes": answer, "until": line.until_turn, "card": ctx.get("card", "")})
			return ""
		"GRAVE_EVO":
			var forms: Array = _grave_evolutions(s, player, args[0])
			var form: String = str(answer) if answer != null else (str(forms[0]) if not forms.is_empty() else "")
			if not form.is_empty():
				engine.evolve_from_grave(s, _heir(s, null, player, args[0]), form)
			return ""
		"DRAIN_STAGE" when args[0] == "ALL":
			for st: StageState in s.stages:
				var lost: int = _drain_all(s, st, player)
				if lost > 0:
					s.event("stage_drained", {"stage": st.id, "amount": lost, "card": ctx.get("card", "")})
		"DRAIN_STAGE":
			var drained: StageState = engine.stage_under(s, me)
			if drained == null:
				return "your hero is not on a stage"
			var gone: int = 0
			for _i: int in args[0].to_int():
				var from: int = -1
				var slots: Array = drained.progress.keys()
				slots.sort()
				for other: int in slots:
					if s.team_of(other) != s.team_of(player) and drained.progress[other] > 0 and (from < 0 or drained.progress[other] > drained.progress[from]):
						from = other
				if from < 0:
					break
				drained.progress[from] -= 1
				gone += 1
			s.event("stage_drained", {"stage": drained.id, "amount": gone, "card": ctx.get("card", "")})
		"CURSE_STAGE":
			var cursed: StageState = engine.stage_under(s, me)
			if cursed == null:
				return "your hero is not on a stage"
			cursed.cursed_by = s.team_of(player)
			s.event("stage_cursed", {"stage": cursed.id, "team": cursed.cursed_by, "card": ctx.get("card", "")})
		"REVEAL_STAGE":
			var hidden: Array = _hidden_stages(s, me, player)
			if hidden.is_empty():
				return "no face-down stage in range"
			engine.reveal_stage(s, s.stage_at(JsonUtil.as_hex(answer if answer != null else hidden[0])), me)
		"FORM_ON":
			var changes: HeroState = _in_form(s, player, args[0])
			var form: CardDef = engine.catalog.get_card(args[1])
			if changes != null and form != null and form.token and engine.evolve_error(s, changes, form).is_empty():
				engine._evolve(s, changes, form)
			return ""
		"BECOME_KOED":
			var fallen: Dictionary = _koed_by(s, ctx)
			if me != null and not fallen.is_empty():
				var tags := PackedStringArray()
				for t: String in args:
					tags.append(t.trim_prefix("{").trim_suffix("}"))
				engine.become_copy(s, me, fallen, tags, str(ctx.get("card", "")))
			return ""
		"BLADE", "BLOOM":
			if me == null or answer == null:
				return ""
			if verb == "BLADE":
				engine.hide_thing(s, "blade", me, str(ctx.get("card", "")), JsonUtil.as_hex(answer), args[1].to_int(), args[0].to_int())
			else:
				engine.hide_thing(s, "bloom", me, str(ctx.get("card", "")), JsonUtil.as_hex(answer), 1)
			return ""
		"GO_TO_BLOOM":
			var mark: Dictionary = engine.hidden_thing(s, args[0])
			if me == null or mark.is_empty():
				return ""
			s.hidden.erase(mark)
			s.event("bloomed", {"id": mark["id"], "player": mark["owner"], "hero": me.id, "from": Hex.to_json(me.hex), "from_zone": me.zone, "hex": mark["hex"], "card": mark.get("card", "")})
			me.statuses["no_roll"] = 1
			_put_hero(s, me, JsonUtil.as_hex(mark["hex"]), s.team_of(player))
			return ""
		"UNLOCK_STAGE":
			var shut_ones: Array[StageState] = engine.locked_stages(s)
			if shut_ones.is_empty():
				return "no stage to unlock"
			engine.unlock_stage(s, s.stage_at(JsonUtil.as_hex(answer)) if answer != null else shut_ones[0], str(ctx.get("card", "")))
			return ""
		"MOVE_PAIR":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				return _hand_on(s, ctx, e, a, [{"verb": "PAIR_DIR", "target": "", "args": PackedStringArray([h.id, args[0]])}])
			return ""
		"PAIR_DIR":
			var dragged: HeroState = s.hero(args[0])
			if dragged == null or me == null or answer == null:
				return ""
			var way: int = JsonUtil.as_int(answer) - 1
			if way < 0:
				way = Hex.direction_towards(me.hex, dragged.hex)
			var ends: Array[Vector2i] = engine.move_pair(s, me, dragged, way, args[1].to_int())
			# The one in front lands first, so the other finds its hex free.
			if ends[0] == dragged.hex:
				_put_hero(s, dragged, ends[1], s.team_of(player))
				_put_hero(s, me, ends[0], s.team_of(player))
			else:
				_put_hero(s, me, ends[0], s.team_of(player))
				_put_hero(s, dragged, ends[1], s.team_of(player))
			return ""
		"WALL_STAGE":
			var ringed: StageState = s.stage_at(me.hex) if me != null and me.is_on_map() else null
			if ringed == null:
				return ""
			var ring := WallState.new()
			ring.id = engine.free_wall_id(s)
			ring.kind = "ring"
			ring.until_ko = PackedStringArray([me.id])
			for h: HeroState in s.heroes_on_stage(ringed):
				if not s.same_team(h, me):
					ring.until_ko.append(h.id)
			var room: Array = _wall_options(s, {"hero": "", "player": player}, FxEffect.new())
			for at: Vector2i in Hex.ring(ringed.center, 2):
				if room.any(func(v: Variant) -> bool: return JsonUtil.as_hex(v) == at):
					ring.hexes.append(at)
			if not ring.hexes.is_empty():
				s.walls.append(ring)
				s.event("wall", {"id": ring.id, "hex": Hex.to_json(ring.hexes[0]), "hexes": ring.hexes.map(func(x: Vector2i) -> Variant: return Hex.to_json(x)),
					"card": ctx.get("card", ""), "ring": ringed.id})
			return ""
		"SHOW_HAND":
			var shows: int = engine.other_slot(s, player)
			var open_hand: Array = []
			var named: String = ""
			if target == "OPP":
				open_hand = Array(s.player(shows).hand)
			else:
				for h: HeroState in _targets(s, ctx, e, target, answer, verb):
					shows = h.owner
					named = h.id
					open_hand = hand_for(s, h.owner, h)
			s.event("hand_shown", {"player": shows, "hero": named, "cards": open_hand, "card": ctx.get("card", "")})
			return ""
		"RETRIEVE":
			var returns: Array = _named_in_grave(s, player, args)
			var back_id: String = str(answer) if answer != null else (str(returns[0]) if not returns.is_empty() else "")
			var rp: PlayerState = s.player(player)
			if not rp.graveyard.has(back_id):
				return "no such card in your graveyard"
			rp.graveyard.remove_at(rp.graveyard.rfind(back_id))
			rp.hand.append(back_id)
			s.event("back_to_hand", {"player": player, "card": back_id, "from": "graveyard"})
			return ""
		"GRAVE_EQUIP":
			var gear: Array = _grave_equipment(s, player, me)
			if gear.is_empty():
				return "no Equipment in your graveyard that can go on it"
			return engine.equip_from_grave(s, me, str(answer) if answer != null else str(gear[0]))
		"TAX":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				s.turn_mods.append({"kind": "cost", "player": h.owner, "amount": args[0].to_int(), "args": [args[0], "NEXT", "IN", "BATTLE"], "for_hero": h.id,
					"card": ctx.get("card", "")})
				s.event("taxed", {"hero": h.id, "amount": args[0].to_int(), "card": ctx.get("card", "")})
			return ""
		"UNDONE_BONUS":
			var undone: Array[Dictionary] = _undone_cards(s, player)
			if undone.is_empty() or me == null:
				return ""
			var lost_card: Dictionary = undone[0]
			for x: Dictionary in undone:
				if answer != null and str(x.get("card", "")) == str(answer):
					lost_card = x
			var gave: Dictionary = {}
			for part: String in ["gave_phase", "gave_turn"]:
				var had: Dictionary = JsonUtil.as_dict(lost_card.get(part, {}))
				for k: Variant in had:
					gave[k] = JsonUtil.as_int(gave.get(k, 0)) + JsonUtil.as_int(had[k]) * args[0].to_int()
			for k: Variant in gave:
				me.add_bonus(me.phase_bonus, str(k), JsonUtil.as_int(gave[k]))
			s.event("undone_bonus", {"hero": me.id, "from": lost_card.get("card", ""), "card": ctx.get("card", ""), "bonus": gave})
			return ""
		"STEAL_CORE":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				if me != null and not h.cores.is_empty():
					return _hand_on(s, ctx, e, a, [{"verb": "TAKE_CORE", "target": "", "args": PackedStringArray([h.id])}])
			return ""
		"TAKE_CORE":
			var robbed: HeroState = s.hero(args[0])
			if me == null or robbed == null or robbed.cores.is_empty():
				return ""
			engine.move_core_to(s, robbed, me, str(answer) if answer != null else robbed.cores[0], str(ctx.get("card", "")))
			if me.cores.size() > s.settings.core_cap():
				return _hand_on(s, ctx, e, a, [{"verb": "LET_CORE_GO", "target": "", "args": PackedStringArray([me.id])}])
			return ""
		"CLEAR_ASSISTS":
			for who: PlayerState in s.players:
				for cid: String in who.assists.duplicate():
					engine.discard_assist(s, who.slot, cid, "removed")
			return ""
		"KO_SEARCH":
			s.turn_mods.append({"kind": "ko_search", "player": player, "args": Array(args), "card": ctx.get("card", "")})
			return ""
		"TARGET_BUFF", "MELTED", "HAND_FIRST":
			return ""
		"SAVE":
			var held_up: HeroState = s.hero(engine.falling)
			if held_up != null and not held_up.is_ko():
				held_up.statuses.erase("dying")
				held_up.hp = maxi(args[0].to_int(), 1)
				engine.clamp_hp(s, held_up)
				s.event("saved", {"hero": held_up.id, "by": "card", "card": ctx.get("card", ""), "hp": held_up.hp})
			return ""
		"HAND_PAYS":
			var pays: PlayerState = s.player(player)
			var paid: PackedStringArray = PackedStringArray(JsonUtil.as_array(answer) if answer != null else Array(pays.hand).slice(0, args[0].to_int()))
			engine.discard_cards(s, player, paid, "hand_first")
			return ""
		"NEGATE_LAST":
			var undone: Dictionary = {}
			if args.has("PICK"):
				var could: Array[Dictionary] = _opp_cards(s, ctx, args)
				var at_card: int = JsonUtil.as_int(answer, 0)
				undone = could[at_card] if at_card >= 0 and at_card < could.size() else {}
			else:
				undone = _last_opp_card(s, ctx, args)
			if undone.is_empty():
				return "no card of the opponent to undo"
			engine.undo_card(s, undone)
			var power: int = engine.box_power(undone) if args.has("TAKE") else 0
			if power != 0 and me != null:
				me.add_bonus(me.phase_bonus, "pwr", power)
				s.event("power_taken", {"card": undone.get("card", ""), "from": undone.get("hero", ""), "hero": me.id, "amount": power, "by": ctx.get("card", "")})
		"REMOVE_ASSIST":
			var victim: int = engine.other_slot(s, player)
			var theirs: PackedStringArray = s.player(victim).assists
			if theirs.is_empty():
				return "the opponent has no Assist"
			var taken: String = str(answer) if answer != null else theirs[0]
			if not engine.discard_assist(s, victim, taken, "removed"):
				return "that Assist is not in play"
			s.turn_mods.append({"kind": "gulped", "player": player, "card": taken, "from": victim})
		"GAIN_ASSIST":
			var back: Dictionary = _gulped(s, player)
			if back.is_empty():
				return "no Assist was removed this turn"
			var loser: PlayerState = s.player(JsonUtil.as_int(back.get("from", 0)))
			loser.graveyard.remove_at(loser.graveyard.find(str(back.get("card", ""))))
			s.player(player).assists.append(str(back.get("card", "")))
			s.turn_mods.erase(back)
			s.event("assist", {"card": back.get("card", ""), "player": player, "gained": true})
		"DUEL_HAND":
			# Each player with a hero in the battle shows a card (their pick), then the costs are compared.
			var duel := FxEffect.new()
			duel.when = e.when
			var showing: Array[int] = []
			for id: String in _battle_ids(s, {"battle": ctx.get("battle", s.battle_index)}):
				var dh: HeroState = s.hero(id)
				if dh != null and not showing.has(dh.owner):
					showing.append(dh.owner)
					duel.actions.append({"verb": "SHOW_CARD", "target": "", "args": PackedStringArray([str(dh.owner)])})
			if showing.is_empty():
				return ""
			duel.actions.append({"verb": "DUEL_SHOWN", "target": "", "args": args})
			duel.line = duel.to_fx()
			ctx["shown"] = {}
			return run(s, ctx, duel)
		"SHOW_CARD":
			var hand: PackedStringArray = s.player(args[0].to_int()).hand
			var shown: Dictionary = JsonUtil.as_dict(ctx.get("shown", {}))
			shown[args[0]] = str(answer) if answer != null and hand.has(str(answer)) else (hand[0] if not hand.is_empty() else "")
			ctx["shown"] = shown
		"DUEL_SHOWN":
			var res: Dictionary = _shown_result(s, ctx)
			for x: Variant in JsonUtil.as_array(res.get("shown", [])):
				var one: Dictionary = JsonUtil.as_dict(x)
				s.event("card_shown", {"player": one["player"], "card": one["card"], "cost": one["cost"]})
			var winner: int = JsonUtil.as_int(res.get("winner", -1), -1)
			s.event("duel", {"stage": ctx.get("stage", ""), "winner": winner, "tie": winner < 0})
			var ids: Array = JsonUtil.as_array(res.get("heroes", []))
			if args.has("PICK"):
				ids = [answer] if answer != null else ids.slice(0, 1)
			for id: Variant in ids:
				var dh: HeroState = s.hero(str(id))
				if dh != null and winner >= 0:
					dh.add_bonus(dh.phase_bonus, args[0].to_lower(), args[1].to_int())
					s.event("duel_buff", {"stage": ctx.get("stage", ""), "hero": dh.id, "stat": args[0].to_lower(), "amount": args[1].to_int()})
		"SACRIFICE":
			# "You may put this card into the graveyard": an Assist, or the Equipment on the hero.
			var gone_card: String = str(ctx.get("card", ""))
			if me != null and me.equipment.has(gone_card):
				me.equipment.remove_at(me.equipment.find(gone_card))
				engine.to_grave(s, me.owner, gone_card)
				s.event("equipment_removed", {"card": gone_card, "hero": me.id, "why": "sacrificed"})
				engine._resize(s, me)
			elif not engine.discard_assist(s, player, gone_card, "sacrificed"):
				return "that card is not in play"
		"PREVENT":
			s.turn_mods.append({"kind": "prevent", "hero": args[0], "max": args[1].to_int()})
		"HEAL_LATER":
			for h: HeroState in _targets(s, ctx, e, target, answer):
				var later: Dictionary = {"kind": "end_heal", "hero": h.id, "amount": args[0].to_int()}
				# DRAW n: "… and you draw a card for each of them".
				if args.has("DRAW"):
					later["draw"] = _word_after(args, "DRAW").to_int()
					later["player"] = player
				s.turn_mods.append(later)
		"RING_OUT_DRAW":
			s.turn_mods.append({"kind": "ring_out_draw", "player": player, "amount": args[0].to_int()})
		"GAIN_TAG":
			if e.when == "PASSIVE":
				return ""
			for h: HeroState in _targets(s, ctx, e, target, answer):
				var tag_got: String = args[0].trim_prefix("{").trim_suffix("}")
				if not args.has("KEEP"):
					s.turn_mods.append({"kind": "tag", "hero": h.id, "tag": tag_got})
				elif not h.kept_tags.has(tag_got):
					h.kept_tags.append(tag_got)
				s.event("tag_gained", {"hero": h.id, "tag": args[0], "card": ctx.get("card", "")})
		"PAY":
			var payer: PlayerState = s.player(player)
			if payer.energy < args[0].to_int():
				return "not enough energy"
			payer.energy -= args[0].to_int()
			s.event("paid", {"player": player, "energy": args[0].to_int(), "card": ctx.get("card", "")})
		"PAY_HP":
			# Each of those heroes that can spare it may pay, hero by hero (Marko 2026-11-22); the ones that did are
			# PAID for the actions after.
			var asks: Array[Dictionary] = []
			for h: HeroState in _targets(s, ctx, e, target, answer):
				if h.hp > args[0].to_int():
					asks.append({"verb": "PAY_HP_ASK", "target": "", "args": PackedStringArray([h.id, args[0]])})
			ctx["paid"] = []
			return _hand_on(s, ctx, e, a, asks)
		"PAY_HP_ASK":
			var payer_hero: HeroState = s.hero(args[0])
			if payer_hero != null and JsonUtil.as_int(answer, 0) == 1 and payer_hero.hp > args[1].to_int():
				payer_hero.hp -= args[1].to_int()
				payer_hero.lost += args[1].to_int()
				var paid: Array = JsonUtil.as_array(ctx.get("paid", []))
				paid.append(payer_hero.id)
				ctx["paid"] = paid
				s.event("damage", {"hero": payer_hero.id, "amount": args[1].to_int(), "hp": payer_hero.hp, "by": "cost", "card": ctx.get("card", "")})
		"PICK_SELF":
			var acting: Array[HeroState] = engine.card_context_heroes(s, player)
			ctx["hero"] = str(answer) if answer != null else (acting[0].id if not acting.is_empty() else "")
		"RECYCLE_PICK":
			var rp: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			var with_tag: Array = _grave_with(s, rp.slot, args[1] if args.size() > 1 else "")
			if with_tag.is_empty():
				return ""
			var picked: String = str(answer) if answer != null and with_tag.has(str(answer)) else str(with_tag[0])
			rp.graveyard.remove_at(rp.graveyard.rfind(picked))
			if args[0] == "TOP":
				rp.deck.insert(0, picked)
			else:
				rp.deck.append(picked)
			s.event("recycled", {"player": rp.slot, "card": picked, "to": args[0].to_lower()})
			if args[0] == "SHUFFLE":
				engine.shuffle(s, rp.deck)
		"KO":
			for h: HeroState in _targets(s, ctx, e, target, answer):
				engine.ko_hero(s, h, me.id if me != null else "", str(ctx.get("card", "")))
		"NEXT_CARD":
			var waits: Dictionary = {"kind": "next_card", "player": player, "tag": args[0].trim_prefix("{").trim_suffix("}"),
				"stat": args[1].to_lower(), "amount": args[2].to_int(), "play": s.turn_plays.size(), "card": ctx.get("card", "")}
			if args.has("OTHER"):
				waits.merge(_for_another(s, me))
			s.turn_mods.append(waits)
		"WEAKEN_CARD":
			# The card just played gives its hero up to n less Power, never less than nothing; with PER, n for each
			# (PER GRAVE {Tag} 4: each 4 such cards in the graveyard of the effect's own player).
			var weak: HeroState = s.hero(str(ctx.get("card_hero", "")))
			var by_n: int = args[0].to_int() * (_per(s, {"hero": me, "stage": null, "player": player, "count": ctx.get("count", 0)}, me, args) if me != null else 1)
			var less: int = mini(by_n, maxi(JsonUtil.as_int(ctx.get("pwr_gain", 0)), 0))
			if weak != null and less > 0:
				weak.add_bonus(weak.phase_bonus, "pwr", -less)
				engine.note_card_bonus(s, "pwr", -less)
				s.event("fx_buff", {"card": ctx.get("card", ""), "stat": "PWR", "amount": -less})
		"BOTTOM":
			var bp: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			if bp.hand.is_empty():
				return ""
			var bottom: String = str(answer) if answer != null else bp.hand[0]
			if not bp.hand.has(bottom):
				return "card not in hand"
			bp.hand.remove_at(bp.hand.find(bottom))
			bp.deck.append(bottom)
			s.event("bottomed", {"player": bp.slot})
		"BUFF":
			if e.when == "PASSIVE":
				return ""
			var amount: int = args[1].to_int()
			var turn: bool = args.has("TURN") or JsonUtil.as_bool(ctx.get("whole_turn", false))
			if args.has("VS_HALF") and _only_vs_half(s, ctx, me, amount):
				return ""
			for h: HeroState in _targets(s, ctx, e, target, answer):
				var n: int = amount * _per(s, {"hero": me, "stage": null, "player": player, "count": ctx.get("count", 0)}, h, args)
				if e.when == "REVEAL":
					# A stage's reveal bonus lasts while the hero stays on the stage.
					_stage_buff(s, str(ctx.get("stage", "")), h, args[0], n)
					continue
				h.add_bonus(h.turn_bonus if turn else h.phase_bonus, args[0].to_lower(), n)
				engine.clamp_hp(s, h)
				# What a card in play adds to the card just played counts as that card's own bonus.
				if target == "CARD_HERO" and not turn:
					engine.note_card_bonus(s, args[0].to_lower(), n)
			s.event("fx_buff", {"card": ctx.get("card", ""), "stat": args[0], "amount": amount})
		"DAMAGE":
			var n: int = engine.stat(s, me, "dmg") if args[0] == "DMG" and me != null else args[0].to_int()
			# TAKEN: what SELF took in the battle ("takes the same DMG your Hero takes").
			if args[0] == "TAKEN":
				var in_battle: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
				n = 0
				if me != null and in_battle >= 0 and in_battle < s.battles.size():
					n = JsonUtil.as_int(JsonUtil.as_dict(s.battles[in_battle].get("took", {})).get(me.id, 0))
			# MORE <n> GRAVE {Tag} <k>: "If you have at least k {Tag} cards in your graveyard, they take … instead."
			var more: int = args.find("MORE")
			if more >= 0 and more + 4 < args.size() and grave_count(s, player, args[more + 3]) >= args[more + 4].to_int():
				n += args[more + 1].to_int()
			# TRUE: "this damage cannot be blocked" (no damage modifiers).
			var unblockable: bool = args.has("TRUE")
			# QUIET: "This DMG doesn't trigger Assists or Equipment."
			engine.quiet = args.has("QUIET")
			for h: HeroState in _targets(s, ctx, e, target, answer):
				engine.hero_damage(s, h, n, unblockable, me.id if me != null else "", str(ctx.get("card", "")), s.team_of(player))
			engine.quiet = false
		"HEAL":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				# FULL: to full HP ("heals to full HP"); else the amount and what HEAL_MOD passives add.
				var amount: int = engine.max_hp(s, h) if args[0] == "FULL" else args[0].to_int() + heal_mod(s, ctx, h)
				var had: int = h.hp
				engine.heal(s, h, amount)
				engine.note_heal(s, h, had)
		"MOVE":
			if target != "SELF":
				var sub := FxEffect.new()
				sub.when = e.when
				for h: HeroState in _targets(s, ctx, e, target, answer):
					if h.is_on_map():
						sub.actions.append({"verb": "MOVE_ID", "target": "", "args": PackedStringArray([h.id, args[0]])})
				if sub.actions.is_empty():
					return ""
				sub.line = sub.to_fx()
				return run(s, ctx, sub)
			if me == null:
				return "move needs a hero"
			# MAY: the hero may stay where it is (its own hex was the answer, or there was nowhere to go).
			if args.has("MAY") and (answer == null or JsonUtil.as_hex(answer) == me.hex):
				return ""
			var hex: Vector2i = JsonUtil.as_hex(answer)
			if not s.is_free(hex, me.big, me):
				return "that hex is taken"
			var me_was: StageState = engine.begin_move(s, me)
			me.hex = hex
			s.event("moved", {"hero": me.id, "hex": Hex.to_json(hex), "by": "fx"})
			engine.arrive(s, me)
			engine.land_on_cores(s, me)
			engine.end_move(s, me, me_was, s.team_of(player))
		"MOVE_ID":
			var who: HeroState = s.hero(args[0])
			if who == null or answer == null:
				return ""
			var to: Vector2i = JsonUtil.as_hex(answer)
			if to != who.hex:
				var who_was: StageState = engine.begin_move(s, who)
				who.hex = to
				s.event("moved", {"hero": who.id, "hex": Hex.to_json(to), "by": "fx"})
				engine.arrive(s, who)
				engine.land_on_cores(s, who)
				engine.end_move(s, who, who_was, s.team_of(player))
		"RECYCLE":
			var p: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			var mode: String = args[1] if args.size() > 1 and not args[1].begins_with("{") else "TOP"
			if args.has("PICK"):
				var grave: Array = _grave_cards(s, p.slot)
				var took: int = JsonUtil.as_int(answer, 0) - 1
				if took < 0 or took >= grave.size():
					return ""
				var back: String = str(grave[took])
				p.graveyard.remove_at(p.graveyard.rfind(back))
				if mode == "BOTTOM":
					p.deck.append(back)
				else:
					p.deck.insert(0, back)
				s.event("recycled", {"player": p.slot, "card": back, "to": "bottom" if mode == "BOTTOM" else "top"})
				return ""
			# A {Tag} picks the cards, wherever they lie in the graveyard. With more of them than asked for the
			# player says which (Marko 2026-11-22), card by card.
			var only: String = ""
			for x: String in args:
				if x.begins_with("{"):
					only = x.trim_prefix("{").trim_suffix("}")
			if not only.is_empty() and _grave_with(s, p.slot, only).size() > args[0].to_int():
				var picks: Array[Dictionary] = []
				for _i: int in args[0].to_int():
					picks.append({"verb": "RECYCLE_PICK", "target": target, "args": PackedStringArray([mode, "{%s}" % only])})
				return _hand_on(s, ctx, e, a, picks)
			for _i: int in args[0].to_int():
				var at: int = p.graveyard.size() - 1
				while at >= 0 and not only.is_empty():
					var gc: CardDef = engine.catalog.get_card(p.graveyard[at])
					if gc != null and gc.has_trait(only):
						break
					at -= 1
				if at < 0:
					break
				var cid: String = p.graveyard[at]
				p.graveyard.remove_at(at)
				if mode == "TOP":
					p.deck.insert(0, cid)
				else:
					p.deck.append(cid)
				s.event("recycled", {"player": p.slot, "card": cid, "to": mode.to_lower()})
			if mode == "SHUFFLE":
				engine.shuffle(s, p.deck)
		"PICK_CORE":
			ctx["core"] = str(answer) if answer != null else str(_core_options(s, ctx, e, false)[0])
		"MOVE_CORE":
			var c: CoreState = s.core(str(ctx.get("core", "")))
			if c == null:
				return "no core picked"
			c.hex = JsonUtil.as_hex(answer)
			s.event("core_moved", {"core": c.id, "hex": Hex.to_json(c.hex)})
		"TRAP_CORE":
			s.turn_mods.append({"kind": "core_trap", "core": str(ctx.get("core", "")), "player": player, "amount": args[0].to_int()})
		"HOLD_HIT":
			if me != null:
				me.statuses["hold_hit"] = 1
				s.event("hold_hit", {"hero": me.id})
		"FULL_HIT":
			# Armed as the card is played; read when the battle's damage decision is built, if SELF won.
			if me == null:
				return "no hero whose hit it is"
			s.turn_mods.append({"kind": "full_hit", "hero": me.id, "player": player})
			s.event("full_hit", {"hero": me.id})
		"NOOP":
			return ""
		"FREE_PLAY":
			if me == null:
				return "no hero to play the card on"
			return engine.play_free(s, player, str(answer), me)
		"SWAP":
			if me == null or not me.is_on_map():
				return "swap needs a hero on the map"
			var others: Array[HeroState] = _targets(s, ctx, e, "FRIENDLY", answer)
			if others.is_empty():
				return "no hero to swap with"
			var other: HeroState = others[0]
			var a_hex: Vector2i = me.hex
			me.hex = other.hex
			other.hex = a_hex
			if not s.is_free(me.hex, me.big, me) or not s.is_free(other.hex, other.big, other):
				other.hex = me.hex
				me.hex = a_hex
				return "they do not fit each other's place"
			s.event("swapped", {"hero": me.id, "with": other.id})
			engine.arrive(s, me)
			engine.arrive(s, other)
		"DUEL_TOP":
			var st: StageState = s.stage(str(ctx.get("stage", "")))
			if st == null:
				return ""
			var d: Dictionary = _duel(s, ctx)
			for t: Variant in JsonUtil.as_array(d.get("tops", [])):
				var top: Dictionary = JsonUtil.as_dict(t)
				s.event("top_card", {"player": top["player"], "card": top["card"], "cost": top["cost"]})
			var winner: int = JsonUtil.as_int(d.get("winner", -1), -1)
			s.event("duel", {"stage": st.id, "winner": winner, "tie": JsonUtil.as_bool(d.get("tie", false))})
			if winner < 0:
				return ""
			var ids: Array = JsonUtil.as_array(d.get("heroes", []))
			if args.has("PICK"):
				# The winner's pick (or their only hero); the bonus lasts the phase, as the battle does.
				ids = [answer] if answer != null else ids.slice(0, 1)
			for id: Variant in ids:
				var h: HeroState = s.hero(str(id))
				if h == null:
					continue
				if ctx.has("battle"):
					h.add_bonus(h.phase_bonus, args[0].to_lower(), args[1].to_int())
					s.event("duel_buff", {"stage": st.id, "hero": h.id, "stat": args[0].to_lower(), "amount": args[1].to_int()})
				else:
					_stage_buff(s, st.id, h, args[0], args[1].to_int())
		"KNOCKBACK":
			if me == null:
				return "knockback needs a hero"
			var towards: bool = args.size() > 1 and args[1] == "TOWARDS"
			for h: HeroState in _targets(s, ctx, e, target, answer):
				if engine.held(s, h):
					continue
				# RANDOM: each hero its own direction, drawn by lot ("in a random direction").
				if args.has("RANDOM"):
					engine.knockback(s, h, s.random_int(6), args[0].to_int(), -1)
					continue
				var dir: int = Hex.direction_towards(me.hex, h.hex)
				var far: int = args[0].to_int()
				if towards:
					dir = (dir + 3) % 6
					# Pulled towards the hero, it stops next to it: it never shoves the hero it is pulled to (Marko
					# 2026-12-21: Taunt on a hero standing next to Giorno knocked Giorno away). Next to it already, it stays.
					far = mini(far, Hex.distance(me.hex, h.hex) - 1 - (1 if me.big else 0) - (1 if h.big else 0))
				engine.knockback(s, h, dir, far, s.team_of(player))
		"STATUS":
			if e.when == "PASSIVE":
				return ""
			var turns: int = 1 if args.size() < 2 or not args[1].is_valid_int() else args[1].to_int()
			for h: HeroState in _targets(s, ctx, e, target, answer):
				var status: String = args[0].to_lower()
				# PHASE: only until this phase ends (one that lasts longer already stays as it is).
				if args.has("PHASE"):
					if h.has_status(status):
						continue
					s.turn_mods.append({"kind": "phase_status", "hero": h.id, "status": status})
				else:
					s.turn_mods = s.turn_mods.filter(func(m: Dictionary) -> bool:
						return str(m.get("kind", "")) != "phase_status" or str(m.get("hero", "")) != h.id or str(m.get("status", "")) != status)
				h.statuses[status] = turns
				h.status_from[status] = player
				# LINKED: it ends early when the hero whose card it is leaves the map (KO or ring-out).
				if args[0] == "STUN":
					h.stun_by = me.id if args.has("LINKED") and me != null else ""
					s.event("stunned", {"hero": h.id, "turns": turns - 1, "card": ctx.get("card", "")})
		"DAMAGE_MOD":
			if e.when == "PASSIVE":
				return ""
			for h: HeroState in _targets(s, ctx, e, target, answer):
				var taken: Dictionary = {"kind": "dmg_taken", "hero": h.id, "amount": args[0].to_int()}
				if args.has("BATTLE"):
					taken["battle"] = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
				s.turn_mods.append(taken)
		"DMG_CAP":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				var had: int = engine.stat(s, h, "dmg")
				s.turn_mods.append({"kind": "dmg_cap", "hero": h.id, "max": args[0].to_int(), "card": ctx.get("card", "")})
				if had > args[0].to_int():
					s.event("dmg_capped", {"hero": h.id, "from": had, "to": args[0].to_int(), "card": ctx.get("card", "")})
		"REMOVE_EVO":
			for h: HeroState in _targets(s, ctx, e, target, answer, verb):
				# "This card can't be removed" (PERMANENT): no card takes that Evolution off.
				if not engine.permanent(engine.top_evolution(h)):
					engine.remove_evolution(s, h)
		"COMPANION":
			var spots: Array[Vector2i] = engine.companion_spots(s, engine.companion_hero(s, player, str(ctx.get("hero", ""))))
			if spots.is_empty():
				return "no free space on the map"
			var at: Vector2i = JsonUtil.as_hex(answer) if answer != null else spots[0]
			if not spots.has(at):
				return "not one of the free hexes nearest to your hero"
			engine.place_companion(s, player, str(ctx.get("card", "")), at)
		"HIDE":
			var comp: CompanionState = _own_companion(s, ctx)
			if comp == null:
				return "no companion on the table"
			var near: Array[HeroState] = engine.shelter_candidates(s, comp, args[0].to_int())
			var who: HeroState = s.hero(str(answer)) if answer != null else (near[0] if not near.is_empty() else null)
			if who == null or not near.has(who):
				return "that hero cannot hide now"
			var price: int = args[1].to_int() if args.size() > 1 else 0
			var pl: PlayerState = s.player(player)
			if pl.energy < price:
				return "not enough energy (%d, costs %d)" % [pl.energy, price]
			pl.energy -= price
			engine.enter_shelter(s, who, comp)
		"WANDER":
			engine.wander_companion(s, _own_companion(s, ctx), args[0].to_int())
		"TERRAIN":
			var under: StageState = engine.stage_under(s, me)
			if args.has("ENEMY"):
				# A stage an opponent's hero of this battle stands on; with none, nothing happens.
				var foes: Array = _enemy_stages(s, ctx)
				if foes.is_empty():
					return ""
				var at_hex: Variant = foes[0]
				for f: Variant in foes:
					if answer != null and _same_option(f, answer):
						at_hex = f
				under = s.stage_at(JsonUtil.as_hex(at_hex))
			if args.has("PICK"):
				var grounds: Array = _face_up_stages(s)
				under = s.stage_at(JsonUtil.as_hex(answer if answer != null else grounds[0])) if not grounds.is_empty() else null
			if under == null:
				return "your hero is not on a stage"
			var puts: Terrain.Type = Terrain.parse(args[0])
			if puts != Terrain.Type.MIRROR:
				engine.break_glass(s, under, "terrain")
			elif engine.stage_terrain(under) != Terrain.Type.MIRROR:
				# A new sheet of glass, whatever became of an old one.
				under.glass_hero = ""
				under.glass_broken = false
			under.terrain_override = Terrain.name_of(puts)
			# A number: for that many turns, this one counted ("until the end of the next turn" is 2); none: for good.
			var lasts: int = 0
			for i: int in range(1, args.size()):
				if args[i].is_valid_int():
					lasts = args[i].to_int()
			under.terrain_override_until = s.turn + lasts - 1 if lasts > 0 else -1
			s.event("terrain", {"stage": under.id, "terrain": under.terrain_override, "card": ctx.get("card", "")})
			# A stage that turns into a Mirror: a hero on it stands on the glass, the card's own first.
			engine._step_on_glass(s, me)
			for h: HeroState in s.heroes_on_stage(under):
				engine._step_on_glass(s, h)
		"WALL":
			var w := WallState.new()
			w.id = engine.free_wall_id(s)
			w.hexes.append(JsonUtil.as_hex(answer))
			s.walls.append(w)
			s.event("wall", {"id": w.id, "hex": Hex.to_json(w.hexes[0])})
		"REVEAL_CORE", "ACTIVATE_CORE":
			var within: Array = _core_options(s, ctx, e, verb == "REVEAL_CORE", verb == "ACTIVATE_CORE")
			if verb == "REVEAL_CORE" and s.settings.spent_cores():
				# What it found counts for the words after it ("If you find none, draw 1 card.").
				ctx["count"] = engine.look_for_mines(s, player, within)
				return ""
			var cid: String = str(answer) if answer != null else str(within[0])
			var c: CoreState = s.core(cid)
			if c == null:
				return "no such core"
			if verb == "REVEAL_CORE":
				c.face_up = true
				ctx["count"] = 0
				s.event("core_revealed", {"core": c.id})
			elif me != null:
				# From afar, unless its ball lies on the core: a mine that works on the ball has nothing to do.
				engine.pick_core(s, me, c, s.footprint(me).has(c.hex) if me.is_on_map() else false)
		"DEACTIVATE_CORE":
			if me == null:
				return "no hero"
			if args.has("UPTO"):
				var k: int = mini(mini(JsonUtil.as_int(answer, 0), maxi(args[0].to_int(), _core_limit(s, ctx, me))), me.cores.size())
				var off: Array = []
				for _i: int in k:
					off.append(me.cores[0])
					engine.deactivate_core(s, me, me.cores[0])
				ctx["count"] = k
				ctx["cores"] = off
				return ""
			if me.cores.is_empty():
				return "no core to deactivate"
			var cid: String = str(answer) if answer != null else me.cores[0]
			engine.deactivate_core(s, me, cid)
			ctx["count"] = 1
			ctx["cores"] = [cid]
		"SCATTER_CORES":
			# The cores this effect took off its hero do not wait to be put back by hand: each lands on a random hex.
			for id: Variant in JsonUtil.as_array(ctx.get("cores", [])):
				var loose: CoreState = s.core(str(id))
				if loose == null or loose.place != CoreState.IN_INVENTORY:
					continue
				for pl: PlayerState in s.players:
					if pl.inventory.has(loose.id):
						pl.inventory.remove_at(pl.inventory.find(loose.id))
				engine.fling_core(s, loose, "scattered")
			ctx.erase("cores")
		"CHARGE", "DISCHARGE":
			var p: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			var n: int = args[0].to_int() * (1 if verb == "CHARGE" else -1)
			p.energy = clampi(p.energy + n, 0, s.settings.max_energy)
			s.event("energy", {"player": p.slot, "amount": n, "energy": p.energy})
		"DRAW":
			var p: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			var each: int = _per(s, {"hero": me, "stage": null, "player": player, "count": ctx.get("count", 0)}, me, args) if me != null else 1
			engine.draw(s, p, args[0].to_int() * each)
		"DISCARD":
			var p: PlayerState = s.player(player if target == "ME" else engine.other_slot(s, player))
			if p.hand.is_empty():
				return ""
			var cid: String = str(answer) if answer != null else p.hand[0]
			if not p.hand.has(cid):
				return "card not in hand"
			engine.discard_cards(s, p.slot, PackedStringArray([cid]))
		"TOKEN":
			var who: int = player if target == "ME" else engine.other_slot(s, player)
			return engine.make_token(s, who, args[0], args[1].to_int() if args.size() > 1 else 1)
		"COST":
			if e.when == "PASSIVE":
				return ""
			var who: int = player if target == "ME" else engine.other_slot(s, player)
			var price: Dictionary = {"kind": "cost", "player": who, "amount": args[0].to_int(), "args": Array(args), "card": ctx.get("card", "")}
			if args[0] == "FREE":
				price["free"] = true
			if args.has("OTHER"):
				price.merge(_for_another(s, me))
			s.turn_mods.append(price)
		"NO_CLAIM":
			if FxEffect.PLAYER_TARGETS.has(target):
				var who: int = player if target == "ME" else engine.other_slot(s, player)
				s.turn_mods.append({"kind": "no_claim", "player": who})
			else:
				# On heroes (Conqueror's Haki, Marko 2026-11-05): the ones in range as the card is played
				# carry a "no_claim" status this turn, wherever they end up; a stage claims only for a player
				# whose hero on it is free (rules_engine._claim_blocked).
				var ids: Array = []
				for h: HeroState in _targets(s, ctx, e, target, answer):
					h.statuses["no_claim"] = 1
					ids.append(h.id)
				s.event("no_claim", {"heroes": ids})
		"ROLL_AGAIN":
			return engine.roll_again(s, player)
		"REVERSE_ROLL":
			return engine.reverse_roll(s, player)
		"COST_DAMAGE":
			if me == null:
				return "no hero to pay"
			if args[0].to_int() > 0:
				engine.hero_damage(s, me, args[0].to_int(), false, "", str(ctx.get("card", "")), s.team_of(me.owner))
		"CHOOSE":
			var branches: Array = JsonUtil.as_array(a.get("branches", []))
			var index: int = JsonUtil.as_int(answer, 0)
			if index < 0 or index >= branches.size():
				return "no such option"
			var sub: FxEffect = _branch(e, branches[index])
			# Every step of the branch must be possible before the first one runs: a branch
			# that fails halfway would leave its first steps done (Soul Pocus healed, then
			# found no hero to damage, and the other branch ran as well).
			for b: Dictionary in sub.actions:
				var need: Dictionary = _needed_choice(s, ctx, sub, b, null)
				if need.has("error"):
					return "that option cannot be done: %s" % str(need["error"])
				if str(b["verb"]) == "PICK_CORE":
					break
			return run(s, ctx, sub)
		_:
			return "unknown verb %s" % verb
	return ""


## The companion the context's card put on the table (its player's, from that very Assist), or null.
static func _require_error(args: PackedStringArray) -> String:
	match args[0]:
		"GRAVE":
			return "needs %s %s cards in your graveyard" % [args[2] if args.size() > 2 else "1", args[1] if args.size() > 1 else ""]
		"ON_STAGE":
			return "your hero is not on a stage"
		"CLAIMED_LAST_TURN":
			return "you did not claim a stage last turn"
		"OPP_CLAIMED_LAST_TURN":
			return "your opponent did not claim a stage last turn"
		"STAYS":
			return "your hero does not Stay"
		"GRAVE_CARD":
			return "needs %s %s in your graveyard" % [args[2] if args.size() > 2 else "1", args[1] if args.size() > 1 else ""]
		"SAME_STAGE":
			return "your heroes are not on the same stage"
		"IN_START":
			return "your hero is not in the start zone"
		"WON_LAST_TURN":
			return "no %s hero of yours won a battle last turn" % (args[1] if args.size() > 1 else "")
		"FALLEN":
			return "no %s hero of yours was KO'd in this match" % (args[1] if args.size() > 1 else "")
	return "this card cannot be played now"


func _own_companion(s: GameState, ctx: Dictionary) -> CompanionState:
	var c: CompanionState = s.companion_of(JsonUtil.as_int(ctx.get("player", 0)))
	return c if c != null and c.card_id == str(ctx.get("card", "")) else null


func _branch(e: FxEffect, branch: Variant) -> FxEffect:
	var sub := FxEffect.new()
	sub.when = e.when
	sub.range = e.range
	for b: Variant in JsonUtil.as_array(branch):
		sub.actions.append(JsonUtil.as_dict(b))
	sub.line = sub.to_fx()
	return sub


func _enemy_in_range(s: GameState, me: HeroState, player: int) -> bool:
	if me == null:
		return false
	for h: HeroState in s.heroes:
		if h.is_on_map() and s.team_of(h.owner) != s.team_of(player) and engine.in_range(s, me, h):
			return true
	return false


func _stage_buff(s: GameState, stage_id: String, h: HeroState, stat: String, amount: int) -> void:
	s.stage_buffs.append({"stage": stage_id, "hero": h.id, "stat": stat.to_lower(), "amount": amount})
	s.event("stage_buff", {"stage": stage_id, "hero": h.id, "stat": stat.to_lower(), "amount": amount})


## Cards in hand the player may play for free: cost up to args[0], with the trait if given.
func _free_play_options(s: GameState, slot: int, args: PackedStringArray, on: HeroState = null) -> Array:
	var out: Array = []
	var max_cost: int = args[0].to_int()
	# Filters after the cost: {Trait}s, one of which is enough, and/or a card type (Zoro: "{Sword} Equipment").
	var wanted_traits := PackedStringArray()
	var wanted_type: String = ""
	for i: int in range(1, args.size()):
		if args[i].begins_with("{"):
			wanted_traits.append(args[i].trim_prefix("{").trim_suffix("}"))
		else:
			wanted_type = args[i].capitalize()
	for cid: String in s.player(slot).hand:
		var c: CardDef = engine.catalog.get_card(cid)
		if c == null or not c.is_ready() or c.cost > max_cost:
			continue
		if not wanted_traits.is_empty() and not Array(wanted_traits).any(func(t: String) -> bool: return c.has_trait(t)):
			continue
		if not wanted_type.is_empty() and c.type != wanted_type:
			continue
		# Only what can really go on the hero (Zoro already wearing Enma cannot take another).
		if on != null and not engine.free_play_error(s, slot, cid, on).is_empty():
			continue
		if not out.has(cid):
			out.append(cid)
	return out


## The hero is in a fight: an enemy reaches it or it reaches an enemy.
## ENGAGED (Intercept, Marko 2026-11-05): an enemy hero has `h` in its range ("a friendly Hero
## that is in an Opponent's Hero's Range"); whether `h` reaches the enemy does not matter.
func _engaged(s: GameState, h: HeroState) -> bool:
	if h == null or not h.is_on_map():
		return false
	for o: HeroState in s.heroes:
		if not o.is_ko() and not s.same_team(o, h) and engine.in_range(s, o, h):
			return true
	return false


static func _branch_fx(branch: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	for b: Variant in JsonUtil.as_array(branch):
		out.append(FxEffect.action_to_fx(JsonUtil.as_dict(b)))
	return out


# --- targets ----------------------------------------------------------------------------

func _targets(s: GameState, ctx: Dictionary, e: FxEffect, target: String, answer: Variant, verb: String = "") -> Array[HeroState]:
	var out: Array[HeroState] = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var player: int = JsonUtil.as_int(ctx.get("player", 0))
	var st: StageState = s.stage(str(ctx.get("stage", "")))
	# A group with PICK: the answer is the one hero picked out of it.
	if answer is String and FxEffect.HERO_TARGETS.has(target) and not ["SELF", "EQUIPPED", "ENEMY", "FRIENDLY", "OTHER", "SELF_OR_FRIENDLY", "LAST"].has(target):
		var picked: HeroState = s.hero(str(answer))
		if picked != null:
			out.append(picked)
			return out
	match target:
		"SELF", "EQUIPPED":
			if me != null:
				out.append(me)
		"PAID":
			for id: Variant in JsonUtil.as_array(ctx.get("paid", [])):
				var payer: HeroState = s.hero(str(id))
				if payer != null:
					out.append(payer)
		"CARD_HERO":
			# The hero the card that set off a PLAYED line was played for.
			var for_hero: HeroState = s.hero(str(ctx.get("card_hero", "")))
			if for_hero != null:
				out.append(for_hero)
		"HITTER":
			var hitter: HeroState = s.hero(str(JsonUtil.as_dict(ctx.get("hit", {})).get("by", "")))
			if hitter != null and not hitter.is_ko():
				out.append(hitter)
		"LAST":
			for id: Variant in JsonUtil.as_array(ctx.get("last", [])):
				var last: HeroState = s.hero(str(id))
				if last != null and not last.is_ko():
					out.append(last)
		"ENEMY", "FRIENDLY", "OTHER", "SELF_OR_FRIENDLY":
			var options: Array = _hero_options(s, ctx, e, target, verb)
			var id: String = str(answer) if answer != null else (str(options[0]) if not options.is_empty() else "")
			var h: HeroState = s.hero(id)
			if h != null:
				out.append(h)
		"ALL_FRIENDLY":
			for h: HeroState in s.heroes:
				if not h.is_ko() and not h.is_hidden() and s.team_of(h.owner) == s.team_of(player):
					out.append(h)
		"ALL_ENEMY":
			for h: HeroState in s.heroes:
				if not h.is_ko() and not h.is_hidden() and s.team_of(h.owner) != s.team_of(player):
					out.append(h)
		"ALL_OTHER_IN_RANGE":
			if me != null:
				for h: HeroState in s.heroes:
					if h != me and (engine.in_range(s, me, h) or _reached_as_it_fell(ctx, h)):
						out.append(h)
		"ALL_FRIENDLY_IN_RANGE":
			if me != null:
				for h: HeroState in s.heroes:
					if h != me and s.same_team(h, me) and engine.in_range(s, me, h):
						out.append(h)
		"SELF_AND_FRIENDLY_IN_RANGE":
			if me != null:
				out.append(me)
				for h: HeroState in s.heroes:
					if h != me and s.same_team(h, me) and engine.in_range(s, me, h):
						out.append(h)
		"ALL_ON_OPP_CLAIM":
			for on: StageState in _claimed_last_turn(s, player, false):
				for h: HeroState in s.heroes_on_stage(on):
					if not out.has(h):
						out.append(h)
		"ALL_ENEMY_IN_RANGE":
			# Every enemy in SELF's range now (Conqueror's Haki, 2026-11-05).
			if me != null:
				for h: HeroState in s.heroes:
					if not h.is_ko() and not s.same_team(h, me) and engine.in_range(s, me, h):
						out.append(h)
		"ALL_FRIENDLY_IN_BATTLE":
			# Every hero of the card's player in the battle the context names, else the battle being fought
			# (a combo, 2026-11-07: "Each of your Heroes in this Battle").
			var index: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
			if index >= 0 and index < s.battles.size():
				for id: String in JsonUtil.as_strings(s.battles[index].get("heroes", [])):
					var h: HeroState = s.hero(id)
					if h != null and not h.is_ko() and s.team_of(h.owner) == s.team_of(player):
						out.append(h)
		"ALL_HIDDEN":
			for h: HeroState in s.heroes:
				if h.is_hidden() and s.team_of(h.owner) == s.team_of(player):
					out.append(h)
		"ALL_ENEMY_IN_BATTLE", "ALL_OTHER_IN_BATTLE":
			# The heroes of the battle the context names, else the one being fought: the other side's, or everyone
			# but SELF ("each Opponent's Hero in this Battle", "each other Hero in this Battle, friendly or not").
			var fought: int = JsonUtil.as_int(ctx.get("battle", s.battle_index), -1)
			if fought >= 0 and fought < s.battles.size():
				for id: String in JsonUtil.as_strings(s.battles[fought].get("heroes", [])):
					var bh: HeroState = s.hero(id)
					if bh == null or bh.is_ko() or bh == me:
						continue
					if target == "ALL_OTHER_IN_BATTLE" or s.team_of(bh.owner) != s.team_of(player):
						out.append(bh)
		"EACH_HERO", "ALL_HEROES":
			for h: HeroState in s.heroes:
				if h.is_on_map() and (st == null or st.covers(h.hex)):
					out.append(h)
		"MOST_HP", "MOST_PWR":
			var best: HeroState = null
			var best_v: int = -1
			var tie: bool = false
			for h: HeroState in s.heroes:
				if not h.is_on_map() or (st != null and not st.covers(h.hex)):
					continue
				var v: int = h.hp if target == "MOST_HP" else engine.stat(s, h, "pwr")
				if v > best_v:
					best_v = v
					best = h
					tie = false
				elif v == best_v:
					tie = true
			if best != null and not tie:
				out.append(best)
		"MOST_ENERGY", "MOST_ASSISTS", "MOST_CARDS":
			# The heroes of the player with the most Energy (or Assists in play, or cards in the hand) among the players in the battle the context names
			# (else those with heroes on the stage, else everyone on the map); a tie picks nobody (Egghead, 2026-11-05).
			var pool: Array[HeroState] = []
			if ctx.has("battle"):
				var index: int = JsonUtil.as_int(ctx.get("battle", -1), -1)
				if index >= 0 and index < s.battles.size():
					for id: String in JsonUtil.as_strings(s.battles[index].get("heroes", [])):
						var bh: HeroState = s.hero(id)
						if bh != null and bh.is_on_map():
							pool.append(bh)
			else:
				for h: HeroState in s.heroes:
					if h.is_on_map() and (st == null or st.covers(h.hex)):
						pool.append(h)
			var richest: int = _richest_owner(s, pool, target)
			for h: HeroState in pool:
				if richest >= 0 and h.owner == richest:
					out.append(h)
	# "This turn, your Hero's ability doesn't affect friendly Heroes" (STATUS SELF SPARE_FRIENDS TURN): the hero's own
	# card leaves its own side alone.
	if me != null and me.has_status("spare_friends") and target != "SELF" and target != "EQUIPPED":
		var own_card: CardDef = engine.ability_card(s, me)
		if own_card != null and str(ctx.get("card", "")) == own_card.id:
			out = out.filter(func(h: HeroState) -> bool: return not s.same_team(h, me))
	# WITH {Tag} and HP <n> narrow a group (one hero picked by the player was narrowed as it was offered).
	if not ["SELF", "EQUIPPED", "ENEMY", "FRIENDLY", "OTHER", "SELF_OR_FRIENDLY", "LAST", "PAID", "CARD_HERO"].has(target):
		out = out.filter(func(h: HeroState) -> bool: return _narrowed(s, ctx, h))
	if ["ALL_ENEMY_IN_BATTLE", "ALL_OTHER_IN_BATTLE", "ALL_FRIENDLY_IN_BATTLE"].has(target):
		out = out.filter(func(h: HeroState) -> bool: return not JsonUtil.as_array(ctx.get("missed", [])).has(h.id))
	return out


## The owner with strictly the most Energy (or what MOST_ASSISTS, MOST_CARDS count) among the owners of these heroes;
## -1 on a tie or when empty.
func _richest_owner(s: GameState, pool: Array[HeroState], by: String = "MOST_ENERGY") -> int:
	var best: int = -1
	var best_energy: int = -1
	var tie: bool = false
	var seen: Array[int] = []
	for h: HeroState in pool:
		if seen.has(h.owner):
			continue
		seen.append(h.owner)
		var p: PlayerState = s.player(h.owner)
		var energy: int = p.energy
		if by != "MOST_ENERGY":
			energy = p.assists.size() if by == "MOST_ASSISTS" else p.hand.size()
		if energy > best_energy:
			best_energy = energy
			best = h.owner
			tie = false
		elif energy == best_energy:
			tie = true
	return best if not tie else -1


## REACHED_BY {Name}: is the hero in the range of the player's hero called that? True when the words say nothing of it.
func _in_reach_of(s: GameState, ctx: Dictionary, h: HeroState) -> bool:
	var name: String = str(ctx.get("reached_by", ""))
	return name.is_empty() or s.heroes_of(JsonUtil.as_int(ctx.get("player", 0))).any(func(o: HeroState) -> bool:
		return o.is_on_map() and not o.is_hidden() and engine.hero_is(s, o, name) and engine.in_range(s, o, h))


## The player's hero that is the card of that name now ("one of your Heroes is X, Iron King"), or null.
func _in_form(s: GameState, player: int, name: String) -> HeroState:
	var want: String = FirstTag.norm(name.trim_prefix("{").trim_suffix("}"))
	for h: HeroState in s.heroes_of(player):
		var card: CardDef = engine.stat_card(h)
		if not h.is_ko() and card != null and FirstTag.norm(card.name) == want:
			return h
	return null


## The hero SELF KO'd with the hit that set this DEALT line off (its entry in GameState.kos), {} when it did not.
func _koed_by(s: GameState, ctx: Dictionary) -> Dictionary:
	var to: String = str(JsonUtil.as_dict(ctx.get("hit", {})).get("to", ""))
	for i: int in range(s.kos.size() - 1, -1, -1):
		var k: Dictionary = s.kos[i]
		if JsonUtil.as_int(k.get("turn", 0)) == s.turn and str(k.get("hero", "")) == to and str(k.get("by", "")) == str(ctx.get("hero", "")) and k.has("form"):
			return k
	return {}


## The hexes a hidden thing may go on: empty ones (no hero, companion, wall, Core or stage), and none of the player's own
## already there. Another player's is no reason to refuse: that would tell where it lies.
func _hiding_places(s: GameState, me: HeroState, player: int, in_reach: bool) -> Array:
	var room := FxEffect.new()
	room.range = in_reach
	return _wall_options(s, {"hero": me.id if me != null else "", "player": player}, room).filter(func(at: Variant) -> bool:
		return not s.hidden.any(func(x: Dictionary) -> bool: return JsonUtil.as_int(x["owner"]) == player and JsonUtil.as_hex(x["hex"]) == JsonUtil.as_hex(at)))


## The middles of the stages that lie face up and are not claimed.
func _face_up_stages(s: GameState) -> Array:
	return s.stages.filter(func(st: StageState) -> bool: return st.placed and st.revealed and not st.is_claimed()).map(func(st: StageState) -> Variant: return Hex.to_json(st.center))


## Ids of heroes a chooser may pick for ENEMY / FRIENDLY (in range when the effect says so).
func _hero_options(s: GameState, ctx: Dictionary, e: FxEffect, target: String, verb: String = "") -> Array:
	var out: Array = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	var player: int = JsonUtil.as_int(ctx.get("player", 0))
	# A Battle Phase effect works on the battle being fought: "your Opponent's Hero" is the one
	# in it (GDD 10), not any enemy on the map.
	var in_battle := PackedStringArray()
	if e.when == "BATTLE" and s.phase == GameState.PHASE_BATTLE and s.battle_index >= 0 and s.battle_index < s.battles.size():
		in_battle = JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", []))
	for h: HeroState in s.heroes:
		# A GRUDGE names a hero wherever it is.
		if not h.is_on_map() and not ((verb == "GRUDGE" or verb == "SHOW_HAND") and not h.is_ko()):
			continue
		# "an Ally in Range" or "an Enemy in Range" on a Battle Phase effect is any such hero the range reaches, in the
		# battle or not (DQ2: a winner that heals an Ally in range; 2026-12-30 for an Enemy). One of the battle's own is
		# "in this Battle", with no RANGE.
		var any_in_range: bool = e.range and ["FRIENDLY", "SELF_OR_FRIENDLY", "ENEMY"].has(target)
		if not in_battle.is_empty() and not in_battle.has(h.id) and not any_in_range:
			continue
		if verb == "REMOVE_EVO" and (engine.top_evolution(h).is_empty() or engine.permanent(engine.top_evolution(h))):
			continue
		if verb == "STEAL_CORE" and h.cores.is_empty():
			continue
		if (verb == "SWAP" or verb == "MOVE_PAIR") and engine.held(s, h):
			continue
		if verb == "REMOVE_EQUIP" and engine.removable_equipment(h, str(ctx.get("equip", ""))).is_empty():
			continue
		# Rewind: only a hero that can be put back (it was on the table as the turn began and has moved).
		if verb == "REWIND" and not engine.rewind_error(s, h).is_empty():
			continue
		var enemy: bool = s.team_of(h.owner) != s.team_of(player)
		# OTHER is any hero but SELF, friend or foe.
		if target != "OTHER" and (target == "ENEMY") != enemy:
			continue
		if (target == "FRIENDLY" or target == "OTHER") and h == me:
			continue
		# "Whenever X deals DMG …, 1 DMG to another Hero": not the one that hit was on either (Marko 2026-12-29).
		if target == "OTHER" and e.when == "DEALT" and h.id == str(JsonUtil.as_dict(ctx.get("hit", {})).get("to", "")):
			continue
		# "your Hero or a friendly Hero in Range": the range is for the others.
		# WITHIN <r>: "a Hero up to 5 spaces away", in place of SELF's own range.
		var reach: int = JsonUtil.as_int(ctx.get("within", 0))
		if reach > 0:
			if me == null or not engine.within(me, h, reach):
				continue
		elif not _in_reach_of(s, ctx, h):
			continue
		elif e.range and (me == null or not engine.within(me, h, engine.stat(s, me, "rng") + JsonUtil.as_int(ctx.get("longer", 0)))) and not (target == "SELF_OR_FRIENDLY" and h == me):
			continue
		if not _narrowed(s, ctx, h) or JsonUtil.as_array(ctx.get("missed", [])).has(h.id):
			continue
		out.append(h.id)
	# A heal goes to a hero that has lost HP, when there is one (Marko 2026-12-19: Giorno's Core went on a hero at full
	# HP).
	if verb == "HEAL":
		var hurt: Array = out.filter(func(id: Variant) -> bool: return _wounded(s, s.hero(str(id))))
		if not hurt.is_empty():
			return hurt
	return out


## Hexes a hero may move to: up to `steps` away over free hexes (walls and heroes block). A step onto a Zipper is a
## step out of the other one (Marko 2026-11-30), when the hero fits there; the Zipper's own hex is then no place to
## stop. With no room at the other end a Zipper is a hex like any other.
func _move_options(s: GameState, h: HeroState, steps: int) -> Array:
	var out: Array = []
	if not h.is_on_map() or engine.held(s, h):
		return out
	var zips: Dictionary[Vector2i, Vector2i] = engine.zipper_links(s)
	var seen: Dictionary[Vector2i, bool] = {h.hex: true}
	var frontier: Array[Vector2i] = [h.hex]
	for _step: int in steps:
		var next: Array[Vector2i] = []
		for a: Vector2i in frontier:
			for step: Vector2i in Hex.neighbors(a):
				var n: Vector2i = step
				if zips.has(n) and s.is_free(n, h.big, h) and s.is_free(zips[n], h.big, h):
					n = zips[n]
				if seen.has(n) or not s.is_free(n, h.big, h):
					continue
				seen[n] = true
				next.append(n)
				out.append(Hex.to_json(n))
		frontier = next
	return out


## The player's heroes that are KO.
func _fallen(s: GameState, slot: int) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for h: HeroState in s.heroes_of(slot):
		if h.is_ko():
			out.append(h)
	return out


## The top n cards of the player's deck, top first.
func _top_cards(s: GameState, slot: int, n: int) -> Array:
	return Array(s.player(slot).deck.slice(0, maxi(n, 0)))


func _with_tag(cards: Array, tag: String) -> Array:
	return cards.filter(func(cid: Variant) -> bool:
		var c: CardDef = engine.catalog.get_card(str(cid))
		return c != null and c.has_trait(tag.trim_prefix("{").trim_suffix("}")))


func _card_title(cid: String) -> String:
	var c: CardDef = engine.catalog.get_card(cid)
	return c.name if c != null else cid


## MELT: the player's equipped cards with the tag, as [hero id, card id], in the order of its heroes.
func _meltable(s: GameState, slot: int, args: PackedStringArray) -> Array:
	var out: Array = []
	for h: HeroState in s.heroes_of(slot):
		if h.is_ko():
			continue
		for cid: Variant in engine.equipment_with(h, args[0]):
			out.append([h.id, str(cid)])
	return out


## Half the printed cost, rounded up, of a card as the battle keeps it.
func _half_cost(played: Dictionary) -> int:
	var c: CardDef = engine.catalog.get_card(str(played.get("card", "")))
	@warning_ignore("integer_division")
	return (maxi(c.cost, 0) + 1) / 2 if c != null else 0


## Centres of the revealed, unclaimed stages the opponents' heroes of the context's battle stand on.
func _enemy_stages(s: GameState, ctx: Dictionary) -> Array:
	var out: Array = []
	for h: HeroState in battle_enemies(s, ctx):
		var st: StageState = engine.stage_under(s, h)
		if st != null and not out.has(Hex.to_json(st.center)):
			out.append(Hex.to_json(st.center))
	return out


## MIN_COST on the card itself: the least it ever costs (0: the usual floor).
func min_cost(card: CardDef) -> int:
	var least: int = 0
	for e: FxEffect in card.effects:
		for a: Dictionary in e.actions:
			if str(a["verb"]) == "MIN_COST":
				var args: PackedStringArray = a["args"]
				least = maxi(least, args[0].to_int())
	return least


## CORE_LIMIT: how many cores this hero's own ability may deactivate when a passive in play says more ("The equipped
## Hero's ability can deactivate up to 3 Cores"); 0 when the effect is not the hero's own, or nothing says so.
func _core_limit(s: GameState, ctx: Dictionary, me: HeroState) -> int:
	var own: CardDef = engine.ability_card(s, me) if me != null else null
	if own == null or str(ctx.get("card", "")) != own.id:
		return 0
	var most: int = 0
	for src: Dictionary in sources(s):
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("PASSIVE"):
			for a: Dictionary in e.actions:
				if str(a["verb"]) == "CORE_LIMIT" and _passive_applies(s, src, str(a["target"]), me) and cond_ok(s, _ctx_of(src), e):
					var args: PackedStringArray = a["args"]
					most = maxi(most, args[0].to_int())
	return most


## Free hexes next to `friend` that `me` could stand on (JOIN).
func _join_hexes(s: GameState, me: HeroState, friend: HeroState) -> Array:
	var out: Array = []
	if me == null or friend == null or not friend.is_on_map() or engine.held(s, me):
		return out
	var gap: int = 1 + (1 if me.big else 0) + (1 if friend.big else 0)
	for a: Vector2i in Hex.ring(friend.hex, gap):
		if a != me.hex and s.is_free(a, me.big, me):
			out.append(Hex.to_json(a))
	return out


## Hexes a SOFT_WALL may name: a wall hex, or a hex a wall may be put on; with RANGE those SELF reaches.
func _soft_wall_options(s: GameState, ctx: Dictionary, e: FxEffect) -> Array:
	var out: Array = _wall_options(s, ctx, e)
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for w: WallState in s.walls:
		for a: Vector2i in w.hexes:
			if not e.range or (me != null and engine.reaches_hex(s, me, a)):
				out.append(Hex.to_json(a))
	return out


## Whether the hero the card of this context is played for is of one of the card's bonus colours (BONUS as an
## action's last word).
func _play_bonus(s: GameState, ctx: Dictionary) -> bool:
	var plain := FxEffect.new()
	plain.bonus = true
	return bonus_ok(s, ctx, plain)


## A hero would be KO'd and its player holds a card it may answer with: asks (a "choose" decision of options: let it
## fall, or play one of the cards). `by` is who dealt the hit.
func ask_ko_reaction(s: GameState, h: HeroState, by: String) -> void:
	var e: FxEffect = FxEffect.parse_line("WOULD_KO: KO_REACT %s %s" % [h.id, by if not by.is_empty() and not by.contains(" ") else "-"])
	run(s, {"player": h.owner, "hero": h.id, "card": "", "stage": ""}, e)


## HIT_ALL: does this winner's hit land on every loser it reaches? Not while it has exactly the DMG the line names.
func hits_all(s: GameState, w: HeroState) -> bool:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) == "hit_all" and str(m.get("hero", "")) == w.id:
			return engine.stat(s, w, "dmg") != JsonUtil.as_int(m.get("not_dmg", -1), -1)
	return false


## AIM_KNOCKBACK: the player who says which way the losers of this battle fly (a winner of theirs armed it), or -1.
func knockback_aimer(s: GameState, winners: Array[HeroState]) -> Dictionary:
	for m: Dictionary in s.turn_mods:
		if str(m.get("kind", "")) != "aim_kb":
			continue
		for w: HeroState in winners:
			if w.id == str(m.get("hero", "")):
				return {"hero": w.id, "player": JsonUtil.as_int(m.get("player", w.owner))}
	return {}


## Asks the aimer which way `loser` flies (a "choose" decision; the answer goes into the battle's kb_dirs).
func ask_knockback_dir(s: GameState, aimer: Dictionary, loser: HeroState, battle: int) -> void:
	var e: FxEffect = FxEffect.parse_line("BATTLE: KB_DIR %s" % loser.id)
	run(s, {"player": aimer["player"], "hero": aimer["hero"], "card": "", "stage": "", "battle": battle}, e)


## Hexes a Zipper of this effect may go on: empty, off the stages, up to `reach` from SELF, not the one already picked.
func _zipper_options(s: GameState, ctx: Dictionary, reach: int) -> Array:
	var out: Array = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	if me == null or not me.is_on_map():
		return out
	for a: Vector2i in s.map().cells():
		if Hex.distance(a, me.hex) - (1 if me.big else 0) > reach or not engine.zipper_spot_error(s, a).is_empty():
			continue
		if ctx.has("zip_a") and JsonUtil.as_hex(ctx["zip_a"]) == a:
			continue
		out.append(Hex.to_json(a))
	return out


## Hexes a Virus Cloud (CLOUD) or a Ladybug Core (LADYBUG) may go on; with RANGE those SELF reaches.
func _spot_options(s: GameState, ctx: Dictionary, e: FxEffect, verb: String) -> Array:
	var out: Array = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for a: Vector2i in s.map().cells():
		var err: String = engine.cloud_spot_error(s, a) if verb == "CLOUD" else engine.special_core_spot_error(s, a)
		if not err.is_empty() or (e.range and (me == null or not engine.reaches_hex(s, me, a))):
			continue
		out.append(Hex.to_json(a))
	return out


## Heroes that may be one of the two of a SWAP_BODIES: on the map, not in a temporary evolution, not swapped already,
## not the one picked first; with RANGE in SELF's range ("Two Heroes in Range").
func _body_options(s: GameState, ctx: Dictionary, e: FxEffect) -> Array:
	var out: Array = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for h: HeroState in s.heroes:
		if not h.is_on_map() or not h.temp_evo.is_empty() or not h.swap_with.is_empty() or str(ctx.get("body_a", "")) == h.id:
			continue
		if e.range and (me == null or h == me or not engine.in_range(s, me, h)):
			continue
		out.append(h.id)
	return out


func _wall_options(s: GameState, ctx: Dictionary, e: FxEffect) -> Array:
	var out: Array = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for a: Vector2i in s.map().cells():
		if s.stage_at(a) != null or s.wall_at(a) or s.hero_at(a) != null or s.core_at(a) != null or s.companion_at(a) != null:
			continue
		if e.range and (me == null or not engine.reaches_hex(s, me, a)):
			continue
		out.append(Hex.to_json(a))
	return out


## `reveal`: for "reveal a Core"; `take`: for a hero that takes it.
func _core_options(s: GameState, ctx: Dictionary, e: FxEffect, reveal: bool, take: bool = false) -> Array:
	var out: Array = []
	var me: HeroState = s.hero(str(ctx.get("hero", "")))
	for c: CoreState in s.cores:
		if c.place != CoreState.ON_FIELD:
			continue
		if not s.settings.spent_cores():
			if reveal and c.face_up:
				continue
		elif c.locked:
			# In its crystal nothing reaches it.
			continue
		elif reveal and (c.is_bochet() or not c.special.is_empty()):
			# Every core lies open: "reveal a Core" looks under them for mines, and those have none.
			continue
		elif take and c.special.is_empty() and me != null and (me.cores.size() >= s.settings.core_cap() or c.fell_from == me.id):
			# A hero that carries all it can takes no other (Luffy's ability is not offered then).
			continue
		if e.range and (me == null or not engine.reaches_hex(s, me, c.hex)):
			continue
		out.append(c.id)
	return out
