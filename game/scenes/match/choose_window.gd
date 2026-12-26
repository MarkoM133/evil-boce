class_name ChooseWindow
extends Control
## CHOOSE ONE (Marko 2026-12-26, pick C2): the card on the left, a row for every option on the right. A row says what
## it changes for each side: a portrait in the player's colour, what goes up or down, and from what to what. An option
## no numbers stand for is a short sentence. The gold edge is what can be clicked. MatchHud says when it goes.

signal picked(index: int)
signal card_input(event: InputEvent)

const CARD := Vector2(243, 340)
const LOST := Color("ff5a4a")
const WON := Color("4fd06f")
## Room for the rows, and the least of it one row takes.
const ROWS_H: float = 268.0
const ROW_W: float = 512.0
const GAP: float = 12.0
const LEAST: float = 46.0
const LEAST_FULL: float = 94.0

## The option clicked, -1 before that.
var pick: int = -1
var _hud: MatchHud
var _page: Control
var _rest: Array[Control] = []
## [box, its frame, option index, can it be done]
var _rows: Array[Array] = []
var _hot: int = -1
var _t: float = 0.0
var _t_gone: float = -1.0
var _t_pick: float = 0.0


## `options`: [{"text", "rows", "error"}], as FxRuntime tells them; `order`: in which order they stand.
func setup(hud: MatchHud, who: int, card_id: String, kicker: String, title: String, options: Array[Dictionary], order: Array[int]) -> void:
	_hud = hud
	size = hud.size
	mouse_filter = MOUSE_FILTER_IGNORE
	_page = Film.layer(self)
	_page.position = ((size - Film.PAGE) * 0.5).round()
	var n: int = options.size()
	var least: float = LEAST
	for o: Dictionary in options:
		if not JsonUtil.as_array(o.get("rows", [])).is_empty():
			least = LEAST_FULL
	var rows_h: float = maxf(ROWS_H, least * n + GAP * (n - 1))
	var tex: Texture2D = null
	if hud.db != null and not card_id.is_empty():
		tex = hud.db.large(card_id)
		if tex == null:
			tex = hud.db.thumb(card_id)
	var wide: float = 820.0 if tex != null else ROW_W + 48.0
	var r := Rect2(800.0 - wide * 0.5, 460.0 - (rows_h + 112.0) * 0.5, wide, rows_h + 112.0)
	var line: Color = Palette.team(hud.state.team_of(who))
	var back: Control = Film.ink(_page, func(c: Control) -> void:
		c.draw_rect(Rect2(Vector2.ZERO, r.size), Film.BLACK)
		c.draw_rect(Rect2(0, 0, r.size.x, 5), line))
	back.position = r.position
	back.size = r.size
	back.mouse_filter = MOUSE_FILTER_STOP
	_rest.append(back)
	if tex != null:
		var a: float = float(tex.get_width()) / tex.get_height()
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.size = Vector2(CARD.y * a, CARD.y) if a < CARD.x / CARD.y else Vector2(CARD.x, CARD.x / a)
		pic.material = MatchHud.round_corners(a)
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = MOUSE_FILTER_STOP
		pic.gui_input.connect(func(e: InputEvent) -> void: card_input.emit(e))
		_page.add_child(pic)
		Film.at_mid(pic, Vector2(r.position.x + 20.0 + CARD.x * 0.5, r.get_center().y + 3.0))
		_rest.append(pic)
	var x: float = r.end.x - 18.0 - ROW_W
	_word(kicker, 18, Film.GREY, Vector2(x, r.position.y + 18.0))
	_word(title, Film.fit(title, 38, ROW_W), Palette.FG, Vector2(x, r.position.y + 36.0))
	var h: float = (rows_h - GAP * (n - 1)) / n
	for i: int in n:
		_row(options[order[i]], order[i], Rect2(x, r.position.y + 96.0 + i * (h + GAP), ROW_W, h))
	_draw_now()


func _word(text: String, size_: int, col: Color, at: Vector2) -> void:
	var l: Label = UiTheme.label(text, size_, col)
	l.position = at
	l.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(l)
	_rest.append(l)


func _row(o: Dictionary, index: int, r: Rect2) -> void:
	var can: bool = str(o.get("error", "")).is_empty()
	var box := Control.new()
	box.position = r.position
	box.size = r.size
	box.pivot_offset = r.size * 0.5
	_page.add_child(box)
	var frame: Control = Film.ink(box, func(c: Control) -> void:
		var on: bool = can and (_hot == index or pick == index)
		c.draw_rect(Rect2(Vector2.ZERO, r.size), Color("2b2417") if on else Color("141210"))
		c.draw_rect(Rect2(Vector2.ZERO, r.size), Palette.GOLD if can else Film.RIM, false, 5.0 if on else 2.0))
	frame.size = r.size
	if can:
		box.mouse_filter = MOUSE_FILTER_STOP
		box.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		box.mouse_entered.connect(func() -> void: _hot = index)
		box.mouse_exited.connect(func() -> void:
			if _hot == index:
				_hot = -1)
		box.gui_input.connect(func(e: InputEvent) -> void:
			var mb := e as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and pick < 0 and _t_gone < 0.0:
				choose(index))
	var cells: Array = JsonUtil.as_array(o.get("rows", []))
	if cells.is_empty() or cells.size() > 2:
		var text: String = str(o.get("text", ""))
		var l: Label = UiTheme.label(text if can else "%s\nNot possible now" % text, 24 if text.length() < 60 and can else 19, Palette.FG if can else Film.GREY)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = MOUSE_FILTER_IGNORE
		# Without this it is first as tall as its words one under another, and stays so.
		l.clip_text = true
		l.position = Vector2(18, 4)
		l.size = r.size - Vector2(36, 8)
		box.add_child(l)
	else:
		for k: int in cells.size():
			_cell(box, JsonUtil.as_dict(cells[k]), Rect2(r.size.x * 0.5 * k, 0, r.size.x * 0.5, r.size.y))
		if cells.size() == 2:
			var cut: Control = Film.ink(box, func(c: Control) -> void:
				c.draw_line(Vector2(r.size.x * 0.5, 16), Vector2(r.size.x * 0.5, r.size.y - 16), Film.RIM, 2.0))
			cut.size = r.size
	_rows.append([box, frame, index, can])


