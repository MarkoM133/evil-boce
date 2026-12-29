class_name BugBox
extends Control
## The bug report box (F8, Marko 2026-12-13, mockup B+A in docs/private/mockups/bug-report): big in the
## middle with the screenshot and the last seconds, or as a card in the bottom right corner under the right
## column so the table and the folded stage box stay in view. Tab or its button switches; the game keeps
## the last choice. Enter saves, Shift+Enter is a new line, Esc saves with no note (it can be added at the
## end of the match); DISCARD, clicked twice, throws the report away. `review` is the same box on the end screen: the note edited, or the report deleted.

signal finished(note: String)
signal deleted

const BIG_W: int = 640
const CORNER_W: int = 434

var where: String = ""
var shot: Texture2D
var clip: Array[Texture2D] = []
var note: String = ""
## "PAUSED" in a local match, "" online (the match goes on).
var paused_text: String = ""
var review: bool = false
var corner: bool = false
## False outside a played match (menus, a replay): only the big box, no corner card and no Tab.
var can_dock: bool = true
## Returns the y the corner card may start at (under the right column).
var corner_top: Callable

var _note: TextEdit
var _panel: PanelContainer
var _image: TextureRect
var _play: int = -1
var _play_t: float = 0.0
var _delete_armed: bool = false


func _ready() -> void:
	if not can_dock:
		corner = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	if _note != null:
		note = _note.text
	for c: Node in get_children():
		c.queue_free()
	_note = null
	_image = null
	_play = -1
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.25 if corner and not review else 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	if corner and not review:
		_build_corner()
	else:
		_build_big()
	_note.grab_focus.call_deferred()
	_note.set_caret_line.call_deferred(_note.get_line_count() - 1)
	_note.set_caret_column.call_deferred(_note.get_line(_note.get_line_count() - 1).length())
	_place.call_deferred()


func _build_big() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Palette.PANEL_SOLID, 0, Color(0, 0, 0, 0), 26, 18))
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(UiTheme.label("BUG REPORT" if review else "REPORT A BUG", 34, Palette.FG))
	head.add_child(_spacer())
	if not paused_text.is_empty():
		head.add_child(UiTheme.label(paused_text, 16, Palette.MUTED))
	if not review and can_dock:
		var dock := _button("◲  TO CORNER · TAB", false, 15)
		dock.pressed.connect(_toggle)
		head.add_child(dock)
	col.add_child(head)
	col.add_child(UiTheme.label(where, 15, Palette.MUTED, false))
	_image = _thumb(shot, BIG_W, int(BIG_W * 9.0 / 16.0))
	_image.mouse_filter = Control.MOUSE_FILTER_STOP
	_image.tooltip_text = "Click: play the last seconds" if not clip.is_empty() else ""
	_image.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_toggle_play())
	col.add_child(_image)
	if not clip.is_empty():
		var film := HBoxContainer.new()
		film.add_theme_constant_override("separation", 6)
		var play := _button("▶  LAST %d S" % roundi(clip.size() / BugClip.FPS), false, 14)
		play.pressed.connect(_toggle_play)
		film.add_child(play)
		var n: int = mini(5, clip.size())
		for i: int in n:
			var idx: int = roundi(float(i) * float(clip.size() - 1) / maxf(1.0, float(n - 1)))
			film.add_child(_thumb(clip[idx], 92, 52))
		col.add_child(film)
	elif not review:
		col.add_child(UiTheme.label("No clip: Settings › Interface › Bug report clip is off", 14, Palette.MUTED, false))
	_note = _note_edit(3, BIG_W)
	col.add_child(_note)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	var save := _button("SAVE  ·  ENTER", true, 20)
	save.pressed.connect(_save)
	btns.add_child(save)
	if review:
		btns.add_child(_delete_button("DELETE", 20))
		var close := _button("CLOSE  ·  ESC", false, 20)
		close.pressed.connect(_later)
		btns.add_child(close)
	else:
		var later := _button("NOTE LATER  ·  ESC", false, 20)
		later.pressed.connect(_later)
		btns.add_child(later)
		btns.add_child(_spacer())
		btns.add_child(_delete_button("DISCARD", 20))
	col.add_child(btns)


