class_name GraveDrawer
extends HeroSlice
## A graveyard as a drawer in its player's column, under the heroes (Marko 2026-12-17, picks B and L4): the heroes,
## the table and the other side stay in sight and the match goes on. Four cards a row, the newest first or grouped
## by tag; what in play counts this graveyard stands over them in gold, and the cards it counts have a gold rim.
## The HUD says where it stands (`top`, `low`) and fills it again when something changes.

## How much of it is on the screen; the rest hangs over the edge, so it has no slanted outer end.
const WIDTH: float = 374.0
const HANG: float = 24.0
const COLUMNS: int = 4
const CARD_W: float = 74.0
const GAP: float = 7.0
## The text and the cards stand this far from the screen's edge and from the colour edge.
const OUTER: int = 14
const INNER: int = 32
const SLIDE_TIME: float = 0.2
## Where the buttons stand under it, it still shows a row of cards.
const LEAST_H: float = 190.0
const DIMMED := Color(0.62, 0.62, 0.62)

var slot: int = -1
var by_tag: bool = false
var hud: MatchHud
## Between these two heights (in the HUD's coordinates); no taller than its cards need.
var top: float = 0.0
var low: float = 0.0
## 1: off the screen, 0: in its place.
var away: float = 1.0

var _col: VBoxContainer
var _head: VBoxContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _shown: String = ""
var _leaving: bool = false


func _init() -> void:
	super()
	art_w = 0.0
	bg = Palette.PANEL_SOLID
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", int(GAP))
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_col)
	_head = VBoxContainer.new()
	_head.add_theme_constant_override("separation", int(GAP))
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_child(_head)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_col.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", int(GAP))
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_list)


func setup(for_hud: MatchHud, for_slot: int, right: bool, tags: bool) -> void:
	hud = for_hud
	slot = for_slot
	by_tag = tags
	set_mirrored(right)
	content.add_theme_constant_override("margin_left", INNER if right else OUTER + int(HANG))
	content.add_theme_constant_override("margin_right", OUTER + int(HANG) if right else INNER)
	content.add_theme_constant_override("margin_top", 8)
	content.add_theme_constant_override("margin_bottom", 4)
	fill()


## Where it stands now; the HUD calls it every frame, the column above it changes height.
func place() -> void:
	var need: float = 12.0 + _head.get_combined_minimum_size().y + GAP + _list.get_combined_minimum_size().y + GAP
	size = Vector2(WIDTH + HANG, minf(need, maxf(low - top, LEAST_H)))
	var gone: float = (WIDTH + HANG) * away
	position = Vector2(hud.size.x - WIDTH + gone if mirrored else -HANG - gone, top)


func slide(on: bool, then: Callable) -> void:
	_leaving = not on
	if on:
		# The card pictures load in the first frame; a slide begun in it would be over by the second.
		await get_tree().process_frame
		await get_tree().process_frame
		if _leaving:
			return
	var t: Tween = create_tween()
	t.tween_property(self, "away", 0.0 if on else 1.0, SLIDE_TIME * GameSettings.anim_scale()) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if on else Tween.EASE_IN)
	t.tween_callback(then)


## Its contents, built again only when they changed; how far it is scrolled stays.
func fill() -> void:
	var s: GameState = hud.state
	var watch: Array[Dictionary] = hud.engine.fx.grave_watch(s, slot)
	var bars := PackedStringArray()
	var counted := PackedStringArray()
	for w: Dictionary in watch:
		var says: PackedStringArray = hud.grave_mark_words(w, slot)
		if says.is_empty():
			continue
		bars.append("%s   →   %s" % [says[0], says[1]])
		for tag: String in [str(w["tag"]), str(w["other"])] as Array[String]:
			if not tag.is_empty() and not counted.has(tag):
				counted.append(tag)
	var sizes: Array[int] = []
	var names := PackedStringArray()
	for p: PlayerState in s.players:
		sizes.append(p.graveyard.size())
		names.append(hud.player_name(p.slot))
	var now: String = str([s.player(slot).graveyard, by_tag, bars, counted, sizes, names])
	if now == _shown:
		return
	_shown = now
	color_edge = Palette.team(s.team_of(slot))
	queue_redraw()
	for box: Node in [_head, _list] as Array[Node]:
		for c: Node in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_head.add_child(_tabs(sizes))
	for text: String in bars:
		var bar := PanelContainer.new()
		bar.add_theme_stylebox_override("panel", UiTheme.slant(Palette.GOLD, 10, 1))
		bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(_fitted_label(text, 16, Color.BLACK, _inner_width() - 24.0))
		_head.add_child(bar)
	var left: Array[String] = []
	for i: int in range(s.player(slot).graveyard.size() - 1, -1, -1):
		left.append(s.player(slot).graveyard[i])
	if left.is_empty():
		_list.add_child(UiTheme.label("No cards yet", 20, Palette.DIM))
	elif by_tag:
		for g: Dictionary in groups(left, counted, hud.engine.catalog):
			var tag: String = g["tag"]
			var ids: Array[String] = g["cards"]
			# One counted tag has its gold line over it already.
			if not (counted.size() == 1 and counted.has(tag)):
				_list.add_child(UiTheme.label("%s  %d" % [tag.to_upper() if not tag.is_empty() else "NO TAG", ids.size()], 17,
						Palette.GOLD if counted.has(tag) else Palette.MUTED))
			_list.add_child(_grid(ids, counted))
	else:
		_list.add_child(_grid(left, counted))


