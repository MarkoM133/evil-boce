class_name RingHand
extends Panel
## A ring-out is paid to Evil Bochet, as Marko picked it through mockups (K4, 2026-12-24; the record is
## docs/private/mockups/cores/odabrano.md): his eyes open over the table and his hand comes up with the fallen in it.
## Their player pays for one after the other, 1 DMG or a card from the hand; the fist closes over the last one and
## goes down. The other side sees the same without the buttons.
##
## In a match on points (R2, Marko 2026-12-28; docs/private/mockups/bodovi/odabrano.md) the other side scores for him,
## or his player discards the cards that stop it: they lie in the button as they are picked. A hero his own player
## threw off the map is a MISS, paid as above.
##
## It lies under the hand of cards, which stays bright: a card to discard is clicked there. It runs on its own clock.

## The one in front may be paid for now: the hand of cards can be clicked.
signal asking
## Answered by the player here, with the cards at these places in the hand; none: the hero takes the DMG, or (`point`)
## the other side scores.
signal paid(hero: String, cards: PackedInt32Array, point: bool)
## The hand is gone. `left`: the ones it could not settle, because something else is to be answered first.
signal over(left: Array)

const MID: float = 800.0
const NEVER: float = 1.0e9
## The first one is asked for.
const ASKS: float = 0.55
## Somebody else paid, or it paid itself: seen at least this long after his turn began.
const SEEN: float = 1.5
const SEEN_AUTO: float = 0.3
const CARD_FLIES: float = 0.34
## Of several cards each flies this much after the one before.
const CARD_NEXT: float = 0.09
const NEXT: float = 0.72
## After the last hit: the fingers fold, he drops as they do, the fist goes down.
const FOLDS: float = 0.24
const FOLD_TIME: float = 0.38
const DROPS_LATE: float = 0.13
const DOWN: float = 0.979
const GONE: float = 0.66
const BUTTONS: Array[Rect2] = [Rect2(260, 520, 330, 84), Rect2(1010, 520, 330, 84)]
## A point: the picked cards have to be told apart in the button.
const POINT_BUTTONS: Array[Rect2] = [Rect2(190, 508, 400, 116), Rect2(1010, 508, 400, 116)]
const CARD_SHAPE: float = 0.717

var hud: MatchHud
var slot: int = -1
## [{hero, owner, hp, top, amount, how: "" waiting | "dmg" | "card" | "point", card, cards, auto, miss, by_team, point,
## need}]: the HUD fills in `how` as the log says it. `point`: a point is at stake, `need` cards stop it.
var men: Array[Dictionary] = []
var clock: float = 0.0

var _own: bool = false
var _pic: bool = false
var _flip: bool = false
var _page: Control
var _dim: ColorRect
var _night: ColorRect
var _eyes: Control
var _claw: Node2D
var _lip: Control
var _rear: Control
var _fore: Control
var _pile: Control
var _bodies: Array[Control] = []
var _homes: Array[Vector2] = []
var _chips: Array[Control] = []
var _hits: Array[Label] = []
## The cards that pay for each (Array[TextureRect]).
var _flies: Array[Array] = []
## Where each stands in the hand now: where, how big, how turned, how bright.
var _at: Array[Vector2] = []
var _sizes: Array[float] = []
var _turns: Array[float] = []
var _light: Array[float] = []
var _title: Label
var _sub: Label
var _buttons: Array[Control] = []
var _hot: Array[float] = [0.0, 0.0]
var _over_button: int = -1
var _open: float = 0.0
var _shut: float = 0.0
var _close: float = 0.0
var _bang: float = 0.0
var _look := Vector2(800, 620)
var _t_in: Array[float] = []
var _t_pay: Array[float] = []
var _t_hit: Array[float] = []
var _asked: int = -1
var _named: String = ""
var _card_from: PackedVector2Array = PackedVector2Array([Vector2(784, 815)])
var _leaving: float = NEVER
var _done: bool = false


func _init(owner_hud: MatchHud, who: int, fallen: Array[Dictionary]) -> void:
	hud = owner_hud
	slot = who
	men = fallen
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	size = hud.size
	_pic = GameSettings.battle_look() == "portraits"
	_own = hud.local_slots.has(slot) and not hud.replay
	_flip = hud.state.team_of(slot) == 1
	_dim = _cover(Color(0, 0, 0, 0.38))
	_night = _cover(Color("0a0513"))
	_page = Film.layer(self)
	# On the bottom edge, where his arm comes from.
	_page.position = Vector2(maxf(0.0, (size.x - Film.PAGE.x) * 0.5), size.y - Film.PAGE.y)
	_eyes = Film.ink(_page, _draw_eyes)
	_title = Film.words(_page, "RING-OUT", 104, Palette.GOLD, Vector2(MID, 216), false)
	_sub = Film.words(_page, "", 25, Palette.FG, Vector2(MID, 278), false)
	_claw = Node2D.new()
	_page.add_child(_claw)
	hud._claws_2d(_claw)
	_rear = Film.ink(_page, func(c: Control) -> void: _hand_back(c, _close))
	_rear.visible = false
	_pile = Film.layer(_page)
	_lip = Film.ink(_page, _draw_lip)
	_fore = Film.ink(_page, func(c: Control) -> void: _hand_front(c, _close, _bang))
	_fore.visible = false
	for b: int in 2:
		_buttons.append(_button(b))
	for i: int in men.size():
		_take(i)
	_t_in[0] = ASKS
	step(0.0)


func _process(delta: float) -> void:
	step(delta / GameSettings.anim_scale())


## One more fell while the hand is still open.
func add_man(man: Dictionary) -> bool:
	if _last_hit() < clock or _leaving < NEVER:
		return false
	men.append(man)
	_take(men.size() - 1)
	return true


