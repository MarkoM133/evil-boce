class_name Bot
extends RefCounted
## The computer opponent (GDD 12). Both levels pick heroes by simple rules and choose a throw by
## trying many on a light model (TerrainPhysics.roll_path: the sim's slow-down and terrain, no
## bounces) and scoring where it ends; Hard also corrects the power for Mud, Ice, hills and
## wind on the way to its target. Easy tries fewer throws, aims sloppily and plays the
## first card that helps; Hard tries more, aims tightly and tries every card, ability and choice
## on a copy of the state (the rules engine without graphics) to keep the best one.

enum Level { EASY, HARD }

const RING_OUT: float = -100.0
## Energy already in a stage, and energy about to go in, against a
## claimed stage (it can still be lost half by half, or never reach the goal).
const HELD: float = 0.75
const BANKED: float = 0.6
## What a walk is worth over a throw scored the same: a throw goes off its aim (the bot's hand, the felt), a walk
## does not.
const WALK_SURE: float = 6.0
## What a leap must be worth over the throw for each energy its card costs, and what it gains with every opponent it
## knocks back (more when that one goes over the edge) or loses with every hero of its own side.
const LEAP_ENERGY: float = 4.0
const LEAP_HIT: float = 12.0
const LEAP_OUT: float = 40.0
const LEAP_DMG: float = 6.0
## What a mine the bot knows of takes off a throw over its core (a core picked up is worth 8).
const MINE_COST: Dictionary[String, float] = {"spikes": 14.0, "bomb": 16.0, "blast": 14.0, "spring": 12.0, "glue": 10.0, "gulp": 8.0}
## A core a hero carries, against an HP: worn it helps every turn; one that is spent does nothing while it is kept
## and falls off with the hero, so it is worth little more than the wait for a better moment.
const CORE_WORN: float = 4.0
const CORE_SPENT: float = 1.0
## Points: what one point is worth to evaluate (a claimed stage, 3 points, is worth 30).
const POINT_WORTH: float = 10.0

var level: Level = Level.EASY
var rng := RandomNumberGenerator.new()


func _init(seed_: int, level_: Level = Level.EASY) -> void:
	rng.seed = seed_
	level = level_


static func level_from(name: String) -> Level:
	return Level.HARD if name.to_lower() == "hard" else Level.EASY


static func level_name(l: Level) -> String:
	return "hard" if l == Level.HARD else "easy"


func hard() -> bool:
	return level == Level.HARD


## The bot's next move for `slot`, or null when it has nothing to do right now.
## `positions` maps hero ids to their world (x, z) position (heroes on a strip have no hex).
func next_move(engine: RulesEngine, s: GameState, slot: int, positions: Dictionary[String, Vector2],
		tuning: PhysicsTuning) -> Move:
	if s.is_over():
		return null
	if not s.pending.is_empty():
		var d: Dictionary = s.pending[0]
		# Roll offers of one stop wait together: the bot answers its own whenever it sits.
		if str(d.get("type", "")) == RulesEngine.DECISION_ROLL_OFFER:
			var i: int = engine.roll_offer_index(s, slot)
			return _decide(engine, s, slot, s.pending[i]) if i >= 0 else null
		if str(d.get("type", "")) == RulesEngine.DECISION_PLANT_MINE:
			return _plant(engine, s, slot) if engine.plant_index(s, slot) >= 0 else null
		if JsonUtil.as_int(d.get("player", -1), -1) != slot:
			return null
		var answer: Move = _decide(engine, s, slot, d)
		# A choice it has no idea about never stops the match: what the clock would play.
		return answer if answer != null else MatchClock.timeout_move(engine, s, slot, rng, {})
	match s.phase:
		GameState.PHASE_SETUP_STAGES, GameState.PHASE_SETUP_CORES:
			if s.setup_turn == slot:
				return _place(engine, s, slot)
		GameState.PHASE_SETUP_MINES:
			if engine.next_to_plant(s) == slot:
				return _plant(engine, s, slot)
		GameState.PHASE_MULLIGAN:
			if not s.player(slot).mulligan_done:
				return Move.make(Move.MULLIGAN, slot, {"keep": _keeps_hand(engine, s, slot)})
		GameState.PHASE_START:
			if not s.active.has(slot):
				var m: Move = _select(engine, s, slot)
				var h: HeroState = s.hero(m.str_arg("hero"))
				if h != null:
					m.data["roll"] = _wants_roll(engine, s, h)
				return m
		GameState.PHASE_ROLL:
			if engine.must_aim(s, slot):
				return _aim(engine, s, s.active_hero(slot), positions, tuning)
		GameState.PHASE_PREROLL, GameState.PHASE_POSTROLL, GameState.PHASE_BATTLE:
			return _card_round(engine, s, slot)
	return null


# =====================================================================================
# How good a state is for `slot` (Hard compares these; Easy uses them as "does it help")
# =====================================================================================

func evaluate(engine: RulesEngine, s: GameState, slot: int) -> float:
	var team: int = s.team_of(slot)
	if s.is_over():
		if s.winner < 0:
			return 0.0
		return 1000.0 if s.team_of(s.winner) == team else -1000.0
	var score: float = 0.0
	var core: float = CORE_SPENT if s.settings.spent_cores() else CORE_WORN
	for h: HeroState in s.heroes:
		var sign: float = 1.0 if s.team_of(h.owner) == team else -1.0
		if h.is_ko():
			# On points it is back as the turn ends: what it cost is in the points.
			score -= sign * (10.0 if s.settings.points() else 40.0)
			continue
		score += sign * (h.hp + h.cores.size() * core + (h.evolutions.size() + (0 if h.temp_evo.is_empty() else 1)) * 5.0)
		for cid: String in h.equipment:
			score += sign * _worth(engine, cid)
	for p: PlayerState in s.players:
		var sign: float = 1.0 if p.team == team else -1.0
		score += sign * (engine.claimed_count(s, p.slot) * 30.0 + mini(p.hand.size(), 8) * 0.5)
		# An Assist in play keeps working (a discount, a battle bonus): worth about a piece of equipment (2026-11-22).
		for cid: String in p.assists:
			score += sign * (_worth(engine, cid) - 0.5)
		if p.deck.is_empty():
			score -= sign * 3.0
		# Points: a stage is worth 30 above, so a point is worth a third of it (a stage is 3 of them).
		if s.settings.points():
			score += sign * (s.points_of(p.team) - engine.claimed_count(s, p.slot) * MatchSettings.POINTS_STAGE) * POINT_WORTH
		score += sign * _energy_value(engine, s, p)
	score += _shelter_value(engine, s, team)
	# The battle being fought now: the Power gap decides it.
	if s.phase == GameState.PHASE_BATTLE and s.battle_index >= 0 and s.battle_index < s.battles.size():
		var mine: int = 0
		var theirs: int = 0
		var my_hit: float = 0.0
		var their_hit: float = 0.0
		for id: String in JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])):
			var h: HeroState = s.hero(id)
			if h == null or not h.is_on_map():
				continue
			if s.team_of(h.owner) == team:
				mine += engine.stat(s, h, "pwr")
				my_hit += engine.stat(s, h, "dmg") * 1.5 + engine.stat(s, h, "kb") * 0.4
			else:
				theirs += engine.stat(s, h, "pwr")
				their_hit += engine.stat(s, h, "dmg") * 1.5
		if mine > 0 and theirs > 0:
			score += clampf((mine - theirs) / 1000.0, -5.0, 5.0) * 4.0 + (8.0 if mine > theirs else -8.0 if mine < theirs else 0.0)
			# The winner hits: more DMG and KB for the side ahead are worth playing (2026-11-22: Armament Haki was never).
			if mine > theirs:
				score += my_hit
			elif mine < theirs:
				score -= their_hit
	return score


