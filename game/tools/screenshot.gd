extends SceneTree
## Loads a scene, optionally calls methods on it, waits, saves a PNG to game/.shots/, quits.
## godot_console --path game -s res://tools/screenshot.gd -- --scene=res://scenes/sandbox/sandbox.tscn
##     [--frames=90] [--out=sandbox.png] [--call=demo_setup,demo_closeup] [--size=1600x900]
## Methods in --call run one after another, `--wait` frames apart (default 30), the first one
## `--start` frames in (default 5). Runs at 60 FPS.
## [--setting=display/menu_layout:strip,display/ui_scale:1.0] changes settings for this run only
## (never saved).
## [--then=demo_a+demo_b:second.png] one more image of the same run: after the first is saved it calls those
## methods the same way, waits and saves again (a before and after of one match). May be given several times.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 60
	var opts: Dictionary[String, String] = {
		"scene": "res://scenes/menu/main_menu.tscn",
		"frames": "90",
		"out": "shot.png",
		"call": "",
		"wait": "30",
		"start": "5",
		"size": "1600x900",
	}
	var thens := PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--then="):
			thens.append(arg.substr(7))
		elif arg.begins_with("--") and arg.contains("="):
			opts[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	for one: String in str(opts.get("setting", "")).split(",", false):
		var kv: PackedStringArray = one.split(":", true, 1)
		var at: PackedStringArray = kv[0].split("/", true, 1)
		if kv.size() == 2 and at.size() == 2:
			GameSettings.in_memory = true
			# "true", "false" and numbers as such (the stage box folded: display/stage_strip:false); words stay words.
			var parsed: Variant = str_to_var(kv[1])
			GameSettings.set_value(at[0], at[1], parsed if parsed != null else kv[1])
	GameSettings.apply_quality(self)
	var dims: PackedStringArray = opts["size"].split("x")
	if dims.size() == 2:
		DisplayServer.window_set_size(Vector2i(int(dims[0]), int(dims[1])))
	var packed := load(opts["scene"]) as PackedScene
	if packed == null:
		push_error("Cannot load scene " + opts["scene"])
		quit(1)
		return
	var node: Node = packed.instantiate()
	root.add_child(node)
	current_scene = node
	await _frames(int(opts["start"]))
	await _shoot(node, opts["call"].split(",", false), opts, opts["out"])
	for one: String in thens:
		var at: int = one.rfind(":")
		if at < 1:
			push_error("--then wants methods:file, got " + one)
			continue
		await _shoot(node, one.substr(0, at).split("+", false), opts, one.substr(at + 1))
	quit()


## Calls `methods` on the scene one after another, waits and saves what the window shows as `out`.
func _shoot(node: Node, methods: PackedStringArray, opts: Dictionary[String, String], out: String) -> void:
	for m: String in methods:
		if node.has_method(m):
			node.call(m)
		else:
			push_error("Scene has no method " + m)
		await _frames(int(opts["wait"]))
	await _frames(int(opts["frames"]))
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var dir: String = ProjectSettings.globalize_path("res://.shots")
	var path: String = dir.path_join(out)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	print("Saved " + path)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