func _cover(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.size = size
	r.modulate.a = 0.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _take(i: int) -> void:
	var man: Dictionary = men[i]
	var h: HeroState = hud.state.hero(str(man["hero"]))
	var n: Control
	if _pic:
		n = Film.tile(_pile, hud, h, Vector2(316, 222), Palette.team(hud.state.team_of(slot)))
		n.position = Vector2(MID - 158.0, 462)
	else:
		n = Film.figure(_pile, hud, h, Vector2(MID, 716), 300.0, _flip)
	_pile.move_child(n, 0)
	_bodies.append(n)
	_homes.append(n.position)
	_at.append(Vector2.ZERO)
	_sizes.append(-1.0)
	_turns.append(0.0)
	_light.append(1.0)
	_t_in.append(NEVER)
	_t_pay.append(NEVER)
	_t_hit.append(NEVER)
	# What a waiting hero has left, under them on the near side of the hand.
	var hp: int = JsonUtil.as_int(man["hp"])
	var chip: Control = Film.ink(_page, func(c: Control) -> void:
		c.draw_colored_polygon(PackedVector2Array([Vector2(12, -3), Vector2(83, -3), Vector2(71, 33), Vector2(0, 33)]), Color.BLACK)
		c.draw_colored_polygon(PackedVector2Array([Vector2(15, 0), Vector2(79, 0), Vector2(69, 30), Vector2(5, 30)]), Color("1a1816") if hp > 1 else Color("b3150c"))
		c.draw_string(UiTheme.display_heavy(), Vector2(6, 23), "%d HP" % hp, HORIZONTAL_ALIGNMENT_CENTER, 72, 21, Palette.FG))
	chip.visible = false
	if _point(i):
		# His HP is not what is at stake.
		chip.modulate.a = 0.0
	_chips.append(chip)
	var hit: Label = Film.words(_page, "", 130, Color("ff2a1f"), Vector2(MID + 142.0, 484), false)
	hit.add_theme_color_override("font_outline_color", Color.WHITE)
	hit.add_theme_constant_override("outline_size", 16)
	hit.visible = false
	_hits.append(hit)
	_flies.append([])


func _fly() -> TextureRect:
	var fly := TextureRect.new()
	fly.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fly.stretch_mode = TextureRect.STRETCH_SCALE
	fly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly.size = Vector2(122, 170)
	fly.pivot_offset = fly.size * 0.5
	fly.visible = false
	_page.add_child(fly)
	return fly


# --- whose turn it is -------------------------------------------------------------------------------------------

func _last_hit() -> float:
	return _t_hit[-1]


## The one being paid for (words and buttons are his a little before he is asked for).
func _now() -> int:
	var at: int = 0
	for i: int in men.size():
		if clock >= _t_in[i] - 0.3:
			at = i
	return at


func _how(i: int) -> String:
	return str(men[i]["how"])


## A point is at stake for him, not a cost.
func _point(i: int) -> bool:
	return JsonUtil.as_bool(men[i].get("point", false))


func _rect(i: int, b: int) -> Rect2:
	return POINT_BUTTONS[b] if _point(i) else BUTTONS[b]


## The cards given up for him.
func _cards(i: int) -> PackedStringArray:
	return JsonUtil.as_strings(men[i].get("cards", [men[i]["card"]]))


## As many cards are picked in the hand as it takes.
func _enough() -> bool:
	return hud.damage_cards.size() == (JsonUtil.as_int(men[_now()].get("need", 1)) if _point(_now()) else 1)


## The rules wait for him, before anything else.
func _is_next(i: int) -> bool:
	return hud.ring_asked() == str(men[i]["hero"])


## The one in front is waited for: play goes on until he is paid for.
func waits() -> bool:
	var i: int = _now()
	return _leaving == NEVER and clock >= _t_in[i] and _how(i).is_empty()


## The player here can pay for the one in front now.
func asks() -> bool:
	return _own and waits() and _is_next(_now())


## A click carries it to the next thing to see: the question, the hit, the end.
func hurry() -> void:
	var i: int = _now()
	if _how(i).is_empty():
		clock = maxf(clock, _t_in[i])
	elif _t_hit[i] == NEVER:
		_t_pay[i] = minf(_t_pay[i], clock)
	elif _last_hit() < NEVER:
		clock = maxf(clock, _last_hit() + DOWN)


func step(delta: float) -> void:
	if _done:
		return
	clock += delta
	var n: int = men.size()
	for i: int in n:
		if _t_in[i] == NEVER or _how(i).is_empty():
			break
		var auto: bool = JsonUtil.as_bool(men[i]["auto"])
		if _t_pay[i] == NEVER:
			_t_pay[i] = maxf(clock, _t_in[i] + (SEEN_AUTO if auto else 0.0 if _own else SEEN))
		if clock < _t_pay[i]:
			break
		if _t_hit[i] == NEVER:
			_t_hit[i] = _t_pay[i] + (CARD_FLIES + CARD_NEXT * (_cards(i).size() - 1) if _how(i) == "card" else 0.0)
			if i + 1 < n:
				_t_in[i + 1] = _t_hit[i] + NEXT
	if n > 1 and _t_hit[n - 2] < NEVER and _t_in[n - 1] == NEVER:
		_t_in[n - 1] = maxf(clock, _t_hit[n - 2] + NEXT)
	var now: int = _now()
	# Something else is to be answered first (a hero hanging on at 0 HP), or the match is over: the hand lets it be.
	if waits() and not _is_next(now) and _leaving == NEVER:
		_leaving = clock
	if asks() and _asked != now:
		_asked = now
		asking.emit()
	_draw_step(now, delta)
	var ends: float = _last_hit() + DOWN + GONE if _leaving == NEVER else _leaving + 0.7
	if clock >= ends:
		_done = true
		var left: Array = men.filter(func(m: Dictionary) -> bool: return str(m["how"]).is_empty())
		over.emit(left)


# --- the picture ------------------------------------------------------------------------------------------------

func _draw_step(now: int, delta: float) -> void:
	var n: int = men.size()
	var t: float = clock
	# Seconds since the last one was hit; when the hand leaves early only its way down is left.
	var w: float = t - _last_hit() if _leaving == NEVER else t - _leaving + DOWN
	var fist: bool = _leaving == NEVER
	var in_: float = 1.0 - pow(1.0 - Film.ease01(t, 0.0, 0.22), 3)
	var gone: float = Film.ease01(w, DOWN + 0.35, 0.28)
	_dim.modulate.a = in_ * (1.0 - gone)
	_night.modulate.a = 0.62 * in_ * (1.0 - gone)
	var told: String = "%d|%s" % [now, _how(now) if _point(now) and t >= _t_pay[now] else ""]
	if _named != told:
		_named = told
		_say(now)
	var pay: float = t - _t_pay[now]
	var auto: bool = JsonUtil.as_bool(men[now]["auto"])
	var grip: float = 0.0
	var slack: float = 0.0
	var flash0: float = 0.0
	for i: int in n:
		var wi: float = t - _t_hit[i]
		if wi > 0.0:
			grip = maxf(grip, sin(Film.ease01(wi, 0.0, 0.3) * PI))
			slack = maxf(slack, sin(Film.ease01(wi, 0.28, 0.5) * PI))
			flash0 = maxf(flash0, 1.0 - Film.ease01(wi, 0.0, 0.28))
	var jolt := Vector2(sin(t * 95.0), cos(t * 83.0)) * 9.0 * flash0
	_open = Film.out_back(Film.ease01(t, 0.06, 0.24)) * (1.0 - 0.96 * sin(Film.ease01(t, 1.15, 0.16) * PI))
	_shut = maxf(0.42 * grip, Film.ease01(w, DOWN + 0.12, 0.24))
	var y: float = 720.0 * (1.0 - Film.out_back(Film.ease01(t, 0.1, 0.34))) + 760.0 * pow(Film.ease01(w, DOWN, 0.34), 2) + sin(t * 2.6) * 7.0
	_claw.position = Vector2(MID, 690.0 + y) + jolt
	_claw.scale = Vector2(1.34 - 0.28 * grip + 0.13 * slack, 1.2)
	_lip.position = Vector2(0, y) + jolt
	_look = _page.get_local_mouse_position() if _own and not auto and _t_pay[now] == NEVER else Vector2(MID, 620)
	if fist and w > FOLDS:
		# The fingers fold, the thumb locks over them, the whole fist jumps once.
		var bang: float = w - FOLDS - FOLD_TIME
		_close = Film.ease01(w, FOLDS, FOLD_TIME)
		_bang = Film.ease01(bang, 0.0, 0.3) if bang > 0.0 else 0.0
		var kick: float = exp(-9.0 * bang) * cos(30.0 * bang) if bang > 0.0 else 0.0
		for part: Control in [_rear, _fore]:
			part.visible = true
			part.pivot_offset = Vector2(MID, 700)
			part.scale = Vector2(1.0 + 0.09 * kick, 1.0 - 0.07 * kick)
			part.position = Vector2(0, y + 12.0 * kick)
			part.queue_redraw()
		_claw.visible = false
		_lip.visible = false
		_look = Vector2(MID, 640)
	_eyes.queue_redraw()
	_draw_men(y, jolt, delta)
	for b: int in 2:
		var key: Control = _buttons[b]
		var a: float = 0.0
		if _own and not auto and _leaving == NEVER:
			a = Film.ease01(t, 0.36, 0.1) if now == 0 else Film.ease01(t, _t_in[now] - 0.3, 0.2)
			if pay > 0.0:
				a = 1.0 - Film.ease01(pay, 0.34 if (b == 1) == (_how(now) == "card") else 0.08, 0.16)
		if key.size != _rect(now, b).size:
			key.position = _rect(now, b).position
			key.size = _rect(now, b).size
			key.pivot_offset = key.size * 0.5
		var want: float = 1.0 if _over_button == b and asks() and (b == 0 or _enough()) else 0.0
		_hot[b] = move_toward(_hot[b], want, delta / 0.1)
		key.visible = a > 0.0
		key.modulate.a = a
		key.scale = Vector2.ONE * maxf(0.01, Film.out_back(Film.ease01(t, 0.36 + b * 0.07, 0.2))) * (1.0 + 0.05 * _hot[b])
		key.mouse_filter = Control.MOUSE_FILTER_STOP if asks() else Control.MOUSE_FILTER_IGNORE
		key.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if b == 0 or _enough() else Control.CURSOR_ARROW
		key.queue_redraw()
	for i: int in 2:
		var l: Label = [_title, _sub][i]
		l.scale = Vector2.ONE * maxf(0.01, Film.out_back(Film.ease01(t, 0.14 + i * 0.07, 0.2)))
		l.modulate.a = 1.0 - Film.ease01(w, DOWN + 0.1, 0.2)


## The one being paid for stands in front, the others behind him; the paid ones drop through.
func _draw_men(y: float, jolt: Vector2, delta: float) -> void:
	var n: int = men.size()
	var front: int = 0
	for i: int in n - 1:
		if clock >= _t_hit[i] + 0.42:
			front = i + 1
	var rest: int = n - front
	for i: int in n:
		var body: Control = _bodies[i]
		var wi: float = clock - _t_hit[i]
		var q: int = i - front
		if q >= 0:
			var to := Vector2.ZERO
			var big: float = 1.0
			var turn: float = 0.0
			var lit: float = 1.0
			if q == 0:
				if rest == 2:
					to = Vector2(26, 14) if _pic else Vector2(46, 0)
					big = 0.92 if _pic else 1.0
				elif rest >= 3 and _pic:
					to = Vector2(0, 24)
					big = 0.82
			else:
				var d: float = -1.0 if q % 2 == 1 else 1.0
				var far: float = (80.0 if rest == 2 else 74.0) if _pic else 100.0
				to = Vector2(d * far, -112.0 if _pic else -8.0)
				big = 0.66 if _pic else 0.76
				turn = d * 11.0 if _pic else 0.0
				lit = 0.5
			var go: float = 1.0 if _sizes[i] < 0.0 else 1.0 - pow(1.0 - 0.26, delta * 30.0)
			_at[i] = _at[i].lerp(to, go)
			_sizes[i] = lerpf(_sizes[i], big, go)
			_turns[i] = lerpf(_turns[i], turn, go)
			_light[i] = lerpf(_light[i], lit, go)
		var hit_now: bool = wi >= 0.0
		var card: bool = _how(i) == "card"
		var flash: float = 1.0 - Film.ease01(wi, 0.0, 0.28) if hit_now else 0.0
		var shake: float = sin(Film.ease01(wi, 0.0, 0.3) * PI) if hit_now else 0.0
		var fall: float = maxf(0.0, wi - 0.3)
		var drop: float = 60.0 * fall + 2600.0 * fall * fall
		var last: bool = i == n - 1 and _leaving == NEVER
		body.scale = Vector2(1.0 - 0.12 * shake, 1.0 + 0.06 * shake) * _sizes[i]
		body.rotation_degrees = _turns[i] + 1.8 * sin(clock * 2.0 + i * 1.7) + 7.0 * shake * sin(clock * 60.0)
		body.modulate = Color(_light[i], _light[i], _light[i]).lerp(Color(1.9, 1.7, 1.1) if card else Color(2.2, 0.5, 0.45), flash)
		body.visible = fall < 0.42
		var shut: float = 0.0
		if last and hit_now:
			# He drops while the fingers fold: the last one shuts as he is gone.
			shut = Film.ease01(wi, FOLDS + DROPS_LATE, FOLD_TIME * 0.92 - DROPS_LATE)
			drop = (275.0 if _pic else 330.0) * pow(shut, 1.55)
			body.rotation_degrees = _turns[i] + 7.0 * shake * sin(clock * 60.0) * (1.0 - shut)
			body.visible = shut < 1.0
		body.position = _homes[i] + _at[i] + Vector2(0, y + drop) + jolt
		var chip: Control = _chips[i]
		chip.visible = q > 0 and not _point(i)
		chip.modulate.a = Film.ease01(clock, 0.5, 0.2)
		chip.position = Vector2(MID + _at[i].x * (1.7 if _pic else 1.12) - 41.0, (392.0 if _pic else 640.0) + y) + jolt
		var hit: Label = _hits[i]
		hit.visible = (_how(i) == "dmg" or _how(i) == "point") and hit_now and wi < 0.95
		if hit.visible:
			hit.text = ("+%d" if _how(i) == "point" else "-%d") % JsonUtil.as_int(men[i]["amount"])
			if _how(i) == "point":
				hit.add_theme_color_override("font_color", Palette.team(1 - clampi(hud.state.team_of(slot), 0, 1)))
			hit.scale = Vector2.ONE * lerpf(2.0, 1.0, Film.out_back(Film.ease01(wi, 0.0, 0.16)))
			hit.position = Vector2(MID + 142.0 + _at[i].x, 484.0 - 50.0 * Film.ease01(wi, 0.1, 0.8)) - hit.size * 0.5
			hit.modulate.a = 1.0 - Film.ease01(wi, 0.55, 0.3)
		if _how(i) == "card":
			var cards: PackedStringArray = _cards(i)
			for k: int in cards.size():
				if _flies[i].size() <= k:
					var made: TextureRect = _fly()
					made.texture = hud.db.thumb(cards[k]) if hud.db != null else null
					_flies[i].append(made)
				_draw_card(i, k, cards.size(), clock - _t_pay[i] - CARD_NEXT * k, wi, last, y, drop, shut)


## A card that pays for him (the `k`th of `many`): on its way to him, and down with him.
func _draw_card(i: int, k: int, many: int, since: float, wi: float, last: bool, y: float, drop: float, shut: float) -> void:
	var fly: TextureRect = _flies[i][k]
	fly.visible = since >= 0.0 and (shut < 1.0 if last else wi < 0.52)
	if not fly.visible:
		return
	var g: float = Film.ease01(since, 0.0, CARD_FLIES)
	var from: Vector2 = _card_from[mini(k, _card_from.size() - 1)] if _own else Vector2(Film.PAGE.x - 150.0 if _flip else 150.0, 250.0)
	var to := Vector2(MID + _at[i].x + 30.0 + (k - (many - 1) * 0.5) * 64.0, 590.0 + y)
	fly.position = from.lerp(to, Film.smooth(g)) + Vector2(0, drop * (0.76 if last else 1.0) - sin(g * PI) * 120.0) - fly.size * 0.5
	fly.rotation_degrees = -380.0 * g + (k - (many - 1) * 0.5) * 12.0 * g
	fly.scale = Vector2.ONE * lerpf(1.0 if _own else 0.4, 0.8, g)
	fly.modulate.a = 1.0 if last else 1.0 - Film.ease01(wi, 0.4, 0.12)
	if wi > 0.0 and fly.get_parent() != _pile:
		# From here on it is in the hand, behind its near side.
		fly.reparent(_pile, false)


func _say(i: int) -> void:
	var who: String = hud.hero_name(hud.state.hero(str(men[i]["hero"]))).to_upper()
	var me: String = hud.player_name(slot).to_upper()
	var foe: String = hud.player_name(_foe()).to_upper()
	var miss: bool = JsonUtil.as_bool(men[i].get("miss", false))
	_title.text = "MISS" if miss else "RING-OUT"
	var text: String = "PAY EVIL BOCHET FOR %s" % who if _own else "%s PAYS FOR %s" % [me, who]
	if miss:
		text = "%s THREW %s OFF THE MAP   ·   NO POINT FOR %s" % ["YOU" if _own else me, who, foe]
	elif _point(i) and _named.ends_with("|point"):
		text = "%s SCORES %d" % [foe, JsonUtil.as_int(men[i]["amount"])]
	elif _point(i) and _named.ends_with("|card"):
		text = "NO POINT FOR %s" % foe
	elif _point(i):
		var by: int = JsonUtil.as_int(men[i].get("by_team", -1), -1)
		text = "%s KNOCKED %s OFF THE MAP" % [foe, who] if by >= 0 and by != hud.state.team_of(slot) else "%s IS OFF THE MAP" % who
	if men.size() > 1:
		text += "   ·   %d OF %d" % [i + 1, men.size()]
	_sub.text = text
	_sub.add_theme_font_size_override("font_size", Film.fit(text, 25, 980.0))


## One eye's outline, `k` its size, `op` how far it is open.
static func _eye(o: Vector2, d: float, k: float, op: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in [Vector2(-150, 34), Vector2(-52, -36), Vector2(70, -76), Vector2(160, -66), Vector2(118, 24), Vector2(0, 62), Vector2(-90, 58)]:
		out.append(o + Vector2(d * p.x * k, p.y * k * maxf(op, 0.02)))
	return out


func _draw_eyes(c: Control) -> void:
	var op: float = _open * (1.0 - _shut)
	if op < 0.03:
		return
	for s: int in 2:
		var d: float = -1.0 if s == 0 else 1.0
		var o := Vector2(MID + d * 362.0, 384)
		for q: int in 3:
			c.draw_colored_polygon(_eye(o, d, 1.42 - q * 0.12, op), Color(0.35, 0.2, 0.66, 0.13))
		c.draw_colored_polygon(_eye(o, d, 1.07, op), Color("1a0f2e"))
		c.draw_colored_polygon(_eye(o, d, 1.0, op), Color("f2b01e"))
		c.draw_colored_polygon(_eye(o, d, 0.8, op), Color("ffd84a"))
		var see: Vector2 = _look - o
		var pup: Vector2 = o + Vector2(clampf(see.x * 0.07, -46, 46), clampf(see.y * 0.05, -10, 14) * op)
		var slit := PackedVector2Array()
		for k: int in 16:
			var an: float = TAU * k / 16.0
			slit.append(pup + Vector2(cos(an) * 17.0, sin(an) * 50.0 * op))
		c.draw_colored_polygon(slit, Color("120a1f"))
		c.draw_circle(pup + Vector2(-7, -20 * op), 6.0 * op, Color(1, 1, 1, 0.85))
		# The brow: heavy, down to the nose.
		var brow := PackedVector2Array()
		for p: Vector2 in [Vector2(-176, 24), Vector2(-60, -56), Vector2(72, -98), Vector2(186, -92), Vector2(206, -124), Vector2(60, -136), Vector2(-90, -84)]:
			brow.append(o + Vector2(d * p.x, p.y * lerpf(0.3, 1.0, op) + 26.0 * _shut))
		c.draw_colored_polygon(brow, Color("2a1950"))


## The near side of the open hand, over his feet.
func _draw_lip(c: Control) -> void:
	var lip := PackedVector2Array([Vector2(594, 720), Vector2(626, 684), Vector2(700, 700), Vector2(800, 706), Vector2(900, 700), Vector2(974, 684), Vector2(1006, 720)])
	var palm: PackedVector2Array = lip.duplicate()
	palm.append(Vector2(984, 1500))
	palm.append(Vector2(616, 1500))
	c.draw_colored_polygon(palm, Color("2c1b4e"))
	c.draw_polyline(lip, Color("6a45c0"), 7.0, true)
	for k: int in 3:
		var x: float = 690.0 + k * 110.0
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 34, 730), Vector2(x + 34, 730), Vector2(x + 28, 790), Vector2(x - 28, 790)]), Color("3d2769"))