## What a card that stays in play is worth: more for one that costs more (a sword for 6 is not a sword for 2).
func _worth(engine: RulesEngine, cid: String) -> float:
	var c: CardDef = engine.catalog.get_card(cid)
	return 1.5 + 0.6 * clampi(c.cost if c != null else 2, 0, 8)


## Companions (GDD 10, 2026-11-21): a companion on the table is worth having (somewhere to hide); a hero hidden in
## one is worth a lot when it is hurt and an enemy could reach it, a little when only hurt, and costs when it is
## healthy (it holds no stage and fights no battle). Seen from `team`'s side.
func _shelter_value(engine: RulesEngine, s: GameState, team: int) -> float:
	var score: float = 0.0
	for c: CompanionState in s.companions:
		score += (1.0 if s.team_of(c.owner) == team else -1.0) * 3.0
	for h: HeroState in s.heroes:
		if not h.is_hidden():
			continue
		var sign: float = 1.0 if s.team_of(h.owner) == team else -1.0
		var c: CompanionState = s.shelter_of(h.id)
		var hurt: bool = h.hp * 2 <= engine.max_hp(s, h)
		var threat: bool = c != null and _enemy_near(engine, s, c.hex, h.owner)
		score += sign * (8.0 if hurt and threat else (2.0 if hurt else -4.0))
	return score


## An enemy hero on the map that could reach `at` next turn (its range and a throw).
func _enemy_near(engine: RulesEngine, s: GameState, at: Vector2i, owner: int) -> bool:
	for e: HeroState in s.heroes:
		if e.is_on_map() and s.team_of(e.owner) != s.team_of(owner) and Hex.distance(at, e.hex) <= engine.stat(s, e, "rng") + 4:
			return true
	return false


## What a player's energy in the stages is worth (a claimed stage is
## 30; energy in a stage still has to be held there, so a little less), plus the energy it has
## now when one of its heroes stands on an open stage, which goes in at the End phase unless a
## card spends it. That makes a card worth playing only when it does more than the energy would.
func _energy_value(engine: RulesEngine, s: GameState, p: PlayerState) -> float:
	var goal: float = maxf(float(s.settings.stage_goal), 1.0)
	var v: float = 0.0
	for st: StageState in s.stages:
		if not st.is_claimed():
			# What waits in a glass can still be lost with it.
			v += (st.progress_of(p.slot) + st.glass_energy_of(p.slot) * 0.8) / goal * 30.0 * HELD
	var open: Array[StageState] = []
	if p.energy > 0:
		# A stage its player may not claim this turn takes no energy then (NO_CLAIM, Conqueror's Haki).
		for st: StageState in engine.energy_stages(s, p.slot):
			if not engine._claim_blocked(s, p.slot, st):
				open.append(st)
	if not open.is_empty():
		v += p.energy / goal * 30.0 * BANKED
		# The shared ring: what of that energy would take the other side's places is worth those too.
		var most: int = 0
		for st: StageState in open:
			var theirs: int = 0
			for slot: int in st.progress:
				if s.team_of(slot) != p.team:
					theirs += st.progress[slot]
			most = maxi(most, clampi(p.energy - engine.ring_free(s, st), 0, theirs))
		v += most / goal * 30.0 * HELD
	return v


## The state after `m`, or null when the engine refuses it. The others' mines the player has not seen are left out:
## the bot sits by the full state, but tries its moves knowing no more than a player would.
func _try(engine: RulesEngine, s: GameState, m: Move) -> GameState:
	var trial: GameState = GameState.from_dict(s.to_dict())
	var sees: bool = engine.sees_mines(s, m.player)
	trial.mines = trial.mines.filter(func(x: Dictionary) -> bool: return sees or RulesEngine.mine_known(x, m.player))
	trial.hidden = trial.hidden.filter(func(x: Dictionary) -> bool: return JsonUtil.as_int(x.get("owner", -1), -1) == m.player)
	return trial if engine.apply(trial, m).is_empty() else null


## The state after a card or ability once the choices it asks of `slot` are answered (the first option each):
## a card that asks where to put a companion is worth what the companion is, not a card gone from the hand
## (2026-11-22: the bot never played one). Null when the engine refuses it.
func _try_through(engine: RulesEngine, s: GameState, m: Move, slot: int) -> GameState:
	var trial: GameState = _try(engine, s, m)
	for _i: int in 4:
		if trial == null or trial.pending.is_empty():
			break
		var d: Dictionary = trial.pending[0]
		if str(d.get("type", "")) != FxRuntime.DECISION_CHOOSE:
			break
		var options: Array = _answers(engine, s, d)
		if options.is_empty():
			break
		var by_index: bool = str(d.get("kind", "")) == "option"
		var who: int = JsonUtil.as_int(d.get("player", -1), -1)
		var value: Variant = 0 if by_index else options[0]
		# The opponent answers too (Soul Pocus: "Your Opponent chooses"): the answer worst for the bot.
		if who != slot and options.size() <= 6:
			var worst: float = INF
			for i: int in options.size():
				var v: Variant = i if by_index else options[i]
				var t2: GameState = GameState.from_dict(trial.to_dict())
				if engine.apply(t2, Move.make(Move.CHOOSE, who, {"value": v})).is_empty():
					var e2: float = evaluate(engine, t2, slot)
					if e2 < worst:
						worst = e2
						value = v
			if not engine.apply(trial, Move.make(Move.CHOOSE, who, {"value": value})).is_empty():
				break
			continue
		if not engine.apply(trial, Move.make(Move.CHOOSE, slot, {"value": value})).is_empty():
			break
	return trial


## The answers worth trying: the options, and for several cards at once the cheapest ones, as few as it takes first,
## then one more each time.
func _answers(engine: RulesEngine, _s: GameState, d: Dictionary) -> Array:
	var options: Array = JsonUtil.as_array(d.get("options", []))
	if str(d.get("kind", "")) == "hexes":
		return _hex_answers(options, JsonUtil.as_int(d.get("max", options.size())))
	if str(d.get("kind", "")) != "cards":
		return options
	var by_worth: Array = options.duplicate()
	by_worth.sort_custom(func(a: Variant, b: Variant) -> bool: return _worth(engine, str(a)) < _worth(engine, str(b)))
	var out: Array = []
	for n: int in range(JsonUtil.as_int(d.get("min", 0)), JsonUtil.as_int(d.get("max", options.size())) + 1):
		out.append(by_worth.slice(0, n))
	return out


## For "up to so many connected spaces": from a few of them, as many as there may be, each next to one before it.
func _hex_answers(options: Array, most: int) -> Array:
	var free: Array[Vector2i] = []
	for o: Variant in options:
		free.append(JsonUtil.as_hex(o))
	var out: Array = []
	for i: int in range(0, free.size(), maxi(1, free.size() / 6)):
		var line: Array[Vector2i] = [free[i]]
		for at: int in most:
			if at >= line.size() or line.size() >= most:
				break
			for n: Vector2i in Hex.neighbors(line[at]):
				if line.size() < most and free.has(n) and not line.has(n):
					line.append(n)
		out.append(line.map(func(a: Vector2i) -> Array: return Hex.to_json(a)))
	return out


# =====================================================================================
# Decisions
# =====================================================================================

