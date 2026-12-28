class_name GameSettings
extends RefCounted
## Player settings in user://settings.cfg. The data folder can also be given on the command
## line as `-- --data=<path>`.

const PATH: String = "user://settings.cfg"
const MAP_SIZES: Array[int] = [15, 17, 23, 25, 27]

static var _cfg: ConfigFile
## Tests set this to work on a fresh, unsaved config instead of the player's file.
static var in_memory: bool = false


static func data_path() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--data="):
			return arg.trim_prefix("--data=").replace("\\", "/")
	var p: String = str(_config().get_value("data", "path", ""))
	if p.is_empty():
		p = default_data_path()
	return p.replace("\\", "/")


static func default_data_path() -> String:
	var home: String = OS.get_environment("USERPROFILE").replace("\\", "/")
	return home.path_join("Documents/Other/TTS_Custom/EvilBoce")


static func set_data_path(p: String) -> void:
	_config().set_value("data", "path", p)
	save()


static func map_size() -> int:
	var n: int = JsonUtil.as_int(_config().get_value("sandbox", "map_size", 23), 23)
	return n if MAP_SIZES.has(n) else 23


static func set_map_size(n: int) -> void:
	_config().set_value("sandbox", "map_size", n)
	save()


## The sideboard last built for a saved deck (Best of 3), by the deck's name.
static func sideboard(deck_name: String) -> Dictionary:
	return JsonUtil.as_dict(_config().get_value("sideboard", deck_name, {})) if not deck_name.is_empty() else {}


static func set_sideboard(deck_name: String, side: Dictionary) -> void:
	if not deck_name.is_empty():
		set_value("sideboard", deck_name, side)


## Where the web app lives (WebApp opens its pages).
static func web_app_url() -> String:
	var u: String = str(_config().get_value("web", "url", "")).strip_edges()
	return u if not u.is_empty() else WebApp.DEFAULT_URL


static func set_web_app_url(u: String) -> void:
	set_value("web", "url", u.strip_edges())


## Match rules last used for a mode ("local", "online"): Standard with the remembered changes.
## Only the changes are stored, so a later Standard still shows through the rest.
static func match_rules(mode: String) -> MatchSettings:
	var d: Dictionary = MatchSettings.standard().to_dict()
	d.merge(JsonUtil.as_dict(_config().get_value("match_rules", mode, {})), true)
	var s: MatchSettings = MatchSettings.from_dict(d)
	if s.map_size != MatchSettings.MAP_RANDOM and not MAP_SIZES.has(s.map_size):
		s.map_size = MatchSettings.standard().map_size
	# The knockback is always physical (2026-10-26); older saved rules may still say grid.
	s.knockback = "physics"
	# Saved as "custom" when it differed from a mode that has since changed (Energy became the
	# default, 2026-11-02): a mix that now matches a mode is that mode again.
	if s.mode == "custom":
		s.mode = s.mode_of()
	return s


static func set_match_rules(mode: String, s: MatchSettings) -> void:
	var std: Dictionary = MatchSettings.standard().to_dict()
	var diff: Dictionary = {}
	var now: Dictionary = s.to_dict()
	for k: Variant in now:
		if now[k] != std.get(k):
			diff[k] = now[k]
	set_value("match_rules", mode, diff)


static func save() -> void:
	if not in_memory:
		_config().save(PATH)


## Tests: start from an empty config that is never written to disk.
static func use_memory() -> void:
	in_memory = true
	_cfg = ConfigFile.new()


static func _config() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		if FileAccess.file_exists(PATH):
			_cfg.load(PATH)
	return _cfg


## The longest name that fits by the hero column in a match. A longer one saved before the limit is cut.
const NAME_MAX: int = 16


## Online: the player's nickname and the last host address, kept between sessions.
static func player_name() -> String:
	var n: String = str(_config().get_value("online", "name", ""))
	return (n if not n.is_empty() else OS.get_environment("USERNAME")).left(NAME_MAX).strip_edges()


static func set_player_name(n: String) -> void:
	_config().set_value("online", "name", n.strip_edges().left(NAME_MAX).strip_edges())
	save()


static func last_host() -> String:
	return str(_config().get_value("online", "host", ""))


## The hosts this computer joined, newest first: [{name, address, at (unix time)}], one per address,
## at most RECENT_HOSTS (Online › JOIN, Marko 2026-11-08).
const RECENT_HOSTS: int = 5