## The cards by tag: the counted tags first, then always the tag most of the cards left have. A card is in one group
## only, and keeps its order there.
static func groups(cards: Array[String], counted: PackedStringArray, catalog: CardCatalog) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var left: Array[String] = cards.duplicate()
	var first: PackedStringArray = counted.duplicate()
	while not left.is_empty():
		var tag: String = ""
		if not first.is_empty():
			tag = first[0]
			first.remove_at(0)
		else:
			var tally: Dictionary[String, int] = {}
			for cid: String in left:
				var c: CardDef = catalog.get_card(cid)
				for t: String in c.traits if c != null else PackedStringArray():
					tally[t] = tally.get(t, 0) + 1
			for t: String in tally:
				if tag.is_empty() or tally[t] > tally[tag]:
					tag = t
		var mine: Array[String] = []
		var rest: Array[String] = []
		for cid: String in left:
			var c: CardDef = catalog.get_card(cid)
			if tag.is_empty() or (c != null and c.has_trait(tag)):
				mine.append(cid)
			else:
				rest.append(cid)
		left = rest
		if not mine.is_empty():
			out.append({"tag": tag, "cards": mine})
	return out


func to_top() -> void:
	_scroll.scroll_vertical = 0


func _inner_width() -> float:
	return WIDTH - OUTER - INNER


## Whose graveyard, the order, and ✕.
func _tabs(sizes: Array[int]) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var own: Array[Control] = [
		_tab("NEWEST", not by_tag, Palette.FG, func() -> void: hud.show_graveyard(slot, false)),
		_tab("BY TAG", by_tag, Palette.FG, func() -> void: hud.show_graveyard(slot, true)),
		_tab("✕", false, Palette.FG, func() -> void: hud.close_graveyard()),
	]
	var room: float = _inner_width() - 3.0 * (own.size() + sizes.size())
	for c: Control in own:
		room -= c.get_combined_minimum_size().x
	# Long names are cut so that the row fits; a short one leaves its room to the other.
	var wants: Array[float] = []
	for i: int in sizes.size():
		wants.append(_tab_width("%s  %d" % [hud.player_name(i).to_upper(), sizes[i]]))
	for i: int in sizes.size():
		var others: float = 0.0
		for j: int in sizes.size():
			if j != i:
				others += minf(wants[j], room / sizes.size())
		row.add_child(_tab(_cut(hud.player_name(i).to_upper(), "  %d" % sizes[i], room - others), i == slot,
				Palette.team(hud.state.team_of(i)), func() -> void: hud.show_graveyard(i, by_tag)))
	row.add_child(space)
	for c: Control in own:
		row.add_child(c)
	return row


static func _tab_width(text: String) -> float:
	return UiTheme.display_heavy().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 19.0


static func _cut(name_text: String, tail: String, most: float) -> String:
	if _tab_width(name_text + tail) <= most:
		return name_text + tail
	var keep: String = name_text
	while keep.length() > 1 and _tab_width(keep + "…" + tail) > most:
		keep = keep.left(-1)
	return keep + "…" + tail


func _tab(text: String, on: bool, tint: Color, pressed: Callable) -> Control:
	var b := PanelContainer.new()
	b.add_theme_stylebox_override("panel", UiTheme.slant(tint if on else Palette.SURFACE_2, 9, 2))
	var ink: Color = Palette.MUTED
	if on:
		ink = Color.BLACK if tint == Palette.FG else Palette.FG
	var l: Label = UiTheme.label(text, 15, ink)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.gui_input.connect(func(e: InputEvent) -> void:
		var m := e as InputEventMouseButton
		if m != null and m.pressed and m.button_index == MOUSE_BUTTON_LEFT:
			b.accept_event()
			pressed.call())
	return b


## A label in smaller letters when it must be to fit `most`.
static func _fitted_label(text: String, font_size: int, ink: Color, most: float) -> Label:
	var at: int = font_size
	while at > 10 and UiTheme.display_heavy().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, at).x > most:
		at -= 1
	var l: Label = UiTheme.label(text, at, ink)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _grid(ids: Array[String], counted: PackedStringArray) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", int(GAP))
	grid.add_theme_constant_override("v_separation", int(GAP))
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	for cid: String in ids:
		grid.add_child(_cell(cid, counted))
	return grid


func _cell(cid: String, counted: PackedStringArray) -> Control:
	var card: CardDef = hud.engine.catalog.get_card(cid)
	# The small image is three times as wide as this already.
	var tex: Texture2D = hud.db.thumb(cid) if hud.db != null else null
	var at := Vector2(CARD_W, roundf(CARD_W * MatchHud.CARD_SIZE.y / MatchHud.CARD_SIZE.x))
	var cell := Control.new()
	cell.custom_minimum_size = at
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	if card != null:
		cell.tooltip_text = hud._card_tip("%s\n%s" % [card.name, card.text])
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.texture = tex
	pic.size = at
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null and tex.get_width() > tex.get_height():
		# Upright, as in the hand.
		pic.size = Vector2(at.y, at.x)
		pic.rotation = PI * 0.5
		pic.position = Vector2(at.x, 0)
	pic.material = MatchHud.round_corners(pic.size.x / pic.size.y)
	cell.add_child(pic)
	var gold: bool = false
	for t: String in counted:
		gold = gold or (card != null and card.has_trait(t))
	if gold:
		var rim := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = Palette.GOLD
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(6)
		rim.add_theme_stylebox_override("panel", sb)
		rim.set_anchors_preset(Control.PRESET_FULL_RECT)
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(rim)
	elif not counted.is_empty():
		pic.modulate = DIMMED
	hud.zoomable(cell, cid)
	return cell