## Easy plants any mine it may, under any core. Hard weighs core and kind (_mine_value) and takes one of its best
## few by chance, or whoever plays it often would know where its mines lie.
func _plant(engine: RulesEngine, s: GameState, slot: int) -> Move:
	var options: Array[Dictionary] = engine.mine_choices(s, slot)
	if options.is_empty():
		return null
	if not hard():
		return Move.make(Move.PLANT_MINE, slot, options[rng.randi_range(0, options.size() - 1)].duplicate())
	var worth: Dictionary[Dictionary, float] = {}
	for o: Dictionary in options:
		worth[o] = _mine_value(engine, s, slot, str(o["core"]), str(o["kind"]))
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return worth[a] > worth[b])
	return Move.make(Move.PLANT_MINE, slot, options[rng.randi_range(0, mini(4, options.size() - 1))].duplicate())


## How good a mine of `kind` under core `cid` is: the sooner the other side gets there, and the later its own
## heroes do, the better; then what the place gives the kind.
func _mine_value(engine: RulesEngine, s: GameState, slot: int, cid: String, kind: String) -> float:
	var at: Vector2i = s.core(cid).hex
	var team: int = s.team_of(slot)
	var ours: float = 99.0
	var theirs: float = 99.0
	var weak: bool = false
	for h: HeroState in s.heroes:
		if h.is_ko():
			continue
		var way: float = _way_to(s, h, at)
		if s.team_of(h.owner) == team:
			ours = minf(ours, way)
		else:
			theirs = minf(theirs, way)
			weak = weak or (h.hp <= MatchSettings.MINE_DAMAGE and way <= 8.0)
	var v: float = clampf(ours - theirs, -8.0, 8.0) - theirs * 0.5
	# By the edge a push is a ring-out; by an open stage a large mine clears it.
	var edge: bool = Hex.ring(at, MatchSettings.MINE_PUSH).any(func(a: Vector2i) -> bool: return not s.map().contains(a))
	var stage: bool = s.stages.any(func(st: StageState) -> bool: return st.placed and not st.is_claimed() and Hex.distance(st.center, at) <= MatchSettings.MINE_REACH + 1)
	match kind:
		"spikes":
			v += 2.0 + (2.0 if weak else 0.0)
		"bomb":
			v += 2.5 + (1.0 if stage else 0.0) + (2.0 if weak else 0.0)
		"blast":
			v += 1.5 + (2.5 if edge else 0.0) + (1.0 if stage else 0.0)
		"spring":
			v += 1.0 + (1.5 if edge else 0.0)
		"gulp":
			v += 1.0
	return v


## How far hero `h` is from hex `at`: from where it lies, or from its side of the table when it is not on it yet.
func _way_to(s: GameState, h: HeroState, at: Vector2i) -> float:
	if h.is_on_map():
		return float(Hex.distance(h.hex, at))
	var row: int = s.row_of(at)
	return float(s.settings.map_size - 1 - row if s.team_of(h.owner) == 0 else row) + 1.0


## What the mines this hero's player knows of under core `c` take off a throw that picks it up. Easy forgets them.
func _known_mines(engine: RulesEngine, s: GameState, h: HeroState, c: CoreState) -> float:
	var v: float = 0.0
	if not hard():
		return v
	for m: Dictionary in engine.mines_under(s, c.id):
		if not RulesEngine.mine_known(m, h.owner) and not engine.sees_mines(s, h.owner):
			continue
		var kind: String = str(m.get("kind", ""))
		var cost: float = MINE_COST.get(kind, 0.0)
		if kind in ["spikes", "bomb"] and h.hp <= MatchSettings.MINE_DAMAGE:
			cost = -RING_OUT * 0.6
		v = maxf(v, cost)
	return v


func _decide(engine: RulesEngine, s: GameState, slot: int, d: Dictionary) -> Move:
	match str(d.get("type", "")):
		RulesEngine.DECISION_PLANT_MINE:
			return _plant(engine, s, slot)
		RulesEngine.DECISION_ROLL_OFFER:
			# Another throw for a ball that stopped nowhere: on no stage, with no enemy in reach.
			for cid: String in JsonUtil.as_strings(d.get("cores", [])):
				var thrown: HeroState = s.hero(str(d.get("hero", "")))
				if thrown != null and thrown.is_on_map() and s.stage_at(thrown.hex) == null \
						and not s.heroes.any(func(e: HeroState) -> bool: return s.team_of(e.owner) != s.team_of(slot) and e.is_on_map() and engine.in_range(s, thrown, e)):
					return Move.make(Move.SPEND_CORE, slot, {"hero": thrown.id, "core": cid})
			# Hard tries each offered option and keeps one that helps; Easy lets them be.
			if hard():
				var options: Array[Move] = []
				for key: String in JsonUtil.as_strings(d.get("abilities", [])):
					var parts: PackedStringArray = key.split("|")
					if parts.size() == 3:
						options.append(Move.make(Move.USE_ABILITY, slot, {"hero": parts[0], "card": parts[1], "index": parts[2].to_int()}))
				for cid: String in JsonUtil.as_strings(d.get("cards", [])):
					options.append(Move.make(Move.PLAY_CARD, slot, {"card": cid}))
				var base: float = evaluate(engine, s, slot)
				var best: Move = null
				var best_v: float = base
				for m: Move in options:
					var after: GameState = _try(engine, s, m)
					if after != null and evaluate(engine, after, slot) > best_v + 0.5:
						best_v = evaluate(engine, after, slot)
						best = m
				if best != null:
					return best
			return Move.make(Move.PASS, slot)
		RulesEngine.DECISION_COMBO:
			var combos: Array = JsonUtil.as_array(d.get("combos", []))
			if combos.is_empty():
				return Move.make(Move.PASS, slot)
			# Easy takes the first combo: it is the stronger play by design. Hard pays only when it is worth it
			# (Marko 2026-11-11): each combo against playing the two cards as they are, the battle's Power gap and
			# the energy (which under energy claims would go into a stage) both counted by evaluate.
			if not hard():
				return Move.make(Move.CHOOSE, slot, {"value": str(JsonUtil.as_dict(combos[0]).get("id", ""))})
			var best: Move = Move.make(Move.PASS, slot)
			var plain: GameState = _try(engine, s, best)
			var best_v: float = evaluate(engine, plain, slot) if plain != null else -INF
			for c: Variant in combos:
				var m: Move = Move.make(Move.CHOOSE, slot, {"value": str(JsonUtil.as_dict(c).get("id", ""))})
				var after: GameState = _try(engine, s, m)
				if after != null and evaluate(engine, after, slot) > best_v:
					best_v = evaluate(engine, after, slot)
					best = m
			return best
		RulesEngine.DECISION_STOP:
			# An opponent's card would move a hero near the one its card guards: pay when the table looks better
			# without that card's effect than with it.
			var stop: Move = Move.make(Move.CHOOSE, slot, {"value": true})
			var stopped: GameState = _try(engine, s, stop)
			var through: GameState = _try(engine, s, Move.make(Move.PASS, slot))
			if stopped != null and (through == null or evaluate(engine, stopped, slot) > evaluate(engine, through, slot)):
				return stop
			return Move.make(Move.PASS, slot)
		RulesEngine.DECISION_RING_OUT:
			return _ring_out_answer(engine, s, slot, d)
		RulesEngine.DECISION_DAMAGE:
			return _damage_split(engine, s, slot, d)
		RulesEngine.DECISION_STAGE_ENERGY:
			return _energy_split(engine, s, slot, d)
		RulesEngine.DECISION_DROP_CORE:
			# The core that falls off the side it beat: the one that would hurt it most. Easy takes any.
			var fall: Array = JsonUtil.as_array(d.get("options", []))
			if fall.is_empty():
				return null
			if hard():
				var worst: Callable = func(id: Variant) -> int:
					var k: CoreState = s.core(str(id))
					return 0 if k == null or k.is_bochet() else 1 + ["dmg", "pwr", "kb", "en"].find(k.kind)
				fall = fall.duplicate()
				fall.sort_custom(func(a: Variant, b: Variant) -> bool: return JsonUtil.as_int(worst.call(a)) < JsonUtil.as_int(worst.call(b)))
				return Move.make(Move.CHOOSE, slot, {"value": fall[0]})
			return Move.make(Move.CHOOSE, slot, {"value": fall[rng.randi_range(0, fall.size() - 1)]})
		RulesEngine.DECISION_RETURN_CORE:
			var c: CoreState = s.core(str(d.get("core", "")))
			var cells: Array[Vector2i] = s.map().cells()
			var start: int = rng.randi_range(0, cells.size() - 1)
			for i: int in cells.size():
				var a: Vector2i = cells[(start + i) % cells.size()]
				if engine.core_return_error(s, c, a).is_empty():
					return Move.make(Move.RETURN_CORE, slot, {"core": c.id, "hex": Hex.to_json(a)})
		FxRuntime.DECISION_CHOOSE:
			var options: Array = _answers(engine, s, d)
			if options.is_empty():
				return null
			if d.has("hit"):
				return Move.make(Move.CHOOSE, slot, {"value": _melt_for_ko(engine, s, d)})
			var by_index: bool = str(d.get("kind", "")) == "option"
			var moves: Array[Move] = []
			for i: int in options.size():
				moves.append(Move.make(Move.CHOOSE, slot, {"value": i if by_index else options[i]}))
			if hard():
				return _best(engine, s, slot, moves)
			return moves[rng.randi_range(0, moves.size() - 1)]
	return null