## One finger, open (k 0) or folded into the fist (k 1); `near`: the part in front of whoever is held.
static func _finger(c: Control, i: int, k: float, near: bool) -> void:
	var o := Vector2(MID, 690.0)
	var s: float = clampf(k * 1.36 - (3 - i) * 0.12, 0.0, 1.0)
	var x: float = (i - 1.5) * lerpf(62.0, 66.0, s)
	var top: float = -200.0 + absf(i - 1.5) * 20.0
	var a: float = PI * s
	var jy: float = lerpf(top * 0.5, -122.0 + absf(i - 1.5) * 10.0, s)
	var len_: float = lerpf(absf(top * 0.5), 122.0, s)
	var ty: float = jy - len_ * cos(a)
	var turned: bool = s > 0.5
	var poly := func(pts: Array, col: Color) -> void:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(o + Vector2(p.x * 1.34, p.y * 1.2))
		if Geometry2D.triangulate_polygon(out).size() > 0:
			c.draw_colored_polygon(out, col)
	if not near:
		poly.call([Vector2(x - 29, 60), Vector2(x - 29, jy), Vector2(x + 29, jy), Vector2(x + 29, 60)], Color("241640"))
		poly.call([Vector2(x - 29, 60), Vector2(x - 29, jy), Vector2(x - 20, jy), Vector2(x - 20, 60)], Color("5a37a8"))
		poly.call([Vector2(x - 15, top + 128), Vector2(x + 19, top + 128), Vector2(x + 15, top + 170), Vector2(x - 11, top + 170)], Color("36215f"))
	if near != turned:
		return
	var h: float = 29.0 + 4.0 * s
	var up: float = 1.0 if cos(a) >= 0.0 else -1.0
	var skin: Color = Color("241640").lerp(Color("32205a"), s)
	# The claw first: it comes out from under the finger's end.
	var nl: float = 104.0 * cos(minf(PI, a * 1.1)) * lerpf(1.0, 0.0, Film.ease01(s, 0.66, 0.34))
	var lean: float = -(i - 1.5) * 7.0 * (1.0 - s)
	poly.call([Vector2(x - 20, ty + 8 * up), Vector2(x + 20, ty + 8 * up), Vector2(x + 15 + lean * 0.4, ty - nl * 0.36), Vector2(x + 6 + lean * 0.8, ty - nl * 0.75), Vector2(x + lean * 1.3, ty - nl), Vector2(x - 8 + lean * 0.8, ty - nl * 0.67), Vector2(x - 16 + lean * 0.4, ty - nl * 0.33)], Color("e9dcbd"))
	if s < 0.93:
		poly.call([Vector2(x - 20, ty + 8 * up), Vector2(x + 20, ty + 8 * up), Vector2(x + 18, ty - 12 * up), Vector2(x - 18, ty - 12 * up)], Color("9a7b55"))
	var cap: float = 26.0 * sin(a * 0.5)
	# The finger from its joint to its end; the joint itself is round once it is bent.
	var y0: float = jy - cap if turned else jy + 2.0
	var y1: float = ty
	if turned:
		y1 = maxf(ty, jy + 14.0)
		if s >= 0.5:
			poly.call([Vector2(x - h - 3, y1 + 3), Vector2(x - h - 3, y0 + 20), Vector2(x - 18, y0 - 4), Vector2(x + 18, y0 - 4), Vector2(x + h + 3, y0 + 20), Vector2(x + h + 3, y1 + 3)], Color("120a22"))
		poly.call([Vector2(x - h, y1 - 12), Vector2(x - h, y0 + 20), Vector2(x - 17, y0), Vector2(x + 17, y0), Vector2(x + h, y0 + 20), Vector2(x + h, y1 - 12), Vector2(x + 18, y1), Vector2(x - 18, y1)], skin)
		poly.call([Vector2(x - h, y1 - 12), Vector2(x - h, y0 + 20), Vector2(x - 17, y0), Vector2(x + 17, y0), Vector2(x + h, y0 + 20), Vector2(x + 17, y0 + 9), Vector2(x - 13, y0 + 9), Vector2(x - h + 9, y0 + 24), Vector2(x - h + 9, y1 - 8)], Color("6a45c0"))
		if y1 - y0 > 60.0:
			var q0: float = lerpf(y0, y1, 0.34)
			var q1: float = lerpf(y0, y1, 0.74)
			poly.call([Vector2(x - 15, q0), Vector2(x + 21, q0), Vector2(x + 17, q1), Vector2(x - 11, q1)], Color("46307a"))
	else:
		var ch: float = minf(24.0, absf(y1 - jy) * 0.5)
		poly.call([Vector2(x - h, y0), Vector2(x - h, y1 + ch), Vector2(x - 18, y1), Vector2(x + 18, y1), Vector2(x + h, y1 + ch), Vector2(x + h, y0)], skin)
		poly.call([Vector2(x - h, y0), Vector2(x - h, y1 + ch), Vector2(x - 18, y1), Vector2(x - 10, y1), Vector2(x - 20, y1 + ch), Vector2(x - 20, y0)], Color("5a37a8"))
		if absf(y1 - jy) > 60.0:
			poly.call([Vector2(x - 17, lerpf(y1, jy, 0.6)), Vector2(x + 21, lerpf(y1, jy, 0.6)), Vector2(x + 17, jy), Vector2(x - 13, jy)], Color("36215f"))


