extends Node
## F8 on every screen (Marko 2026-12-13): the autoload `BugReporter`. It keeps the last seconds of the screen
## across scene changes (BugClip) and, outside a running match, writes the report and shows the same big box
## the table uses (BugBox, without the corner card). The match handles F8 itself while it is played (corner
## card, online pause, the end-of-match row); a replay and the end screen come here.
## A screen may say more: `bug_where() -> String` ("DECKS › Baran") and `bug_info() -> Dictionary`.
##
## A crash (Marko 2026-12-13, C1): while the game runs, user://session.json says it is running, where and
## when it last was; a clean quit removes it. Found at the next start, the main menu offers a report of it
## (CrashBox) with that session's log and the match it was in.

const SESSION: String = "user://session.json"
## Seconds between the session file's updates.
const BEAT: float = 5.0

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
## Watching for a crash: only the real game (a window, no -s script: not the tests or tools).
var _armed: bool = false
var _session: Dictionary = {}
var _beat: float = 0.0
## The last session, when it did not close cleanly; offered once in the main menu.
var _crashed: Dictionary = {}
var _crash_box: CrashBox


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	clip = BugClip.new()
	add_child(clip)
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_armed = DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("-s") \
			and not OS.get_cmdline_args().has("--script")
	if _armed:
		if FileAccess.file_exists(SESSION):
			_crashed = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(SESSION)))
		_session = {"started": Time.get_unix_time_from_system(), "version": str(ProjectSettings.get_setting("application/config/version", "")),
			"where": "", "updated": Time.get_unix_time_from_system()}
		_write_session()


func _exit_tree() -> void:
	if _armed and FileAccess.file_exists(SESSION):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION))


func _process(game_delta: float) -> void:
	var delta: float = RealTime.step(game_delta)
	clip.paused = hold or _box != null or _crash_box != null
	hold = false
	if _armed:
		_beat -= delta
		if _beat <= 0.0:
			_beat = BEAT
			_session["where"] = where()
			_session["updated"] = Time.get_unix_time_from_system()
			_write_session()
		if not _crashed.is_empty() and _crash_box == null and _box == null and _menu_ready():
			_offer_crash()
	if _toast != null:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
		if _toast_t <= 0.0:
			_toast.queue_free()
			_toast = null


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or _box != null or _crash_box != null:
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
	_box.deleted.connect(func() -> void:
		BugReports.delete(dir)
		_close()
		toast("Bug report deleted"))
	_layer.add_child(_box)


func _write_session() -> void:
	var f: FileAccess = FileAccess.open(SESSION, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_session))


## The main menu is up and its splash is gone.
func _menu_ready() -> bool:
	var scene: Node = get_tree().current_scene
	if scene == null or scene.scene_file_path != "res://scenes/menu/main_menu.tscn":
		return false
	for c: Node in scene.get_children():
		if c is Splash:
			return false
	return true


## The log of the session that crashed: of the older logs Godot keeps (it renames godot.log at each start),
## the one last written nearest to the crashed session's last beat (tools and tests write logs too).
static func crashed_log(updated: float) -> String:
	var dir: String = "user://logs"
	var best: String = ""
	var best_d: float = INF
	for name: String in DirAccess.get_files_at(dir):
		if name == "godot.log" or not name.ends_with(".log"):
			continue
		var path: String = dir.path_join(name)
		var t: float = float(FileAccess.get_modified_time(path))
		if t + 2.0 < updated:
			continue
		var d: float = absf(t - updated)
		if d < best_d:
			best_d = d
			best = path
	if best.is_empty():
		return ""
	var all: PackedStringArray = FileAccess.get_file_as_string(best).split("\n")
	return "\n".join(all.slice(maxi(0, all.size() - 300)))


## "TODAY 21:14", "12.12. 21:14".
static func when_text(unix: float) -> String:
	var bias: int = JsonUtil.as_int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(int(unix) + bias)
	var now: Dictionary = Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + bias)
	var day: String = "TODAY" if d["day"] == now["day"] and d["month"] == now["month"] and d["year"] == now["year"] \
			else "%d.%d." % [d["day"], d["month"]]
	return "%s %02d:%02d" % [day, d["hour"], d["minute"]]


func _offer_crash() -> void:
	var last: Dictionary = _crashed
	_crashed = {}
	var updated: float = JsonUtil.as_float(last.get("updated", 0.0))
	var log_text: String = crashed_log(updated)
	var lines: PackedStringArray = []
	for l: String in log_text.split("\n"):
		if not l.strip_edges().is_empty():
			lines.append(l)
	lines = lines.slice(maxi(0, lines.size() - 8))
	# The match that was going on: written after every move, so it is there if the crash came in a match.
	var replay: Dictionary = {}
	for path: String in [ReplayStore.CURRENT_SAVE, ReplayStore.CURRENT_ONLINE]:
		if FileAccess.file_exists(path) and float(FileAccess.get_modified_time(path)) + 2.0 >= JsonUtil.as_float(last.get("started", 0.0)):
			replay = JsonUtil.parse_record(FileAccess.get_file_as_string(path))
	var where_text: String = str(last.get("where", ""))
	var parts: PackedStringArray = [when_text(updated)]
	if not where_text.is_empty():
		parts.append(where_text)
	parts.append("v" + str(last.get("version", "")))
	_crash_box = CrashBox.new()
	_crash_box.theme = UiTheme.get_theme()
	_crash_box.when = "  ·  ".join(parts)
	_crash_box.log_lines = lines
	_crash_box.has_match = not replay.is_empty()
	_crash_box.reported.connect(func(note: String) -> void:
		var info: Dictionary = base_info(where_text)
		info["crash"] = true
		info["game_version"] = str(last.get("version", info["game_version"]))
		info["crashed_at"] = Time.get_datetime_string_from_unix_time(int(updated)) + "Z"
		info["note"] = note
		var dir: String = BugReports.create(shared_base(), BugReports.folder_name(Time.get_datetime_dict_from_system(), GameSettings.player_name()) + "_crash",
				info, null, [] as Array[Image], replay, log_text)
		if not dir.is_empty():
			BugReports.set_note(dir, note)
		_close_crash()
		toast("Crash reported" if not dir.is_empty() else "Could not save the report"))
	_crash_box.ignored.connect(_close_crash)
	_layer.add_child(_crash_box)


func _close_crash() -> void:
	if _crash_box != null:
		_crash_box.queue_free()
	_crash_box = null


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