## Points: a hero of the bot's was rung out. It lets the point go unless that point would lose it the match, or it
## holds more cards than it will get to play (Hard: the cheapest cards go, and only when the table looks better so).
func _ring_out_answer(engine: RulesEngine, s: GameState, slot: int, d: Dictionary) -> Move:
	var keep: Move = Move.make(Move.CHOOSE, slot, {"value": []})
	if not engine.ring_out_can_pay(s, d):
		return keep
	var hand: Array = Array(s.player(slot).hand)
	hand.sort_custom(func(a: String, b: String) -> bool: return _worth(engine, a) < _worth(engine, b))
	var pay: Move = Move.make(Move.CHOOSE, slot, {"value": hand.slice(0, JsonUtil.as_int(d.get("cards", 0)))})
	var their: int = JsonUtil.as_int(d.get("team", -1), -1)
	if s.points_of(their) + MatchSettings.POINTS_RING_OUT >= s.settings.points_to_win and s.points_of(their) >= s.points_of(s.team_of(slot)):
		return pay
	if not hard():
		return keep
	var paid: GameState = _try(engine, s, pay)
	var let_go: GameState = _try(engine, s, keep)
	if paid != null and (let_go == null or evaluate(engine, paid, slot) > evaluate(engine, let_go, slot)):
		return pay
	return keep


## Cards put away for DMG before a won hit: only when that knocks out whoever the loser puts the hit on, with as many
## cards from the hand as they can pay, and no more cards than it takes. The option to pick (0: done).
func _melt_for_ko(engine: RulesEngine, s: GameState, d: Dictionary) -> int:
	var hit: int = JsonUtil.as_int(d.get("hit", 0))
	var adds: Array = JsonUtil.as_array(d.get("adds", []))
	var me: HeroState = s.hero(str(JsonUtil.as_dict(JsonUtil.as_dict(d.get("resume", {})).get("ctx", {})).get("hero", "")))
	if me == null:
		return 0
	var knocks_out: Callable = func(amount: int) -> bool:
		var any: bool = false
		for id: String in JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])):
			var l: HeroState = s.hero(id)
			if l == null or s.same_team(l, me) or not l.is_on_map() or l.has_status("flee") or not engine.in_range(s, me, l):
				continue
			any = true
			var least: int = amount if engine.fx.full_hit(s, me) else RulesEngine.hero_share(amount)
			if maxi(least, amount - s.player(l.owner).hand.size()) < l.hp:
				return false
		return any
	if knocks_out.call(hit):
		return 0
	var best: int = 0
	var most: int = hit
	for i: int in adds.size():
		most += maxi(JsonUtil.as_int(adds[i]), 0)
		if JsonUtil.as_int(adds[i]) > (JsonUtil.as_int(adds[best - 1]) if best > 0 else 0):
			best = i + 1
	return best if knocks_out.call(most) else 0


## A lost battle's hit (GDD 10, 2026-11-02): at least half lands on a hero, the rest may be cards
## from the hand, one per DMG. The hero takes it while it can afford to; cards go instead when
## the hero would fall or be left low, and the least useful cards go first. Each extra card is
## weighed against the HP it saves: an HP is worth more the fewer are left, a card less when it
## cannot be played (no living hero of its colour) or the hand is full. Hard also picks the hero
## by trying the hit on each (Easy: the one with the most HP).
func _damage_split(engine: RulesEngine, s: GameState, slot: int, d: Dictionary) -> Move:
	var amount: int = JsonUtil.as_int(d.get("amount", 0))
	var min_hero: int = JsonUtil.as_int(d.get("min_hero", RulesEngine.hero_share(amount)))
	var targets: PackedStringArray = JsonUtil.as_strings(d.get("targets", []))
	var p: PlayerState = s.player(slot)
	var target: String = targets[0] if not targets.is_empty() else ""
	if targets.size() > 1:
		if hard():
			var options: Array[Move] = []
			for id: String in targets:
				options.append(Move.make(Move.DAMAGE_TO, slot, {"target": id}))
			target = _best(engine, s, slot, options).str_arg("target")
		else:
			for id: String in targets:
				var h: HeroState = s.hero(id)
				var t: HeroState = s.hero(target)
				if h != null and (t == null or h.hp > t.hp):
					target = id
	var hero: HeroState = s.hero(target)
	var spare: int = mini(amount - min_hero, p.hand.size())
	if hero == null or spare <= 0:
		return Move.make(Move.DAMAGE_TO, slot, {"target": target})
	# The hand, least useful card first.
	var ranked: Array = Array(p.hand)
	var worth: Dictionary = {}
	for cid: String in p.hand:
		worth[cid] = _card_worth(engine, s, slot, cid)
	ranked.sort_custom(func(a: String, b: String) -> bool: return JsonUtil.as_float(worth[a]) < JsonUtil.as_float(worth[b]))
	# Each plan: k cards and amount - k on the hero; the cheapest in HP worth plus card worth wins.
	var best_k: int = 0
	var best_cost: float = INF
	var cards_cost: float = 0.0
	for k: int in spare + 1:
		if k > 0:
			cards_cost += JsonUtil.as_float(worth[ranked[k - 1]])
		var cost: float = _hp_cost(hero.hp, amount - k) + cards_cost
		if cost < best_cost - 0.001:
			best_cost = cost
			best_k = k
	var picked: Array = ranked.slice(0, best_k)
	return Move.make(Move.DAMAGE_TO, slot, {"target": target, "cards": picked})