static func _hand_back(c: Control, k: float) -> void:
	for i: int in 4:
		_finger(c, i, k, false)


## The near side of the hand: its lip, the folded fingers over it, the thumb that locks them, the snap (`bang`).
static func _hand_front(c: Control, k: float, bang: float) -> void:
	var lip := PackedVector2Array([Vector2(594, 720), Vector2(626, 684), Vector2(700, 700), Vector2(800, 706), Vector2(900, 700), Vector2(974, 684), Vector2(1006, 720)])
	var body_: PackedVector2Array = lip.duplicate()
	body_.append(Vector2(984, 1500))
	body_.append(Vector2(616, 1500))
	c.draw_colored_polygon(body_, Color("2c1b4e"))
	c.draw_polyline(lip, Color("6a45c0"), 7.0, true)
	for n: int in 3:
		var x: float = 690.0 + n * 110.0
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 34, 760), Vector2(x + 34, 760), Vector2(x + 28, 816), Vector2(x - 28, 816)]), Color("3d2769"))
	for i: int in 4:
		_finger(c, i, k, true)
	# The thumb swings in from the right and locks the fist.
	var g: float = Film.ease01(k, 0.5, 0.5)
	if g > 0.0:
		var tip: float = lerpf(1010.0, 742.0, Film.out_back(g))
		var y: float = lerpf(770.0, 722.0, g)
		var bar := PackedVector2Array([Vector2(1016, y - 30), Vector2(1030, y + 6), Vector2(1004, y + 64), Vector2(tip + 70, y + 36), Vector2(tip + 40, y + 20), Vector2(tip + 40, y - 14), Vector2(tip + 62, y - 30), Vector2(minf(tip + 150, 990), y - 36)])
		if tip < 835.0:
			c.draw_colored_polygon(PackedVector2Array([Vector2(tip + 62, y - 20), Vector2(tip + 58, y + 24), Vector2(tip + 14, y + 20), Vector2(tip - 26, y + 2), Vector2(tip + 14, y - 16)]), Color("e9dcbd"))
			c.draw_colored_polygon(PackedVector2Array([Vector2(tip + 62, y - 20), Vector2(tip + 58, y + 24), Vector2(tip + 38, y + 22), Vector2(tip + 42, y - 19)]), Color("9a7b55"))
			var rim: PackedVector2Array = bar.duplicate()
			rim.append(bar[0])
			c.draw_polyline(rim, Color("120a22"), 9.0, true)
			c.draw_colored_polygon(bar, Color("3a2668"))
			c.draw_polyline(PackedVector2Array([bar[5], bar[6], bar[7], bar[0]]), Color("7a54d4"), 6.0, true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(tip + 78, y - 14), Vector2(tip + 138, y - 18), Vector2(tip + 132, y + 28), Vector2(tip + 86, y + 20)]), Color("4e3688"))
			c.draw_colored_polygon(PackedVector2Array([Vector2(tip + 164, y - 18), Vector2(tip + 236, y - 14), Vector2(tip + 226, y + 38), Vector2(tip + 160, y + 30)]), Color("4e3688"))
	# The snap.
	if bang > 0.0 and bang < 1.0:
		for i: int in 14:
			var an: float = PI + PI * (i + 0.5) / 14.0
			var d := Vector2(cos(an) * 1.25, sin(an))
			var r0: float = 185.0 + 150.0 * (1.0 - pow(1.0 - bang, 3))
			var ln: float = (54.0 if i % 2 else 30.0) * (1.0 - bang)
			var q := Vector2(800, 668)
			c.draw_line(q + d * r0, q + d * (r0 + ln), Color("f2b01e") if i % 2 else Color("8a63e6"), 7.0 * (1.0 - bang) + 1.0, true)


