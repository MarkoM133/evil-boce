class_name CoreHand
extends Control
## The small cards left of the hand (Marko 2026-12-24/25, picks D1, K2 and H1): the cores of the hero that acts, and
## the Equipment of it that a click uses. One or two stand side by side; from three on they are pushed under one
## another, the sign of each in the corner that stays in sight, and under the mouse they spread into a row above.
## Never over the cards of the hand: they get the room between the energy dial and the hand's edge, whatever it is.
##
## An item: {"id", "kind" (a core's, "" for an Equipment), "tex" (an Equipment's picture), "rim" (its colour),
## "title", "note", "ok" (a click uses it), "dim" (not this player's move)}. A table combo (Marko 2026-12-27, pick T1)
## also has "parts" (the pictures of its cards, side by side in place of one) and "cost" (its price, as on a hand card).

signal used(id: String)
signal hovered(id: String)
## A right click: show the card big.
signal looked_at(id: String)

const CARD := Vector2(94, 132)
const TONES: Dictionary[String, Color] = {"pwr": Color("8a7a00"), "dmg": Color("8d120c"), "kb": Color("1b31a3"), "en": Color("8a5d0c")}
const PURPLE := Color("4a2592")
## Right of the energy dial.
const LEFT: float = 172.0
const GAP: float = 12.0
## How far a card comes up under the mouse, and how much bigger it gets.
const LIFT: float = 78.0
const LIFT_OPEN: float = 26.0
const GROW: float = 0.16
## Between two cards of the spread row, and how high over the screen's bottom its lowest card has its middle.
const ROW_STEP: float = 88.0
const ROW_UP: float = 254.0
const FLY_TIME: float = 0.4
## The other side's core: how long it takes to come out of their block, and how long it is held up to be read.
const SHOW_TIME: float = 0.4
const HOLD_TIME: float = 1.3

var items: Array[Dictionary] = []
## The left edge of the hand's cards on the screen (MatchHud sets it every frame).
var hand_left: float = 600.0
## For pictures: the card the mouse would be on, or "" for the real mouse; "-" for none of them.
var demo_hot: String = ""

var _cards: Dictionary[String, Control] = {}
var _hot: String = ""
var _open: float = 0.0
var _key: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Which card the mouse is on, "" for none.
func hot() -> String:
	return _hot


func show_items(list: Array[Dictionary]) -> void:
	var key: String = JSON.stringify(list.map(func(i: Dictionary) -> Array: return [i["id"], i["kind"], i["note"], i["ok"], i["dim"], i.get("cost", -1)]))
	if key == _key:
		return
	_key = key
	items = list
	var old: Dictionary[String, Control] = _cards
	_cards = {}
	for i: int in items.size():
		var item: Dictionary = items[i]
		var id: String = item["id"]
		var c: Control = _card(item)
		add_child(c)
		_cards[id] = c
		if old.has(id):
			# Carries on from where it stood.
			for m: String in ["mid", "deg", "scale", "up"]:
				if old[id].has_meta(m):
					c.set_meta(m, old[id].get_meta(m))
	for id: String in old:
		old[id].queue_free()
	if not _cards.has(_hot):
		_set_hot("")
	_pose(1.0 if old.is_empty() else 0.0)


## Seconds from a core being spent to it reaching the ball: from the player's own cards, or held up first.
static func arrival(own: bool, kind: String) -> float:
	return FLY_TIME if own else SHOW_TIME + hold_time(kind) + FLY_TIME


## A shockwave is not held up long: the balls fly with it, on the other screens too.
static func hold_time(kind: String) -> float:
	return 0.35 if kind == "wave" else HOLD_TIME


func has_item(id: String) -> bool:
	return _cards.has(id)


## Where item `id` is on the screen now (its middle), or Vector2.INF.
func middle(id: String) -> Vector2:
	return _cards[id].get_meta("mid", Vector2.INF) if _cards.has(id) else Vector2.INF


func _process(delta: float) -> void:
	if _cards.is_empty():
		return
	_watch_mouse()
	var wants_open: bool = items.size() > 2 and not _hot.is_empty()
	if items.size() > 2 and demo_hot.is_empty():
		wants_open = _in_zone(get_local_mouse_position(), _open > 0.0) and is_visible_in_tree()
	_open = move_toward(_open, 1.0 if wants_open else 0.0, delta / 0.22)
	_pose(1.0 - exp(-delta * 18.0))