## The End phase split of the energy left (both levels): a stage the energy finishes first
## (the one that needs the least), then everything into one stage rather than a little into each:
## the one with the most already in it, the safer one on a tie (fewer enemies close enough to
## hit the hero off it next turn).
func _energy_split(engine: RulesEngine, s: GameState, slot: int, d: Dictionary) -> Move:
	var energy: int = JsonUtil.as_int(d.get("energy", 0))
	var goal: int = JsonUtil.as_int(d.get("goal", s.settings.stage_goal))
	var open: Array[StageState] = []
	for id: String in JsonUtil.as_strings(d.get("stages", [])):
		var st: StageState = s.stage(id)
		if st != null:
			open.append(st)
	var split: Dictionary = {}
	if open.is_empty():
		return Move.make(Move.STAGE_ENERGY, slot, {"split": split})
	var left: int = energy
	var need: Dictionary = {}
	for st: StageState in open:
		need[st.id] = maxi(goal - st.progress_of(slot), 0)
		split[st.id] = 0
	# Finish what can be finished, cheapest first.
	var finishable: Array[StageState] = open.filter(func(st: StageState) -> bool: return JsonUtil.as_int(need[st.id]) > 0)
	finishable.sort_custom(func(a: StageState, b: StageState) -> bool: return JsonUtil.as_int(need[a.id]) < JsonUtil.as_int(need[b.id]))
	for st: StageState in finishable:
		var n: int = JsonUtil.as_int(need[st.id])
		if n <= left:
			split[st.id] = n
			need[st.id] = 0
			left -= n
	# The rest into one stage.
	if left > 0:
		var best: StageState = null
		var best_v: float = -INF
		for st: StageState in open:
			if JsonUtil.as_int(need[st.id]) <= 0:
				continue
			var v: float = st.progress_of(slot) + JsonUtil.as_int(split[st.id]) - _stage_danger(engine, s, slot, st) * 2.0
			if v > best_v:
				best_v = v
				best = st
		if best == null:
			best = open[0]
		split[best.id] = JsonUtil.as_int(split[best.id]) + left
	for k: Variant in split.keys():
		if JsonUtil.as_int(split[k]) == 0:
			split.erase(k)
	return Move.make(Move.STAGE_ENERGY, slot, {"split": split})


## Enemies on the map that could reach `slot`'s heroes on `st` next turn (their range and a throw).
func _stage_danger(engine: RulesEngine, s: GameState, slot: int, st: StageState) -> int:
	var n: int = 0
	for e: HeroState in s.heroes:
		if not e.is_on_map() or s.team_of(e.owner) == s.team_of(slot):
			continue
		if Hex.distance(e.hex, st.center) <= engine.stat(s, e, "rng") + 5:
			n += 1
	return n


## What `dmg` on a hero with `hp` costs the bot: a KO is a disaster, the last HP are dear, the
## first ones cheap (one HP is about one card when the hero is healthy).
func _hp_cost(hp: int, dmg: int) -> float:
	if dmg <= 0:
		return 0.0
	if dmg >= hp:
		return 40.0
	var cost: float = 0.0
	for i: int in dmg:
		var at: int = hp - i
		cost += 3.0 if at <= 3 else (1.8 if at <= 6 else 1.0)
	return cost


## How much the bot minds losing `cid` from its hand, in HP: nothing for a card no living hero of
## its colour can play, less for a dear one or when the hand is full, more for a cheap one that
## will be played soon (Hard looks at the cost and the colour; Easy only at the colour).
func _card_worth(engine: RulesEngine, s: GameState, slot: int, cid: String) -> float:
	var c: CardDef = engine.catalog.get_card(cid)
	if c == null or not c.is_ready():
		return 0.2
	var playable: bool = c.color == "None"
	for h: HeroState in s.heroes_of(slot):
		if h.is_ko():
			continue
		var hc: CardDef = engine.catalog.get_card(h.card_id)
		if hc != null and (hc.color == c.color or c.has_bonus_for(hc.color)):
			playable = true
	if not playable:
		return 0.2
	if not hard():
		return 1.2
	var w: float = 1.4
	if c.cost >= 4:
		w -= 0.4
	elif c.cost <= 1:
		w += 0.3
	if s.player(slot).hand.size() >= 7:
		w -= 0.4
	return w


## The move whose resulting state evaluates best (refused moves are skipped).
func _best(engine: RulesEngine, s: GameState, slot: int, moves: Array[Move]) -> Move:
	var best: Move = null
	var best_v: float = -INF
	for m: Move in moves:
		var after: GameState = _try(engine, s, m)
		if after == null:
			continue
		var v: float = evaluate(engine, after, slot)
		if v > best_v:
			best_v = v
			best = m
	return best if best != null else moves[0]


func _keeps_hand(engine: RulesEngine, s: GameState, slot: int) -> bool:
	if not hard():
		return true
	# Hard sends back a hand with nothing to play in the first turns.
	var cheap: int = 0
	for cid: String in s.player(slot).hand:
		var c: CardDef = engine.catalog.get_card(cid)
		if c != null and c.cost <= 2 and c.is_ready():
			cheap += 1
	return cheap >= 2


## Setup: Easy puts things anywhere legal; Hard puts its stages on its own side of the middle
## and its cores as close to the middle as the rules allow (they are in the opponent's half).
func _place(engine: RulesEngine, s: GameState, slot: int) -> Move:
	var cells: Array[Vector2i] = s.map().cells()
	var team: int = s.team_of(slot)
	var n: int = s.settings.map_size
	var mine := func(a: Vector2i) -> float:
		var row: int = s.row_of(a)
		return float(row) if team == 0 else float(n - 1 - row)
	if s.phase == GameState.PHASE_SETUP_STAGES:
		for st: StageState in s.stages:
			if st.owner != slot or st.placed:
				continue
			var legal: Array[Vector2i] = []
			for a: Vector2i in cells:
				if engine.stage_placement_error(s, st, a).is_empty():
					legal.append(a)
			if legal.is_empty():
				return null
			if hard():
				legal.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return mine.call(a) > mine.call(b))
				return Move.make(Move.PLACE_STAGE, slot, {"stage": st.id, "hex": Hex.to_json(legal[rng.randi_range(0, mini(3, legal.size() - 1))])})
			return Move.make(Move.PLACE_STAGE, slot, {"stage": st.id, "hex": Hex.to_json(legal[rng.randi_range(0, legal.size() - 1)])})
		return null
	for c: CoreState in s.cores:
		if c.owner != slot or c.place != CoreState.UNPLACED:
			continue
		var legal: Array[Vector2i] = []
		for a: Vector2i in cells:
			if engine.core_placement_error(s, c, a).is_empty():
				legal.append(a)
		if legal.is_empty():
			return null
		if hard():
			legal.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return mine.call(a) > mine.call(b))
			return Move.make(Move.PLACE_CORE, slot, {"core": c.id, "hex": Hex.to_json(legal[rng.randi_range(0, mini(3, legal.size() - 1))])})
		return Move.make(Move.PLACE_CORE, slot, {"core": c.id, "hex": Hex.to_json(legal[rng.randi_range(0, legal.size() - 1)])})
	return null