# --- the two ways to pay ----------------------------------------------------------------------------------------

func _button(b: int) -> Control:
	var n: Control = Film.ink(_page, func(c: Control) -> void: _draw_button(c, b))
	n.position = BUTTONS[b].position
	n.size = BUTTONS[b].size
	n.pivot_offset = n.size * 0.5
	n.visible = false
	n.mouse_entered.connect(func() -> void: _over_button = b)
	n.mouse_exited.connect(func() -> void:
		if _over_button == b:
			_over_button = -1)
	n.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			press(b))
	return n


## The player on the other side, who scores.
func _foe() -> int:
	return hud.engine.other_slot(hud.state, slot)


## TAKE 1 DMG or <THEY> SCORES 1 (0), or DISCARD (1), which needs its cards clicked in the hand first.
func press(b: int) -> void:
	if not asks() or b == 1 and not _enough():
		return
	var cards: PackedInt32Array = hud.damage_cards.duplicate() if b == 1 else PackedInt32Array()
	if not cards.is_empty():
		_card_from.clear()
		for card: int in cards:
			var at: Vector2 = hud.hand_card_at(card)
			_card_from.append(_page.get_global_transform().affine_inverse() * at if at.is_finite() else Vector2(784, 815))
	paid.emit(str(men[_now()]["hero"]), cards, _point(_now()))


