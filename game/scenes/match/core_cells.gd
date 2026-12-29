class_name CoreCells
## What a hero carries, in its block (Marko 2026-12-24, picks U5 and E1): a slanted cell per place for a core with its
## sign and what it gives, and the Equipment as slanted pictures in the same row, with no empty places.

const VALUES: Dictionary[String, String] = {"pwr": "+3K", "dmg": "+3", "kb": "+3", "en": "+2", "again": "ROLL",
	"giant": "WT 4", "wave": "PUSH", "hand": "MOVE"}
## The sign of a core in its own colour, whoever holds it and whether it may be spent now or not. Bochet's: pale gold.
const SIGNS: Dictionary[String, Color] = {"pwr": Color("ffee00"), "dmg": Color("ff1a1a"), "kb": Color("4073ff"), "en": Color("f4b62a")}
const CUT: float = 7.0
const WIDE: float = 64.0
const TALL: float = 19.0
const BONE := Color("5d564c")
const LIT := Color("8d857a")


class Cell extends Control:
	var filled: bool = false
	var can: bool = false
	var hot: bool = false

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var p := PackedVector2Array([Vector2(CUT, 0), Vector2(w, 0), Vector2(w - CUT, h), Vector2(0, h)])
		if not filled:
			draw_colored_polygon(p, Color(0, 0, 0, 0.28))
			return
		draw_colored_polygon(p, Palette.GOLD if hot else (LIT if can else Color("4a453e")))
		if hot:
			return
		var e: float = 1.6 if can else 1.0
		draw_colored_polygon(PackedVector2Array([Vector2(CUT + e * 0.8, e), Vector2(w - e * 1.4, e),
			Vector2(w - CUT - e * 0.8, h - e), Vector2(e * 1.4, h - e)]), Color("0f0e0c"))


class Gear extends Control:
	var tex: Texture2D
	var region := Rect2()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var e: float = 1.3
		draw_colored_polygon(PackedVector2Array([Vector2(CUT, 0), Vector2(w, 0), Vector2(w - CUT, h), Vector2(0, h)]), LIT)
		var p := PackedVector2Array([Vector2(CUT + e, e), Vector2(w - e * 1.4, e), Vector2(w - CUT - e, h - e), Vector2(e * 1.4, h - e)])
		if tex == null:
			draw_colored_polygon(p, Color("0f0e0c"))
			return
		var uv := PackedVector2Array()
		for v: Vector2 in p:
			uv.append(region.position + Vector2(v.x / w, v.y / h) * region.size)
		draw_colored_polygon(p, Color.WHITE, uv, tex)


## A table combo that lasts (Marko 2026-12-27, pick M1): its cards in the block get a gold rim and a gold link from one
## to the next. It is a child of the last of them, so that it draws over them all.
class Links extends Control:
	var parts: Array[Control] = []
	## How much the pictures lean (0: upright small cards).
	var lean: float = CUT

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		(parts[0].get_parent() as Container).sort_children.connect(func() -> void: queue_redraw.call_deferred())

	func _draw() -> void:
		var to_me: Transform2D = get_global_transform().affine_inverse()
		var rects: Array[Rect2] = []
		for c: Control in parts:
			rects.append(to_me * c.get_global_rect())
		rects.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
		for i: int in rects.size():
			var r: Rect2 = rects[i]
			var p := PackedVector2Array([r.position + Vector2(lean, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(lean, 0), Vector2(r.position.x, r.end.y)])
			p.append(p[0])
			draw_polyline(p, Palette.GOLD, 2.0, true)
			if i > 0:
				var y: float = r.get_center().y
				var a := Vector2(rects[i - 1].end.x - lean * 0.5 - 1.0, y)
				var b := Vector2(r.position.x + lean * 0.5 + 1.0, y)
				draw_line(a, b, Color("131110"), 5.0)
				draw_line(a, b, Palette.GOLD, 2.5)


static func link(parts: Array[Control], lean: float) -> void:
	if parts.is_empty():
		return
	var l := Links.new()
	l.parts = parts
	l.lean = lean
	parts[parts.size() - 1].add_child(l)


## The place of one core; `kind` "" is an empty one. `can`: it may be spent now. `hot`: the mouse is on its card.
static func core(kind: String, can: bool, hot: bool) -> Control:
	var c := Cell.new()
	c.layout_direction = Control.LAYOUT_DIRECTION_LTR
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.custom_minimum_size = Vector2(WIDE, TALL)
	c.filled = not kind.is_empty()
	if kind.is_empty():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return c
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.tooltip_text = CoreLooks.NAMES.get(kind, kind)
	c.set_meta("kind", kind)
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = Vector2(9, 2.5)
	pic.size = Vector2(TALL - 5.0, TALL - 5.0)
	c.add_child(pic)
	var l: Label = UiTheme.label(str(VALUES.get(kind, "")), 12)
	l.position = Vector2(TALL + 6.0, 0)
	l.size = Vector2(WIDE - TALL - 8.0, TALL)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(l)
	light(c, can, hot)
	return c


## The mouse came onto the core's card beside the hand, or left it.
static func light(cell: Control, can: bool, hot: bool) -> void:
	var c := cell as Cell
	if c == null or not c.filled:
		return
	c.can = can
	c.hot = hot
	c.queue_redraw()
	var ink: Color = Color.BLACK if hot else (Palette.FG if can else Color("b9b2a8"))
	var kind: String = str(c.get_meta("kind"))
	var sign_ink: Color = ink if hot else SIGNS.get(kind, CoreLooks.PALE_GOLD)
	(c.get_child(0) as TextureRect).texture = CoreLooks.icon(kind, sign_ink, Palette.GOLD if hot else Color("0f0e0c"))
	(c.get_child(1) as Label).add_theme_color_override("font_color", ink)


## One Equipment of `count` a hero wears: the more of them, the narrower each.
static func gear(tex: Texture2D, count: int) -> Control:
	var g := Gear.new()
	g.layout_direction = Control.LAYOUT_DIRECTION_LTR
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.custom_minimum_size = Vector2(44.0 if count == 1 else (33.0 if count == 2 else 21.0), TALL)
	g.tex = tex
	if tex != null:
		g.region = HeroSlice.card_art_region(tex, g.custom_minimum_size.x / TALL)
	g.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return g