static func recent_hosts() -> Array:
	return JsonUtil.as_array(_config().get_value("online", "recent", []))


static func remember_host(name: String, address: String, now: int) -> void:
	var out: Array = [{"name": name, "address": address.strip_edges(), "at": now}]
	for e: Variant in recent_hosts():
		var d: Dictionary = JsonUtil.as_dict(e)
		if str(d.get("address", "")) != address.strip_edges() and out.size() < RECENT_HOSTS:
			out.append(d)
	set_value("online", "recent", out)


## "2 days ago", from how many seconds back.
static func ago_text(seconds: int) -> String:
	if seconds < 60:
		return "just now"
	if seconds < 3600:
		return "%d min ago" % (seconds / 60)
	if seconds < 86400:
		return "%d h ago" % (seconds / 3600)
	var days: int = seconds / 86400
	if days == 1:
		return "yesterday"
	if days < 14:
		return "%d days ago" % days
	return "%d weeks ago" % (days / 7)


static func set_last_host(address: String) -> void:
	_config().set_value("online", "host", address.strip_edges())
	save()


# --- display, sound and keys (Settings screen) ------------------------------------------------

const QUALITIES: Array[String] = ["low", "medium", "high", "ultra"]
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
## 0 = no limit.
const FPS_LIMITS: Array[int] = [0, 60, 120, 144, 240]
## Sound buses; Music and Effects send to Master and are made on first use.
const BUSES: Array[String] = ["Master", "Music", "Effects"]
## Rebindable keys: action -> default key.
## Every key the game has, so each player sets them on Settings → Keys (Marko 2026-11-13: the camera's too, and
## Evil Bochet's eyes); the arrow keys move the camera as well, always.
const DEFAULT_KEYS: Dictionary[String, Key] = {"pass": KEY_SPACE, "menu": KEY_ESCAPE, "card_zoom": KEY_ALT,
	"battle_cam": KEY_C, "hold": KEY_CTRL, "beams": KEY_B, "table_text": KEY_T, "stage_strip": KEY_G,
	"bochet_eyes": KEY_Y, "cam_left": KEY_A, "cam_right": KEY_D, "cam_forward": KEY_W, "cam_back": KEY_S,
	"cam_turn_left": KEY_Q, "cam_turn_right": KEY_E, "bug_report": KEY_F8}
## The card-zoom key: held (the card shows while it is down) or pressed (on, then off).
const ZOOM_MODES: Array[String] = ["hold", "press"]


static func zoom_mode() -> String:
	var v: String = str(_config().get_value("keys", "zoom_mode", "hold"))
	return v if ZOOM_MODES.has(v) else "hold"


static var _display_applied: bool = false


static func fullscreen() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "fullscreen", false))


static func resolution() -> Vector2i:
	var v: Variant = _config().get_value("display", "resolution", Vector2i(1600, 900))
	return v if v is Vector2i else Vector2i(1600, 900)


static func vsync() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "vsync", true))


static func max_fps() -> int:
	return JsonUtil.as_int(_config().get_value("display", "max_fps", 0))


## Size of the whole interface (menus and HUD) against the 1600 × 900 design: 0.8 … 1.1.
const UI_SCALES: Array[float] = [0.8, 0.9, 1.0, 1.1]


static func ui_scale() -> float:
	var v: float = JsonUtil.as_float(_config().get_value("display", "ui_scale", 1.0), 1.0)
	return clampf(v, 0.7, 1.3)


## True from `q` up: Ultra counts as High where High turns something on.
static func quality_at_least(q: String) -> bool:
	return QUALITIES.find(quality()) >= QUALITIES.find(q)


static func quality() -> String:
	var q: String = str(_config().get_value("display", "quality", "medium"))
	return q if QUALITIES.has(q) else "medium"


## 0..1, linear.
static func volume(bus: String) -> float:
	return clampf(JsonUtil.as_float(_config().get_value("sound", bus.to_lower(), 0.8)), 0.0, 1.0)


static func set_value(section: String, key_: String, value: Variant) -> void:
	_config().set_value(section, key_, value)
	save()


## Hit-stop and slow motion (GDD 11 juice), and Evil Bochet holding the table (Bochet); all on unless
## switched off in Settings.
const EFFECTS: Array[String] = ["hit_stop", "slow_mo", "bochet", "shake", "bochet_eyes"]


static func effect(name: String) -> bool:
	return JsonUtil.as_bool(_config().get_value("effects", name, true))