## The two buttons of a point (R2): <THEY> SCORES 1 over their points, the new one red; DISCARD with a place for each
## card, gold once they are all in it. With too few cards in the hand it is grey and says so.
func _draw_point_button(c: Control, b: int) -> void:
	var i: int = _now()
	var man: Dictionary = men[i]
	var font: Font = UiTheme.display_heavy()
	var w: float = POINT_BUTTONS[b].size.x
	var h: float = POINT_BUTTONS[b].size.y
	var cut: float = h * 0.42
	var need: int = JsonUtil.as_int(man.get("need", 0))
	var hand: PackedStringArray = hud.state.player(slot).hand
	var waiting: bool = _how(i).is_empty()
	if waiting:
		man["short"] = hand.size() if hand.size() < need else -1
	var short: int = JsonUtil.as_int(man.get("short", -1), -1)
	var dead: bool = b == 1 and short >= 0
	# What lies in the button: the cards picked now, then the ones that were given up.
	var picked := PackedStringArray()
	if waiting:
		for k: int in hud.damage_cards:
			if k < hand.size():
				picked.append(hand[k])
	elif _how(i) == "card":
		picked = _cards(i)
	var full: bool = b == 1 and not dead and picked.size() == need
	var hot: float = maxf(_hot[b], 1.0 if full else 0.0)
	c.draw_colored_polygon(PackedVector2Array([Vector2(cut - 9, -8), Vector2(w + 13, -8), Vector2(w - cut + 9, h + 8), Vector2(-13, h + 8)]), Color.BLACK)
	var pts := PackedVector2Array([Vector2(cut, 0), Vector2(w, 0), Vector2(w - cut, h), Vector2(0, h)])
	c.draw_colored_polygon(pts, Color("1a1816").lerp(Palette.GOLD, hot))
	var rim: PackedVector2Array = pts.duplicate()
	rim.append(pts[0])
	c.draw_polyline(rim, Color("5a554c") if dead else Palette.GOLD, 3.0, true)
	var ink: Color = Color("8d877c") if dead else Palette.FG.lerp(Color.BLACK, hot)
	if b == 0:
		var said: String = "%s SCORES 1" % hud.player_name(_foe()).to_upper()
		c.draw_string(font, Vector2(cut * 0.5, h * 0.5 + 2), said, HORIZONTAL_ALIGNMENT_CENTER, w - cut, Film.fit(said, 38, w - cut * 1.8), ink)
		var team: int = hud.state.team_of(_foe())
		if waiting and hud.point_ends_match(team) or JsonUtil.as_bool(man.get("ends", false)):
			man["ends"] = true
			c.draw_string(font, Vector2(cut * 0.5 - 8, h - 18), "THIS ENDS THE MATCH", HORIZONTAL_ALIGNMENT_CENTER, w - cut, 24, Color("ff4a3a").lerp(Color("8a0f08"), hot))
			return
		var goal: int = hud.state.settings.points_to_win
		var has: int = hud.state.points_of(team) - (1 if _how(i) == "point" else 0)
		var pw: float = minf(24.0, (w - cut * 2.2) / goal - 3.0)
		var x0: float = w * 0.5 - goal * (pw + 3.0) * 0.5 - 8.0
		for k: int in goal:
			var col: Color = Color("3a352f").lerp(Color("8a641a"), hot)
			if k < has:
				col = Palette.GOLD.lerp(Color("1a1816"), hot)
			elif k == has:
				col = Palette.ACCENT_HOVER.lerp(Color("5a1010"), 0.5 + 0.5 * sin(clock * 9.0))
			var x: float = x0 + k * (pw + 3.0)
			c.draw_colored_polygon(PackedVector2Array([Vector2(x + 6, h - 34), Vector2(x + pw + 6, h - 34), Vector2(x + pw, h - 18), Vector2(x, h - 18)]), col)
		return
	if dead:
		c.draw_string(font, Vector2(cut * 0.5, h * 0.5 + 2), "DISCARD A CARD" if need == 1 else "DISCARD %d CARDS" % need, HORIZONTAL_ALIGNMENT_CENTER, w - cut, 36, ink)
		c.draw_string(font, Vector2(cut * 0.5 - 8, h - 18), "you have none" if short == 0 else "you have only %d" % short, HORIZONTAL_ALIGNMENT_CENTER, w - cut, 23, Color("a9a49c"))
		return
	# The places end where the button's lean does; the word has the rest.
	var gap: float = 7.0
	var right: float = w - cut - 2.0
	var tw: float = minf((h - 20.0) * CARD_SHAPE, (right - 148.0 - gap * (need - 1)) / need)
	var th: float = tw / CARD_SHAPE
	var left: float = right - tw * need - gap * (need - 1)
	c.draw_string(font, Vector2(cut * 0.5 + 4.0, h * 0.5 + 12), "DISCARD", HORIZONTAL_ALIGNMENT_CENTER, left - cut * 0.5 - 4.0, 31, ink)
	for k: int in need:
		var r := Rect2(left + k * (tw + gap), (h - th) * 0.5, tw, th)
		var tex: Texture2D = hud.db.thumb(picked[k]) if k < picked.size() and hud.db != null else null
		if tex != null:
			c.draw_rect(r.grow(2.0), Color.BLACK)
			c.draw_texture_rect(tex, r, false)
			continue
		c.draw_rect(r, Color("0d0c0b"))
		c.draw_rect(r, Color("8d877c"), false, 2.0)
		c.draw_string(font, Vector2(r.position.x, r.get_center().y + 12.0), str(k + 1), HORIZONTAL_ALIGNMENT_CENTER, tw, 34 if tw > 40.0 else 24, Color("8d877c"))