## What one option does to one side.
func _cell(box: Control, d: Dictionary, r: Rect2) -> void:
	var heroes: Array[HeroState] = []
	var called: String = ""
	if d.has("player"):
		var slot: int = JsonUtil.as_int(d["player"])
		called = _hud.side_name(slot)
		var h: HeroState = _hud.face_of(slot)
		if h != null:
			heroes.append(h)
	elif d.has("hero"):
		heroes.append(_hud.state.hero(str(d["hero"])))
		called = _hud.hero_name(heroes[0]).to_upper()
	else:
		called = "ONE OF THESE"
		for id: String in JsonUtil.as_strings(d.get("heroes", [])).slice(0, 3):
			heroes.append(_hud.state.hero(id))
	var tall: float = minf(r.size.y - 30.0, 74.0)
	var each: float = 84.0 if heroes.size() < 2 else (84.0 + 12.0 * (heroes.size() - 1)) / heroes.size()
	for i: int in heroes.size():
		var pic: Control = Film.tile(box, _hud, heroes[i], Vector2(each, tall), Palette.team(_hud.state.team_of(heroes[i].owner)))
		pic.position = r.position + Vector2(24.0 + i * (each - 12.0), (r.size.y - tall) * 0.5)
	var x: float = r.position.x + 124.0
	var mid: float = r.get_center().y
	var room: float = r.end.x - x - 8.0
	var what: String = str(d.get("what", ""))
	var by: int = JsonUtil.as_int(d["by"]) if d.has("by") else JsonUtil.as_int(d.get("to", 0)) - JsonUtil.as_int(d.get("from", 0))
	var big: String = "%s %+d" % [what, by] if by != 0 else "NO CHANGE"
	_say(box, called, Film.fit(called, 17, room), Film.GREY, Vector2(x, mid - 41.0))
	_say(box, big, Film.fit(big, 28, room), (WON if by > 0 else LOST) if by != 0 else Film.GREY, Vector2(x, mid - 23.0))
	var low: String = "PICKED NEXT"
	if not d.has("by"):
		var to: int = JsonUtil.as_int(d.get("to", 0))
		low = "%d  >  %s" % [JsonUtil.as_int(d.get("from", 0)), "KO" if what == "HP" and to <= 0 else str(to)] if by != 0 else "%s %d" % [what, to]
	_say(box, low, 18, Palette.FG, Vector2(x, mid + 15.0))


func _say(box: Control, text: String, size_: int, col: Color, at: Vector2) -> void:
	var l: Label = UiTheme.label(text, size_, col)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.position = at
	box.add_child(l)


## The option is taken: it flashes, the rest goes.
func choose(index: int) -> void:
	pick = index
	_t_pick = 0.0
	picked.emit(index)


## The answer did not go through: everything back.
func unpick() -> void:
	pick = -1


## Off the screen, and gone.
func leave() -> void:
	if _t_gone < 0.0:
		_t_gone = 0.0
		mouse_filter = MOUSE_FILTER_IGNORE
		for c: Control in _rest:
			c.mouse_filter = MOUSE_FILTER_IGNORE
		for r: Array in _rows:
			var box: Control = r[0]
			box.mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var step: float = delta / maxf(GameSettings.anim_scale(), 0.01)
	_t += step
	if pick >= 0:
		_t_pick += step
	if _t_gone >= 0.0:
		_t_gone += step
		if _t_gone > (0.6 if pick >= 0 else 0.15):
			queue_free()
			return
	_draw_now()


func _draw_now() -> void:
	# One that was picked stays a moment, one that has to make way goes at once.
	var go: float = 0.0
	if _t_gone >= 0.0:
		go = Film.ease01(_t_gone, 0.35, 0.22) if pick >= 0 else Film.ease01(_t_gone, 0.0, 0.14)
	var there: float = Film.ease01(_t, 0.0, 0.22)
	for c: Control in _rest:
		c.modulate.a = there * (1.0 - go)
	for i: int in _rows.size():
		var box: Control = _rows[i][0]
		var frame: Control = _rows[i][1]
		var index: int = _rows[i][2]
		var x: float = Film.ease01(_t, 0.10 + i * 0.07, 0.26)
		var s: float = lerpf(0.8, 1.0, Film.out_back(x))
		if pick == index:
			s *= 1.0 + 0.06 * sin(Film.ease01(_t_pick, 0.0, 0.3) * PI)
		elif _hot == index and pick < 0:
			s *= 1.02
		box.scale = Vector2.ONE * s
		box.modulate = Color(1, 1, 1, x * (1.0 - go) * (1.0 if pick < 0 or pick == index else 1.0 - Film.ease01(_t_pick, 0.0, 0.15) * 0.75))
		if pick == index:
			box.modulate.v = 1.0 + 0.9 * exp(-_t_pick * 9.0)
		frame.queue_redraw()