static func key(action: String) -> Key:
	var fallback: Key = DEFAULT_KEYS.get(action, KEY_NONE)
	var k: int = JsonUtil.as_int(_config().get_value("keys", action, int(fallback)), int(fallback))
	return k as Key


static func set_key(action: String, k: Key) -> void:
	set_value("keys", action, int(k))


static func reset_keys() -> void:
	for action: String in DEFAULT_KEYS:
		set_key(action, DEFAULT_KEYS[action])


## Turns a pressed key into the key the scenes match on: the key bound to "menu" reads as
## Escape, the one bound to "pass" as Space, and a default key that was moved elsewhere reads
## as nothing. Other keys pass through unchanged.
static func logical_key(code: Key) -> Key:
	for action: String in DEFAULT_KEYS:
		if code == key(action):
			return DEFAULT_KEYS[action]
	for action: String in DEFAULT_KEYS:
		if code == DEFAULT_KEYS[action]:
			return KEY_NONE
	return code


static func key_name(k: Key) -> String:
	return OS.get_keycode_string(k) if k != KEY_NONE else "—"


## Edges and the table's resolution for the Quality setting; the screenshot tool calls it too.
## Marko 2026-12-03 (1440p, after the first 0.9.0 game): msaa_2d smooths the HUD's slanted chips,
## chevrons, diamonds and tilted cards, which are plain polygons; SMAA and, on Ultra, the table
## drawn at 1.5x and scaled down take the steps off the 3D table's long diagonal lines.
static func apply_quality(tree: SceneTree) -> void:
	var msaa: Viewport.MSAA = Viewport.MSAA_2X
	var smaa: bool = false
	var scale_3d: float = 1.0
	match quality():
		"low":
			msaa = Viewport.MSAA_DISABLED
			scale_3d = 0.75
		"high":
			msaa = Viewport.MSAA_4X
			smaa = true
		"ultra":
			msaa = Viewport.MSAA_8X
			smaa = true
			scale_3d = 1.5
	tree.root.msaa_3d = msaa
	tree.root.msaa_2d = Viewport.MSAA_4X if msaa == Viewport.MSAA_8X else msaa
	tree.root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if smaa else Viewport.SCREEN_SPACE_AA_DISABLED
	tree.root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	tree.root.scaling_3d_scale = scale_3d


## Window, frame rate, sound and quality; the window only on the first call (start-up) or when
## `force` is set (the Settings screen), so going back to the menu does not move it.
static func apply(tree: SceneTree, force: bool = false) -> void:
	# Discord: "In the menu" when the game starts; nothing (the helper gone) once it is switched off.
	if discord():
		DiscordPresence.menu(true)
	else:
		DiscordPresence.stop()
	if force or not _display_applied:
		_display_applied = true
		if fullscreen():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var size: Vector2i = resolution()
			var screen: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
			DisplayServer.window_set_size(size)
			DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
	tree.root.content_scale_factor = ui_scale()
	# The game's own cursor, for this window's size.
	GameCursor.install(tree)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync() else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps()
	apply_quality(tree)
	for bus: String in BUSES:
		var i: int = AudioServer.get_bus_index(bus)
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
		var v: float = volume(bus)
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


## Last stages / cores picked (Loadout.to_dict()), per "p1", "p2" or "online".
static func loadout(who: String) -> Dictionary:
	return JsonUtil.as_dict(_config().get_value("loadout", who, {}))


static func set_loadout(who: String, d: Dictionary) -> void:
	set_value("loadout", who, d)


## A random deck's hero picks and the deck drawn with them, per seat (PlayerCard.random_state):
## back in the lobby they are the same (online playtest 2026-11-07: they were lost, stages were not).
static func random_deck(who: String) -> Dictionary:
	return JsonUtil.as_dict(_config().get_value("random_deck", who, {}))


static func set_random_deck(who: String, d: Dictionary) -> void:
	set_value("random_deck", who, d)


## The saved deck last picked per seat ("p1", "p2", "online"); "" = random.
static func last_deck(who: String) -> String:
	return str(_config().get_value("last_deck", who, ""))


static func set_last_deck(who: String, name: String) -> void:
	set_value("last_deck", who, name)


## Main menu layouts: the hero strip down the left (mockup M3), cinema (M8).
const MENU_LAYOUTS: Array[String] = ["strip", "cinema"]
## What fills the cinema layout's middle: nothing but the logo, cards with the last match and
## what is new (M8 + 5), or the match table with heroes' balls (M8 + 3).
const CINEMA_FILLS: Array[String] = ["empty", "info", "table"]


