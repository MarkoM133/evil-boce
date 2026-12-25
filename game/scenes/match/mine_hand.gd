class_name MineHand
extends Control
## Planting a mine (GDD 10a, pick P1): once a core is picked, the six mines lie as cards where the hand was. A mine
## that may not be planted now is grey and says why. The match scene knows which core; this only says which mine.

signal picked(kind: String)
## The card under the mouse, "" when there is none.
signal hovered(kind: String)

const CARD := Vector2(150, 208)
const STEP: float = 158.0
## The two large ones lie a little apart.
const APART: float = 22.0
const GREY := Color(0.5, 0.5, 0.5, 0.55)
const SOFT := Color("cfc7ba")
const TONES: Dictionary[String, Color] = {"spikes": Color("5b626c"), "glue": Color("2f6b12"), "spring": Color("9a4a08"),
	"gulp": Color("4a2d8a"), "bomb": Color("8d120c"), "blast": Color("0b6378")}
const DOES: Dictionary[String, String] = {"spikes": "2 DMG to the Hero\nthat takes the Core", "glue": "The ball that takes\nthe Core stops here",
	"spring": "The ball that takes\nit bounces back", "gulp": "Bochet eats it, spits\nit out elsewhere",
	"bomb": "2 DMG to everyone\nwithin 2 spaces", "blast": "Everyone within 2\nspaces flies 3"}

## Screenshots: the card the mouse is on.
var demo_hot: String = ""

var _cards: Dictionary[String, Panel] = {}
var _why: Dictionary[String, String] = {}
var _open: float = 0.0
var _hot: String = ""
var _lift: Dictionary[String, float] = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Lays the cards out. `why`: kind -> why it may not be planted now ("" when it may).
func deal(why: Dictionary[String, String]) -> void:
	if not visible:
		_open = 0.0
	visible = true
	if why == _why and not _cards.is_empty():
		return
	_why = why.duplicate()
	for c: Panel in _cards.values():
		c.queue_free()
	_cards.clear()
	for kind: String in MatchSettings.MINE_KINDS:
		var card: Panel = _card(kind, str(why.get(kind, "")))
		add_child(card)
		_cards[kind] = card
	_pose()


func put_away() -> void:
	visible = false
	_set_hot("")


func hot() -> String:
	return _hot


func can_pick(kind: String) -> bool:
	return visible and _why.has(kind) and _why[kind].is_empty()


## Where card `i` lies.
func rest(i: int) -> Vector2:
	return Vector2(size.x * 0.5 - 488.0 + STEP * i + (APART if i > 3 else 0.0), size.y - 222.0 + 2.0 * absf(i - 2.5))


func _process(delta: float) -> void:
	if not visible:
		return
	_open = minf(_open + delta / 0.45, 1.0)
	var over: String = demo_hot
	if over.is_empty():
		var at: Vector2 = get_local_mouse_position()
		for i: int in MatchSettings.MINE_KINDS.size():
			var kind: String = MatchSettings.MINE_KINDS[i]
			# Its whole column down to the edge, so a card that rose does not slip from under the mouse.
			if Rect2(rest(i) - Vector2(0, 26.0 if kind == _hot else 0.0), Vector2(CARD.x, size.y)).has_point(at):
				over = kind
	_set_hot(over)
	for kind: String in _cards:
		var was: float = _lift.get(kind, 0.0)
		_lift[kind] = move_toward(was, 1.0 if kind == _hot and can_pick(kind) else 0.0, delta / 0.12)
	_pose()


func _set_hot(kind: String) -> void:
	if kind == _hot:
		return
	_hot = kind
	hovered.emit(kind)