## The place of card `i` of `n`: {"mid", "deg", "scale"}, closed or spread.
func _spot(i: int, n: int, spread: bool) -> Dictionary:
	var wide_room: float = hand_left - GAP - LEFT
	var back: float = n - 1 - i
	var deg: float = -2.5 - 1.6 * back
	if spread:
		var from: float = clampf(LEFT + wide_room * 0.5 - 44.0 * (n - 1), 62.0, 180.0)
		return {"mid": Vector2(from + ROW_STEP * i, size.y - ROW_UP - 31.0 * (1.0 - pow(back / maxf(n - 1, 1), 1.6))), "deg": deg, "scale": 1.0}
	var s: float = 1.0
	if n > 2:
		s = 0.94 if wide_room > 190.0 else 0.84
	elif wide_room < CARD.x * n + 8.0:
		# Hardly any room (a full hand on a narrow window): smaller rather than over the hand.
		s = clampf(wide_room / (CARD.x * 1.5 + 8.0), 0.6, 1.0)
	var wide: float = CARD.x * s + 8.0
	var step: float = minf(97.0 * s if n <= 2 else 34.0, (wide_room - wide) / maxf(n - 1, 1))
	var last: float = LEFT + wide_room - wide * 0.5 if n <= 2 else LEFT + wide * 0.5 + step * (n - 1)
	return {"mid": Vector2(last - step * back, size.y - 58.0 + 3.0 * back), "deg": deg, "scale": s}


## Two cards with so little room that the first is mostly under the second.
func _squeezed(n: int) -> bool:
	if n < 2:
		return false
	var a: Vector2 = _spot(0, n, false)["mid"]
	var b: Vector2 = _spot(1, n, false)["mid"]
	return b.x - a.x < 66.0


func _pose(k: float) -> void:
	var n: int = items.size()
	var open_: float = smoothstep(0.0, 1.0, _open)
	for i: int in n:
		var id: String = items[i]["id"]
		var c: Control = _cards[id]
		var a: Dictionary = _spot(i, n, false)
		var b: Dictionary = _spot(i, n, true) if n > 2 else a
		var a_mid: Vector2 = a["mid"]
		var b_mid: Vector2 = b["mid"]
		var a_deg: float = a["deg"]
		var a_s: float = a["scale"]
		var b_s: float = b["scale"]
		var up_goal: float = 1.0 if id == _hot and JsonUtil.as_bool(items[i]["ok"]) else (0.5 if id == _hot else 0.0)
		var up: float = lerpf(JsonUtil.as_float(c.get_meta("up", 0.0)), up_goal, minf(k * 1.4, 1.0))
		var mid: Vector2 = a_mid.lerp(b_mid, open_)
		# Out along a curve, not a straight line.
		mid.y -= sin(open_ * PI) * 26.0
		var was: Vector2 = c.get_meta("rest", mid)
		if absf(was.x - mid.x) > 0.5 and _open <= 0.0 and c.has_meta("rest"):
			mid.x = lerpf(was.x, mid.x, k)
		c.set_meta("rest", mid)
		c.set_meta("up", up)
		var s: float = lerpf(a_s, b_s, open_)
		var lift: float = lerpf(LIFT if n <= 2 else LIFT * 0.5, LIFT_OPEN, open_) * up
		c.size = CARD + Vector2(0, lift / s)
		c.pivot_offset = Vector2(CARD.x * 0.5, CARD.y * 0.5 + lift / s)
		c.position = mid - c.pivot_offset
		c.rotation_degrees = lerpf(a_deg, 0.0, up * 0.8)
		c.scale = Vector2.ONE * s
		c.set_meta("mid", mid + Vector2(0, -lift))
		var face: Control = c.get_child(0)
		face.scale = Vector2.ONE * (1.0 + GROW * up)
		var sb: StyleBoxFlat = face.get_theme_stylebox("panel")
		var gold: bool = up > 0.5 and JsonUtil.as_bool(items[i]["ok"])
		var rim: Color = c.get_meta("rim")
		sb.border_color = Palette.GOLD if gold else rim
		sb.set_border_width_all(3 if gold else 2)
		var cover: Control = face.get_node_or_null("Cover") as Control
		if cover != null:
			cover.visible = i < n - 1 and open_ < 0.99 and (n > 2 or _squeezed(n))
			cover.modulate.a = clampf(1.0 - open_ * 1.8, 0.0, 1.0)


func _watch_mouse() -> void:
	if not demo_hot.is_empty():
		_set_hot(demo_hot if _cards.has(demo_hot) else "")
		return
	if not is_visible_in_tree():
		_set_hot("")
		return
	var at: Vector2 = get_local_mouse_position()
	# The one on top first: the last drawn, but the lifted one over all.
	if _cards.has(_hot) and _under(_cards[_hot], at):
		return
	for i: int in range(items.size() - 1, -1, -1):
		var id: String = items[i]["id"]
		if _under(_cards[id], at):
			_set_hot(id)
			return
	_set_hot("")


static func _under(c: Control, at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, c.size).has_point(c.get_transform().affine_inverse() * at)