static func menu_layout() -> String:
	var v: String = str(_config().get_value("display", "menu_layout", "strip"))
	# "table" was a layout of its own before it became a cinema fill; the others are gone.
	if v == "table":
		return "cinema"
	return v if MENU_LAYOUTS.has(v) else "strip"


static func cinema_fill() -> String:
	var v: String = str(_config().get_value("display", "cinema_fill", ""))
	if v == "" and str(_config().get_value("display", "menu_layout", "")) == "table":
		return "table"
	return v if CINEMA_FILLS.has(v) else "info"


## The camera flies to each battle as it starts (Settings → Display).
static func battle_cam_auto() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "battle_cam", true))


## Card and ability text shows on hover (Settings); the big card (right click / key) always works.
static func hover_text() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "hover_text", true))


## Auto-pass (GDD 8): the game passes for a player with nothing playable, after a fixed wait,
## unless the Hold key is down. Settings → Interface.
static func auto_pass() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "auto_pass", true))


## A bug report (F8) takes the last seconds of the screen too (Marko 2026-12-13: on unless switched off).
static func bug_clip() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "bug_clip", true))


## The bug report box opens as the corner card (true) or big in the middle; the last choice is kept.
static func bug_corner() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "bug_corner", false))


# --- interface (Settings → Interface) -----------------------------------------------------------

## Light beams over the heroes a card or a pick points at (the rings always show). Key B.
static func beams() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "beams", true))


## Words standing over the table (TIED · FIGHT AGAIN, STAYED 1 TURN, RAMP). Key T.
static func table_text() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "table_text", true))


## The stage and core boxes under the heroes, open (true) or folded. Key G, or a click on a header.
## The stage and core box open (true) or folded: your own side's, or the other side's.
static func stage_strip(own: bool = true) -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "stage_strip" if own else "stage_strip_other", true))


## Banners in the middle: "all" (phases too), "moments" (battles, KOs, ring-outs, claims), "off".
const BANNER_MODES: Array[String] = ["all", "moments", "off"]


## The heroes in the bands of a battle and a ring-out: their figures or their pictures (Marko 2026-12-24).
const BATTLE_LOOKS: Array[String] = ["figures", "portraits"]


static func battle_look() -> String:
	var v: String = str(_config().get_value("display", "battle_look", "figures"))
	return v if BATTLE_LOOKS.has(v) else "figures"


static func banners() -> String:
	var v: String = str(_config().get_value("display", "banners", "all"))
	return v if BANNER_MODES.has(v) else "all"


## The splash (logo, press any key) when the game starts.
static func splash() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "splash", true))


## Discord shows what you play ("Playing Evil Boće", the match and the turn); Settings → Discord status.
static func discord() -> bool:
	return JsonUtil.as_bool(_config().get_value("online", "discord", true))


## What is under the table with Evil Bochet (TableFloor): "abyss" (mist) or "light" (a violet pool).
static func under_table() -> String:
	var v: String = str(_config().get_value("effects", "under_table", "abyss"))
	return v if ["abyss", "light"].has(v) else "abyss"


## The game's own cursor (C1), or the system's (Settings → Interface → Cursor).
static func game_cursor() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "game_cursor", true))


## A small frames-per-second counter in the corner of a match.
static func show_fps() -> bool:
	return JsonUtil.as_bool(_config().get_value("display", "fps", false))


## Range circles: "active" (the activated heroes always, others on hover) or "hover" (only on hover).
const RANGE_MODES: Array[String] = ["active", "hover"]


static func range_mode() -> String:
	var v: String = str(_config().get_value("display", "range", "active"))
	return v if RANGE_MODES.has(v) else "active"


## Animation speed (GDD 11): "normal" or "fast". Banners, knockback, battle camera waits.
const ANIM_SPEEDS: Array[String] = ["normal", "fast"]


static func anim_speed() -> String:
	var v: String = str(_config().get_value("display", "anim_speed", "normal"))
	return v if ANIM_SPEEDS.has(v) else "normal"


## How long timed things last at this animation speed (1 normal, less when fast).
static func anim_scale() -> float:
	return 0.55 if anim_speed() == "fast" else 1.0


## Everything back to its default except the shared folder, the online name, decks and picks.
static func reset_to_defaults() -> void:
	for section: String in ["display", "effects", "sound", "keys"]:
		if _config().has_section(section):
			_config().erase_section(section)
	save()
