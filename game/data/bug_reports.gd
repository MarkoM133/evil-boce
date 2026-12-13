class_name BugReports
extends RefCounted
## Bug reports from a match (F8, Marko 2026-12-13): each report is a folder in the shared folder's
## data/bug-reports/ (user://bug-reports when no shared folder is set), written the moment F8 is pressed
## so a crash right after keeps it. Format: game/docs/bug-reports.md.
##   report.json  what, when, where in the match, the note, status ("new" until the dev has read it)
##   shot.jpg     the screen at F8
##   clip/NNN.jpg the last seconds before it (BugClip), oldest first
##   replay.json  the match record up to then; "frame" in report.json is the phase it was in
##   log.txt      the end of the game's log

const FORMAT: int = 1
const DIR: String = "data/bug-reports"
const LOCAL_DIR: String = "user://bug-reports"


static func root(shared_root: String) -> String:
	return shared_root.path_join(DIR) if not shared_root.is_empty() else LOCAL_DIR


## A folder name that sorts by time: 2026-12-13_01-31-05_marko.
static func folder_name(at: Dictionary, player: String) -> String:
	var who: String = ""
	for ch: String in player.to_lower():
		who += ch if ch.is_valid_identifier() or ch == "-" else "_"
	if who.is_empty():
		who = "player"
	return "%04d-%02d-%02d_%02d-%02d-%02d_%s" % [JsonUtil.as_int(at.get("year")), JsonUtil.as_int(at.get("month")),
		JsonUtil.as_int(at.get("day")), JsonUtil.as_int(at.get("hour")), JsonUtil.as_int(at.get("minute")),
		JsonUtil.as_int(at.get("second")), who.substr(0, 30)]


## Writes a new report and returns its folder ("" when it could not be written). `info` goes into
## report.json as it is, with format, status, note and the file list added.
static func create(base: String, name: String, info: Dictionary, shot: Image, clip: Array[Image],
		replay: Dictionary = {}, log_text: String = "") -> String:
	var dir: String = base.path_join(name)
	var n: int = 2
	while DirAccess.dir_exists_absolute(dir):
		dir = base.path_join("%s-%d" % [name, n])
		n += 1
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_error("cannot make %s" % dir)
		return ""
	var report: Dictionary = info.duplicate(true)
	report["format"] = FORMAT
	report["status"] = "new"
	report["note"] = str(report.get("note", ""))
	if shot != null:
		shot.save_jpg(dir.path_join("shot.jpg"), 0.9)
		report["shot"] = "shot.jpg"
	if not clip.is_empty():
		DirAccess.make_dir_recursive_absolute(dir.path_join("clip"))
		for i: int in clip.size():
			clip[i].save_jpg(dir.path_join("clip/%03d.jpg" % i), 0.8)
		report["clip_frames"] = clip.size()
	if not replay.is_empty():
		_write(dir.path_join("replay.json"), JSON.stringify(replay))
		report["replay"] = "replay.json"
	if not log_text.is_empty():
		_write(dir.path_join("log.txt"), log_text)
		report["log"] = "log.txt"
	_write(dir.path_join("report.json"), JSON.stringify(report, "\t"))
	return dir


static func read(dir: String) -> Dictionary:
	var path: String = dir.path_join("report.json")
	if not FileAccess.file_exists(path):
		return {}
	return JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func set_note(dir: String, note: String) -> bool:
	var r: Dictionary = read(dir)
	if r.is_empty():
		return false
	r["note"] = note.strip_edges()
	return _write(dir.path_join("report.json"), JSON.stringify(r, "\t"))


## Removes a report folder and everything in it.
static func delete(dir: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir):
		return false
	var clip: String = dir.path_join("clip")
	if DirAccess.dir_exists_absolute(clip):
		for f: String in DirAccess.get_files_at(clip):
			DirAccess.remove_absolute(clip.path_join(f))
		DirAccess.remove_absolute(clip)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	return DirAccess.remove_absolute(dir) == OK


## Every report under `base`, newest first, each with its "dir".
static func list(base: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(base):
		return out
	var names: PackedStringArray = DirAccess.get_directories_at(base)
	names.sort()
	names.reverse()
	for d: String in names:
		var r: Dictionary = read(base.path_join(d))
		if r.is_empty():
			continue
		r["dir"] = base.path_join(d)
		out.append(r)
	return out


static func shot(dir: String) -> Texture2D:
	var img := Image.load_from_file(dir.path_join("shot.jpg")) if FileAccess.file_exists(dir.path_join("shot.jpg")) else null
	return ImageTexture.create_from_image(img) if img != null else null


static func clip(dir: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var c: String = dir.path_join("clip")
	if not DirAccess.dir_exists_absolute(c):
		return out
	var files: PackedStringArray = DirAccess.get_files_at(c)
	files.sort()
	for f: String in files:
		if not f.ends_with(".jpg"):
			continue
		var img := Image.load_from_file(c.path_join(f))
		if img != null:
			out.append(ImageTexture.create_from_image(img))
	return out


## The last `lines` lines of the game's own log (user://logs/godot.log), "" when there is none.
static func log_tail(lines: int = 300) -> String:
	var path: String = "user://logs/godot.log"
	if not FileAccess.file_exists(path):
		return ""
	var all: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
	return "\n".join(all.slice(maxi(0, all.size() - lines)))


static func _write(path: String, text: String) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s" % path)
		return false
	f.store_string(text)
	f.close()
	return true
