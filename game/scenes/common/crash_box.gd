class_name CrashBox
extends Control
## The offer after a crash (Marko 2026-12-13, C1): when the last session did not close cleanly, the main menu
## opens this box once: when and where it went, the last lines of that session's log, what goes with the
## report, a note. REPORT saves it to the shared folder like an F8 report; IGNORE forgets it.

signal reported(note: String)
signal ignored

## "TODAY 21:14  ·  TURN 4  ·  BATTLE  ·  v0.10.0"
var when: String = ""
var log_lines: PackedStringArray = []
var has_match: bool = false

var _note: TextEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(Palette.PANEL_SOLID, 0, Color(0, 0, 0, 0), 26, 18))
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(BugBox._chip("CRASH"))
	head.add_child(UiTheme.label("THE GAME CLOSED LAST TIME", 34, Palette.FG))
	col.add_child(head)
	col.add_child(UiTheme.label(when, 18, Palette.MUTED))
	var logp := PanelContainer.new()
	logp.add_theme_stylebox_override("panel", UiTheme.box(Color(0, 0, 0, 0.45), 0, Color(0, 0, 0, 0), 16, 12))
	logp.custom_minimum_size = Vector2(640, 0)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	lines.add_child(UiTheme.label("THE LAST LINES OF THE LOG", 14, Palette.GOLD))
	if log_lines.is_empty():
		lines.add_child(UiTheme.label("No log was found.", 15, Palette.MUTED, false))
	for l: String in log_lines:
		var line: Label = UiTheme.label(l, 15, Palette.ACCENT if _is_error(l) else Palette.MUTED, false)
		line.custom_minimum_size.x = 640
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(line)
	logp.add_child(lines)
	col.add_child(logp)
	var goes: String = "✓ Log   " + ("✓ The match up to the last move   " if has_match else "") + "✗ No screenshot (the game was gone)"
	col.add_child(UiTheme.label(goes, 15, Palette.MUTED, false))
	_note = TextEdit.new()
	_note.placeholder_text = "What were you doing just before? (optional)"
	_note.custom_minimum_size = Vector2(640, 86)
	_note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note.add_theme_font_size_override("font_size", 17)
	col.add_child(_note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var report := BugBox._button("REPORT  ·  ENTER", true, 22)
	report.pressed.connect(_report)
	row.add_child(report)
	var ignore := BugBox._button("IGNORE  ·  ESC", false, 22)
	ignore.pressed.connect(func() -> void: ignored.emit())
	row.add_child(ignore)
	col.add_child(row)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_note.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not k.shift_pressed:
		_report()
	elif GameSettings.logical_key(k.keycode) == KEY_ESCAPE:
		ignored.emit()
	elif GameSettings.logical_key(k.keycode) == KEY_F8:
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _report() -> void:
	reported.emit(_note.text.strip_edges() if _note != null else "")


static func _is_error(line: String) -> bool:
	var l: String = line.strip_edges()
	return l.begins_with("ERROR") or l.begins_with("SCRIPT ERROR") or l.begins_with("USER ERROR") or l.begins_with("at:") \
			or l.begins_with("CrashHandlerException") or l.begins_with("[")