## GDD 12: nearest to an enemy, most HP, the one on a stage; everyone has to enter the map first.
func _select(engine: RulesEngine, s: GameState, slot: int) -> Move:
	var options: Array[HeroState] = engine.selectable_heroes(s, slot)
	if options.is_empty():
		return Move.make(Move.SELECT, slot, {"hero": ""})
	var best: HeroState = options[0]
	var best_v: float = -INF
	for h: HeroState in options:
		var v: float = h.hp * 0.5
		if h.is_hidden():
			# Hidden in a companion: it stays in while it is hurt and an enemy is close; healthy, it comes out.
			var comp: CompanionState = s.shelter_of(h.id)
			var hurt: bool = h.hp * 2 <= engine.max_hp(s, h)
			v += -40.0 if hurt and comp != null and _enemy_near(engine, s, comp.hex, h.owner) else 8.0
		elif h.zone == HeroState.ZONE_STRIP:
			v += 20.0
		else:
			var st: StageState = s.stage_at(h.hex)
			if st != null and not st.is_claimed() and _enemies_on(s, st, h).is_empty():
				# It puts its energy into the stage whether it is picked or not, so another hero gets the move.
				v -= 15.0
			var e: HeroState = _nearest_enemy(s, h)
			if e != null:
				var gap: int = Hex.distance(h.hex, e.hex)
				if gap <= engine.stat(s, h, "rng") + 4:
					v += 10.0 if engine.stat(s, h, "pwr") >= engine.stat(s, e, "pwr") else -5.0
		if not hard():
			v += rng.randf_range(0.0, 15.0)
		if v > best_v:
			best_v = v
			best = h
	return Move.make(Move.SELECT, slot, {"hero": best.id})


## Stay to claim an open stage it stands on alone; otherwise roll.
func _wants_roll(engine: RulesEngine, s: GameState, h: HeroState) -> bool:
	# "Can't Roll next turn": it stays.
	if h.has_status("no_roll"):
		return false
	if h.zone != HeroState.ZONE_MAP:
		return true
	var st: StageState = s.stage_at(h.hex)
	if st == null or st.is_claimed():
		return true
	if not _enemies_on(s, st, h).is_empty():
		return true
	if hard():
		# Stay only if no stronger enemy can reach it this turn.
		for e: HeroState in s.heroes:
			if e.is_on_map() and not s.same_team(e, h) and engine.in_range(s, e, h) \
					and engine.stat(s, e, "pwr") > engine.stat(s, h, "pwr"):
				return true
	return false


func _enemies_on(s: GameState, st: StageState, h: HeroState) -> Array[HeroState]:
	var out: Array[HeroState] = []
	for o: HeroState in s.heroes_on_stage(st):
		if not s.same_team(o, h):
			out.append(o)
	return out


func _nearest_enemy(s: GameState, h: HeroState) -> HeroState:
	var best: HeroState = null
	for o: HeroState in s.heroes:
		if not o.is_on_map() or s.same_team(o, h):
			continue
		if best == null or (h.is_on_map() and Hex.distance(h.hex, o.hex) < Hex.distance(h.hex, best.hex)):
			best = o
	return best


# =====================================================================================
# Throwing: try many throws on the analytic model, keep the best, then aim with noise
# =====================================================================================

func _aim(engine: RulesEngine, s: GameState, h: HeroState, positions: Dictionary[String, Vector2],
		tuning: PhysicsTuning) -> Move:
	if not s.extra_ball.is_empty():
		return _aim_extra(s, h)
	var from: Vector2 = positions.get(h.id, s.map().to_world(h.hex))
	var wt: int = engine.weight(h)
	var full: float = tuning.full_power_hexes(wt) * tuning.hex_spacing()
	var targets: Array[Vector2] = _targets(s, h)
	var tries: int = 50 if hard() else 20
	# The ground in force (Ice, Mud, hills, wind): throws are previewed over it.
	var tm: TerrainMap = engine.terrain(s)
	# A hero that ignores terrain rolls as on plain ground, hills aside.
	var flat: bool = engine.ignores_terrain(s, h)
	# At half speed its throws go half as far.
	var pace: float = engine.pace(s, h)
	var m: HexMap = s.map()
	var best_dir := Vector2(0, -1 if s.team_of(h.owner) == 0 else 1)
	var best_power: float = 0.5
	var best_v: float = -INF
	for _i: int in tries:
		var dir: Vector2
		var dist: float
		var aimed: bool = not targets.is_empty() and rng.randf() < 0.75
		if aimed:
			var t: Vector2 = targets[rng.randi_range(0, targets.size() - 1)]
			dir = (t - from).normalized()
			dist = from.distance_to(t) * rng.randf_range(0.8, 1.1)
		else:
			dir = Vector2.from_angle(rng.randf_range(0.0, TAU))
			dist = full * rng.randf_range(0.15, 1.0)
		var power: float = clampf(dist / full, 0.05, 1.0)
		var path: PackedVector2Array = TerrainPhysics.roll_path(tm, m, tuning, wt, from, dir, power, 1.0 / 60.0, flat, pace)
		if aimed and hard() and not tm.is_empty():
			# Mud stops short, Ice and a tailwind carry on: Hard corrects the power to the target
			# (on plain ground the distance grows with the power, so a ratio is close enough).
			for _k: int in 2:
				var went: float = from.distance_to(path[path.size() - 1])
				if went < 0.05 or absf(went - dist) < 0.3:
					break
				power = clampf(power * dist / went, 0.05, 1.0)
				path = TerrainPhysics.roll_path(tm, m, tuning, wt, from, dir, power, 1.0 / 60.0, flat, pace)
		var v: float = _score_path(engine, s, h, path)
		if v > best_v:
			best_v = v
			best_dir = dir
			best_power = power
	# A card that leaps in place of the throw, where it sends opponents flying.
	var leap: Dictionary = _best_leap(engine, s, h)
	if not leap.is_empty() and JsonUtil.as_float(leap["value"]) >= best_v:
		return Move.make(Move.AIM, h.owner, {"leap": leap["hex"], "card": leap["card"]})
	# A walk in place of the throw (Knight Armor): it lands exactly where it is aimed, picks up no cores and cannot
	# ring out, so it wins over a throw scored no better than it plus what the throw's luck is worth.
	var walk: Variant = _best_walk(engine, s, h)
	if walk != null:
		var to: Vector2i = walk
		if _walk_value(engine, s, h, to) + WALK_SURE >= best_v:
			return Move.make(Move.AIM, h.owner, {"walk": Hex.to_json(to)})
	# The hand is never perfect: Easy misses more.
	var spread: float = 0.04 if hard() else 0.15
	var dir_out: Vector2 = best_dir.rotated(rng.randf_range(-spread, spread))
	var power_out: float = clampf(best_power * rng.randf_range(1.0 - spread, 1.0 + spread), 0.05, 1.0)
	return Move.make(Move.AIM, h.owner, {"dir": [dir_out.x, dir_out.y], "power": power_out})


## The extra ball takes no cores and wins no ground: it goes as hard as it can at the nearest opponent.
func _aim_extra(s: GameState, h: HeroState) -> Move:
	var from: Vector2 = s.map().to_world(h.hex)
	var at: HeroState = _nearest_enemy(s, h)
	var dir := Vector2(0, -1 if s.team_of(h.owner) == 0 else 1)
	if at != null:
		dir = (s.map().to_world(at.hex) - from).normalized()
	var spread: float = 0.04 if hard() else 0.15
	dir = dir.rotated(rng.randf_range(-spread, spread))
	return Move.make(Move.AIM, h.owner, {"dir": [dir.x, dir.y], "power": 1.0})