func _pose() -> void:
	for i: int in MatchSettings.MINE_KINDS.size():
		var kind: String = MatchSettings.MINE_KINDS[i]
		var c: Panel = _cards.get(kind)
		if c == null:
			continue
		var k: float = 1.0 - pow(1.0 - clampf(_open * 1.6 - 0.12 * i, 0.0, 1.0), 3.0)
		var h: float = _lift.get(kind, 0.0)
		c.position = rest(i) + Vector2(0, 260.0 * (1.0 - k) - 26.0 * h)
		c.rotation_degrees = lerpf(-2.5, 0.0, h)
		c.scale = Vector2.ONE * (1.0 + 0.06 * h)
		c.z_index = 1 if h > 0.5 else 0
		var sb: StyleBoxFlat = c.get_theme_stylebox("panel")
		sb.border_color = Palette.GOLD if h > 0.5 else (TONES[kind].lightened(0.25) if can_pick(kind) else Color("3a3631"))
		sb.set_border_width_all(4 if h > 0.5 else 2)


func _card(kind: String, why: String) -> Panel:
	var c := Panel.new()
	var sb: StyleBoxFlat = UiTheme.box(Color("15120f"), 11, TONES[kind], 0, 0)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 7
	c.add_theme_stylebox_override("panel", sb)
	c.size = CARD
	c.pivot_offset = Vector2(CARD.x * 0.5, CARD.y)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.gui_input.connect(func(e: InputEvent) -> void:
		var b := e as InputEventMouseButton
		if b == null or not b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
			return
		c.accept_event()
		if can_pick(kind):
			picked.emit(kind))
	var top := Panel.new()
	var tb: StyleBoxFlat = UiTheme.box(TONES[kind], 0, Color(0, 0, 0, 0), 0, 0)
	tb.corner_radius_top_left = 9
	tb.corner_radius_top_right = 9
	top.add_theme_stylebox_override("panel", tb)
	top.position = Vector2(2, 2)
	top.size = Vector2(CARD.x - 4, 112)
	c.add_child(top)
	var pic: TextureRect = picture(kind, Vector2(134, 112))
	pic.position = Vector2(8, 2)
	c.add_child(pic)
	var name_: Label = UiTheme.label(CoreLooks.MINE_NAMES[kind], 26)
	_line(c, name_, 114.0)
	var does := Label.new()
	does.text = DOES[kind]
	does.add_theme_font_size_override("font_size", 13)
	does.add_theme_color_override("font_color", SOFT)
	does.add_theme_constant_override("line_spacing", -1)
	_line(c, does, 148.0)
	if not why.is_empty():
		for x: Node in c.get_children():
			(x as Control).modulate = GREY
		var no: UiShape = UiShape.chip(why, Color("0b0a09"), SOFT, 15, 26.0, 12.0)
		c.add_child(no)
		no.size = no.custom_minimum_size
		no.position = Vector2((CARD.x - no.size.x) * 0.5, 46)
	elif MatchSettings.BIG_MINES.has(kind):
		var large: UiShape = UiShape.chip("LARGE", Color("15120f"), Palette.FG, 13, 20.0, 9.0)
		c.add_child(large)
		large.position = Vector2(8, 8)
		large.size = large.custom_minimum_size
	for x: Node in c.get_children():
		(x as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func _line(to: Control, l: Label, y: float) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	to.add_child(l)
	l.position = Vector2(0, y)
	l.size = Vector2(CARD.x, l.get_combined_minimum_size().y)


## The mine itself, as it lies on the table.
static func picture(kind: String, box: Vector2) -> TextureRect:
	var vp := SubViewport.new()
	vp.size = Vector2i(box * 2.0)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var thing: Node3D = CoreLooks.mine(kind)
	thing.rotation.y = -0.25
	vp.add_child(thing)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("cfd6e6")
	env.environment.ambient_light_energy = 0.75
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var eye := Camera3D.new()
	eye.fov = 26.0
	vp.add_child(eye)
	eye.transform = Transform3D(Basis.IDENTITY, Vector3(0, 3.6, 4.1)).looking_at(Vector3(0, 0.34, 0))
	var t := TextureRect.new()
	t.add_child(vp)
	t.texture = vp.get_texture()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size = box
	return t