func _draw_button(c: Control, b: int) -> void:
	if _point(_now()):
		_draw_point_button(c, b)
		return
	var font: Font = UiTheme.display_heavy()
	var hot: float = _hot[b]
	var w: float = BUTTONS[b].size.x
	var h: float = BUTTONS[b].size.y
	var cut: float = h * 0.42
	var pts := PackedVector2Array([Vector2(cut, 0), Vector2(w, 0), Vector2(w - cut, h), Vector2(0, h)])
	c.draw_colored_polygon(PackedVector2Array([Vector2(cut - 9, -8), Vector2(w + 13, -8), Vector2(w - cut + 9, h + 8), Vector2(-13, h + 8)]), Color.BLACK)
	c.draw_colored_polygon(pts, Color("1a1816").lerp(Palette.GOLD, hot))
	var rim: PackedVector2Array = pts.duplicate()
	rim.append(pts[0])
	c.draw_polyline(rim, Palette.GOLD, 3.0, true)
	var ink: Color = Palette.FG.lerp(Color.BLACK, hot)
	var man: Dictionary = men[_now()]
	var hp: int = JsonUtil.as_int(man["hp"])
	var top: int = maxi(1, JsonUtil.as_int(man["top"]))
	var amount: int = JsonUtil.as_int(man["amount"])
	c.draw_string(font, Vector2(cut * 0.5, h * 0.5 + 2), "TAKE %d DMG" % amount if b == 0 else "DISCARD A CARD", HORIZONTAL_ALIGNMENT_CENTER, w - cut, 32, ink)
	if b == 0 and hp <= amount:
		c.draw_string(font, Vector2(cut * 0.5 - 6, h - 10), "THIS IS A KO", HORIZONTAL_ALIGNMENT_CENTER, w - cut, 20, Color("ff4a3a").lerp(Color("8a0f08"), hot))
	elif b == 0:
		var pw: float = minf(20.0, (w - cut * 2.0) / top - 3.0)
		var x0: float = w * 0.5 - top * (pw + 3.0) * 0.5 - 6.0
		for i: int in top:
			var col: Color = Color("3a352f")
			if i < hp - amount:
				col = Palette.HP
			elif i < hp:
				col = Palette.ACCENT_HOVER.lerp(Color("5a1010"), 0.5 + 0.5 * sin(clock * 9.0))
			var x: float = x0 + i * (pw + 3.0)
			c.draw_colored_polygon(PackedVector2Array([Vector2(x + 5, h - 24), Vector2(x + pw + 5, h - 24), Vector2(x + pw, h - 12), Vector2(x, h - 12)]), col)
	else:
		var card: String = hud.card_name(str(man["card"])) if str(man["how"]) == "card" else hud.picked_card_name()
		var low: String = card.to_upper() if not card.is_empty() else "click one in your hand"
		c.draw_string(font, Vector2(cut * 0.5 - 6, h - 12), low, HORIZONTAL_ALIGNMENT_CENTER, w - cut, Film.fit(low, 17, w - cut * 2.0),
			(Palette.GOLD if not card.is_empty() else Color("b7b1a6")).lerp(Color.BLACK, hot))
