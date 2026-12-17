extends SceneTree
## Plays every recorded match again through the rules (ReplaySteps, what watching a replay does) and says which
## phases the rules of today play the same as they were recorded.
## godot_console --headless --path game -s res://tools/replay_check.gd [-- path.json ...]

func _initialize() -> void:
	var files: PackedStringArray = OS.get_cmdline_user_args()
	if files.is_empty():
		var dir: String = ProjectSettings.globalize_path("user://replays/")
		for f: String in DirAccess.get_files_at(dir):
			files.append(dir + f)
	for path: String in files:
		var rec: MatchRecord = MatchRecord.from_dict(JsonUtil.parse_record(FileAccess.get_file_as_string(path)))
		var engine := RulesEngine.new(rec.catalog())
		var good: int = 0
		var refused: int = 0
		var lines := PackedStringArray()
		for i: int in rec.frame_count() - 1:
			var steps: ReplaySteps = ReplaySteps.of(engine, rec, i)
			while not steps.next().is_empty():
				steps.advance()
			var why: String = steps.refused if not steps.refused.is_empty() else steps.differs()
			refused += 0 if steps.refused.is_empty() else 1
			if why.is_empty():
				good += 1
			elif lines.size() < 6:
				lines.append("    frame %d %s: %s" % [i, str(rec.frames[i]["phase"]), why])
		print("%s v%s: %d of %d phases the same, %d with a move refused" % [path.get_file(), rec.game_version, good, rec.frame_count() - 1, refused])
		for line: String in lines:
			print(line)
	quit()
