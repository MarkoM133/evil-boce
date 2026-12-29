extends GutTest
## Bug reports (F8): one folder per report with the picture, the clip, the record and the note.

const BASE: String = "user://test-bug-reports"


func before_each() -> void:
	for r: Dictionary in BugReports.list(BASE):
		BugReports.delete(str(r["dir"]))


func after_all() -> void:
	before_each()
	DirAccess.remove_absolute(BASE)


func _img(c: Color) -> Image:
	var img := Image.create(48, 27, false, Image.FORMAT_RGB8)
	img.fill(c)
	return img


func test_folder_name_sorts_by_time_and_is_safe() -> void:
	var at: Dictionary = {"year": 2026, "month": 12, "day": 3, "hour": 1, "minute": 2, "second": 5}
	assert_eq(BugReports.folder_name(at, "Marko M."), "2026-12-03_01-02-05_marko_m_")
	assert_eq(BugReports.folder_name(at, ""), "2026-12-03_01-02-05_player")


func test_create_writes_everything_and_reads_back() -> void:
	var clip: Array[Image] = [_img(Color.RED), _img(Color.GREEN), _img(Color.BLUE)]
	var dir: String = BugReports.create(BASE, "a", {"where": "TURN 4  ·  BATTLE", "turn": 4, "frame": 7},
			_img(Color.WHITE), clip, {"format": 1, "frames": []}, "log line")
	assert_ne(dir, "")
	var r: Dictionary = BugReports.read(dir)
	assert_eq(str(r["status"]), "new")
	assert_eq(str(r["note"]), "")
	assert_eq(JsonUtil.as_int(r["turn"]), 4)
	assert_eq(JsonUtil.as_int(r["clip_frames"]), 3)
	assert_eq(str(r["replay"]), "replay.json")
	assert_eq(str(r["log"]), "log.txt")
	assert_not_null(BugReports.shot(dir))
	assert_eq(BugReports.clip(dir).size(), 3)
	assert_true(FileAccess.file_exists(dir.path_join("replay.json")))


func test_no_clip_no_record_still_a_report() -> void:
	var none: Array[Image] = []
	var dir: String = BugReports.create(BASE, "b", {}, _img(Color.WHITE), none)
	var r: Dictionary = BugReports.read(dir)
	assert_false(r.has("clip_frames"))
	assert_false(r.has("replay"))
	assert_eq(BugReports.clip(dir).size(), 0)


func test_same_name_twice_gets_its_own_folder() -> void:
	var none: Array[Image] = []
	var one: String = BugReports.create(BASE, "c", {}, null, none)
	var two: String = BugReports.create(BASE, "c", {}, null, none)
	assert_ne(one, two)
	assert_eq(BugReports.list(BASE).size(), 2)


func test_note_is_saved_and_delete_removes_the_folder() -> void:
	var clip: Array[Image] = [_img(Color.RED)]
	var dir: String = BugReports.create(BASE, "d", {}, _img(Color.WHITE), clip)
	assert_true(BugReports.set_note(dir, "  ball went through the wall \n"))
	assert_eq(str(BugReports.read(dir)["note"]), "ball went through the wall")
	assert_true(BugReports.delete(dir))
	assert_false(DirAccess.dir_exists_absolute(dir))
	assert_eq(BugReports.list(BASE).size(), 0)


func test_list_is_newest_first() -> void:
	var none: Array[Image] = []
	BugReports.create(BASE, "2026-12-01_10-00-00_a", {}, null, none)
	BugReports.create(BASE, "2026-12-02_10-00-00_a", {}, null, none)
	var l: Array[Dictionary] = BugReports.list(BASE)
	assert_true(str(l[0]["dir"]).ends_with("2026-12-02_10-00-00_a"))


func test_the_box_throws_a_report_away_on_the_second_click() -> void:
	var box: BugBox = autofree(BugBox.new())
	watch_signals(box)
	var b: Button = box._delete_button("DISCARD", 18)
	b.pressed.emit()
	assert_signal_not_emitted(box, "deleted")
	b.pressed.emit()
	assert_signal_emitted(box, "deleted")
	b.free()