## The mouse is where the pile lies, or (once it spreads) in its row or on the way there.
func _in_zone(at: Vector2, spread: bool) -> bool:
	if at.x > LEFT - 6.0 and at.x < hand_left - 4.0 and at.y > size.y - (330.0 if spread else 134.0):
		return true
	if not spread:
		return false
	var a: Vector2 = _spot(0, items.size(), true)["mid"]
	var b: Vector2 = _spot(items.size() - 1, items.size(), true)["mid"]
	return Rect2(a.x - 56.0, minf(a.y, b.y) - 100.0, b.x - a.x + 112.0, absf(a.y - b.y) + 172.0).has_point(at)


func _set_hot(id: String) -> void:
	if id == _hot:
		return
	_hot = id
	# The one under the mouse over the others, the rest in their order (by order, not by z: the bands go over them all).
	for i: Dictionary in items:
		_cards[i["id"]].move_to_front()
	if _cards.has(id):
		_cards[id].move_to_front()
	hovered.emit(id)


## The core leaves for `to` on the screen (its hero's ball, the energy dial) from `from`; `held`: it is first held up
## at `show_at` so that the other side can read it. `done` when it is there.
func fly(kind: String, from: Vector2, to: Vector2, show_at: Vector2, held: float, done: Callable = Callable()) -> void:
	var c: Control = _card({"id": "", "kind": kind, "title": CoreLooks.NAMES.get(kind, kind), "note": "CORE", "ok": true, "dim": false})
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.pivot_offset = CARD * 0.5
	c.z_index = 40
	add_child(c)
	c.position = from - CARD * 0.5
	c.scale = Vector2.ONE * (0.2 if held > 0.0 else 1.0 + GROW)
	var t: Tween = c.create_tween()
	if held > 0.0:
		t.tween_property(c, "position", show_at - CARD * 0.5, SHOW_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(c, "scale", Vector2.ONE * 1.45, SHOW_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(held)
	var start: Array[Vector2] = []
	var big: float = 1.45 if held > 0.0 else 1.0 + GROW
	t.tween_method(func(k: float) -> void:
		if start.is_empty():
			start.append(c.position + CARD * 0.5)
		var g: float = k * k
		c.position = start[0].lerp(to, g) + Vector2(0, -90.0 * sin(k * PI)) - CARD * 0.5
		c.scale = Vector2.ONE * lerpf(big, 0.25, g)
		c.rotation_degrees = 200.0 * g, 0.0, 1.0, FLY_TIME)
	t.tween_callback(func() -> void:
		c.queue_free()
		if done.is_valid():
			done.call())


static func tone(kind: String) -> Color:
	return TONES.get(kind, PURPLE)


## One small card: the root keeps still and takes the mouse, only its face rises and grows (as in the hand).
func _card(item: Dictionary) -> Control:
	var id: String = item["id"]
	var kind: String = item["kind"]
	var root := Control.new()
	root.size = CARD
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if JsonUtil.as_bool(item["ok"]) else Control.CURSOR_ARROW
	var rim: Color = tone(kind).lightened(0.25)
	if kind.is_empty():
		rim = item["rim"]
	root.set_meta("rim", rim)
	var face := Panel.new()
	var sb: StyleBoxFlat = UiTheme.box(Color("15120f"), 8, rim, 0, 0)
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 5
	face.add_theme_stylebox_override("panel", sb)
	face.size = CARD
	face.pivot_offset = Vector2(CARD.x * 0.5, CARD.y)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(face)
	if kind.is_empty():
		if item.has("parts"):
			face.add_child(_strips(item, Rect2(2, 2, 90, 72)))
		else:
			var tex: Texture2D = item["tex"]
			face.add_child(_art(tex, Rect2(2, 2, 90, 72)))
		var words: PackedStringArray = str(item["title"]).to_upper().split(" ")
		var one: String = words[0]
		var two: String = " ".join(words.slice(1))
		if words.size() > 2 and one.length() + words[1].length() < 13:
			one += " " + words[1]
			two = " ".join(words.slice(2))
		_line(face, one, 13, 76.0, Palette.FG)
		_line(face, two, 13, 91.0, Palette.FG)
		_line(face, str(item["note"]), 11, 110.0, Palette.MUTED)
	else:
		var ground := Panel.new()
		var gb: StyleBoxFlat = UiTheme.box(tone(kind), 0, Color(0, 0, 0, 0), 0, 0)
		gb.corner_radius_top_left = 6
		gb.corner_radius_top_right = 6
		ground.add_theme_stylebox_override("panel", gb)
		ground.position = Vector2(2, 2)
		ground.size = Vector2(90, 72)
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(ground)
		face.add_child(sign_of(kind, 60.0, Vector2(47.0 - 60.0 * 0.433, 8)))
		_line(face, str(item["title"]), 17 if str(item["title"]).length() < 11 else 13, 77.0, Palette.FG)
		_line(face, str(item["note"]), 12 if str(item["note"]).length() < 14 else 10, 101.0, Palette.MUTED)
	face.add_child(_cover(item))
	if item.has("cost"):
		face.add_child(Price.new(JsonUtil.as_int(item["cost"])))
	if JsonUtil.as_bool(item["dim"]):
		root.modulate = Color(0.5, 0.5, 0.5)
	elif not JsonUtil.as_bool(item["ok"]):
		root.modulate = Color(0.45, 0.45, 0.45)
	if not id.is_empty():
		root.gui_input.connect(func(e: InputEvent) -> void:
			var mb := e as InputEventMouseButton
			if mb == null or not mb.pressed:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				root.accept_event()
				used.emit(id)
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				root.accept_event()
				looked_at.emit(id))
	return root


## What shows of a card pushed under another: only its colour and its sign, in the strip that stays in sight.
func _cover(item: Dictionary) -> Panel:
	var kind: String = item["kind"]
	var c := Panel.new()
	c.name = "Cover"
	c.visible = false
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat
	if kind.is_empty():
		var rim: Color = item["rim"]
		sb = UiTheme.box(Color("15120f"), 9, rim, 0, 0)
	else:
		sb = UiTheme.box(tone(kind), 9, tone(kind).lightened(0.35), 0, 0)
	sb.set_border_width_all(4)
	c.add_theme_stylebox_override("panel", sb)
	c.size = CARD
	if kind.is_empty():
		if item.has("parts"):
			c.add_child(_strips(item, Rect2(4, 4, 86, 124)))
		else:
			var tex: Texture2D = item["tex"]
			c.add_child(_art(tex, Rect2(4, 4, 86, 124)))
	else:
		c.add_child(sign_of(kind, 30.0, Vector2(5, 14)))
	return c


static func sign_of(kind: String, height: float, at: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = CoreLooks.face(kind)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = at
	t.size = Vector2(height * 0.866, height)
	return t


## The cards of a table combo as slanted strips side by side, a gold line between them.
class Strips extends Control:
	const LEAN: float = 7.0
	var pics: Array[Texture2D] = []

	func _draw() -> void:
		var n: int = pics.size()
		var w: float = size.x / n
		for i: int in n:
			var a: float = 0.0 if i == 0 else LEAN
			var b: float = 0.0 if i == n - 1 else LEAN
			var p := PackedVector2Array([Vector2(w * i + a, 0), Vector2(w * (i + 1) + b, 0), Vector2(w * (i + 1) - b, size.y), Vector2(w * i - a, size.y)])
			if pics[i] == null:
				draw_colored_polygon(p, Color("2a2520"))
			else:
				var wide := Vector2(w + LEAN * 2.0, size.y)
				var r: Rect2 = HeroSlice.card_art_region(pics[i], wide.x / wide.y)
				var uv := PackedVector2Array()
				for v: Vector2 in p:
					uv.append(r.position + Vector2((v.x - w * i + LEAN) / wide.x, v.y / wide.y) * r.size)
				draw_colored_polygon(p, Color.WHITE, uv, pics[i])
			if i > 0:
				draw_line(p[0], p[3], Palette.GOLD, 1.8, true)


## The price of a table combo, in the corner like the one of a card in the hand.
class Price extends Control:
	var cost: int = 0

	func _init(price: int = 0) -> void:
		cost = price
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var at := Vector2(4, 4)
		for ring: Array in [[20.0, Color("111111")], [16.0, Palette.GOLD]]:
			var r: float = ring[0]
			var ink: Color = ring[1]
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), ink)
		var f: Font = UiTheme.display_heavy()
		var t: String = str(cost)
		var w: float = f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		draw_string(f, at + Vector2(-w * 0.5, 7), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("111111"))


static func _strips(item: Dictionary, box: Rect2) -> Strips:
	var s := Strips.new()
	s.pics.assign(JsonUtil.as_array(item["parts"]))
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.position = box.position
	s.size = box.size
	return s


static func _art(tex: Texture2D, box: Rect2) -> TextureRect:
	var t := TextureRect.new()
	if tex != null:
		var part := AtlasTexture.new()
		part.atlas = tex
		var r: Rect2 = HeroSlice.card_art_region(tex, box.size.x / box.size.y)
		part.region = Rect2(r.position * tex.get_size(), r.size * tex.get_size())
		t.texture = part
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = box.position
	t.size = box.size
	return t


static func _line(to: Control, text: String, px: int, y: float, color: Color) -> void:
	var l: Label = UiTheme.label(text, px, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to.add_child(l)
	l.position = Vector2(2, y)
	l.size = Vector2(CARD.x - 4.0, px + 7.0)
