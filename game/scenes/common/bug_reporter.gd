extends Node
## F8 on every screen (Marko 2026-12-13): the autoload `BugReporter`. It keeps the last seconds of the screen
## across scene changes (BugClip) and, outside a running match, writes the report and shows the same big box
## the table uses (BugBox, without the corner card). The match handles F8 itself while it is played (corner
## card, online pause, the end-of-match row); a replay and the end screen come here.
## A screen may say more: `bug_where() -> String` ("DECKS › Baran") and `bug_info() -> Dictionary`.

const SCENE_NAMES: Dictionary[String, String] = {
	"res://scenes/menu/main_menu.tscn": "MAIN MENU",
	"res://scenes/menu/play_menu.tscn": "PLAY",
	"res://scenes/menu/settings_menu.tscn": "SETTINGS",
	"res://scenes/decks/decks_menu.tscn": "DECKS",
	"res://scenes/net/lobby.tscn": "LOBBY",
	"res://scenes/replays/replays_menu.tscn": "REPLAYS",
	"res://scenes/match/draft.tscn": "DRAFT",
	"res://scenes/match/match_setup.tscn": "MATCH SETUP",
	"res://scenes/match/match.tscn": "MATCH",
}

var clip: BugClip
## Set by the match every frame while its own box is open, so the clip does not film the box.
var hold: bool = false
## Tests and screenshots write their reports here instead of the shared folder.
var base_override: String = ""

var _layer: CanvasLayer
var _box: BugBox
var _toast: Label
var _toast_t: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	clip = BugClip.new()
	add_child(clip)
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)


func _process(delta: float) -> void:
	clip.paused = hold or _box != null
	hold = false
	if _toast != null:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
		if _toast_t <= 0.0:
			_toast.queue_free()
			_toast = null


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or _box != null:
		return
	if GameSettings.logical_key(k.keycode) == KEY_F8:
		get_viewport().set_input_as_handled()
		report()


func is_open() -> bool:
	return _box != null


## Where the report was made: the screen's own words, or its name.
func where() -> String:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return "?"
	if scene.has_method("bug_where"):
		return str(scene.call("bug_where"))
	return SCENE_NAMES.get(scene.scene_file_path, scene.name.to_upper())


func shared_base() -> String:
	if not base_override.is_empty():
		return base_override
	return BugReports.root(GameSettings.data_path())


## The fields every report has; the screen adds its own with `bug_info()`.
func base_info(where_text: String) -> Dictionary:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return {
		"at": Time.get_datetime_string_from_system(true) + "Z",
		"player": GameSettings.player_name(),
		"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"cards_version": cards_version(),
		"where": where_text,
		"window": [size.x, size.y],
	}


## The version of the cards in the shared folder, read from the file (a menu has no CardDb of its own).
static func cards_version() -> int:
	var path: String = GameSettings.data_path().path_join("data/cards.json")
	if not FileAccess.file_exists(path):
		return 0
	return JsonUtil.as_int(JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(path))).get("version", 0))


## F8 outside a played match: the screen, the last seconds, the log; then the box for a note.
func report() -> void:
	if _box != null:
		return
	var shot: Image = get_viewport().get_texture().get_image()
	var frames: Array[Image] = clip.frames.duplicate() if GameSettings.bug_clip() else ([] as Array[Image])
	var where_text: String = where()
	var info: Dictionary = base_info(where_text)
	var scene: Node = get_tree().current_scene
	var replay: Dictionary = {}
	if scene != null and scene.has_method("bug_info"):
		var more: Dictionary = JsonUtil.as_dict(scene.call("bug_info"))
		replay = JsonUtil.as_dict(more.get("replay_record", {}))
		more.erase("replay_record")
		info.merge(more, true)
	var dir: String = BugReports.create(shared_base(), BugReports.folder_name(Time.get_datetime_dict_from_system(), GameSettings.player_name()),
			info, shot, frames, replay, BugReports.log_tail())
	if dir.is_empty():
		toast("Could not save the bug report")
		return
	var clip_tex: Array[Texture2D] = []
	for img: Image in frames:
		clip_tex.append(ImageTexture.create_from_image(img))
	_box = BugBox.new()
	_box.where = where_text
	_box.shot = ImageTexture.create_from_image(shot)
	_box.clip = clip_tex
	_box.can_dock = false
	_box.theme = UiTheme.get_theme()
	_box.finished.connect(func(note: String) -> void:
		BugReports.set_note(dir, note)
		_close()
		toast("Bug saved"))
	_layer.add_child(_box)


func _close() -> void:
	if _box != null:
		_box.queue_free()
	_box = null


func toast(text: String) -> void:
	if _toast != null:
		_toast.queue_free()
	var panel_text: String = "  %s  " % text
	_toast = UiTheme.label(panel_text, 22, Palette.GOLD)
	_toast.theme = UiTheme.get_theme()
	_toast.add_theme_stylebox_override("normal", UiTheme.box(Palette.PANEL_SOLID, 0, Color(0, 0, 0, 0), 16, 10))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast.position.y -= 60
	_layer.add_child(_toast)
	_toast_t = 2.5