## The leap worth most (RulesEngine.leap_options): {"hex", "card", "value"}, its energy taken off; empty when none of
## them knocks an opponent back.
func _best_leap(engine: RulesEngine, s: GameState, h: HeroState) -> Dictionary:
	var best: Dictionary = {}
	var best_v: float = -INF
	for o: Dictionary in engine.leap_options(s, h.owner):
		var card: CardDef = engine.catalog.get_card(str(o["card"]))
		var price: float = engine.card_cost(s, s.player(h.owner), card, h) * LEAP_ENERGY
		for x: Variant in JsonUtil.as_array(o["hexes"]):
			var a: Vector2i = JsonUtil.as_hex(x)
			var hits: float = _leap_hits(s, h, a, JsonUtil.as_int(o["kb"], 0), JsonUtil.as_int(o.get("dmg", 0), 0))
			if hits <= 0.0:
				continue
			var v: float = _walk_value(engine, s, h, a) + hits - price
			if v > best_v:
				best_v = v
				best = {"hex": x, "card": o["card"], "value": v}
	return best


## What hero `h` landing on `a` does to those beside it, who take `dmg` and fly `kb` hexes away.
func _leap_hits(s: GameState, h: HeroState, a: Vector2i, kb: int, dmg: int = 0) -> float:
	var out: float = 0.0
	for o: HeroState in s.heroes:
		if o == h or not o.is_on_map() or o.is_hidden() or Hex.distance(o.hex, a) - (1 if o.big else 0) - (1 if h.big else 0) > 1:
			continue
		var over: bool = not s.map().contains(o.hex + Hex.DIRECTIONS[Hex.direction_towards(a, o.hex)] * kb)
		out += (LEAP_OUT if over or dmg >= o.hp else LEAP_HIT + dmg * LEAP_DMG) * (-1.0 if s.same_team(o, h) else 1.0)
	return out


## The best hex the hero may walk to instead of being thrown (RulesEngine.walk_options), or null without a walk.
func _best_walk(engine: RulesEngine, s: GameState, h: HeroState) -> Variant:
	var best: Variant = null
	var best_v: float = -INF
	for a: Vector2i in engine.walk_options(s, h.owner):
		var v: float = _walk_value(engine, s, h, a)
		if v > best_v:
			best_v = v
			best = a
	return best


## How good it is to end a walk on `a`: scored as a throw that stops there, with no cores picked on the way.
func _walk_value(engine: RulesEngine, s: GameState, h: HeroState, a: Vector2i) -> float:
	return _score_path(engine, s, h, PackedVector2Array([s.map().to_world(a)]), false)


## Places worth throwing towards: enemies (stopping short by the hero's range), open stages, cores.
func _targets(s: GameState, h: HeroState) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for e: HeroState in s.heroes:
		if e.is_on_map() and not s.same_team(e, h):
			out.append(s.map().to_world(e.hex))
	for st: StageState in s.stages:
		if st.placed and not st.is_claimed():
			out.append(s.map().to_world(st.center))
	for c: CoreState in s.cores:
		if c.place == CoreState.ON_FIELD:
			out.append(s.map().to_world(c.hex))
	return out


## How good a throw is that rolls along `path` (TerrainPhysics.roll_path: terrain counted,
## other balls not): ring-out, cores picked on the way, where it stops.
func _score_path(engine: RulesEngine, s: GameState, h: HeroState, path: PackedVector2Array, picks: bool = true) -> float:
	var m: HexMap = s.map()
	var entered: bool = m.contains(m.from_world(path[0]))
	var picked: int = 0
	var free_slots: int = s.settings.core_cap() - h.cores.size()
	var mined: float = 0.0
	var seen := {}
	for p: Vector2 in path:
		var a: Vector2i = m.from_world(p)
		if m.contains(a):
			entered = true
			var c: CoreState = s.core_at(a)
			if picks and c != null and not seen.has(c.id) and picked < free_slots:
				seen[c.id] = true
				picked += 1
				mined += _known_mines(engine, s, h, c)
		elif entered:
			return RING_OUT
	var end: Vector2i = m.from_world(path[path.size() - 1])
	if not m.contains(end):
		# Still on its strip: a wasted throw, but not a ring-out.
		return -30.0
	var v: float = picked * 8.0 - mined
	if s.hero_at(end, h) != null:
		v -= 5.0
	var st: StageState = s.stage_at(end)
	if st != null and not st.is_claimed():
		v += 25.0 if not st.revealed else 20.0
		var goal: float = maxf(float(s.settings.stage_goal), 1.0)
		v += (st.progress_of(h.owner) + st.glass_energy_of(h.owner)) / goal * 15.0
		for o: HeroState in s.heroes_on_stage(st):
			if o == h:
				continue
			if s.same_team(o, h):
				# Two heroes on one stage put in no more energy than one.
				v -= 10.0
			else:
				# Standing on it stops the other side's energy going in.
				v += st.progress_of(o.owner) / goal * 15.0
		# The shared ring: the other side's places there can be taken.
		var theirs: int = 0
		for slot: int in st.progress:
			if s.team_of(slot) != s.team_of(h.owner):
				theirs += st.progress[slot]
		v += theirs / goal * 10.0
	var my_rng: int = engine.stat(s, h, "rng")
	var my_pwr: int = engine.stat(s, h, "pwr")
	var near: int = 999
	for e: HeroState in s.heroes:
		if not e.is_on_map() or s.same_team(e, h):
			continue
		var gap: int = Hex.distance(end, e.hex) - (1 if h.big else 0) - (1 if e.big else 0)
		near = mini(near, gap)
		var e_pwr: int = engine.stat(s, e, "pwr")
		if gap <= my_rng:
			v += 15.0 if my_pwr >= e_pwr else -8.0
		if gap <= engine.stat(s, e, "rng") and e_pwr > my_pwr:
			v -= 12.0
	# Otherwise move towards the action rather than away from it.
	if near < 999:
		v -= near * 0.3
	return v


# =====================================================================================
# Cards and abilities
# =====================================================================================

## The moves that play `cid`: one, or one per answer when the engine asks who takes an Equipment handed on
## (EQUIP_OTHER), which Assist goes for a new one, or what is traded in for a cheaper card (TRADE_IN).
func _play_moves(engine: RulesEngine, s: GameState, slot: int, cid: String) -> Array[Move]:
	var out: Array[Move] = []
	var copy: GameState = GameState.from_dict(s.to_dict())
	var err: String = engine.apply(copy, Move.make(Move.PLAY_CARD, slot, {"card": cid}))
	for head: String in ["say who takes it: ", "choose an assist to replace: ", "say what to trade: "]:
		if err.begins_with(head):
			var key: String = "trade" if head.contains("trade") else ("wearer" if head.begins_with("say") else "replace")
			for id: String in err.trim_prefix(head).split(", ", false):
				out.append(Move.make(Move.PLAY_CARD, slot, {"card": cid, key: id}))
			return out
	out.append(Move.make(Move.PLAY_CARD, slot, {"card": cid}))
	# Rounds of a gun: all of them at once as well.
	var many: int = s.player(slot).tokens.count(cid)
	if many > 1 and engine.salvo_error(s, slot, cid, many).is_empty():
		out.append(Move.make(Move.PLAY_CARD, slot, {"card": cid, "count": many}))
	return out