func _build_corner() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Palette.PANEL_SOLID, 0, Palette.ACCENT, 18, 14))
	_panel.custom_minimum_size.x = CORNER_W + 36
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_chip("BUG · F8"))
	head.add_child(UiTheme.label(where, 15, Palette.MUTED, false))
	head.add_child(_spacer())
	if not paused_text.is_empty():
		head.add_child(UiTheme.label("PAUSED", 15, Palette.MUTED))
	var big := _button("▣  TAB", false, 14)
	big.tooltip_text = "Open big"
	big.pressed.connect(_toggle)
	head.add_child(big)
	col.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_thumb(shot, 176, 99))
	var info := VBoxContainer.new()
	info.add_child(UiTheme.label("Screenshot  ✓", 15, Palette.HEAL, false))
	if clip.is_empty():
		info.add_child(UiTheme.label("Last 10 s  (off)", 15, Palette.MUTED, false))
	else:
		info.add_child(UiTheme.label("Last %d s  ✓" % roundi(clip.size() / BugClip.FPS), 15, Palette.HEAL, false))
	info.add_child(UiTheme.label("Replay moment  ✓", 15, Palette.HEAL, false))
	row.add_child(info)
	col.add_child(row)
	_note = _note_edit(3, CORNER_W)
	col.add_child(_note)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	var save := _button("SAVE  ·  ENTER", true, 18)
	save.pressed.connect(_save)
	btns.add_child(save)
	var later := _button("NOTE LATER  ·  ESC", false, 18)
	later.pressed.connect(_later)
	btns.add_child(later)
	btns.add_child(_spacer())
	btns.add_child(_delete_button("DISCARD", 18))
	col.add_child(btns)


## Throws the report away on the second click (no dialog in the way).
func _delete_button(text: String, px: int) -> Button:
	_delete_armed = false
	var del: Button = _button(text, false, px)
	del.pressed.connect(func() -> void:
		if not _delete_armed:
			_delete_armed = true
			del.text = "SURE?"
			return
		deleted.emit())
	return del


## Big: in the middle. Corner: right edge, under the right column (Marko 2026-12-13: never over the folded
## stage box); when it does not fit there it goes down to the bottom of the screen.
func _place() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	_panel.reset_size()
	var vp: Vector2 = size if size != Vector2.ZERO else get_viewport_rect().size
	if not corner or review:
		_panel.position = ((vp - _panel.size) / 2.0).floor()
		return
	var top: float = 96.0
	if corner_top.is_valid():
		top = maxf(top, JsonUtil.as_float(corner_top.call()) + 12.0)
	if top + _panel.size.y > vp.y - 12.0:
		top = maxf(12.0, vp.y - _panel.size.y - 12.0)
	_panel.position = Vector2(vp.x - _panel.size.x - 24.0, top).floor()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_TAB and not review and can_dock:
		_toggle()
	elif (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not k.shift_pressed:
		_save()
	elif GameSettings.logical_key(k.keycode) == KEY_ESCAPE:
		_later()
	elif GameSettings.logical_key(k.keycode) == KEY_F8:
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _play < 0 or _image == null:
		return
	_play_t += RealTime.step(delta)
	if _play_t < 1.0 / BugClip.FPS:
		return
	_play_t = 0.0
	_play += 1
	if _play >= clip.size():
		_play = -1
		_image.texture = shot
		return
	_image.texture = clip[_play]


func _toggle_play() -> void:
	if clip.is_empty() or _image == null:
		return
	if _play >= 0:
		_play = -1
		_image.texture = shot
		return
	_play = 0
	_play_t = 0.0
	_image.texture = clip[0]


func _toggle() -> void:
	corner = not corner
	GameSettings.set_value("display", "bug_corner", corner)
	_build()


func _save() -> void:
	finished.emit(_note.text.strip_edges() if _note != null else note)


## Esc: saved with the note as it is (in review: closed with nothing changed).
func _later() -> void:
	finished.emit(note if review else (_note.text.strip_edges() if _note != null else ""))


func _note_edit(lines: int, w: int) -> TextEdit:
	var t := TextEdit.new()
	t.text = note
	t.placeholder_text = "What went wrong? (Enter saves, Shift+Enter new line)"
	t.custom_minimum_size = Vector2(w, 26 * lines + 16)
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.add_theme_font_size_override("font_size", 17)
	t.add_theme_stylebox_override("normal", UiTheme.box(Color("0c0c0c"), 0, Palette.LINE, 12, 8))
	t.add_theme_stylebox_override("focus", UiTheme.box(Color("0c0c0c"), 0, Palette.GOLD, 12, 8))
	return t


static func _thumb(tex: Texture2D, w: int, h: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.custom_minimum_size = Vector2(w, h)
	t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func _chip(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.slant(Palette.ACCENT, 14, 4))
	p.add_child(UiTheme.label(text, 16, Palette.FG))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


static func _button(text: String, primary: bool, font: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font)
	if primary:
		b.theme_type_variation = &"Primary"
	return b


static func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s
