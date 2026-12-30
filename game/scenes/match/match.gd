extends Node3D
## A 1v1 match (step 2). The rules engine owns the GameState; this scene draws it, turns clicks
## into moves, runs the physics for the Roll phase and feeds the RollOutcome back. Slots are
## local players (hot seat) or the Bot (Easy or Hard).

const MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
const MATCH_SCENE: String = "res://scenes/match/match.tscn"
const REPLAYS_SCENE: String = "res://scenes/replays/replays_menu.tscn"
const LOBBY_SCENE: String = "res://scenes/net/lobby.tscn"
const SETUP_SCENE: String = "res://scenes/match/match_setup.tscn"
const SETTINGS_SCENE: String = "res://scenes/menu/settings_menu.tscn"
## Seconds between two bot moves, so a human can follow.
const BOT_DELAY: float = 0.5
## Auto-pass waits this long, the same whether a card could have been played or not (GDD 8).
const AUTO_PASS_DELAY: float = 1.5
## A new phase holds the table this long (Marko 2026-10-26: it went by too fast to notice):
## bots and auto-pass wait, the clock stands. The player may still move at once.
const PHASE_HOLD: float = 2.4
## Core token radius; a rolling ball picks a core up when it touches it.
const CORE_RADIUS: float = 0.34
## The token is drawn this much bigger than its pick-up radius, so its picture reads.
const CORE_LOOK: float = 1.3
## How strongly a revealed stage's art shows on its hexes.
const STAGE_ART_ALPHA: float = 0.6
## Battle camera: its tilt (the opening view's) and how long it stays after the last battle.
const BATTLE_CAM_PITCH: float = 34.0
const BATTLE_CAM_HOLD: float = 1.8
## The end with Evil Bochet (R4, Marko 2026-11-11): after the bands the camera goes back to the whole
## table, he leaves this much later, and the end screen comes this long after he starts leaving.
const END_LEAVE_AFTER: float = 0.45
const END_LEAVE_SCREEN: float = 0.8
## Kick (GDD 10, JO1): a held ball is let go by itself after this long (real time), and the table runs this slow meanwhile.
const KICK_HOLD_MS: int = 3000
const KICK_SLOW: float = 0.1
## Special cores (no card, no picture): the colour of their chip.
const SPECIAL_CORE_COLORS: Dictionary[String, Color] = {
	CoreState.LADYBUG: Color("d8322a"), CoreState.ARROW: Color("e8b53a"),
}
const CORE_COLORS: Dictionary[String, Color] = {
	"Buff": Color("4fb858"), "Major": Color("ffd23f"), "Debuff": Color("9a5bd6"),
}

var tuning: PhysicsTuning
var db: CardDb
var engine: RulesEngine
var state: GameState
var recorder: MatchRecorder
## Bug reports (F8, Marko 2026-12-13): the last seconds of the screen, the open box, and this match's
## reports for the end screen ({"dir", "where", "note", "thumb"}).
var _bug_box: BugBox
var _bugs: Array[Dictionary] = []
## Online: this F8 paused the match for everyone, so closing the box resumes it.
var _bug_paused_net: bool = false
## Where reports go when set (screenshot helpers write to user://, never to the shared folder).
var _bug_base: String = ""
## Online: "host" (this scene drives NetHost, which owns the recorder), "client" (moves go to the
## host, the state comes back) or "" for a local match.
var net_role: String = ""
var net_host: NetHost
var net_client: NetClient
## When the balls' positions last went out to the guests (real time: the ring-out slow motion
## scales the physics ticks, and the guests' balls crawled at a few updates a second).
var _ball_sent_ms: int = 0
## Last HP drawn per hero, and the heroes shown as KO, so _sync can animate what changed.
var _hp: Dictionary[String, int] = {}
## Balls hopping to a new hex by a rule move: they stay closed until they land.
var _sliding: Dictionary[String, bool] = {}
var _phase_hold: float = 0.0
var _held_phase: String = ""
var _ko_shown: Dictionary[String, bool] = {}
## True while a redraw must not animate (a replay jumping frames).
var _quiet: bool = false
## Slow motion already ran in this roll.
var _slowed: bool = false
## demo_until_cards: give player 1 back to the mouse when it may play cards.
var _demo_hand_back: bool = false
## Set by every demo_ helper: a screenshot run never writes the save, replays, stats or the
## main menu's last-match picture.
var _demo: bool = false
## Phases in which demo_until_cards / demo_mulligan hand player 1 back.
var _demo_phases: Array[String] = [GameState.PHASE_PREROLL, GameState.PHASE_POSTROLL, GameState.PHASE_BATTLE]
## A guest's copy of the finished match, sent by the host when it ends.
var _net_record: MatchRecord
var arena: Arena
var world: ArenaWorld
var cam: OrbitCamera
var hud: MatchHud
var bots: Dictionary[int, Bot] = {}

var _config: Dictionary = {}
var _runner: RollRunner
var _sling: Slingshot
var _balls: Node3D
var _tokens: Node3D
## Weather on stages with a terrain (_refresh_terrain_fx), by "stage|kind|dir".
var _terrain_fx: Dictionary[String, Node3D] = {}
## Cards played on heroes in a battle, shown beside them until it is over (_ghost_card).
var _ghosts: Array[Dictionary] = []
## Beams and rings on the heroes a card can go on (HUD 2).
var _target_fx: Node3D
## Red rings under the heroes of the battle being fought (HUD 4), and for which battle.
var _battle_fx: Node3D
var _battle_fx_key: String = ""
## The battles the Battle phase would form now (_battle_groups), worked out again when the table changes.
var _preview: Array[Dictionary] = []
var _preview_key: String = ""
## The battle camera (HUD 5): which battle it last flew to, so it flies once per battle.
var _cam_battle_key: String = ""
## The ball the PASS under a ball belongs to (_follow_ball_pass).
var _ball_pass_id: String = ""
## The turn the battle camera last looked at (a new turn takes it back to the table).
var _cam_turn: int = -1
## Seconds left of the pause between the last band and the end screen; -1 before it starts.
var _end_pause: float = -1.0
var _marks := ImmediateMesh.new()
## The energy in each open stage, drawn round its edge (_update_gauges): what shows now, per stage
## id and team, moving towards what the state holds.
var _gauges := ImmediateMesh.new()
var _gauge_shown: Dictionary[String, PackedFloat32Array] = {}
var _gauge_key: String = ""
## What the energy split being made would add, on the stages' edges (_update_energy_ghost).
var _energy_ghosts := ImmediateMesh.new()
var _energy_ghost_key: String = ""
## Energy the edge fills (or drains) in a second.
const GAUGE_SPEED: float = 11.0
## The edge's track and its colour, as wide as this; how far outside the stage's own outline it runs.
const GAUGE_TRACK_W: float = 0.5
const GAUGE_FILL_W: float = 0.36
const GAUGE_GROW: float = 1.14
var _pulse_t: float = 0.0
var _line_mat: StandardMaterial3D
var _bodies: Dictionary[String, BallBody] = {}
var _views: Dictionary[String, BallView] = {}
## Companions on the table (GDD 10, Marko 2026-11-21): a light ball each, so balls push them as they push each
## other, with a CompanionToken on it; the card each came from (a new one replaces the old under the same id).
var _comp_bodies: Dictionary[String, BallBody] = {}
## The ball a card throws from its hero's space (GameState.extra_ball), null when there is none; until it is thrown it
## lies on top of that hero's ball.
var _extra: BallBody
var _extra_view: BallView
var _comp_tokens: Dictionary[String, CompanionToken] = {}
var _comp_cards: Dictionary[String, String] = {}
## Tokens that left the table during a roll: Evil Bochet has them now (or they fell into the dark).
var _comp_gone: Dictionary[String, bool] = {}
## Heroes hidden in a companion and the hex of that companion (they come out from there); and the pictures
## that hop in or out now, which the frame update leaves alone.
var _hidden: Dictionary[String, Vector2i] = {}
var _hopping: Dictionary[String, bool] = {}
## Screenshot helper demo_companion_push: its roll is only printed, and the token's own result applied.
var _demo_outcome: bool = false
var _core_tokens: Dictionary[String, Node3D] = {}
## The mines drawn under the cores: [core, node].
var _mine_things: Array[Array] = []
var _hovered: String = ""
## The flags of claimed stages by stage id (_sync_flags), and whether the table has been drawn once (a
## stage already claimed then has its flag up, it does not rise).
var _flag_root: Node3D
var _flags: Dictionary[String, StageFlag] = {}
var _flags_drawn: bool = false
var _cursor_shape: Input.CursorShape = Input.CURSOR_ARROW
var _range_key: String = ""
## What lasts on a hero, as icons in an arc right over its head, for the hovered and the chosen heroes.
var _status_arc: MatchStatusArc
## The Assists in play as figures on the table (AssistFigures); the first sync puts them down without a show.
var _assist_figs: AssistFigures
var _assist_figs_seen: bool = false
## Locked stages on the table (chains and a padlock); the first sync after a load draws them without the show.
var _stage_locks: StageLocks
var _stage_locks_seen: bool = false
## Walks in place of a throw (Knight Armor, Marko's picks W1 and W6). The hex picked and not yet confirmed is drawn
## here (prints and a dashed ring only this screen sees); the walks made this turn leave their prints here too.
var _walk_pick: Node3D
var _laid_walls: Node3D
var _dq3: DQ3Fx
var _dq4: DQ4Fx
## The hidden blades while balls roll here (a guest hears of a cut from the host).
var _blade_field: BladeField
## A wall of flames that has just been laid -> when (ms): it rises, on every screen but the one that laid it.
var _wall_born: Dictionary[String, int] = {}
const WALL_RISE: float = 0.45
var _walk_marks: Node3D
var _walk_marks_turn: int = -1
## Hero id -> [from, to] of a walk the table has not shown yet; "turn|hero|log index" of those it has.
var _walk_due: Dictionary = {}
## Leaps in place of a throw, not shown yet: hero -> [from, to]; and the seconds until the one in the air lands: whom
## it knocks away waits for it.
var _leap_due: Dictionary = {}
var _leap_hold: float = 0.0
const LEAP_TIME: float = 0.75
const LEAP_HIGH: float = 5.5
## Cores the leaping hero lands on (core -> true): they fly off as it slams down, for so many seconds.
var _core_kicked: Dictionary[String, bool] = {}
const KICK_TIME: float = 0.55
var _walks_shown: Dictionary = {}
## Heroes whose waddle is on: the throws wait for them.
var _walking: Dictionary[String, bool] = {}
## A stage that is moved (Key of Vearn, picks P2 + A1, Marko 2026-12-11). The moves the state made that the table has
## not shown, keyed by turn, stage and log index; those to fly once the tokens are rebuilt; and while one flies, the
## stages in the air, the heroes it holds where they were (its riders, the hero it lands on) and the cores under its
## landing spot with the hex they lay on.
var _stage_moves_shown: Dictionary = {}
var _stage_move_due: Array[Dictionary] = []
var _flying_stages: Dictionary[String, bool] = {}
## The glass over the Mirror stages, by stage id (_sync_glass): what lies there, what is broken in the rules and waits for
## its words, what a ball broke in this roll before the rules know, and where the energy is still on its way to the
## edge (seconds left).
var _glass: Dictionary[String, GlassFloor] = {}
var _glass_waits: Dictionary[String, bool] = {}
var _glass_log: int = 0
var _glass_struck: Dictionary[String, bool] = {}
var _glass_pours: Dictionary[String, float] = {}
var _carried: Dictionary[String, bool] = {}
## Companions a stage in the air holds where they were: those that ride it (true) and those it lands on (false).
var _carried_comps: Dictionary[String, bool] = {}
var _held_cores: Dictionary[String, Vector2i] = {}
## Spent cores (GDD 10a): what the balls do to them while a roll runs (this table's physics, a replay's paths or the
## host's ball positions); null between rolls.
var _core_field: CoreField
## Where every spent core was last drawn, by id: {"on": the hero that had it or "", "at": Vector3}; and the ones on
## their way to a new hex: {"from": Vector3, "for": seconds under way (below 0: it waits), "time": seconds it takes}.
var _core_seen: Dictionary[String, Dictionary] = {}
var _core_flights: Dictionary[String, Dictionary] = {}
## Cores being spent (_note_spends): how much of the log has been read, the seconds until each reaches its hero's ball
## (read once, by the flight back onto the table), and how long the table still shows it.
var _core_fx: CoreFx
var _mine_fx: MineFx
## Plates and eating; the meals this roll has shown already (the log tells of them later); how much of the log has been
## read for them; the plates that have just been put down: core -> seconds since.
var _meal_fx: MealFx
## Fired rounds circling their hero; how many of them have fallen as undone already: "card|hero" -> n.
var _rounds_fx: RoundsFx
var _rounds_undone: Dictionary[String, int] = {}
var _meals_shown: Dictionary[String, bool] = {}
var _meal_log: int = -1
var _meal_new: Dictionary[String, float] = {}
var _arrival: CoreArrival
## Mines the table has shown going off already: core -> when (_pulse_t). The log tells of them later.
var _boomed: Dictionary[String, float] = {}
## Cores this screen's balls ran into, core -> the ball: a guest hears of the mines from the host (_on_net_mines).
var _ran_into: Dictionary[String, String] = {}
## Online guest: mines the host said go off, before this screen's ball got there.
var _mines_told: Dictionary[String, Array] = {}
## Cores that are still shown on their way by the effects; the table's own stands there when they are done.
var _core_away: Dictionary[String, bool] = {}
## What waits for the bands to go: one of Bochet's cores arriving, a crystal bursting.
var _shows: Array[Callable] = []
## The mines on the table as they were last drawn; a new one comes up out of the ground.
var _mines_drawn: Dictionary[String, bool] = {}
## The camera went to the core being mined.
var _mine_cam: bool = false
var _mine_hover: String = ""
var _spend_log: int = -1
var _spent_in: Dictionary[String, float] = {}
var _spend_busy: float = 0.0
## The knockbacks a spent core set off wait this long, for the balls to fly with its waves.
var _spend_wait: float = 0.0
## Heroes whose ball grows only when the core is in it: hero id -> seconds from now.
var _growing: Dictionary[String, float] = {}
## P2: the hex under the mouse while a stage's new middle is picked, and the preview drawn for it.
var _move_hover := Vector2i(9999, 9999)
var _move_pick: Node3D
var _move_pick_key: String = ""
## Evil Bochet under the table, or null (_build_bochet).
var _bochet: Bochet
## The battle music is on (the battle camera was on a battle last frame).
var _in_battle_music: bool = false
## Heroes knocked out on the table whose hole waits for the bands of their moment (Marko 2026-11-11: the
## band of the blow covered the hole): the KO announcement starts it, or the end of the bands.
var _ko_due: Dictionary[String, bool] = {}
## The heroes of the battle whose balls are off their hexes, as last drawn (_watch_battle_marks).
var _away_key: String = ""
## Hexes of the stage or core hovered in the HUD strip (marked like a footprint).
var _board_marks: Array[Vector2i] = []
var _launching: bool = false
var _ball_watch: float = 0.0
const BALL_WATCH_TIME: float = 0.25
const BALL_OFF_HEX: float = 0.3
## The sim is running a physics knockback, not a roll (_launch_knockbacks).
var _knocking: bool = false
## Core id -> ball id, in pick-up order, while a roll runs.
var _picked: Dictionary[String, String] = {}
var _ping_tick: float = 0.0
## Online guest: where each ball is going, from the host's positions (~20 a second); the balls glide
## there every frame (online playtest 2026-11-07: set straight they stuttered).
var _net_to: Dictionary[String, Vector3] = {}
## Kick: the ball held now ("" none), since when (real ms), the turn asked for, whether a guest holds it (the host
## then waits for its angle), the balls already kicked in this roll, and the line that shows the new way.
var _kick_id: String = ""
var _kick_since: int = 0
var _kick_deg: float = 0.0
var _kick_remote: bool = false
var _kicked: PackedStringArray = PackedStringArray()
var _kick_line: MeshInstance3D
## Which way a loser flies (pick B): the wheel round its ball, the loser it is for, the direction under the mouse
## (-1 none) and the usual one (away from the winner), which says AUTO.
var _kb_wheel: MeshInstance3D
var _kb_wheel_for: String = ""
var _kb_hover: int = -1
var _kb_usual: int = 0
var _kb_auto: Label3D
const KB_WHEEL_IN: float = 0.78
const KB_WHEEL_OUT: float = 1.45
## Seeing the aim: the eye over each ball whose aim is seen, by hero id (_peeked_aims).
var _aim_eyes: Dictionary[String, Sprite3D] = {}
## A guest's guess of where each ball is heading (from the last two positions the host sent), for aiming a kick.
var _net_dir: Dictionary[String, Vector3] = {}
var _pick_order: PackedStringArray = PackedStringArray()
var _bot_wait: float = 0.0
## Auto-pass: how long the local player to act has had nothing to play.
var _idle_pass: float = 0.0
## Auto-pass: the state it last looked at and how long to wait there (-1: something to play).
var _pass_key: String = ""
var _pass_wait: float = -1.0
## The move timer: slot -> {"key": what the player is asked, "left": seconds} (see _run_clock).
var _clocks: Dictionary = {}
var _clock_rng := RandomNumberGenerator.new()
var _press_on_empty: bool = false
## Where the left button went down: let go at the same place it was a click, not a drag of the table.
var _press_at: Vector2 = Vector2.ZERO
var _menu: Control
## The match log beside the pause menu (its Log button).
var _menu_log: PanelContainer
var _menu_info: Label
var _menu_first: Button
## Settings over the match, from the pause menu (null when closed).
var _settings: Control
## The pause menu's right side: the match log, or the combo list in its place (COMBO LIST).
var _menu_log_box: Control
var _combo_box: Control
var _combo_list: VBoxContainer
var _combo_toggle: HBoxContainer
## The combo list shows every combo, not only the ones this screen's deck can make.
var _combo_all: bool = false
## A guest: the host started a match from the replay being watched; reopen the table on its first state.
var _client_restart: bool = false
## Discord: when this match began, and the bot's level it plays (_update_presence).
var _presence_since: int = 0
var _presence_bot: String = "easy"
## The pause menu's RULES tab: its box, the sections' buttons, the text, the sections and the open one.
var _rules_box: Control
var _rules_toc: VBoxContainer
var _rules_text: RichTextLabel
var _rules: Array[Dictionary] = []
var _rule_open: int = 0
## Setup: the stage or core the local player places next ("" = the first one left) and the
## hex under the mouse, for the preview.
var _setup_pick: String = ""
var _setup_hover := Vector2i(9999, 9999)
## The core being put back (RETURN_CORE), carried by the mouse, and the id of the one just put down.
var _held_core: Node3D
var _held_core_id: String = ""
var _put_down: String = ""
## Watching a recorded match: the record, the phase (frame) shown, and how far into it the moves have been played
## (null at its start). A phase played by hand ends at `_replay_stop` (-1: goes on).
var _replay: MatchRecord
var _frame: int = 0
var _replay_bar: ReplayBar
var _playing: bool = false
var _play_wait: float = 0.0
var _replay_speed: float = 1.0
var _steps: ReplaySteps
var _replay_stop: int = -1
## A throw of the replay is on its way; a jump ends it (every jump is a new run), and what was still in the air then
## is put right once it has landed (_replay_resync).
var _replay_rolling: bool = false
var _replay_run: int = 0
var _replay_resync: bool = false
var _replay_busy_for: float = 0.0
## Seconds between two moves of a replay once the table is done with the first: what is only said (a pass) goes
## quicker than what is to be read (a card). And at the start of a phase, and the longest the table is waited for.
const REPLAY_STEP_WAIT: float = 0.7
const REPLAY_MOVE_WAIT: Dictionary = {Move.PASS: 0.3, Move.AIM: 0.2, Move.SELECT: 0.5, Move.MULLIGAN: 0.5, Move.PLAY_CARD: 1.4}
const REPLAY_PHASE_WAIT: float = 0.8
const REPLAY_BUSY_MOST: float = 15.0
## Paused: the table stands still (_freeze_replay); `_bug_held_replay` while a bug report does it.
var _replay_frozen: bool = false
var _bug_held_replay: bool = false
## Frames already in user://saves/current.json, and whether the finished match was filed.
var _saved_frames: int = 0
var _filed: bool = false


func _ready() -> void:
	tuning = PhysicsTuning.load_default()
	db = CardDb.load_from(GameSettings.data_path())
	_config = MatchLaunch.take(db.catalog)
	_demo = JsonUtil.as_bool(_config.get("dev", false))
	var settings: MatchSettings = _config["settings"]
	var decks: Array = _config["decks"]
	var seed_: int = JsonUtil.as_int(_config.get("seed", 1), 1)
	var bot_slots: Array = JsonUtil.as_array(_config.get("bots", []))
	var bot_level: String = str(_config.get("bot_level", "easy"))
	_presence_bot = bot_level
	# Every match is recorded (replay, save, stats); a resumed or watched one uses the cards as
	# they were when it was played.
	var resume_from: MatchRecord = _config.get("resume", null)
	_replay = _config.get("replay", null)
	var from_record: MatchRecord = _replay if _replay != null else resume_from
	engine = RulesEngine.new(from_record.catalog() if from_record != null else db.catalog)
	var net: Dictionary = JsonUtil.as_dict(_config.get("net", {}))
	net_role = str(net.get("role", ""))
	if net_role == "host":
		net_host = net["node"]
		if _replay == null:
			engine = net_host.engine
			recorder = net_host.recorder
			settings = net_host.settings
		for s: Dictionary in net_host.seats:
			if JsonUtil.as_bool(s.get("bot", false)):
				bot_slots.append(JsonUtil.as_int(s["slot"]))
		bot_level = str(net_host.seat(JsonUtil.as_int(bot_slots[0])).get("bot_level", "easy")) if not bot_slots.is_empty() else "easy"
		net_host.state_changed.connect(_on_net_state)
		net_host.paused_changed.connect(func(on: bool, by: int) -> void: _on_net_pause(on, by, str(net_host.seat(by).get("name", ""))))
		net_host.kick_received.connect(_on_net_kick)
		net_host.player_changed.connect(func(slot: int, on: bool) -> void:
			var who: String = str(net_host.seat(slot).get("name", ""))
			if on:
				hud.hide_drop()
				hud.toast("%s is back" % who)
			elif not state.is_over():
				hud.show_drop(who, true))
	elif net_role == "client":
		net_client = net["node"]
		net_client.stream_speed_changed.connect(func(s: float) -> void:
			# Watching along: this table's clock is the host's.
			_replay_frozen = s <= 0.0
			if s > 0.0:
				_replay_speed = s
			Engine.time_scale = s)
		settings = MatchSettings.from_dict(net_client.settings)
		state = net_client.state
		net_client.state_received.connect(func(_s: GameState) -> void: _on_net_state())
		net_client.move_refused.connect(func(_m: Dictionary, why: String) -> void: hud.toast(why, Palette.FG))
		net_client.balls_received.connect(_on_net_balls)
		net_client.mines_received.connect(_on_net_mines)
		net_client.glass_received.connect(_glass_hit)
		net_client.blade_received.connect(_show_cut)
		net_client.clocks_received.connect(_on_net_clocks)
		net_client.paused_changed.connect(_on_net_pause)
		net_client.player_changed.connect(func(_slot: int, name: String, on: bool) -> void:
			hud.toast("%s %s" % [name, "is back" if on else "dropped; waiting…"]))
		net_client.disconnected.connect(func(why: String) -> void:
			hud.net_paused = "Lost the host (%s). Esc → Main menu" % why
			hud.refresh()
			if not state.is_over() and not net_client.replay_stream:
				var host_name: String = "The host"
				for p: Variant in net_client.players:
					if JsonUtil.as_int(JsonUtil.as_dict(p).get("slot", -1)) == 0:
						host_name = str(JsonUtil.as_dict(p).get("name", host_name))
				hud.show_drop(host_name, false))
		net_client.match_over.connect(func(summary: Dictionary, record: MatchRecord) -> void:
			# The host keeps the stats; the guest keeps its own replay (GDD 2).
			_end_moment()
			hud.end_summary = summary
			if record != null:
				_net_record = record
				ReplayStore.save_replay(record)
			hud.refresh())
		net_client.back_in_lobby.connect(func() -> void: get_tree().change_scene_to_file(LOBBY_SCENE))
		# The host turned the replay everyone was watching into a match ("continue from here"): this table opens
		# again as a seat in it, once its first state is in.
		net_client.match_started.connect(func(_info: Dictionary) -> void: _client_restart = true)
		net_client.state_received.connect(func(_s: GameState) -> void:
			if _client_restart and is_inside_tree():
				_client_restart = false
				MatchLaunch.config = {"net": {"role": "client", "node": net_client}, "settings": MatchSettings.from_dict(net_client.settings),
					"decks": [], "bots": PackedInt32Array(), "seed": 0}
				get_tree().change_scene_to_file(MATCH_SCENE))
	if _replay != null:
		_frame = clampi(JsonUtil.as_int(_config.get("frame", 0)), 0, _replay.frame_count() - 1)
		state = _replay.state_at(_frame)
		bot_slots = []
	elif net_role != "":
		pass
	elif resume_from != null:
		recorder = MatchRecorder.resume(engine, resume_from, JsonUtil.as_int(_config.get("frame", -1), -1))
	else:
		var seats: Array = []
		for i: int in decks.size():
			var d: Dictionary = JsonUtil.as_dict(decks[i])
			seats.append({"name": d.get("name", ""), "bot": bot_slots.has(i), "bot_level": bot_level, "deck_name": d.get("deck_name", "")})
		recorder = MatchRecorder.start(engine, settings, decks, seed_, seats, str(ProjectSettings.get_setting("application/config/version", "")))
	if recorder != null:
		state = recorder.state
	if state == null:
		push_error("no state to show")
		get_tree().change_scene_to_file(MENU_SCENE)
		return
	for slot: Variant in bot_slots:
		bots[JsonUtil.as_int(slot)] = Bot.new(seed_ + JsonUtil.as_int(slot), Bot.level_from(bot_level))

	TableEnv.add_to(self)
	arena = Arena.new()
	arena.name = "Arena"
	add_child(arena)
	arena.build(HexMap.new(settings.map_size, tuning.hex_size), tuning)
	world = ArenaWorld.new(tuning, arena, engine.terrain(state))
	arena.set_terrain(world.terrain)
	_balls = Node3D.new()
	_balls.name = "Balls"
	add_child(_balls)
	_battle_fx = Node3D.new()
	_battle_fx.name = "BattleFx"
	add_child(_battle_fx)
	_target_fx = Node3D.new()
	_target_fx.name = "TargetFx"
	add_child(_target_fx)
	_tokens = Node3D.new()
	_tokens.name = "Tokens"
	add_child(_tokens)
	_stage_locks = StageLocks.new()
	_stage_locks.name = "StageLocks"
	add_child(_stage_locks)
	_core_fx = CoreFx.new()
	_core_fx.name = "CoreFx"
	add_child(_core_fx)
	_mine_fx = MineFx.new(_core_fx)
	_mine_fx.name = "MineFx"
	_mine_fx.shake = func(k: float) -> void: cam.shake(k, 0.35)
	add_child(_mine_fx)
	_meal_fx = MealFx.new()
	_meal_fx.name = "MealFx"
	_meal_fx.ball = func(id: String) -> BallBody: return _bodies.get(id)
	_meal_fx.view = func(id: String) -> BallView: return _views.get(id)
	_meal_fx.front = func() -> float: return -1.0 if cam.is_flipped() else 1.0
	# A ball that opened only to eat closes again.
	_meal_fx.fed.connect(func(id: String) -> void:
		if state != null and state.hero(id) != null and not _runner.is_running() and not _launching:
			_sync_hero(state.hero(id)))
	add_child(_meal_fx)
	_rounds_fx = RoundsFx.new()
	_rounds_fx.name = "RoundsFx"
	_rounds_fx.ball = func(id: String) -> BallBody: return _bodies.get(id)
	_rounds_fx.hit.connect(func(_at: Vector3) -> void: cam.shake(0.08, 0.08))
	add_child(_rounds_fx)
	_arrival = CoreArrival.new()
	_arrival.name = "CoreArrival"
	_arrival.shake = func(k: float) -> void: cam.shake(k, 0.25)
	add_child(_arrival)
	_stage_locks.setup(arena, tuning.hex_size)
	_walk_pick = Node3D.new()
	_walk_pick.name = "WalkPick"
	add_child(_walk_pick)
	_laid_walls = Node3D.new()
	_laid_walls.name = "LaidWalls"
	add_child(_laid_walls)
	_dq3 = DQ3Fx.new()
	_dq3.name = "DQ3Fx"
	_dq3.where = func(id: String) -> Array:
		var b: BallBody = _bodies.get(id)
		var v: BallView = _views.get(id)
		if b == null or v == null:
			return [Vector3.ZERO, 0.6, Vector3.ZERO, false]
		return [b.global_position, b.radius(), v.head_top(), b.visible]
	_dq3.burst.connect(func() -> void: cam.shake(0.8, 0.5))
	add_child(_dq3)
	_dq4 = DQ4Fx.new()
	_dq4.name = "DQ4Fx"
	_dq4.where = _dq3.where
	add_child(_dq4)
	_move_pick = Node3D.new()
	_move_pick.name = "StageMovePick"
	add_child(_move_pick)
	_walk_marks = Node3D.new()
	_walk_marks.name = "WalkMarks"
	add_child(_walk_marks)
	_runner = RollRunner.new()
	_runner.name = "RollRunner"
	_runner.finished.connect(_on_roll_finished)
	add_child(_runner)
	cam = OrbitCamera.new()
	cam.name = "Camera"
	add_child(cam)
	cam.side_arrows = _replay == null
	cam.frame_table(arena.extent(), 0.13, 1.32)

	_line_mat = MeshKit.unshaded(Color.WHITE)
	var marks_mi := MeshInstance3D.new()
	marks_mi.mesh = _marks
	marks_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marks_mi)
	var gauge_mi := MeshInstance3D.new()
	gauge_mi.mesh = _gauges
	gauge_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gauge_mi)
	var ghost_mi := MeshInstance3D.new()
	ghost_mi.mesh = _energy_ghosts
	ghost_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost_mi)
	_sling = Slingshot.new(tuning)
	add_child(_sling.make_instance())

	_build_balls()
	# The match's music under the whole match (music/match.*; Marko 2026-11-15, option C: the franchises play in battles).
	Sound.music(get_tree(), "match")
	_build_hud()
	_build_bochet()
	# The Assists in play stand as figures at the ends of the start zones (Marko 2026-12-02).
	_assist_figs = AssistFigures.new()
	_assist_figs.name = "AssistFigures"
	add_child(_assist_figs)
	_assist_figs.setup(db, engine, arena, tuning, _bochet, cam.is_flipped())
	_assist_figs.bodies = _bodies
	if net_role == "host" and net_host.paused:
		# A carried-on match waits for the others, paused (NetHost.resume_match).
		_on_net_pause(true, net_host.paused_by, str(net_host.seat(net_host.paused_by).get("name", "")))
	elif net_role == "client" and net_client.paused:
		# The same for a guest: the match came up while paused (a carried-on match waiting, a pause before the scene).
		_on_net_pause(true, -1, net_client.paused_by_name)
	_sync()
	if state.turn == 0 and _replay == null and resume_from == null and not _demo and not _setup_begun():
		# A new match: the last one's battle pictures (menu idle preview) make way.
		ReplayStore.clear_highlights()
		_show_initiative()
	if _streaming():
		net_host.stream_start(_replay)
		net_host.stream_state(state)



## Setup has started already (a stage is down): a match carried on online, the who-starts dice are over.
func _setup_begun() -> bool:
	for st: StageState in state.stages:
		if st.placed:
			return true
	return false


## The host watching a replay with its table: every frame goes out (NetHost.stream_*).
func _streaming() -> bool:
	return net_role == "host" and _replay != null


func _exit_replay() -> void:
	if _streaming():
		net_host.stream_end()
		get_tree().change_scene_to_file(LOBBY_SCENE)
		return
	get_tree().change_scene_to_file(REPLAYS_SCENE)


## A new match: both players roll two dice on screen; the higher total starts (the engine has
## drawn it already, the dice only show it). Bots wait until the dice are gone.
func _show_initiative() -> void:
	var dice := InitiativeDice.new()
	var names := PackedStringArray()
	var colors: Array[Color] = []
	for p: PlayerState in state.players:
		names.append(hud.player_name(p.slot))
		colors.append(Palette.team(state.team_of(p.slot)))
	hud.get_parent().add_child(dice)
	# People here throw by hand (playtest 2026-10-30); bots wait until the dice are gone.
	var people := PackedInt32Array()
	for slot: int in hud.local_slots:
		if not bots.has(slot):
			people.append(slot)
	# People at other computers throw there; their word comes over the network.
	var away := PackedInt32Array()
	var seats: Array = net_host.public_seats() if net_role == "host" else (net_client.players if net_role == "client" else [])
	for one: Variant in seats:
		var seat: Dictionary = JsonUtil.as_dict(one)
		var at: int = JsonUtil.as_int(seat.get("slot", -1), -1)
		if at >= 0 and not hud.local_slots.has(at) and not JsonUtil.as_bool(seat.get("bot", false)):
			away.append(at)
	dice.setup(state.rng_seed, state.initiative, names, colors, people, away)
	if net_role == "host":
		dice.threw.connect(net_host.throw_dice)
		net_host.dice_thrown.connect(dice.throw_remote)
		for slot: int in net_host.thrown:
			dice.throw_remote(slot)
	elif net_role == "client":
		dice.threw.connect(func(_slot: int) -> void: net_client.send_dice())
		net_client.dice_thrown.connect(dice.throw_remote)
		for slot: int in net_client.thrown:
			dice.throw_remote(slot)
	_bot_wait = 3600.0
	# The setup tray waits for the dice (playtest 2026-11-06).
	hud.intro_dice = true
	hud.refresh()
	dice.finished.connect(func() -> void:
		_bot_wait = BOT_DELAY
		hud.intro_dice = false
		hud.refresh())


# --- scene ------------------------------------------------------------------

func _build_balls() -> void:
	for h: HeroState in state.heroes:
		var card: CardDef = db.catalog.get_card(h.card_id)
		var def: HeroDef = _hero_def(h.card_id)
		var b := BallBody.new()
		b.puppet = _replay != null or net_role == "client"
		b.name = h.id.replace(":", "_")
		b.setup(h.id, engine.weight(h), world)
		var v := BallView.new()
		var color: Color = def.ball_color if def != null else Palette.hero(card.color if card != null else "")
		var accent: Color = def.ball_accent if def != null else Palette.DEFAULT_ACCENT
		v.configure(color, accent, Palette.team(state.team_of(h.owner)),
			db.hero_emblem(def), db.sprite(def) if def != null else null,
			card.color if card != null else "")
		v.set_radius(b.radius())
		b.add_child(v)
		_balls.add_child(b)
		b.place(_strip_spot(h))
		var id: String = h.id
		b.moved.connect(func(d: Vector3) -> void:
			# A ball in Evil Bochet's hand does not roll there.
			if _bochet == null or not _bochet.holds(id):
				v.roll(d))
		# Sounds of the table (Marko 2026-11-15; files in data/audio/sfx/, see Sound).
		b.motion_started.connect(func(_ball: BallBody, thrown: bool) -> void:
			if thrown:
				Sound.play(get_tree(), "launch"))
		b.bumped.connect(func(_ball: BallBody, wall: bool, strength: float) -> void:
			Sound.play(get_tree(), "bump_wall" if wall else "bump_ball", strength))
		b.went_out.connect(func(_ball: BallBody, _reason: String) -> void:
			Sound.play(get_tree(), "ring_out"))
		b.glass_struck.connect(func(on_it: BallBody, by: BallBody) -> void:
			_glass_hit(on_it.ball_id, by.ball_id)
			if net_role == "host":
				net_host.send_glass(on_it.ball_id, by.ball_id))
		v.settle()
		_bodies[h.id] = b
		_views[h.id] = v
		world.bodies.append(b)
		_runner.watch(b)


func _hero_def(card_id: String) -> HeroDef:
	for d: HeroDef in db.heroes:
		if d.id == card_id:
			return d
	return null


## Evil Bochet holding the table, for whoever watches at this screen and on their side (Settings → Quality
## and effects). Without its model in the data folder, or switched off, the table keeps its slab.
func _build_bochet() -> void:
	if not GameSettings.effect("bochet"):
		return
	_bochet = Bochet.make(db.data_dir(), arena, cam, cam.is_flipped())
	if _bochet == null:
		return
	add_child(_bochet)
	# A ball he takes down (a KO hole, or a ring-out that knocked it out) is gone when he has taken it, and
	# its KO announcement comes then.
	_bochet.kept.connect(func(id: String) -> void:
		var h: HeroState = state.hero(id)
		if h != null and h.is_ko() and _bodies.has(id):
			_bodies[id].visible = false
		hud.ko_done(id))
	_bochet.slow_ko = GameSettings.effect("slow_mo")
	_bochet.eyes_on = GameSettings.effect("bochet_eyes")
	hud.bochet = true
	hud.ko_due.connect(_start_ko_holes)
	hud.glass_due.connect(_play_glass)
	arena.sink_table()
	# Under the table his abyss (or the violet light), not the slab (Marko 2026-11-13).
	add_child(TableFloor.make(arena, GameSettings.under_table()))
	cam.frame_table(arena.extent(), Bochet.VIEW_NEAR_BIAS, Bochet.VIEW_ZOOM)


## The holes of these knocked-out heroes open now (all that wait, with none named); a ball he cannot take
## any more is simply gone.
func _start_ko_holes(ids: PackedStringArray = PackedStringArray()) -> void:
	var which: Array[String] = []
	if ids.is_empty():
		which.assign(_ko_due.keys())
	else:
		which.assign(ids)
	for id: String in which:
		if not _ko_due.has(id):
			continue
		_ko_due.erase(id)
		if _bochet == null or not _bochet.ko_hole(id):
			if _bodies.has(id):
				_bodies[id].visible = false
			hud.ko_done(id)


## Seconds left on the move timer of a player at this screen, INF when none runs (Bochet drums on the edge).
func _local_clock_left() -> float:
	var left: float = INF
	for slot: int in _clocks:
		if hud.local_slots.has(slot) and not bots.has(slot):
			left = minf(left, JsonUtil.as_float(_clocks[slot]["left"]))
	return left


## Where a hero waits on its start strip: its own spot along the strip.
func _strip_spot(h: HeroState) -> Vector3:
	var team: int = state.team_of(h.owner)
	var mine: Array[HeroState] = state.heroes_of(h.owner)
	var i: int = mine.find(h)
	var xr: Vector2 = arena.strip_x_range(team)
	var t: float = float(i + 1) / float(mine.size() + 1)
	return arena.strip_point(team, lerpf(xr.x, xr.y, t), 1.0)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# Under the HUD: the arcs of status icons over the heroes' heads (MatchStatusArc).
	_status_arc = MatchStatusArc.new()
	layer.add_child(_status_arc)
	hud = MatchHud.new()
	layer.add_child(hud)
	var local := PackedInt32Array()
	if net_role == "host":
		if _replay == null:
			local.append(net_host.host_slot)
	elif net_role == "client":
		# A spectator (slot -1) plays nobody.
		if net_client.slot >= 0:
			local.append(net_client.slot)
		hud.spectating = net_client.spectating or net_client.replay_stream
		if net_client.replay_stream:
			# A replay the host streams: the balls follow the recorded paths, no prompts, no end screen.
			hud.replay = true
			net_client.roll_received.connect(func(o: RollOutcome) -> void: _play_roll(o))
	else:
		for p: PlayerState in state.players:
			if not bots.has(p.slot) and _replay == null:
				local.append(p.slot)
	hud.replay = _replay != null or (net_role == "client" and net_client.replay_stream)
	hud.setup(engine, state, db, local)
	# One player here, on the red team: the camera looks from their side (two at one screen keep blue).
	if local.size() == 1 and state.team_of(local[0]) == 1:
		cam.set_flipped(true)
	if _replay != null:
		_replay_bar = ReplayBar.new()
		_replay_bar.theme = UiTheme.get_theme()
		hud.add_child(_replay_bar)
		_replay_bar.step_pressed.connect(func(d: int) -> void:
			if d > 0:
				_next_phase()
			else:
				_previous_phase())
		_replay_bar.jump_pressed.connect(func(to_end: bool) -> void: _jump_replay(_replay.frame_count() - 1 if to_end else 0))
		_replay_bar.play_toggled.connect(_toggle_play)
		_replay_bar.speed_changed.connect(_set_replay_speed)
		_replay_bar.continue_pressed.connect(func() -> void:
			if not _replay.play_on_error().is_empty():
				hud.toast(_replay.play_on_error(), Palette.FG)
				return
			if _streaming():
				# Watched together: the people at the table play on from here (NetHost.continue_from).
				var why: String = net_host.continue_from(_replay, _frame)
				if not why.is_empty():
					hud.toast(why, Palette.FG)
					return
				MatchLaunch.config = {"net": {"role": "host", "node": net_host}, "settings": net_host.settings, "decks": [],
					"bots": PackedInt32Array(), "seed": 0}
				get_tree().change_scene_to_file(MATCH_SCENE)
				return
			MatchLaunch.config = MatchLaunch.from_record(_replay, _frame)
			get_tree().change_scene_to_file(MATCH_SCENE))
		_replay_bar.exit_pressed.connect(_exit_replay)
		_replay_bar.show_frame(_frame, _replay.frame_count(), state.turn, state.phase)
		if JsonUtil.as_bool(_config.get("autoplay", false)):
			_set_playing.call_deferred(true)
	hud.pass_pressed.connect(func(slot: int) -> void: _apply(Move.make(Move.PASS, slot)))
	hud.keep_pressed.connect(func(slot: int, keep: bool) -> void: _apply(Move.make(Move.MULLIGAN, slot, {"keep": keep})))
	hud.core_pressed.connect(_on_core_pressed)
	hud.table_combo_pressed.connect(func(slot: int, hero_id: String, combo_id: String) -> void:
		_apply(Move.make(Move.TABLE_COMBO, slot, {"combo": combo_id, "hero": hero_id})))
	hud.mine_picked.connect(func(slot: int, core: String, kind: String) -> void:
		_apply(Move.make(Move.PLANT_MINE, slot, {"core": core, "kind": kind})))
	hud.focus_changed.connect(func() -> void:
		_range_key = "-"
		_refresh_target_fx())
	hud.ball_spot = func(id: String) -> Vector2:
		if not _bodies.has(id) or cam.camera.is_position_behind(_bodies[id].global_position):
			return hud.size * 0.5
		return hud.get_global_transform_with_canvas().affine_inverse() * cam.camera.unproject_position(_bodies[id].global_position)
	hud.core_spot = func(id: String) -> Vector2:
		var c: CoreState = state.core(id)
		var at: Vector3 = Vector3.ZERO
		if c != null and not c.holder.is_empty() and _bodies.has(c.holder):
			at = _bodies[c.holder].global_position
		elif c != null and c.place == CoreState.ON_FIELD:
			at = arena.hex_center(c.hex)
		if cam.camera.is_position_behind(at):
			return hud.size * 0.5
		return hud.get_global_transform_with_canvas().affine_inverse() * cam.camera.unproject_position(at)
	hud.core_drop_picked.connect(func(slot: int, core: String) -> void: _apply(Move.make(Move.CHOOSE, slot, {"value": core})))
	hud.core_held.connect(func(core: String) -> void:
		_core_away[core] = true
		_core_flights.erase(core)
		if _core_tokens.has(core):
			_core_tokens[core].visible = false)
	hud.core_landed.connect(_core_is_there)
	hud.no_hero_pressed.connect(func(slot: int) -> void: _apply(Move.make(Move.SELECT, slot, {"hero": ""})))
	hud.card_pressed.connect(func(slot: int, cid: String, hero_id: String) -> void:
		var data: Dictionary = {"card": cid}
		if not hero_id.is_empty():
			data["hero"] = hero_id
			_flash_target(hero_id)
		# A play that needs one more answer (who takes the Equipment, which Assist goes) asks it first.
		var q: Dictionary = hud.play_question(slot, data)
		if not q.is_empty():
			hud.ask_play(slot, data, q, func(with: Dictionary) -> void: _apply(Move.make(Move.PLAY_CARD, slot, with)))
			return
		_apply(Move.make(Move.PLAY_CARD, slot, data)))
	hud.salvo_pressed.connect(func(slot: int, cid: String, hero_id: String, count: int) -> void:
		_flash_target(hero_id)
		_apply(Move.make(Move.PLAY_CARD, slot, {"card": cid, "hero": hero_id, "count": count})))
	hud.targeting_changed.connect(_refresh_target_fx)
	# Knight Armor (Marko's pick W1): CONFIRM WALK sends the walk as this player's aim, secret like a throw.
	hud.walk_confirmed.connect(func(slot: int, to: Vector2i) -> void:
		hud.pick_walks.erase(slot)
		_apply(Move.make(Move.AIM, slot, {"walk": Hex.to_json(to)})))
	hud.leap_confirmed.connect(func(slot: int, cid: String, to: Vector2i) -> void:
		hud.pick_walks.erase(slot)
		hud.pick_leaps.erase(slot)
		_apply(Move.make(Move.AIM, slot, {"leap": Hex.to_json(to), "card": cid})))
	hud.leap_picked.connect(func() -> void:
		_range_key = "-"
		_draw_walk_pick()
		_draw_marks())
	hud.pick_confirmed.connect(func(slot: int, hero_id: String, roll: bool) -> void:
		var data: Dictionary = {"hero": hero_id, "roll": roll}
		# A hero hidden in a companion comes out where its player clicked (Marko 2026-11-22); with one exit, there.
		var hid: HeroState = state.hero(hero_id)
		if hid != null and hid.is_hidden():
			var exits: Array[Vector2i] = engine.shelter_exits(state, hid)
			if exits.size() > 1 and not (hud.pick_exits.has(slot) and exits.has(hud.pick_exits[slot])):
				hud.toast("Click a lit hex where %s comes out" % hud.hero_name(hid), Palette.GOLD)
				return
			if not exits.is_empty():
				var at: Vector2i = hud.pick_exits.get(slot, exits[0])
				data["hex"] = Hex.to_json(at)
		hud.picks.erase(slot)
		hud.pick_rolls.erase(slot)
		hud.pick_exits.erase(slot)
		_apply(Move.make(Move.SELECT, slot, data)))
	hud.laid_changed.connect(func() -> void:
		_range_key = "-"
		_draw_laid()
		_draw_marks())
	hud.battle_cam_pressed.connect(_toggle_battle_cam)
	hud.battle_resolved.connect(_on_battle_resolved)
	hud.shown_battle_changed.connect(_on_shown_battle_changed)
	hud.damage_pressed.connect(func(slot: int, target: String, cards: Array) -> void: _apply(Move.make(Move.DAMAGE_TO, slot, {"target": target, "cards": cards})))
	hud.energy_pressed.connect(func(slot: int, split: Dictionary) -> void: _apply(Move.make(Move.STAGE_ENERGY, slot, {"split": split})))
	hud.stage_anchor = _stage_anchor
	hud.choose_pressed.connect(func(slot: int, value: Variant) -> void: _apply(Move.make(Move.CHOOSE, slot, {"value": value})))
	hud.ability_pressed.connect(func(slot: int, hero_id: String, card_id: String, index: int) -> void:
		_apply(Move.make(Move.USE_ABILITY, slot, {"hero": hero_id, "card": card_id, "index": index})))
	hud.hero_clicked.connect(_on_hero_clicked)
	# A hero panel under the mouse opens with its stats and lights its ball, as hovering the ball
	# does (Marko 2026-11-06).
	hud.hero_hovered.connect(func(id: String) -> void: _set_hover(id, true))
	hud.card_played.connect(_ghost_card)
	hud.power_taken.connect(_power_flies)
	hud.ability_fired.connect(_ability_fx)
	hud.board_hovered.connect(func(hexes: Array[Vector2i]) -> void:
		_board_marks = hexes
		_refresh_range())
	hud.ball_choice_made.connect(func(_id: String) -> void: _refresh_target_fx())
	hud.menu_pressed.connect(_toggle_menu)
	hud.leave_pressed.connect(_leave)
	hud.rematch_pressed.connect(_rematch)
	hud.bug_opened.connect(_review_bug)
	hud.bug_deleted.connect(_delete_bug)
	hud.new_match_pressed.connect(func() -> void:
		await _snapshot()
		get_tree().change_scene_to_file(SETUP_SCENE))
	hud.watch_replay_pressed.connect(func() -> void:
		var rec: MatchRecord = recorder.record if recorder != null else _net_record
		if rec == null:
			hud.toast("The replay has not come in yet", Palette.FG)
			return
		# Watching ends the online session; the replay stays in Replays.
		_close_net()
		MatchLaunch.config = MatchLaunch.from_record(rec, 0, true)
		get_tree().change_scene_to_file(MATCH_SCENE))
	hud.setup_item_pressed.connect(func(id: String) -> void:
		_setup_pick = id
		_range_key = "-"
		hud.setup_pick = _setup_item()
		hud.refresh())
	hud.new_match = net_role.is_empty()
	if net_role == "host":
		hud.rematch_text = "Back to the lobby"
	elif net_role == "client":
		hud.rematch_text = ""
	_menu = _build_menu_overlay()
	layer.add_child(_menu)


## The pause menu (Esc / MENU), like the main menu: a dark slanted band on the left with PAUSED,
## the turn and the entries in big italics; the match log on the right.
func _build_menu_overlay() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.get_theme()
	root.visible = false
	# Over the HUD's raised pieces (a picked card, the hero panels showed through it).
	root.z_index = 100
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var band := Panel.new()
	var sb: StyleBoxFlat = UiTheme.box(Color(Palette.PANEL_SOLID, 0.97), 0)
	sb.skew = Vector2(0.12, 0)
	sb.expand_margin_left = 120
	sb.border_color = Palette.ACCENT
	sb.border_width_right = 4
	band.add_theme_stylebox_override("panel", sb)
	band.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	band.offset_right = 520
	root.add_child(band)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 70
	col.offset_right = 470
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 4)
	root.add_child(col)
	col.add_child(UiTheme.label("PAUSED", 76))
	_menu_info = UiTheme.label("", 18, Palette.MUTED, false)
	col.add_child(_menu_info)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	col.add_child(gap)
	_menu_first = _menu_entry(col, "RESUME", _toggle_menu)
	for slot: int in hud.local_slots:
		var who: String = (" · " + hud.player_name(slot).to_upper()) if hud.local_slots.size() > 1 else ""
		_menu_entry(col, "SURRENDER" + who, func() -> void:
			_toggle_menu()
			_apply(Move.make(Move.SURRENDER, slot)))
	_menu_entry(col, "SETTINGS", _open_settings)
	_menu_entry(col, "MAIN MENU", _leave)

	# The match log, right: newest at the bottom.
	var log_box := VBoxContainer.new()
	_menu_side(log_box)
	root.add_child(log_box)
	_menu_log_box = log_box
	# Tabs MATCH LOG, COMBO LIST when there are combos (Marko 2026-11-07) and RULES (2026-11-11, G1).
	log_box.add_child(_menu_tabs("log"))
	_menu_log = PanelContainer.new()
	_menu_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_log.add_theme_stylebox_override("panel", UiTheme.box(Color(Palette.PANEL_SOLID, 0.9), 0, Color(0, 0, 0, 0), 22, 16))
	log_box.add_child(_menu_log)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_log.add_child(scroll)
	# Rich text: turn headings, names in team colours, damage in red (Marko 2026-11-01).
	var log_text := RichTextLabel.new()
	log_text.name = "Text"
	log_text.bbcode_enabled = true
	log_text.fit_content = true
	log_text.scroll_active = false
	log_text.selection_enabled = true
	log_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_text.add_theme_color_override("default_color", Color("d8d3cb"))
	log_text.add_theme_font_size_override("normal_font_size", 15)
	log_text.add_theme_font_size_override("bold_font_size", 15)
	log_text.add_theme_font_size_override("italics_font_size", 15)
	log_text.add_theme_constant_override("line_separation", 5)
	scroll.add_child(log_text)
	_combo_box = _build_combo_box()
	root.add_child(_combo_box)
	_rules_box = _build_rules_box()
	root.add_child(_rules_box)
	return root


## The combo list (combo plan step 6), like a fighting game's move list: the combos this screen's deck
## can make, or every combo (ALL). The opponent's deck never shows here.
func _build_combo_box() -> Control:
	var box := VBoxContainer.new()
	_menu_side(box)
	box.visible = false
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	var tabs: HBoxContainer = _menu_tabs("combos", false)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tabs)
	_combo_toggle = HBoxContainer.new()
	_combo_toggle.add_theme_constant_override("separation", 6)
	head.add_child(_combo_toggle)
	head.add_child(_bug_menu_button())
	for all: bool in [false, true]:
		var b := Button.new()
		b.text = "ALL" if all else "YOUR DECK"
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void:
			_combo_all = all
			_fill_combos())
		_combo_toggle.add_child(b)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(Palette.PANEL_SOLID, 0.9), 0, Color(0, 0, 0, 0), 22, 16))
	box.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_combo_list = VBoxContainer.new()
	_combo_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combo_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_combo_list)
	return box


## The pause menu's right side, the same place for MATCH LOG, COMBO LIST and RULES (Marko 2026-11-13: switching
## tabs moved the tabs; the rules had a box of their own size), and the tabs' row the same height in each.
const MENU_TABS_H: float = 48.0


func _menu_side(box: VBoxContainer) -> void:
	box.anchor_left = 0.42
	box.anchor_right = 0.95
	box.anchor_top = 0.1
	box.anchor_bottom = 0.9
	box.add_theme_constant_override("separation", 10)


## The tabs over the pause menu's right side (Marko 2026-11-08, from the mockups): slanted buttons like YOUR
## DECK and ALL beside them, the open one straw. COMBO LIST only when there are combos.
func _menu_tabs(open: String, with_bug: bool = true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(0, MENU_TABS_H)
	var tabs: Array[String] = ["log"]
	if not engine.catalog.of_type("Combo").is_empty():
		tabs.append("combos")
	tabs.append("rules")
	for tab: String in tabs:
		var b := Button.new()
		b.text = {"log": "MATCH LOG", "combos": "COMBO LIST", "rules": "RULES"}[tab]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 24)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if tab == open:
			b.theme_type_variation = &"Gold"
		else:
			b.pressed.connect(func() -> void: _show_tab(tab))
		row.add_child(b)
	# F8 as a button at the row's right end (Marko 2026-12-13, D): a reminder of the key, smaller than the menu.
	if with_bug:
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(gap)
		row.add_child(_bug_menu_button())
	return row


func _bug_menu_button() -> Button:
	var bug := BugBox._button("F8  ·  REPORT A BUG", false, 17)
	bug.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bug.focus_mode = Control.FOCUS_NONE
	bug.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bug.pressed.connect(_bug_from_menu)
	return bug


## The pause menu's REPORT A BUG: as F8 there (a replay or the end screen through BugReporter).
func _bug_from_menu() -> void:
	if _bug_box != null or BugReporter.is_open():
		return
	if _replay != null or state == null or state.is_over():
		BugReporter.report()
	else:
		_open_bug()


## The right side shows the match log ("log"), the combo list ("combos") or the rules ("rules").
func _show_tab(tab: String) -> void:
	if _combo_box == null:
		return
	_menu_log_box.visible = tab == "log"
	_combo_box.visible = tab == "combos"
	_rules_box.visible = tab == "rules"
	if tab == "combos":
		_fill_combos()
	elif tab == "rules":
		_fill_rules()


## The players' rules (Marko 2026-11-11, G1): the sections on the left, the open one on the right. The text is
## data/rules/rules.md in the shared folder, the same file as Card Studio's Rules page (RulesText).
func _build_rules_box() -> Control:
	var box := VBoxContainer.new()
	_menu_side(box)
	box.visible = false
	box.add_child(_menu_tabs("rules"))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var toc_scroll := ScrollContainer.new()
	toc_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	toc_scroll.custom_minimum_size.x = 210
	row.add_child(toc_scroll)
	_rules_toc = VBoxContainer.new()
	_rules_toc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_toc.add_theme_constant_override("separation", 2)
	toc_scroll.add_child(_rules_toc)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(Palette.PANEL_SOLID, 0.9), 0, Color(0, 0, 0, 0), 22, 18))
	row.add_child(panel)
	_rules_text = RichTextLabel.new()
	_rules_text.bbcode_enabled = true
	_rules_text.scroll_active = true
	_rules_text.selection_enabled = true
	_rules_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules_text.add_theme_color_override("default_color", Color("d8d3cb"))
	_rules_text.add_theme_font_override("normal_font", UiTheme.body_font())
	_rules_text.add_theme_font_override("bold_font", UiTheme.body_semibold())
	for kind: String in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		_rules_text.add_theme_font_size_override(kind, 16)
	_rules_text.add_theme_constant_override("line_separation", 6)
	panel.add_child(_rules_text)
	return box


## Read when the tab opens, so a change in the shared folder shows without restarting the match.
func _fill_rules() -> void:
	_rules = RulesText.sections(RulesText.read(db.data_dir()))
	MatchHud._clear(_rules_toc)
	if _rules.is_empty():
		_rules_text.text = "No rules in the shared folder yet (data/%s)." % RulesText.PATH
		return
	for k: int in _rules.size():
		var b := Button.new()
		b.text = str(_rules[k]["title"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 17)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var at: int = k
		b.pressed.connect(func() -> void: _show_rule(at))
		_rules_toc.add_child(b)
	_show_rule(clampi(_rule_open, 0, _rules.size() - 1))


func _show_rule(k: int) -> void:
	_rule_open = k
	for j: int in _rules_toc.get_child_count():
		(_rules_toc.get_child(j) as Button).theme_type_variation = &"Gold" if j == k else &""
	_rules_text.text = RulesText.page(_rules[k])
	_rules_text.scroll_to_line(0)


func _fill_combos() -> void:
	MatchHud._clear(_combo_list)
	var mine: PackedStringArray = _own_deck_cards()
	var has_deck: bool = not mine.is_empty()
	_combo_toggle.visible = has_deck
	var show_all: bool = _combo_all or not has_deck
	for i: int in _combo_toggle.get_child_count():
		var b: Button = _combo_toggle.get_child(i) as Button
		b.theme_type_variation = &"Gold" if (i == 1) == show_all else &""
	var shown: int = 0
	for c: CardDef in engine.catalog.of_type("Combo"):
		var makes: bool = has_deck and c.ingredients.size() >= 2 and Array(c.ingredients).all(func(id: String) -> bool: return mine.has(id))
		if has_deck and not makes and not show_all:
			continue
		_combo_list.add_child(_combo_row(c, makes or not has_deck, has_deck, mine))
		shown += 1
	if shown == 0:
		var none: Label = UiTheme.label("Your deck makes no combo. ALL shows every combo.", 20, Palette.MUTED, false)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_combo_list.add_child(none)


## One combo: its card (its text is on it), name and extra energy, its two cards (pictures, names, codes; one your deck
## lacks is dim).
func _combo_row(c: CardDef, lit: bool, has_deck: bool, mine: PackedStringArray) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var tex: Texture2D = db.thumb(c.id) if db.thumb(c.id) != null else db.large(c.id)
	if tex != null:
		var a: float = float(tex.get_width()) / tex.get_height()
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.custom_minimum_size = Vector2(280, 280 / a)
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.material = MatchHud.round_corners(a)
		row.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	col.add_child(UiTheme.label(("%s   %d ENERGY   TABLE COMBO" if c.combo_kind == "table" else "%s   +%d ENERGY") % [c.name.to_upper(), c.extra_cost], 26, Palette.FG))
	var parts := HBoxContainer.new()
	parts.add_theme_constant_override("separation", 12)
	col.add_child(parts)
	for k: int in c.ingredients.size():
		var id: String = c.ingredients[k]
		if k > 0:
			var plus: Label = UiTheme.label("+", 34, Palette.GOLD)
			plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			parts.add_child(plus)
		parts.add_child(_combo_part(id, has_deck and not mine.has(id)))
	# Each combo on its own plate (Marko 2026-11-07: with several they ran together); one your deck
	# makes has a gold edge on the left, the same size as the others (the edge is drawn inside).
	var plate := PanelContainer.new()
	var sb: StyleBoxFlat = UiTheme.box(Palette.SURFACE_2, 0, Palette.LINE, 16, 14)
	if lit and has_deck:
		sb.border_color = Palette.GOLD
		sb.set_border_width_all(0)
		sb.border_width_left = 5
	plate.add_theme_stylebox_override("panel", sb)
	plate.add_child(row)
	if has_deck and not lit:
		col.add_child(UiTheme.label("NOT IN YOUR DECK", 15, Palette.MUTED))
		plate.modulate.a = 0.6
	return plate


## One card of a combo: its picture, name and code under it; dim when your deck lacks it.
func _combo_part(id: String, missing: bool) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.custom_minimum_size.x = 120
	var tex: Texture2D = db.thumb(id) if db.thumb(id) != null else db.large(id)
	if tex != null:
		var a: float = float(tex.get_width()) / tex.get_height()
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.custom_minimum_size = Vector2(120, 120 / a)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.material = MatchHud.round_corners(a)
		box.add_child(pic)
	var card: CardDef = engine.catalog.get_card(id)
	var name: Label = UiTheme.label(card.name if card != null else "?", 17, Palette.GOLD, false)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.custom_minimum_size.x = 120
	box.add_child(name)
	var code: Label = UiTheme.label(id, 14, Palette.MUTED, false)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(code)
	if missing:
		box.modulate.a = 0.45
	return box


## The cards of the deck this screen plays: from the match record (local, host), or the deck this
## guest sent (online). Empty when nobody here plays (a replay, a spectator).
func _own_deck_cards() -> PackedStringArray:
	var slot: int = hud.hand_slot()
	if slot < 0 and not hud.local_slots.is_empty():
		slot = hud.local_slots[0]
	if slot < 0 or _replay != null:
		return PackedStringArray()
	var deck: Dictionary = {}
	if net_role == "client":
		deck = net_client.my_deck if net_client != null else {}
	elif recorder != null and slot < recorder.record.decks.size():
		deck = JsonUtil.as_dict(recorder.record.decks[slot])
	return PackedStringArray(JsonUtil.as_dict(deck.get("cards", {})).keys())


## One entry of the pause menu: big italic, left; the first one red.
func _menu_entry(col: VBoxContainer, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = &"MenuItem"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 40)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size = Vector2(260, 0)
	b.pressed.connect(cb)
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	col.add_child(b)
	return b


func _toggle_menu() -> void:
	if state.is_over() and _replay == null:
		_leave()
		return
	_menu.visible = not _menu.visible
	hud.set_menu_open(_menu.visible)
	if _menu.visible:
		# Nothing goes on under it: no ball stays lit, no throw stays in the hand.
		_set_hover("", true)
		if _sling.is_aiming():
			_sling.cancel()
			arena.set_grid_emphasis(false)
			_refresh_target_fx()
		var phase: String = MatchHud._ribbon_phase(state.phase).to_upper()
		_menu_info.text = ("TURN %d  ·  %s PHASE" % [state.turn, phase]) if state.turn > 0 else "SETUP"
		_fill_menu_log()
		_show_tab("log")
		_menu_first.grab_focus.call_deferred()


## Settings over the match (Marko 2026-11-07): the same screen as from the main menu; Back or Esc
## comes back to the pause menu, the match is never left. Changes apply at once.
func _open_settings() -> void:
	if _settings != null:
		return
	_settings = (load(SETTINGS_SCENE) as PackedScene).instantiate() as Control
	_settings.set("on_back", _close_settings)
	_settings.z_index = 110
	_menu.get_parent().add_child(_settings)


func _close_settings() -> void:
	if _settings == null:
		return
	_settings.queue_free()
	_settings = null
	# What Settings changed for Evil Bochet shows at once (Marko 2026-11-13: his eyes stayed after Hands only);
	# switching him on or off altogether waits for the next match (his table is built with it).
	if _bochet != null:
		_bochet.set_eyes(GameSettings.effect("bochet_eyes"))
		_bochet.slow_ko = GameSettings.effect("slow_mo")
	hud.refresh()
	_menu_first.grab_focus.call_deferred()


## The whole log in the pause menu, newest at the bottom, scrolled there.
func _fill_menu_log() -> void:
	if _menu_log == null:
		return
	var text: RichTextLabel = _menu_log.find_child("Text", true, false) as RichTextLabel
	text.text = hud.log_bbcode()
	var scroll: ScrollContainer = text.get_parent() as ScrollContainer
	await get_tree().process_frame
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


## Back to the main menu; an online match closes its link first.
func _leave() -> void:
	DiscordPresence.menu()
	await _snapshot()
	_close_net()
	get_tree().change_scene_to_file(MENU_SCENE)


## What Discord shows during the match (DiscordPresence, review item 32): the mode and against whom, then the turn
## and the stages each side holds, with the time played.
func _update_presence() -> void:
	if state == null or hud == null:
		return
	if _presence_since == 0:
		_presence_since = int(Time.get_unix_time_from_system())
	var mode: String = {"standard": "Standard", "fast": "Fast", "chaos": "Chaos", "bo3": "Best of 3", "draft": "Draft"}.get(state.settings.mode, "Custom")
	var who: String = "local, two players"
	if _replay != null:
		who = "watching a replay"
	elif hud.spectating:
		who = "watching an online match"
	elif net_role != "":
		who = "online"
	elif not bots.is_empty():
		who = "vs Bot (%s)" % _presence_bot.capitalize()
	var line: String = "Setting up"
	if state.is_over():
		line = "Match over"
	elif state.turn > 0:
		var me: int = hud.local_slots[0] if not hud.local_slots.is_empty() else 0
		var foe: int = engine.other_slot(state, me)
		line = "Turn %d  ·  points %d–%d" % [state.turn, state.points_of(state.team_of(me)), state.points_of(state.team_of(foe))] if state.settings.points() \
			else "Turn %d  ·  stages %d–%d" % [state.turn, engine.claimed_count(state, me), engine.claimed_count(state, foe)]
	DiscordPresence.show("%s  ·  %s" % [mode, who], line, _presence_since)


## A picture of the table (no HUD) for the main menu's Play tile; not while watching a replay.
func _snapshot() -> void:
	if _replay != null or _demo or state == null or not is_inside_tree():
		return
	var menu_was: bool = _menu.visible
	hud.visible = false
	_menu.visible = false
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	hud.visible = true
	_menu.visible = menu_was
	var names := PackedStringArray()
	for p: PlayerState in state.players:
		names.append(hud.player_name(p.slot))
	var caption: String = "Last match: %s  ·  turn %d" % [" vs ".join(names), state.turn]
	if state.is_over():
		caption += "  ·  " + ("draw" if state.winner < 0 else "%s won" % hud.player_name(state.winner))
	ReplayStore.save_last_shot(img, caption)


func _close_net() -> void:
	if net_host != null:
		net_host.link.close()
		net_host.queue_free()
		net_host = null
	if net_client != null:
		net_client.link.close()
		net_client.queue_free()
		net_client = null


func _rematch() -> void:
	if net_role == "host":
		# Online: everyone goes back to the lobby, keeps the seat and the deck, presses Ready.
		net_host.back_to_lobby()
		get_tree().change_scene_to_file(LOBBY_SCENE)
		return
	# A series (Best of 3): back to the setup for the next game's stages and cores; a finished
	# series leaves the setup to start a new one.
	if _local_series():
		if MatchSeries.current.is_over():
			MatchSeries.current = null
		get_tree().change_scene_to_file(SETUP_SCENE)
		return
	var settings: MatchSettings = _config["settings"]
	var c: Dictionary = _config.duplicate()
	c["settings"] = MatchSettings.from_dict(settings.to_dict())
	c["seed"] = randi()
	MatchLaunch.config = c
	get_tree().change_scene_to_file(MATCH_SCENE)


## The end screen's series line (Best of 3) and what its first button does next.
func _refresh_series() -> void:
	var s: MatchSeries = null
	if net_role == "host":
		s = net_host.series
	elif net_role == "client":
		s = MatchSeries.from_dict(net_client.series) if not net_client.series.is_empty() else null
	elif _local_series():
		s = MatchSeries.current
	if s == null or s.games == 0:
		hud.series_text = ""
		return
	var line: String = "SERIES %s" % s.score()
	if s.is_over():
		line += ("  ·  %s TAKES THE SERIES" % hud.player_name(s.winner()).to_upper()) if s.winner() >= 0 else "  ·  A DRAWN SERIES"
	else:
		line += "  ·  GAME %d NEXT" % (s.games + 1)
	hud.series_text = line
	if net_role == "":
		hud.rematch_text = "New series" if s.is_over() else "Next game"


# --- moves ------------------------------------------------------------------

func _apply(m: Move) -> void:
	if _runner.is_running() or _launching:
		return
	if net_role == "client":
		net_client.send_move(m)
		return
	if net_role == "host":
		# NetHost.apply emits state_changed, which saves and redraws (_on_net_state).
		var why: String = net_host.apply(m)
		if not why.is_empty():
			hud.toast(why, Palette.FG)
		return
	if recorder == null:
		return
	var err: String = recorder.apply(m)
	if not err.is_empty():
		hud.toast(err, Palette.FG)
		return
	_after_change()
	_sync()


## The host sent a new state (host: after any seat's move; client: always).
func _on_net_state() -> void:
	if net_role == "client":
		# The roll is over: the state puts the balls where they ended.
		_net_to.clear()
		_net_dir.clear()
		_core_field = null
		if not net_client.state.awaiting_roll:
			_kicked = PackedStringArray()
		state = net_client.state
		hud.state = state
		if net_client.replay_stream:
			# Watching along: the host's next state ends the throw still shown here, and a jump is no animation.
			_replay_run += 1
			_launching = false
			if net_client.stream_jump:
				_show_at_once()
				return
	else:
		_after_change()
	_sync()


## The pause line for everyone at the table; a bug report says so (Marko 2026-12-13: the other player saw only
## "Paused by" and not why).
func _on_net_pause(on: bool, _by: int, name: String) -> void:
	var why: String = net_host.paused_why if net_role == "host" else (net_client.paused_why if net_role == "client" else "")
	if not on:
		hud.net_paused = ""
	elif why == "bug":
		hud.net_paused = "%s is reporting a bug" % (name if not name.is_empty() else "Someone")
	elif why == "wait":
		hud.net_paused = "Waiting for everyone to come back"
	else:
		hud.net_paused = "Paused by %s" % name
	hud.refresh()


## Ball positions from the host while its physics runs.
func _on_net_balls(positions: Dictionary) -> void:
	if not hud.rolling:
		hud.rolling = true
		hud.refresh()
		_say_kick()
	for id: Variant in positions:
		if _extra != null and _extra.ball_id == str(id):
			if not _net_to.has(str(id)):
				_lower_extra()
		if _comp_bodies.has(str(id)) or (_extra != null and _extra.ball_id == str(id)):
			var cp: Array = JsonUtil.as_array(positions[id])
			if cp.size() == 3:
				_any_ball(str(id)).freeze = true
				_net_to[str(id)] = Vector3(JsonUtil.as_float(cp[0]), JsonUtil.as_float(cp[1]), JsonUtil.as_float(cp[2]))
			continue
		if not _bodies.has(str(id)):
			continue
		var p: Array = JsonUtil.as_array(positions[id])
		if p.size() != 3:
			continue
		var b: BallBody = _bodies[str(id)]
		b.freeze = true
		var to := Vector3(JsonUtil.as_float(p[0]), JsonUtil.as_float(p[1]), JsonUtil.as_float(p[2]))
		var was: Vector3 = _net_to.get(str(id), b.global_position)
		if Vector2(to.x - was.x, to.z - was.z).length() > 0.02 and not _is_jump(was, to):
			_net_dir[str(id)] = Vector3(to.x - was.x, 0.0, to.z - was.z).normalized()
		_net_to[str(id)] = to
	_net_touch_cores()


## Online guest: a core a ball runs over goes from the table at once, as on the host (playtest
## 2026-11-07: it went only when the roll was over). The state after the roll settles it.
func _net_touch_cores() -> void:
	for id: String in _net_to:
		_touch_cores(id, _net_to[id])


## The ball of hero `id` is at `to`: the cores it runs over there go from the table.
func _touch_cores(id: String, to: Vector3) -> void:
	if not _bodies.has(id) or arena.area_at(to) != BallWorld.Area.MAP:
		return
	if _core_field == null and (state.settings.spent_cores() or _has_meals()):
		_open_core_field()
	if _core_field != null:
		_core_field.watch(_hero_balls())
		_core_field.touch(id, to, _bodies[id].radius())
	if state.settings.spent_cores():
		return
	for c: CoreState in state.cores:
		if c.place != CoreState.ON_FIELD or c.is_meal() or not _core_tokens.has(c.id) or not _core_tokens[c.id].visible:
			continue
		var at: Vector3 = arena.hex_center(c.hex)
		if Vector2(to.x - at.x, to.z - at.z).length() < _bodies[id].radius() + CORE_RADIUS:
			_core_tokens[c.id].visible = false


## Saves the match in progress; when it is over, files the replay and the stats summary.
## A resumed match starts from the beginning of its last phase, so the save is only written
## when a new phase opens, not after every move.
func _after_change() -> void:
	if net_role == "client" or _demo:
		return
	if state.is_over():
		if _filed:
			return
		_filed = true
		_end_moment()
		_snapshot()
		if net_role == "":
			ReplayStore.clear_current()
		elif net_role == "host":
			ReplayStore.clear_current_online()
		ReplayStore.save_replay(recorder.record)
		ReplayStore.write_stats(recorder.record, db.root_dir)
		hud.end_summary = recorder.record.summary()
		if _local_series() and not MatchSeries.current.is_over():
			MatchSeries.current.record(state.winner)
	elif (net_role == "" or (net_role == "host" and _replay == null)) and recorder.record.frame_count() != _saved_frames:
		# The host keeps its online match too (online playtest 2026-11-07: a match the host left was
		# gone): Online › CONTINUE THE MATCH opens the table again and the others join back.
		_saved_frames = recorder.record.frame_count()
		if net_role == "host":
			ReplayStore.save_current_online(recorder.record)
		else:
			ReplayStore.save_current(recorder.record)


## The connection above the other player's name: the link's own round trip, nothing extra is sent.
func _update_ping() -> void:
	var ms: int = -1
	var other: int = 1
	if net_role == "host":
		other = 1 - net_host.host_slot
		var s: Dictionary = net_host.seat(other)
		if not s.is_empty() and not JsonUtil.as_bool(s.get("bot", false)) and JsonUtil.as_bool(s.get("connected", false)):
			ms = net_host.link.rtt_ms(JsonUtil.as_int(s.get("peer", -1)))
	elif net_client != null and net_client.slot >= 0:
		other = 1 - net_client.slot
		ms = net_client.link.rtt_ms(1)
	hud.set_ping(ms if not state.is_over() else -1, other == 1)


## The deciding moment before the end screen (Marko 2026-11-08: "I did not know why I won"): the
## table stays END_HOLD_TIME, the camera on where it was decided (the last hero down, the stage
## that made three), a band says what happened and who won; a click or Enter skips it.
func _end_moment() -> void:
	if hud.end_hold or _replay != null:
		return
	hud.end_hold = true
	var at: Vector3 = Vector3.ZERO
	var found: bool = false
	var e: Dictionary = {}
	# Only what ended the match: the KO that left a side without heroes, the claim that made the
	# stages. A match won on energy, drawn or given up has no such place (it used to send the
	# camera to the last KO or claim of the whole match, turns old and maybe the other side's).
	var decided: String = {"ko": "ko", "stages": "stage_claimed"}.get(state.result, "")
	for i: int in range(state.log.size() - 1, -1, -1):
		if decided.is_empty():
			break
		if str(state.log[i].get("type", "")) == decided:
			e = state.log[i]
			break
	if str(e.get("type", "")) == "ko":
		var h: HeroState = state.hero(str(e.get("hero", "")))
		if h != null and _bodies.has(h.id):
			at = _bodies[h.id].global_position
			found = true
	elif str(e.get("type", "")) == "stage_claimed":
		var st: StageState = state.stage(str(e.get("stage", "")))
		if st != null and st.placed:
			at = arena.hex_center(st.center)
			found = true
	# The battle camera is already on the fight it ended in: it stays (Marko 2026-11-11: the screen
	# jolted there and back before the band).
	if found and not hud.battle_cam:
		cam.focus(at, 12.0)
	var words: PackedStringArray = _end_words()
	# After the bands of what decided it (Marko 2026-11-09: "PLAYER 1 WINS" came before STAGE
	# CLAIMED): this runs before the table is redrawn, their bands are made then.
	_end_pause = -1.0
	_end_band.call_deferred(words[0], words[1])


## The band of the end: who won, and why.
func _end_words() -> PackedStringArray:
	var title: String = "DRAW" if state.winner < 0 else ("%s WINS" % hud.player_name(state.winner).to_upper())
	var why: String = {"ko": "EVERY HERO OF THE OTHER SIDE IS DOWN", "stages": "THREE STAGES CLAIMED", "stages_energy": "MORE ENERGY IN THE STAGES",
		"surrender": "SURRENDER", "points": "FIRST TO %d POINTS" % state.settings.points_to_win}.get(state.result, "")
	return PackedStringArray([title, why])


## The band of the end, once the table is drawn; with Evil Bochet once his claws have taken the last hero
## down (Marko 2026-11-11: Y2, the hole first, then the band).
func _end_band(title: String, why: String) -> void:
	if _bochet != null and (not _ko_due.is_empty() or _bochet.ko_busy()):
		while is_inside_tree() and is_instance_valid(_bochet) and (not _ko_due.is_empty() or _bochet.ko_busy()):
			await get_tree().process_frame
		if not is_inside_tree():
			return
		await get_tree().create_timer(0.2).timeout
		if not is_inside_tree():
			return
	hud.banner(title, Palette.GOLD if state.winner >= 0 else Palette.SURFACE_2, "", why, MatchHud.END_HOLD_TIME, "")
	get_tree().create_timer(0.1).timeout.connect(func() -> void: _end_hold_watch())


## The end screen comes when the band is gone (held its time, or skipped).
func _end_hold_watch() -> void:
	if not is_inside_tree() or not hud.end_hold:
		return
	if hud.is_announcing():
		_end_pause = -1.0
		get_tree().create_timer(0.1).timeout.connect(func() -> void: _end_hold_watch())
		return
	# The bands are gone: the table stays a moment longer (a click or Enter ends it).
	if _end_pause < 0.0:
		_end_pause = MatchHud.END_PAUSE_TIME * GameSettings.anim_scale()
		hud.end_skip = false
		if _bochet != null:
			# R4 (Marko 2026-11-11): the camera back on the whole table, Evil Bochet leaves, and the end
			# screen comes while his hands are still on their way down.
			hud.battle_cam = false
			cam.reset_view()
			hud.refresh()
			# The countdown below runs in tenths that come late; the end screen comes on its own timer.
			_end_pause = INF
			get_tree().create_timer(END_LEAVE_AFTER).timeout.connect(func() -> void:
				if _bochet != null and state.is_over():
					_bochet.leave())
			get_tree().create_timer(END_LEAVE_AFTER + END_LEAVE_SCREEN).timeout.connect(func() -> void:
				hud.end_skip = true
				_end_hold_watch())
	_end_pause -= 0.1
	if _end_pause > 0.0 and not hud.end_skip:
		get_tree().create_timer(0.1).timeout.connect(func() -> void: _end_hold_watch())
		return
	_end_pause = -1.0
	hud.end_hold = false
	hud.refresh()


## Puts every node where the state says and redraws the HUD.
func _sync() -> void:
	_update_presence()
	_find_stage_moves()
	world.terrain = engine.terrain(state)
	_sync_glass()
	arena.set_terrain(_shown_terrain())
	world.zippers = engine.zipper_links(state)
	_refresh_terrain_fx()
	_clear_ghosts()
	_mark_undone()
	world.blocked.clear()
	for w: WallState in state.walls:
		for a: Vector2i in w.hexes:
			world.blocked[a] = true
	_sync_companions()
	_sync_extra()
	_note_spends()
	_note_meals()
	_find_walks()
	if _assist_figs != null:
		_assist_figs.sync(state, _quiet or not _assist_figs_seen)
		_assist_figs_seen = true
	for h: HeroState in state.heroes:
		_sync_hero(h)
		# A hero that ignores terrain (its card says so): the sim rolls its ball as on plain ground.
		if _bodies.has(h.id):
			_bodies[h.id].ignores_terrain = engine.ignores_terrain(state, h)
			_bodies[h.id].pace = engine.pace(state, h)
			_bodies[h.id].sway = engine.sways(state, h)
			# A ball that passes through balls and walls when it is thrown this turn.
			_bodies[h.id].ghost = engine.ghost_roll(state, h)
			if _views.has(h.id):
				_views[h.id].set_ghost(_bodies[h.id].ghost and not h.is_ko() and not h.is_hidden())
	_note_walls()
	_rebuild_tokens()
	_dq3.map = arena.map
	_dq3.sync(state, engine, _quiet)
	_dq4.map = arena.map
	_dq4.sync(state, engine, _hidden_seen(), tuning.hex_size, _quiet)
	while not _stage_move_due.is_empty():
		var flight: Dictionary = _stage_move_due.pop_front()
		_fly_stage(flight)
	_draw_move_pick()
	if _stage_locks != null:
		_stage_locks.sync(state, not _quiet and _stage_locks_seen)
		_stage_locks_seen = true
	# The bands first: they say which battle the table still shows (MatchHud.shown_battle).
	hud.scan_log()
	# Not "": an empty highlight must still clear the last one (the setup zones stayed lit).
	_range_key = "-"
	_draw_marks()
	_update_battle_cam()
	_refresh_target_fx()
	hud.rolling = _runner.is_running() or _launching
	hud.setup_pick = _setup_item()
	if state.is_over():
		_refresh_series()
	hud.refresh()
	if _mine_cam and hud.mine_core.is_empty():
		_follow_mine_core()
	if _replay != null or net_role == "client":
		# Watching, or a guest: nothing moves by itself; balls follow what the host sends.
		hud.rolling = net_role == "client" and (state.awaiting_roll or not state.pending_knockbacks.is_empty())
		hud.refresh()
		for b: BallBody in _bodies.values():
			b.freeze = true
		for b: BallBody in _comp_bodies.values():
			b.freeze = true
		return
	if state.awaiting_roll and not _runner.is_running() and not _launching and _walking.is_empty():
		_launch_roll()
	elif not state.pending_knockbacks.is_empty() and not _runner.is_running() and not _launching and _walking.is_empty():
		if _spend_wait > 0.0:
			_launching = true
			hud.rolling = true
			var wait: float = _spend_wait
			_spend_wait = 0.0
			get_tree().create_timer(wait).timeout.connect(func() -> void:
				_launching = false
				_launch_knockbacks())
			return
		_launch_knockbacks()


func _sync_hero(h: HeroState) -> void:
	var b: BallBody = _bodies[h.id]
	var v: BallView = _views[h.id]
	var first: bool = not _hp.has(h.id)
	var was: int = _hp.get(h.id, h.hp)
	_hp[h.id] = h.hp
	# The standee follows the top evolution, back to the hero's own when it goes (playtest
	# 2026-10-30); an evolution without a sprite keeps the hero's.
	# The ball weighs what its hero weighs now: an evolution may name another weight (GDD 5), so the ball and the
	# figure on it grow or shrink with it, and its mass and reach follow.
	# A hero that grows knocks its neighbours back first (RulesEngine._push_out_of): the ball is seen growing at
	# once, but its body only takes the size when those knockbacks are over, so it does not shove them itself.
	var weight: int = engine.weight(h)
	if b.wt != weight and (weight < b.wt or state.pending_knockbacks.is_empty()):
		b.set_wt(weight)
	var size: float = tuning.radius(weight)
	if not is_equal_approx(JsonUtil.as_float(v.get_meta("size", v.radius)), size):
		v.set_meta("size", size)
		if first or _quiet:
			v.set_radius(size)
		else:
			var grow: Tween = v.create_tween()
			# A giant ball grows when the core is in it.
			grow.tween_interval(maxf(JsonUtil.as_float(_growing.get(h.id, 0.0)), 0.001))
			grow.tween_method(v.set_radius, v.radius, size, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_growing.erase(h.id)
	var top: CardDef = engine.stat_card(h)
	var figure: Texture2D = db.sprite_of(top.id) if top != null else null
	v.set_figure(figure if figure != null else db.sprite_of(h.card_id))
	var animate: bool = not first and not _quiet
	# A temporary evolution shows as one more level while it lasts.
	v.set_evolved((h.evolutions.size() + (0 if h.temp_evo.is_empty() else 1)) if not h.is_ko() else 0, animate)
	if h.is_ko():
		if not _ko_shown.has(h.id):
			_ko_shown[h.id] = true
			# Knocked out by its ring-out as it went over the edge: Evil Bochet catches it and keeps it.
			if _bochet != null and animate and arena.area_at(b.global_position) == BallWorld.Area.VOID:
				_bochet.taken_off(h.id, b.global_position, state, was)
			b.set_in_play(false)
			world.bodies.erase(b)
			if _bochet != null and _bochet.keep(h.id):
				# In Evil Bochet's hand: he takes it into the dark, no shattering (Bochet.kept hides it).
				if animate:
					hud.ko_wait(h.id)
				else:
					b.visible = false
			elif _bochet != null and animate and _bochet.can_take(h.id):
				# On the table: his claws take it down a hole (KO4), no shattering (Bochet.kept hides it),
				# once the bands of the moment have passed (the KO announcement starts it: _start_ko_holes).
				if h.hp < was:
					v.hit(was - h.hp)
				_ko_due[h.id] = true
				hud.ko_wait(h.id)
				cam.shake()
			elif animate:
				if h.hp < was:
					v.hit(was - h.hp)
				v.ko()
				cam.shake()
				v.ko_finished.connect(func() -> void: b.visible = not _ko_shown.has(h.id), CONNECT_ONE_SHOT)
			else:
				b.visible = false
		return
	# Hidden in a companion (GDD 10, 2026-11-21): off the table, its picture above the token. It hops in, and out
	# again when it is activated (or the companion is gone).
	if h.is_hidden():
		var comp: CompanionState = state.shelter_of(h.id)
		var at: Vector2i = comp.hex if comp != null else h.hex
		var going_in: bool = not _hidden.has(h.id)
		_hidden[h.id] = at
		if going_in:
			b.set_in_play(false)
			world.bodies.erase(b)
			if animate and b.visible:
				_hop(h.id, arena.hex_center(at), true)
				return
		if not _hopping.has(h.id):
			b.visible = false
			b.place(arena.hex_center(at))
			b.freeze = true
		return
	if _hidden.has(h.id):
		var from: Vector3 = arena.hex_center(_hidden[h.id])
		_hidden.erase(h.id)
		b.set_in_play(true)
		world.bodies.append(b)
		var out_to: Vector3 = arena.hex_center(h.hex) if h.is_on_map() else _strip_spot(h)
		v.close_now()
		b.place(out_to)
		v.settle()
		b.visible = true
		if animate and h.is_on_map():
			_hop(h.id, from, false)
	var back_from_ko: bool = _ko_shown.has(h.id)
	if back_from_ko:
		# Back from a KO: a replay stepped back over it, or a card brought the hero back (REVIVE).
		_ko_shown.erase(h.id)
		b.visible = true
		b.set_in_play(true)
		world.bodies.append(b)
		v.revive()
	var target: Vector3 = arena.hex_center(h.hex) if h.is_on_map() else _strip_spot(h)
	var here := Vector3(b.global_position.x, 0, b.global_position.z)
	# A ball waddling its walk (W6) gets there by itself.
	if here.distance_to(target) > 0.05 and not _walking.has(h.id) and not _carried.has(h.id):
		if animate and _leap_due.has(h.id) and h.is_on_map():
			var jump: Array = _leap_due[h.id]
			_leap_due.erase(h.id)
			var l_from: Vector2i = jump[0]
			_leap(h, l_from)
		elif animate and _walk_due.has(h.id) and h.is_on_map():
			var walk: Array = _walk_due[h.id]
			_walk_due.erase(h.id)
			var w_from: Vector2i = walk[0]
			var w_to: Vector2i = walk[1]
			_waddle(h, w_from, w_to)
		elif not _quiet and h.is_on_map() and arena.area_at(b.global_position) == BallWorld.Area.MAP:
			_slide(b, target, v)
		else:
			var lay: Vector3 = b.global_position
			v.close_now()
			b.place(target)
			v.settle()
			# Its ring-out: Evil Bochet catches it where it went over the edge, or picks it up where it
			# stopped in a start zone; the ball itself is on its spot already.
			if _bochet != null and animate and not h.is_on_map() and not back_from_ko:
				_bochet.taken_off(h.id, lay, state, was)
			_place_view(h.id)
	var held: bool = _bochet != null and _bochet.holds(h.id)
	if animate and h.hp < was and not held:
		# (A ball in Evil Bochet's hand he squeezes instead, with the number: Bochet._hold_wait.)
		v.hit(was - h.hp)
		_hit_stop()
	elif animate and h.hp > was and _meal_fx.feeds(h.id):
		# Its meat says so once it is eaten.
		_meal_fx.healed[h.id] = h.hp - was
	elif animate and h.hp > was:
		v.float_text("+%d" % (h.hp - was), Palette.HEAL)
	if _sliding.has(h.id):
		return
	var open: bool = _shows_figure(h)
	# An open hero barely moves when bumped (BallBody.planted, playtest 2026-10-30).
	b.planted = open and _stands(h)
	v.set_jewel(DQ4Fx.shut_away(h))
	if open and not v.is_open() and v.state != BallView.State.OPENING:
		v.open()
	elif not open and v.is_open():
		v.close()
	# A closed ball at rest stands upright, button to the camera (GDD 5).
	if not open and v.state == BallView.State.CLOSED and b.motion == BallBody.Motion.RESTING:
		v.settle()


## A ball opens into its figure when it stands on a stage or is in a battle (GDD 5); else it
## stays a ball.
func _shows_figure(h: HeroState) -> bool:
	# In its jewel, so one sees who is shut away; its ball is no heavier for that (_stands).
	return _stands(h) or DQ4Fx.shut_away(h)


## Whether it stands as a figure because of where it is: such a ball is planted.
func _stands(h: HeroState) -> bool:
	if not h.is_on_map():
		return false
	# It stands up to eat (MealFx).
	if _meal_fx.feeds(h.id):
		return true
	# Locked in a tied battle: it is in a fight, so it stands as a figure (Marko 2026-10-26).
	if h.tie_turns > 0:
		return true
	for st: StageState in state.stages:
		if st.placed and st.covers(h.hex):
			return true
	if state.phase == GameState.PHASE_BATTLE:
		for b: Dictionary in state.battles:
			if JsonUtil.as_strings(b.get("heroes", [])).has(h.id):
				return true
	# The battle the match ended in stays on the table while the end is told (MatchHud.shown_battle).
	if state.is_over() and hud.shown_battle_ids().has(h.id):
		return true
	return false


## Knockback and other rule moves: the ball hops over to its new hex in an arc (higher and
## longer the farther it goes) and squashes on landing.
func _slide(b: BallBody, target: Vector3, v: BallView) -> void:
	b.freeze = true
	# An open ball (a figure on a stage) closes first, so the figure does not tumble off its
	# centre, and opens again on landing if it should.
	_sliding[b.ball_id] = true
	var wait: float = 0.0
	if v != null and (v.is_open() or v.state == BallView.State.OPENING):
		v.close(true)
		wait = BallView.CLOSE_TIME_FAST
	# Knocked away by a hero that is still in the air.
	wait = maxf(wait, _leap_hold)
	var from: Vector3 = b.global_position
	var to := Vector3(target.x, from.y, target.z)
	var dist: float = Vector2(to.x - from.x, to.z - from.z).length()
	var steps: float = dist / maxf(tuning.hex_size * 1.7, 0.01)
	# Slow enough to follow what a battle did (it used to be over in a blink).
	var height: float = clampf(0.45 + 0.3 * steps, 0.45, 1.8)
	var time: float = clampf(0.45 + 0.12 * steps, 0.45, 1.0) * GameSettings.anim_scale()
	var t: Tween = create_tween()
	if wait > 0.0:
		t.tween_interval(wait)
	t.tween_method(func(k: float) -> void:
		var p: Vector3 = from.lerp(to, k)
		p.y += sin(k * PI) * height
		if v != null:
			v.roll(p - b.global_position)
		b.global_position = p, 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		b.place(target)
		if v != null:
			v.land()
			v.settle()
		_sliding.erase(b.ball_id)
		var h: HeroState = state.hero(b.ball_id) if state != null else null
		if v != null and h != null and _shows_figure(h) and not v.is_open():
			v.open())


# --- companions (GDD 10, Marko 2026-11-21) ---------------------------------------------------------------------

## The tokens follow the state: a new one pops up on its hex, a moved one (End phase, by itself) glides over, one
## whose Assist left sinks away; the picture of the hero inside and the gold ring when one may hide in it.
func _sync_companions() -> void:
	var live: Dictionary[String, bool] = {}
	for c: CompanionState in state.companions:
		live[c.id] = true
		if _comp_gone.has(c.id) and _comp_cards.get(c.id, "") == c.card_id:
			continue
		if _comp_bodies.has(c.id) and _comp_cards.get(c.id, "") != c.card_id:
			_drop_companion(c.id)
		var at: Vector3 = arena.hex_center(c.hex)
		var b: BallBody = _comp_bodies.get(c.id, null)
		if b == null:
			b = _make_companion(c)
			b.place(at)
			if not _quiet:
				var tok: CompanionToken = _comp_tokens[c.id]
				tok.scale = Vector3.ONE * 0.05
				tok.create_tween().tween_property(tok, "scale", Vector3.ONE, 0.35 * GameSettings.anim_scale()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif not _runner.is_running() and not _launching and b.motion != BallBody.Motion.MOVING and not _carried_comps.has(c.id) \
				and Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length() > 0.05:
			if _quiet:
				b.place(at)
			else:
				_glide(b, at)
		var inside: HeroState = state.hero(c.inside)
		_comp_tokens[c.id].set_inside(db.thumb(inside.card_id) if inside != null else null, c.inside)
		_comp_tokens[c.id].set_ring(not _hide_ability(c).is_empty())
	for id: String in _comp_bodies.keys():
		if not live.has(id):
			_drop_companion(id)


## The extra ball comes when the state has one and goes when it is spent.
func _sync_extra() -> void:
	var id: String = str(state.extra_ball.get("id", ""))
	if _extra != null and (id.is_empty() or _extra.ball_id != id):
		_drop_extra()
	var h: HeroState = state.hero(str(state.extra_ball.get("hero", "")))
	if id.is_empty() or _extra != null or h == null or not _bodies.has(h.id):
		return
	var under: BallBody = _bodies[h.id]
	var b := BallBody.new()
	b.puppet = _replay != null or net_role == "client"
	b.name = id.replace(":", "_")
	b.setup(id, JsonUtil.as_int(state.extra_ball.get("wt", 1), 1), world)
	var v := BallView.new()
	var card: CardDef = engine.catalog.get_card(str(state.extra_ball.get("card", "")))
	var color: String = card.color if card != null else ""
	v.configure(Palette.hero(color), Palette.DEFAULT_ACCENT, Palette.team(state.team_of(h.owner)), null, null, color)
	v.set_radius(b.radius())
	b.add_child(v)
	_balls.add_child(b)
	b.place(under.global_position)
	b.freeze = true
	# It starts where the hero lies: the two never touch.
	b.add_collision_exception_with(under)
	b.moved.connect(func(d: Vector3) -> void: v.roll(d))
	b.motion_started.connect(func(_ball: BallBody, thrown: bool) -> void:
		if thrown:
			Sound.play(get_tree(), "launch"))
	b.bumped.connect(func(_ball: BallBody, wall: bool, strength: float) -> void:
		Sound.play(get_tree(), "bump_wall" if wall else "bump_ball", strength))
	b.went_out.connect(func(_ball: BallBody, _reason: String) -> void:
		Sound.play(get_tree(), "ring_out"))
	v.settle()
	_extra = b
	_extra_view = v
	var top: float = under.radius() + b.radius() + 0.05
	v.position.y = top
	if not _quiet:
		v.position.y = top + 3.0
		var t: Tween = v.create_tween()
		t.tween_property(v, "position:y", top, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## It rolls: down from the hero's ball onto the felt.
func _lower_extra() -> void:
	if _extra_view != null:
		_extra_view.create_tween().tween_property(_extra_view, "position:y", 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## It has stopped, or went over the edge: it is gone from the game.
func _drop_extra() -> void:
	var b: BallBody = _extra
	_extra = null
	_extra_view = null
	_net_to.erase(b.ball_id)
	_runner.unwatch(b)
	b.set_in_play(false)
	b.puppet = true
	if _quiet:
		b.queue_free()
		return
	var t: Tween = b.create_tween()
	t.tween_interval(0.25)
	t.tween_property(b, "scale", Vector3.ONE * 0.01, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(b.queue_free)


## Any ball of the table by its id: a hero's, a companion's or the extra one.
func _any_ball(id: String) -> BallBody:
	if _bodies.has(id):
		return _bodies[id]
	if _extra != null and _extra.ball_id == id:
		return _extra
	return _comp_bodies.get(id)


func _make_companion(c: CompanionState) -> BallBody:
	var b := BallBody.new()
	b.puppet = _replay != null or net_role == "client"
	b.name = c.id.replace(":", "_")
	b.setup(c.id, 1, world)
	var tok := CompanionToken.new()
	tok.build(db.art_of(c.card_id), JsonUtil.as_dict(db.art_crops.get(c.card_id, {})), Palette.team(state.team_of(c.owner)), b.radius(), db.model_of(c.card_id))
	tok.position.y = -b.radius()
	b.add_child(tok)
	_balls.add_child(b)
	var id: String = c.id
	b.bumped.connect(func(_ball: BallBody, wall: bool, strength: float) -> void:
		Sound.play(get_tree(), "bump_wall" if wall else "bump_ball", strength))
	b.went_out.connect(func(_ball: BallBody, _reason: String) -> void:
		Sound.play(get_tree(), "ring_out")
		_companion_off(id))
	_comp_bodies[c.id] = b
	_comp_tokens[c.id] = tok
	_comp_cards[c.id] = c.card_id
	world.bodies.append(b)
	_runner.watch(b)
	return b


## A token went over the edge during a roll: Evil Bochet's hand takes it to his mouth (Marko 2026-11-21), or it
## drops into the dark. The rules take it off with its Assist when the roll is over.
func _companion_off(id: String) -> void:
	var b: BallBody = _comp_bodies.get(id, null)
	var tok: CompanionToken = _comp_tokens.get(id, null)
	if b == null or tok == null or _comp_gone.has(id):
		return
	_comp_gone[id] = true
	# The token is Evil Bochet's now (or falling): the table no longer draws or asks it.
	_comp_tokens.erase(id)
	tok.set_ring(false)
	tok.set_inside(null, "")
	if _bochet != null:
		_bochet.eat(tok)
	else:
		var g: Transform3D = tok.global_transform
		b.remove_child(tok)
		_tokens.get_parent().add_child(tok)
		tok.global_transform = g
		var t: Tween = tok.create_tween()
		t.tween_property(tok, "position:y", tok.position.y - 6.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(tok.queue_free)
	b.visible = false


## The companion is gone from the state: its Assist left (it sinks into the table) or it fell (already taken).
## A token still on a start strip, pushed there, is taken by Evil Bochet like one off the edge.
func _drop_companion(id: String) -> void:
	var b: BallBody = _comp_bodies.get(id, null)
	var tok: CompanionToken = _comp_tokens.get(id, null)
	if b != null and tok != null and not _comp_gone.has(id) and not _quiet and arena.area_at(b.global_position) != BallWorld.Area.MAP:
		_companion_off(id)
		tok = null
	_comp_bodies.erase(id)
	_comp_tokens.erase(id)
	_comp_cards.erase(id)
	_comp_gone.erase(id)
	if b == null:
		return
	world.bodies.erase(b)
	_runner.unwatch(b)
	if tok != null and is_instance_valid(tok) and tok.get_parent() == b and not _quiet:
		var g: Transform3D = tok.global_transform
		b.remove_child(tok)
		_tokens.get_parent().add_child(tok)
		tok.global_transform = g
		var t: Tween = tok.create_tween()
		t.tween_property(tok, "scale", Vector3(1.0, 0.05, 1.0), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(tok, "position:y", tok.position.y - 0.1, 0.3)
		t.tween_callback(tok.queue_free)
	b.queue_free()


## The token walks by itself (End phase): a flat glide over the table, no hop.
func _glide(b: BallBody, target: Vector3) -> void:
	b.freeze = true
	var from: Vector3 = b.global_position
	var to := Vector3(target.x, from.y, target.z)
	var time: float = clampf(0.35 + 0.18 * from.distance_to(to) / maxf(tuning.hex_size * 1.7, 0.01), 0.35, 0.9) * GameSettings.anim_scale()
	var t: Tween = create_tween()
	t.tween_property(b, "global_position", to, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		if is_instance_valid(b):
			b.place(target))


## A hero's picture hops into the token on `at` (`into`), or out of it onto the ball's own spot.
func _hop(id: String, at: Vector3, into: bool) -> void:
	var b: BallBody = _bodies[id]
	var v: BallView = _views[id]
	_hopping[id] = true
	var rest := Vector3(0, arena.height_at(b.global_position), 0)
	var off: Vector3 = at - b.global_position
	off.y = rest.y
	var time: float = 0.45 * GameSettings.anim_scale()
	if v.is_open():
		v.close_now()
	var start: Vector3 = rest if into else off
	var end: Vector3 = off if into else rest
	v.position = start
	v.scale = Vector3.ONE if into else Vector3.ONE * 0.25
	var t: Tween = create_tween()
	t.tween_method(func(k: float) -> void:
		var p: Vector3 = start.lerp(end, k)
		p.y += sin(k * PI) * 0.9
		v.position = p, 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(v, "scale", Vector3.ONE * 0.25 if into else Vector3.ONE, time)
	t.tween_callback(func() -> void:
		_hopping.erase(id)
		v.scale = Vector3.ONE
		if into:
			b.visible = false
			var h: HeroState = state.hero(id) if state != null else null
			if h != null and h.is_hidden():
				var spot: Vector2i = _hidden[id] if _hidden.has(id) else h.hex
				b.place(arena.hex_center(spot))
				b.freeze = true
		else:
			v.land()
			v.settle())


## A player at this screen who picked a hero hidden in a companion in the Start phase, with more than one hex to come
## out on: {slot, hero, exits}, else {}.
func _exit_choice() -> Dictionary:
	if state == null or state.phase != GameState.PHASE_START or _replay != null:
		return {}
	for slot: int in hud.local_slots:
		if bots.has(slot) or state.active.has(slot):
			continue
		var h: HeroState = state.hero(str(hud.picks.get(slot, "")))
		if h == null or not h.is_hidden():
			hud.pick_exits.erase(slot)
			continue
		var exits: Array[Vector2i] = engine.shelter_exits(state, h)
		if exits.size() > 1:
			return {"slot": slot, "hero": h.id, "exits": exits}
	return {}


## Knight Armor (pick W1): a player at this screen (not a bot) who still aims and may walk instead:
## {"slot", "hero", "options"}, or {}. A pick no longer on offer is dropped.
func _walk_choice() -> Dictionary:
	if state == null or state.phase != GameState.PHASE_ROLL or state.awaiting_roll or _replay != null \
			or _runner.is_running() or _launching:
		return {}
	for slot: int in hud.local_slots:
		if bots.has(slot) or not engine.must_aim(state, slot):
			continue
		var opts: Array[Vector2i] = engine.walk_options(state, slot)
		# A card that leaps instead was picked: its hexes.
		if hud.pick_leaps.has(slot):
			opts.clear()
			for o: Dictionary in engine.leap_options(state, slot):
				if o["card"] == hud.pick_leaps[slot]:
					for a: Variant in JsonUtil.as_array(o["hexes"]):
						opts.append(JsonUtil.as_hex(a))
		if opts.is_empty():
			continue
		if hud.pick_walks.has(slot) and not opts.has(hud.pick_walks[slot]):
			hud.pick_walks.erase(slot)
		return {"slot": slot, "hero": state.active_hero(slot).id, "options": opts}
	return {}


## The walk picked and not confirmed (pick W1): gold prints stepping onto the hex and a dashed ring round it, seen
## only on this screen.
func _draw_walk_pick() -> void:
	for c: Node in _walk_pick.get_children():
		c.queue_free()
	var wk: Dictionary = _walk_choice()
	if wk.is_empty():
		hud.pick_walks.clear()
		hud.pick_leaps.clear()
		return
	var slot: int = wk["slot"]
	if not hud.pick_walks.has(slot):
		return
	var h: HeroState = state.hero(str(wk["hero"]))
	var to: Vector2i = hud.pick_walks[slot]
	_walk_pick.add_child(_walk_prints(arena.hex_center(h.hex), arena.hex_center(to), true))


## Boot prints on the felt from a to b, in the walking side's gold. With `goal` only the last pair, stepping onto
## b, and a dashed ring round it (the pick); else a line of prints the whole way (a walk made).
func _walk_prints(a: Vector3, b: Vector3, goal: bool) -> MeshInstance3D:
	var hs: float = tuning.hex_size
	var lo := Vector2(minf(a.x, b.x) - hs, minf(a.z, b.z) - hs)
	var hi := Vector2(maxf(a.x, b.x) + hs, maxf(a.z, b.z) + hs)
	var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
	var side := Vector2(-dir.y, dir.x)
	var ang: float = rad_to_deg(atan2(dir.y, dir.x)) + 90.0
	var body: String = ""
	var steps: int = 2 if goal else 4
	for i: int in steps:
		var f: float = 1.0 if goal else (float(i) + 0.5) / float(steps)
		var c := Vector2(lerpf(a.x, b.x, f), lerpf(a.z, b.z, f)) + side * (0.22 if i % 2 == 0 else -0.22) * hs
		if goal and i == 1:
			c += dir * 0.3 * hs
		body += '<g transform="translate(%.3f %.3f) rotate(%.1f)"><ellipse cx="0" cy="-0.1" rx="0.13" ry="0.2" fill="#ffd36a"/><ellipse cx="0" cy="0.22" rx="0.1" ry="0.1" fill="#ffd36a"/></g>' % [c.x, c.y, ang]
	if goal:
		body += '<circle cx="%.3f" cy="%.3f" r="%.3f" fill="none" stroke="#ffd36a" stroke-width="0.09" stroke-dasharray="0.28 0.18"/>' % [b.x, b.z, hs * 0.72]
	return JO1Looks.ground(body, lo, hi, 0.06)


## The walks this state has made that the table has not shown (events `walked`, this turn): each is waddled
## (W6) when its hero's ball is synced. A load, a replay jump or a quiet redraw only marks them shown.
func _find_walks() -> void:
	if _walk_marks_turn != state.turn:
		for c: Node in _walk_marks.get_children():
			c.queue_free()
		_walk_marks_turn = state.turn
	if state.phase != GameState.PHASE_ROLL or not hud.pick_walks.is_empty() and _walk_choice().is_empty():
		hud.pick_walks.clear()
	_draw_walk_pick()
	for i: int in range(state.log.size() - 1, maxi(-1, state.log.size() - 40), -1):
		var e: Dictionary = state.log[i]
		if JsonUtil.as_int(e.get("turn", -1), -1) != state.turn:
			break
		var leapt: bool = str(e.get("type", "")) == "leapt"
		if str(e.get("type", "")) != "walked" and not leapt:
			continue
		var key: String = "%d|%s|%d" % [state.turn, str(e.get("hero", "")), i]
		if _walks_shown.has(key):
			continue
		_walks_shown[key] = true
		if _quiet:
			continue
		if leapt:
			_leap_due[str(e.get("hero", ""))] = [JsonUtil.as_hex(e.get("from", null)), JsonUtil.as_hex(e.get("to", null))]
			_leap_hold = LEAP_TIME
			continue
		_walk_due[str(e.get("hero", ""))] = [JsonUtil.as_hex(e.get("from", null)), JsonUtil.as_hex(e.get("to", null))]


## W6: the closed ball waddles hex by hex along the line from `from` to `to`, tipping to one side and then the other
## with a low step, prints behind it; at the end a tag says the walk ("KNIGHT ARMOR · WALKED 3"). The throws wait
## until it stands.
func _waddle(h: HeroState, from: Vector2i, to: Vector2i) -> void:
	var b: BallBody = _bodies[h.id]
	var v: BallView = _views.get(h.id)
	var id: String = h.id
	_walking[id] = true
	_sliding[id] = true
	b.freeze = true
	if v != null and (v.is_open() or v.state == BallView.State.OPENING):
		v.close(true)
		await get_tree().create_timer(BallView.CLOSE_TIME_FAST).timeout
	var path: Array[Vector2i] = _hex_line(from, to)
	var y: float = b.global_position.y
	var q0: Quaternion = v.quaternion if v != null else Quaternion.IDENTITY
	var step_time: float = 0.36 * GameSettings.anim_scale()
	for k: int in range(1, path.size()):
		if not is_instance_valid(b):
			return
		var start: Vector3 = b.global_position
		var goal: Vector3 = arena.hex_center(path[k])
		goal.y = y
		var fwd: Vector3 = (goal - start).normalized()
		var side: float = 1.0 if k % 2 == 1 else -1.0
		var tw: Tween = create_tween()
		tw.tween_method(func(t: float) -> void:
			var p: Vector3 = start.lerp(goal, t)
			p.y += sin(t * PI) * 0.22
			if v != null and fwd.length() > 0.01:
				v.quaternion = Quaternion(fwd, side * 0.32 * sin(t * PI)) * q0
			b.global_position = p, 0.0, 1.0, step_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
		if v != null:
			v.quaternion = q0
		_walk_marks.add_child(_walk_prints(arena.hex_center(path[k - 1]), arena.hex_center(path[k]), false))
		await get_tree().create_timer(0.06).timeout
	if not is_instance_valid(b):
		return
	b.place(arena.hex_center(to))
	if v != null:
		v.land()
		v.settle()
	_sliding.erase(id)
	_walking.erase(id)
	var tag: Node3D = JO1Looks.tag("%s  ·  WALKED %d" % [_walk_card_name(h).to_upper(), Hex.distance(from, to)], Palette.GOLD, Color.BLACK, 0.4)
	tag.position = arena.hex_center(to) + Vector3(0, 2.2, 0)
	tag.scale = Vector3.ONE * 0.01
	_walk_marks.add_child(tag)
	var tt: Tween = tag.create_tween()
	tt.tween_property(tag, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tt.tween_interval(2.2)
	tt.tween_property(tag, "scale", Vector3.ONE * 0.01, 0.2)
	tt.tween_callback(tag.queue_free)
	var hs: HeroState = state.hero(id) if state != null else null
	if v != null and hs != null and _shows_figure(hs) and not v.is_open():
		v.open()
	# The last walk done: the throws go (they waited, see _sync).
	_after_walks()


## The last walk or leap is done: the throws go, or the balls it knocked away.
func _after_walks() -> void:
	if state == null or not _walking.is_empty() or _replay != null or net_role == "client" or _runner.is_running() or _launching:
		return
	if state.awaiting_roll:
		_launch_roll()
	elif not state.pending_knockbacks.is_empty():
		_launch_knockbacks()


## A leap in place of the throw: the ball crouches, shoots up out of sight over its shadow and slams down on its new
## hex; the heroes beside it fly only then (_leap_hold).
func _leap(h: HeroState, from: Vector2i) -> void:
	var b: BallBody = _bodies[h.id]
	var v: BallView = _views[h.id]
	var id: String = h.id
	_walking[id] = true
	_sliding[id] = true
	b.freeze = true
	if v.is_open() or v.state == BallView.State.OPENING:
		v.close(true)
	var start: Vector3 = b.global_position
	var goal: Vector3 = arena.hex_center(h.hex)
	goal.y = start.y
	var far: int = Hex.distance(from, h.hex)
	var shade := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = b.radius()
	disc.bottom_radius = b.radius()
	disc.height = 0.01
	shade.mesh = disc
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.albedo_color = Color(0, 0, 0, 0.45)
	shade.material_override = dark
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.position = Vector3(goal.x, 0.07, goal.z)
	shade.scale = Vector3.ONE * 0.05
	_walk_marks.add_child(shade)
	var t: Tween = create_tween()
	t.tween_property(v, "scale", Vector3(1.2, 0.72, 1.2), LEAP_TIME * 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(v, "scale", Vector3(0.88, 1.2, 0.88), LEAP_TIME * 0.06)
	t.parallel().tween_property(shade, "scale", Vector3.ONE, LEAP_TIME * 0.76)
	t.parallel().tween_method(func(k: float) -> void:
		var p: Vector3 = start.lerp(goal, smoothstep(0.0, 1.0, k))
		# Fast up, a breath at the top, faster down.
		p.y = start.y + LEAP_HIGH * (1.0 - pow(absf(2.0 * k - 1.0), 2.4))
		b.global_position = p, 0.0, 1.0, LEAP_TIME * 0.76)
	await t.finished
	if not is_instance_valid(b) or not is_instance_valid(v):
		return
	shade.queue_free()
	v.scale = Vector3.ONE
	b.place(arena.hex_center(h.hex))
	v.struck_by(v)
	v.settle()
	cam.shake(0.3, 0.3)
	_slam_ring(arena.hex_center(h.hex), b.radius())
	_sliding.erase(id)
	_walking.erase(id)
	var tag: Node3D = JO1Looks.tag("LEAPT %d" % far, Palette.GOLD, Color.BLACK, 0.4)
	tag.position = arena.hex_center(h.hex) + Vector3(0, 2.2, 0)
	_walk_marks.add_child(tag)
	var gone: Tween = tag.create_tween()
	gone.tween_interval(1.8)
	gone.tween_property(tag, "scale", Vector3.ONE * 0.01, 0.2)
	gone.tween_callback(tag.queue_free)
	if _shows_figure(h) and not v.is_open():
		v.open()
	_after_walks()


## The ring a slam sends over the table.
func _slam_ring(at: Vector3, r: float) -> void:
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.86
	tor.outer_radius = 1.0
	ring.mesh = tor
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.93, 0.78, 0.9)
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = at + Vector3(0, 0.1, 0)
	ring.scale = Vector3(r, 0.3, r)
	add_child(ring)
	var wide: float = r + tuning.hex_size * 2.2
	var t: Tween = ring.create_tween().set_parallel()
	t.tween_property(ring, "scale", Vector3(wide, 0.3, wide), 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(m, "albedo_color:a", 0.0, 0.38)
	t.chain().tween_callback(ring.queue_free)


## The hexes on the straight line from a to b, both ends included.
func _hex_line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var n: int = Hex.distance(a, b)
	var out: Array[Vector2i] = [a]
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		# A hair off the middle, so a line along a hex edge does not flip between its two sides.
		out.append(Hex.cube_round(lerpf(float(a.x) + 1e-6, float(b.x) + 1e-6, t), lerpf(float(a.y) + 2e-6, float(b.y) + 2e-6, t)))
	return out


## The card that lets this hero walk (the first in play with a WALK it reaches), for the tag; "WALK" without one.
func _walk_card_name(h: HeroState) -> String:
	for src: Dictionary in engine.fx.sources(state):
		var card: CardDef = src["card"]
		for e: FxEffect in card.effects_when("ROLL"):
			if e.has_verb("WALK") and (src["hero"] == h or src["hero"] == null):
				return card.name
	return "Walk"


# --- A stage that is moved (Key of Vearn, picks P2 + A1, Marko 2026-12-11) -----------------------------------

## The terrain the arena draws: the rules' own, less that of a stage in the air (it comes down with the stage), and the
## glass as it shows (a ball has broken it already, or it breaks with its announcement).
func _shown_terrain() -> TerrainMap:
	if _flying_stages.is_empty() and _glass_waits.is_empty() and _glass_struck.is_empty():
		return world.terrain
	var shown: TerrainMap = engine.terrain(state)
	for id: String in _glass_waits:
		shown.set_patch(state.stage(id).center, Terrain.Type.MIRROR, state.map())
	for id: String in _glass_struck:
		shown.set_patch(state.stage(id).center, Terrain.Type.NONE, state.map())
	for id: String in _flying_stages:
		var st: StageState = state.stage(id)
		if st != null:
			shown.set_patch(st.center, Terrain.Type.NONE, state.map())
	return shown


## The hex a card asks a player at this screen for now, else {}.
func _hex_choice() -> Dictionary:
	if state == null:
		return {}
	var d: Dictionary = _local_decision()
	return d if str(d.get("type", "")) == FxRuntime.DECISION_CHOOSE and ["hex", "hexes"].has(str(d.get("kind", ""))) else {}


## The walls being laid (hud.laid): the flames they will be, seen only on this screen until CONFIRM.
func _draw_laid() -> void:
	for c: Node in _laid_walls.get_children():
		c.queue_free()
	for i: int in hud.laid.size():
		var f: Node3D = DQ3Looks.flame(tuning.hex_size, DQ3Looks.FLAME_TALL, i)
		f.position = arena.hex_center(hud.laid[i])
		_laid_walls.add_child(f)


## The new middle of a stage a player at this screen picks now (a hex choice that names its stage), else {}.
func _move_choice() -> Dictionary:
	if state == null:
		return {}
	var d: Dictionary = _local_decision()
	if str(d.get("type", "")) != FxRuntime.DECISION_CHOOSE or str(d.get("kind", "")) != "hex" or not d.has("stage"):
		return {}
	return d


## P2: with the mouse on a hex the stage may go to, what would happen, seen only by the player who picks: the stage's
## picture faint where it would lie, a dashed line from middle to middle, a dashed ring where each hero on it would
## stand, the wall hexes it would break in red, and white arrows for what it would shove: the hero a rider lands on
## to where it goes, a core away from the stage (where it lands is drawn by lot, so it is not shown).
func _draw_move_pick() -> void:
	var d: Dictionary = _move_choice()
	var options: Array[Vector2i] = []
	for o: Variant in JsonUtil.as_array(d.get("options", [])):
		options.append(JsonUtil.as_hex(o))
	var on: bool = not d.is_empty() and options.has(_move_hover)
	var key: String = "%s|%s|%d" % [str(d.get("stage", "")), _move_hover, state.log.size()] if on else ""
	if key == _move_pick_key:
		return
	_move_pick_key = key
	for c: Node in _move_pick.get_children():
		c.queue_free()
	if not on:
		return
	var st: StageState = state.stage(str(d["stage"]))
	if st == null:
		return
	var to: Vector2i = _move_hover
	var delta: Vector2i = to - st.center
	var hs: float = tuning.hex_size
	var ghost: MeshInstance3D = _stage_art(st) as MeshInstance3D
	if ghost != null:
		var mat: StandardMaterial3D = ghost.material_override as StandardMaterial3D
		mat.albedo_color.a = 0.38
		var shift: Vector3 = arena.hex_center(to) - arena.hex_center(st.center)
		ghost.position = Vector3(shift.x, 0.03, shift.z)
		_move_pick.add_child(ghost)
	# What the rules would do, tried on a copy (the cores' landing hexes are left out: drawn by lot).
	var after: GameState = GameState.from_dict(state.to_dict())
	if not engine.apply(after, Move.make(Move.CHOOSE, JsonUtil.as_int(d.get("player", 0)), {"value": Hex.to_json(to)})).is_empty():
		after = null
	var a: Vector2 = arena.map.to_world(st.center)
	var b: Vector2 = arena.map.to_world(to)
	var lo: Vector2 = a.min(b) - Vector2(hs, hs) * 5.0
	var hi: Vector2 = a.max(b) + Vector2(hs, hs) * 5.0
	var body: String = '<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#ffd36a" stroke-width="0.1" stroke-dasharray="0.3 0.2" stroke-linecap="round"/>' % [a.x, a.y, b.x, b.y]
	body += _svg_arrow_head(a, b - (b - a).normalized() * hs * 0.4, "#ffd36a", 0.35, 0.22)
	for h: HeroState in state.heroes_on_stage(st):
		var land: Vector2 = arena.map.to_world(h.hex + delta)
		body += '<circle cx="%.3f" cy="%.3f" r="%.3f" fill="none" stroke="#ffd36a" stroke-width="0.08" stroke-dasharray="0.24 0.16"/>' % [land.x, land.y, hs * 0.72]
	var lands_on: Array[Vector2i] = Hex.spiral(to, 1)
	for h: HeroState in state.heroes_on_stage(st):
		for cell: Vector2i in state.footprint(h):
			if not lands_on.has(cell + delta):
				lands_on.append(cell + delta)
	for w: WallState in state.walls:
		for cell: Vector2i in w.hexes:
			if lands_on.has(cell):
				body += '<polygon points="%s" fill="#e0483e" fill-opacity=".35" stroke="#ff6a5a" stroke-width="0.08"/>' % JO1Looks._pts(JO1Looks.hex_corners(arena.map.to_world(cell), hs, 0.9))
	if after != null:
		for h: HeroState in state.heroes:
			var then: HeroState = after.hero(h.id)
			if h.is_on_map() and not st.covers(h.hex) and then != null and then.hex != h.hex:
				body += _svg_shove(arena.map.to_world(h.hex), arena.map.to_world(then.hex), hs)
	for c: CoreState in state.cores:
		if c.place == CoreState.ON_FIELD and Hex.distance(c.hex, to) <= 1:
			var from: Vector2 = arena.map.to_world(c.hex)
			var away: Vector2 = (from - b).normalized() if from.distance_to(b) > 0.01 else Vector2.UP
			body += _svg_shove(from, from + away * hs * 2.6, hs)
	_move_pick.add_child(JO1Looks.ground(body, lo, hi, 0.07))


func _svg_arrow_head(from: Vector2, tip: Vector2, col: String, length: float, half: float) -> String:
	var dir: Vector2 = (tip - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var p1: Vector2 = tip - dir * length + side * half
	var p2: Vector2 = tip - dir * length - side * half
	return '<polygon points="%.3f,%.3f %.3f,%.3f %.3f,%.3f" fill="%s"/>' % [tip.x, tip.y, p1.x, p1.y, p2.x, p2.y, col]


## A white dashed arrow from `from` towards `to`, stopping short of it.
func _svg_shove(from: Vector2, to: Vector2, hs: float) -> String:
	var tip: Vector2 = to - (to - from).normalized() * hs * 0.5
	return '<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" stroke="#ffffff" stroke-width="0.07" stroke-dasharray="0.18 0.14"/>' % [from.x, from.y, tip.x, tip.y] \
		+ _svg_arrow_head(from, tip, "#ffffff", 0.25, 0.16)


## The stage moves the state made since the table last looked (events `stage_moved`, this turn), with what each one
## carried, pushed, broke and shoved off: each flies (A1) once the tokens are rebuilt. A load, a replay jump or a quiet
## redraw only marks them shown.
func _find_stage_moves() -> void:
	for i: int in range(maxi(0, state.log.size() - 80), state.log.size()):
		var e: Dictionary = state.log[i]
		if str(e.get("type", "")) != "stage_moved" or JsonUtil.as_int(e.get("turn", -1), -1) != state.turn:
			continue
		var key: String = "%d|%s|%d" % [state.turn, str(e.get("stage", "")), i]
		if _stage_moves_shown.has(key):
			continue
		_stage_moves_shown[key] = true
		if _quiet or state.stage(str(e.get("stage", ""))) == null:
			continue
		var riders: PackedStringArray = PackedStringArray()
		var pushed: PackedStringArray = PackedStringArray()
		var broken: Array[Vector2i] = []
		for j: int in range(i + 1, state.log.size()):
			var f: Dictionary = state.log[j]
			var t: String = str(f.get("type", ""))
			if t == "stage_moved":
				break
			if t == "moved" and str(f.get("by", "")) == "stage":
				riders.append(str(f.get("hero", "")))
			elif t == "moved" and str(f.get("by", "")) == "stage_push":
				pushed.append(str(f.get("hero", "")))
			elif t == "wall_broken" and str(f.get("by", "")) == "stage":
				for cell: Variant in JsonUtil.as_array(f.get("hexes", [])):
					broken.append(JsonUtil.as_hex(cell))
			elif t == "core_moved" and str(f.get("why", "")) == "stage" and f.has("from"):
				_held_cores[str(f.get("core", ""))] = JsonUtil.as_hex(f.get("from", null))
			elif t == "companion_moved" and str(f.get("why", "")) == "stage" and _comp_bodies.has(str(f.get("id", ""))):
				# On the stage before it moved: it rides; else the stage landed on it.
				var was: Vector2i = JsonUtil.as_hex(f.get("from", null))
				_carried_comps[str(f.get("id", ""))] = Hex.distance(was, JsonUtil.as_hex(e.get("from", null))) <= 1
		for id: String in riders + pushed:
			if _bodies.has(id):
				_carried[id] = true
		_flying_stages[str(e.get("stage", ""))] = true
		_stage_move_due.append({"stage": str(e.get("stage", "")), "from": JsonUtil.as_hex(e.get("from", null)),
			"to": JsonUtil.as_hex(e.get("to", null)), "card": str(e.get("card", "")), "riders": riders, "pushed": pushed,
			"walls": broken})


## A1: the balls on the stage close, the stage lifts with them, glides to its new place and drops with a little bounce
## (the padlock's drop, pick L2). As it lands the walls under it sink into the felt, the cores under it hop off to
## where the rules put them, the hero it lands on hops aside, and a ring of dust runs out; then a tag says the card.
func _fly_stage(m: Dictionary) -> void:
	var st: StageState = state.stage(str(m["stage"]))
	var from_hex: Vector2i = m["from"]
	var to_hex: Vector2i = m["to"]
	var from_w: Vector3 = arena.hex_center(from_hex)
	var to_w: Vector3 = arena.hex_center(to_hex)
	var delta := Vector3(to_w.x - from_w.x, 0, to_w.z - from_w.z)
	var sc: float = GameSettings.anim_scale()
	var root := Node3D.new()
	root.name = "StageFlight"
	add_child(root)
	var pivot := Node3D.new()
	pivot.position = -delta
	root.add_child(pivot)
	var art: Node3D = _stage_art(st) if st != null else null
	if art != null:
		pivot.add_child(art)
	var flag: StageFlag = _flags.get(str(m["stage"]))
	if flag != null and is_instance_valid(flag):
		flag.reparent(pivot)
	# The wall hexes it breaks stand until it lands on them.
	var ruins: Array[Node3D] = []
	for cell: Vector2i in m["walls"]:
		var prism: MeshInstance3D = _hex_prism(tuning.hex_size * 0.92, 1.2, Color("5a5049"), Color("6d625a"))
		prism.position = arena.hex_center(cell) + Vector3(0, 0.6, 0)
		root.add_child(prism)
		ruins.append(prism)
	# The hero it lands on stands still until it is landed on (the riders coming down would shove it first).
	for id: String in m["pushed"]:
		var pb: BallBody = _bodies.get(id)
		if pb != null:
			pb.freeze = true
	var riders: PackedStringArray = m["riders"]
	var starts: Dictionary[String, Vector3] = {}
	# Companions that ride it go up and over with it.
	var comp_starts: Dictionary[String, Vector3] = {}
	for cid: String in _carried_comps:
		var cb: BallBody = _comp_bodies.get(cid)
		if cb != null:
			cb.freeze = true
			if _carried_comps[cid]:
				comp_starts[cid] = cb.global_position
	for id: String in riders:
		var b: BallBody = _bodies.get(id)
		if b == null:
			continue
		b.freeze = true
		_sliding[id] = true
		starts[id] = b.global_position
		var v: BallView = _views.get(id)
		if v != null and (v.is_open() or v.state == BallView.State.OPENING):
			v.close(true)
	await get_tree().create_timer(BallView.CLOSE_TIME_FAST).timeout
	var lift: float = 0.8
	var carry := func(off: Vector3) -> void:
		pivot.position = -delta + off
		for id: String in starts:
			var cb: BallBody = _bodies.get(id)
			if cb != null and is_instance_valid(cb):
				cb.global_position = starts[id] + off
		for cid: String in comp_starts:
			var kb: BallBody = _comp_bodies.get(cid)
			if kb != null and is_instance_valid(kb):
				kb.global_position = comp_starts[cid] + off
	var t: Tween = root.create_tween()
	t.tween_method(func(k: float) -> void: carry.call(Vector3(0, k * lift, 0)), 0.0, 1.0, 0.35 * sc).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_method(func(k: float) -> void: carry.call(delta * k + Vector3(0, lift, 0)), 0.0, 1.0, 0.9 * sc).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(func(k: float) -> void: carry.call(delta + Vector3(0, lift * (1.0 - k), 0)), 0.0, 1.0, 0.22 * sc).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	if not is_instance_valid(root):
		return
	_stage_lands(m, to_w, ruins)
	var t2: Tween = root.create_tween()
	t2.tween_method(func(k: float) -> void: carry.call(delta + Vector3(0, sin(k * PI) * 0.18, 0)), 0.0, 1.0, 0.28 * sc).set_trans(Tween.TRANS_SINE)
	await t2.finished
	if not is_instance_valid(root):
		return
	for id: String in starts:
		var h: HeroState = state.hero(id)
		var b: BallBody = _bodies.get(id)
		if h == null or b == null or not is_instance_valid(b):
			continue
		b.place(arena.hex_center(h.hex))
		_sliding.erase(id)
		_carried.erase(id)
		var v: BallView = _views.get(id)
		if v != null:
			v.land()
			if _shows_figure(h) and not v.is_open():
				v.open()
	var name_of: CardDef = engine.catalog.get_card(str(m["card"])) if engine.catalog.has(str(m["card"])) else null
	var tag: Node3D = JO1Looks.tag("%s  ·  STAGE MOVED" % (name_of.name.to_upper() if name_of != null else "STAGE"), Palette.GOLD, Color.BLACK, 0.4)
	tag.position = to_w + Vector3(0, 2.2, 0)
	tag.scale = Vector3.ONE * 0.01
	add_child(tag)
	var tt: Tween = tag.create_tween()
	tt.tween_property(tag, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tt.tween_interval(2.2)
	tt.tween_property(tag, "scale", Vector3.ONE * 0.01, 0.2)
	tt.tween_callback(tag.queue_free)
	# Down: the table takes the stage back from its flight (picture, terrain, edge, flag) where the rules put it.
	_flying_stages.erase(str(m["stage"]))
	if flag != null and is_instance_valid(flag):
		flag.reparent(_flag_root)
	for id: String in m["pushed"]:
		_carried.erase(id)
	for cid: String in comp_starts:
		var c: CompanionState = state.companion(cid)
		var kb: BallBody = _comp_bodies.get(cid)
		if c != null and kb != null and is_instance_valid(kb):
			kb.place(arena.hex_center(c.hex))
		_carried_comps.erase(cid)
	root.queue_free()
	_sync()


## The landing of a stage in flight: the walls under it sink, the cores under it hop to their new hexes, the hero it
## lands on hops aside, and a ring of dust runs out from it.
func _stage_lands(m: Dictionary, to_w: Vector3, ruins: Array[Node3D]) -> void:
	for prism: Node3D in ruins:
		var tw: Tween = prism.create_tween().set_parallel(true)
		tw.tween_property(prism, "position:y", -0.7, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(prism, "scale", Vector3(1.15, 0.2, 1.15), 0.35)
	for id: String in _held_cores.keys():
		var c: CoreState = state.core(id)
		var tok: Node3D = _core_tokens.get(id)
		var was: Vector2i = _held_cores[id]
		_held_cores.erase(id)
		if c == null or tok == null or not is_instance_valid(tok):
			continue
		var f: Vector3 = arena.hex_center(was) + Vector3(0, 0.06, 0)
		var goal: Vector3 = arena.hex_center(c.hex) + Vector3(0, 0.06, 0)
		tok.create_tween().tween_method(func(k: float) -> void:
			tok.position = f.lerp(goal, k) + Vector3(0, sin(k * PI) * 1.1, 0)
			tok.rotation.x = k * TAU, 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# A companion it lands on glides aside.
	for cid: String in _carried_comps.keys():
		if _carried_comps[cid]:
			continue
		_carried_comps.erase(cid)
		var c: CompanionState = state.companion(cid)
		var kb: BallBody = _comp_bodies.get(cid)
		if c != null and kb != null:
			_glide(kb, arena.hex_center(c.hex))
	for id: String in m["pushed"]:
		var h: HeroState = state.hero(id)
		var b: BallBody = _bodies.get(id)
		_carried.erase(id)
		var pv: BallView = _views.get(id)
		if h != null and b != null and h.is_on_map():
			_slide(b, arena.hex_center(h.hex), pv)
	var c2 := Vector2(to_w.x, to_w.z)
	var hs: float = tuning.hex_size
	var holder := Node3D.new()
	holder.position = Vector3(c2.x, 0, c2.y)
	add_child(holder)
	var ring: MeshInstance3D = JO1Looks.ground('<circle cx="%.3f" cy="%.3f" r="%.3f" fill="none" stroke="#e8dcc4" stroke-width="0.25" stroke-opacity=".8"/>' % [c2.x, c2.y, hs * 2.4],
		c2 - Vector2(hs, hs) * 3.0, c2 + Vector2(hs, hs) * 3.0, 0.05)
	add_child(ring)
	ring.reparent(holder)
	holder.scale = Vector3.ONE * 0.75
	var tr: Tween = holder.create_tween().set_parallel(true)
	tr.tween_property(holder, "scale", Vector3.ONE * 1.35, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tr.tween_property(ring, "transparency", 1.0, 0.5)
	tr.chain().tween_callback(holder.queue_free)


## The HIDE ability of this companion that a player at this screen (not a bot) may use now, or {}.
func _hide_ability(c: CompanionState) -> Dictionary:
	if _replay != null or not hud.local_slots.has(c.owner) or bots.has(c.owner) or state.is_over():
		return {}
	for a: Dictionary in engine.fx.usable_abilities(state, c.owner):
		var e: FxEffect = a["effect"]
		if str(a["card"]) == c.card_id and e.has_verb("HIDE"):
			return a
	return {}


## A click on a companion with its gold ring: a hero hides inside (with two near, the panels ask which).
func _hide_by_click(id: String) -> bool:
	var c: CompanionState = state.companion(id)
	if c == null:
		return false
	var a: Dictionary = _hide_ability(c)
	if a.is_empty():
		return false
	_apply(Move.make(Move.USE_ABILITY, c.owner, {"hero": a["hero"], "card": a["card"], "index": a["index"]}))
	return true


## The companion whose token is under the mouse, or "".
func _companion_under_mouse() -> String:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var from: Vector3 = cam.camera.project_ray_origin(mouse)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.camera.project_ray_normal(mouse) * 500.0, BallBody.LAYER_BALLS)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	var obj: Object = hit.get("collider")
	if obj is BallBody and _comp_bodies.has((obj as BallBody).ball_id):
		return (obj as BallBody).ball_id
	return ""


## The hero whose picture over a companion is under the mouse, or "".
func _hidden_icon_under_mouse() -> String:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	for id: String in _comp_tokens:
		var tok: CompanionToken = _comp_tokens[id]
		if not tok.shows_icon() or not tok.is_inside_tree() or cam.camera.is_position_behind(tok.icon_position()):
			continue
		var at: Vector2 = cam.camera.unproject_position(tok.icon_position())
		var edge: Vector2 = cam.camera.unproject_position(tok.icon_position() + cam.camera.global_transform.basis.x * tok.radius * 0.78)
		if mouse.distance_to(at) <= maxf(at.distance_to(edge), 14.0):
			return str(tok.get_meta("inside", ""))
	return ""


## A ball's picture rides over hills on its ball (the physics stays flat; see ArenaWorld.push_at), or is
## where Evil Bochet holds it (caught off the table, or on its way back to its spot).
func _place_view(id: String) -> void:
	var v: BallView = _views[id]
	if _hopping.has(id):
		return
	if _bochet != null and _bochet.holds(id):
		v.global_position = _bochet.held_at(id)
		v.visible = _bochet.held_shown(id)
		return
	v.position = Vector3(0, arena.height_at(_bodies[id].global_position), 0)
	v.visible = true


## Hit-stop: the world freezes for a blink when damage lands (Settings → Effects).
func _hit_stop() -> void:
	if not GameSettings.effect("hit_stop") or _runner.is_running():
		return
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.09, true, false, true).timeout
	Engine.time_scale = 1.0


## Slow motion while the first ball of a roll goes over the edge.
func _slow_mo() -> void:
	# With Bochet holding the table there is none: his hands take the ball (Marko 2026-11-11).
	if _slowed or not GameSettings.effect("slow_mo") or _bochet != null:
		return
	_slowed = true
	Engine.time_scale = 0.3
	await get_tree().create_timer(0.75, true, false, true).timeout
	Engine.time_scale = 1.0


# --- kick (GDD 10, JO1, 2026-11-30) ----------------------------------------------------------

## The roll has started: a local player whose ball may be kicked is told how.
func _say_kick() -> void:
	for slot: int in hud.local_slots:
		if engine.can_kick(state, state.active_hero(slot)):
			hud.toast("HOLD THE MOUSE BUTTON TO KICK", Palette.GOLD, 2.0)
			return


## Screenshot helpers (2026-11-30): a kick. `demo_kick_setup` throws player 1's first hero up the table with a
## kick allowed; `demo_kick_hold` (after a short --wait) holds the ball, turned 25 degrees to its right;
## `demo_kick_go` lets it go and `demo_kick_report` prints what the roll's result says.
func demo_kick_setup() -> void:
	_demo = true
	var mine: HeroState = state.heroes_of(0)[0]
	for h: HeroState in state.heroes:
		h.zone = HeroState.ZONE_STRIP
	mine.zone = HeroState.ZONE_MAP
	mine.hex = Hex.offset_to_axial(11, 17)
	state.pending.clear()
	state.pending_knockbacks.clear()
	state.battles.clear()
	state.turn = maxi(state.turn, 3)
	state.phase = GameState.PHASE_ROLL
	state.active = {0: mine.id}
	state.choices = {0: true}
	state.aims = {}
	state.awaiting_roll = false
	state.rolled = false
	state.pending_rolls = PackedStringArray()
	hud.local_slots = PackedInt32Array([0])
	engine.allow_kick(state, mine)
	_sync()
	cam.pitch = deg_to_rad(48.0)
	cam.focus(arena.hex_center(Hex.offset_to_axial(11, 12)), 20.0)
	_apply(Move.make(Move.AIM, 0, {"dir": [0.0, -1.0], "power": 0.75}))


## Screenshot helpers (2026-12-02) for the Assists on the table (AssistFigures): `demo_assists` puts the match in
## its second turn with two Assists in play on each side, the way a loaded match has them (no show);
## `demo_assist_play` plays a third for player 1 (Evil Bochet sets it down), `demo_assist_fire` has player 1's first
## one fire for the activated hero, `demo_assist_gone` sends that one to the graveyard (Bochet crushes it) and
## `demo_assist_knock` rolls player 1's hero through its own first figure into the start zone.
func demo_assists() -> void:
	_demo = true
	state.turn = maxi(state.turn, 2)
	for st: StageState in state.stages:
		st.placed = true
	state.phase = GameState.PHASE_START
	var hero: HeroState = state.heroes_of(0)[0]
	hero.zone = HeroState.ZONE_MAP
	hero.hex = Hex.offset_to_axial(7, 19)
	state.active[0] = hero.id
	state.player(0).assists = PackedStringArray(["OP1-010", "DQ1-010"])
	state.player(1).assists = PackedStringArray(["OP1-016", "DQ1-092"])
	hud.local_slots = PackedInt32Array([0])
	_quiet = true
	_sync()
	_quiet = false
	hud.refresh()


func demo_assist_play() -> void:
	state.player(0).assists.append("DQ1-091")
	state.event("assist", {"card": "DQ1-091", "player": 0})
	_sync()


func demo_assist_fire() -> void:
	var hero: HeroState = state.heroes_of(0)[0]
	state.event("triggered", {"hero": hero.id, "player": 0, "card": state.player(0).assists[0], "index": 0})
	_sync()


func demo_assist_gone() -> void:
	# EB_SLOT=1: the other side's, at the far end.
	var slot: int = 1 if OS.get_environment("EB_SLOT") == "1" else 0
	engine.discard_assist(state, slot, state.player(slot).assists[0], "sacrificed")
	_sync()


func demo_assist_knock() -> void:
	var hero: HeroState = state.heroes_of(0)[0]
	var b: BallBody = _bodies[hero.id]
	var xr: Vector2 = arena.strip_x_range(0)
	var spot: Vector3 = arena.strip_point(0, xr.x + AssistFigures.FIRST)
	b.freeze = true
	var t: Tween = create_tween()
	t.tween_property(b, "global_position", Vector3(spot.x + 0.6, b.global_position.y, spot.z + 0.2), 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Screenshot helper (2026-12-02): the arc of status icons over a hero's head, its ball open on the map, under the
## mouse (EB_STATUS_HOVER=0: not hovered, so no arc).
func demo_status_arc() -> void:
	var h: HeroState = state.heroes_of(0)[0]
	if OS.get_environment("EB_STATUS_BATTLE") == "1":
		# In a battle: the balls stand open, the figure on top.
		demo_battle()
		h = state.hero(JsonUtil.as_strings(state.battles[0].get("heroes", []))[0])
		h.statuses["infected"] = 2
		h.statuses["stun"] = 1
		h.statuses["no_roll"] = 1
		_sync()
	else:
		demo_jo1_statuses()
		h.zone = HeroState.ZONE_MAP
		h.hex = Hex.offset_to_axial(9, 15)
		_sync()
	cam.focus(arena.hex_center(h.hex), 14.0)
	if OS.get_environment("EB_STATUS_HOVER") != "0":
		_set_hover(h.id, true)


## Screenshot helper (2026-12-01): the chips under a hero's panel with five lasting effects (three and "+2").
func demo_jo1_statuses() -> void:
	_demo = true
	var h: HeroState = state.heroes_of(0)[0]
	var foe: HeroState = state.heroes_of(1)[0]
	h.statuses["infected"] = 2
	h.status_from["infected"] = 1
	h.statuses["no_roll"] = 1
	h.status_from["no_roll"] = 1
	h.statuses["no_energy"] = 1
	h.statuses["soft_body"] = 1
	state.turn_mods.append({"kind": "half_speed", "hero": h.id, "by": 1})
	h.swap_with = foe.id
	_sync()


## Screenshot helper (2026-12-01): player 1's ball stands on a Zipper and is aimed; the arrow starts at the other one.
func demo_zipper_aim() -> void:
	demo_aim_peek()
	state.aim_peek = PackedInt32Array()
	state.aims = {}
	var h: HeroState = state.active_hero(0)
	var zerr: String = engine.place_zippers(state, 0, h.id, Hex.offset_to_axial(9, 12), Hex.offset_to_axial(13, 14))
	if not zerr.is_empty():
		push_warning("demo_zipper_aim: " + zerr)
	h.hex = Hex.offset_to_axial(9, 12)
	_sync()
	var b: BallBody = _bodies[h.id]
	b.global_position = arena.hex_center(h.hex) + Vector3(0, b.global_position.y, 0)
	_sling.start(_bodies[h.id], _zipper_exit_of(_bodies[h.id]))
	_sling.power = 0.6
	_sling.dir = Vector3(0.6, 0, -0.8).normalized()
	_sling.pull = -_sling.dir * 2.0
	_sling.draw()
	set_process(false)


## Screenshot helper (2026-12-01): player 2 has aimed and player 1 sees it (CO2 Radar, pick C: the eye and the way).
func demo_aim_peek() -> void:
	_demo = true
	var mine: HeroState = state.heroes_of(0)[0]
	var theirs: HeroState = state.heroes_of(1)[0]
	for h: HeroState in state.heroes:
		h.zone = HeroState.ZONE_STRIP
	mine.zone = HeroState.ZONE_MAP
	mine.hex = Hex.offset_to_axial(9, 13)
	theirs.zone = HeroState.ZONE_MAP
	theirs.hex = Hex.offset_to_axial(13, 10)
	state.pending.clear()
	state.battles.clear()
	state.phase = GameState.PHASE_ROLL
	state.active = {0: mine.id, 1: theirs.id}
	state.choices = {0: true, 1: true}
	state.aims = {1: {"dir": [-0.8, 0.6], "power": 0.8}}
	state.awaiting_roll = false
	state.rolled = false
	state.aim_peek = PackedInt32Array([0])
	hud.local_slots = PackedInt32Array([0])
	_sync()
	cam.pitch = deg_to_rad(48.0)
	cam.focus(arena.hex_center(Hex.offset_to_axial(11, 11)), 16.0)


## Screenshot helper (2026-12-01): after demo_battle, player 1's hero won with an aimed knockback and picks which
## way the loser flies (the wheel, pick B).
func demo_kb_wheel() -> void:
	var w: HeroState = state.hero(JsonUtil.as_strings(state.battles[0].get("heroes", []))[0])
	var l: HeroState = state.hero(JsonUtil.as_strings(state.battles[0].get("heroes", []))[1])
	hud.local_slots = PackedInt32Array([0])
	engine.fx.ask_knockback_dir(state, {"player": 0, "hero": w.id}, l, 0)
	_sync()
	cam.focus(arena.hex_center(l.hex), 12.0)


func demo_kick_hold() -> void:
	var id: String = _kickable(0)
	print("demo kick: kickable '%s'" % id)
	if id.is_empty():
		return
	_begin_kick(id, true)
	_kick_deg = -25.0


func demo_kick_go() -> void:
	_end_kick()


func demo_kick_report() -> void:
	var h: HeroState = state.heroes_of(0)[0]
	var said: Array = state.log.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "kicked")
	print("demo kick: hero at %s, can still kick %s, kicked events %s, time scale %s" % [Hex.to_json(h.hex), engine.can_kick(state, h), str(said), Engine.time_scale])


## The ball of player `slot` that may be kicked now ("" none): its activated hero's, thrown in the roll that is
## flying, with the kick still unused. On the host and locally the ball has to be rolling; a guest asks the host.
func _kickable(slot: int) -> String:
	if state == null or _replay != null or _knocking or state.phase != GameState.PHASE_ROLL:
		return ""
	var h: HeroState = state.active_hero(slot)
	if h == null or not engine.can_kick(state, h) or _kicked.has(h.id) or not _bodies.has(h.id):
		return ""
	if net_role == "client":
		return h.id if hud.rolling and _net_to.has(h.id) else ""
	if not _runner.is_running() or _bodies[h.id].motion != BallBody.Motion.MOVING:
		return ""
	return h.id


## The left button went down: a local player's ball that may be kicked is held from now on.
func _try_kick_hold() -> bool:
	if not _kick_id.is_empty():
		return true
	for slot: int in hud.local_slots:
		var id: String = _kickable(slot)
		if id.is_empty():
			continue
		_begin_kick(id, false)
		if net_role == "client":
			net_client.send_kick(true)
		return true
	return false


## A guest holds or lets go of its rolling ball (the host runs the table).
func _on_net_kick(slot: int, hold: bool, deg: float) -> void:
	if hold:
		var id: String = _kickable(slot)
		if not id.is_empty() and _kick_id.is_empty():
			_begin_kick(id, true)
		return
	var h: HeroState = state.active_hero(slot)
	if h != null and _kick_remote and _kick_id == h.id:
		_kick_deg = clampf(deg, -RulesEngine.KICK_MAX_DEG, RulesEngine.KICK_MAX_DEG)
		_end_kick()


func _begin_kick(id: String, remote: bool) -> void:
	_kick_id = id
	_kick_remote = remote
	_kick_since = Time.get_ticks_msec()
	_kick_deg = 0.0
	# While the table is slow it is tinted blue, and the words say how to send the ball.
	hud.kick_tint(true)
	if not remote:
		hud.toast("KICK · LET GO TO SEND", Palette.GOLD, float(KICK_HOLD_MS) / 1000.0)
	# The table itself slows down (on the host, so every screen sees it): a guest's angle has to arrive in time.
	if net_role != "client":
		Engine.time_scale = KICK_SLOW
	if _kick_line == null:
		_kick_line = MeshInstance3D.new()
		_kick_line.mesh = ImmediateMesh.new()
		_kick_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_kick_line.material_override = mat
		add_child(_kick_line)


## Where the held ball is heading now (flat, unit), or zero when nothing says.
func _kick_heading() -> Vector3:
	if not _bodies.has(_kick_id):
		return Vector3.ZERO
	if net_role == "client":
		return _net_dir.get(_kick_id, Vector3.ZERO)
	var v: Vector3 = _bodies[_kick_id].linear_velocity
	var flat := Vector3(v.x, 0.0, v.z)
	return flat.normalized() if flat.length() > 0.01 else Vector3.ZERO


## Every frame while a ball is held: the turn follows the mouse (up to 30 degrees either way), the line shows the
## new way, and after KICK_HOLD_MS, or when the ball stops, it is let go.
func _update_kick() -> void:
	if _kick_id.is_empty():
		return
	var b: BallBody = _bodies.get(_kick_id)
	var heading: Vector3 = _kick_heading()
	var rolling: bool = b != null and (net_role == "client" or b.motion == BallBody.Motion.MOVING)
	if not rolling or Time.get_ticks_msec() - _kick_since >= KICK_HOLD_MS:
		_end_kick()
		return
	if not _kick_remote and heading != Vector3.ZERO:
		var g: Variant = _ground_under_mouse()
		if g != null:
			var at: Vector3 = g
			var want := Vector2(at.x - b.global_position.x, at.z - b.global_position.z)
			if want.length() > 0.05:
				# Positive is a turn to the ball's left, seen from above (z runs towards the camera).
				_kick_deg = clampf(-rad_to_deg(Vector2(heading.x, heading.z).angle_to(want)), -RulesEngine.KICK_MAX_DEG, RulesEngine.KICK_MAX_DEG)
	# Marko's pick A1 (2026-12-01): the ball's own ground ring is the timer, filling with gold; a gold fan shows
	# how far it may turn, a dashed line the way it goes now and a gold arrow the way it will go.
	var v: BallView = _views.get(_kick_id)
	if v != null:
		v.set_timer(float(Time.get_ticks_msec() - _kick_since) / KICK_HOLD_MS)
	var im: ImmediateMesh = _kick_line.mesh
	im.clear_surfaces()
	if heading == Vector3.ZERO:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := Vector3(b.global_position.x, 0.07, b.global_position.z)
	var reach: float = tuning.hex_spacing() * 4.0
	var steps: int = 24
	var fan := Color(Palette.GOLD, 0.18)
	for j: int in steps:
		var d0: float = lerpf(-RulesEngine.KICK_MAX_DEG, RulesEngine.KICK_MAX_DEG, float(j) / steps)
		var d1: float = lerpf(-RulesEngine.KICK_MAX_DEG, RulesEngine.KICK_MAX_DEG, float(j + 1) / steps)
		for p: Vector3 in [from, from + heading.rotated(Vector3.UP, deg_to_rad(d0)) * reach, from + heading.rotated(Vector3.UP, deg_to_rad(d1)) * reach]:
			im.surface_set_color(fan)
			im.surface_add_vertex(p)
	var rim := PackedVector3Array()
	for j: int in steps + 1:
		rim.append(from + heading.rotated(Vector3.UP, deg_to_rad(lerpf(-RulesEngine.KICK_MAX_DEG, RulesEngine.KICK_MAX_DEG, float(j) / steps))) * reach)
	var edge_col := Color(Palette.GOLD, 0.5)
	MeshKit.ribbon(im, rim, 0.05, edge_col)
	for e: float in [-RulesEngine.KICK_MAX_DEG, RulesEngine.KICK_MAX_DEG]:
		MeshKit.ribbon(im, PackedVector3Array([from, from + heading.rotated(Vector3.UP, deg_to_rad(e)) * reach]), 0.05, edge_col)
	var dash: float = 0.0
	while dash < reach:
		MeshKit.ribbon(im, PackedVector3Array([from + heading * dash, from + heading * minf(dash + 0.3, reach)]), 0.06, Color(1, 1, 1, 0.55))
		dash += 0.6
	var way: Vector3 = heading.rotated(Vector3.UP, deg_to_rad(_kick_deg))
	var tip: Vector3 = from + way * reach * 0.95
	MeshKit.ribbon(im, PackedVector3Array([from, tip - way * 0.45]), 0.16, Palette.GOLD)
	var side: Vector3 = way.cross(Vector3.UP).normalized()
	for p: Vector3 in [tip, tip - way * 0.55 + side * 0.3, tip - way * 0.55 - side * 0.3]:
		im.surface_set_color(Palette.GOLD)
		im.surface_add_vertex(p)
	im.surface_end()


## Which way a loser flies (KB_DIR, Marko's pick B, 2026-12-01): six parts in a ring round its ball, one per
## direction; the one under the mouse is gold, the usual way (away from the winner) says AUTO. A click answers.
func _update_kb_wheel() -> void:
	var id: String = hud.kb_wheel_hero if hud != null else ""
	if id.is_empty() or not _bodies.has(id):
		if _kb_wheel != null:
			_kb_wheel.visible = false
			_kb_auto.visible = false
		_kb_wheel_for = ""
		_kb_hover = -1
		return
	if _kb_wheel == null:
		_kb_wheel = MeshInstance3D.new()
		_kb_wheel.mesh = ImmediateMesh.new()
		_kb_wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = 5
		_kb_wheel.material_override = mat
		add_child(_kb_wheel)
		_kb_auto = Label3D.new()
		_kb_auto.text = "AUTO"
		_kb_auto.font = UiTheme.display_bold()
		_kb_auto.font_size = 64
		_kb_auto.outline_size = 0
		_kb_auto.modulate = Palette.FG
		_kb_auto.pixel_size = 0.0045
		_kb_auto.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_kb_auto.no_depth_test = true
		_kb_auto.render_priority = 6
		add_child(_kb_auto)
	var b: BallBody = _bodies[id]
	var centre := Vector3(b.global_position.x, 0.08, b.global_position.z)
	if _kb_wheel_for != id:
		_kb_wheel_for = id
		var loser: HeroState = state.hero(id)
		var aimer: HeroState = state.hero(hud.kb_wheel_aimer)
		_kb_usual = Hex.direction_towards(aimer.hex, loser.hex) if aimer != null and loser != null and aimer.hex != loser.hex else 0
	_kb_hover = _kb_dir_under_mouse(centre)
	_kb_wheel.visible = true
	_kb_auto.visible = true
	var im: ImmediateMesh = _kb_wheel.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in: float = KB_WHEEL_IN * tuning.hex_size
	var r_out: float = KB_WHEEL_OUT * tuning.hex_size
	for d: int in 6:
		var mid_ang: float = _kb_dir_angle(d)
		var a0: float = mid_ang - 0.45
		var a1: float = mid_ang + 0.45
		var hot: bool = d == _kb_hover
		var auto: bool = d == _kb_usual
		var fill: Color = Color(Palette.GOLD, 0.9) if hot else Color(Color("141414"), 0.6)
		var steps: int = 8
		var inner := PackedVector3Array()
		var outer := PackedVector3Array()
		for j: int in steps + 1:
			var a: float = lerpf(a0, a1, float(j) / steps)
			inner.append(centre + Vector3(cos(a), 0, sin(a)) * r_in)
			outer.append(centre + Vector3(cos(a), 0, sin(a)) * r_out)
		for j: int in steps:
			for p: Vector3 in [inner[j], outer[j], outer[j + 1], inner[j], outer[j + 1], inner[j + 1]]:
				im.surface_set_color(fill)
				im.surface_add_vertex(p)
		var edge: Color = Palette.FG if auto else Palette.GOLD
		var w: float = 0.07 if auto else 0.035
		var loop := PackedVector3Array(inner)
		for j: int in range(steps, -1, -1):
			loop.append(outer[j])
		loop.append(inner[0])
		MeshKit.ribbon(im, loop, w, edge)
		var mid: Vector3 = centre + Vector3(cos(mid_ang), 0, sin(mid_ang)) * (r_in + r_out) * 0.5
		if auto:
			_kb_auto.position = mid + Vector3(0, 0.15, 0)
			_kb_auto.modulate = Color("111111") if hot else Palette.FG
		else:
			var u := Vector3(cos(mid_ang), 0, sin(mid_ang))
			var side: Vector3 = u.cross(Vector3.UP)
			var ink: Color = Color("111111") if hot else Palette.FG
			MeshKit.ribbon(im, PackedVector3Array([mid - u * 0.17, mid + u * 0.05]), 0.06, ink)
			for p: Vector3 in [mid + u * 0.2, mid + side * 0.12, mid - side * 0.12]:
				im.surface_set_color(ink)
				im.surface_add_vertex(p)
	im.surface_end()


## The angle (on the ground, x towards z) of hex direction `d`.
func _kb_dir_angle(d: int) -> float:
	var v: Vector2 = Hex.to_world(Hex.DIRECTIONS[d], 1.0)
	return atan2(v.y, v.x)


## The direction whose part of the wheel round `centre` is under the mouse, or -1.
func _kb_dir_under_mouse(centre: Vector3) -> int:
	var g: Variant = _ground_under_mouse()
	if g == null:
		return -1
	var at: Vector3 = g
	var off := Vector2(at.x - centre.x, at.z - centre.z)
	if off.length() < KB_WHEEL_IN * tuning.hex_size * 0.8 or off.length() > KB_WHEEL_OUT * tuning.hex_size * 1.35:
		return -1
	var best: int = -1
	var gap: float = INF
	for d: int in 6:
		var diff: float = absf(angle_difference(atan2(off.y, off.x), _kb_dir_angle(d)))
		if diff < gap:
			gap = diff
			best = d
	return best


## The held ball is let go: turned by what was asked, at the speed it has. A guest sends its angle to the host.
func _end_kick() -> void:
	if _kick_id.is_empty():
		return
	var id: String = _kick_id
	_kick_id = ""
	_kicked.append(id)
	if _kick_line != null:
		(_kick_line.mesh as ImmediateMesh).clear_surfaces()
	if _views.has(id):
		_views[id].set_timer(-1.0)
	hud.kick_tint(false)
	if net_role == "client":
		net_client.send_kick(false, _kick_deg)
		return
	Engine.time_scale = 1.0
	if _bodies.has(id):
		_bodies[id].kick(_kick_deg)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## The cursor over the table (item 19, C1): the diamond while a throw is aimed, the red arrow over a
## ball, else the straw one. Over the HUD each control says its own.
func _update_cursor() -> void:
	var shape: Input.CursorShape = Input.CURSOR_ARROW
	if _sling.is_aiming():
		shape = Input.CURSOR_CROSS
	elif not _hovered.is_empty() and _replay == null:
		shape = Input.CURSOR_POINTING_HAND
	if shape != _cursor_shape:
		_cursor_shape = shape
		Input.set_default_cursor_shape(shape)


## How high the mouse carries a core over a hex it may lie on, and anywhere else.
const HELD_LOW: float = 0.45
const HELD_HIGH: float = 1.1


## The core a player has to put back goes with the mouse (Marko 2026-12-25): over a hex it may lie on it sinks and
## sits in the middle of it; where the player clicks it lies down (_rebuild_tokens).
func _update_held_core(delta: float) -> void:
	var d: Dictionary = _local_decision() if _replay == null and state != null else {}
	var id: String = str(d.get("core", "")) if str(d.get("type", "")) == RulesEngine.DECISION_RETURN_CORE else ""
	if id != _held_core_id:
		if _held_core != null:
			_held_core.queue_free()
			_held_core = null
		_held_core_id = id
	if id.is_empty() or state.core(id) == null:
		return
	var g: Variant = _ground_under_mouse()
	if g == null:
		if _held_core != null:
			_held_core.visible = false
		return
	var to: Vector3 = g
	var over: Vector2i = arena.hex_at(to)
	var fits: bool = engine.core_return_error(state, state.core(id), over).is_empty()
	to = arena.hex_center(over) + Vector3(0, HELD_LOW, 0) if fits else to + Vector3(0, HELD_HIGH, 0)
	if _held_core == null:
		_held_core = _core_token(state.core(id))
		add_child(_held_core)
		_held_core.position = to
	_held_core.visible = true
	_held_core.position = _held_core.position.lerp(to, 1.0 - exp(-delta * 22.0))


# --- Mirror stages: the glass (GDD 6, pick S1, Marko 2026-12-26) ---------------------------------------------

## A sheet of glass (GlassFloor) lies over every Mirror stage whose glass is whole, as the state has it. One that broke
## shows it with its words (MatchHud.glass_due), or has shown it already, as a ball ran into the hero on it.
func _sync_glass() -> void:
	# A glass that broke as its stage was revealed (its first hero ignores terrain) was never drawn: it lies there
	# until its words come.
	var unseen: Dictionary[String, bool] = {}
	if not _quiet:
		for i: int in range(_glass_log, state.log.size()):
			if str(state.log[i].get("type", "")) == "glass_broken" and str(state.log[i].get("why", "")) == "ignored":
				unseen[str(state.log[i].get("stage", ""))] = true
	_glass_log = state.log.size()
	for st: StageState in state.stages:
		var g: GlassFloor = _glass.get(st.id)
		if g == null and unseen.has(st.id) and st.glass_broken and not _flying_stages.has(st.id):
			g = GlassFloor.new()
			g.setup(st.center, arena.map.to_world(st.center), tuning.hex_size, _balls_in_glass)
			add_child(g)
			_glass[st.id] = g
			g.appear()
		if engine.whole_glass(st) and not _flying_stages.has(st.id):
			if _glass_struck.has(st.id) and not _quiet:
				continue
			_glass_struck.erase(st.id)
			_glass_waits.erase(st.id)
			if g != null and g.center != st.center:
				g.queue_free()
				g = null
			if g == null:
				g = GlassFloor.new()
				g.setup(st.center, arena.map.to_world(st.center), tuning.hex_size, _balls_in_glass)
				add_child(g)
				_glass[st.id] = g
				if not _quiet:
					g.appear()
			var h: HeroState = engine.glass_holder(state, st)
			if h != null:
				g.hold(arena.map.to_world(h.hex), tuning.radius(engine.weight(h)), clampi(state.team_of(h.owner), 0, 1))
				if state.turn >= st.glass_until:
					g.due(_quiet)
			var waits: int = 0
			for slot: int in st.glass_energy:
				waits += st.glass_energy[slot]
			g.energy(waits, _quiet)
			continue
		_glass_struck.erase(st.id)
		if g == null:
			_glass_waits.erase(st.id)
		elif _quiet or not st.glass_broken or _flying_stages.has(st.id):
			# A jump, a claim, a stage on its way somewhere else: it is just not there.
			g.queue_free()
			_glass.erase(st.id)
			_glass_waits.erase(st.id)
		else:
			_glass_waits[st.id] = true


## What the glass mirrors: every ball on the table, as it is drawn.
func _balls_in_glass() -> Array:
	var out: Array = []
	for id: String in _views:
		var h: HeroState = state.hero(id)
		var def: HeroDef = _hero_def(h.card_id) if h != null else null
		var card: CardDef = engine.catalog.get_card(h.card_id) if h != null else null
		out.append([_views[id], _bodies[id].radius(), def.ball_color if def != null else Palette.hero(card.color if card != null else ""),
			h != null and h.is_on_map() and _bodies[id].visible and _views[id].visible])
	return out


## The ball of `by` has just run into `hero` on its glass: it breaks now, in the middle of the roll.
func _glass_hit(hero: String, by: String) -> void:
	for st: StageState in state.stages:
		if st.glass_hero != hero or not _glass.has(st.id) or _glass_waits.has(st.id):
			continue
		_glass_struck[st.id] = true
		hud.glass_struck(st)
		_break_floor(st.id, by)


## The words for it are up (or there are none): the glass that broke in the rules breaks on the table.
func _play_glass(id: String) -> void:
	if not _glass_waits.has(id):
		return
	_glass_waits.erase(id)
	var e: Dictionary = {}
	for i: int in range(state.log.size() - 1, -1, -1):
		if ["glass_broken", "glass_gone"].has(str(state.log[i].get("type", ""))) and str(state.log[i].get("stage", "")) == id:
			e = state.log[i]
			break
	if str(e.get("type", "")) != "glass_gone":
		_break_floor(id, str(e.get("by", "")))
		return
	var st: StageState = state.stage(id)
	var g: GlassFloor = _glass[id]
	_glass.erase(id)
	arena.set_terrain(_shown_terrain())
	cam.shake(0.12, 0.15)
	Sound.play(get_tree(), "glass", 0.6)
	g.give_way(_ring_places(st, g.count))
	_glass_pours[id] = GlassFloor.POURED


func _break_floor(id: String, by: String) -> void:
	var g: GlassFloor = _glass[id]
	_glass.erase(id)
	arena.set_terrain(_shown_terrain())
	var st: StageState = state.stage(id)
	var push := Vector2.ZERO
	if _bodies.has(by) and _bodies.has(st.glass_hero):
		var to: Vector3 = _bodies[by].global_position - _bodies[st.glass_hero].global_position
		push = Vector2(to.x, to.z).normalized() * 0.4
	cam.shake(0.3, 0.25)
	Sound.play(get_tree(), "glass")
	g.shatter(push)


## The `n` places in the edge of the stage that the energy out of the glass takes: the newest of the side it is of, as
## _update_gauges draws them.
func _ring_places(st: StageState, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var h: HeroState = state.hero(st.glass_hero)
	var team: int = clampi(state.team_of(h.owner), 0, 1) if h != null else 0
	var path: PackedVector2Array = _stage_ring(st, false)
	var edges: int = path.size() / 2
	var goal: float = float(maxi(state.settings.stage_goal, 1))
	var have: int = 0
	for slot: int in st.progress:
		if clampi(state.team_of(slot), 0, 1) == team:
			have += st.progress[slot]
	for i: int in n:
		var part: float = clampf((maxi(have - n, 0) + i + 0.5) / goal, 0.0, 0.999)
		if team == 1:
			part = 0.999 - part
		var at: float = part * edges
		out.append(path[int(at) * 2].lerp(path[int(at) * 2 + 1], fposmod(at, 1.0)))
	return out


# --- tokens and marks ----------------------------------------------------------

func _rebuild_tokens() -> void:
	for c: Node in _tokens.get_children():
		c.queue_free()
	_core_tokens.clear()
	_mine_things.clear()
	_find_core_flights()
	for st: StageState in state.stages:
		# A stage in the air carries its own picture (_fly_stage).
		if st.placed and st.revealed and not _flying_stages.has(st.id):
			var art: Node3D = _stage_art(st)
			if art != null:
				_tokens.add_child(art)
	for c: CoreState in state.cores:
		if c.place != CoreState.ON_FIELD:
			continue
		var token: Node3D = _core_token(c)
		# Under a stage still in the air it lies where it was until the stage lands.
		var lies: Vector2i = _held_cores.get(c.id, c.hex)
		token.position = arena.hex_center(lies) + Vector3(0, 0.06, 0)
		_tokens.add_child(token)
		_core_tokens[c.id] = token
		if c.id == _put_down:
			_put_down = ""
			token.position.y += HELD_LOW
			token.create_tween().tween_property(token, "position:y", token.position.y - HELD_LOW, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		if state.settings.spent_cores():
			var under: Array[String] = _mines_seen(c.id)
			if _core_away.has(c.id):
				token.visible = false
			for kind: String in under:
				var thing: Node3D = CoreLooks.mine(kind)
				var drawn: String = c.id + kind
				if not _mines_drawn.has(drawn) and not _quiet and not _core_flights.has(c.id):
					thing.scale = Vector3.ONE * 0.01
					thing.create_tween().tween_property(thing, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_mines_drawn[drawn] = true
				_mine_things.append([c.id, thing])
				# Under a core on its way there is nothing to see yet; it comes back with the next redraw.
				thing.position = arena.hex_center(c.hex) + Vector3(0, 0.02, 0)
				thing.visible = not _core_flights.has(c.id)
				_tokens.add_child(thing)
				token.position.y = maxf(token.position.y, 0.06 + CoreLooks.LIFT[kind])
			_place_flying_core(c.id)
	# Zippers (Marko's pick C2, Sticky Fingers): silver teeth opened wide over a black hole, the pull in the
	# colour of the player who placed them.
	for z: Dictionary in state.zippers:
		var owner: Color = Palette.team(state.team_of(JsonUtil.as_int(z.get("player", 0))))
		for key: String in ["a", "b"]:
			var zh: Vector2i = JsonUtil.as_hex(z.get(key, null))
			_tokens.add_child(JO1Looks.zipper(arena.map.to_world(zh), tuning.hex_size, owner))
	# Virus Clouds (pick B1): poison tiles with a bright rim, spores rising, and the turns it has left.
	for cl: Dictionary in state.clouds:
		var centre: Vector2i = JsonUtil.as_hex(cl.get("hex", null))
		var cells: Array[Vector2] = []
		for cell: Vector2i in [centre] + Hex.neighbors(centre):
			if state.map().contains(cell):
				cells.append(arena.map.to_world(cell))
		if cells.is_empty():
			continue
		var left: int = maxi(1, JsonUtil.as_int(cl.get("until", state.turn)) - state.turn + 1)
		_tokens.add_child(JO1Looks.cloud(cells, tuning.hex_size, left))
	for w: WallState in state.walls:
		for a: Vector2i in w.hexes:
			# A wall is solid for the physics too: a physics knockback bounces off it and the sim
			# counts the hit (RollResult.walls_hit). A static body on the walls layer the balls see (a ghost ball does not),
			# with the drawn prism inside.
			var body := StaticBody3D.new()
			body.collision_layer = BallBody.LAYER_WALLS
			body.collision_mask = 0
			body.add_to_group("walls")
			body.set_meta("wall", w.id)
			# A wall that is soft this turn stops a ball that hits it (BallBody); it is drawn paler.
			var is_soft: bool = engine.soft_walls(state).has(a)
			body.set_meta("soft", is_soft)
			var shape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = tuning.hex_size * 0.92
			cyl.height = 1.2
			shape.shape = cyl
			body.add_child(shape)
			if (w.kind == "line" or w.kind == "ring") and not is_soft:
				# Round a stage it stays low, so the stage and who stands on it are seen (pick C).
				var fire: Node3D = DQ3Looks.flame(tuning.hex_size, DQ3Looks.FLAME_LOW if w.kind == "ring" else DQ3Looks.FLAME_TALL, w.hexes.find(a), 0.0)
				fire.position.y = -0.6
				body.add_child(fire)
				# Drawn anew while it still rises: it goes on from where it was, one hex after the other.
				var age: float = (Time.get_ticks_msec() - _wall_born.get(w.id, -100000)) * 0.001 - 0.09 * w.hexes.find(a)
				if age < WALL_RISE:
					fire.scale.y = maxf(0.02, age / WALL_RISE)
					var up: Tween = fire.create_tween()
					up.tween_interval(maxf(0.001, -age))
					up.tween_property(fire, "scale:y", 1.0, WALL_RISE - maxf(age, 0.0)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			else:
				body.add_child(_hex_prism(tuning.hex_size * 0.92, 1.2, JO1Looks.SOFT_TOP if is_soft else Color("5a5049"), JO1Looks.SOFT_SIDE if is_soft else Color("6d625a")))
			# Soft this turn (pick A): a padded pink top with a stitched seam and its words.
			if is_soft:
				body.add_child(JO1Looks.soft_pad(tuning.hex_size * 0.92, 1.2))
			body.position = arena.hex_center(a) + Vector3(0, 0.6, 0)
			_tokens.add_child(body)
	# A tied, locked pair: shackles on the ground and dimmed balls (_lock_links, _refresh_targets),
	# no words over the table (Marko 2026-11-02).
	_sync_flags()
	# A stage someone stayed on, or has energy in, says so in the HUD box and by its edge
	# (_draw_marks), not in words over the table (Marko 2026-11-02).


## The flags of the claimed stages (StageFlag; item 21, G4). They stay from one redraw to the next, so
## that they go on waving; a stage claimed in front of the viewer raises its flag.
func _sync_flags() -> void:
	if _flag_root == null:
		_flag_root = Node3D.new()
		_flag_root.name = "Flags"
		add_child(_flag_root)
	var seen: Dictionary[String, bool] = {}
	for st: StageState in state.stages:
		if not st.is_claimed() or not st.placed:
			continue
		seen[st.id] = true
		# A flag on a stage in the air flies with it (_fly_stage).
		if _flying_stages.has(st.id):
			continue
		var key: String = "%d|%s|%s" % [st.claimed_by, ",".join(st.claimed_heroes), st.center]
		var old: StageFlag = _flags.get(st.id)
		if old != null and old.key == key:
			continue
		if old != null:
			old.queue_free()
		# The logo of each different hero that took it (two of one crew fly one).
		var logos: Array[Texture2D] = []
		for hid: String in st.claimed_heroes:
			var h: HeroState = state.hero(hid)
			var logo: Texture2D = db.hero_emblem(_hero_def(h.card_id)) if h != null else null
			if logo != null and not logos.has(logo):
				logos.append(logo)
		var flag: StageFlag = StageFlag.make(Palette.team(state.team_of(st.claimed_by)), logos)
		flag.key = key
		# On the stage's back edge as this viewer sees it, the cloth to their right.
		var flipped: bool = cam.is_flipped()
		flag.position = arena.hex_center(st.center) + Vector3(0, 0, StageFlag.BACK if flipped else -StageFlag.BACK)
		flag.rotation.y = PI if flipped else 0.0
		_flag_root.add_child(flag)
		_flags[st.id] = flag
		if old == null and _flags_drawn and not _quiet:
			flag.rise()
	for id: String in _flags.keys():
		if not seen.has(id):
			_flags[id].queue_free()
			_flags.erase(id)
	_flags_drawn = true


## A revealed stage's card art laid on its hexes, faded, cut to their shape: the stage reads as
## a place on the table, not just an outline. Null without a picture.
func _stage_art(st: StageState) -> Node3D:
	var tex: Texture2D = db.large(st.card_id) if db.large(st.card_id) != null else db.thumb(st.card_id)
	if tex == null:
		return null
	var cells: Array[Vector2i] = st.footprint()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for a: Vector2i in cells:
		var c2: Vector2 = arena.map.to_world(a)
		for i: int in 6:
			var p: Vector2 = c2 + Hex.corner(i, tuning.hex_size)
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var span: Vector2 = hi - lo
	var region: Rect2 = HeroSlice.card_art_region(tex, span.x / span.y)
	var stt := SurfaceTool.new()
	stt.begin(Mesh.PRIMITIVE_TRIANGLES)
	stt.set_normal(Vector3.UP)
	for a: Vector2i in cells:
		var c2: Vector2 = arena.map.to_world(a)
		for i: int in 6:
			var p0: Vector2 = c2 + Hex.corner(i, tuning.hex_size)
			var p1: Vector2 = c2 + Hex.corner(i + 1, tuning.hex_size)
			for p: Vector2 in [c2, p1, p0]:
				stt.set_uv(region.position + region.size * ((p - lo) / span))
				# Draped over a Ramp hill, so the hill shows through the picture.
				stt.add_vertex(Vector3(p.x, arena.height_at(Vector3(p.x, 0, p.y)), p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = stt.commit()
	mi.position.y = 0.02
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(1, 1, 1, STAGE_ART_ALPHA)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	# The terrain shows on the picture (Marko 2026-10-26: it was felt, not seen): ice is pale
	# and shiny, mud dark and dull; snow, mud and wind play over it (_refresh_terrain_fx).
	var kind: Terrain.Type = world.terrain.at(st.center) if world != null and world.terrain != null else Terrain.Type.NONE
	match kind:
		Terrain.Type.ICE:
			mat.albedo_color = Color(0.82, 0.95, 1.15, STAGE_ART_ALPHA)
			mat.roughness = 0.12
			mat.metallic = 0.35
		Terrain.Type.MUD:
			mat.albedo_color = Color(0.72, 0.55, 0.38, STAGE_ART_ALPHA + 0.15)
			mat.roughness = 1.0
		Terrain.Type.FIRE:
			mat.albedo_color = Color(1.15, 0.72, 0.5, STAGE_ART_ALPHA + 0.1)
			mat.roughness = 0.9
	# A Ramp shows as contour lines and downhill arrows on the hill (Arena._add_hill_marks), no
	# label (Marko 2026-11-02).
	return mi


## Spent cores: which of them lie somewhere else than they were last drawn, and so fly or slide there.
func _find_core_flights() -> void:
	if not state.settings.spent_cores():
		_core_seen.clear()
		_core_flights.clear()
		return
	var stagger: int = 0
	for c: CoreState in state.cores:
		var was: Dictionary = _core_seen.get(c.id, {})
		var kicked: bool = _core_kicked.has(c.id) and not was.is_empty() and str(was["on"]).is_empty() and not _quiet
		_core_kicked.erase(c.id)
		if c.place == CoreState.ON_HERO:
			if kicked:
				var lay: Vector3 = was["at"]
				_kick_into(c, lay)
			_core_flights.erase(c.id)
			_core_seen[c.id] = {"on": c.holder, "at": Vector3.ZERO}
			continue
		if c.place != CoreState.ON_FIELD:
			_core_seen.erase(c.id)
			_core_flights.erase(c.id)
			continue
		var at: Vector3 = arena.hex_center(c.hex) + Vector3(0, 0.06, 0)
		_core_seen[c.id] = {"on": "", "at": at}
		var spent_in: float = _spent_in.get(c.id, 0.0)
		_spent_in.erase(c.id)
		if _quiet or _core_away.has(c.id) or (was.is_empty() and state.turn > 0):
			_core_flights.erase(c.id)
			continue
		if was.is_empty():
			# The game lays them: they drop onto the table one after another.
			_core_flights[c.id] = {"from": at + Vector3(0, 9.0, 0), "for": -0.09 * stagger, "time": 0.45, "drop": true}
			stagger += 1
			continue
		if c.id == _put_down:
			_core_flights.erase(c.id)
			continue
		var from: Vector3 = was["at"]
		var on: String = was["on"]
		if not on.is_empty():
			var h: HeroState = state.hero(on)
			if h == null or not _bodies.has(on) or arena.area_at(_bodies[on].global_position) == BallWorld.Area.VOID:
				# Its ball has left the table: the core comes down out of the air over the hex.
				from = at + Vector3(0, 9.0, 0)
			else:
				from = _bodies[on].global_position
		var far: float = Vector2(from.x - at.x, from.z - at.z).length()
		if far < 0.02 and absf(from.y - at.y) < 0.02:
			continue
		var near_by: bool = on.is_empty() and far < tuning.hex_spacing() * 1.6
		_core_flights[c.id] = {"from": from, "for": 0.0, "time": 0.22 if near_by else clampf(0.45 + far * 0.03, 0.5, 0.95),
			"drop": near_by or far < 0.02}
		if kicked:
			_core_flights[c.id].merge({"for": -LEAP_TIME, "time": KICK_TIME, "stays": true, "drop": false}, true)
		if spent_in > 0.0:
			# It went into the ball first (CoreFx.spend), and comes back out of it a moment later.
			_core_flights[c.id].merge({"for": -(spent_in + CoreFx.STAYS), "time": 0.95, "spent": true, "drop": false}, true)


## A core lying at `at` that a leap sent into the hands of the hero that holds it now: it waits for the landing, then
## flies into that hero's ball.
func _kick_into(c: CoreState, at: Vector3) -> void:
	if not _bodies.has(c.holder):
		return
	var tok: Node3D = _core_token(c)
	tok.position = at
	_walk_marks.add_child(tok)
	var to: Callable = _ball_at(c.holder)
	var t: Tween = tok.create_tween()
	t.tween_interval(LEAP_TIME)
	t.tween_method(func(k: float) -> void:
		var goal: Vector3 = to.call()
		tok.position = at.lerp(goal, k) + Vector3(0, 5.0 * k * (1.0 - k), 0)
		tok.rotation.x = TAU * k, 0.0, 1.0, KICK_TIME)
	t.tween_callback(tok.queue_free)


## Moves the token of a core that is on its way.
func _place_flying_core(id: String) -> void:
	if not _core_flights.has(id) or not _core_tokens.has(id):
		return
	var f: Dictionary = _core_flights[id]
	var c: CoreState = state.core(id)
	if c == null:
		return
	var from: Vector3 = f["from"]
	var to: Vector3 = arena.hex_center(c.hex) + Vector3(0, 0.06, 0)
	var k: float = clampf(JsonUtil.as_float(f["for"]) / JsonUtil.as_float(f["time"]), 0.0, 1.0)
	var tok: Node3D = _core_tokens[id]
	# One a hero is about to land on lies there until then.
	tok.visible = JsonUtil.as_float(f["for"]) >= 0.0 or f.has("stays")
	if JsonUtil.as_bool(f["drop"]):
		tok.position = from.lerp(to, k * k if from.y > to.y + 1.0 else smoothstep(0.0, 1.0, k))
		return
	var flat: float = 1.0 - (1.0 - k) * (1.0 - k)
	tok.position = from.lerp(to, flat) + Vector3(0, 4.0 * k * (1.0 - k) * clampf(from.distance_to(to) * 0.22, 1.2, 3.4), 0)
	tok.rotation = Vector3(0, 0, 0) if k >= 1.0 else Vector3(TAU * k, 0, 0.35 * sin(PI * k))


func _fly_cores(delta: float) -> void:
	for id: String in _core_flights.keys():
		var f: Dictionary = _core_flights[id]
		f["for"] = JsonUtil.as_float(f["for"]) + delta
		_place_flying_core(id)
		if JsonUtil.as_float(f["for"]) >= JsonUtil.as_float(f["time"]):
			_core_flights.erase(id)
			if f.has("spent") and state.core(id) != null:
				_core_fx.landed(arena.hex_center(state.core(id).hex), state.core(id).kind, _word_size())
			if not _mines_seen(id).is_empty():
				_rebuild_tokens()


## How big words over the table are for where the camera stands: 1 near a battle, more from far.
func _word_size() -> float:
	return clampf(cam.distance / 16.0, 0.9, 1.8)


## A core was spent since the last look: its card is on its way (MatchHud), and what it does shows when it is there.
func _note_spends() -> void:
	var n: int = state.log.size()
	_spent_in.clear()
	_growing.clear()
	_spend_wait = 0.0
	if _quiet or _spend_log < 0 or n < _spend_log or not state.settings.spent_cores():
		_spend_log = n
		_boomed.clear()
		_core_away.clear()
		_shows.clear()
		_mine_fx.clear()
		_arrival.clear()
		return
	var last: float = 0.0
	var last_wait: float = 0.0
	var told: Array[String] = []
	# A hero in the air (_leap): what its landing sets off waits for it.
	var landing: float = 0.0
	for i: int in range(_spend_log, n):
		var e: Dictionary = state.log[i]
		match str(e.get("type", "")):
			"core_spent":
				var id: String = str(e.get("core", ""))
				var kind: String = str(e.get("kind", ""))
				var h: HeroState = state.hero(str(e.get("hero", "")))
				if h == null or not _bodies.has(h.id):
					continue
				last = CoreHand.arrival(hud.core_in_hand(id), kind)
				# The host throws the balls for every screen: not before the core has reached the ball on the others.
				last_wait = maxf(last, CoreHand.arrival(false, kind)) if net_role == "host" else last
				_spent_in[id] = last
				_growing[h.id] = last
				_spend_busy = maxf(_spend_busy, last + CoreFx.STAYS + 0.6)
				var at: Vector3 = _bodies[h.id].global_position
				at.y = 0.0
				var slot: int = JsonUtil.as_int(e.get("player", -1), -1)
				var side: int = clampi(state.team_of(slot), 0, 1)
				_core_fx.spend(kind, at, _bodies[h.id].radius(), hud.hero_name(h).get_slice(",", 0), hud.local_slots.has(slot) or hud.local_slots.is_empty() and side == 0,
					Palette.team(side), last, _word_size(), Vector3(0, 0, -1 if cam.is_flipped() else 1))
				get_tree().create_timer(last).timeout.connect(func() -> void: cam.shake(0.25, 0.25))
			"leapt":
				landing = LEAP_TIME
			"core_kicked":
				_core_kicked[str(e.get("core", ""))] = true
			"mines_set_off":
				if landing > 0.0:
					_spend_busy = maxf(_spend_busy, landing + 0.1)
					get_tree().create_timer(landing + KICK_TIME).timeout.connect(func() -> void:
						_note_mines(e)
						_boomed.erase(str(e.get("core", ""))))
				else:
					_note_mines(e)
				told.append(str(e.get("core", "")))
			"core_scattered":
				if str(e.get("why", "")) == "gulp":
					_spit_core(str(e.get("core", "")), JsonUtil.as_hex(e.get("hex", null)), landing + KICK_TIME if landing > 0.0 else 0.0)
			"bochet_core":
				_show_arrival(str(e.get("core", "")), str(e.get("kind", "")), JsonUtil.as_hex(e.get("hex", null)))
			"bochet_core_unlocked":
				_show_unlock(e)
			"bochet_wave":
				var w: HeroState = state.hero(str(e.get("hero", "")))
				if w != null and _bodies.has(w.id):
					_spend_wait = maxf(_spend_wait, last_wait + CoreFx.WAVE_AFTER)
					var from: Vector3 = _bodies[w.id].global_position
					from.y = 0.0
					get_tree().create_timer(last_wait).timeout.connect(func() -> void:
						_core_fx.wave(from, tuning.hex_spacing() * (MatchSettings.WAVE_REACH + 0.6))
						cam.shake(0.6, 0.35))
			"bochet_hand":
				var t: HeroState = state.hero(str(e.get("target", "")))
				if t != null and _bodies.has(t.id) and t.is_on_map():
					_spend_wait = maxf(_spend_wait, last_wait + CoreFx.HAND_AFTER + Bochet.CARRY_TIME)
					_spend_busy = maxf(_spend_busy, last + CoreFx.HAND_AFTER + Bochet.CARRY_TIME + 0.2)
					_carried[t.id] = true
					_carry_by_hand(t.id, arena.hex_center(JsonUtil.as_hex(e.get("hex", null))), last + CoreFx.HAND_AFTER)
	# Told and shown: the same core may be mined again.
	for core: String in told:
		_boomed.erase(core)
		_mines_told.erase(core)
	_spend_log = n


var _wall_log: int = -1


## Walls laid since the last look (WALL_LINE). The screen that laid them has them standing already.
func _note_walls() -> void:
	var n: int = state.log.size()
	if not _quiet and _wall_log >= 0 and hud.laid.is_empty():
		for i: int in range(mini(_wall_log, n), n):
			if str(state.log[i].get("type", "")) == "wall" and state.log[i].has("hexes"):
				_wall_born[str(state.log[i].get("id", ""))] = Time.get_ticks_msec()
	_wall_log = n


## P7: the undone card's Power leaves it as sparks, goes into the hero that took it, and from over that hero its number
## goes up into the bar, which counts it only then.
func _power_flies(e: Dictionary) -> void:
	var id: String = str(e.get("hero", ""))
	var h: HeroState = state.hero(id)
	if h == null or not _bodies.has(id):
		return
	var team: int = clampi(state.team_of(h.owner), 0, 1)
	var amount: int = JsonUtil.as_int(e.get("amount", 0))
	hud.hold_power(team, amount)
	# The band of the card comes first, but the number never waits long.
	var waited: float = 0.0
	while is_inside_tree() and hud.is_announcing() and waited < 4.0:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
	await get_tree().create_timer(0.35 * GameSettings.anim_scale()).timeout
	if not is_inside_tree() or not _bodies.has(id):
		hud.hold_power(team, -amount)
		return
	var from: Vector3 = _bodies[id].global_position + Vector3(0, 2.5, 0)
	for g: Dictionary in _ghosts:
		if str(g["hero"]) == str(e.get("from", "")) and str(g["card"]) == str(e.get("card", "")) and is_instance_valid(g["node"]):
			var card: Sprite3D = g["node"]
			from = card.global_position
	_dq3.take_power(from, id, func() -> void:
		var over: Vector3 = _bodies[id].global_position + Vector3(0, 2.55, 0) if _bodies.has(id) else Vector3.ZERO
		hud.power_lands(team, amount, cam.camera.unproject_position(over)))


## Which way is down the screen along the table.
func _screen_down() -> Vector3:
	return Vector3(0, 0, -1 if cam.is_flipped() else 1)


## Follows the middle of a hero's ball, for the effects.
func _ball_at(id: String) -> Callable:
	var b: BallBody = _bodies.get(id)
	return func() -> Vector3: return Vector3(b.global_position.x, b.radius(), b.global_position.z) if is_instance_valid(b) else Vector3.ZERO


## A ball has just run into a core that it takes: the core jumps into it and the mines under it go off.
func _core_taken(core: String, ball: String, _info: Dictionary) -> void:
	var c: CoreState = state.core(core)
	var tok: Node3D = _core_tokens.get(core)
	if c != null and c.is_meal():
		_show_meal(core, ball, "")
		return
	if c == null or tok == null or not tok.visible or not CoreLooks.NAMES.has(c.kind):
		_hide_core(core)
		return
	_ran_into[core] = ball
	var mines: Array = _mines_told.get(core, [])
	_mines_told.erase(core)
	if mines.is_empty():
		mines = engine.mines_under(state, core).filter(func(m: Dictionary) -> bool: return m.has("kind"))
	if net_role == "host" and not mines.is_empty():
		net_host.send_mines(core, mines.map(func(m: Dictionary) -> Dictionary: return {"kind": m.get("kind", ""), "owner": m.get("owner", -1)}))
	var at: Vector3 = tok.position
	_hide_core(core)
	_blow(core, c.kind, at, ball, mines)


## A meal is eaten by hero `eater`, or tossed by its cook to hero `to`.
func _show_meal(core: String, eater: String, to: String) -> void:
	var tok: Node3D = _core_tokens.get(core)
	var c: CoreState = state.core(core)
	if _meals_shown.has(core) or tok == null or c == null:
		return
	_meals_shown[core] = true
	tok.visible = false
	if to.is_empty():
		_meal_fx.take(c.special, tok.position, eater)
	else:
		_meal_fx.serve(c.special, tok.position, to)


## The cook touched its meal and nobody is near enough to get it.
func _leave_meal(core: String) -> void:
	if _core_tokens.has(core) and not _meals_shown.has(core + "|left"):
		_meals_shown[core + "|left"] = true
		_meal_fx.shake(_core_tokens[core])


## Meals put down, eaten or left since the last look, except those a roll has shown as they happened. Called before the
## tokens are drawn anew: the plates still stand where they were.
func _note_meals() -> void:
	var n: int = state.log.size()
	if _quiet or _meal_log < 0 or n < _meal_log:
		_meal_log = n
		_meals_shown.clear()
		_meal_new.clear()
		_meal_fx.clear()
		return
	for i: int in range(_meal_log, n):
		var e: Dictionary = state.log[i]
		var core: String = str(e.get("core", ""))
		match str(e.get("type", "")):
			"meal_placed":
				_meal_new[core] = 0.0
			"shot":
				_rounds_fx.shoot_at(str(e.get("from", "")), str(e.get("hero", "")))
			"meal_eaten":
				if _meals_shown.has(core):
					continue
				_meals_shown[core] = true
				var at: Vector3 = _core_tokens[core].position if _core_tokens.has(core) else arena.hex_center(JsonUtil.as_hex(e.get("hex", null))) + Vector3(0, 0.06, 0)
				if JsonUtil.as_bool(e.get("served", false)):
					_meal_fx.serve(str(e.get("kind", "")), at, str(e.get("hero", "")))
				else:
					_meal_fx.take(str(e.get("kind", "")), at, str(e.get("hero", "")))
			"meal_left":
				if not _meals_shown.has(core + "|left"):
					_meals_shown[core + "|left"] = true
					_shake_later.append(core)
	_meal_log = n
	if _core_field == null:
		_meals_shown.clear()


## Plates that have to shake once the tokens are drawn (_note_meals).
var _shake_later: PackedStringArray = PackedStringArray()


## New plates grow out of the table; the ones nobody got shake.
func _show_plates(delta: float) -> void:
	for core: String in _shake_later:
		if _core_tokens.has(core):
			_meal_fx.shake(_core_tokens[core])
	_shake_later.clear()
	for core: String in _meal_new.keys():
		var k: float = minf(_meal_new[core] + delta / 0.3, 1.0)
		_meal_new[core] = k
		if _core_tokens.has(core):
			_core_tokens[core].scale = Vector3.ONE * MealLooks.SCALE * maxf(ease(k, 0.3) * (1.0 + 0.25 * sin(PI * k)), 0.01)
		if k >= 1.0:
			_meal_new.erase(core)


## Online guest: the host's table set off the mines under `core`.
func _on_net_mines(core: String, mines: Array) -> void:
	var c: CoreState = state.core(core)
	if c == null or not state.settings.spent_cores() or _boomed.has(core):
		return
	if not _ran_into.has(core):
		_mines_told[core] = mines
		return
	var at: Vector3 = _core_tokens[core].position if _core_tokens.has(core) else arena.hex_center(c.hex)
	_blow(core, c.kind, at, _ran_into[core], mines, false)


## The core at `at` goes into the ball of `hero` (`takes`), and the mines under it go off.
func _blow(core: String, kind: String, at: Vector3, hero: String, mines: Array, takes: bool = true) -> void:
	var list: Array[Dictionary] = []
	var gulp: bool = false
	for x: Variant in mines:
		var m: Dictionary = JsonUtil.as_dict(x)
		var what: String = str(m.get("kind", ""))
		if not CoreLooks.MINE_NAMES.has(what):
			continue
		gulp = gulp or what == "gulp"
		list.append({"kind": what, "owner": Palette.team(maxi(state.team_of(JsonUtil.as_int(m.get("owner", -1), -1)), 0))})
	if not gulp and takes and _bodies.has(hero):
		_mine_fx.take(kind, at, _ball_at(hero))
	if list.is_empty():
		return
	_boomed[core] = _pulse_t
	for x: Array in _mine_things:
		var thing: Node3D = x[1]
		if str(x[0]) == core and is_instance_valid(thing):
			thing.visible = false
	_mine_fx.boom(list, kind, at, _ball_at(hero) if _bodies.has(hero) else Callable(), tuning.hex_spacing() * (MatchSettings.MINE_REACH + 0.55), _word_size(), _screen_down())
	_spend_busy = maxf(_spend_busy, MineFx.LASTS - 0.9)


## The log says mines went off: new only when no ball of this table showed it (a card moved a hero there).
func _note_mines(e: Dictionary) -> void:
	var core: String = str(e.get("core", ""))
	if _boomed.has(core):
		return
	var c: CoreState = state.core(core)
	if c != null:
		_blow(core, c.kind, arena.hex_center(JsonUtil.as_hex(e.get("hex", null))) + Vector3(0, 0.06, 0), str(e.get("hero", "")), JsonUtil.as_array(e.get("mines", [])))


## A GULP throws the core out at `hex`, once it has gone down with it.
func _spit_core(core: String, hex: Vector2i, later: float = 0.0) -> void:
	var c: CoreState = state.core(core)
	if c == null:
		return
	var since: float = _boomed.get(core, _pulse_t)
	var wait: float = clampf(MineFx.EATEN - (_pulse_t - since), 0.05, MineFx.EATEN) + later
	_core_away[core] = true
	_spend_busy = maxf(_spend_busy, wait + MineFx.SPAT + 0.5)
	_mine_fx.spit(c.kind, arena.hex_center(hex), wait, _word_size(), func() -> void: _core_is_there(core))


## The effects are done with a core: the table's own stands there now.
func _core_is_there(core: String) -> void:
	_core_away.erase(core)
	if _core_tokens.has(core) and not _core_flights.has(core):
		_core_tokens[core].visible = true
	if not _mines_seen(core).is_empty():
		_rebuild_tokens()


## One of Bochet's cores comes out of the whirl (pick L3c) once the bands of the new turn are gone.
func _show_arrival(core: String, kind: String, hex: Vector2i) -> void:
	_core_away[core] = true
	_shows.append(func() -> void:
		_spend_busy = maxf(_spend_busy, CoreArrival.SHUT)
		_arrival.fly(kind, arena.hex_center(state.map().center_cell()), arena.hex_center(hex), _word_size(), _screen_down(), func() -> void: _core_is_there(core)))


## Its crystal bursts, and whoever's ball lay on it has it.
func _show_unlock(e: Dictionary) -> void:
	var core: String = str(e.get("core", ""))
	var hero: String = str(e.get("hero", ""))
	var kind: String = str(e.get("kind", ""))
	var at: Vector3 = arena.hex_center(JsonUtil.as_hex(e.get("hex", null)))
	_core_away[core] = true
	_spend_busy = maxf(_spend_busy, CoreArrival.TREMBLE + CoreArrival.BURST)
	_arrival.burst(kind, at, _word_size(), _screen_down(), func() -> void:
		_core_is_there(core)
		if _bodies.has(hero):
			_mine_fx.take(kind, at, _ball_at(hero)))


## The next thing that waited for the bands.
func _run_shows() -> void:
	if not _shows.is_empty() and not hud.is_announcing():
		var show: Callable = _shows.pop_front()
		show.call()


# --- planting mines (MatchHud says who and lays out the mines) ---

## The core under the mouse, "" when there is none.
func _core_under_mouse() -> String:
	var g: Variant = _ground_under_mouse()
	if g == null:
		return ""
	var gp: Vector3 = g
	var best: String = ""
	var near: float = 1.15
	for id: String in _core_tokens:
		var p: Vector3 = _core_tokens[id].position
		var d: float = Vector2(p.x - gp.x, p.z - gp.z).length()
		if d < near and _core_tokens[id].visible:
			near = d
			best = id
	return best


## The box over a core goes when a ball takes the core or the mouse goes onto a panel (the table hears neither).
func _drop_core_tip() -> void:
	if _mine_hover.is_empty():
		return
	var c: CoreState = state.core(_mine_hover)
	var over: Control = get_viewport().gui_get_hovered_control()
	if c == null or c.place != CoreState.ON_FIELD or (over != null and over.mouse_filter == Control.MOUSE_FILTER_STOP):
		_mine_hover = ""
		hud.core_tip("", [] as Array[String])


func _pick_mine_core(core: String) -> void:
	hud.mine_core = core
	hud.refresh()
	_follow_mine_core()


## Near enough that the core stays above the cards one picks from; back home when it is planted.
func _follow_mine_core() -> void:
	var c: CoreState = state.core(hud.mine_core) if not hud.mine_core.is_empty() else null
	if c != null:
		_mine_cam = true
		cam.focus(arena.hex_center(c.hex) * Vector3(0.45, 1, 1) + _screen_down() * 4.5, 27.0)
	elif _mine_cam:
		_mine_cam = false
		cam.reset_view()


## Bochet's hand (pick T4) carries the ball of `id` to `to` once the core is in its hero's ball.
func _carry_by_hand(id: String, to: Vector3, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	if not is_inside_tree() or not _carried.has(id):
		return
	var b: BallBody = _bodies[id]
	var v: BallView = _views[id]
	b.freeze = true
	v.close_now()
	var from := Vector3(b.global_position.x, 0, b.global_position.z)
	var last: Array[Vector3] = [from]
	var place: Callable = func(p: Vector3) -> void:
		if not is_instance_valid(b) or not _carried.has(id):
			return
		v.roll(Vector3(p.x - last[0].x, 0, p.z - last[0].z) * 0.25)
		last[0] = p
		b.global_position = Vector3(p.x, b.radius() + p.y, p.z)
	if _bochet != null:
		await _bochet.carry_ball(from, to, b.radius(), tuning.hex_spacing(), place)
	else:
		var t: Tween = create_tween()
		t.tween_method(func(k: float) -> void: place.call(from.lerp(to, smoothstep(0.0, 1.0, k)) + Vector3(0, 0.55 * sin(k * PI), 0)), 0.0, 1.0, 1.2)
		await t.finished
	if not is_inside_tree() or not _carried.has(id):
		return
	_carried.erase(id)
	b.place(to)
	v.settle()
	if state != null and state.hero(id) != null:
		_sync_hero(state.hero(id))


## A core's card was clicked: spent at once, but Bochet's hand first asks for a ball and a space.
func _on_core_pressed(slot: int, hero_id: String, core_id: String, kind: String) -> void:
	if kind != "hand":
		_apply(Move.make(Move.SPEND_CORE, slot, {"hero": hero_id, "core": core_id}))
		return
	if not hud.hand_aim.is_empty():
		_leave_hand_aim(true)
		return
	hud.hand_aim = {"slot": slot, "hero": hero_id, "core": core_id, "target": "", "options": engine.hand_options(state, state.hero(hero_id))}
	hud.refresh()
	hud.focus_changed.emit()


## A right click or Esc: the ball picked for Bochet's hand is let go, or (`all`, or with none picked) the core kept.
func _leave_hand_aim(all: bool = false) -> void:
	if all or str(hud.hand_aim["target"]).is_empty():
		hud.hand_aim = {}
	else:
		hud.hand_aim["target"] = ""
	hud.refresh()
	hud.focus_changed.emit()


## A click on the table while Bochet's hand waits: a ball, then one of the lit spaces for it.
func _hand_aim_click() -> void:
	var options: Dictionary = hud.hand_aim["options"]
	var id: String = _hero_under_mouse()
	if not id.is_empty() and options.has(id):
		hud.hand_aim["target"] = id
		hud.refresh()
		hud.focus_changed.emit()
		return
	var target: String = hud.hand_aim["target"]
	var g: Variant = _ground_under_mouse()
	if target.is_empty() or g == null:
		return
	var gp: Vector3 = g
	var spot: Array = Hex.to_json(arena.hex_at(gp))
	if not JsonUtil.as_array(options[target]).has(spot):
		hud.toast("Click one of the lit spaces", Palette.FG)
		return
	var slot: int = hud.hand_aim["slot"]
	var data: Dictionary = {"hero": hud.hand_aim["hero"], "core": hud.hand_aim["core"], "target": target, "hex": spot}
	hud.hand_aim = {}
	_apply(Move.make(Move.SPEND_CORE, slot, data))




## The seats a person plays from at this screen.
func _people_here() -> Array[int]:
	var out: Array[int] = []
	for slot: int in hud.local_slots:
		if not bots.has(slot):
			out.append(slot)
	return out


## The hidden blades and marks this screen may show: those of the only player who sits here, in a replay everybody's.
func _hidden_seen() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var people: Array[int] = _people_here()
	for x: Dictionary in state.hidden:
		if x.has("hex") and (_replay != null or (people.size() == 1 and JsonUtil.as_int(x.get("owner", -1), -1) == people[0])):
			out.append(x)
	return out


## The kinds of the mines under a core that this screen may show: the ones everybody has seen, the ones a player here
## looked at, and the ones of the only player who sits here. With two players at one screen nobody's own are shown (the other one is looking).
func _mines_seen(core: String) -> Array[String]:
	var out: Array[String] = []
	var people: Array[int] = _people_here()
	for m: Dictionary in state.mines:
		if str(m.get("core", "")) != core or not CoreLooks.LIFT.has(str(m.get("kind", ""))):
			continue
		var mine: bool = _replay != null or (people.size() == 1 and JsonUtil.as_int(m.get("owner", -1), -1) == people[0])
		# What a card found (Observation Haki) is for the player who looked; two at one screen both see it.
		var found: bool = people.any(func(slot: int) -> bool: return JsonUtil.as_array(m.get("seen_by", [])).any(
			func(x: Variant) -> bool: return JsonUtil.as_int(x, -1) == slot) or engine.sees_mines(state, slot))
		if mine or found or JsonUtil.as_bool(m.get("shown", false)):
			out.append(str(m["kind"]))
	return out


## A core on the table: a dark hex chip with its picture on top, the face once it is face up,
## else its family's back (Power, Damage, Knockback). Without pictures, a chip in its kind's colour.
func _core_token(c: CoreState) -> Node3D:
	if CoreLooks.NAMES.has(c.kind):
		var chip: Node3D = CoreLooks.token(c.kind, not c.locked)
		if c.locked:
			for piece: Node3D in CoreLooks.crystal():
				chip.add_child(piece)
		return chip
	if c.is_meal():
		return MealLooks.meal(c.special)
	# A special core has no card and so no picture (pick A): the same dark chip as every core, with its sign
	# on top, the ladybug or the Arrow.
	var sign: Texture2D = JO1Looks.core_sign(c.special) if not c.special.is_empty() else null
	var card: CardDef = db.catalog.get_card(c.card_id)
	var pic: Texture2D = null
	if card != null:
		if c.face_up:
			pic = db.large(card.id) if db.large(card.id) != null else db.thumb(card.id)
		else:
			pic = db.core_back(card)
	elif not c.face_up:
		pic = db.core_back(null, c.card_id)
	if sign != null:
		pic = sign
	if pic == null:
		var col: Color = CORE_COLORS.get(card.kind if card != null else "", Palette.MUTED) if c.face_up else Color("2a2622")
		return _hex_prism(CORE_RADIUS, 0.12, col, Palette.GOLD if not c.face_up else col.lightened(0.3))
	var r: float = CORE_RADIUS * CORE_LOOK
	var token: Node3D = _hex_prism(r, 0.12, Color("1b1f20"), Color("eeeaf0"))
	# Pointy along z like the picture (the plain prism is turned flat for the map's walls).
	token.rotation.y = 0.0
	# The top: a hexagon cut from the picture's hex (pointy along z, like the map's).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var box: Rect2 = CardDb.CORE_HEX if sign == null else Rect2(0, 0, 1, 1)
	var mid: Vector2 = box.get_center()
	var pts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for i: int in 6:
		var a: float = PI / 2.0 + TAU * i / 6.0
		var p := Vector3(cos(a), 0, sin(a)) * r
		pts.append(p)
		uvs.append(mid + Vector2(p.x / (sqrt(3.0) * r) * box.size.x, p.z / (2.0 * r) * box.size.y))
	for i: int in 6:
		st.set_uv(mid)
		st.add_vertex(Vector3.ZERO)
		st.set_uv(uvs[(i + 1) % 6])
		st.add_vertex(pts[(i + 1) % 6])
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])
	var top := MeshInstance3D.new()
	top.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = pic
	mat.roughness = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	top.material_override = mat
	top.position.y = 0.061
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var holder := Node3D.new()
	holder.add_child(token)
	holder.add_child(top)
	return holder


func _hex_prism(radius: float, height: float, color: Color, rim: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 6
	m.rings = 1
	mi.mesh = m
	mi.rotation.y = PI / 6.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mat.emission_enabled = true
	mat.emission = rim
	mat.emission_energy_multiplier = 0.15
	mi.material_override = mat
	return mi


## Stage outlines and battle arrows.
func _draw_marks() -> void:
	_marks.clear_surfaces()
	_refresh_battle_fx()
	_marks.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _line_mat)
	var any: bool = false
	# While a battle is on, red means only the battle: the stages step back to grey dashes.
	var fighting: bool = not _current_battle().is_empty()
	# A card asks this player for a hex: the red of the battles steps back too, or the lit hexes drown in it
	# (Marko 2026-12-15: "I'll Go Too!" read as a soft lock).
	var asked: bool = not _hex_choice().is_empty()
	for st: StageState in state.stages:
		if not st.placed or _flying_stages.has(st.id):
			continue
		var col: Color = Color(Palette.GOLD, 0.35)
		if st.revealed:
			col = Color(Palette.GOLD, 0.85)
		# The edge takes the colour of the side with energy in the stage (the most, when both have some), and goes
		# grey while heroes of both sides stand on it.
		if st.revealed and not st.is_claimed():
			var best: int = -1
			for sl: int in st.progress:
				if st.progress[sl] > 0 and (best < 0 or st.progress[sl] > st.progress[best]):
					best = sl
			if engine.contested(state, st):
				col = Color(0.45, 0.41, 0.37, 0.9)
			elif best >= 0:
				col = Color(Palette.team(state.team_of(best)), 0.9)
		if st.is_claimed():
			col = Palette.team(state.team_of(st.claimed_by))
		if fighting or asked:
			col = Color(0.45, 0.41, 0.37, 0.7)
		any = _outline(st.footprint(), col, fighting or asked) or any
		# A claimed stage is filled with its owner's colour: it reads as taken from afar.
		if st.is_claimed() and not fighting:
			_fill(st.footprint(), Color(Palette.team(state.team_of(st.claimed_by)), 0.32))
			any = true
	# Each battle's zone, as soon as the balls lie in range and for as long as it is to come or fought
	# (item 17, Marko 2026-11-09/10): a red edge round its heroes, faint for one still to come.
	for g: Dictionary in _battle_groups() if not asked else ([] as Array[Dictionary]):
		var zone: Array[Vector2i] = []
		for hid: String in JsonUtil.as_strings(g["ids"]):
			var h: HeroState = state.hero(hid)
			if h == null or not h.is_on_map() or _ball_away(h):
				continue
			for a: Vector2i in state.footprint(h):
				for z: Vector2i in Hex.spiral(a, 1):
					if not zone.has(z):
						zone.append(z)
		any = _outline(zone, Color(Palette.ACCENT, 1.0 if JsonUtil.as_bool(g["now"]) else 0.45)) or any
	if (state.phase == GameState.PHASE_BATTLE or state.phase == GameState.PHASE_POSTROLL) and not asked:
		any = _battle_arrows() or any
	any = _lock_links() or any
	any = _peeked_aims() or any
	if not any:
		_marks.surface_add_vertex(Vector3.ZERO)
		_marks.surface_add_vertex(Vector3.ZERO)
		_marks.surface_add_vertex(Vector3.ZERO)
	_marks.surface_end()


## Seeing the aim (GDD 10, JO1), Marko's pick C (only the way): while a local player sees the other side's aims
## this turn, an eye stands over each ball whose aim is in, with a short arrow on the ground the way it is aimed.
## The power is not shown.
func _peeked_aims() -> bool:
	for e: Sprite3D in _aim_eyes.values():
		e.visible = false
	if state.phase != GameState.PHASE_ROLL or state.awaiting_roll or state.rolled:
		return false
	var viewer: int = -1
	for slot: int in hud.local_slots:
		if engine.sees_aims(state, slot):
			viewer = slot
	if viewer < 0:
		return false
	var drew: bool = false
	for slot: int in state.aims:
		var aim: Dictionary = state.aims[slot]
		var h: HeroState = state.active_hero(slot)
		var dir: Array = JsonUtil.as_array(aim.get("dir", []))
		if h == null or dir.size() != 2 or state.team_of(slot) == state.team_of(viewer) or not _bodies.has(h.id):
			continue
		var b: BallBody = _bodies[h.id]
		var way := Vector3(JsonUtil.as_float(dir[0]), 0.0, JsonUtil.as_float(dir[1])).normalized()
		var col: Color = Palette.team(state.team_of(slot))
		var r: float = b.radius()
		var from: Vector3 = Vector3(b.global_position.x, 0.06, b.global_position.z) + way * r * 1.35
		var tip: Vector3 = from + way * tuning.hex_spacing() * 1.4
		var side: Vector3 = way.cross(Vector3.UP).normalized()
		MeshKit.ribbon(_marks, PackedVector3Array([from, tip - way * 0.4]), 0.14, col)
		for p: Vector3 in [tip, tip - way * 0.5 + side * 0.28, tip - way * 0.5 - side * 0.28]:
			_marks.surface_set_color(col)
			_marks.surface_add_vertex(p)
		var eye: Sprite3D = _aim_eye(h.id, col)
		eye.visible = true
		eye.position = Vector3(b.global_position.x, b.global_position.y + r * 2.0, b.global_position.z)
		drew = true
	return drew


## The eye over a ball whose aim is seen (pick C): white with an iris in the aiming side's colour.
func _aim_eye(hero_id: String, col: Color) -> Sprite3D:
	var eye: Sprite3D = _aim_eyes.get(hero_id)
	if eye == null:
		eye = Sprite3D.new()
		eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		eye.shaded = false
		eye.no_depth_test = true
		eye.render_priority = 10
		eye.pixel_size = 0.006
		add_child(eye)
		_aim_eyes[hero_id] = eye
	var hex: String = "#" + col.to_html(false)
	if eye.get_meta("col", "") != hex:
		eye.set_meta("col", hex)
		eye.texture = JO1Looks.texture('<svg xmlns="http://www.w3.org/2000/svg" width="120" height="72" viewBox="-30 -18 60 36">'
			+ '<path d="M-24 0Q0 -20 24 0Q0 20 -24 0Z" fill="#fff" stroke="%s" stroke-width="3.5"/><circle r="8" fill="%s"/><circle r="3.4" fill="#111"/></svg>' % [hex, hex])
	return eye


## The outer edge of `cells`; `dashed` draws every edge as half a dash.
func _outline(cells: Array[Vector2i], color: Color, dashed: bool = false, im: ImmediateMesh = null, width: float = 0.09) -> bool:
	if im == null:
		im = _marks
	var drew: bool = false
	for a: Vector2i in cells:
		var c2: Vector2 = arena.map.to_world(a)
		for i: int in 6:
			if cells.has(a + Hex.DIRECTIONS[i]):
				continue
			var p0: Vector2 = c2 + Hex.corner(i - 1, tuning.hex_size) * 0.97
			var p1: Vector2 = c2 + Hex.corner(i, tuning.hex_size) * 0.97
			if dashed:
				p1 = p0.lerp(p1, 0.5)
			MeshKit.ribbon(im, PackedVector3Array([Vector3(p0.x, 0.04, p0.y), Vector3(p1.x, 0.04, p1.y)]), 0.07 if dashed else width, color)
			drew = true
	return drew


## The heroes in the battle being fought now, or none.
func _current_battle() -> PackedStringArray:
	# The battle whose bands still show stays the one on the table (MatchHud.shown_battle).
	var held: PackedStringArray = hud.shown_battle_ids()
	if not held.is_empty():
		return held
	if state.phase == GameState.PHASE_BATTLE and state.battle_index >= 0 and state.battle_index < state.battles.size():
		return JsonUtil.as_strings(state.battles[state.battle_index].get("heroes", []))
	return PackedStringArray()


## The battles on the table: {ids, now}. In the Battle phase the one fought now (now) and those still to
## come; before it, once the balls of the turn lie still, the battles the Battle phase would form if it
## began now (the rules' own way of forming them, on a copy of the state), all of them `now`.
func _battle_groups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var current: PackedStringArray = _current_battle()
	if not current.is_empty():
		out.append({"ids": current, "now": true})
		var first: int = state.battle_index + 1
		if not hud.shown_battle().is_empty():
			first = state.battle_index if state.phase == GameState.PHASE_BATTLE else state.battles.size()
		for i: int in range(maxi(first, 0), state.battles.size()):
			var b: Dictionary = state.battles[i]
			if not JsonUtil.as_bool(b.get("resolved", false)):
				out.append({"ids": JsonUtil.as_strings(b.get("heroes", [])), "now": false})
		return out
	var before: bool = state.phase == GameState.PHASE_POSTROLL \
			or (state.phase == GameState.PHASE_ROLL and state.rolled and not _runner.is_running() and not _launching)
	if not before:
		return out
	var key: String = "%d|%s|%d" % [state.turn, state.phase, state.log.size()]
	for h: HeroState in state.heroes:
		key += "|%s%s" % [h.hex, h.zone]
	if key != _preview_key:
		_preview_key = key
		var copy: GameState = GameState.from_dict(state.to_dict())
		engine._find_battles(copy)
		_preview = []
		for b: Dictionary in copy.battles:
			_preview.append({"ids": JsonUtil.as_strings(b.get("heroes", [])), "now": true})
	return _preview.duplicate()


## The battle group a hero is in now (its ids), or none.
func _group_of(hero_id: String) -> PackedStringArray:
	for g: Dictionary in _battle_groups():
		var ids: PackedStringArray = JsonUtil.as_strings(g["ids"])
		if ids.has(hero_id):
			return ids
	return PackedStringArray()


## Turn and index of the battle on the table (the one _current_battle gives).
func _battle_key() -> String:
	var held: Dictionary = hud.shown_battle()
	if not held.is_empty():
		return "%d:%d" % [JsonUtil.as_int(held.get("turn", 0)), JsonUtil.as_int(held.get("index", 0))]
	return "%d:%d" % [state.turn, state.battle_index]


func _on_shown_battle_changed() -> void:
	if state == null:
		return
	_range_key = "-"
	_draw_marks()
	# The bands already held the camera on the battle just fought: on to the next at once.
	_update_battle_cam(true)


## Arrows from each hero to the opponents it reaches (range is not mutual, GDD 11).
func _battle_arrows() -> bool:
	var drew: bool = false
	var current: PackedStringArray = _current_battle()
	# Battles still to come this phase (thin, faint red).
	var waiting := PackedStringArray()
	if not current.is_empty():
		var first: int = state.battle_index + 1
		# While the battle just fought still shows, the one the game is already on is "to come".
		if not hud.shown_battle().is_empty():
			first = state.battle_index if state.phase == GameState.PHASE_BATTLE else state.battles.size()
		for i: int in range(maxi(first, 0), state.battles.size()):
			waiting.append_array(JsonUtil.as_strings(state.battles[i].get("heroes", [])))
	for a: HeroState in state.heroes:
		for b: HeroState in state.heroes:
			if a == b or state.same_team(a, b) or not engine.in_range(state, a, b):
				continue
			# No arrow from or to a place a ball has left (_ball_away).
			if _ball_away(a) or _ball_away(b):
				continue
			var hot: bool = current.has(a.id) and current.has(b.id)
			var later: bool = waiting.has(a.id) and waiting.has(b.id)
			# During a battle only battles get arrows: the one now thick red, the next ones faint.
			if not current.is_empty() and not hot and not later:
				continue
			var col: Color = Palette.ACCENT if hot else (Color(Palette.ACCENT, 0.45) if later else Color(1, 1, 1, 0.35))
			var from: Vector3 = arena.hex_center(a.hex)
			var to: Vector3 = arena.hex_center(b.hex)
			var d: Vector3 = (to - from).normalized()
			var ra: float = _bodies[a.id].radius() + 0.15
			var rb: float = _bodies[b.id].radius() + 0.35
			var start: Vector3 = from + d * ra + Vector3(0, 0.06, 0)
			var head: Vector3 = to - d * rb + Vector3(0, 0.06, 0)
			MeshKit.ribbon(_marks, PackedVector3Array([start, head]), 0.22 if hot else 0.07, col)
			var side: Vector3 = Vector3.UP.cross(d) * (0.45 if hot else 0.3)
			_marks.surface_set_color(col)
			_marks.surface_add_vertex(head + side)
			_marks.surface_add_vertex(head - side)
			_marks.surface_add_vertex(head + d * 0.45)
			drew = true
	return drew


## True while a hero's ball is not on the hex the rules have it on: it is moving, or it has stopped
## somewhere else while another still rolls (the rules move it when the whole roll is over). What
## is drawn round a hero's hex (range, battle ring, arrows) is not drawn then (Marko 2026-11-09:
## the range stood where the ball had been thrown from).
func _ball_away(h: HeroState) -> bool:
	if not _bodies.has(h.id):
		return false
	var body: BallBody = _bodies[h.id]
	if body.motion != BallBody.Motion.RESTING:
		return true
	var at: Vector3 = arena.hex_center(h.hex)
	return Vector2(body.global_position.x - at.x, body.global_position.z - at.z).length() > BALL_OFF_HEX


## The battle's rings and arrows follow _ball_away as the balls move: checked every frame, drawn
## again only when a ball of the battle has left its hex or is back on one.
func _watch_battle_marks() -> void:
	var key: String = ""
	for hid: String in _current_battle():
		var h: HeroState = state.hero(hid)
		if h != null and h.is_on_map() and _ball_away(h):
			key += hid + ";"
	if key == _away_key:
		return
	_away_key = key
	_draw_marks()


## Range of the activated heroes always, of the hovered one too, and the legal hexes while a
## core waits to be put back.
func _refresh_range() -> void:
	var cells: Array[Vector2i] = []
	var marked: Array[Vector2i] = []
	var key: String = ""
	var ids := PackedStringArray()
	# A hovered hero shows only its own range, so it is clear whose it is (playtest 2026-10-30:
	# two activated ranges ran into one patch). Otherwise the activated heroes' ranges show,
	# unless only on hover (Settings → Interface).
	if not _hovered.is_empty():
		ids.append(_hovered)
	elif GameSettings.range_mode() == "active":
		for slot: int in state.active:
			if not hud.shown_active(slot).is_empty():
				ids.append(hud.shown_active(slot))
	for id: String in ids:
		var h: HeroState = state.hero(id)
		# No range round a place the ball has left (_ball_away).
		if h == null or not h.is_on_map() or _ball_away(h):
			continue
		var rng: int = engine.stat(state, h, "rng")
		key += "%s:%s:%d;" % [h.id, h.hex, rng]
		cells.append_array(arena.map.range_cells(h.hex, h.big, rng))
		marked.append_array(state.footprint(h))
	# No range circles while a battle is fought (red means the battle), but a ball under the mouse shows
	# whom it reaches itself (item 17, S1 with range, Marko 2026-11-10).
	if not _current_battle().is_empty() and _hovered.is_empty():
		cells.clear()
		marked.clear()
		key = "battle"
	var item: String = _setup_item()
	if not item.is_empty():
		key = "setup:%s:%s" % [item, _setup_hover]
		cells = _setup_cells(item)
		marked.clear()
		if cells.has(_setup_hover):
			# A ternary's value is an untyped Array, which a typed one refuses at runtime.
			if state.stage(item) != null:
				marked = Hex.spiral(_setup_hover, 1)
			else:
				marked.append(_setup_hover)
	var d: Dictionary = _local_decision()
	if str(d.get("type", "")) == RulesEngine.DECISION_RETURN_CORE:
		var c: CoreState = state.core(str(d.get("core", "")))
		key += "core:%s" % c.id
		cells.clear()
		for a: Vector2i in arena.map.cells():
			if engine.core_return_error(state, c, a).is_empty():
				cells.append(a)
	elif hud.planting() >= 0:
		cells.clear()
		marked.clear()
		var mined: CoreState = state.core(hud.mine_core)
		if mined == null:
			for cid: String in hud.mine_cores():
				cells.append(state.core(cid).hex)
			if state.core(_mine_hover) != null and cells.has(state.core(_mine_hover).hex):
				marked.append(state.core(_mine_hover).hex)
		else:
			# A large mine under the mouse: what it would reach.
			cells = Hex.spiral(mined.hex, MatchSettings.MINE_REACH if MatchSettings.BIG_MINES.has(hud.mine_hand.hot()) else 0)
			marked.append(mined.hex)
		key = "mine:%s:%s:%d:%s" % [hud.mine_core, hud.mine_hand.hot(), cells.size(), marked]
	elif not hud.choice_cores.is_empty():
		key += "cores:%s" % ",".join(hud.choice_cores)
		cells.clear()
		for cid: String in hud.choice_cores:
			cells.append(state.core(cid).hex)
	elif not hud.hand_aim.is_empty():
		cells.clear()
		marked.clear()
		var lifted: String = hud.hand_aim["target"]
		if not lifted.is_empty():
			for o: Variant in JsonUtil.as_array(JsonUtil.as_dict(hud.hand_aim["options"]).get(lifted, [])):
				cells.append(JsonUtil.as_hex(o))
			var over_spot: Variant = _ground_under_mouse()
			if over_spot != null:
				var osp: Vector3 = over_spot
				if cells.has(arena.hex_at(osp)):
					marked.append(arena.hex_at(osp))
		key = "hand:%s:%s" % [lifted, str(marked)]
	elif hud.hot_core() == "wave" and state.hero(hud.focus_hero(hud.hand_slot())) != null:
		# The mouse on the shockwave: what it would reach.
		var wh: HeroState = state.hero(hud.focus_hero(hud.hand_slot()))
		cells = Hex.spiral(wh.hex, MatchSettings.WAVE_REACH + (1 if wh.big else 0))
		marked.clear()
		key = "wave:%s" % wh.hex
	elif not _walk_choice().is_empty():
		# Knight Armor (pick W1): the hexes it may walk to are lit; the one picked is marked.
		var wk: Dictionary = _walk_choice()
		var opts: Array[Vector2i] = wk["options"]
		cells.clear()
		cells.append_array(opts)
		var slot_w: int = wk["slot"]
		var picked_w: Variant = hud.pick_walks.get(slot_w, null)
		if picked_w != null:
			marked.append(picked_w)
		key += "walk:%d:%s:%s" % [slot_w, str(opts), str(picked_w)]
	elif not _exit_choice().is_empty():
		var ex: Dictionary = _exit_choice()
		var exits: Array[Vector2i] = ex["exits"]
		cells.clear()
		cells.append_array(exits)
		var slot_x: int = ex["slot"]
		if hud.pick_exits.has(slot_x):
			marked.append(hud.pick_exits[slot_x])
		key += "exit:%s:%s" % [str(exits), str(hud.pick_exits.get(slot_x, ""))]
	elif str(d.get("type", "")) == FxRuntime.DECISION_CHOOSE and ["hex", "hexes"].has(str(d.get("kind", ""))):
		key += "choose:%d" % state.pending.size()
		cells.clear()
		for o: Variant in JsonUtil.as_array(d.get("options", [])):
			cells.append(JsonUtil.as_hex(o))
		if str(d.get("kind", "")) == "hexes":
			cells = hud.hexes_open()
			key += ":laid%s" % str(hud.laid)
		# A stage's new middle (P2): the seven hexes it would lie on light up under the mouse.
		if d.has("stage") and cells.has(_move_hover):
			marked = Hex.spiral(_move_hover, 1)
			key += ":%s" % _move_hover
		elif cells.has(_move_hover):
			# Any other: the one a click would take.
			marked = [_move_hover]
			key += ":%s" % _move_hover
		else:
			marked.clear()
	# A stage or core hovered in the HUD strip is marked where it lies.
	if not _board_marks.is_empty():
		marked.append_array(_board_marks)
		key += "board:%s" % str(_board_marks)
	if key == _range_key:
		return
	_range_key = key
	arena.show_range(cells, marked)


## The stage or core a local player places now, or "" outside a local setup turn.
func _setup_item() -> String:
	if state.phase != GameState.PHASE_SETUP_STAGES and state.phase != GameState.PHASE_SETUP_CORES:
		return ""
	if not hud.local_slots.has(state.setup_turn):
		return ""
	var left: PackedStringArray = MatchHud.setup_items(state, state.setup_turn)
	if left.has(_setup_pick):
		return _setup_pick
	return left[0] if not left.is_empty() else ""


## Legal hexes for a stage (its centre) or a core during setup.
func _setup_cells(item: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var st: StageState = state.stage(item)
	var c: CoreState = state.core(item)
	for a: Vector2i in arena.map.cells():
		if st != null and engine.stage_placement_error(state, st, a).is_empty():
			out.append(a)
		elif c != null and engine.core_placement_error(state, c, a).is_empty():
			out.append(a)
	return out


func _place_at_mouse(item: String) -> void:
	var g: Variant = _ground_under_mouse()
	if g == null:
		return
	var gp: Vector3 = g
	var hex: Array = Hex.to_json(arena.hex_at(gp))
	if state.stage(item) != null:
		_apply(Move.make(Move.PLACE_STAGE, state.setup_turn, {"stage": item, "hex": hex}))
	else:
		_apply(Move.make(Move.PLACE_CORE, state.setup_turn, {"core": item, "hex": hex}))


## The pending decision if a local player has to make it, else {}.
func _local_decision() -> Dictionary:
	if state.pending.is_empty():
		return {}
	var d: Dictionary = state.pending[0]
	return d if hud.local_slots.has(JsonUtil.as_int(d.get("player", -1), -1)) else {}


# --- roll -------------------------------------------------------------------

## Every aim is in: close the balls and throw them all at once.
func _launch_roll() -> void:
	_launching = true
	_slowed = false
	hud.rolling = true
	hud.refresh()
	for slot: int in state.aims:
		var h: HeroState = state.active_hero(slot)
		if h != null and state.extra_ball.is_empty() and not JsonUtil.as_bool(state.aims[slot].get("skip", false)):
			_views[h.id].close(true)
	_lower_extra()
	get_tree().create_timer(BallView.CLOSE_TIME_FAST + 0.05).timeout.connect(_throw_all)


func _throw_all() -> void:
	var throws: Array[Dictionary] = []
	var slots: Array = state.aims.keys()
	slots.sort()
	# The initiative player's throw goes first in the outcome.
	if slots.has(state.initiative):
		slots.erase(state.initiative)
		slots.push_front(state.initiative)
	for slot: Variant in slots:
		var s: int = JsonUtil.as_int(slot)
		var h: HeroState = state.active_hero(s)
		if h == null or h.is_ko():
			continue
		var aim: Dictionary = state.aims[s]
		if JsonUtil.as_bool(aim.get("skip", false)):
			continue
		var dir: Array = JsonUtil.as_array(aim.get("dir", []))
		throws.append({
			"ball": _extra if _extra != null else _bodies[h.id],
			"dir": Vector3(JsonUtil.as_float(dir[0]), 0, JsonUtil.as_float(dir[1])),
			"power": JsonUtil.as_float(aim.get("power", 1.0)),
		})
	_picked.clear()
	_pick_order = PackedStringArray()
	_kicked = PackedStringArray()
	_launching = false
	_open_core_field()
	# The heroes that stand on glass: the first ball into one goes straight back.
	for id: String in engine.glass_heroes(state):
		_bodies[id].glass = id != str(state.extra_ball.get("hero", ""))
	if throws.is_empty() or not _runner.start_many(throws):
		_on_roll_finished(RollOutcome.new())
		return
	_say_kick()


## Physics knockback (GDD 10, 2026-10-26): the knocked balls close, then each is hit along its
## hex direction hard enough to go the knockback's hexes on open ground (distance is linear in
## power, see PhysicsTuning); walls and balls bounce it. The sim's outcome goes back to the
## engine through apply_knockback, the way a roll's does.
func _launch_knockbacks() -> void:
	_launching = true
	_knocking = true
	_follow_knockback()
	hud.rolling = true
	hud.refresh()
	for k: Dictionary in state.pending_knockbacks:
		var h: HeroState = state.hero(str(k.get("hero", "")))
		if h != null and _views.has(h.id):
			_views[h.id].close(true)
	get_tree().create_timer(BallView.CLOSE_TIME_FAST + 0.05).timeout.connect(_hit_all)


func _hit_all() -> void:
	var hits: Array[Dictionary] = []
	for k: Dictionary in state.pending_knockbacks:
		var h: HeroState = state.hero(str(k.get("hero", "")))
		# A knocked companion (RulesEngine.knock_companion) is hit the same way.
		var b: BallBody = _comp_bodies.get(str(k.get("companion", "")))
		if b == null:
			if h == null or not _bodies.has(h.id):
				continue
			b = _bodies[h.id]
		var d: Vector2 = Hex.to_world(Hex.DIRECTIONS[posmod(JsonUtil.as_int(k.get("dir", 0)), 6)], 1.0).normalized()
		var hexes: float = float(JsonUtil.as_int(k.get("steps", 0)))
		hits.append({"ball": b, "dir": Vector3(d.x, 0, d.y), "power": clampf(hexes / tuning.full_power_hexes(b.wt), 0.0, 1.0)})
	_launching = false
	_open_core_field()
	if hits.is_empty() or not _runner.start_many(hits):
		_on_roll_finished(RollOutcome.new())


func _physics_process(delta: float) -> void:
	if not _runner.is_running():
		return
	_send_balls()
	if not _slowed:
		for b: BallBody in _bodies.values():
			if b.visible and b.motion == BallBody.Motion.OUT:
				_slow_mo()
				break
	if _core_field != null:
		_core_field.step(_hero_balls())
	if _blade_field != null:
		_blade_field.step(_hero_balls())
	if state.settings.spent_cores():
		return
	for c: CoreState in state.cores:
		if c.place != CoreState.ON_FIELD or c.is_meal() or _picked.has(c.id):
			continue
		var at: Vector3 = arena.hex_center(c.hex)
		for id: String in _bodies:
			var b: BallBody = _bodies[id]
			# A ghost ball picks up nothing on its way.
			if b.motion != BallBody.Motion.MOVING or b.ghosting() or arena.area_at(b.global_position) != BallWorld.Area.MAP:
				continue
			var d: float = Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length()
			if d < b.radius() + CORE_RADIUS:
				_picked[c.id] = id
				_pick_order.append(c.id)
				if _core_tokens.has(c.id):
					_core_tokens[c.id].visible = false
				break


func _hero_balls() -> Array[BallBody]:
	var out: Array[BallBody] = []
	for id: String in _bodies:
		out.append(_bodies[id])
	return out


func _has_meals() -> bool:
	return state.cores.any(func(c: CoreState) -> bool: return c.is_meal() and c.place == CoreState.ON_FIELD)


## Spent cores: from now until the roll is over the balls push and take them as they touch them (CoreField). With cores
## that are worn only the meals are its business: a cook hands its own on, so a touch is not just a pick-up.
func _open_core_field() -> void:
	_core_field = null
	_open_blade_field()
	_meals_shown.clear()
	var spent: bool = state.settings.spent_cores()
	if not spent and not _has_meals():
		return
	_core_field = CoreField.new(world,
		func(core: String, ball: String, taken: int) -> Dictionary: return engine.core_touch(state, core, ball, taken),
		func(ball: String) -> bool: return state.companion(ball) != null or engine.blast_moves(state, state.hero(ball)),
		func(at: Vector3) -> bool: return not world.blocked.has(arena.hex_at(at)))
	for c: CoreState in state.cores:
		if c.place == CoreState.ON_FIELD and (spent or c.is_meal()):
			_core_field.put(c.id, arena.hex_center(c.hex), CoreLooks.reach(c.kind))
	_ran_into.clear()
	_core_field.taken.connect(_core_taken)
	_core_field.over_the_edge.connect(_hide_core)
	_core_field.served.connect(func(core: String, _ball: String, to: String) -> void: _show_meal(core, "", to))
	_core_field.left.connect(func(core: String, _ball: String) -> void: _leave_meal(core))
	_core_field.pushed.connect(func(core: String, to: Vector3) -> void:
		if _core_tokens.has(core):
			_core_tokens[core].position = Vector3(to.x, _core_tokens[core].position.y, to.z)
			_core_seen[core] = {"on": "", "at": _core_tokens[core].position})


## The hidden blades, for the balls about to roll here. A guest's balls do not roll by themselves, and in a replay the
## outcome says what was cut (_play_roll).
func _open_blade_field() -> void:
	_blade_field = null
	if net_role == "client" or _replay != null:
		return
	_blade_field = BladeField.new(world)
	for x: Dictionary in state.hidden:
		if str(x.get("kind", "")) != "blade" or not x.has("hex"):
			continue
		_blade_field.put(str(x["id"]), JsonUtil.as_hex(x["hex"]), arena.hex_center(JsonUtil.as_hex(x["hex"])))
	_blade_field.touched.connect(func(blade: String, ball: String, _at: Vector3) -> void:
		var x: Dictionary = engine.hidden_thing(state, blade)
		_show_cut(blade, ball, str(x.get("card", "")), JsonUtil.as_int(x.get("dmg", 0)))
		if net_role == "host":
			net_host.send_blade(blade, ball, str(x.get("card", "")), JsonUtil.as_int(x.get("dmg", 0))))


## A ball has just run into a hidden blade: the blades stand in it, and a plate over it says what it was.
func _show_cut(blade: String, ball: String, card: String, dmg: int) -> void:
	if not _bodies.has(ball) or not _dq4.cut(blade, ball):
		return
	var plate: Node3D = JO1Looks.tag("%s  −%d" % [DQ4Looks.hidden_name(db.catalog.get_card(card)).to_upper(), dmg], DQ4Looks.STEEL, Color("06140a"), 0.5)
	add_child(plate)
	var b: BallBody = _bodies[ball]
	plate.global_position = b.global_position + Vector3(0, 2.35, 0)
	Sound.play(get_tree(), "bump_ball", 1.0)
	cam.shake(0.3, 0.2)
	var t: Tween = plate.create_tween()
	# It goes along: the ball rolls on.
	t.tween_method(func(_k: float) -> void: plate.global_position = b.global_position + Vector3(0, 2.35, 0), 0.0, 1.0, 1.4)
	t.tween_property(plate, "scale", Vector3.ONE * 0.01, 0.15)
	t.tween_callback(plate.queue_free)


func _hide_core(core: String) -> void:
	if _core_tokens.has(core):
		_core_tokens[core].visible = false


func _on_roll_finished(o: RollOutcome) -> void:
	if _demo_outcome:
		_demo_outcome = false
		for r: RollResult in o.results:
			print("demo roll: %s end %s area %d out %s" % [r.ball_id, Hex.to_json(r.end_hex), r.end_area, r.ring_out])
			engine._apply_companion_result(state, r)
		_sync()
		return
	for cid: String in _pick_order:
		var r: RollResult = o.result_for(_picked[cid])
		if r != null:
			r.cores_picked.append(cid)
	if _core_field != null:
		_core_field.report(o)
		_core_field = null
	if _blade_field != null:
		_blade_field.report(o)
		_blade_field = null
	for id: String in _bodies:
		_bodies[id].glass = false
	var err: String
	if _knocking:
		_knocking = false
		err = net_host.apply_knockback(o) if net_role == "host" else recorder.apply_knockback(o)
	else:
		err = net_host.apply_roll(o) if net_role == "host" else recorder.apply_roll(o)
	if not err.is_empty():
		hud.toast(err, Palette.FG)
	else:
		_after_change()
	# Ring-outs get a banner from the log (MatchHud._scan_log).
	_sync()


# --- frame ------------------------------------------------------------------

## A resting ball off the hex the rules have it on goes back there (Marko 2026-11-08: a ball stood a
## hex away from its range). The rules are right; what moved it is logged for next time.
func _watch_balls(delta: float) -> void:
	_ball_watch -= delta
	if _ball_watch > 0.0:
		return
	_ball_watch = BALL_WATCH_TIME
	if state == null or _replay != null or net_role == "client" or _runner.is_running() or _launching \
			or state.awaiting_roll or not state.pending_knockbacks.is_empty() or not _sliding.is_empty():
		return
	for h: HeroState in state.heroes:
		if not h.is_on_map() or h.is_ko() or _carried.has(h.id):
			continue
		var b: BallBody = _bodies[h.id]
		if b.motion != BallBody.Motion.RESTING:
			continue
		var at: Vector3 = arena.hex_center(h.hex)
		var off: float = Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length()
		if off > BALL_OFF_HEX:
			print("ball off its hex: %s %.2f away, turn %d %s, last event %s" % [h.id, off, state.turn, state.phase,
				str(state.log[state.log.size() - 1].get("type", "")) if not state.log.is_empty() else "none"])
			_sync_hero(h)


## A stage's outer edge as a path from its top, clockwise on the screen (`cw`) or the other way: the
## two ends of every edge, in order.
func _stage_ring(st: StageState, cw: bool) -> PackedVector2Array:
	var c2: Vector2 = arena.map.to_world(st.center)
	var cells: Array[Vector2i] = st.footprint()
	var edges: Array[Dictionary] = []
	for a: Vector2i in cells:
		var w2: Vector2 = arena.map.to_world(a)
		for i: int in 6:
			if cells.has(a + Hex.DIRECTIONS[i]):
				continue
			var p0: Vector2 = w2 + Hex.corner(i - 1, tuning.hex_size) * GAUGE_GROW
			var p1: Vector2 = w2 + Hex.corner(i, tuning.hex_size) * GAUGE_GROW
			if ((p0 - c2).cross(p1 - c2) > 0.0) != cw:
				var swap_p: Vector2 = p0
				p0 = p1
				p1 = swap_p
			var mid: Vector2 = (p0 + p1) * 0.5 - c2
			var ang: float = atan2(mid.x, -mid.y)
			edges.append({"p0": p0, "p1": p1, "key": fposmod(ang if cw else -ang, TAU)})
	edges.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return JsonUtil.as_float(x["key"]) < JsonUtil.as_float(y["key"]))
	var pts := PackedVector2Array()
	for e: Dictionary in edges:
		var p0: Vector2 = e["p0"]
		var p1: Vector2 = e["p1"]
		pts.append(p0)
		pts.append(p1)
	return pts


## Where the − n + of a stage stand on the screen while the End phase's energy is shared out on the table
## (item 20): just under the stage, on the viewer's side of it.
func _stage_anchor(id: String) -> Vector2:
	var st: StageState = state.stage(id) if state != null else null
	if st == null or not st.placed:
		return Vector2(-4000, -4000)
	var at: Vector3 = arena.hex_center(st.center) + Vector3(0, 0.1, -2.9 if cam.is_flipped() else 2.9)
	if cam.camera.is_position_behind(at):
		return Vector2(-4000, -4000)
	return cam.camera.unproject_position(at)


## What the split being made would put into each stage, lighter, on the stage's edge after what the
## player has there (item 20: on the table the edge says what the window's bar says). Drawn again only
## when the split or the stages change.
func _update_energy_ghost() -> void:
	var pv: Dictionary = hud.energy_preview() if state != null and _current_battle().is_empty() else {}
	var key: String = ""
	if not pv.is_empty():
		key = "%s|%s" % [str(pv["who"]), str(pv["split"])]
		for id: String in JsonUtil.as_strings(pv["stages"]):
			var ks: StageState = state.stage(id)
			if ks != null:
				key += "|%s%s%s" % [id, str(ks.center), str(ks.progress)]
	if key == _energy_ghost_key:
		return
	_energy_ghost_key = key
	_energy_ghosts.clear_surfaces()
	if pv.is_empty():
		return
	var who: int = JsonUtil.as_int(pv["who"])
	var team: int = clampi(state.team_of(who), 0, 1)
	var goal: int = maxi(state.settings.stage_goal, 1)
	var light: Color = Palette.team(team).lightened(0.62)
	var split: Dictionary = pv["split"]
	var any: bool = false
	_energy_ghosts.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _line_mat)
	for id: String in JsonUtil.as_strings(pv["stages"]):
		var st: StageState = state.stage(id)
		var n: int = JsonUtil.as_int(split.get(id, 0))
		if st == null or not st.placed or st.is_claimed() or n <= 0 or engine.glass_holder(state, st) != null:
			continue
		var fx: Dictionary = hud.energy_effect(st, who, n, goal)
		var gain: int = JsonUtil.as_int(fx["fill"]) + JsonUtil.as_int(fx["take"])
		var mine: float = 0.0
		for slot: int in st.progress:
			if clampi(state.team_of(slot), 0, 1) == team:
				mine += float(st.progress[slot])
		var from: float = mine
		var to: float = mine + gain
		# One ring: blue from its start, red from its end.
		var path: PackedVector2Array = _stage_ring(st, false)
		var edges: int = path.size() / 2
		if team == 1:
			from = goal - mine - gain
			to = goal - mine
		var a: float = from / goal * edges
		var b: float = to / goal * edges
		for k: int in edges:
			var lo: float = clampf(a - k, 0.0, 1.0)
			var hi: float = clampf(b - k, 0.0, 1.0)
			if hi - lo < 0.001:
				continue
			var p0: Vector2 = path[k * 2]
			var p1: Vector2 = path[k * 2 + 1]
			var s0: Vector2 = p0.lerp(p1, lo)
			var s1: Vector2 = p0.lerp(p1, hi)
			MeshKit.ribbon(_energy_ghosts, PackedVector3Array([Vector3(s0.x, 0.09, s0.y), Vector3(s1.x, 0.09, s1.y)]), GAUGE_FILL_W, light)
			any = true
	if not any:
		_energy_ghosts.surface_add_vertex(Vector3.ZERO)
		_energy_ghosts.surface_add_vertex(Vector3.ZERO)
		_energy_ghosts.surface_add_vertex(Vector3.ZERO)
	_energy_ghosts.surface_end()


func _gauge_rib(a: Vector2, b: Vector2, y: float, width: float, color: Color) -> void:
	if a.distance_to(b) < 0.005:
		return
	MeshKit.ribbon(_gauges, PackedVector3Array([Vector3(a.x, y, a.y), Vector3(b.x, y, b.y)]), width, color)


## The energy in every open, face-up stage as its edge filling in the teams' colours (Marko
## 2026-11-10, mockups T3 and K2): it shows on the table what the tile under the heroes says, and
## stays readable with heroes standing all over the stage.
## One ring both sides fill from the top, blue to the left and red to the right; the whole ring is the goal, and
## the two never overlap.
## The edge moves to a new amount instead of jumping (in, taken or knocked off). Not drawn while a
## battle is fought: red there means the battle.
func _update_gauges(delta: float) -> void:
	if state == null:
		return
	var on: bool = _current_battle().is_empty()
	var goal: float = float(maxi(state.settings.stage_goal, 1))
	var key: String = "%s|%d" % [str(on), int(goal)]
	var moving: bool = false
	var open: Array[StageState] = []
	for st: StageState in state.stages:
		if not on or not st.placed or not st.revealed or st.is_claimed():
			_gauge_shown.erase(st.id)
			continue
		if _flying_stages.has(st.id):
			key += "|fly:%s" % st.id
			continue
		var want := PackedFloat32Array([0.0, 0.0])
		for slot: int in st.progress:
			want[clampi(state.team_of(slot), 0, 1)] += float(st.progress[slot])
		# A stage seen for the first time (a loaded match, a replay jumping) starts where it is.
		var shown: PackedFloat32Array = _gauge_shown.get(st.id, want)
		# What the glass held is not there before it has gone over.
		if _glass_waits.has(st.id):
			want = shown.duplicate()
		elif _glass_pours.has(st.id):
			want = shown.duplicate()
			_glass_pours[st.id] -= delta
			if _glass_pours[st.id] <= 0.0:
				_glass_pours.erase(st.id)
			moving = true
		for t: int in 2:
			if not is_equal_approx(shown[t], want[t]):
				shown[t] = move_toward(shown[t], want[t], GAUGE_SPEED * delta)
				moving = true
		_gauge_shown[st.id] = shown
		if shown[0] > 0.0 or shown[1] > 0.0:
			open.append(st)
			key += "|%s:%s" % [st.id, str(st.center)]
	if not moving:
		for st: StageState in open:
			key += ":%.2f:%.2f" % [_gauge_shown[st.id][0], _gauge_shown[st.id][1]]
		if key == _gauge_key:
			return
	_gauge_key = "" if moving else key
	_gauges.clear_surfaces()
	if open.is_empty():
		return
	var track := Color(0.05, 0.05, 0.05, 0.9)
	_gauges.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _line_mat)
	for st: StageState in open:
		var shown: PackedFloat32Array = _gauge_shown[st.id]
		var path: PackedVector2Array = _stage_ring(st, false)
		var n: int = path.size() / 2
		var lit_b: float = shown[0] / goal * n
		var lit_r: float = shown[1] / goal * n
		for k: int in n:
			var p0: Vector2 = path[k * 2]
			var p1: Vector2 = path[k * 2 + 1]
			_gauge_rib(p0, p1, 0.05, GAUGE_TRACK_W, track)
			var blue_end: float = clampf(lit_b - k, 0.0, 1.0)
			var red_start: float = maxf(1.0 - clampf(lit_r - (n - 1 - k), 0.0, 1.0), blue_end)
			if blue_end > 0.0:
				_gauge_rib(p0, p0.lerp(p1, blue_end), 0.07, GAUGE_FILL_W, Palette.team(0).lightened(0.15))
			if red_start < 1.0:
				_gauge_rib(p0.lerp(p1, red_start), p1, 0.07, GAUGE_FILL_W, Palette.team(1).lightened(0.15))
	_gauges.surface_end()


## Host: the ball positions go to the guests about 20 times a second of real time while a roll flies. Called from
## the physics step and from every frame: while a kick slows the table down the physics steps come a few times a
## second only, and the guests should still see the balls move.
func _send_balls() -> void:
	if net_role != "host" or not _runner.is_running():
		return
	var now: int = Time.get_ticks_msec()
	if now - _ball_sent_ms < 50:
		return
	_ball_sent_ms = now
	var positions: Dictionary = {}
	for id: String in _bodies:
		var p: Vector3 = _bodies[id].global_position
		positions[id] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
	for id: String in _comp_bodies:
		var q: Vector3 = _comp_bodies[id].global_position
		positions[id] = [snappedf(q.x, 0.01), snappedf(q.y, 0.01), snappedf(q.z, 0.01)]
	if _extra != null:
		var e: Vector3 = _extra.global_position
		positions[_extra.ball_id] = [snappedf(e.x, 0.01), snappedf(e.y, 0.01), snappedf(e.z, 0.01)]
	net_host.send_balls(positions)


func _process(delta: float) -> void:
	_send_balls()
	_fly_cores(delta)
	_show_plates(delta)
	_leap_hold = maxf(_leap_hold - delta, 0.0)
	_run_shows()
	_battle_music()
	_watch_balls(delta)
	_drop_core_tip()
	_follow_ball_pass()
	_update_gauges(delta)
	_update_energy_ghost()
	_ping_tick -= delta
	if _ping_tick <= 0.0 and net_role != "" and _replay == null:
		_ping_tick = 1.0
		_update_ping()
	_update_kick()
	_update_held_core(delta)
	_update_kb_wheel()
	_update_status_arcs()
	if not _net_to.is_empty():
		var k: float = 1.0 - exp(-delta * 18.0)
		for id: String in _net_to:
			if not _bodies.has(id) and _any_ball(id) != null:
				var other: BallBody = _any_ball(id)
				var by: Vector3 = other.global_position.lerp(_net_to[id], k) - other.global_position
				if other == _extra:
					_extra_view.roll(by)
				other.global_position += by
				continue
			if not _bodies.has(id):
				continue
			var b: BallBody = _bodies[id]
			# Through a Zipper on the host: here it is at the other end at once too.
			if _is_jump(b.global_position, _net_to[id]) and not engine.zipper_links(state).is_empty():
				b.global_position = _net_to[id]
				continue
			var step: Vector3 = b.global_position.lerp(_net_to[id], k)
			_views[id].roll(step - b.global_position)
			b.global_position = step
	# A replay and the end screen write their report through BugReporter: typing must not move the table there either
	# (Marko 2026-12-15).
	cam.keys_on = not _menu.visible and _bug_box == null and not BugReporter.is_open() and not hud.board_blocked()
	if _bug_box != null:
		BugReporter.hold = true
	_update_cursor()
	if _sling.is_aiming():
		_sling.update(cam.camera, get_viewport().get_mouse_position(), get_viewport().get_visible_rect().size.y)
	_spend_busy = maxf(0.0, _spend_busy - delta)
	cam.side_arrows = _replay == null and not hud.can_switch_focus()
	_refresh_range()
	_watch_battle_marks()
	_pulse_t += delta
	if _bochet != null:
		_bochet.set_cover(hud.hand_cover())
		_bochet.tick(delta, state, _bodies, _views, _local_clock_left())
		# A KO hole with no announcement to start it (bands off, the KO that ends the match): when the
		# bands of its moment are gone.
		if not _ko_due.is_empty() and not hud.is_announcing():
			_start_ko_holes()
	if not _glass_waits.is_empty() and not hud.is_announcing():
		for id: String in _glass_waits.keys():
			_play_glass(id)
	for id: String in _views:
		_place_view(id)
	for id: String in _comp_tokens:
		if _comp_bodies.has(id) and is_instance_valid(_comp_tokens[id]) and _comp_tokens[id].get_parent() == _comp_bodies[id]:
			var cb: BallBody = _comp_bodies[id]
			_comp_tokens[id].position.y = -cb.radius() + arena.height_at(cb.global_position)
	if net_role == "client" and net_client.replay_stream:
		_keep_replay_clock()
	if _replay != null:
		_run_playback(delta)
		return
	_run_phase_hold(delta)
	# Roll / Stay under the hovered or the picked ball (it follows the camera).
	_update_ball_choice()
	_run_bots(delta)
	_run_auto_pass(delta)
	_run_clock(delta)
	var mull: bool = state.phase == GameState.PHASE_MULLIGAN and not state.player(0).mulligan_done
	if _demo_hand_back and _demo_phases.has(state.phase) and not state.player(0).hand.is_empty() 			and (mull or state.to_act == 0 and not state.round_over and state.pending.is_empty()):
		_demo_hand_back = false
		bots.erase(0)
		hud.local_slots = PackedInt32Array([0])
		hud.refresh()


# --- watching a replay --------------------------------------------------------------

## Plays the match on from the phase shown: every recorded move and throw goes through the rules in its turn
## (ReplaySteps), and the next one comes when the table is done with the last: balls, bands, KOs, cards (Marko
## 2026-12-17: the replay was broken. It jumped from phase to phase every 1.2 s whatever the table still showed, so
## the bar was a turn ahead of it, and a battle's cards were never seen played).
func _run_playback(delta: float) -> void:
	_run_replay_clock()
	if _replay_resync and not _table_moving():
		# What was in the air when the replay jumped has landed where it was going: back to where the state has it.
		_replay_resync = false
		_quiet = true
		_sync()
		_quiet = false
	if not _playing or _replay_rolling or _replay_frozen or _replay_resync:
		return
	if _table_busy():
		_replay_busy_for += delta
		# Nothing on the table takes this long: never stand still for good.
		if _replay_busy_for < REPLAY_BUSY_MOST:
			return
	_play_wait -= delta
	if _play_wait <= 0.0:
		_replay_busy_for = 0.0
		_play_step()


## The next move or throw of the phase shown.
func _play_step() -> void:
	if _steps == null:
		if _frame >= _replay.frame_count() - 1:
			_set_playing(false)
			return
		_steps = ReplaySteps.of(engine, _replay, _frame)
	var kind: String = _steps.next()
	if kind == ReplaySteps.ROLL or kind == ReplaySteps.KNOCKBACK:
		var o: RollOutcome = _steps.roll()
		if _streaming():
			net_host.stream_roll(o)
		var run: int = _replay_run
		_replay_rolling = true
		if kind == ReplaySteps.KNOCKBACK:
			_follow_knockback()
		await _play_roll(o)
		if run != _replay_run or not is_inside_tree():
			return
		_replay_rolling = false
	_play_wait = REPLAY_STEP_WAIT
	if kind == ReplaySteps.MOVE:
		_play_wait = JsonUtil.as_float(REPLAY_MOVE_WAIT.get(_steps.move().type, REPLAY_STEP_WAIT), REPLAY_STEP_WAIT)
	_steps.advance()
	state = _steps.state
	hud.state = state
	if _steps.next().is_empty():
		_steps = null
		_frame = mini(_frame + 1, _replay.frame_count() - 1)
		_play_wait = maxf(_play_wait, REPLAY_PHASE_WAIT)
	if _streaming():
		net_host.stream_state(state)
	# Not "": an empty highlight must still clear the last one (the setup zones stayed lit).
	_range_key = "-"
	_sync()
	_replay_bar.show_frame(_frame, _replay.frame_count(), state.turn, state.phase)
	if state.is_over():
		_set_playing(false)
		_say_replay_end()
	elif _steps == null and _replay_stop >= 0 and _frame > _replay_stop:
		_set_playing(false)


## Who won and why, once the table has shown what decided it; there is no end screen over a replay.
func _say_replay_end() -> void:
	var run: int = _replay_run
	while is_inside_tree() and run == _replay_run and _table_busy():
		await get_tree().process_frame
	if is_inside_tree() and run == _replay_run:
		var words: PackedStringArray = _end_words()
		hud.banner(words[0], Palette.GOLD if state.winner >= 0 else Palette.SURFACE_2, "", words[1], MatchHud.END_HOLD_TIME, "")


## Something is still on its way to where the state has it.
func _table_moving() -> bool:
	return not _sliding.is_empty() or not _walking.is_empty() or not _hopping.is_empty() or not _flying_stages.is_empty()


## The table has not finished showing the last move.
func _table_busy() -> bool:
	if hud.waits_for_answer():
		# The claws wait for the answer (KoHold), and the answer is the next step.
		return false
	return hud.is_announcing() or _spend_busy > 0.0 or not _ko_due.is_empty() or _table_moving() or (_bochet != null and _bochet.busy())


## Shows the start of phase `i` at once, whatever the table was doing.
func _jump_replay(i: int) -> void:
	_freeze_replay(false)
	_replay_run += 1
	_replay_rolling = false
	_launching = false
	_core_field = null
	_steps = null
	_frame = clampi(i, 0, _replay.frame_count() - 1)
	state = _replay.state_at(_frame)
	hud.state = state
	if _streaming():
		net_host.stream_state(state, true)
	_show_at_once()
	_play_wait = REPLAY_PHASE_WAIT
	_replay_bar.show_frame(_frame, _replay.frame_count(), state.turn, state.phase)
	if _frame >= _replay.frame_count() - 1:
		_set_playing(false)


## The table as the state has it, with no animation, and nothing left of what it was showing.
func _show_at_once() -> void:
	hud.forget_shown()
	if _bochet != null:
		# Evil Bochet lets go of every ball (the state says where they are).
		_bochet.reset()
	get_tree().call_group("ghost_cards", "queue_free")
	_ghosts.clear()
	_rounds_fx.clear()
	_rounds_undone.clear()
	_ko_due.clear()
	_walk_due.clear()
	_leap_due.clear()
	_leap_hold = 0.0
	_walks_shown.clear()
	_stage_moves_shown.clear()
	_stage_move_due.clear()
	_gauge_shown.clear()
	_glass_pours.clear()
	_cam_battle_key = ""
	if hud.battle_cam:
		hud.battle_cam = false
		cam.reset_view()
	_range_key = "-"
	_replay_resync = _table_moving()
	_quiet = true
	_sync()
	_quiet = false


## Whether a ball that was at `a` and is at `b` one sample later went through a Zipper (no roll is that fast).
func _is_jump(a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() > tuning.hex_spacing() * 2.5


## Moves every ball of the outcome along its recorded path, all at once: the balls close, roll and take the cores they
## run over, as when they were thrown. Another state (a jump) ends it where it is.
func _play_roll(o: RollOutcome) -> void:
	var run: int = _replay_run
	_launching = true
	hud.rolling = true
	hud.refresh()
	_open_core_field()
	if _core_field != null:
		for t: Dictionary in o.core_touches:
			if t.has("to"):
				_core_field.told[str(t.get("core", ""))] = str(t["to"])
	var balls: Dictionary[String, RollResult] = {}
	# A ball that something set in motion later than the throw starts its path then.
	var waits: Dictionary[String, float] = {}
	var step: float = float(tuning.path_sample_every) / float(Engine.physics_ticks_per_second)
	var longest: int = 0
	for r: RollResult in o.results:
		if r.path.size() < 2 or _any_ball(r.ball_id) == null:
			continue
		balls[r.ball_id] = r
		waits[r.ball_id] = r.start_at / step
		longest = maxi(longest, r.path.size() - 1 + ceili(r.start_at / step))
		if _bodies.has(r.ball_id):
			_bodies[r.ball_id].freeze = true
			_views[r.ball_id].close(true)
		else:
			_any_ball(r.ball_id).freeze = true
			if _extra != null and r.ball_id == _extra.ball_id:
				_lower_extra()
	if not balls.is_empty():
		await get_tree().create_timer(BallView.CLOSE_TIME_FAST + 0.05).timeout
	var at: float = 0.0
	while at < float(longest):
		await get_tree().process_frame
		if run != _replay_run or not is_inside_tree():
			return
		at += get_process_delta_time() / step
		for id: String in balls:
			var path: PackedVector3Array = balls[id].path
			var gone: float = at - waits[id]
			if gone < 0.0:
				continue
			var i: int = mini(int(gone), path.size() - 1)
			var p: Vector3 = path[i]
			# Two points far apart are the two ends of a Zipper: the ball is there at once, it does not slide across.
			if i + 1 < path.size() and not _is_jump(p, path[i + 1]):
				p = p.lerp(path[i + 1], gone - float(i))
			var b: BallBody = _any_ball(id)
			if b == null:
				continue
			if _views.has(id):
				_views[id].roll(p - b.global_position)
			elif b == _extra:
				_extra_view.roll(p - b.global_position)
			b.global_position = p
			if b != _extra:
				_touch_cores(id, p)
			for x: Dictionary in o.blade_touches:
				var lies: Vector3 = arena.hex_center(JsonUtil.as_hex(x.get("hex", null)))
				if str(x.get("ball", "")) == id and Vector2(lies.x - p.x, lies.z - p.z).length() < b.radius() + tuning.blade_reach:
					var hidden: Dictionary = engine.hidden_thing(state, str(x.get("id", "")))
					_show_cut(str(x.get("id", "")), id, str(hidden.get("card", "")), JsonUtil.as_int(hidden.get("dmg", 0)))
			for x: Dictionary in o.glass_hits:
				var on_it: BallBody = _bodies.get(str(x.get("hero", "")))
				if str(x.get("ball", "")) == id and on_it != null \
						and Vector2(on_it.global_position.x - p.x, on_it.global_position.z - p.z).length() < on_it.radius() + b.radius() + 0.12:
					_glass_hit(on_it.ball_id, id)
	if not balls.is_empty():
		await get_tree().create_timer(0.15).timeout
	if run == _replay_run:
		_launching = false
		_core_field = null


## Play and pause. A pause stops the table where it is, a roll or a KO in the middle too (Marko 2026-12-15: it only
## kept the next phase from coming); playing on goes on from there.
func _toggle_play() -> void:
	if _playing:
		_set_playing(false)
		_freeze_replay(true)
		return
	_freeze_replay(false)
	if _steps == null and _frame >= _replay.frame_count() - 1:
		_jump_replay(0)
	_replay_stop = -1
	_set_playing(true)


## Next: from a pause at the start of a phase that phase is played and the replay stops at the next one; while
## something plays (or is paused half way) it goes to the next phase at once.
func _next_phase() -> void:
	if _playing or _steps != null:
		if _replay_stop >= 0:
			_set_playing(false)
		_jump_replay(_frame + 1)
		return
	_freeze_replay(false)
	if _frame >= _replay.frame_count() - 1:
		return
	_set_playing(true)
	_replay_stop = _frame


## Back: to the start of the phase shown, from its start to the one before.
func _previous_phase() -> void:
	if _replay_stop >= 0:
		_set_playing(false)
	_jump_replay(_frame if _steps != null else _frame - 1)


## The table's clock stands still (Engine.time_scale 0): rolls, KOs, bands and sprites. The camera and the buttons
## go on (RealTime).
func _freeze_replay(on: bool) -> void:
	if _replay_frozen == on:
		return
	_replay_frozen = on
	Engine.time_scale = 0.0 if on else _replay_speed
	_stream_clock()


## The speed of the replay is the speed of the table's whole clock: at 4× the bands and the KOs go four times as fast
## too. An effect's own slow motion (below 1) has its moment; when it ends it leaves the clock at 1.
## While a bug report is written over a replay it waits, and goes on when the box closes.
func _run_replay_clock() -> void:
	var writing: bool = BugReporter.is_open()
	if writing and not _replay_frozen:
		_bug_held_replay = true
		_freeze_replay(true)
	elif not writing and _bug_held_replay:
		_bug_held_replay = false
		_freeze_replay(false)
	_keep_replay_clock()


func _keep_replay_clock() -> void:
	if _replay_frozen:
		Engine.time_scale = 0.0
	elif Engine.time_scale >= 1.0:
		Engine.time_scale = _replay_speed


func _set_replay_speed(s: float) -> void:
	_replay_speed = s
	if not _replay_frozen:
		Engine.time_scale = s
	_stream_clock()


## Guests who watch along pause and speed up with the host.
func _stream_clock() -> void:
	if _streaming():
		net_host.stream_speed(0.0 if _replay_frozen else _replay_speed)


func _set_playing(on: bool) -> void:
	_playing = on
	if on:
		_play_wait = 0.0
	_replay_stop = -1
	_replay_bar.set_playing(on)


## Auto-pass (GDD 8): a local player to act with nothing playable is passed for after a fixed
## wait, so the opponent cannot read "no card" off the speed; the Hold key stops it. When nobody
## at all could play (the host and a local match know every hand), the round goes at once. An
## empty roll offer is declined the same way, always after the full wait: every player is asked
## when the balls stop, and the wait is what hides who had something (GDD 8, 2026-10-26).
func _run_auto_pass(delta: float) -> void:
	if not GameSettings.auto_pass() or _replay != null or _menu.visible or _bug_box != null \
			or state.is_over() or _runner.is_running() or _launching or _phase_hold > 0.0 or hud.is_announcing() \
			or state.phase == GameState.PHASE_BATTLE:
		# Battle is never passed for the player (Marko 2026-10-26): it is the big moment.
		_idle_pass = 0.0
		return
	var slot: int = state.to_act
	var offer: bool = not state.pending.is_empty() and str(state.pending[0].get("type", "")) == RulesEngine.DECISION_ROLL_OFFER
	if offer:
		slot = -1
		for local: int in hud.local_slots:
			if not bots.has(local) and MatchHud.empty_offer(hud.own_roll_offer(local)):
				slot = local
				break
	if slot < 0 or not hud.local_slots.has(slot) or bots.has(slot) or Input.is_key_pressed(GameSettings.key("hold")):
		_idle_pass = 0.0
		return
	# What can be played changes only when the state does: worked out once per state.
	var key: String = "%d|%s|%d|%d|%d|%d|%d" % [state.turn, state.phase, state.battle_index, slot,
		state.passed.size(), state.log.size(), state.pending.size()]
	if key != _pass_key:
		_pass_key = key
		_pass_wait = -1.0
		if offer:
			_pass_wait = AUTO_PASS_DELAY
		elif hud.nothing_to_play(slot):
			_pass_wait = AUTO_PASS_DELAY
			# Only when both hands are on this screen: online, a quick pass would tell the guest
			# the host had nothing to play.
			if net_role == "":
				var anyone: bool = false
				for p: PlayerState in state.players:
					var other: int = p.slot
					if other != slot and not p.surrendered and hud.can_play(other):
						anyone = true
				if not anyone:
					_pass_wait = 0.25
	if _pass_wait < 0.0:
		_idle_pass = 0.0
		return
	_idle_pass += delta
	if _idle_pass >= _pass_wait:
		_idle_pass = 0.0
		_pass_key = ""
		_apply(Move.make(Move.PASS, slot))


# --- the move timer -----------------------------------------------------------------------

## The move timer (GDD 8, 2026-10-26): a clock per player the game waits for, restarted
## whenever what is asked of them changes; when it runs out the safe move is made for them
## (MatchClock). The scene keeps the time in a local match and as the host; a guest only
## counts down what the host sent (CLOCK). Bots are never timed. A local pause menu and an
## online pause freeze the clocks; so does a rolling ball.
func _run_clock(delta: float) -> void:
	var limit: int = state.settings.timer_seconds
	if limit <= 0 or _replay != null or state.is_over():
		if not _clocks.is_empty():
			_clocks.clear()
		hud.set_clock(-1, "")
		return
	var frozen: bool = _runner.is_running() or _launching or _phase_hold > 0.0 or hud.holds_play() \
			or (net_role == "host" and net_host.paused) or (net_role == "client" and not hud.net_paused.is_empty()) \
			or (net_role.is_empty() and (_menu.visible or _bug_box != null))
	if net_role != "client":
		var waited: PackedInt32Array = MatchClock.waiting_on(engine, state)
		var changed: bool = false
		for slot: int in _clocks.keys():
			if not waited.has(slot) or bots.has(slot):
				_clocks.erase(slot)
				changed = true
		for slot: int in waited:
			if bots.has(slot):
				continue
			var key: String = MatchClock.wait_key(engine, state, slot)
			if not _clocks.has(slot) or str(_clocks[slot]["key"]) != key:
				_clocks[slot] = {"key": key, "left": float(limit)}
				changed = true
		if changed and net_role == "host":
			net_host.send_clocks(_clock_seconds())
	if not frozen:
		for slot: int in _clocks:
			var c: Dictionary = _clocks[slot]
			c["left"] = JsonUtil.as_float(c["left"]) - delta
			if JsonUtil.as_float(c["left"]) > 0.0 or net_role == "client":
				continue
			# Not again until the wait changes (a refused move must not spin).
			c["left"] = float(limit)
			var hint: Dictionary = {"hero": str(hud.picks.get(slot, "")), "roll": JsonUtil.as_bool(hud.pick_rolls.get(slot, true), true)}
			var m: Move = MatchClock.timeout_move(engine, state, slot, _clock_rng, hint)
			if m != null:
				if hud.local_slots.has(slot):
					_sling.cancel()
					hud.picks.erase(slot)
					hud.pick_rolls.erase(slot)
				hud.toast("%s: time is up" % hud.player_name(slot), Palette.GOLD)
				_apply(m)
				return
	_show_clock()


## Seconds left per slot, whole, for the guests and the HUD.
func _clock_seconds() -> Dictionary:
	var out: Dictionary = {}
	for slot: int in _clocks:
		out[str(slot)] = ceili(JsonUtil.as_float(_clocks[slot]["left"]))
	return out


## A guest hears the host's clocks whenever one restarts and counts down from there.
func _on_net_clocks(clocks: Dictionary) -> void:
	_clocks.clear()
	for key: Variant in clocks:
		_clocks[str(key).to_int()] = {"key": "", "left": JsonUtil.as_float(clocks[key])}


## Your own clock when the game waits for you (the shortest, with two players here), else the
## one the other side is on.
func _show_clock() -> void:
	var mine: int = -1
	var theirs: int = -1
	var who: String = ""
	for slot: int in _clocks:
		var left: int = maxi(0, ceili(JsonUtil.as_float(_clocks[slot]["left"])))
		if hud.local_slots.has(slot) and not bots.has(slot):
			mine = left if mine < 0 else mini(mine, left)
		elif theirs < 0 or left < theirs:
			theirs = left
			who = hud.player_name(slot)
	if mine >= 0:
		hud.set_clock(mine, "")
	else:
		hud.set_clock(theirs, who)


func _run_bots(delta: float) -> void:
	# Bots wait for the bands in the middle too, so the table and the words stay in step.
	if bots.is_empty() or state.is_over() or _runner.is_running() or _launching or _menu.visible or _phase_hold > 0.0 \
			or (net_role.is_empty() and _bug_box != null) \
			or hud.holds_play():
		return
	_bot_wait -= delta
	if _bot_wait > 0.0:
		return
	var positions: Dictionary[String, Vector2] = {}
	for id: String in _bodies:
		var p: Vector3 = _bodies[id].global_position
		positions[id] = Vector2(p.x, p.z)
	for slot: int in bots:
		var m: Move = bots[slot].next_move(engine, state, slot, positions, tuning)
		if m == null:
			continue
		_bot_wait = BOT_DELAY
		_apply(m)
		return


# --- input ------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	# The bug report box takes the keys itself (BugBox._input); the table waits under it.
	if _bug_box != null or BugReporter.is_open():
		return
	var fk := event as InputEventKey
	# F8 while the match is played, the pause menu open or not (Marko 2026-12-13); a replay and the end screen
	# leave it to BugReporter (bug_where, bug_info below).
	if fk != null and fk.pressed and not fk.echo and GameSettings.logical_key(fk.keycode) == KEY_F8 \
			and _replay == null and state != null and not state.is_over():
		_open_bug()
		get_viewport().set_input_as_handled()
		return
	# The end screen is up: only its buttons (the HUD) and the menu key (Marko 2026-11-08).
	if state != null and state.is_over() and _replay == null and not _menu.visible:
		if event is InputEventKey and (event as InputEventKey).pressed and GameSettings.logical_key((event as InputEventKey).keycode) == KEY_ESCAPE:
			_toggle_menu()
		return
	if _menu.visible:
		if event is InputEventKey and (event as InputEventKey).pressed and GameSettings.logical_key((event as InputEventKey).keycode) == KEY_ESCAPE:
			_toggle_menu()
		return
	if _replay != null:
		_replay_input(event)
		return
	if hud.board_blocked():
		# The starting hand is up: only its buttons, Space for KEEP THIS HAND (Marko 2026-11-13) and Esc for the
		# menu (Marko 2026-11-08).
		var bk := event as InputEventKey
		if bk != null and bk.pressed and not bk.echo:
			match GameSettings.logical_key(bk.keycode):
				KEY_ESCAPE:
					_toggle_menu()
				KEY_SPACE:
					var who: int = hud.mulligan_slot()
					if who >= 0 and not hud.is_announcing():
						_apply(Move.make(Move.MULLIGAN, who, {"keep": true}))
		return
	if event is InputEventKey:
		_on_key(event as InputEventKey)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_on_left(mb.pressed)
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and hud.is_targeting():
			hud.cancel_targeting()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not hud.hand_aim.is_empty():
			_leave_hand_aim()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not hud.mine_core.is_empty():
			_pick_mine_core("")
			return
		# A right click on an Assist's figure shows its card big.
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not _sling.is_aiming() and _assist_figs != null:
			var fig_cid: String = _figure_under_mouse()
			if not fig_cid.is_empty():
				hud._toggle_big(fig_cid)
				get_viewport().set_input_as_handled()
				return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and _sling.is_aiming():
			_sling.cancel()
			arena.set_grid_emphasis(false)
			# The ball still to throw lights up again (Marko 2026-11-01: the beam was gone).
			_refresh_target_fx()
			return
		# A walk picked and not confirmed: a right click takes it back.
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not _walk_choice().is_empty() and hud.pick_walks.has(_walk_choice()["slot"]):
			hud.pick_walks.erase(_walk_choice()["slot"])
			_range_key = "-"
			_draw_walk_pick()
			hud.refresh()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and not _setup_item().is_empty():
		var g: Variant = _ground_under_mouse()
		if g != null:
			var gp: Vector3 = g
			_setup_hover = arena.hex_at(gp)
	if event is InputEventMouseMotion and not _hex_choice().is_empty():
		var mg: Variant = _ground_under_mouse()
		var over_hex := Vector2i(9999, 9999)
		if mg != null:
			var mgp: Vector3 = mg
			over_hex = arena.hex_at(mgp)
		if over_hex != _move_hover:
			_move_hover = over_hex
			_draw_move_pick()
	if event is InputEventMouseMotion and not _sling.is_aiming() and not cam.is_dragging():
		_set_hover(_hero_under_mouse(), true)
		hud.figure_tip(_figure_under_mouse() if _hovered.is_empty() else "")
		if state.settings.spent_cores():
			_mine_hover = _core_under_mouse()
			var known: Array[String] = []
			if not _mine_hover.is_empty():
				known = _mines_seen(_mine_hover)
			# A ball under the mouse has its own card; the core beside it keeps quiet unless a mine is known there.
			hud.core_tip(_mine_hover if _hovered.is_empty() or not known.is_empty() else "", known)
		# A stage under the mouse lights its tile under the heroes, as the tile lights the stage
		# (Marko 2026-11-09), face down or not.
		var over: String = _stage_under_mouse()
		if over != hud.table_stage:
			hud.table_stage = over
			hud.refresh()
	# Moving the camera by hand leaves the battle camera (it stays where it was moved to).
	if cam.handle_input(event) and hud.battle_cam:
		hud.battle_cam = false
		hud.refresh()


## While watching only the camera and the replay keys work: Space play / pause, Left / Right
## step, Home view, Esc menu.
func _replay_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		match GameSettings.logical_key((event as InputEventKey).keycode):
			KEY_ESCAPE:
				if not hud.put_away():
					_toggle_menu()
			KEY_SPACE:
				_toggle_play()
			KEY_RIGHT:
				_next_phase()
			KEY_LEFT:
				_previous_phase()
			KEY_HOME:
				cam.reset_view()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			cam.begin_drag(OrbitCamera.Drag.PAN if mb.pressed else OrbitCamera.Drag.NONE)
			if mb.pressed:
				_press_at = get_viewport().get_mouse_position()
			else:
				_close_grave_by_click()
	if event is InputEventMouseMotion and not cam.is_dragging():
		_set_hover(_hero_under_mouse(), true)
	cam.handle_input(event)


func _on_key(k: InputEventKey) -> void:
	if not k.pressed or k.echo:
		return
	match GameSettings.logical_key(k.keycode):
		KEY_ESCAPE:
			if hud.put_away():
				pass
			elif hud.is_targeting():
				hud.cancel_targeting()
			elif not hud.hand_aim.is_empty():
				_leave_hand_aim()
			elif not hud.mine_core.is_empty():
				_pick_mine_core("")
			elif _sling.is_aiming():
				_sling.cancel()
				arena.set_grid_emphasis(false)
				_refresh_target_fx()
			else:
				_toggle_menu()
		KEY_SPACE:
			if state.phase == GameState.PHASE_START:
				# Space confirms the picked hero (it used to send a Pass the engine refused with
				# "select a hero", playtest 2026-10-30).
				hud.confirm_pick()
			elif hud.local_slots.has(state.to_act) and not state.round_over and not hud.is_announcing():
				# Not while a band is on the screen (Marko 2026-11-13: a battle went by unplayed, most likely a
				# Space meant for the BATTLE band): the choice comes when the band has gone.
				_apply(Move.make(Move.PASS, state.to_act))
		KEY_LEFT:
			hud.step_focus(-1)
		KEY_RIGHT:
			hud.step_focus(1)
		KEY_HOME:
			cam.reset_view()
		KEY_B:
			# Beams on or off (Settings → Interface); the rings stay.
			GameSettings.set_value("display", "beams", not GameSettings.beams())
			_refresh_target_fx()
			hud.toast("Beams %s" % ("on" if GameSettings.beams() else "off"), Palette.FG)
		KEY_C:
			_toggle_battle_cam()
		KEY_Y:
			# Evil Bochet's eyes on or off in a match (Marko 2026-11-13; Settings → Keys), kept for the next ones.
			if _bochet != null:
				var on: bool = not GameSettings.effect("bochet_eyes")
				GameSettings.set_value("effects", "bochet_eyes", on)
				_bochet.set_eyes(on)
				hud.toast("Evil Bochet's eyes %s" % ("on" if on else "off"), Palette.FG)
		KEY_T:
			# Words over the table on or off (Marko 2026-11-01).
			GameSettings.set_value("display", "table_text", not GameSettings.table_text())
			_rebuild_tokens()
			hud.toast("Words over the table %s" % ("on" if GameSettings.table_text() else "off"), Palette.FG)
		KEY_G:
			hud.toggle_stage_strips()


func _on_left(pressed: bool) -> void:
	# Kick: while a ball of this screen that may be kicked rolls, holding the button holds the ball.
	if pressed and _try_kick_hold():
		return
	if not pressed and not _kick_id.is_empty() and not _kick_remote:
		_end_kick()
		return
	if pressed:
		# A click on the table puts a PASS offer away (a click on the ball offers it again).
		hud.hide_ball_pass()
		_press_on_empty = false
		_press_at = get_viewport().get_mouse_position()
		if not hud.hand_aim.is_empty():
			_hand_aim_click()
			return
		var item: String = _setup_item()
		if not item.is_empty() and _hero_under_mouse().is_empty():
			_place_at_mouse(item)
			return
		if hud.planting() >= 0:
			var under: String = _core_under_mouse()
			if hud.mine_cores().has(under):
				_pick_mine_core(under)
				return
		var d: Dictionary = _local_decision()
		if str(d.get("type", "")) == RulesEngine.DECISION_RETURN_CORE:
			var g: Variant = _ground_under_mouse()
			if g != null:
				var gp: Vector3 = g
				if engine.core_return_error(state, state.core(str(d.get("core", ""))), arena.hex_at(gp)).is_empty():
					_put_down = str(d.get("core", ""))
				_apply(Move.make(Move.RETURN_CORE, JsonUtil.as_int(d.get("player", 0)),
					{"core": str(d.get("core", "")), "hex": Hex.to_json(arena.hex_at(gp))}))
			return
		if str(d.get("type", "")) == FxRuntime.DECISION_CHOOSE and str(d.get("kind", "")) == "hex":
			var g: Variant = _ground_under_mouse()
			if g != null:
				var gp: Vector3 = g
				var picked: Vector2i = arena.hex_at(gp)
				var lit: Array = JsonUtil.as_array(d.get("options", []))
				if lit.any(func(o: Variant) -> bool: return JsonUtil.as_hex(o) == picked):
					_apply(Move.make(Move.CHOOSE, JsonUtil.as_int(d.get("player", 0)), {"value": Hex.to_json(picked)}))
				else:
					hud.toast("Click one of the yellow hexes", Palette.FG)
			return
		if not hud.hexes_asked().is_empty():
			var gl: Variant = _ground_under_mouse()
			if gl != null:
				var glp: Vector3 = gl
				hud.lay_click(arena.hex_at(glp))
			return
		if not hud.choice_cores.is_empty():
			var g: Variant = _ground_under_mouse()
			if g != null:
				var gp: Vector3 = g
				var at: Vector2i = arena.hex_at(gp)
				for cid: String in hud.choice_cores:
					var c: CoreState = state.core(cid)
					if c != null and c.hex == at:
						_apply(Move.make(Move.CHOOSE, hud.choice_slot, {"value": cid}))
						return
		# Knight Armor (pick W1): a click on a lit hex picks the walk; a ball under the mouse is still the throw.
		var wk: Dictionary = _walk_choice()
		if not wk.is_empty() and _hero_under_mouse().is_empty():
			var gw: Variant = _ground_under_mouse()
			if gw != null:
				var gwp: Vector3 = gw
				var at_w: Vector2i = arena.hex_at(gwp)
				var opts_w: Array[Vector2i] = wk["options"]
				if opts_w.has(at_w):
					hud.pick_walks[wk["slot"]] = at_w
					_range_key = "-"
					_draw_walk_pick()
					hud.refresh()
					return
		# A hidden hero picked in the Start phase: a click on a lit hex says where it comes out (Marko 2026-11-22).
		var ex: Dictionary = _exit_choice()
		if not ex.is_empty():
			var gx: Variant = _ground_under_mouse()
			if gx != null:
				var gxp: Vector3 = gx
				var at_x: Vector2i = arena.hex_at(gxp)
				var exits_x: Array[Vector2i] = ex["exits"]
				if exits_x.has(at_x):
					hud.pick_exits[ex["slot"]] = at_x
					_range_key = "-"
					hud.refresh()
					return
		# A companion a hero of this screen may hide in now (its gold ring): the click is that ability.
		var comp_id: String = _companion_under_mouse()
		if not comp_id.is_empty() and _hide_by_click(comp_id):
			return
		# The knockback wheel (pick B): the usual way answers 0 (away from the winner), the others their direction.
		if not hud.kb_wheel_hero.is_empty() and _kb_hover >= 0:
			_apply(Move.make(Move.CHOOSE, hud.choice_slot, {"value": 0 if _kb_hover == _kb_usual else _kb_hover + 1}))
			return
		var id: String = _hero_under_mouse()
		if hud.is_targeting() and not id.is_empty() and hud.play_target(id):
			return
		if not id.is_empty() and (hud.choice_heroes.has(id) or hud.damage_heroes.has(id)):
			_on_hero_clicked(id)
			return
		if not id.is_empty() and _try_aim(id):
			return
		if not id.is_empty():
			_on_hero_clicked(id)
			return
		_press_on_empty = true
		# Left drag on the table pans, right drag orbits (playtest 2026-10-30: both orbited).
		cam.begin_drag(OrbitCamera.Drag.PAN)
		return
	if _sling.is_aiming():
		_release_aim()
		return
	cam.begin_drag(OrbitCamera.Drag.NONE)
	if _press_on_empty:
		_close_grave_by_click()
	_press_on_empty = false


## A click on the bare table puts an open graveyard away; one that does something, or a drag, leaves it open.
func _close_grave_by_click() -> void:
	if _press_at.distance_to(get_viewport().get_mouse_position()) < 8.0:
		hud.close_graveyard()


## Starts aiming when `id` is a local player's activated hero that still has to aim.
func _try_aim(id: String) -> bool:
	if state.phase != GameState.PHASE_ROLL or state.awaiting_roll or _runner.is_running() or _launching:
		return false
	var h: HeroState = state.hero(id)
	if h == null or not hud.local_slots.has(h.owner) or state.active.get(h.owner, "") != id:
		return false
	if not engine.must_aim(state, h.owner):
		return false
	var thrown: BallBody = _extra if _extra != null else _bodies[id]
	_sling.start(thrown, _zipper_exit_of(thrown))
	_refresh_target_fx()
	arena.set_grid_emphasis(true)
	return true


## Where a ball standing on a Zipper comes out when thrown (the same spot on the other Zipper), or null.
func _zipper_exit_of(b: BallBody) -> Variant:
	if world == null or not world.on_zipper(b.global_position):
		return null
	var here: Vector2i = arena.hex_at(b.global_position)
	return b.global_position - arena.hex_center(here) + arena.hex_center(world.zippers[here])


func _release_aim() -> void:
	var ball: BallBody = _sling.ball
	var throw: bool = _sling.is_throw()
	var dir: Vector3 = _sling.dir
	var power: float = _sling.power
	_sling.cancel()
	arena.set_grid_emphasis(false)
	if ball == null or not throw:
		_refresh_target_fx()
		return
	var h: HeroState = state.hero(str(state.extra_ball.get("hero", "")) if ball == _extra else ball.ball_id)
	# A throw instead of the walk picked (pick W1): the walk is gone.
	hud.pick_walks.erase(h.owner)
	hud.pick_leaps.erase(h.owner)
	_draw_walk_pick()
	_apply(Move.make(Move.AIM, h.owner, {"dir": [dir.x, dir.z], "power": power}))


func _on_hero_clicked(id: String) -> void:
	# A card waits for a hero: clicking one it can go on plays it.
	if hud.is_targeting():
		hud.play_target(id)
		return
	# A card effect waits for a hero: a lit one answers it.
	if hud.choice_heroes.has(id):
		_apply(Move.make(Move.CHOOSE, hud.choice_slot, {"value": id}))
		return
	# A lost battle's DMG: a lit hero is picked to take it (CONFIRM in the dialog sends it).
	if hud.damage_heroes.has(id):
		hud.pick_damage_hero(id)
		return
	var h: HeroState = state.hero(id)
	if h == null:
		return
	# Bochet's hand asks for a ball: its hero's panel will do too.
	if not hud.hand_aim.is_empty():
		if JsonUtil.as_dict(hud.hand_aim["options"]).has(id):
			hud.hand_aim["target"] = id
			hud.refresh()
			hud.focus_changed.emit()
		return
	# Several of this player's heroes in the battle: the one clicked is the one to act with.
	if hud.set_focus(id):
		return
	if state.phase == GameState.PHASE_START and hud.local_slots.has(h.owner) and not state.active.has(h.owner):
		# A click only chooses (another click changes it); CONFIRM locks it in.
		var can: bool = false
		for x: HeroState in engine.selectable_heroes(state, h.owner):
			can = can or x.id == id
		if can:
			hud.picks[h.owner] = id
			hud.refresh()
			_refresh_target_fx()
		elif h.tie_turns > 0:
			hud.toast("%s is locked in a tied battle and fights it again this turn." % hud.hero_name(h))
		return
	# The auto-pass is about to move the phase on (nothing to play): a click on a ball neither offers
	# PASS nor zooms in on it (Marko 2026-11-09). With something to play both stay.
	for slot: int in hud.local_slots:
		if _auto_passing(slot):
			return
	# Preroll, your move: a click on your activated ball offers PASS under it (Marko 2026-11-06).
	if state.phase == GameState.PHASE_PREROLL and str(state.active.get(h.owner, "")) == id and hud.can_pass(h.owner) and _bodies.has(id):
		_ball_pass_id = id
		hud.offer_ball_pass(h.owner, _ball_pass_at(id))
		return
	if h.is_on_map():
		cam.focus(arena.hex_center(h.hex), 14.0)


## Where the PASS offered under a ball goes on the screen: just under the ball.
func _ball_pass_at(id: String) -> Vector2:
	return cam.camera.unproject_position(_bodies[id].global_position) + Vector2(0, 34)


## The PASS under a ball stays under it as the camera moves (Marko 2026-11-13: it was placed once, so a camera
## that moved after the click left it in the middle of the table), and goes when its ball is off the screen.
func _follow_ball_pass() -> void:
	if not hud.ball_pass_shown() or not _bodies.has(_ball_pass_id):
		return
	var at: Vector3 = _bodies[_ball_pass_id].global_position
	var screen: Rect2 = get_viewport().get_visible_rect()
	var p: Vector2 = _ball_pass_at(_ball_pass_id)
	if cam.camera.is_position_behind(at) or not screen.grow(-20.0).has_point(p):
		hud.hide_ball_pass()
		return
	hud.move_ball_pass(p)


## True while the auto-pass is about to pass for this player: its move in a card round, nothing to play.
func _auto_passing(slot: int) -> bool:
	return GameSettings.auto_pass() and _replay == null and not bots.has(slot) \
			and state.phase != GameState.PHASE_BATTLE and hud.nothing_to_play(slot)


## The placed stage under the mouse, or "".
func _stage_under_mouse() -> String:
	var g: Variant = _ground_under_mouse()
	if g == null or state == null:
		return ""
	var gp: Vector3 = g
	var cell: Vector2i = arena.hex_at(gp)
	for st: StageState in state.stages:
		if st.placed and st.footprint().has(cell):
			return st.id
	return ""


## Hover from the table or from a hero panel expands the panel and lights the ball and its range.
func _set_hover(id: String, refresh_hud: bool) -> void:
	if id == _hovered:
		return
	_hovered = id
	_refresh_battle_fx()
	_update_ball_choice()
	if hud.is_targeting() or not hud.choice_heroes.is_empty() or not hud.damage_heroes.is_empty():
		_refresh_target_fx()
	for hid: String in _views:
		_views[hid].set_glow(hid == id)
	if refresh_hud:
		hud.hover_hero = id
		hud.refresh()


func _hero_under_mouse() -> String:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var from: Vector3 = cam.camera.project_ray_origin(mouse)
	var to: Vector3 = from + cam.camera.project_ray_normal(mouse) * 500.0
	var q := PhysicsRayQueryParameters3D.create(from, to, BallBody.LAYER_BALLS)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ""
	var obj: Object = hit.get("collider")
	if obj is BallBody and obj == _extra:
		return str(state.extra_ball.get("hero", ""))
	if obj is BallBody and not (obj as BallBody).ball_id.begins_with(CompanionState.id_for(0).get_slice(":", 0)):
		return (obj as BallBody).ball_id
	# The picture of a hero hidden in a companion stands for that hero (click: activate it, Marko 2026-11-21).
	var inside: String = _hidden_icon_under_mouse()
	if not inside.is_empty():
		return inside
	return ""


## The status icons over the heads (Marko 2026-12-01, picked: an arc right over the head, only for the hero under
## the mouse and the chosen ones, the one picked in the Start phase and each activated one).
func _update_status_arcs() -> void:
	if _status_arc == null or state == null:
		return
	var want: PackedStringArray = PackedStringArray()
	if not _hovered.is_empty():
		want.append(_hovered)
	for id: Variant in hud.picks.values():
		if not want.has(str(id)):
			want.append(str(id))
	for slot: Variant in state.active:
		var aid: String = str(state.active[slot])
		if not want.has(aid):
			want.append(aid)
	# While a battle is fought its heroes show theirs too: a hero at half HP for Galdandy is what the fight is about.
	if state.phase == GameState.PHASE_BATTLE and state.battle_index >= 0 and state.battle_index < state.battles.size():
		for bid: String in JsonUtil.as_strings(state.battles[state.battle_index].get("heroes", [])):
			if not want.has(bid) and not hud.half_hp_card(state.hero(bid)).is_empty():
				want.append(bid)
	var list: Array = []
	for id: String in want:
		var h: HeroState = state.hero(id)
		if h == null or not _views.has(id) or not _bodies.has(id) or not _bodies[id].visible or h.is_ko():
			continue
		# The core over a hero on its last stand says that by itself, right where its icon would be.
		var items: Array[Array] = hud.lasting_effects(h).filter(func(it: Array) -> bool: return not it[3] in ["last_stand", "tally"])
		if items.is_empty():
			continue
		var v: BallView = _views[id]
		var eye: Sprite3D = _aim_eyes.get(id)
		var ring: bool = eye != null and eye.visible and not v.is_open()
		var top: Vector3 = eye.global_position if ring else v.head_top()
		if cam.camera.is_position_behind(top):
			continue
		var at: Vector2 = cam.camera.unproject_position(top)
		list.append([at, items, ring])
	_status_arc.show_arcs(list)


## The card of the Assist figure under the mouse, or "".
func _figure_under_mouse() -> String:
	if _assist_figs == null:
		return ""
	var mouse: Vector2 = get_viewport().get_mouse_position()
	return _assist_figs.card_at(cam.camera.project_ray_origin(mouse), cam.camera.project_ray_normal(mouse))


func _ground_under_mouse() -> Variant:
	var mouse: Vector2 = hud.demo_mouse if hud.demo_mouse.x >= 0.0 else get_viewport().get_mouse_position()
	return Plane(Vector3.UP, 0.0).intersects_ray(cam.camera.project_ray_origin(mouse), cam.camera.project_ray_normal(mouse))


# --- screenshot helpers (tools/screenshot.gd --call=...) ------------------------

## Lets the bots play both sides for a few seconds of turns.
func demo_autoplay() -> void:
	_demo = true
	for p: PlayerState in state.players:
		if not bots.has(p.slot):
			bots[p.slot] = Bot.new(p.slot + 7, Bot.Level.HARD)
	hud.local_slots = PackedInt32Array()


## Presses CONFIRM in the energy split box (after demo_energy): the move goes through the engine.
func demo_energy_confirm() -> void:
	for c: Node in hud._dialog_box.get_children():
		if c is Button and (c as Button).theme_type_variation == &"Gold":
			(c as Button).pressed.emit()
			return
	push_error("no CONFIRM button in the energy box")


## Makes the next local move as if clicked (an Easy bot decides). At the aim it only draws the
## slingshot on the activated hero and stops, so a screenshot shows the aim.
func demo_step() -> void:
	_demo = true
	for slot: int in hud.local_slots:
		var helper := Bot.new(slot + 3)
		var positions: Dictionary[String, Vector2] = {}
		for id: String in _bodies:
			positions[id] = Vector2(_bodies[id].global_position.x, _bodies[id].global_position.z)
		var m: Move = helper.next_move(engine, state, slot, positions, tuning)
		if m == null:
			continue
		if m.type == Move.AIM:
			var h: HeroState = state.active_hero(slot)
			var dir: Array = JsonUtil.as_array(m.data.get("dir", []))
			_sling.start(_bodies[h.id], _zipper_exit_of(_bodies[h.id]))
			_sling.power = JsonUtil.as_float(m.data.get("power", 0.7))
			_sling.dir = Vector3(JsonUtil.as_float(dir[0]), 0, JsonUtil.as_float(dir[1]))
			_sling.pull = -_sling.dir * 3.0
			_sling.draw()
			arena.set_grid_emphasis(true)
			set_process(false)
			return
		_apply(m)
		return


## Prints the state as JSON (for tools and debugging).
func debug_dump() -> void:
	print("turn=%d phase=%s pending=%d over=%s result=%s winner=%d" % [state.turn, state.phase,
		state.pending.size(), state.is_over(), state.result, state.winner])
	for h: HeroState in state.heroes:
		print("  %-14s zone=%-5s hex=%s hp=%d cores=%d" % [h.id, h.zone, h.hex, h.hp, h.cores.size()])
	for i: int in range(maxi(0, state.log.size() - 12), state.log.size()):
		print("  log: ", JSON.stringify(state.log[i]))


## Screenshot helpers for the hit / knockback / KO animations. They change the drawn state
## directly (not through the engine), so use them only in a throwaway match.
func demo_fx_place() -> void:
	_demo = true
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	var spots: Array[Vector2i] = [mid, mid + Vector2i(2, 0), mid + Vector2i(-1, 2), mid + Vector2i(1, -2)]
	for i: int in mini(spots.size(), state.heroes.size()):
		state.heroes[i].zone = HeroState.ZONE_MAP
		state.heroes[i].hex = spots[i]
	_sync()
	cam.focus(arena.hex_center(mid), 11.0)


## Screenshot helper: every hero on the map and a heal asking player 1 for one of its heroes
## (two may take it: lit; the rest half see-through).
func demo_choose_hero() -> void:
	_demo = true
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	var spots: Array[Vector2i] = [mid + Vector2i(-2, 1), mid + Vector2i(0, 2), mid + Vector2i(-3, -1),
		mid + Vector2i(2, -1), mid + Vector2i(1, -3), mid + Vector2i(3, 1)]
	for i: int in mini(spots.size(), state.heroes.size()):
		state.heroes[i].zone = HeroState.ZONE_MAP
		state.heroes[i].hex = spots[i]
	state.turn = 3
	state.phase = GameState.PHASE_PREROLL
	var mine := PackedStringArray()
	for h: HeroState in state.heroes:
		if h.owner == 0 and mine.size() < 2:
			mine.append(h.id)
	state.pending.append({"type": FxRuntime.DECISION_CHOOSE, "player": 0, "kind": "hero", "options": Array(mine),
		"prompt": "Choose a hero to heal", "resume": {"ctx": {}}})
	hud.local_slots = PackedInt32Array([0])
	_sync()
	cam.focus(arena.hex_center(mid), 13.0)


## Screenshot helper: a Reveal a Core asking player 1 for one of two cores on the field.
func demo_choose_core() -> void:
	demo_choose_hero()
	state.pending.clear()
	var ids: Array = []
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	var spots: Array[Vector2i] = [mid + Vector2i(1, 0), mid + Vector2i(-1, -2)]
	for c: CoreState in state.cores:
		if ids.size() >= spots.size():
			break
		c.place = CoreState.ON_FIELD
		c.hex = spots[ids.size()]
		ids.append(c.id)
	state.pending.append({"type": FxRuntime.DECISION_CHOOSE, "player": 0, "kind": "core", "options": ids,
		"prompt": "Choose a core", "resume": {"ctx": {}}})
	_sync()


## Screenshot helper: a Discard asking player 1 for a card from a hand of five (three may go).
## DQ1 (2026-11-23): an Equipment handed to another hero asks who takes it (the window above the hand).
func demo_dq1_wearer() -> void:
	demo_choose_hero()
	_demo = true
	# The window waits for its answer; the auto-pass would have passed the turn under it (a demo card nobody can play).
	GameSettings.in_memory = true
	GameSettings._config().set_value("display", "auto_pass", false)
	state.pending.clear()
	state.to_act = 0
	var mine: Array[HeroState] = state.heroes_of(0)
	var cid: String = state.player(0).hand[0] if not state.player(0).hand.is_empty() else ""
	for c: CardDef in engine.catalog.of_type("Equipment"):
		cid = c.id
		break
	_sync()
	hud.refresh()
	state.player(0).hand.append(cid)
	var q: Dictionary = {"key": "wearer", "options": [mine[1].id, mine[2].id], "kind": "hero", "prompt": "Who takes it"}
	hud.ask_play(0, {"card": cid}, q, func(with: Dictionary) -> void: print("demo wearer: ", with))


## DQ1 (2026-11-23): cards picked from the graveyard come as buttons, not from the hand.
func demo_dq1_grave_pick() -> void:
	demo_choose_hero()
	state.pending.clear()
	var p: PlayerState = state.player(0)
	for i: int in 3:
		if not p.deck.is_empty():
			p.graveyard.append(p.deck[0])
			p.deck.remove_at(0)
	state.pending.append({"type": FxRuntime.DECISION_CHOOSE, "player": 0, "kind": "card", "options": Array(p.graveyard.slice(0, 3)),
		"prompt": "Which card goes on the bottom of your deck", "resume": {"ctx": {}}})
	_sync()


## A look at the deck (Marko 2026-12-16): a search with and without a card to take, and the top card alone. The
## card's own effect asks, so an answer goes through as in a match.
func _demo_look(cards: Array, source: String) -> void:
	_demo = true
	var p: PlayerState = state.player(0)
	p.deck = PackedStringArray(cards + Array(p.deck).slice(0, 20))
	hud.local_slots = PackedInt32Array([0])
	state.to_act = 0
	state.pending = []
	state.phase = GameState.PHASE_PREROLL if cards.size() > 1 else GameState.PHASE_START
	for e: FxEffect in engine.catalog.get_card(source).effects:
		var err: String = engine.fx.run(state, {"player": 0, "hero": state.heroes_of(0)[0].id, "card": source, "stage": ""}, e)
		if not err.is_empty():
			push_warning("look: " + err)
	_sync()


func demo_search() -> void:
	_demo_look(["DQ1-045", "DQ2-038", "DQ1-050", "DQ2-031", "DQ1-040"], "DQ2-039")


func demo_search_none() -> void:
	_demo_look(["DQ1-045", "DQ1-052", "DQ1-050", "DQ1-055", "DQ1-040"], "DQ2-039")


func demo_scry() -> void:
	_demo_look(["DQ2-038"], "DQ2-056")


func demo_scry_evolution() -> void:
	_demo_look(["DQ2-031"], "DQ2-056")


func demo_choose_card() -> void:
	demo_choose_hero()
	state.pending.clear()
	var p: PlayerState = state.player(0)
	while p.hand.size() < 5 and not p.deck.is_empty():
		p.hand.append(p.deck[0])
		p.deck.remove_at(0)
	state.pending.append({"type": FxRuntime.DECISION_CHOOSE, "player": 0, "kind": "card", "options": Array(p.hand.slice(0, 3)),
		"prompt": "Discard a card", "resume": {"ctx": {}}})
	_sync()


## Screenshot helper: a hero's own ability asks for a card from the hand, so the line under the question names the
## hero and the ability (the first hero of player 1 whose card names one).
func demo_ability_asks() -> void:
	demo_choose_card()
	for h: HeroState in state.heroes_of(0):
		var card: CardDef = engine.catalog.get_card(h.card_id)
		for e: FxEffect in (card.effects if card != null else []):
			if e.when != "PASSIVE" and not card.ability_name(0).is_empty():
				state.pending[0]["prompt"] = "Put a card on the bottom of your deck"
				state.pending[0]["resume"] = {"ctx": {"player": 0, "hero": h.id, "card": card.id, "stage": ""}, "fx": e.line}
				_sync()
				return


## Screenshot helper: a hero's ability answers a played card, with the real cards when the catalog has them (Avan and
## an Avan Style card): the tag out of his panel names the ability, the question it asks names it too, and the log
## has its line. `demo_ability_fires_theirs` is the same on the other side (the tag goes left).
func demo_ability_fires() -> void:
	_demo_ability(0)


func demo_ability_fires_theirs() -> void:
	_demo_ability(1)


func _demo_ability(slot: int) -> void:
	demo_choose_hero()
	state.pending.clear()
	var hero_card: CardDef = engine.catalog.get_card("DQ1-002")
	var played: CardDef = engine.catalog.get_card("DQ1-021")
	var mine: Array[HeroState] = state.heroes_of(slot)
	if hero_card == null or played == null or mine.is_empty():
		return
	# One Avan on the table: the one the random deck brought, else the first hero becomes him.
	var avan: HeroState = mine[0]
	for h: HeroState in mine:
		if h.card_id == hero_card.id:
			avan = h
	avan.card_id = hero_card.id
	var p: PlayerState = state.player(slot)
	while p.hand.size() < 3 and not p.deck.is_empty():
		p.hand.append(p.deck[0])
		p.deck.remove_at(0)
	state.event("action", {"player": slot, "hero": avan.id, "card": played.id})
	engine.fx.on_card_played(state, slot, played, avan, {})
	_sync()


## Screenshot helper: player 1's first hero grows to WT 4 with a friend and an opponent's hero right beside it (an
## Evolution made up for the demo, as no card has that weight yet): the two are knocked back out of its seven hexes.
## Three steps, some 200 frames apart: `demo_grow_setup` (or `demo_grow_edge_setup`: the opponent's hero stands on
## the last hex of the table), `demo_grow` plays the card, `demo_grow_report` prints where everyone stands.
func demo_grow_edge_setup() -> void:
	demo_grow_setup()
	var h: HeroState = state.heroes_of(0)[0]
	var friend: HeroState = state.heroes_of(0)[1]
	var foe: HeroState = state.heroes_of(1)[0]
	# One hex in from the side edge: its seven hexes are on the table, the hex beyond its ring is not.
	for a: Vector2i in arena.map.cells():
		for d: int in 6:
			if engine._ring_on_table(state, a) and not state.map().contains(a + Hex.DIRECTIONS[d] * 2) 					and state.is_free(a, true, h) and Hex.axial_to_offset(a).y == Hex.axial_to_offset(h.hex).y:
				h.hex = a
				foe.hex = a + Hex.DIRECTIONS[d]
				friend.hex = a + Hex.DIRECTIONS[posmod(d + 3, 6)]
				_sync()
				cam.focus(arena.hex_center(a), 13.0)
				return


func demo_grow_setup() -> void:
	demo_choose_hero()
	state.pending.clear()
	var h: HeroState = state.heroes_of(0)[0]
	var friend: HeroState = state.heroes_of(0)[1]
	var foe: HeroState = state.heroes_of(1)[0]
	var card: CardDef = engine.catalog.get_card(h.card_id)
	engine.catalog.cards["DEMO-GIANT"] = CardDef.from_card({"id": "DEMO-GIANT", "name": card.name + ", Giant", "type": "Evolution", "evo": 1,
		"hero": card.name, "wt": 4, "cost": 0, "color": card.color, "stats": {"hp": 12, "dmg": 3, "pwr": 3000, "rng": 2, "kb": 2}, "text": ""})
	friend.hex = h.hex + Hex.DIRECTIONS[0]
	foe.hex = h.hex + Hex.DIRECTIONS[3]
	state.active = {0: h.id, 1: foe.id}
	state.to_act = 0
	_sync()


## Between demo_grow_setup and demo_grow: a companion (Coco Jumbo, its Assist in play) stands in the ring too.
func demo_grow_companion() -> void:
	var h: HeroState = state.heroes_of(0)[0]
	var id: String = _demo_companion_card()
	state.player(0).assists.append(id)
	engine.place_companion(state, 0, id, h.hex + Hex.DIRECTIONS[1])
	_sync()


## The second step, once the two have hopped to their hexes (some 90 frames after demo_grow_setup).
func demo_grow() -> void:
	var h: HeroState = state.heroes_of(0)[0]
	var friend: HeroState = state.heroes_of(0)[1]
	var foe: HeroState = state.heroes_of(1)[0]
	print("demo grow before: %s %s wt %d | %s %s | %s %s" % [h.id, h.hex, engine.weight(h), friend.id, friend.hex, foe.id, foe.hex])
	state.pending.clear()
	state.phase = GameState.PHASE_PREROLL
	state.active = {0: h.id, 1: foe.id}
	state.to_act = 0
	state.player(0).hand.append("DEMO-GIANT")
	var err: String = engine.apply(state, Move.make(Move.PLAY_CARD, 0, {"card": "DEMO-GIANT", "hero": h.id}))
	print("demo grow played: '%s' knockbacks %s" % [err, str(state.pending_knockbacks)])
	_sync()


func demo_grow_report() -> void:
	var h: HeroState = state.heroes_of(0)[0]
	var friend: HeroState = state.heroes_of(0)[1]
	var foe: HeroState = state.heroes_of(1)[0]
	print("demo grow after: %s %s wt %d big %s body wt %d | %s %s zone %s | %s %s zone %s | waiting %d" % [h.id, h.hex, engine.weight(h), h.big,
		_bodies[h.id].wt, friend.id, friend.hex, friend.zone, foe.id, foe.hex, foe.zone, state.pending_knockbacks.size()])
	for c: CompanionState in state.companions:
		print("   companion %s at %s, %d from the grown hero" % [c.id, c.hex, Hex.distance(c.hex, h.hex)])
	if state.companions.is_empty():
		print("   no companion on the table")
	for e: Dictionary in state.log.slice(-8):
		print("   ", e.get("type"), " ", e.get("hero", ""), " ", e.get("to", e.get("hex", "")), " ", e.get("by", ""))


## Screenshot helper: every stage placed (first legal hex), player 1 about to place a core.
func demo_setup_cores() -> void:
	_demo = true
	var guard: int = 0
	while state.phase == GameState.PHASE_SETUP_STAGES and guard < 20:
		guard += 1
		var who: int = state.setup_turn
		var st: StageState = state.stage(MatchHud.setup_items(state, who)[0])
		for a: Vector2i in arena.map.cells():
			if engine.stage_placement_error(state, st, a).is_empty():
				engine.apply(state, Move.make(Move.PLACE_STAGE, who, {"stage": st.id, "hex": Hex.to_json(a)}))
				break
	# Player 1 places first in the core phase too.
	while state.phase == GameState.PHASE_SETUP_CORES and state.setup_turn != 0 and guard < 40:
		guard += 1
		var c: CoreState = state.core(MatchHud.setup_items(state, state.setup_turn)[0])
		for a: Vector2i in arena.map.cells():
			if engine.core_placement_error(state, c, a).is_empty():
				engine.apply(state, Move.make(Move.PLACE_CORE, state.setup_turn, {"core": c.id, "hex": Hex.to_json(a)}))
				break
	_sync()

## Screenshot helper: spent cores as they lie on the table, player 1's six kinds of mine under six of them, a special
## core open and one in its crystal.
func demo_spent_cores() -> void:
	_demo = true
	hud.local_slots = PackedInt32Array([0])
	state.settings.core_rules = MatchSettings.CORES_SPENT
	for h: HeroState in state.heroes:
		h.cores.clear()
	state.cores.clear()
	state.mines.clear()
	engine._lay_cores(state)
	for i: int in MatchSettings.MINE_KINDS.size():
		state.mines.append({"id": "mine:d%d" % i, "owner": 0, "kind": MatchSettings.MINE_KINDS[i], "core": state.cores[i].id})
	for i: int in 2:
		var c := CoreState.new()
		c.id = "core:s%d" % i
		c.kind = MatchSettings.BOCHET_KINDS[i + 1]
		c.owner = -1
		c.place = CoreState.ON_FIELD
		c.face_up = true
		c.locked = i == 1
		c.hex = Hex.offset_to_axial(9 + i * 5, 11)
		state.cores.append(c)
	state.phase = GameState.PHASE_START
	_sync()
	hud.refresh()


## Screenshot helper: spent cores in a battle: three heroes of player 1 against two, all with cores, an Equipment on
## the first, seven cards in the hand.
func demo_core_battle() -> void:
	demo_spent_cores()
	var mine: Array[HeroState] = state.heroes_of(0)
	var theirs: Array[HeroState] = state.heroes_of(1)
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	var ids := PackedStringArray()
	var spots: Array[Vector2i] = [Vector2i(-2, 0), Vector2i(0, 2), Vector2i(-3, 3), Vector2i(2, -1), Vector2i(3, 1)]
	for i: int in 5:
		var h: HeroState = mine[i] if i < 3 else theirs[i - 3]
		h.zone = HeroState.ZONE_MAP
		h.hex = mid + spots[i]
		ids.append(h.id)
		for k: int in (1 if i == 2 else 2):
			var c := CoreState.new()
			c.id = "core:b%d%d" % [i, k]
			c.kind = [["pwr", "en"], ["dmg", "kb"], ["wave"], ["dmg", "pwr"], ["kb", "en"]][i][k]
			c.owner = -1
			c.place = CoreState.ON_HERO
			c.holder = h.id
			c.face_up = true
			state.cores.append(c)
			h.cores.append(c.id)
	for card: CardDef in db.catalog.of_type("Equipment"):
		if mine[0].equipment.is_empty() or (mine[1].equipment.size() < 2 and db.thumb(card.id) != null):
			(mine[0] if mine[0].equipment.is_empty() else mine[1]).equipment.append(card.id)
	demo_core_hand_of(7)
	state.turn = 3
	state.active = {0: mine[0].id, 1: theirs[0].id}
	state.phase = GameState.PHASE_BATTLE
	state.to_act = 0
	state.pending.clear()
	state.battles = [{"heroes": ids, "resolved": false, "winner_team": -1, "tie": false}]
	state.battle_index = 0
	_range_key = "-"
	_sync()


## Screenshot helper: a battle of `mine` heroes against `theirs` is decided. `who`: the winner (0 or 1), 2 a tie, 3 the
## second tie. `far`: nobody is in reach. `each`: cores on every loser, the kinds in turn.
func demo_fight(mine: int, theirs: int, who: int, far: bool = false, each: int = 0) -> void:
	demo_spent_cores()
	hud.local_slots = PackedInt32Array([0])
	state.mines.clear()
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	var ids := PackedStringArray()
	var spots: Array[Vector2i] = [Vector2i(-1, 1), Vector2i(-2, 0), Vector2i(-1, 2), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, 1)]
	var kinds: Array[String] = ["kb", "giant", "dmg", "pwr", "en", "dmg"]
	for side: int in 2:
		var own: Array[HeroState] = state.heroes_of(side)
		for i: int in (mine if side == 0 else theirs):
			var h: HeroState = own[i]
			h.zone = HeroState.ZONE_MAP
			h.hex = mid + spots[side * 3 + i] + (Vector2i(5, -3) if far and side == 1 else Vector2i.ZERO)
			h.tie_turns = 1 if who == 3 else 0
			ids.append(h.id)
			h.cores = PackedStringArray()
			for k: int in (each if side != who else 0):
				var c := CoreState.new()
				c.id = "core:f%d%d" % [i, k]
				c.kind = kinds[(i * each + k) % kinds.size()]
				c.owner = -1
				c.place = CoreState.ON_HERO
				c.holder = h.id
				c.face_up = true
				state.cores.append(c)
				h.cores.append(c.id)
	state.turn = 4
	state.active = {0: state.heroes_of(0)[0].id, 1: state.heroes_of(1)[0].id}
	state.phase = GameState.PHASE_BATTLE
	state.to_act = 0
	state.pending.clear()
	state.battles = [{"heroes": ids, "resolved": false, "winner_team": -1, "tie": false}]
	state.battle_index = 0
	var power: Array[int] = [0, 0]
	for h: HeroState in state.heroes:
		if ids.has(h.id):
			power[h.owner] += engine.stat(state, h, "pwr")
	var want: Array[int] = [2000 if who == 0 else 0, 2000 if who == 1 else 0]
	for side: int in 2:
		var need: int = maxi(0, power[1 - side] + want[side] - power[side]) if side == who or who > 1 else 0
		state.heroes_of(side)[0].turn_bonus["pwr"] = need
	_range_key = "-"
	_sync()
	hud.battle_cam = true


func demo_fight_go() -> void:
	engine._resolve_battle(state, 0)
	_sync()


## Screenshot helper: `n` cards in player 1's hand.
func demo_core_hand_of(n: int) -> void:
	var p: PlayerState = state.player(0)
	p.energy = 5
	p.hand = PackedStringArray()
	var all: Array[CardDef] = db.catalog.of_type("Action")
	for i: int in n:
		p.hand.append(all[(i * 7 + 3) % all.size()].id)
	hud.refresh()


## Screenshot helper: a full hand.
func demo_core_full_hand() -> void:
	demo_core_hand_of(18)


## Screenshot helper: the same heroes in Postroll, the first one active with a special core and an Equipment to use.
func demo_core_postroll() -> void:
	demo_core_battle()
	state.battles.clear()
	state.battle_index = -1
	state.phase = GameState.PHASE_POSTROLL
	var h: HeroState = state.heroes_of(0)[0]
	state.core("core:b01").kind = "hand"
	h.equipment = PackedStringArray()
	for card: CardDef in db.catalog.of_type("Equipment"):
		if card.effects.any(func(e: FxEffect) -> bool: return e.optional and e.when == "POSTROLL" and e.has_verb("PAY")):
			h.equipment.append(card.id)
			break
	_sync()


## Screenshot helper: the cores lie, player 1 plants its first mine.
func demo_plant() -> void:
	demo_spent_cores()
	state.mines.clear()
	while state.cores.size() > 8:
		state.cores.pop_back()
	state.phase = GameState.PHASE_SETUP_MINES
	state.setup_turn = 0
	_sync()


## Screenshot helper: player 1's hero rolls into a core with the mines `kinds` (owner 1, then 0) under it, two
## others standing near.
func demo_mine(kinds: PackedStringArray) -> void:
	demo_plant()
	hud.local_slots = PackedInt32Array([0])
	state.turn = 2
	state.phase = GameState.PHASE_ROLL
	state.pending.clear()
	state.aims.clear()
	state.rolled = false
	state.choices[0] = true
	state.choices[1] = false
	var c: CoreState = state.cores[0]
	c.hex = Hex.offset_to_axial(8, 11)
	for o: CoreState in state.cores:
		if o != c and Hex.distance(o.hex, c.hex) < 5:
			o.hex = Hex.offset_to_axial(1, 1 + state.cores.find(o))
	for i: int in kinds.size():
		state.mines.append({"id": "mine:x%d" % i, "owner": 1 - i, "kind": kinds[i], "core": c.id, "shown": false})
	var at: Array[Vector2i] = [Hex.offset_to_axial(8, 16), Hex.offset_to_axial(10, 10), Hex.offset_to_axial(6, 9), Hex.offset_to_axial(3, 5)]
	var who: Array[HeroState] = [state.heroes_of(0)[0], state.heroes_of(1)[0], state.heroes_of(0)[1], state.heroes_of(1)[1]]
	for i: int in 4:
		who[i].zone = HeroState.ZONE_MAP
		who[i].hex = at[i]
	state.active = {0: who[0].id, 1: who[1].id}
	_sync()
	cam.focus(arena.hex_center(c.hex) + Vector3(0.4, 0, 1.0), 23.0)


func demo_mine_go() -> void:
	var from: Vector3 = _bodies[state.active[0]].global_position
	var to: Vector3 = arena.hex_center(state.cores[0].hex)
	var way := Vector2(to.x - from.x, to.z - from.z).normalized()
	_apply(Move.make(Move.AIM, 0, {"dir": [way.x, way.y], "power": 0.42}))


## Screenshot helper: turn 3 begins with one of Bochet's cores; with `next` the turn after it.
func demo_arrival(next: bool = false) -> void:
	if not next:
		demo_plant()
		state.settings.core_mines = false
		state.turn = 3
		state.phase = GameState.PHASE_START
		_sync()
	else:
		state.turn = 4
	engine._bochet_turn(state)
	_sync()


## Screenshot helper: close to the first of them.
func demo_spent_close() -> void:
	cam.focus(arena.hex_center(state.cores[0].hex), 11.0)


## Screenshot helper: close to the special ones.
func demo_special_close() -> void:
	cam.focus(arena.hex_center(Hex.offset_to_axial(12, 11)), 12.0)


## Screenshot helper: the stage and core boxes folded; not saved.
func demo_strip_off() -> void:
	demo_choose_hero()
	state.pending.clear()
	GameSettings.in_memory = true
	hud.toggle_stage_strips()
	_sync()

## Screenshot helper: the phase ribbon in a phase from the command line (--phase=preroll|roll|postroll|battle|end).
func demo_ribbon_shot() -> void:
	demo_choose_hero()
	state.pending.clear()
	var phase: String = GameState.PHASE_PREROLL
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--phase="):
			phase = arg.substr(8)
	state.phase = phase
	hud.refresh()

## Screenshot helper (playtest 2026-11-06): player 1's first hero is active with an evolution that has
## an ability of its own, so its panel shows two ability tabs.
func demo_evolved_tabs() -> void:
	demo_ribbon_shot()
	var h: HeroState = null
	for x: HeroState in state.heroes:
		if x.owner == 0:
			h = x
			break
	if h == null:
		return
	state.active[0] = h.id
	for c: CardDef in db.catalog.of_type("Evolution"):
		if c.effects.any(func(e: FxEffect) -> bool: return e.optional and e.cond != "WIN"):
			h.evolutions.append(c.id)
			break
	hud.refresh()


## Hits hero 0, knocks hero 1 three hexes away and knocks out hero 2.
func demo_fx_hit() -> void:
	_demo = true
	state.heroes[0].hp -= 3
	state.heroes[1].hex += Vector2i(3, 0)
	state.heroes[2].hp = 0
	state.heroes[2].zone = HeroState.ZONE_KO
	_sync()


## Screenshot helper (after demo_fx_place): the camera on the hero demo_fx_hit will KO, its
## ball open so the standee shows.
func demo_ko_focus() -> void:
	_demo = true
	var h: HeroState = state.heroes[2]
	if _views.has(h.id):
		_views[h.id].open()
	cam.focus(arena.hex_center(h.hex), 8.0)
	# At once, so a screenshot a few frames later is steady.
	cam._cur_target = cam.target
	cam._cur_distance = cam.distance
	cam._cur_pitch = cam.pitch


## Both of the above, 1.2 s apart (screenshot: --call=demo_fx --wait=82 --frames=0).
func demo_fx() -> void:
	_demo = true
	demo_fx_place()
	await get_tree().create_timer(1.2).timeout
	demo_fx_hit()


## Screenshot helper (after the cores are placed): turns every other core on the table face up,
## gives player 1's first hero two of them, and looks at a face-up one.
func demo_cores() -> void:
	_demo = true
	var field: Array[CoreState] = []
	for c: CoreState in state.cores:
		if c.place == CoreState.ON_FIELD:
			field.append(c)
	for i: int in field.size():
		field[i].face_up = i % 2 == 0
	var h: HeroState = state.heroes[0]
	for c: CoreState in field.slice(field.size() - 2):
		c.place = CoreState.ON_HERO
		c.holder = h.id
		c.face_up = true
		h.cores.append(c.id)
	hud.hover_hero = h.id
	_sync()
	if not field.is_empty():
		cam.focus(arena.hex_center(field[0].hex), 3.5)


## Screenshot helper: bots play until player 1 may play cards, then player 1 is handed back
## (its hand shows). Use with --wait=2400 or so.
func demo_until_cards() -> void:
	_demo = true
	demo_autoplay()
	_demo_hand_back = true


## Screenshot helper: bots place stages and cores, then player 1 gets the mulligan screen.
func demo_mulligan() -> void:
	_demo = true
	_demo_phases = [GameState.PHASE_MULLIGAN]
	demo_until_cards()


## Screenshot helper: the damage choice a lost battle asks for (drawn only, not applied).
func demo_damage() -> void:
	_demo = true
	var mine: Array = []
	for h: HeroState in state.heroes_of(0):
		mine.append(h.id)
	state.pending = [{"type": RulesEngine.DECISION_DAMAGE, "player": 0, "amount": 5, "min_hero": 3,
		"winner": state.heroes_of(1)[0].id, "targets": mine}]
	# A hand to pick from, with one card already taking 1 DMG.
	var p: PlayerState = state.player(0)
	if p.hand.is_empty():
		p.hand = p.deck.slice(0, 5)
	# The hand only shows from turn 1; the Battle call-out band holds the dialog a few seconds.
	state.turn = maxi(state.turn, 1)
	state.phase = GameState.PHASE_BATTLE
	hud.local_slots = PackedInt32Array([0])
	hud.refresh()
	hud.pick_damage_hero(str(mine[0]))
	hud.toggle_damage_card(1)


## Screenshot helpers: the damage choice with one hero in reach; with three and none picked yet;
## and the second of two hits in a battle.
func demo_damage_one() -> void:
	demo_damage()
	state.pending[0]["targets"] = [state.heroes_of(0)[0].id]
	hud.refresh()


func demo_damage_none() -> void:
	demo_damage()
	hud.toggle_damage_card(1)
	hud.damage_target = ""
	hud.refresh()


func demo_damage_two_hits() -> void:
	demo_damage()
	state.pending.append(state.pending[0].duplicate(true))
	hud.refresh()


func demo_damage_second_hit() -> void:
	state.pending.pop_front()
	hud.refresh()


## Screenshot helpers (after demo_battle): a hand of seven with two energy, the cards it can pay
## standing higher; then the energy gone and one card played.
func demo_hand_stand() -> void:
	var p: PlayerState = state.player(0)
	p.hand = p.deck.slice(0, 7)
	# Two copies of one card: demo_hand_spent plays the left one.
	p.hand[4] = p.hand[0]
	p.energy = 2
	# The hand only shows from turn 1.
	state.turn = maxi(state.turn, 1)
	hud.refresh()


func demo_hand_spent() -> void:
	var p: PlayerState = state.player(0)
	p.hand = p.hand.slice(1)
	p.energy = 0
	hud.hand_leaving = 0
	hud.refresh()


## Screenshot helpers (after demo_battle, demo_hand_stand): tokens (GDD 10, 2026-11-14) beside player 1's hand and one
## open under player 2's counts; then the end of the turn takes them. The published cards have no token, so two
## Actions are copied as tokens for the picture (their own art, the violet mist on top).
func demo_tokens() -> void:
	var picks: Array[CardDef] = []
	for c: CardDef in engine.catalog.of_type("Action"):
		if db != null and db.thumb(c.id) != null and not c.token:
			picks.append(c)
		if picks.size() == 2:
			break
	var made := PackedStringArray()
	for c: CardDef in picks:
		var rec: Dictionary = c.to_record()
		rec["id"] = c.id + "-1"
		rec["token"] = true
		engine.catalog.cards[rec["id"]] = CardDef.from_card(rec)
		if db != null and db.thumbs.has(c.id):
			db.thumbs[rec["id"]] = db.thumbs[c.id]
		made.append(str(rec["id"]))
	if made.is_empty():
		return
	state.player(0).tokens = made
	state.player(1).tokens = PackedStringArray([made[0]])
	state.player(0).energy = maxi(state.player(0).energy, 3)
	# The hand up, as with the mouse over it, so the picture shows the tokens.
	hud.demo_mouse = Vector2(hud.size.x * 0.5, hud.size.y - 20.0)
	hud.refresh()


func demo_tokens_gone() -> void:
	for p: PlayerState in state.players:
		p.tokens = PackedStringArray()
	hud.refresh()


## Screenshot helper (Marko 2026-12-03, for the pile and hand icon mockups): the HUD at its fullest. A full hand
## of 10 and two tokens, three Assists on each side, equipment, cores and evolutions on the heroes, both
## graveyards filled; player 1 in the Preroll with the hand raised. Use after
## demo_until_cards.
func demo_crowded() -> void:
	_demo = true
	state.phase = GameState.PHASE_PREROLL
	state.to_act = 0
	hud.local_slots = PackedInt32Array([0])
	bots.erase(0)
	var assists: Array[CardDef] = []
	for c: CardDef in engine.catalog.of_type("Assist"):
		if db != null and db.thumb(c.id) != null and not c.token:
			assists.append(c)
	var equips: Array[CardDef] = []
	for c: CardDef in engine.catalog.of_type("Equipment"):
		if not c.token:
			equips.append(c)
	for slot: int in 2:
		var p: PlayerState = state.player(slot)
		while p.hand.size() < (10 if slot == 0 else 9) and not p.deck.is_empty():
			p.hand.append(p.deck[0])
			p.deck.remove_at(0)
		while p.graveyard.size() < (6 if slot == 0 else 5) and not p.deck.is_empty():
			p.graveyard.append(p.deck[0])
			p.deck.remove_at(0)
		p.assists = PackedStringArray()
		for i: int in 3:
			if assists.size() > i + slot * 3:
				p.assists.append(assists[i + slot * 3].id)
		p.energy = 6
		var k: int = 0
		for h: HeroState in state.heroes_of(slot):
			h.equipment.clear()
			for j: int in (2 if k == 0 else 1):
				if not equips.is_empty():
					h.equipment.append(equips[(k * 2 + j + slot * 3) % equips.size()].id)
			var hero_name: String = engine.catalog.get_card(h.card_id).name
			for e: CardDef in engine.catalog.of_type("Evolution"):
				if e.hero == hero_name and e.evo == 1 and k == 1 and e.temp_turns == 0:
					h.evolutions = PackedStringArray([e.id])
					break
			k += 1
	var field: Array[CoreState] = []
	for c: CoreState in state.cores:
		if c.place == CoreState.ON_FIELD:
			field.append(c)
	var heroes: Array[HeroState] = [state.heroes_of(0)[0], state.heroes_of(1)[0]]
	for i: int in mini(4, field.size()):
		var h: HeroState = heroes[i % 2]
		field[i].place = CoreState.ON_HERO
		field[i].holder = h.id
		field[i].face_up = true
		h.cores.append(field[i].id)
	_sync()
	demo_tokens()


## Screenshot helper: a temporary evolution on player 1's hero (Zoro if there is one): TEMP on its panel, the
## form's stats, and equipment it does not fit dimmed (it stays on but does not work). The form is made up here.
func demo_temp_evo() -> void:
	_demo = true
	var h: HeroState = state.heroes_of(0)[0]
	for x: HeroState in state.heroes_of(0):
		if engine.catalog.get_card(x.card_id).name == "Zoro":
			h = x
	var base: CardDef = engine.catalog.get_card(h.card_id)
	var rec: Dictionary = base.to_record()
	var id: String = base.id + "-T"
	rec["id"] = id
	rec["type"] = "Evolution"
	rec["hero"] = base.name
	rec["name"] = base.name + ", Unleashed"
	rec["evo"] = 1
	rec["tempTurns"] = 2
	rec["traits"] = ["Unleashed"]
	var stats: Dictionary = JsonUtil.as_dict(rec.get("stats", {})).duplicate()
	stats["pwr"] = JsonUtil.as_int(stats.get("pwr", 0)) + 2000
	stats["hp"] = JsonUtil.as_int(stats.get("hp", 0)) + 2
	rec["stats"] = stats
	engine.catalog.cards[id] = CardDef.from_card(rec)
	if db != null and db.thumbs.has(base.id):
		db.thumbs[id] = db.thumbs[base.id]
	h.equipment.clear()
	for c: CardDef in engine.catalog.of_type("Equipment"):
		if not c.token and h.equipment.size() < 3:
			h.equipment.append(c.id)
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(state.settings.map_size / 2, state.settings.map_size / 2 + 2)
	h.temp_evo = id
	h.temp_until = state.turn + 1
	hud.hover_hero = h.id
	cam.focus(arena.hex_center(h.hex), 14.0)
	_sync()
	hud.refresh()


## Screenshot helpers (2026-12-01) for a hero that would be KO'd (KoHold): after demo_battle, Bruno Bucciarati
## (player 1) goes to 0 HP with Borrowed Time (from the drafts, not published yet) in the hand; the announcement
## stops on the question. `demo_ko_play` answers with the card, `demo_ko_fall` lets him fall; EB_DEMO_KO=play or
## fall answers by itself 2.5 s after the start. A draft has no picture: EB_DEMO_PICS may name a folder with
## large/<id>.png and thumbs/<id>.png for it.
func demo_ko_hold() -> void:
	_demo = true
	var id: String = "JO1-017"
	if not engine.catalog.has(id):
		var drafts: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(db.data_dir().path_join("editor/drafts.json"))))
		var rec: Dictionary = JsonUtil.as_dict(JsonUtil.as_dict(drafts.get("cards", {})).get(id, {})).duplicate()
		if rec.is_empty():
			print("demo_ko_hold: no draft ", id)
			return
		rec["id"] = id
		engine.catalog.cards[id] = CardDef.from_card(rec)
		var pics: String = OS.get_environment("EB_DEMO_PICS")
		if not pics.is_empty():
			db.thumbs[id] = pics.path_join("thumbs/%s.png" % id)
	var fighters: PackedStringArray = JsonUtil.as_strings(state.battles[0].get("heroes", []))
	var h: HeroState = state.hero(fighters[0])
	h.card_id = "JO1-002"
	var p: PlayerState = state.player(h.owner)
	p.hand.append(id)
	p.energy = maxi(p.energy, 6)
	hud.local_slots = PackedInt32Array([h.owner])
	h.hp = 0
	engine.settle_fall(state, h, fighters[1])
	print("demo_ko_hold: pending ", state.pending.size(), " ", JsonUtil.as_array(state.pending[0].get("options", [])) if not state.pending.is_empty() else [])
	_sync()
	hud.refresh()
	var answer: String = OS.get_environment("EB_DEMO_KO")
	if not answer.is_empty():
		await get_tree().create_timer(2.5).timeout
		_apply(Move.make(Move.CHOOSE, hud.local_slots[0], {"value": 1 if answer == "play" else 0}))


func demo_ko_play() -> void:
	_apply(Move.make(Move.CHOOSE, hud.local_slots[0], {"value": 1}))


func demo_ko_fall() -> void:
	_apply(Move.make(Move.CHOOSE, hud.local_slots[0], {"value": 0}))


## Screenshot helpers for companions (GDD 10, 2026-11-21): Coco Jumbo from the drafts (not published yet) in the
## catalog, played by player 1's activated hero in the Preroll; then hidden in it, the gold ring, a ball thrown into
## it and Evil Bochet eating it.
func _demo_companion_card() -> String:
	var id: String = "JO1-014"
	if engine.catalog.has(id):
		return id
	var drafts: Dictionary = JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(db.data_dir().path_join("editor/drafts.json"))))
	var rec: Dictionary = JsonUtil.as_dict(JsonUtil.as_dict(drafts.get("cards", {})).get(id, {})).duplicate()
	if rec.is_empty():
		rec = {"name": "Coco Jumbo", "type": "Assist", "color": "None", "cost": 4, "subtype": "Companion", "traits": ["General"],
			"text": "When you play this card, place Coco Jumbo next to your Hero.\nPostroll Phase: One of your Heroes within 1 space may pay 1 Energy to hide inside.\nEnd Phase: It moves up to 2 spaces in a random direction."}
	rec["id"] = id
	rec["traits"] = ["General"]
	rec["text"] = str(rec.get("text", "")).replace("[EN]", " Energy")
	rec["fx"] = str(FxTextParser.parse(CardDef.from_card(rec))["fx"])
	engine.catalog.cards[id] = CardDef.from_card(rec)
	if not str(rec.get("art", "")).is_empty():
		db.art_paths[id] = db.data_dir().path_join(str(rec["art"]))
		db.art_crops[id] = JsonUtil.as_dict(rec.get("artCrop", {}))
	db.subtypes[id] = str(rec.get("subtype", "Companion"))
	# EB_DEMO_MODEL may name a .glb to stand on the token (no companion has a model yet).
	if not OS.get_environment("EB_DEMO_MODEL").is_empty():
		db.model_paths[id] = OS.get_environment("EB_DEMO_MODEL")
	print("demo companion fx: ", engine.catalog.get_card(id).fx.replace("\n", " / "))
	return id


func demo_companion() -> void:
	_demo = true
	var id: String = _demo_companion_card()
	var h: HeroState = state.heroes_of(0)[0]
	var c: int = state.settings.map_size / 2
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(c - 1, c + 2)
	state.active[0] = h.id
	state.turn = maxi(state.turn, 1)
	state.phase = GameState.PHASE_PREROLL
	state.to_act = 0
	state.passed = PackedInt32Array()
	state.round_over = false
	state.player(0).hand.append(id)
	state.player(0).energy = 10
	var err: String = engine.apply(state, Move.make(Move.PLAY_CARD, 0, {"card": id}))
	if err.is_empty() and not state.pending.is_empty():
		err = engine.apply(state, Move.make(Move.CHOOSE, 0, {"value": Hex.to_json(Hex.neighbor(h.hex, 0))}))
	print("demo companion: ", err if not err.is_empty() else "placed at %s" % str(Hex.to_json(state.companion_of(0).hex)))
	cam.focus(arena.hex_center(h.hex), 10.0)
	_sync()
	hud.refresh()


## The Postroll with the hero next to it: the gold ring.
func demo_companion_ring() -> void:
	state.phase = GameState.PHASE_POSTROLL
	state.to_act = 0
	state.passed = PackedInt32Array()
	state.round_over = false
	state.pending.clear()
	_sync()
	hud.refresh()


## A click on the ring: the hero hops in; its picture over the token, IN SHELTER on its panel.
func demo_companion_hide() -> void:
	var c: CompanionState = state.companion_of(0)
	print("demo hide: ", _hide_by_click(c.id) if c != null else "no companion")
	if c != null:
		cam.focus(arena.hex_center(c.hex), 9.0)
	hud.hover_hero = state.heroes_of(0)[0].id
	hud.refresh()


## The End phase walk.
func demo_companion_wander() -> void:
	engine.wander_companion(state, state.companion_of(0), 2)
	_sync()


## An enemy ball thrown at the token towards the near edge: the sim pushes it; a hard one sends it off the table.
func demo_companion_push() -> void:
	var c: CompanionState = state.companion_of(0)
	var e: HeroState = state.heroes_of(1)[0]
	e.zone = HeroState.ZONE_MAP
	var dir: int = 1
	e.hex = Hex.neighbor(Hex.neighbor(c.hex, (dir + 3) % 6), (dir + 3) % 6)
	_sync()
	await get_tree().create_timer(0.3).timeout
	var from: Vector3 = arena.hex_center(e.hex)
	var to: Vector3 = arena.hex_center(c.hex)
	_demo_outcome = true
	_runner.start(_bodies[e.id], to - from, 1.0)


## Evil Bochet takes the token as if it went over the edge here.
func demo_companion_eat() -> void:
	var c: CompanionState = state.companion_of(0)
	if c == null or not _comp_bodies.has(c.id):
		return
	print("demo eat: bochet ", _bochet != null)
	if _bochet != null:
		# Just past the near edge, where a token pushed off it would be.
		_comp_bodies[c.id].global_position = _bochet.to_global(Vector3(1.0, 0.3, _bochet._ext.y + 0.6))
		cam.reset_view()
	_companion_off(c.id)


## The Start phase with the hidden hero picked: the hexes it may come out on lit; then one of them clicked.
func demo_companion_exit() -> void:
	var c: CompanionState = state.companion_of(0)
	if c == null or c.inside.is_empty():
		return
	state.phase = GameState.PHASE_START
	state.turn += 1
	state.active = {}
	state.pending.clear()
	hud.picks[0] = c.inside
	cam.focus(arena.hex_center(c.hex), 9.0)
	_range_key = "-"
	_sync()


func demo_companion_exit_pick() -> void:
	var ex: Dictionary = _exit_choice()
	if ex.is_empty():
		print("demo exit: no choice")
		return
	var exits: Array[Vector2i] = ex["exits"]
	hud.pick_exits[0] = exits[2]
	_range_key = "-"
	hud.refresh()


## The Start phase with the hidden hero the only one left: the Start card says why it has to come out.
func demo_companion_last() -> void:
	var c: CompanionState = state.companion_of(0)
	if c == null or c.inside.is_empty():
		return
	for h: HeroState in state.heroes_of(0):
		if h.id != c.inside:
			h.zone = HeroState.ZONE_KO
			h.hp = 0
	state.phase = GameState.PHASE_START
	state.turn += 1
	state.active = {}
	state.pending.clear()
	hud.picks.clear()
	_range_key = "-"
	_sync()
	hud.refresh()


## The same over a long edge: a hand from below takes it into the dark, and he gulps.
func demo_companion_eat_side() -> void:
	var c: CompanionState = state.companion_of(0)
	if c == null or not _comp_bodies.has(c.id) or _bochet == null:
		return
	_comp_bodies[c.id].global_position = _bochet.to_global(Vector3(_bochet._ext.x + 0.6, 0.3, 6.0))
	cam.reset_view()
	_companion_off(c.id)


## Screenshot helper (after demo_battle): a card asks player 1 to choose one of two things.
func demo_choose_option() -> void:
	var mine: Array[HeroState] = state.heroes_of(0)
	var theirs: Array[HeroState] = state.heroes_of(1)
	state.pending = [{"type": FxRuntime.DECISION_CHOOSE, "player": 0, "kind": "option", "prompt": "Choose one",
		"options": ["Your opponent gains 2 Energy. You lose 2 Energy", "Their Hero heals 3 HP. Your Hero in Range takes 3 DMG"],
		"effects": [{"rows": [{"player": 0, "what": "ENERGY", "from": 5, "to": 3}, {"player": 1, "what": "ENERGY", "from": 3, "to": 5}]},
			{"rows": [{"hero": mine[0].id, "what": "HP", "from": 8, "to": 5}, {"hero": theirs[0].id, "what": "HP", "from": 5, "to": 8}]}],
		"resume": {"ctx": {"card": "OP1-028"}}}]
	hud.local_slots = PackedInt32Array([0])
	hud.refresh()


## Screenshot helper (after demo_battle): a won battle, asked before the hit whether equipped cards go for more DMG.
func demo_choose_melt() -> void:
	var worn: PackedStringArray = []
	for c: CardDef in engine.catalog.of_type("Equipment"):
		if c.has_trait("Weapon") and worn.size() < 3:
			worn.append(c.id)
	var me: HeroState = state.heroes_of(0)[0]
	me.equipment = worn
	var e: FxEffect = FxEffect.parse_line("BATTLE: MELT {Weapon} {Orichalcum}; BUFF SELF DMG 2 PER COUNT")
	state.pending.clear()
	engine.fx.run(state, {"player": 0, "hero": me.id, "card": "DQ2-057", "stage": "", "first": true}, e)
	hud.local_slots = PackedInt32Array([0])
	hud.refresh()


## Screenshot helpers (after demo_battle): the combo window; then COMBO is pressed, as the engine
## tells it (`demo_combo_other`: seen by the player who did not choose it).
func demo_combo_offer() -> void:
	var combo: CardDef = engine.catalog.of_type("Combo")[0]
	state.pending = [{"type": RulesEngine.DECISION_COMBO, "player": 0, "card": combo.ingredients[1], "hero": "", "cost": 2,
		"combos": [{"id": combo.id, "extra": combo.extra_cost, "with": combo.ingredients[0]}]}]
	hud.local_slots = PackedInt32Array([0])
	hud.refresh()


## The same window for a solo combo of three cards: a real combo with one more Action beside it.
func demo_combo_three() -> void:
	var combo: CardDef = engine.catalog.of_type("Combo")[0]
	var cards: Array = Array(combo.ingredients)
	for c: CardDef in engine.catalog.of_type("Action"):
		if cards.size() < 3 and not cards.has(c.id):
			cards.append(c.id)
	state.pending = [{"type": RulesEngine.DECISION_COMBO, "player": 0, "card": cards[2], "hero": "", "cost": 0,
		"combos": [{"id": combo.id, "extra": 0, "with": cards[0], "cards": cards}]}]
	hud.local_slots = PackedInt32Array([0])
	hud.refresh()


func demo_combo_three_played() -> void:
	hud.combo_take_off()
	var d: Dictionary = JsonUtil.as_dict(JsonUtil.as_array(state.pending[0].get("combos", []))[0])
	state.pending.clear()
	state.event("combo", {"combo": d["id"], "cards": d["cards"], "heroes": ["", "", ""], "player": 0, "extra": 0})
	hud.refresh()


func demo_combo_played() -> void:
	hud.combo_take_off()
	demo_combo_other()


func demo_combo_other() -> void:
	var combo: CardDef = engine.catalog.of_type("Combo")[0]
	state.pending.clear()
	state.event("combo", {"combo": combo.id, "cards": Array(combo.ingredients), "heroes": ["", ""], "player": 0, "extra": combo.extra_cost})
	hud.refresh()


## tools/try_kaido.gd: Kaido on the map about to be thrown by hand, a core four hexes up the table and a
## wall right behind it; every other hero back in its start zone.
func demo_try_kaido() -> void:
	if _runner.is_running() or _launching:
		return
	_demo = true
	var kaido: HeroState = null
	for h: HeroState in state.heroes:
		h.zone = HeroState.ZONE_STRIP
		h.cores = PackedStringArray()
		if h.card_id == "OP1-005" and h.owner == 0:
			kaido = h
	kaido.zone = HeroState.ZONE_MAP
	kaido.hex = Hex.offset_to_axial(11, 15)
	for c: CoreState in state.cores:
		c.place = CoreState.UNPLACED
	var core: CoreState = state.cores[0]
	core.place = CoreState.ON_FIELD
	core.hex = Hex.offset_to_axial(11, 11)
	var wall := WallState.new()
	wall.id = "try"
	wall.hexes = [Hex.offset_to_axial(10, 9), Hex.offset_to_axial(11, 9), Hex.offset_to_axial(12, 9)]
	state.walls = [wall]
	state.pending.clear()
	state.pending_knockbacks.clear()
	state.battles.clear()
	state.turn = maxi(state.turn, 3)
	state.phase = GameState.PHASE_ROLL
	state.active = {0: kaido.id}
	state.choices = {0: true}
	state.aims = {}
	state.awaiting_roll = false
	state.rolled = false
	state.pending_rolls = PackedStringArray()
	state.to_act = 0
	_picked.clear()
	_pick_order.clear()
	hud.local_slots = PackedInt32Array([0])
	_sync()
	hud.refresh()


## tools/try_kaido.gd --check: throws him straight up the table.
func demo_try_kaido_throw(power: float) -> void:
	_apply(Move.make(Move.AIM, 0, {"dir": [0.0, -1.0], "power": power}))


## Screenshot helper: the ring-out's cost (1 DMG, or a card from the hand) asked of player 1.
func demo_ring_out_damage() -> void:
	_demo = true
	var h: HeroState = state.heroes_of(0)[0]
	state.pending = [{"type": RulesEngine.DECISION_DAMAGE, "player": 0, "winner": "", "by": "ring_out",
		"amount": RulesEngine.RING_OUT_DAMAGE, "targets": [h.id], "min_hero": 0, "ring_out": true}]
	var p: PlayerState = state.player(0)
	if p.hand.is_empty():
		p.hand = p.deck.slice(0, 5)
	state.turn = maxi(state.turn, 1)
	state.phase = GameState.PHASE_ROLL
	hud.local_slots = PackedInt32Array([0])
	hud.refresh()


## Screenshot helper: `many` heroes of `slot` ringed out at once, `hps` their HP; `cards` in that player's hand.
func demo_rings(slot: int, many: int, hps: Array, cards: int) -> void:
	_demo = true
	bots.clear()
	hud.local_slots = PackedInt32Array([0])
	state.phase = GameState.PHASE_ROLL
	state.rolled = true
	state.turn = 4
	state.pending.clear()
	var p: PlayerState = state.player(slot)
	p.hand.append_array(p.deck.slice(0, 5))
	p.hand = p.hand.slice(0, cards)
	for i: int in many:
		var h: HeroState = state.heroes_of(slot)[i]
		h.zone = HeroState.ZONE_MAP
		h.hex = arena.hex_at(Vector3.ZERO) + Vector2i(i, i)
		h.hp = JsonUtil.as_int(hps[i])
	_sync()
	for i: int in many:
		engine.ring_out(state, state.heroes_of(slot)[i], "edge")
	_sync()


## Screenshot helper: `many` heroes of player 2 fall at once, two cores on each.
func demo_ko_cores(many: int) -> void:
	demo_fight(1, many, 0, false, 2)


func demo_ko_cores_go(many: int) -> void:
	for i: int in many:
		engine.hero_damage(state, state.heroes_of(1)[i], 99, true)
	_sync()


## Screenshot helper: player 1's heroes on two open stages with energy in them, a third stage contested, and the
## End phase box splitting 6 energy.
func demo_energy() -> void:
	_demo = true
	state.settings.stage_goal = 14
	var mine: Array[StageState] = []
	for st: StageState in state.stages:
		if st.owner == 0:
			mine.append(st)
	var spots: Array[Vector2i] = [Vector2i(7, 12), Vector2i(15, 12), Vector2i(11, 8)]
	for i: int in mini(3, mine.size()):
		mine[i].placed = true
		mine[i].revealed = true
		mine[i].center = Hex.offset_to_axial(spots[i].x, spots[i].y)
	mine[0].progress = {0: 6}
	mine[1].progress = {0: 9}
	mine[2].progress = {0: 4, 1: 7}
	var heroes: Array[HeroState] = state.heroes_of(0)
	for i: int in 3:
		heroes[i].zone = HeroState.ZONE_MAP
		heroes[i].hex = mine[i].center
	var enemy: HeroState = state.heroes_of(1)[0]
	enemy.zone = HeroState.ZONE_MAP
	enemy.hex = Hex.neighbor(mine[2].center, 0)
	state.turn = maxi(state.turn, 6)
	state.phase = GameState.PHASE_END
	state.pending = [{"type": RulesEngine.DECISION_STAGE_ENERGY, "player": 0, "energy": 6,
		"stages": [mine[0].id, mine[1].id], "goal": 14}]
	hud.local_slots = PackedInt32Array([0])
	_sync()
	hud.refresh()


## Screenshot helper: both stage boxes with energy in them (each side's, and both in some) and an
## assist box on each side (two on the left).
func demo_boards() -> void:
	_demo = true
	state.settings.stage_goal = 14
	# Apart as the setup asks (no stage on another: Marko 2026-12-22, they overlapped in every picture).
	var spots: Array[Vector2i] = [Vector2i(6, 13), Vector2i(16, 13), Vector2i(11, 8), Vector2i(6, 9), Vector2i(16, 9), Vector2i(11, 13)]
	var progress: Array = [{0: 6}, {0: 9, 1: 3}, {0: 4, 1: 7}, {1: 11}, {0: 2, 1: 5}, {1: 4}]
	for i: int in mini(6, state.stages.size()):
		var st: StageState = state.stages[i]
		st.placed = true
		st.revealed = true
		st.center = Hex.offset_to_axial(spots[i].x, spots[i].y)
		st.progress.clear()
		var pd: Dictionary = progress[i]
		for k: Variant in pd:
			st.progress[JsonUtil.as_int(k)] = JsonUtil.as_int(pd[k])
	var assists: Array[CardDef] = engine.catalog.of_type("Assist")
	var two := PackedStringArray()
	for c: CardDef in assists:
		if two.size() < 2:
			two.append(c.id)
	state.player(0).assists = two
	if not assists.is_empty():
		state.player(1).assists = PackedStringArray([assists[assists.size() - 1].id])
	state.turn = maxi(state.turn, 6)
	state.phase = GameState.PHASE_PREROLL
	state.pending = []
	hud.local_slots = PackedInt32Array([0])
	_sync()
	hud.refresh()


## Screenshot helper: demo_boards with a tile in every state: claimed, energy just in, the other
## side's face down (a "?").
func demo_boards_states() -> void:
	demo_boards()
	state.stages[0].claimed_by = 0
	state.stages[5].revealed = false
	hud._energy_flash[state.stages[1].id] = {"until": Time.get_ticks_msec() + 60000, "start": Time.get_ticks_msec(), "amount": 3, "player": 0}
	hud.refresh()


## Screenshot helper: the deciding moment before the end screen, as in a match: the last hero
## down on the table, the camera on it, the band; the end screen (demo_defeat's) after END_HOLD_TIME
## (--frames about 120 shows the moment, 330 the screen).
func demo_end_moment() -> void:
	demo_defeat()
	var last: HeroState = state.heroes_of(0)[0]
	last.zone = HeroState.ZONE_MAP
	last.hex = Hex.offset_to_axial(11, 10)
	var other: HeroState = state.heroes_of(1)[0]
	other.zone = HeroState.ZONE_MAP
	other.hex = Hex.offset_to_axial(12, 10)
	_sync()
	last.zone = HeroState.ZONE_KO
	_end_moment()
	hud.refresh()


## Screenshot helper: the screen of a guest that dropped, as the host sees it, with the ping shown.
func demo_drop() -> void:
	demo_boards()
	hud.set_ping(42, true)
	hud.show_drop("Marin", true)


## Screenshot helper: the end screen as if player 1 won on stages (drawn only).
func demo_victory() -> void:
	_demo = true
	state.phase = GameState.PHASE_OVER
	state.winner = 0
	state.result = "stages"
	state.turn = 9
	var mine: Array[StageState] = []
	for st: StageState in state.stages:
		if st.owner == 0:
			mine.append(st)
	for i: int in mini(3, mine.size()):
		mine[i].placed = true
		mine[i].revealed = true
		mine[i].claimed_by = 0
	state.log.append({"turn": 9, "phase": "end", "type": "stage_claimed", "stage": mine[2].id if mine.size() > 2 else "", "player": 0, "energy": 14})
	hud.local_slots = PackedInt32Array([0])
	hud.end_summary = {"battles": 6, "players": [
		{"slot": 0, "name": state.player(0).name, "stages_claimed": 3, "kos_suffered": 1, "ring_outs_suffered": 0},
		{"slot": 1, "name": state.player(1).name, "stages_claimed": 1, "kos_suffered": 2, "ring_outs_suffered": 2}],
		"curve": [{"turn": 1, "hp": {0: 30, 1: 30}, "claimed": []}, {"turn": 2, "hp": {0: 30, 1: 27}, "claimed": []}, {"turn": 3, "hp": {0: 26, 1: 27}, "claimed": [0]},
			{"turn": 4, "hp": {0: 26, 1: 21}, "claimed": []}, {"turn": 5, "hp": {0: 22, 1: 21}, "claimed": [1]}, {"turn": 6, "hp": {0: 22, 1: 15}, "claimed": [0]},
			{"turn": 7, "hp": {0: 18, 1: 15}, "claimed": []}, {"turn": 8, "hp": {0: 18, 1: 9}, "claimed": []}, {"turn": 9, "hp": {0: 18, 1: 9}, "claimed": [0]}]}
	hud.refresh()


## Screenshot helpers for the bug report (F8): the box big, as the corner card, saved, and the end screen's row
## and big view. They write to user://bug-reports-demo and never touch the settings.
func demo_bug_report() -> void:
	_demo = true
	_bug_base = "user://bug-reports-demo"
	_open_bug()
	print("bug clip frames: ", _bug_box.clip.size())
	_bug_box.note = "Crocodine flew the wrong way after the battle"
	_bug_box._note = null
	_bug_box._build()


func demo_bug_corner() -> void:
	_bug_box.corner = true
	_bug_box._build()


func demo_bug_save() -> void:
	_bug_box._save()


func demo_bug_three() -> void:
	for note: String in ["Ball went through the wall", "", "Card text cut off"]:
		_open_bug()
		_bug_box.finished.emit(note)


func demo_bug_review() -> void:
	_review_bug(0)


## Screenshot helper: the end screen as if player 1 lost with every hero KO.
func demo_defeat() -> void:
	_demo = true
	state.phase = GameState.PHASE_OVER
	state.winner = 1
	state.result = "ko"
	state.turn = 19
	for h: HeroState in state.heroes_of(0):
		h.hp = 0
		h.zone = HeroState.ZONE_KO
	var last: HeroState = state.heroes_of(0)[0]
	var hitter: HeroState = state.heroes_of(1)[0]
	state.log.append({"turn": 19, "phase": "battle", "type": "damage", "hero": last.id, "amount": 6, "hp": 0, "by": hitter.id})
	state.log.append({"turn": 19, "phase": "battle", "type": "ko", "hero": last.id})
	hud.local_slots = PackedInt32Array([0])
	hud.end_summary = {"battles": 11, "players": [
		{"slot": 0, "name": state.player(0).name, "stages_claimed": 1, "kos_suffered": 3, "ring_outs_suffered": 1},
		{"slot": 1, "name": state.player(1).name, "stages_claimed": 2, "kos_suffered": 1, "ring_outs_suffered": 0}],
		"curve": [{"turn": 1, "hp": {0: 30, 1: 30}, "claimed": []}, {"turn": 3, "hp": {0: 27, 1: 26}, "claimed": [1]}, {"turn": 5, "hp": {0: 21, 1: 26}, "claimed": []},
			{"turn": 7, "hp": {0: 15, 1: 22}, "claimed": [0]}, {"turn": 9, "hp": {0: 15, 1: 22}, "claimed": [1]}, {"turn": 11, "hp": {0: 9, 1: 22}, "claimed": []},
			{"turn": 13, "hp": {0: 9, 1: 22}, "claimed": []}, {"turn": 15, "hp": {0: 4, 1: 22}, "claimed": []}, {"turn": 19, "hp": {0: 0, 1: 22}, "claimed": []}]}
	hud.refresh()


## Screenshot helper: one of each banner, queued.
func demo_banners() -> void:
	_demo = true
	hud.banner("BATTLE!", Palette.ACCENT, "GIORNO\n3000", "SHANKS\n2500")
	hud.banner("RING-OUT", Palette.GOLD, "", "SHANKS")


## Screenshot helper: the pause menu with the combo list open.
func demo_combo_list() -> void:
	_demo = true
	_combo_all = true
	_toggle_menu()
	_show_tab("combos")


## Screenshot helper: the pause menu with the rules open on Battle.
func demo_rules() -> void:
	_demo = true
	_rule_open = 7
	_toggle_menu()
	_show_tab("rules")


## Screenshot helper: one band, named by `--banner=<name>` on the command line (see BUILD.md).
func demo_banner_shot() -> void:
	_demo = true
	var which: String = "battle"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--banner="):
			which = arg.substr(9)
	var win: Color = Palette.team(0).darkened(0.2)
	match which:
		"start", "preroll", "roll", "postroll", "battle_phase":
			hud.banner("%s PHASE" % which.trim_suffix("_phase").to_upper(), Palette.PANEL_SOLID, "TURN 3", "", 3.0)
		"battle":
			hud.banner("BATTLE!", Palette.ACCENT, "GIORNO + BUCCIARATI\n5000", "SHANKS\n4000", 3.0)
		"win":
			hud.banner("GIORNO WINS THE FIGHT!", win, "", "", 3.0)
		"win_team":
			hud.banner("GIORNO + BUCCIARATI WIN THE FIGHT!", win, "", "", 3.0)
		"damage":
			hud.banner("SHANKS TAKES 3 DAMAGE", Palette.ACCENT_DEEP, "", "HP 4", 3.0)
		"deck":
			hud.banner("MARKO DECKS 2!", Palette.ACCENT_DEEP, "", "17 LEFT IN THE DECK", 3.0)
		"ringout":
			hud.banner("RING-OUT", Palette.GOLD, "", "SHANKS", 3.0)
		"ko":
			hud.banner("KO", Palette.ACCENT_DEEP, "", "SHANKS", 3.0)
		"equip":
			var eq: Array[CardDef] = engine.catalog.of_type("Equipment")
			hud._announce_card({"type": "equipped", "card": eq[0].id if not eq.is_empty() else "", "hero": state.heroes_of(1)[0].id})
		"assist":
			var asl: Array[CardDef] = engine.catalog.of_type("Assist")
			hud._announce_card({"type": "assist", "card": asl[0].id if not asl.is_empty() else "", "player": 1})
		"combo":
			var combos: Array[CardDef] = engine.catalog.of_type("Combo")
			var cid: String = combos[0].id if not combos.is_empty() else ""
			hud.banner("COMBO!", Palette.GOLD, "MARKO", hud._card_name(cid).to_upper(), 3.0, cid)
		"stage":
			hud.banner("STAGE CLAIMED", Palette.GOLD, "MARKO", "DRESSROSA", 3.0)
		"triggered":
			hud.banner("GOLD EXPERIENCE", Palette.GOLD, "GIORNO", "", 3.0)
		"tie":
			hud.banner("TIE!", Palette.GOLD, "GIORNO VS SHANKS", "SAME POWER · FIGHT AGAIN NEXT TURN", 3.0)
		"tie_again":
			hud.banner("TIE AGAIN!", Palette.ACCENT, "GIORNO VS SHANKS", "BOTH KNOCKED BACK", 3.0)
		"merged_many":
			hud._grouping = true
			hud.banner("LUFFY TAKES 1 DAMAGE", Palette.ACCENT_DEEP, "", "HP 7", 1.6)
			hud.banner("GOLD EXPERIENCE", Palette.GOLD, "GIORNO", "")
			hud.banner("KO", Palette.ACCENT_DEEP, "", "SHANKS")
			hud.banner("SHANKS TAKES 2 DAMAGE", Palette.ACCENT_DEEP, "", "HP 0", 1.6)
			hud.banner("STAGE CLAIMED", Palette.GOLD, "MARKO", "ALABASTA")
			hud._grouping = false
			hud._push_group()
		_:
			demo_merged_banner()


## Screenshot helper: the bands of one moment merged into one (the winner, the blow, the KO, the claim).
func demo_merged_banner() -> void:
	_demo = true
	hud._grouping = true
	hud.banner("SHANKS TAKES 3 DAMAGE", Palette.ACCENT_DEEP, "", "HP 0", 1.6)
	hud.banner("GIORNO WINS THE FIGHT!", Palette.team(0).darkened(0.2), "", "", 2.0)
	hud.banner("KO", Palette.ACCENT_DEEP, "", "SHANKS")
	hud.banner("STAGE CLAIMED", Palette.GOLD, "MARKO", "DRESSROSA")
	hud._grouping = false
	hud._push_group()


## Screenshot helper: player 1's first hand card shown big.
func demo_big_card() -> void:
	var p: PlayerState = state.player(0)
	if not p.hand.is_empty():
		hud._show_big(p.hand[0])


## Screenshot helper: lasting effects on player 1's first hero (bonus for the phase, a status).
func demo_effects() -> void:
	_demo = true
	var h: HeroState = state.heroes[0]
	h.phase_bonus["pwr"] = 2000
	h.turn_bonus["kb"] = -1
	h.statuses["stun"] = 1
	_sync()


# --- choosing a hero for a card (mockup HUD 2) -------------------------------------------

## A beam of light and a ring on every hero the card being targeted can go on; the one under
## the mouse gets a wider, brighter beam and a second ring.
func _refresh_target_fx() -> void:
	for c: Node in _target_fx.get_children():
		if not c.has_meta("flash"):
			c.queue_free()
	for hid: String in hud.target_heroes:
		if _bodies.has(hid):
			_target_fx.add_child(_target_mark(_bodies[hid].global_position, hid == _hovered))
	# A card effect's hero choice: the same beams, and the heroes it cannot take half see-through.
	for hid: String in hud.choice_heroes + hud.damage_heroes:
		if _bodies.has(hid):
			_target_fx.add_child(_target_mark(_bodies[hid].global_position, hid == _hovered))
	_draw_shot_lines()
	# Bochet's hand: any ball it may move, then only the one picked.
	if not hud.hand_aim.is_empty():
		for hid: String in JsonUtil.as_dict(hud.hand_aim["options"]):
			var picked: String = hud.hand_aim["target"]
			if _bodies.has(hid) and (picked.is_empty() or picked == hid):
				_target_fx.add_child(_target_mark(_bodies[hid].global_position, not picked.is_empty()))
	# Of several heroes in a battle the one whose cards stand: rings, no beam.
	elif hud.can_switch_focus() and _bodies.has(hud.focus_hero(hud.hand_slot())):
		_target_fx.add_child(_target_mark(_bodies[hud.focus_hero(hud.hand_slot())].global_position, true, false))
	# A core on the field asked for: a beam on its hex.
	for cid: String in hud.choice_cores:
		var c: CoreState = state.core(cid)
		if c != null:
			_target_fx.add_child(_target_mark(arena.hex_center(c.hex), false))
	for hid: String in _views:
		_views[hid].set_faded(not hud.choice_heroes.is_empty() and not hud.choice_heroes.has(hid))
		# A tied, locked hero cannot be picked: its ball goes dull (Marko 2026-11-02).
		var locked: HeroState = state.hero(hid)
		_views[hid].set_dimmed(locked != null and locked.tie_turns > 0 and locked.is_on_map())
	# The same light on the hero chosen in Select, and on the ball a local player has to throw.
	var lit := PackedStringArray()
	for slot: Variant in hud.picks:
		lit.append(str(hud.picks[slot]))
	if state.phase == GameState.PHASE_ROLL and not state.awaiting_roll and not _runner.is_running() and not _sling.is_aiming():
		for slot: int in hud.local_slots:
			var a: HeroState = state.active_hero(slot)
			if a != null and engine.must_aim(state, slot):
				lit.append(a.id)
	for hid: String in lit:
		if _bodies.has(hid) and not hud.target_heroes.has(hid):
			_target_fx.add_child(_target_mark(_bodies[hid].global_position, true))
	# Start, nothing picked yet: every hero that can be activated pulses, so it is clear a hero
	# has to be picked and which (playtest 2026-10-30); locked or stunned ones stay dark.
	if state.phase == GameState.PHASE_START and _replay == null:
		for slot: int in hud.local_slots:
			if state.active.has(slot) or hud.picks.has(slot):
				continue
			for h: HeroState in engine.selectable_heroes(state, slot):
				if not _bodies.has(h.id) or lit.has(h.id):
					continue
				var mark: Node3D = _target_mark(_bodies[h.id].global_position, false)
				_target_fx.add_child(mark)
				var pulse: Tween = mark.create_tween().set_loops()
				pulse.tween_property(mark, "scale", Vector3(1.25, 1.0, 1.25), 0.45).set_trans(Tween.TRANS_SINE)
				pulse.tween_property(mark, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_SINE)


## A shot in a straight line (SHOT): from the hero that shoots a dashed line to every hero it may hit, whole and wider
## to the one under the mouse.
func _draw_shot_lines() -> void:
	var d: Dictionary = _local_decision()
	if hud.choice_heroes.is_empty() or str(d.get("kind", "")) != "hero" or not _bodies.has(str(d.get("from", ""))):
		return
	var im := ImmediateMesh.new()
	var from: Vector3 = _bodies[str(d["from"])].global_position
	from.y = 0.12
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _line_mat)
	for hid: String in hud.choice_heroes:
		if not _bodies.has(hid):
			continue
		var to: Vector3 = _bodies[hid].global_position
		to.y = 0.12
		var hot: bool = hid == _hovered
		var way: Vector3 = (to - from).normalized()
		var a: float = _bodies[str(d["from"])].radius() + 0.1
		var end: float = from.distance_to(to) - _bodies[hid].radius() - 0.1
		while a < end:
			var b: float = end if hot else minf(a + 0.35, end)
			MeshKit.ribbon(im, PackedVector3Array([from + way * a, from + way * b]), 0.2 if hot else 0.1, Palette.ACCENT if hot else Color(Palette.ACCENT, 0.8))
			a = b + 0.22
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	_target_fx.add_child(mi)


## Shows briefly on the hero a card just went on.
func _flash_target(hid: String, hold: float = 0.35) -> void:
	if not _bodies.has(hid):
		return
	var mark: Node3D = _target_mark(_bodies[hid].global_position, true)
	mark.set_meta("flash", true)
	_target_fx.add_child(mark)
	var t: Tween = mark.create_tween()
	t.tween_interval(hold)
	t.tween_property(mark, "scale", Vector3(1.4, 0.2, 1.4), 0.25)
	t.tween_callback(mark.queue_free)


func _target_mark(at: Vector3, chosen: bool, with_beam: bool = true) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(at.x, 0.0, at.z)
	var gold: Color = Color("ffd36a") if chosen else Palette.GOLD
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55 if chosen else 0.38
	cyl.bottom_radius = cyl.top_radius
	cyl.height = 6.0 if chosen else 4.5
	cyl.cap_top = false
	cyl.cap_bottom = false
	beam.mesh = cyl
	beam.position.y = cyl.height * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(gold, 0.0))
	grad.gradient.set_color(1, Color(gold, 0.85 if chosen else 0.55))
	grad.fill_from = Vector2(0, 0)
	grad.fill_to = Vector2(0, 1)
	grad.width = 4
	grad.height = 64
	bm.albedo_texture = grad
	beam.material_override = bm
	# The beam can be switched off (Settings, key B); the rings always show.
	if with_beam and GameSettings.beams():
		root.add_child(beam)
	else:
		beam.queue_free()
	for r: float in ([1.0, 0.7] if chosen else [0.85]):
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r
		torus.outer_radius = r + (0.12 if chosen else 0.09)
		ring.mesh = torus
		ring.scale = Vector3(1, 0.15, 1)
		ring.position.y = 0.04
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = MeshKit.unshaded(gold, false)
		root.add_child(ring)
	# The rings breathe.
	var t: Tween = root.create_tween().set_loops()
	t.tween_property(root, "scale", Vector3.ONE * 1.08, 0.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(root, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	return root


## Screenshot helper: starts choosing a hero for the first card that can go on two, or puts
## two of player 1's heroes in a battle-like spot so one can (a throwaway match).
func demo_targeting() -> void:
	_demo = true
	var p: PlayerState = state.player(0)
	if p.hand.is_empty() or state.heroes.size() < 2:
		return
	var a: HeroState = state.active_hero(0)
	var mine: Array[String] = []
	for h: HeroState in state.heroes:
		if h.owner == 0:
			mine.append(h.id)
	hud.target_slot = 0
	hud.target_cid = p.hand[0]
	hud.target_heroes = PackedStringArray(mine.slice(0, 2))
	hud.hover_hero = mine[0]
	_hovered = mine[0]
	hud.targeting_changed.emit()
	hud.refresh()
	if a != null and _bodies.has(a.id):
		cam.focus(_bodies[a.id].global_position, 16.0)


## Screenshot helper: as demo_targeting with two copies of the card side by side; the left
## one is being played (only it may lift, the aim line comes from it).
func demo_targeting_dupe() -> void:
	var p: PlayerState = state.player(0)
	if p.hand.size() < 3:
		return
	p.hand[2] = p.hand[0]
	demo_targeting()
	hud.target_index = 0
	hud.refresh()


# --- battles on the table (mockup HUD 4) -------------------------------------------------

## A red ring that breathes under each hero of the battle being fought.
func _refresh_battle_fx() -> void:
	# The rings come with the mouse (item 17, S1, Marko 2026-11-09/10): on a ball of a battle, every
	# ball of that battle, each in its own team's colour; the zone says the rest.
	# Only heroes still on the map: a KO or a ring-out mid-battle takes its ring away at once
	# (playtest 2026-11-06: the ring kept breathing where the ball had burst).
	# Nor a hero whose ball is not on its hex: knocked back, it flies and the rules move it only
	# when it has stopped (the ring breathed on where it had stood; review 2026-11-09).
	var ids := PackedStringArray()
	for hid: String in (_group_of(_hovered) if not _hovered.is_empty() else PackedStringArray()):
		var on: HeroState = state.hero(hid)
		if on != null and on.is_on_map() and not _ball_away(on):
			ids.append(hid)
	var key: String = "%s:%s" % [_battle_key(), ",".join(ids)]
	if key == _battle_fx_key:
		return
	_battle_fx_key = key
	for c: Node in _battle_fx.get_children():
		c.queue_free()
	for hid: String in ids:
		var h: HeroState = state.hero(hid)
		if h == null or not h.is_on_map() or not _bodies.has(hid):
			continue
		var root := Node3D.new()
		root.position = arena.hex_center(h.hex)
		var r: float = _bodies[hid].radius() + 0.35
		var team: Color = Palette.team(state.team_of(h.owner))
		for k: int in 2:
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = r + k * 0.22
			torus.outer_radius = torus.inner_radius + (0.13 if k == 0 else 0.05)
			ring.mesh = torus
			ring.scale = Vector3(1, 0.15, 1)
			ring.position.y = 0.05
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.material_override = MeshKit.unshaded(Color(team, 1.0 if k == 0 else 0.6), false)
			root.add_child(ring)
		_battle_fx.add_child(root)
		var t: Tween = root.create_tween().set_loops()
		t.tween_property(root, "scale", Vector3.ONE * 1.1, 0.55).set_trans(Tween.TRANS_SINE)
		t.tween_property(root, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_SINE)


## Screenshot helper (a throwaway match): player 1's first hero and the opponent's first stand
## close, and the battle phase fights them, with a second battle waiting.
func demo_battle() -> void:
	_demo = true
	var mine: Array[HeroState] = []
	var theirs: Array[HeroState] = []
	for h: HeroState in state.heroes:
		(mine if h.owner == 0 else theirs).append(h)
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	mine[0].zone = HeroState.ZONE_MAP
	mine[0].hex = mid
	theirs[0].zone = HeroState.ZONE_MAP
	theirs[0].hex = mid + Vector2i(2, -1)
	mine[1].zone = HeroState.ZONE_MAP
	mine[1].hex = mid + Vector2i(-4, 3)
	theirs[1].zone = HeroState.ZONE_MAP
	theirs[1].hex = mid + Vector2i(-3, 4)
	state.phase = GameState.PHASE_BATTLE
	state.battles = [{"heroes": [mine[0].id, theirs[0].id], "resolved": false, "winner_team": -1, "tie": false},
		{"heroes": [mine[1].id, theirs[1].id], "resolved": false, "winner_team": -1, "tie": false}]
	state.battle_index = 0
	# Not "": an empty highlight must still clear the last one (the setup zones stayed lit).
	_range_key = "-"
	_sync()



## Screenshot helper (after demo_battle): a card on each hero of the battle, the first one's undone.
func demo_undone() -> void:
	var ids: PackedStringArray = JsonUtil.as_strings(state.battles[state.battle_index].get("heroes", []))
	var played: Array = []
	for n: int in ids.size():
		var cid: String = ""
		for c: CardDef in db.catalog.cards.values():
			if c.type == "Action" and db.thumb(c.id) != null:
				cid = c.id
				if n == 0 or cid != str(JsonUtil.as_dict(played[0]).get("card", "")):
					break
		played.append({"card": cid, "hero": ids[n], "negated": n == 0})
		_ghost_card(cid, ids[n])
	state.battles[state.battle_index]["played"] = played
	_sync()


## Screenshot helper: Legions of the Dark Army asks one, two or three heroes of a battle for 1 HP (EB_PAY_HEROES), the
## picks already made (EB_PAY_PICKS, "10") and sent (EB_PAY_CONFIRM=1: prints what the heroes have after it).
func demo_pay_hp() -> void:
	demo_battle()
	var many: int = clampi(OS.get_environment("EB_PAY_HEROES").to_int(), 1, 3)
	var foe: HeroState = state.heroes_of(1)[0]
	var mine: Array[HeroState] = state.heroes_of(0)
	var ids: Array = []
	for i: int in many:
		var h: HeroState = mine[i]
		h.card_id = ["DQ1-007", "DQ1-006", "DQ1-009"][i]
		h.hp = [10, 8, 6][i]
		h.zone = HeroState.ZONE_MAP
		h.hex = foe.hex + ([Vector2i(-2, 1), Vector2i(-1, 2), Vector2i(-1, -1)] as Array[Vector2i])[i]
		ids.append(h.id)
	state.battles = [{"heroes": ids + [foe.id], "resolved": false, "winner_team": -1, "tie": false}]
	state.player(0).assists = PackedStringArray(["DQ1-071"])
	state.turn = maxi(state.turn, 1)
	hud.local_slots = PackedInt32Array([0])
	print("demo_pay_hp: ", engine.fx.use_ability(state, 0, "", "DQ1-071", 0))
	_sync()
	# The band of the battle goes first.
	while not hud.pay_window_open():
		await get_tree().process_frame
	hud.demo_pay_picks(OS.get_environment("EB_PAY_PICKS"), OS.get_environment("EB_PAY_CONFIRM") == "1")
	await get_tree().create_timer(0.6).timeout
	print("demo_pay_hp: ", mine.slice(0, many).map(func(h: HeroState) -> String: return "%s HP %d PWR %d" % [h.card_id, h.hp, engine.stat(state, h, "pwr")]), " waiting ", state.pending.size())


## Screenshot helper: player 1's first hero is a ghost ball this turn (Levizoom), seen from close up, the second one
## beside it as it always is.
func demo_ghost_ball() -> void:
	_demo = true
	var mid: Vector2i = arena.hex_at(Vector3.ZERO)
	for n: int in 2:
		var h: HeroState = state.heroes_of(0)[n]
		h.zone = HeroState.ZONE_MAP
		h.hex = mid + Vector2i(n * 2, 0)
	state.phase = GameState.PHASE_PREROLL
	state.heroes_of(0)[0].statuses["ghost"] = 1
	cam.focus(arena.hex_center(mid), 9.0)
	_sync()


## Screenshot helper: the mouse on the first chip under player 1's first hero (after a demo that puts one there).
func demo_chip_hover() -> void:
	hud.refresh()
	await get_tree().process_frame
	hud.demo_chip_tip()


## Screenshot helper (after demo_battle): the side of `team` gets `power` in all for this phase,
## as a card would give it, so the tug at the top moves.
func demo_tug(team: int, power: int) -> void:
	var ids: Array[HeroState] = []
	for id: String in JsonUtil.as_strings(state.battles[state.battle_index].get("heroes", [])):
		var h: HeroState = state.hero(id)
		if h != null and state.team_of(h.owner) == team:
			ids.append(h)
			h.phase_bonus.clear()
	var now: int = 0
	for h: HeroState in ids:
		now += engine.stat(state, h, "pwr")
	ids[0].phase_bonus["pwr"] = power - now
	hud.refresh()


## Screenshot helper (after demo_battle): the ability tabs of both battle heroes open, the bar between them.
func demo_tug_tabs() -> void:
	for slot: int in 2:
		for id: String in JsonUtil.as_strings(state.battles[state.battle_index].get("heroes", [])):
			var h: HeroState = state.hero(id)
			if h != null and h.owner == slot:
				state.active[slot] = h.id
				for c: CardDef in db.catalog.of_type("Evolution"):
					if h.evolutions.is_empty() and c.effects.any(func(e: FxEffect) -> bool: return e.optional and e.cond != "WIN"):
						h.evolutions.append(c.id)
				break
	hud.refresh()


func demo_tug_blue() -> void:
	demo_tug(0, 6000)
	demo_tug(1, 3000)


func demo_tug_red() -> void:
	demo_tug(0, 3000)
	demo_tug(1, 6000)


func demo_tug_near() -> void:
	demo_tug(0, 5000)
	demo_tug(1, 4000)


func demo_tug_level() -> void:
	demo_tug(0, 4000)
	demo_tug(1, 4000)


## Screenshot helper (playtest 2026-11-06): demo_battle, then the opponent's hero in the first battle
## is knocked out; its battle ring must go with its ball.
func demo_battle_ko() -> void:
	demo_battle()
	var h: HeroState = state.hero(JsonUtil.as_strings(state.battles[0].get("heroes", []))[1])
	h.hp = 0
	h.zone = HeroState.ZONE_KO
	_sync()

# --- battle camera (mockup HUD 5) ---------------------------------------------------------

## As each battle starts the camera flies to it (Settings → Display); when the battles are
## over it goes back to the table.
func _update_battle_cam(now: bool = false) -> void:
	# The match is over: the camera stays where the end is told from (_end_moment).
	if state.is_over():
		return
	var ids: PackedStringArray = _current_battle()
	# A new turn never starts on the battle camera (Marko 2026-11-13: after a tie it stayed into the next turn).
	if state.turn != _cam_turn:
		_cam_turn = state.turn
		if ids.is_empty() and hud.battle_cam:
			_cam_battle_key = ""
			hud.battle_cam = false
			cam.reset_view()
			hud.refresh()
			return
	if ids.is_empty():
		if not _cam_battle_key.is_empty():
			_cam_battle_key = ""
			if hud.battle_cam:
				# Stay on the last battle a moment, so its end can be seen, then back to the table.
				_leave_cam_later()
		return
	var key: String = "%s:%s" % [_battle_key(), ",".join(ids)]
	if key == _cam_battle_key:
		return
	var from_another: bool = not _cam_battle_key.is_empty()
	_cam_battle_key = key
	if GameSettings.battle_cam_auto():
		# From one battle to the next: a moment on the one just fought first.
		if from_another and hud.battle_cam and not now:
			await get_tree().create_timer(1.2).timeout
			if key != _cam_battle_key:
				return
		_frame_battle(ids)
		hud.refresh()


## A knockback out of a battle (item 30 step 2, C; Marko 2026-11-11: always follow, the C key and the next battle
## bring the battle camera back): the battle camera keeps the battle's balls in the frame while the knocked one
## flies, widening as it must; if it goes over the edge it stays there while Evil Bochet's hand takes it, then goes
## to the whole table for the way back.
func _follow_knockback() -> void:
	var ids: PackedStringArray = _current_battle()
	if not hud.battle_cam or ids.is_empty():
		return
	var knocked: Array[String] = []
	for k: Dictionary in state.pending_knockbacks:
		knocked.append(str(k.get("hero", "")))
	var caught: String = ""
	while caught.is_empty():
		await get_tree().process_frame
		# The player took the camera, or the match moved on.
		if not hud.battle_cam or state.is_over() or not is_inside_tree():
			return
		for id: String in knocked:
			if _bochet != null and _bochet.catching(id):
				caught = id
		if not caught.is_empty():
			break
		if not _runner.is_running() and not _launching:
			# It stopped on the table: the battle camera stays where it is.
			return
		var points: Array[Vector3] = []
		for id: String in ids:
			if _bodies.has(id) and arena.area_at(_bodies[id].global_position) != BallWorld.Area.VOID:
				points.append(_bodies[id].global_position)
		if points.is_empty():
			continue
		var mid := Vector3.ZERO
		for q: Vector3 in points:
			mid += q
		mid /= points.size()
		var spread: float = 0.0
		for q: Vector3 in points:
			spread = maxf(spread, Vector2(q.x - mid.x, q.z - mid.z).length())
		cam.focus(mid, clampf(spread * 2.0 + 10.0, 12.0, 34.0))
		cam.target.y = 1.0
	# Close while the hand has it at the edge; then the whole table, to see it brought back.
	while _bochet != null and _bochet.catching(caught) and hud.battle_cam:
		await get_tree().process_frame
	if hud.battle_cam and not state.is_over():
		hud.battle_cam = false
		cam.reset_view()
		hud.refresh()


## The camera on the battle's heroes, close enough that both fill the middle.
func _frame_battle(ids: PackedStringArray) -> void:
	var points: Array[Vector3] = []
	for hid: String in ids:
		if _bodies.has(hid):
			points.append(_bodies[hid].global_position)
	if points.is_empty():
		return
	var mid := Vector3.ZERO
	for p: Vector3 in points:
		mid += p
	mid /= points.size()
	var spread: float = 0.0
	for p: Vector3 in points:
		spread = maxf(spread, Vector2(p.x - mid.x, p.z - mid.z).length())
	# Low and close, from the side of the line between the fighters, so they stand next to
	# each other and fill the screen (Marko 2026-10-26). The view turns at most 65 degrees
	# away from the player's side of the table.
	cam.pitch = deg_to_rad(BATTLE_CAM_PITCH)
	if points.size() >= 2:
		var d := Vector2(points[1].x - points[0].x, points[1].z - points[0].z)
		if d.length() > 0.01:
			var n := Vector2(d.y, -d.x).normalized()
			if n.y < 0.0:
				n = -n
			cam.yaw = clampf(atan2(n.x, n.y), deg_to_rad(-65.0), deg_to_rad(65.0))
	cam.focus(mid, clampf(spread * 2.0 + 10.0, 12.0, 26.0))
	# Aim at the figures' middle, not their feet, so heads stay in the frame.
	cam.target.y = 1.0
	hud.battle_cam = true


## In a battle (the battle camera on it) its franchise's music, back to the match's after (Marko 2026-11-15,
## option C). The franchise is the set of the activated hero when he fights in it, else of the first one in it.
func _battle_music() -> void:
	if hud.battle_cam == _in_battle_music:
		return
	_in_battle_music = hud.battle_cam
	if not _in_battle_music:
		Sound.music(get_tree(), "match")
		return
	var ids: PackedStringArray = _current_battle()
	var pick: String = ""
	for slot: int in state.active:
		if ids.has(state.active[slot]):
			pick = state.active[slot]
			break
	if pick.is_empty() and not ids.is_empty():
		pick = ids[0]
	var h: HeroState = state.hero(pick) if not pick.is_empty() else null
	var set_code: String = h.card_id.get_slice("-", 0).to_lower() if h != null else ""
	Sound.music(get_tree(), ("battle_" + set_code) if not set_code.is_empty() else "battle", true)


## Key or switch: into the battle camera, or out to the table.
func _toggle_battle_cam() -> void:
	var ids: PackedStringArray = _current_battle()
	if hud.battle_cam or ids.is_empty():
		_leave_battle_cam()
		return
	_frame_battle(ids)
	hud.refresh()


func _leave_battle_cam() -> void:
	if not hud.battle_cam:
		return
	hud.battle_cam = false
	cam.reset_view()
	hud.refresh()


## Screenshot helper: the pause menu open.
func demo_pause() -> void:
	_demo = true
	_toggle_menu()


## Screenshot helper (a throwaway match): back to Select with player 1's second hero chosen.
func demo_pick() -> void:
	_demo = true
	state.phase = GameState.PHASE_START
	state.active.erase(0)
	var mine: Array[HeroState] = state.heroes_of(0)
	hud.picks[0] = mine[1].id
	_sync()


## Screenshot helper: every stage turned face up.
func demo_reveal() -> void:
	_demo = true
	for st: StageState in state.stages:
		st.revealed = true
	_sync()


## Back to the table after BATTLE_CAM_HOLD seconds, unless a battle has started again by then.
func _leave_cam_later() -> void:
	var t: SceneTreeTimer = get_tree().create_timer(BATTLE_CAM_HOLD * GameSettings.anim_scale())
	await t.timeout
	# Bands that still tell of the battle (a tie's, a lock's) hold it on the screen: wait for them, then go.
	# It used to give up when they outlasted the hold, and the camera stayed on the battle into the next turn
	# (Marko 2026-11-13, after a tie). A new battle on the way takes the camera itself (_cam_battle_key).
	while is_inside_tree() and not _current_battle().is_empty() and _cam_battle_key.is_empty():
		await get_tree().process_frame
	if not is_inside_tree() or not _cam_battle_key.is_empty():
		return
	if hud.battle_cam and not state.is_over():
		hud.battle_cam = false
		cam.reset_view()
		hud.refresh()


## A battle was decided: once the banner has had its moment, the winners light up.
func _on_battle_resolved(index: int, winner_team: int) -> void:
	# Fired rounds wait for the bands to go: behind them nobody would see where they end up.
	if not _rounds_fx.is_empty():
		_rounds_fx.battle_over()
		await get_tree().process_frame
		while is_inside_tree() and hud.is_announcing() and not _rounds_fx.is_empty():
			await get_tree().process_frame
		if not is_inside_tree():
			return
		if winner_team < 0:
			_rounds_fx.drop_all()
	if winner_team < 0 or index < 0 or index >= state.battles.size():
		return
	var ids: PackedStringArray = JsonUtil.as_strings(state.battles[index].get("heroes", []))
	await get_tree().create_timer((0.5 if _rounds_fx.is_empty() else 0.1) * GameSettings.anim_scale()).timeout
	# The blow: every loser a winner reaches takes the strongest winner's colour burst.
	var strongest: HeroState = null
	for hid: String in ids:
		var w: HeroState = state.hero(hid)
		if w != null and state.team_of(w.owner) == winner_team and _views.has(w.id) \
				and (strongest == null or engine.stat(state, w, "pwr") > engine.stat(state, strongest, "pwr")):
			strongest = w
	# The rounds go first, one after another, and the blow lands with the last.
	if not _rounds_fx.is_empty():
		var won := PackedStringArray()
		var lost := PackedStringArray()
		for hid: String in ids:
			var f: HeroState = state.hero(hid)
			if f != null and state.team_of(f.owner) == winner_team:
				won.append(hid)
			elif f != null:
				lost.append(hid)
		var secs: float = _rounds_fx.finish(won, lost)
		if secs > 0.0:
			await get_tree().create_timer(secs).timeout
	if strongest != null:
		for hid: String in ids:
			var l: HeroState = state.hero(hid)
			if l != null and state.team_of(l.owner) != winner_team and _views.has(l.id) and not l.is_ko():
				_views[l.id].struck_by(_views[strongest.id])
		# The blow, for the menu's idle preview of this match.
		get_tree().create_timer(0.25).timeout.connect(_highlight_shot)
	for hid: String in ids:
		var h: HeroState = state.hero(hid)
		if h != null and state.team_of(h.owner) == winner_team:
			_flash_target(hid, 1.1)


## Screenshot helper: the move timer at three seconds, so the clock and the safe moves show.
func demo_timer() -> void:
	state.settings.timer_seconds = 3


## Screenshot helper: every knockback goes through the physics, and the bots play both sides.
func demo_physics_kb() -> void:
	state.settings.knockback = "physics"
	demo_autoplay()


## Screenshot helper: player 1's first hero stands mid-map and takes a physics knockback of
## three hexes towards the far edge, so the hit, the bounce and the landing show.
func demo_kb_hit() -> void:
	_demo = true
	state.settings.knockback = "physics"
	var h: HeroState = state.heroes_of(0)[0]
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(11, 14)
	var other: HeroState = state.heroes_of(1)[0]
	other.zone = HeroState.ZONE_MAP
	other.hex = Hex.offset_to_axial(11, 11)
	_sync()
	engine.knockback(state, h, Hex.direction_towards(other.hex, h.hex) + 3, 3)
	_sync()


## A hero's ability goes off: its colour bursts on the ball and a wave runs out to its range
## (Purple: a toxic fog over it, Purple Haze; Marko 2026-11-02).
func _ability_fx(hero_id: String, _card_id: String) -> void:
	if _quiet or not _views.has(hero_id):
		return
	var h: HeroState = state.hero(hero_id)
	if h == null or not h.is_on_map():
		return
	var v: BallView = _views[hero_id]
	ColorFx.burst(v, v._style, v._hero_color, v.radius)
	var step: float = arena.hex_center(Hex.neighbor(h.hex, 0)).distance_to(arena.hex_center(h.hex))
	var reach: float = step * (float(engine.stat(state, h, "rng")) + 0.5)
	AbilityFx.play(arena, arena.hex_center(h.hex), reach, v._hero_color, v._style)


## Screenshot helper: the first hero of player 1 on the table, its ability going off.
func demo_ability_fx() -> void:
	demo_fx_place()
	var h: HeroState = state.heroes[0]
	_ability_fx(h.id, h.card_id)


## Screenshot helper: the End phase of demo_energy with one open stage under player 1's heroes:
## the energy goes in by itself and the HUD says so.
func demo_energy_auto() -> void:
	demo_energy()
	state.pending = []
	state.heroes_of(0)[1].zone = HeroState.ZONE_STRIP
	state.player(0).energy = 3
	state.energy_banked = false
	_sync()
	hud.refresh()
	engine._bank_energy(state)
	_sync()
	hud.refresh()


## Screenshot helper (after demo_dice): player 1 throws its dice.
func demo_dice_throw() -> void:
	for n: Node in hud.get_parent().get_children():
		if n is InitiativeDice:
			(n as InitiativeDice)._throw(0)


## Screenshot helper: the dice that pick who starts (a real match shows them on its own).
func demo_dice() -> void:
	_show_initiative()


## Screenshot helper: a physics knockback straight into a wall two hexes away.
func demo_kb_wall() -> void:
	_demo = true
	state.settings.knockback = "physics"
	var h: HeroState = state.heroes_of(0)[0]
	h.zone = HeroState.ZONE_MAP
	h.hex = Hex.offset_to_axial(11, 14)
	var w := WallState.new()
	w.id = "wall:demo"
	var at: Vector2i = h.hex
	for _i: int in 2:
		at = Hex.neighbor(at, 5)
	w.hexes.append(at)
	state.walls.append(w)
	_sync()
	engine.knockback(state, h, 5, 4)
	_sync()


## A local game of a Best of 3: started from the setup as part of the series (a continued or
## replayed match is not, even while a series is open).
func _local_series() -> bool:
	return net_role == "" and MatchSeries.current != null and JsonUtil.as_bool(_config.get("series", false))


## Starts the hold when a new phase (or turn) begins; dev and demo matches do not wait.
func _run_phase_hold(delta: float) -> void:
	var key: String = "%d|%s" % [state.turn, state.phase]
	if key != _held_phase:
		_held_phase = key
		_phase_hold = 0.0 if _demo or state.turn == 0 else PHASE_HOLD
	elif _phase_hold > 0.0:
		_phase_hold = maxf(0.0, _phase_hold - delta)
	# A core being spent is seen to its end before anyone goes on.
	_phase_hold = maxf(_phase_hold, _spend_busy)


## Filled hexes (a claimed stage in its owner's colour), on the marks layer.
func _fill(cells: Array[Vector2i], color: Color) -> void:
	_marks.surface_set_color(color)
	for a: Vector2i in cells:
		var c2: Vector2 = arena.map.to_world(a)
		for i: int in 6:
			var p0: Vector2 = c2 + Hex.corner(i - 1, tuning.hex_size) * 0.97
			var p1: Vector2 = c2 + Hex.corner(i, tuning.hex_size) * 0.97
			_marks.surface_add_vertex(Vector3(c2.x, 0.03, c2.y))
			_marks.surface_add_vertex(Vector3(p0.x, 0.03, p0.y))
			_marks.surface_add_vertex(Vector3(p1.x, 0.03, p1.y))


## Screenshot helper (2026-11-30): what the Team Bucciarati mechanics put on the table: a Mirror stage under
## its glass, a Ladybug Core and an Arrow Core, a Virus Cloud, a pair of Zippers and a soft wall.
func demo_jo1_table() -> void:
	_demo = true
	var st: StageState = state.stages[0]
	st.placed = true
	st.revealed = true
	st.wind_dir = 1
	st.terrain_override = "Mirror"
	st.center = Hex.offset_to_axial(8, 10)
	engine.place_special_core(state, CoreState.LADYBUG, Hex.offset_to_axial(12, 9))
	engine.place_special_core(state, CoreState.ARROW, Hex.offset_to_axial(13, 12))
	engine.place_cloud(state, 0, Hex.offset_to_axial(15, 9), "")
	var zerr: String = engine.place_zippers(state, 0, "", Hex.offset_to_axial(11, 11), Hex.offset_to_axial(16, 12))
	if not zerr.is_empty():
		push_warning("demo_jo1_table: zippers: " + zerr)
	engine.soften_wall(state, Hex.offset_to_axial(11, 8))
	_sync()
	cam.pitch = deg_to_rad(42.0)
	cam.focus(arena.hex_center(Hex.offset_to_axial(11, 10)), 20.0)


## Screenshot helper: four stages face up, one of each terrain (Ice, Ramp, Wind, Mud).
func demo_terrain() -> void:
	_demo = true
	var ids: Array[String] = ["Stage-001", "Stage-002", "Stage-003", "Stage-004"]
	var spots: Array[Vector2i] = [Vector2i(6, 9), Vector2i(11, 8), Vector2i(16, 9), Vector2i(11, 13)]
	for i: int in mini(4, state.stages.size()):
		var st: StageState = state.stages[i]
		st.card_id = ids[i]
		st.placed = true
		st.revealed = true
		st.wind_dir = 1
		st.center = Hex.offset_to_axial(spots[i].x, spots[i].y)
	_sync()
	cam.pitch = deg_to_rad(40.0)
	cam.focus(arena.hex_center(Hex.offset_to_axial(11, 10)), 22.0)


## Start: Roll / Stay under a ball of yours that can be picked: the hovered one, else the one
## picked (they stay there once chosen, Marko 2026-10-26). While the mouse is on the buttons
## they keep their ball.
func _update_ball_choice() -> void:
	if state == null or state.phase != GameState.PHASE_START:
		hud.hide_ball_choice(true)
		return
	if hud.ball_choice_has_mouse():
		# The mouse is on the buttons: they stay with their ball when the camera moves (WASD),
		# they no longer stay under the mouse (Marko 2026-11-01).
		var on: String = hud.ball_choice_hero()
		if _bodies.has(on):
			hud.show_ball_choice(on, cam.camera.unproject_position(_bodies[on].global_position) + Vector2(0, 34))
		return
	var id: String = _hovered if _choice_ok(_hovered) else ""
	if id.is_empty():
		for slot: int in hud.local_slots:
			var picked: String = str(hud.picks.get(slot, ""))
			if _choice_ok(picked):
				id = picked
	if id.is_empty():
		hud.hide_ball_choice()
		# Still showing (the mouse near it, or its grace): it keeps its ball all the same, so a
		# camera move (W / S) cannot leave it hanging where the ball was (Marko 2026-11-02).
		var shown: String = hud.ball_choice_hero()
		if _bodies.has(shown):
			hud.move_ball_choice(cam.camera.unproject_position(_bodies[shown].global_position) + Vector2(0, 34))
		return
	hud.show_ball_choice(id, cam.camera.unproject_position(_bodies[id].global_position) + Vector2(0, 34))


## A local hero that may be picked in Start now (its owner has not confirmed yet).
func _choice_ok(id: String) -> bool:
	if id.is_empty() or not _bodies.has(id):
		return false
	var h: HeroState = state.hero(id)
	if h == null or not hud.local_slots.has(h.owner) or state.active.has(h.owner):
		return false
	for x: HeroState in engine.selectable_heroes(state, h.owner):
		if x.id == h.id:
			return true
	return false


## Screenshot helper: Start, one hero picked, the mouse over another of your balls.
func demo_start_hover() -> void:
	demo_pick()
	var mine: Array[HeroState] = state.heroes_of(0)
	_set_hover(mine[2].id, true)


## Screenshot helper: the mouse on a hero panel (the middle one of player 1) during a turn.
func demo_panel_hover() -> void:
	demo_boards()
	var mine: Array[HeroState] = state.heroes_of(0)
	for i: int in mine.size():
		mine[i].zone = HeroState.ZONE_MAP
		mine[i].hex = Hex.offset_to_axial(7 + i * 4, 15)
	_sync()
	_set_hover(mine[1].id, true)


## Screenshot helper: as demo_start_hover, then the camera pans back (as keys W / S do): the
## Roll / Stay must stay under the ball.
func demo_start_hover_pan() -> void:
	demo_start_hover()
	cam._pan(Vector2(0, 8.0))


## Screenshot helper: the first stage (or core) to place is picked in the tray.
func demo_setup_picked() -> void:
	_demo = true
	var items: PackedStringArray = MatchHud.setup_items(state, state.setup_turn)
	if not items.is_empty():
		hud.setup_pick = items[0]
	hud.refresh()


## Screenshot helper: player 1's first hero carries two equipment cards.
func demo_equip() -> void:
	_demo = true
	var h: HeroState = state.heroes_of(0)[0]
	for c: CardDef in engine.catalog.of_type("Equipment"):
		if h.equipment.size() < 2:
			h.equipment.append(c.id)
	hud.hover_hero = h.id
	_sync()


## Screenshot helper: as demo_equip with three equipment cards on two heroes, no panel open.
func demo_equip_rest() -> void:
	_demo = true
	for h: HeroState in state.heroes_of(0).slice(0, 2):
		for c: CardDef in engine.catalog.of_type("Equipment"):
			if h.equipment.size() < 3:
				h.equipment.append(c.id)
	_sync()


## Screenshot helper: a hero evolves on the table (aura, EVO on its panel) and an evolution card
## waits upright in the hand of a Preroll card round.
func demo_evolved() -> void:
	_demo = true
	state.turn = maxi(state.turn, 3)
	state.phase = GameState.PHASE_PREROLL
	state.to_act = 0
	for evo: CardDef in engine.catalog.of_type("Evolution"):
		for h: HeroState in state.heroes_of(0):
			var base: CardDef = engine.catalog.get_card(h.card_id)
			if base == null or base.name != evo.hero:
				continue
			h.zone = HeroState.ZONE_MAP
			h.hex = Hex.offset_to_axial(state.settings.map_size / 2, state.settings.map_size / 2 + 3)
			_sync()
			h.evolutions.append(evo.id)
			state.player(0).hand.append(evo.id)
			cam.focus(arena.hex_center(h.hex), 14.0)
			_sync()
			return


## Screenshot helper: a Preroll card round with a hand and a graveyard.
func demo_piles() -> void:
	_demo = true
	state.phase = GameState.PHASE_PREROLL
	state.to_act = 0
	var p: PlayerState = state.player(0)
	while p.hand.size() < 7 and not p.deck.is_empty():
		p.hand.append(p.deck[0])
		p.deck.remove_at(0)
	for i: int in 3:
		p.graveyard.append(p.deck[0])
		p.deck.remove_at(0)
	# An evolution on top: landscape cards stand upright on the pile and in the window.
	var evos: Array[CardDef] = engine.catalog.of_type("Evolution")
	if not evos.is_empty():
		p.graveyard.append(evos[0].id)
	hud.local_slots = PackedInt32Array([0])
	_sync()


## Screenshot helper: the starting hand being dealt (Mulligan) right now.
func demo_deal() -> void:
	_demo = true
	state.phase = GameState.PHASE_MULLIGAN
	var p: PlayerState = state.player(0)
	while p.hand.size() < 5 and not p.deck.is_empty():
		p.hand.append(p.deck[0])
		p.deck.remove_at(0)
	p.mulligan_done = false
	hud.local_slots = PackedInt32Array([0])
	bots.erase(0)
	_sync()


## Screenshot helper: player 1's graveyard opened.
func demo_grave() -> void:
	demo_piles()
	hud.open_graveyard(0)


## Screenshot helper: the graveyard open, its latest card big over it (a right click on it).
func demo_grave_zoom() -> void:
	demo_grave()
	var grave: PackedStringArray = state.player(0).graveyard
	if not grave.is_empty():
		hud._show_big(grave[grave.size() - 1])


## Screenshot helper: the call-out of a tied battle.
func demo_tie() -> void:
	_demo = true
	var a: HeroState = state.heroes_of(0)[0]
	var b: HeroState = state.heroes_of(1)[0]
	state.event("battle_locked", {"heroes": [a.id, b.id], "turns": 1})
	_sync()


## Heroes locked in a tied battle (GDD 10): a thick dashed red link between them, the whole
## turn, so it is clear they are tied up and will fight again.
func _lock_links() -> bool:
	var drew: bool = false
	for a: HeroState in state.heroes:
		if a.tie_turns <= 0 or not a.is_on_map() or not _bodies.has(a.id):
			continue
		for lid: String in a.locked_with:
			var b: HeroState = state.hero(lid)
			# Each pair once.
			if b == null or not b.is_on_map() or b.id < a.id or not _bodies.has(b.id):
				continue
			var from: Vector3 = arena.hex_center(a.hex) + Vector3(0, 0.07, 0)
			var to: Vector3 = arena.hex_center(b.hex) + Vector3(0, 0.07, 0)
			# Shackles (Marko 2026-11-02): a ring on the ground round each ball, the chain between.
			for h: HeroState in [a, b]:
				_ground_ring(arena.hex_center(h.hex), _bodies[h.id].radius() * 1.35, 0.12, Palette.GOLD)
			var n: int = 9
			for i: int in n:
				if i % 2 == 1:
					continue
				var p0: Vector3 = from.lerp(to, float(i) / n)
				var p1: Vector3 = from.lerp(to, float(i + 1) / n)
				MeshKit.ribbon(_marks, PackedVector3Array([p0, p1]), 0.14, Palette.GOLD)
			drew = true
	return drew


## A flat ring on the table round `center`.
func _ground_ring(center: Vector3, radius: float, width: float, color: Color) -> void:
	var pts := PackedVector3Array()
	var n: int = 28
	for i: int in n + 1:
		var ang: float = TAU * float(i) / n
		pts.append(center + Vector3(cos(ang) * radius, 0.05, sin(ang) * radius))
	MeshKit.ribbon(_marks, pts, width, color)


## Screenshot helper: two heroes locked in a tied battle, Start of the next turn.
func demo_locked() -> void:
	_demo = true
	var a: HeroState = state.heroes_of(0)[0]
	var b: HeroState = state.heroes_of(1)[0]
	a.zone = HeroState.ZONE_MAP
	a.hex = Hex.offset_to_axial(10, 11)
	b.zone = HeroState.ZONE_MAP
	b.hex = Hex.offset_to_axial(12, 11)
	a.tie_turns = 1
	b.tie_turns = 1
	a.locked_with = PackedStringArray([b.id])
	b.locked_with = PackedStringArray([a.id])
	state.phase = GameState.PHASE_START
	_sync()


## Weather on the stages whose terrain is on (playtest 2026-10-30: a label was not what was
## meant, it should look like the mockup's snow): snow falls on Ice, mud bubbles on Mud, streaks
## blow along a Wind, embers rise from Fire. A Ramp is its hill. Kept between syncs so the particles do not restart.
func _refresh_terrain_fx() -> void:
	var want: Dictionary[String, bool] = {}
	for st: StageState in state.stages:
		if not st.placed or not st.revealed or world.terrain == null or _flying_stages.has(st.id):
			continue
		var kind: Terrain.Type = world.terrain.at(st.center)
		if kind != Terrain.Type.ICE and kind != Terrain.Type.MUD and kind != Terrain.Type.WIND and kind != Terrain.Type.FIRE:
			continue
		# The centre too: a stage that is moved (Key of Vearn) takes its snow, mud or wind along.
		var key: String = "%s|%d|%d|%s" % [st.id, kind, world.terrain.dir_of(st.center), st.center]
		want[key] = true
		if not _terrain_fx.has(key):
			var fx: Node3D = _terrain_effect(st, kind, world.terrain.dir_of(st.center))
			add_child(fx)
			_terrain_fx[key] = fx
	for key: String in _terrain_fx.keys():
		if not want.has(key):
			_terrain_fx[key].queue_free()
			_terrain_fx.erase(key)


func _terrain_effect(st: StageState, kind: Terrain.Type, dir: int) -> Node3D:
	var root := Node3D.new()
	root.position = arena.hex_center(st.center)
	var p := CPUParticles3D.new()
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var span: float = tuning.hex_size * 2.6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ramp := Gradient.new()
	match kind:
		Terrain.Type.ICE:
			# Flakes drift down over the stage and melt into the ice.
			p.amount = 70
			p.lifetime = 3.2
			p.emission_box_extents = Vector3(span, 0.2, span)
			p.position.y = 3.4
			p.direction = Vector3(0, -1, 0)
			p.spread = 18.0
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 0.9
			p.gravity = Vector3(0.08, -0.35, 0.04)
			var q := QuadMesh.new()
			q.size = Vector2(0.09, 0.09)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			q.surface_set_material(0, mat)
			p.mesh = q
			ramp.set_color(0, Color(1, 1, 1, 0.0))
			ramp.add_point(0.15, Color(1, 1, 1, 0.95))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.85, 0.95, 1.0, 0.0))
		Terrain.Type.MUD:
			# Slow brown bubbles that swell and pop.
			p.amount = 16
			p.lifetime = 1.6
			p.emission_box_extents = Vector3(span * 0.9, 0.0, span * 0.9)
			p.position.y = 0.05
			p.direction = Vector3.UP
			p.spread = 5.0
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.15
			p.gravity = Vector3.ZERO
			var s := SphereMesh.new()
			s.radius = 0.09
			s.height = 0.12
			s.radial_segments = 10
			s.rings = 5
			# A flat dark brown: the ramp's vertex colour came out pale over the stage art.
			mat.vertex_color_use_as_albedo = false
			mat.albedo_color = Color("3b2412")
			s.surface_set_material(0, mat)
			p.mesh = s
			var grow := Curve.new()
			grow.add_point(Vector2(0, 0.2))
			grow.add_point(Vector2(0.85, 1.4))
			grow.add_point(Vector2(1, 0.0))
			p.scale_amount_curve = grow
			ramp.set_color(0, Color("4a2f17", 0.95))
			ramp.set_color(1, Color("7a5634", 0.9))
		Terrain.Type.WIND:
			# Thin streaks racing the way the wind blows.
			var v: Vector2 = TerrainPhysics.wind_vector(dir).normalized()
			p.amount = 34
			p.lifetime = 0.9
			p.emission_box_extents = Vector3(span, 0.6, span)
			p.position.y = 0.7
			p.direction = Vector3(v.x, 0, v.y)
			p.spread = 4.0
			p.initial_velocity_min = 4.5
			p.initial_velocity_max = 6.5
			p.gravity = Vector3.ZERO
			p.particle_flag_align_y = true
			var bar := BoxMesh.new()
			bar.size = Vector3(0.025, 0.7, 0.025)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			bar.surface_set_material(0, mat)
			p.mesh = bar
			ramp.set_color(0, Color(0.8, 1.0, 0.95, 0.0))
			ramp.add_point(0.3, Color(0.85, 1.0, 0.97, 0.55))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.8, 1.0, 0.95, 0.0))
		Terrain.Type.FIRE:
			# Embers rise off the burning stage, flicker and go out.
			p.amount = 46
			p.lifetime = 1.8
			p.emission_box_extents = Vector3(span * 0.9, 0.05, span * 0.9)
			p.position.y = 0.08
			p.direction = Vector3.UP
			p.spread = 14.0
			p.initial_velocity_min = 0.6
			p.initial_velocity_max = 1.4
			p.gravity = Vector3(0.05, 0.25, 0.0)
			var q := QuadMesh.new()
			q.size = Vector2(0.08, 0.08)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			q.surface_set_material(0, mat)
			p.mesh = q
			var fade := Curve.new()
			fade.add_point(Vector2(0, 1.0))
			fade.add_point(Vector2(1, 0.3))
			p.scale_amount_curve = fade
			ramp.set_color(0, Color(1.0, 0.85, 0.3, 0.0))
			ramp.add_point(0.12, Color(1.0, 0.7, 0.2, 0.95))
			ramp.add_point(0.6, Color(1.0, 0.35, 0.08, 0.7))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.6, 0.1, 0.02, 0.0))
	p.color_ramp = ramp
	p.local_coords = false
	p.preprocess = p.lifetime
	root.add_child(p)
	p.emitting = true
	return root


## A card played on a hero comes down onto it as a see-through card (playtest 2026-10-30). In a
## battle they stay fanned beside the hero until the battle is over, so both sides see what went
## in; otherwise it fades after a moment.
func _ghost_card(card_id: String, hero_id: String) -> void:
	var tex: Texture2D = db.thumb(card_id) if db != null else null
	if tex == null or not _bodies.has(hero_id):
		return
	var at: Vector3 = _bodies[hero_id].global_position
	var in_battle: bool = state.phase == GameState.PHASE_BATTLE
	# A round fired in a battle circles its hero instead (RoundsFx, pick S2).
	if in_battle and _is_round(card_id):
		_rounds_fx.add(hero_id, card_id)
		_mark_undone.call_deferred()
		return
	var n: int = 0
	for g: Dictionary in _ghosts:
		if str(g["hero"]) == hero_id:
			n += 1
	var card := Sprite3D.new()
	card.texture = tex
	card.pixel_size = 1.5 / maxf(float(tex.get_height()), 1.0)
	card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	card.no_depth_test = true
	card.render_priority = 5
	card.modulate = Color(1, 1, 1, 0.0)
	# Fanned beside the hero, one step out per card already there.
	var rest := at + Vector3(1.1 + 0.55 * n, 1.9, -0.2 * n)
	card.position = rest + Vector3(0, 2.2, 0)
	card.add_to_group("ghost_cards")
	add_child(card)
	var t: Tween = card.create_tween().set_parallel(true)
	t.tween_property(card, "position", rest, 0.45 * GameSettings.anim_scale()).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "modulate:a", 0.82, 0.3 * GameSettings.anim_scale())
	# An evolution comes and goes at once, also in a battle (Marko 2026-11-09: it stood over its own
	# hero for the whole fight; the figure itself already shows it). The other cards pile up as before.
	var def: CardDef = engine.catalog.get_card(card_id)
	if in_battle and not (def != null and def.type == "Evolution"):
		_ghosts.append({"node": card, "hero": hero_id, "battle": state.battle_index, "turn": state.turn, "card": card_id})
		_mark_undone.call_deferred()
		return
	var out: Tween = card.create_tween()
	out.tween_interval(1.6 * GameSettings.anim_scale())
	out.tween_property(card, "modulate:a", 0.0, 0.4)
	out.tween_callback(card.queue_free)


## A card undone in the battle being fought stays by its hero, grey and stamped UNDONE (Marko 2026-12-21: it looked as
## if it still counted). Read from the battle's list, so a guest, a replay and a card undone the moment it is played
## all show it.
func _mark_undone() -> void:
	if state.battle_index < 0 or state.battle_index >= state.battles.size():
		return
	var undone: Dictionary[String, int] = {}
	for p: Variant in JsonUtil.as_array(state.battles[state.battle_index].get("played", [])):
		var x: Dictionary = JsonUtil.as_dict(p)
		if JsonUtil.as_bool(x.get("negated", false)):
			var k: String = "%s|%s" % [x.get("card", ""), x.get("hero", "")]
			undone[k] = undone.get(k, 0) + 1
	for k: String in undone:
		var parts: PackedStringArray = k.split("|")
		var fell: int = _rounds_undone.get(k, 0)
		if _is_round(parts[0]) and undone[k] > fell:
			_rounds_fx.drop(parts[1], parts[0], undone[k] - fell)
			_rounds_undone[k] = undone[k]
	for g: Dictionary in _ghosts:
		var k: String = "%s|%s" % [g.get("card", ""), g["hero"]]
		if undone.get(k, 0) <= 0:
			continue
		undone[k] -= 1
		if g.has("undone") or not is_instance_valid(g["node"]):
			continue
		g["undone"] = true
		var node: Sprite3D = g["node"]
		_stamp_undone(node)


func _stamp_undone(card: Sprite3D) -> void:
	var img: Image = card.texture.get_image()
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	img.adjust_bcs(0.55, 0.9, 0.0)
	var px: Vector2i = img.get_size()
	var vp := SubViewport.new()
	vp.size = px
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var pic := TextureRect.new()
	pic.texture = ImageTexture.create_from_image(img)
	pic.size = Vector2(px)
	vp.add_child(pic)
	hud.add_stamp(pic, "UNDONE", int(px.x * 0.23), -14.0, Vector2(px) * 0.5)
	card.add_child(vp)
	card.texture = vp.get_texture()
	var t: Tween = card.create_tween()
	t.tween_property(card, "scale", Vector3.ONE * 1.18, 0.1 * GameSettings.anim_scale())
	t.tween_property(card, "scale", Vector3.ONE, 0.18 * GameSettings.anim_scale())


## A token that may be played any number at once is a round of a gun.
func _is_round(card_id: String) -> bool:
	var c: CardDef = engine.catalog.get_card(card_id)
	return c != null and c.token and c.effects.any(func(e: FxEffect) -> bool: return e.has_verb("SALVO"))


## Battle ghosts go once their battle is over (another battle, another phase or turn).
func _clear_ghosts() -> void:
	if not _rounds_fx.is_empty() and (state.phase != GameState.PHASE_BATTLE or state.battle_index < 0 or state.battle_index >= state.battles.size() \
			or JsonUtil.as_bool(state.battles[state.battle_index].get("resolved", false))):
		_rounds_fx.battle_over()
	if state.phase != GameState.PHASE_BATTLE:
		_rounds_undone.clear()
	var keep: Array[Dictionary] = []
	for g: Dictionary in _ghosts:
		var node: Sprite3D = g["node"]
		if not is_instance_valid(node):
			continue
		var b: int = JsonUtil.as_int(g["battle"])
		var done: bool = state.phase != GameState.PHASE_BATTLE or state.turn != JsonUtil.as_int(g["turn"]) \
				or state.battle_index != b or (b >= 0 and b < state.battles.size() and JsonUtil.as_bool(state.battles[b].get("resolved", false)))
		if not done:
			keep.append(g)
			continue
		var t: Tween = node.create_tween()
		t.tween_interval(0.6 * GameSettings.anim_scale())
		t.tween_property(node, "modulate:a", 0.0, 0.35)
		t.tween_callback(node.queue_free)
	_ghosts = keep


## The table as the camera sees it, without the HUD, for the main menu's idle preview
## (playtest 2026-10-30: one picture of the end only). A second camera renders the same world
## once into its own viewport, so the screen does not flicker.
# --- bug reports (F8) ------------------------------------------------------------------------

## F8 (Marko 2026-12-13): the screen as it is, the last seconds before it, the match record up to now and the
## end of the log go into a new report in the shared folder at once (a crash right after keeps it); then the
## box asks for a note. The match waits under the box: a local one as under the pause menu, an online one
## paused for everyone (Marko 2026-12-13), resumed when the box closes.
func _open_bug() -> void:
	var shot: Image = get_viewport().get_texture().get_image()
	var clip: Array[Image] = []
	if GameSettings.bug_clip():
		clip = BugReporter.clip.frames.duplicate()
	var where: String = bug_where()
	var rec: MatchRecorder = recorder if recorder != null else (net_host.recorder if net_role == "host" and net_host != null else null)
	var info: Dictionary = BugReporter.base_info(where)
	info.merge({
		"cards_version": rec.record.cards_version if rec != null else 0,
		"match_created": rec.record.created if rec != null else "",
		"seat": "local" if net_role.is_empty() else net_role,
		"turn": state.turn,
		"phase": state.phase,
		"frame": rec.record.frame_count() - 1 if rec != null else -1,
		"players": _bug_players(),
		"log_tail": state.log.slice(maxi(0, state.log.size() - 40)),
	}, true)
	var base: String = _bug_base if not _bug_base.is_empty() else BugReports.root(db.root_dir if db != null else "")
	var dir: String = BugReports.create(base, BugReports.folder_name(Time.get_datetime_dict_from_system(), GameSettings.player_name()),
			info, shot, clip, rec.record.to_dict() if rec != null else {}, BugReports.log_tail())
	if dir.is_empty():
		hud.toast("Could not save the bug report", Palette.ACCENT)
		return
	var shot_tex: ImageTexture = ImageTexture.create_from_image(shot)
	var clip_tex: Array[Texture2D] = []
	for img: Image in clip:
		clip_tex.append(ImageTexture.create_from_image(img))
	_bugs.append({"dir": dir, "where": where, "note": "", "thumb": shot_tex})
	# Nothing goes on under it: no ball stays lit, no throw stays in the hand (as the pause menu).
	_set_hover("", true)
	if _sling.is_aiming():
		_sling.cancel()
		arena.set_grid_emphasis(false)
		_refresh_target_fx()
	_bug_box = BugBox.new()
	_bug_box.where = where
	_bug_box.shot = shot_tex
	_bug_box.clip = clip_tex
	_bug_pause_net(true)
	_bug_box.paused_text = "PAUSED" if net_role.is_empty() else ("PAUSED FOR EVERYONE" if _bug_paused_net or _net_paused() else "")
	_bug_box.corner = GameSettings.bug_corner()
	_bug_box.corner_top = _bug_corner_top
	_bug_box.z_index = 105
	var i: int = _bugs.size() - 1
	_bug_box.finished.connect(func(note: String) -> void:
		BugReports.set_note(dir, note)
		_bugs[i]["note"] = note
		_close_bug_box()
		hud.toast("Bug saved  ·  %d this match" % _bugs.size(), Palette.GOLD))
	_bug_box.deleted.connect(func() -> void:
		_close_bug_box()
		_delete_bug(i))
	hud.add_child(_bug_box)
	hud.set_bug_reports(_bugs)


## The end screen: a report opened big, its note edited, or deleted from there.
func _review_bug(i: int) -> void:
	if _bug_box != null or i < 0 or i >= _bugs.size():
		return
	var dir: String = str(_bugs[i]["dir"])
	_bug_box = BugBox.new()
	_bug_box.review = true
	_bug_box.where = str(_bugs[i]["where"])
	_bug_box.note = str(_bugs[i]["note"])
	var shot: Texture2D = BugReports.shot(dir)
	var thumb: Texture2D = _bugs[i]["thumb"]
	_bug_box.shot = shot if shot != null else thumb
	_bug_box.clip = BugReports.clip(dir)
	_bug_box.z_index = 105
	_bug_box.finished.connect(func(note: String) -> void:
		BugReports.set_note(dir, note)
		_bugs[i]["note"] = note
		_close_bug_box()
		hud.set_bug_reports(_bugs))
	_bug_box.deleted.connect(func() -> void:
		_close_bug_box()
		_delete_bug(i))
	hud.add_child(_bug_box)


func _delete_bug(i: int) -> void:
	if i < 0 or i >= _bugs.size():
		return
	BugReports.delete(str(_bugs[i]["dir"]))
	_bugs.remove_at(i)
	hud.set_bug_reports(_bugs)
	hud.toast("Bug report deleted", Palette.MUTED)


func _close_bug_box() -> void:
	if _bug_box != null:
		_bug_box.queue_free()
	_bug_box = null
	_bug_pause_net(false)


## Online: pauses the match for everyone when it was running (a spectator never does), and resumes it when this
## box paused it. A pause someone else made stays as it was.
func _bug_pause_net(on: bool) -> void:
	if net_role.is_empty() or hud.spectating:
		return
	if on:
		if _net_paused():
			return
		_bug_paused_net = true
	elif not _bug_paused_net:
		return
	else:
		_bug_paused_net = false
	if net_role == "host":
		net_host.set_paused(on, net_host.host_slot, "bug")
	else:
		net_client.send_pause(on, "bug")


func _net_paused() -> bool:
	return (net_role == "host" and net_host.paused) or (net_role == "client" and net_client.paused)


## "TURN 4 · BATTLE" (SETUP before the first turn); "PAUSE › SETTINGS · TURN 4 · BATTLE" over the pause menu,
## "REPLAY · …" in a replay and "END SCREEN" after the match (BugReporter asks for these two).
func bug_where() -> String:
	if state == null:
		return "MATCH"
	var at: String = "SETUP" if state.turn <= 0 else "TURN %d  ·  %s" % [state.turn, MatchHud._ribbon_phase(state.phase).to_upper()]
	if _replay != null:
		return "REPLAY  ·  " + at
	if state.is_over():
		return "END SCREEN"
	if _settings != null:
		return "PAUSE › SETTINGS  ·  " + at
	if _menu.visible:
		return "PAUSE  ·  " + at
	return at


## For a report BugReporter makes here (a replay, the end screen): the match it is about and its moment.
func bug_info() -> Dictionary:
	if state == null:
		return {}
	var rec: MatchRecord = _replay if _replay != null else (recorder.record if recorder != null else _net_record)
	var out: Dictionary = {"turn": state.turn, "phase": state.phase, "players": _bug_players(),
		"seat": "replay" if _replay != null else ("local" if net_role.is_empty() else net_role)}
	if rec != null:
		out["cards_version"] = rec.cards_version
		out["match_created"] = rec.created
		out["frame"] = _frame if _replay != null else rec.frame_count() - 1
		out["replay_record"] = rec.to_dict()
	return out


func _bug_players() -> Array:
	var out: Array = []
	for p: PlayerState in state.players:
		var heroes: Array = []
		for h: HeroState in state.heroes_of(p.slot):
			heroes.append(h.id)
		out.append({"slot": p.slot, "name": hud.player_name(p.slot), "bot": bots.has(p.slot), "heroes": heroes})
	return out


## Where the corner card may start: under the right column (heroes, the stage box folded or open, the counts),
## in the HUD's coordinates.
func _bug_corner_top() -> float:
	return hud.right_column_bottom()


func _highlight_shot() -> void:
	if _replay != null or _demo or not is_inside_tree():
		return
	# Without a window nothing is ever drawn: the wait below would never end, and Godot crashes on it at exit.
	if DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(960, 540)
	vp.world_3d = get_viewport().world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var eye := Camera3D.new()
	vp.add_child(eye)
	add_child(vp)
	eye.global_transform = cam.camera.global_transform
	eye.fov = cam.camera.fov
	eye.current = true
	await RenderingServer.frame_post_draw
	if is_instance_valid(vp):
		ReplayStore.save_highlight(vp.get_texture().get_image())
		vp.queue_free()