func _card_round(engine: RulesEngine, s: GameState, slot: int) -> Move:
	if s.round_over or s.to_act != slot or s.awaiting_roll:
		return null
	if s.phase == GameState.PHASE_ROLL and not s.rolled:
		return null
	var options: Array[Move] = []
	var cheaper: Dictionary[Move, float] = {}
	var seen := {}
	for cid: String in s.player(slot).playable_cards():
		if seen.has(cid):
			continue
		seen[cid] = true
		options.append_array(_play_moves(engine, s, slot, cid))
	for a: Dictionary in engine.fx.usable_abilities(s, slot):
		var use: Move = Move.make(Move.USE_ABILITY, slot, {"hero": a["hero"], "card": a["card"], "index": a["index"]})
		options.append(use)
		var ability: FxEffect = a["effect"]
		if engine.fx.only_a_discount(ability):
			cheaper[use] = _cheaper_play(engine, s, slot, use)
	for o: Dictionary in engine.table_combo_options(s, slot):
		options.append(Move.make(Move.TABLE_COMBO, slot, {"combo": o["combo"], "hero": o["hero"]}))
	var extra: Dictionary[Move, float] = _core_moves(engine, s, slot)
	options.append_array(extra.keys())
	extra.merge(cheaper)
	var now: float = evaluate(engine, s, slot)
	if hard():
		var best: Move = null
		var best_gain: float = 0.5
		for m: Move in options:
			var after: GameState = _try_through(engine, s, m, slot)
			if after == null or _reckless(engine, s, after, slot):
				continue
			var gain: float = evaluate(engine, after, slot) - now + extra.get(m, 0.0)
			if gain > best_gain:
				best_gain = gain
				best = m
		return best if best != null else Move.make(Move.PASS, slot)
	# Easy: the first thing in hand that helps right away.
	for m: Move in options:
		var after: GameState = _try_through(engine, s, m, slot)
		if after != null and not _reckless(engine, s, after, slot) and evaluate(engine, after, slot) + extra.get(m, 0.0) > now:
			return m
	return Move.make(Move.PASS, slot)


## An ability that makes the next card cheaper is worth what the best card played after it adds.
func _cheaper_play(engine: RulesEngine, s: GameState, slot: int, use: Move) -> float:
	var after: GameState = _try_through(engine, s, use, slot)
	if after == null:
		return 0.0
	# A core that came off waits to be put back on the table: wherever that is, the card is as cheap.
	after.pending = after.pending.filter(func(d: Dictionary) -> bool: return str(d.get("type", "")) != RulesEngine.DECISION_RETURN_CORE)
	if not after.pending.is_empty():
		return 0.0
	after.to_act = slot
	after.round_over = false
	var now: float = evaluate(engine, after, slot)
	var best: float = 0.0
	var seen := {}
	for cid: String in after.player(slot).playable_cards():
		if seen.has(cid):
			continue
		seen[cid] = true
		for m: Move in _play_moves(engine, after, slot, cid):
			var then: GameState = _try_through(engine, after, m, slot)
			if then != null and not _reckless(engine, after, then, slot):
				best = maxf(best, evaluate(engine, then, slot) - now)
	return best


## The cores it may spend now (GDD 10a), each with what spending it is worth beyond what evaluate sees: a wave or a
## giant ball only shows once the balls have moved.
func _core_moves(engine: RulesEngine, s: GameState, slot: int) -> Dictionary[Move, float]:
	var out: Dictionary[Move, float] = {}
	var team: int = s.team_of(slot)
	for o: Dictionary in engine.spendable_cores(s, slot):
		var h: HeroState = s.hero(str(o["hero"]))
		var data: Dictionary = {"hero": o["hero"], "core": o["core"]}
		match str(o["kind"]):
			"wave":
				var hit: int = 0
				for e: HeroState in s.heroes:
					if e != h and e.is_on_map() and Hex.distance(e.hex, h.hex) <= MatchSettings.WAVE_REACH:
						hit += 1 if s.team_of(e.owner) != team else -1
				if hit > 0:
					out[Move.make(Move.SPEND_CORE, slot, data)] = 5.0 + 3.0 * hit
			"giant":
				out[Move.make(Move.SPEND_CORE, slot, data)] = 6.0
			"hand":
				# An enemy off its stage, as far as the hand can.
				var spots: Dictionary = engine.hand_options(s, h)
				for id: String in spots:
					var e: HeroState = s.hero(id)
					var on: StageState = s.stage_at(e.hex)
					if s.team_of(e.owner) == team or on == null:
						continue
					var far: Variant = null
					for a: Variant in JsonUtil.as_array(spots[id]):
						var at: Vector2i = JsonUtil.as_hex(a)
						if s.stage_at(at) == null and (far == null or Hex.distance(at, on.center) > Hex.distance(JsonUtil.as_hex(far), on.center)):
							far = a
					if far != null:
						data.merge({"target": id, "hex": far}, true)
						out[Move.make(Move.SPEND_CORE, slot, data)] = 10.0
						break
			_:
				out[Move.make(Move.SPEND_CORE, slot, data)] = 0.0
	return out


## A move that costs the bot's own heroes HP ("as an additional cost, take 3 DMG") only to pile
## Power onto a battle it already wins, or that leaves the hero on less than 5 HP
## (playtest 2026-10-30: Easy took Big Mom from 12 to 3 HP to deal 2 DMG).
func _reckless(engine: RulesEngine, s: GameState, after: GameState, slot: int) -> bool:
	var low: bool = false
	var harm: int = 0
	for h: HeroState in s.heroes_of(slot):
		var a: HeroState = after.hero(h.id)
		if a == null or a.hp >= h.hp:
			continue
		harm += h.hp - a.hp
		if a.hp < 5:
			low = true
	if harm <= 0:
		return false
	return low or _battle_gap(engine, s, slot) > 0


## The Power lead of `slot`'s side in the battle being fought (0 outside a battle).
func _battle_gap(engine: RulesEngine, s: GameState, slot: int) -> int:
	if s.phase != GameState.PHASE_BATTLE or s.battle_index < 0 or s.battle_index >= s.battles.size():
		return 0
	var gap: int = 0
	for id: String in JsonUtil.as_strings(s.battles[s.battle_index].get("heroes", [])):
		var h: HeroState = s.hero(id)
		if h == null or not h.is_on_map():
			continue
		gap += engine.stat(s, h, "pwr") * (1 if s.team_of(h.owner) == s.team_of(slot) else -1)
	return gap


# =====================================================================================
# Draft (GDD 13)
# =====================================================================================

## A draft pick with some sense, for bots. Heroes: the strongest card, with a nod to colours
## already drafted (more cards to share between them). Cards: an evolution of a drafted hero
## first, then a card for one of its own heroes by name, then General, then a trait card;
## among equals the cost closer to 3 (a curve), and equipment or an assist a little ahead.
static func draft_pick(catalog: CardCatalog, draft: DraftState, slot: int, rng_: RandomNumberGenerator) -> String:
	var options: PackedStringArray = draft.options(slot)
	if options.is_empty():
		return ""
	var best: String = ""
	var best_score: float = -INF
	for id: String in options:
		var c: CardDef = catalog.get_card(id)
		if c == null:
			continue
		var score: float = rng_.randf() * 0.5
		if draft.phase == DraftState.PHASE_HEROES:
			score += c.hp + c.dmg * 2.0 + c.pwr / 1000.0 + c.rng + c.kb
			for hid: String in draft.heroes[slot]:
				var h: CardDef = catalog.get_card(hid)
				if h != null and (h.color == c.color or c.has_bonus_for(h.color)):
					score += 3.0
		else:
			var kind: String = str(FirstTag.kind_of(catalog, c)["kind"])
			if c.type == "Evolution":
				score += 10.0
			elif kind == FirstTag.HEROES:
				score += 6.0
			elif kind == FirstTag.GENERAL:
				score += 4.0
			else:
				score += 3.0
			score -= absf(c.cost - 3.0) * 0.5
			if c.type == "Equipment" or c.type == "Assist":
				score += 0.5
		if score > best_score:
			best_score = score
			best = id
	return best
