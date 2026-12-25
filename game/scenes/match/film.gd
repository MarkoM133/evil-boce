class_name Film
## The pieces the full-screen announcements are drawn from (BattleBand, RingHand): time curves, slanted bands, words
## with their middle at a point, a hero as its figure or as a slanted picture, a core.

## The screen the announcements are laid out on; a wider or taller window keeps them in the middle.
const PAGE := Vector2(1600, 900)
## How much a band climbs over the page, and how far its ends lean.
const RISE: float = 46.0
const LEAN: float = 50.0
const BLACK := Color("121110")
const RIM := Color("3a352f")
const GREY := Color("b4ada1")
const HURT := Color("ff5a4a")


## A control drawn by a function.
class Ink extends Control:
	var d: Callable

	func _draw() -> void:
		d.call(self)


# --- time -------------------------------------------------------------------------------------------------------

static func ease01(t: float, from: float, takes: float) -> float:
	return clampf((t - from) / takes, 0.0, 1.0)


static func out_back(x: float) -> float:
	return 1.0 + 2.4 * pow(x - 1.0, 3) + 1.4 * pow(x - 1.0, 2)


static func smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


# --- bands ------------------------------------------------------------------------------------------------------

static func up(x: float) -> float:
	return -RISE * x / PAGE.x


static func tilt() -> float:
	return -rad_to_deg(atan(RISE / PAGE.x))


## A piece of a slanted band from `a` to `b`, between the heights `y0` and `y1`.
static func piece(a: float, b: float, y0: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(a + LEAN, y0 + up(a + LEAN)), Vector2(b + LEAN, y0 + up(b + LEAN)),
		Vector2(b - LEAN, y1 + up(b - LEAN)), Vector2(a - LEAN, y1 + up(a - LEAN))])


# --- things -----------------------------------------------------------------------------------------------------

static func layer(on: Control) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on.add_child(c)
	c.size = PAGE
	return c


static func ink(on: Control, d: Callable) -> Ink:
	var c := Ink.new()
	c.d = d
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	on.add_child(c)
	c.size = PAGE
	return c


static func wide(text: String, size_: int) -> float:
	return UiTheme.display_heavy().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x


## The biggest size up to `big` at which `text` is no wider than `room`.
static func fit(text: String, big: int, room: float) -> int:
	var s: int = big
	while s > 16 and wide(text, s) > room:
		s -= 1
	return s


## Words with their middle at `at`.
static func words(on: Control, text: String, size_: int, col: Color, at: Vector2, slanted: bool = true) -> Label:
	var l: Label = UiTheme.label(text, size_, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on.add_child(l)
	l.size = Vector2(1000.0, size_ * 1.4)
	l.pivot_offset = l.size * 0.5
	l.position = at - l.size * 0.5
	if slanted:
		l.rotation_degrees = tilt()
	return l


static func at_mid(c: Control, at: Vector2) -> void:
	c.position = at - c.size * 0.5


## The picture of `h` on its card, drawn into the shape `p`.
static func art_in(c: Control, p: PackedVector2Array, tex: Texture2D, tint: Color = Color.WHITE) -> void:
	if tex == null:
		c.draw_colored_polygon(p, Palette.SURFACE_2)
		return
	var box := Rect2(p[0], Vector2.ZERO)
	for v: Vector2 in p:
		box = box.expand(v)
	var reg: Rect2 = HeroSlice.portrait_region(tex, box.size.x / box.size.y, &"match")
	if not reg.has_area():
		reg = HeroSlice.card_art_region(tex, box.size.x / box.size.y)
	var uv := PackedVector2Array()
	for v: Vector2 in p:
		uv.append(reg.position + (v - box.position) / box.size * reg.size)
	c.draw_colored_polygon(p, tint, uv, tex)


static func art_of(hud: MatchHud, h: HeroState) -> Texture2D:
	if hud.db == null:
		return null
	var id: String = hud.engine.stat_card(h).id
	var tex: Texture2D = hud.db.large(id)
	return tex if tex != null else hud.db.thumb(id)


## A hero as a slanted picture with a rim in `rim`.
static func tile(on: Control, hud: MatchHud, h: HeroState, box: Vector2, rim: Color) -> Control:
	var tex: Texture2D = art_of(hud, h)
	var n: Control = ink(on, func(c: Control) -> void:
		var ln: float = box.y * 0.2
		c.draw_colored_polygon(PackedVector2Array([Vector2(ln - 8, -7), Vector2(box.x + 9, -7), Vector2(box.x - ln + 8, box.y + 7), Vector2(-9, box.y + 7)]), rim)
		art_in(c, PackedVector2Array([Vector2(ln, 0), Vector2(box.x, 0), Vector2(box.x - ln, box.y), Vector2(0, box.y)]), tex))
	n.size = box
	n.pivot_offset = box * 0.5
	return n


## A hero's figure, `tall` high, its feet at `feet`; its picture when it has no figure.
static func figure(on: Control, hud: MatchHud, h: HeroState, feet: Vector2, tall: float, flip: bool) -> Control:
	var tex: Texture2D = hud.db.sprite_of(hud.engine.stat_card(h).id) if hud.db != null else null
	if tex == null and hud.db != null:
		tex = hud.db.sprite_of(h.card_id)
	var img: Image = tex.get_image() if tex != null else null
	if img == null:
		var pic: Control = tile(on, hud, h, Vector2(tall * 0.72, tall * 0.78), Palette.team(hud.state.team_of(h.owner)))
		pic.position = feet - Vector2(pic.size.x * 0.5, pic.size.y + 8.0)
		pic.pivot_offset = Vector2(pic.size.x * 0.5, pic.size.y)
		return pic
	var used: Rect2i = img.get_used_rect()
	var part := AtlasTexture.new()
	part.atlas = tex
	part.region = Rect2(used)
	var s := TextureRect.new()
	s.texture = part
	s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	s.stretch_mode = TextureRect.STRETCH_SCALE
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.flip_h = flip
	on.add_child(s)
	s.size = Vector2(tall * used.size.x / maxf(1.0, used.size.y), tall)
	s.position = feet - Vector2(s.size.x * 0.5, tall)
	s.pivot_offset = Vector2(s.size.x * 0.5, tall)
	return s


## A core's face, `tall` high, with a black edge.
static func core(on: Control, kind: String, tall: float) -> Control:
	var tex: Texture2D = CoreLooks.face(kind)
	var box := Vector2(tall * 0.866, tall)
	var n: Control = ink(on, func(c: Control) -> void:
		var pts := PackedVector2Array()
		for i: int in 6:
			pts.append(box * 0.5 + Vector2.from_angle(PI / 6.0 + TAU * i / 6.0) * (tall * 0.5 + 3.0))
		c.draw_colored_polygon(pts, Color.BLACK)
		c.draw_texture_rect(tex, Rect2(Vector2.ZERO, box), false))
	n.size = box
	n.pivot_offset = box * 0.5
	return n


## Rays that fly out of a clash at `o`; `g` runs from 0 to 1.
static func burst(c: Control, o: Vector2, g: float, tall: float) -> void:
	if g <= 0.0 or g >= 1.0:
		return
	for i: int in 16:
		var d := Vector2.from_angle(TAU * (i + 0.5) / 16.0)
		if absf(d.y) < 0.4:
			continue
		var r: float = tall * 0.62 + 130.0 * (1.0 - pow(1.0 - g, 3))
		c.draw_line(o + d * r, o + d * (r + (84.0 if i % 2 else 48.0) * (1.0 - g)), Palette.GOLD if i % 2 else Color.WHITE, 9.0 * (1.0 - g) + 1.0, true)
