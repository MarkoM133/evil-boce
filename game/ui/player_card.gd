class_name PlayerCard
extends PanelContainer
## One player's side before a match (Play setup, online lobby): the deck as three hero slices
## with ‹ › to flip through the saved decks (or Random), three stage tiles with the card images
## and two cores of each kind, each picked from a popup or left Random (GDD 7). Edits `loadout`
## and `deck_index` in place and says `changed`.

signal changed

const KIND_COLORS: Dictionary[String, Color] = {"Buff": Color("23b14d"), "Major": Color("f4b62a"), "Debuff": Color("e3120b")}
## A core's value colour in its picker tile, by family (as the core icons: Power gold, Damage red, Knockback blue).
const CORE_FAMILY_COLORS: Dictionary[String, Color] = {"Power": Color("f4c22f"), "Damage": Color("ff5a4a"), "Knockback": Color("4aa3ff")}
## The heroes stand tall (Marko 2026-11-08, from the mockups); the stages are a low row under them
## or, on a wide side, a column beside them, and then the heroes take the row's height too.
const PORTRAIT_H: float = 244.0
const STAGE_ROW_H: float = 70.0
const STAGE_BESIDE: Vector2 = Vector2(330, 88)
## A tile that stretches: its picture runs its whole width.
const ALL_PICTURE: float = 4096.0
## The picker of heroes and stages: its window, a stage card and a hero tile in its grid, the card shown big.
const PICKER_SIZE: Vector2 = Vector2(1340, 832)
const PICKER_STAGE: Vector2 = Vector2(170, 238)
const PICKER_HERO: Vector2 = Vector2(244, 134)
const PICKER_BIG_TALL: Vector2 = Vector2(386, 540)
const PICKER_BIG_WIDE: Vector2 = Vector2(480, 343)
const PICKER_COLORS: PackedStringArray = ["Red", "Cyan", "Blue", "Green", "Purple", "Yellow"]

var db: CardDb
var decks: Array[Dictionary] = []
## 0 = random, else decks[deck_index - 1].
var deck_index: int = 0
## Random deck: the hero picked for each of its three slots ("" = drawn; Marko 2026-10-26: every
## hero is picked on its own) and the deck built with them ({} = drawn when the match starts).
var chosen: PackedStringArray = PackedStringArray(["", "", ""])
var built: Dictionary = {}
## A random deck built after hero picks is shown only after BUILD / REROLL (the others stay "?").
var _show_built: bool = true
var loadout: Loadout = Loadout.new()
var team: int = 0
## Extra controls in the header (the opponent type in Play setup).
var header_extra: HBoxContainer
## Header and body together, to hide this side (the opponent's column in Play setup replaces it).
var side: VBoxContainer
## How wide the heroes are on a side that can go wide; 0 = they fill the side (no stages beside).
var heroes_width: float = 0.0
## How tall the heroes are with the stages under them; set before `setup` (the online room has less room).
var portrait_h: float = PORTRAIT_H
## 0 = the stages beside the heroes, 1 = under them (the default); the values between are the way there.
var split: float = 1.0

var _title: String = ""
## Chaos: deck, stages and cores are random and cannot be changed (set_locked_random).
var _locked: bool = false
## A series (Best of 3): the deck of game one stays; only stages and cores are picked again.
var _deck_locked: bool = false
## Draft: heroes and cards come from the draft; stages and cores are still picked here.
var _drafted: bool = false
## Said in the place of the core picks when nobody brings cores (spent cores); "" while they are picked here.
var _table_cores: String = ""
## Best of 3: the sideboard of the saved deck (up to 10, remembered by the deck's name), built
## before a series; in a series `swap_handler` opens the swap between games.
var sideboard: Dictionary = {}
var _sideboard_on: bool = false
var swap_handler: Callable = Callable()
var _body: VBoxContainer
var _popup: PopupPanel
## The picker of heroes and stages (_open_picker): {kind, slot, filter, color, search, shown} and its parts.
var _picker: Dictionary = {}
var _picker_head: HBoxContainer
var _picker_filters: HBoxContainer
var _picker_grid: ScrollContainer
var _picker_big: VBoxContainer
var _picker_hint: Label
var _sb: StyleBoxFlat
var _chip: UiShape
## Someone else's side, only shown (online lobby): {deck_name, heroes, stages, cores}, ids "" for random.
var _shown: Dictionary = {}
var _view_only: bool = false
var _portraits: HBoxContainer
var _beside: Control
var _below: Control


func setup(db_: CardDb, decks_: Array[Dictionary], title: String, team_: int, deck_name: String, start: Loadout) -> void:
	db = db_
	decks = decks_
	_title = title
	team = team_
	loadout = start
	deck_index = 0
	for i: int in decks.size():
		if str(decks[i]["name"]) == deck_name:
			deck_index = i + 1
	_sb = UiTheme.box(Palette.PANEL_SOLID, 0, Color(0, 0, 0, 0), 22, 18)
	_sb.border_color = Palette.team(team)
	_sb.border_width_top = 4
	add_theme_stylebox_override("panel", _sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	add_child(col)
	side = col
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	_chip = UiShape.chip(_title.to_upper(), Palette.team(team), Palette.FG, 22, 34.0, 18.0)
	head.add_child(_chip)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	header_extra = HBoxContainer.new()
	header_extra.add_theme_constant_override("separation", 4)
	head.add_child(header_extra)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	col.add_child(_body)
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UiTheme.box(Color(0.03, 0.03, 0.03, 0.98), 0, Palette.GOLD, 16, 14))
	add_child(_popup)
	_rebuild()


## A new name and team colour in the header (online: your seat is known after joining).
func set_header(title: String, team_: int) -> void:
	if title == _title and team_ == team:
		return
	_title = title
	team = team_
	_sb.border_color = Palette.team(team)
	queue_redraw()
	var head: Node = _chip.get_parent()
	var chip: UiShape = UiShape.chip(_title.to_upper(), Palette.team(team), Palette.FG, 22, 34.0, 18.0)
	head.add_child(chip)
	head.move_child(chip, 0)
	_chip.queue_free()
	_chip = chip


## Shows another player's picks without letting anyone change them: `picks_` is
## {deck_name, heroes, stages, cores} with "" (or no heroes) for random.
func show_only(picks_: Dictionary) -> void:
	if _view_only and picks_ == _shown:
		return
	_view_only = true
	_shown = picks_
	loadout = Loadout.new()
	var st: PackedStringArray = JsonUtil.as_strings(picks_.get("stages", []))
	var co: PackedStringArray = JsonUtil.as_strings(picks_.get("cores", []))
	for i: int in mini(st.size(), Loadout.STAGES):
		loadout.stages[i] = st[i]
	for i: int in mini(co.size(), loadout.cores.size()):
		loadout.cores[i] = co[i]
	_rebuild()


## This side's picks as the other players see them (see `show_only`).
func picks() -> Dictionary:
	var d: Dictionary = saved_deck()
	var heroes: PackedStringArray = JsonUtil.as_strings(d.get("heroes", []))
	# A random deck drawn after hero picks but not shown yet (no BUILD / REROLL): the other side sees
	# only the picked heroes, the drawn ones stay "?" as they do here (online playtest 2026-11-07:
	# the host saw the guest's drawn heroes the guest had not seen).
	if deck_index == 0 and not _show_built and not d.is_empty():
		heroes = chosen.duplicate()
	# Stages and cores are the player's secret until the match (online playtest 2026-11-07).
	return {"deck_name": str(d.get("name", "")), "heroes": heroes, "stages": [], "cores": [], "hidden": true}


## The random deck as it is now, to be remembered (GameSettings.random_deck); {} for a saved deck.
func random_state() -> Dictionary:
	if deck_index != 0 or _deck_locked or _drafted:
		return {}
	return {"chosen": Array(chosen), "built": built, "shown": _show_built}


## Back to a remembered random deck: the same hero picks and the same drawn deck. Heroes no longer
## in the cards are dropped (and the deck with them).
func restore_random(d: Dictionary) -> void:
	if d.is_empty() or deck_index != 0 or db == null:
		return
	var ids: PackedStringArray = JsonUtil.as_strings(d.get("chosen", []))
	if ids.size() != DeckCode.HERO_COUNT:
		return
	var ok: bool = true
	for i: int in ids.size():
		var c: CardDef = db.catalog.get_card(ids[i]) if not ids[i].is_empty() else null
		if not ids[i].is_empty() and (c == null or c.type != "Hero"):
			ids[i] = ""
			ok = false
	chosen = ids
	var b: Dictionary = JsonUtil.as_dict(d.get("built", {}))
	var heroes: PackedStringArray = JsonUtil.as_strings(b.get("heroes", []))
	var fits: bool = ok and not b.is_empty() and heroes.size() == DeckCode.HERO_COUNT
	for h: String in heroes:
		if db.catalog.get_card(h) == null:
			fits = false
	if fits:
		built = b
		_show_built = JsonUtil.as_bool(d.get("shown", true))
		_changed()
	elif not "".join(chosen).is_empty():
		_build_random(false)
	else:
		built = {}
		_changed()


## A series (Best of 3, GDD 13): this deck ({name, heroes, cards}) is played again; stages and
## cores are still the player's to pick.
func set_fixed_deck(d: Dictionary) -> void:
	_deck_locked = true
	deck_index = 0
	built = d
	chosen = PackedStringArray(["", "", ""])
	_rebuild()


## Draft (GDD 13): no deck to pick, the draft makes it. Says whether that changed anything.
func set_drafted(on: bool) -> bool:
	if on == _drafted:
		return false
	_drafted = on
	if on:
		deck_index = 0
		built = {}
		chosen = PackedStringArray(["", "", ""])
	_rebuild()
	return true


## Best of 3 before a series: the SIDEBOARD button for a saved deck.
func set_sideboard_mode(on: bool) -> void:
	if on == _sideboard_on:
		return
	_sideboard_on = on
	_load_sideboard()
	_rebuild()


func _load_sideboard() -> void:
	var d: Dictionary = saved_deck()
	sideboard = GameSettings.sideboard(str(d.get("name", ""))) if _sideboard_on and deck_index > 0 else {}


func _open_sideboard() -> void:
	var d: Dictionary = saved_deck()
	SideboardPanel.open_build(self, db, JsonUtil.as_strings(d.get("heroes", [])), JsonUtil.as_dict(d.get("cards", {})), sideboard,
		func(side: Dictionary) -> void:
			sideboard = side
			GameSettings.set_sideboard(str(d.get("name", "")), side)
			_changed())


func deck_fixed() -> bool:
	return _deck_locked


## Chaos (GDD 13): everything random, nothing to pick. Says whether that changed anything.
func set_locked_random(on: bool) -> bool:
	if on == _locked:
		return false
	_locked = on
	if on:
		deck_index = 0
		built = {}
		chosen = PackedStringArray(["", "", ""])
		loadout = Loadout.random()
	_rebuild()
	return true


## Whether this side brings its own cores (worn ones), or the game lays them for everyone and none are picked.
func set_core_rules(s: MatchSettings) -> void:
	var note: String = ""
	if s.spent_cores():
		note = "EIGHT ON THE TABLE FOR EVERYONE" if s.core_cap() > 0 else "NONE IN THIS MATCH"
	if note == _table_cores:
		return
	_table_cores = note
	_rebuild()


## The saved deck picked, the random deck built here, or {} for one drawn at the start.
func saved_deck() -> Dictionary:
	return decks[deck_index - 1] if deck_index > 0 and deck_index <= decks.size() else built


func _shown_deck_name() -> String:
	var n: String = str(_shown.get("deck_name", ""))
	return n if not n.is_empty() else "Random deck"


func deck_name() -> String:
	var d: Dictionary = saved_deck()
	return str(d["name"]) if not d.is_empty() else "Random deck"


## What keeps this side from starting: the deck rules for a saved deck, doubles in the picks.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var d: Dictionary = saved_deck()
	if not d.is_empty() and db != null:
		out.append_array(DeckCode.check(db.catalog, JsonUtil.as_strings(d["heroes"]), JsonUtil.as_dict(d["cards"])))
	if db != null:
		out.append_array(loadout.problems(db.catalog))
	if _sideboard_on and not sideboard.is_empty() and db != null:
		var sb_err: String = MatchSeries.sideboard_error(db.catalog, JsonUtil.as_strings(d.get("heroes", [])), sideboard)
		if not sb_err.is_empty():
			out.append("sideboard: " + sb_err)
	return out


func _rebuild() -> void:
	for c: Node in _body.get_children():
		c.queue_free()
	# Deck: name with arrows, then the three heroes.
	var deck_row := HBoxContainer.new()
	deck_row.add_theme_constant_override("separation", 8)
	_body.add_child(deck_row)
	var prev := Button.new()
	prev.text = "‹"
	prev.add_theme_font_size_override("font_size", 26)
	prev.tooltip_text = "Previous deck"
	prev.pressed.connect(func() -> void: _flip(-1))
	var fixed: bool = _view_only or _locked
	var deck_fixed_: bool = fixed or _deck_locked or _drafted
	if not deck_fixed_:
		deck_row.add_child(prev)
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_theme_constant_override("separation", 0)
	deck_row.add_child(name_box)
	var caption := HBoxContainer.new()
	caption.add_theme_constant_override("separation", 10)
	name_box.add_child(caption)
	caption.add_child(UiTheme.label("DECK", 13, Palette.GOLD))
	var name_l: Label = UiTheme.label("DRAFTED DECK" if _drafted else (_shown_deck_name().to_upper() if _view_only else deck_name().to_upper()), 28)
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_box.add_child(name_l)
	if _locked:
		var chaos: Label = UiTheme.label("CHAOS  ·  ALL RANDOM", 12, Palette.GOLD)
		chaos.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		caption.add_child(chaos)
	if _sideboard_on and deck_index > 0 and not _view_only:
		var sbb := Button.new()
		sbb.text = "SIDEBOARD  %d / %d" % [SideboardPanel._total(sideboard), MatchSeries.SIDEBOARD]
		sbb.add_theme_font_size_override("font_size", 12)
		sbb.custom_minimum_size = Vector2(0, 18)
		sbb.tooltip_text = "Best of 3: up to %d cards to swap in between games" % MatchSeries.SIDEBOARD
		sbb.pressed.connect(_open_sideboard)
		caption.add_child(sbb)
	if swap_handler.is_valid() and _deck_locked and not _view_only:
		var sw := Button.new()
		sw.text = "SWAP CARDS"
		sw.theme_type_variation = &"Gold"
		sw.add_theme_font_size_override("font_size", 12)
		sw.custom_minimum_size = Vector2(0, 18)
		sw.tooltip_text = "Swap up to %d cards with your sideboard before this game" % MatchSeries.SWAPS
		sw.pressed.connect(func() -> void: swap_handler.call())
		caption.add_child(sw)
	if _drafted:
		var dr: Label = UiTheme.label("DRAFT  ·  HEROES AND CARDS ARE DRAFTED", 12, Palette.GOLD)
		dr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		caption.add_child(dr)
	if _deck_locked:
		var same: Label = UiTheme.label("SERIES  ·  THE DECK STAYS", 12, Palette.GOLD)
		same.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		caption.add_child(same)
	# The web app's deck builder, on the right of the deck row (Marko 2026-10-26).
	if not _view_only and not _locked and not _deck_locked and not _drafted:
		var builder: Button = WebApp.link("DECK BUILDER", "decks/new", "Build or change decks in the web app; saved decks show here.")
		builder.add_theme_font_size_override("font_size", 14)
		builder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		deck_row.add_child(builder)
	if deck_index == 0 and not deck_fixed_:
		var roll := Button.new()
		roll.text = "REROLL" if not built.is_empty() and _show_built else "BUILD"
		roll.add_theme_font_size_override("font_size", 18)
		roll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		roll.tooltip_text = "Build a random deck now (with the heroes you picked, the rest drawn) and see it before the match"
		roll.pressed.connect(func() -> void: _build_random())
		deck_row.add_child(roll)
	var next := Button.new()
	next.text = "›"
	next.add_theme_font_size_override("font_size", 26)
	next.tooltip_text = "Next deck"
	next.pressed.connect(func() -> void: _flip(1))
	if not deck_fixed_:
		deck_row.add_child(next)
	_portraits = HBoxContainer.new()
	_portraits.add_theme_constant_override("separation", 4)
	var ids: PackedStringArray = JsonUtil.as_strings((_shown if _view_only else saved_deck()).get("heroes", []))
	for i: int in DeckCode.HERO_COUNT:
		var id: String = ids[i] if i < ids.size() else ""
		var pickable: bool = deck_index == 0 and not deck_fixed_
		if pickable and (id.is_empty() or not _show_built):
			id = chosen[i]
		_portraits.add_child(_hero_tile(id, pickable, i))
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 14)
	_body.add_child(mid)
	mid.add_child(_portraits)
	_beside = null
	if heroes_width > 0.0:
		_portraits.custom_minimum_size.x = heroes_width
		_beside = _stages_beside()
		mid.add_child(_beside)
	else:
		_portraits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_below = _stages_below()
	_body.add_child(_below)
	_layout_split()

	# Cores: two of each kind, on one line.
	var cores := HBoxContainer.new()
	cores.add_theme_constant_override("separation", 16)
	_body.add_child(cores)
	var cores_title: Label = UiTheme.label("CORES", 15, Palette.GOLD)
	cores_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cores.add_child(cores_title)
	if not _table_cores.is_empty():
		var note: Label = UiTheme.label(_table_cores, 13, Palette.MUTED, false)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cores.add_child(note)
	for k: int in (Loadout.CORE_KINDS.size() if _table_cores.is_empty() else 0):
		var lab: Label = UiTheme.label(Loadout.CORE_KINDS[k].to_upper(), 13, Palette.MUTED, false)
		lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cores.add_child(lab)
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 4)
		cores.add_child(pair)
		for j: int in Loadout.CORES_PER_KIND:
			pair.add_child(_core_button(k * Loadout.CORES_PER_KIND + j))
	if not fixed:
		var cores_gap := Control.new()
		cores_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cores.add_child(cores_gap)
		var all_random := Button.new()
		all_random.text = "ALL RANDOM"
		all_random.theme_type_variation = &"Ghost"
		all_random.add_theme_font_size_override("font_size", 15)
		all_random.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		all_random.pressed.connect(func() -> void:
			loadout = Loadout.random()
			_changed())
		cores.add_child(all_random)

	var probs: PackedStringArray = problems() if not _view_only else PackedStringArray()
	if not probs.is_empty():
		var warn := Label.new()
		warn.text = "Fix: " + "; ".join(probs)
		warn.add_theme_color_override("font_color", Palette.GOLD)
		warn.add_theme_font_size_override("font_size", 13)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.custom_minimum_size = Vector2(400, 0)
		_body.add_child(warn)


func _flip(step: int) -> void:
	deck_index = posmod(deck_index + step, decks.size() + 1)
	_load_sideboard()
	_changed()


func _changed() -> void:
	_rebuild()
	changed.emit()


## Moves the stages between beside the heroes (0) and under them (1); the heights add up the same
## at every step, so the side does not jump while it changes.
func set_split(t: float) -> void:
	split = t
	_layout_split()


func _layout_split() -> void:
	if _portraits == null:
		return
	_portraits.custom_minimum_size.y = lerpf(portrait_h + STAGE_ROW_H, portrait_h, split)
	_below.custom_minimum_size.y = STAGE_ROW_H * split
	_below.modulate.a = clampf((split - 0.35) / 0.65, 0.0, 1.0)
	if _beside != null:
		_beside.modulate.a = clampf(1.0 - split / 0.6, 0.0, 1.0)


## The stages as a column; the holder narrows with the side and clips what no longer fits.
func _stages_beside() -> Control:
	var holder := Control.new()
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	holder.add_child(col)
	col.add_child(UiTheme.label("STAGES", 15, Palette.GOLD))
	for i: int in Loadout.STAGES:
		col.add_child(_stage_tile(i, STAGE_BESIDE))
	return holder


## The stages as a row as wide as the heroes; the holder opens up to its height.
func _stages_below() -> Control:
	var holder := Control.new()
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.custom_minimum_size = Vector2(heroes_width, STAGE_ROW_H)
	holder.add_child(row)
	if heroes_width <= 0.0:
		row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for i: int in Loadout.STAGES:
		row.add_child(_stage_tile(i, Vector2(60, STAGE_ROW_H), true))
	return holder


## A hero of the deck as a tall slanted picture with its name; "?" for a random deck. In a random
## deck every slot is picked on its own: a click picks that hero, Random leaves it to the draw.
func _hero_tile(id: String, pickable: bool = false, slot: int = 0) -> Control:
	var s := HeroSlice.new()
	s.custom_minimum_size = Vector2(60, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.art_w = ALL_PICTURE
	s.set_mirrored(false)
	var card: CardDef = db.catalog.get_card(id) if db != null and not id.is_empty() else null
	s.art = db.thumb(id) if card != null else null
	s.art_region = HeroSlice.region_for(s.art)
	s.art_fallback = Palette.hero(card.color).darkened(0.3) if card != null else Palette.team(team).darkened(0.74)
	if card != null:
		s.color_edge = Palette.hero(card.color)
	s.mouse_filter = Control.MOUSE_FILTER_PASS
	if pickable and not id.is_empty() and slot < chosen.size() and chosen[slot] == id:
		var chip: UiShape = UiShape.chip("PICKED", Palette.GOLD, Color.BLACK, 13, 22.0, 8.0)
		chip.position = Vector2(26, 10)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(chip)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.content.add_child(col)
	if card != null:
		col.alignment = BoxContainer.ALIGNMENT_END
		var l: Label = UiTheme.label(card.name, 24)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		col.add_child(l)
		s.tooltip_text = "%s\n%s" % [card.name, card.text]
	else:
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var q: Label = UiTheme.label("?", 96, Palette.team(team).lightened(0.15))
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(q)
		if pickable:
			var hint: Label = UiTheme.label("PICK A HERO", 15, Palette.MUTED)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(hint)
		s.tooltip_text = "A random hero, drawn when the match starts"
	if pickable:
		s.tooltip_text = "Click to pick this hero (Random leaves it to the draw)\n\n" + s.tooltip_text
		s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		s.mouse_entered.connect(func() -> void:
			s.outline = Palette.GOLD
			s.queue_redraw())
		s.mouse_exited.connect(func() -> void:
			s.outline = Color(0, 0, 0, 0)
			s.queue_redraw())
		s.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
					and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_pick_hero(slot))
	return s


## A random deck with the heroes picked (the rest drawn), shown now and played as it is.
func _build_random(show: bool = true) -> void:
	_show_built = show
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	built = DeckCode.random_deck(db.catalog, rng, chosen)
	var names := PackedStringArray()
	for id: String in chosen:
		var c: CardDef = db.catalog.get_card(id) if not id.is_empty() else null
		if c != null:
			names.append(c.name)
	built["name"] = "Random · " + (", ".join(names) if not names.is_empty() else "rolled")
	_changed()


## A stage tile `tile` big; with `stretch` it takes an equal share of its row instead.
func _stage_tile(slot: int, tile: Vector2, stretch: bool = false) -> Control:
	var hidden: bool = _view_only and JsonUtil.as_bool(_shown.get("hidden", false))
	var t: Control = card_tile(db, loadout.stages[slot], tile, Callable() if _view_only or _locked else func() -> void: _pick_stage(slot),
		false, "?  HIDDEN" if hidden else "?  RANDOM")
	if stretch:
		var slice := t as HeroSlice
		slice.art_w = ALL_PICTURE
		slice.set_mirrored(false)
		slice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return t


## A card as a slanted picture tile (the art part of its image) with its name, and for a stage
## its terrain; "?" for none. Clicks call `on_click`; hover gives it a straw edge.
static func card_tile(db_: CardDb, id: String, tile: Vector2, on_click: Callable, used: bool = false, empty_label: String = "?  RANDOM") -> Control:
	var card: CardDef = db_.catalog.get_card(id) if db_ != null and not id.is_empty() else null
	var s := HeroSlice.new()
	s.custom_minimum_size = tile
	s.art_w = tile.x
	s.set_mirrored(false)
	s.art = db_.thumb(id) if card != null else null
	# A core is a hex token in the middle of a white card: the tile shows that token whole,
	# on the dark tile, not the top of the picture.
	var core_pic: Texture2D = s.art if card != null and card.type == "Core" else null
	if core_pic != null:
		s.art = null
	if s.art != null:
		s.art_region = Rect2(0.08, 0.09, 0.84, 0.42) if s.art.get_height() > s.art.get_width() else HeroSlice.region_for(s.art)
	s.art_fallback = Palette.SURFACE_2
	if core_pic != null:
		# Its value big, in its family's colour (Power gold, Damage red, Knockback blue).
		var family: String = card.core_family()
		var value: String = card.name.split(" ")[0]
		var tint: Color = CORE_FAMILY_COLORS[family] if CORE_FAMILY_COLORS.has(family) else Palette.FG
		var big: Label = UiTheme.label(value, 40, tint)
		big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		big.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		big.offset_bottom = -22
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(big)
	s.art_tint = Color(0.35, 0.35, 0.35) if used else Color(0.85, 0.85, 0.85)
	var clickable: bool = on_click.is_valid() and not used
	s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_FORBIDDEN if used else Control.CURSOR_ARROW
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.content.add_child(col)
	if card != null:
		if card.terrain != Terrain.Type.NONE:
			var chip: UiShape = UiShape.chip(Terrain.name_of(card.terrain).to_upper(), Palette.GOLD, Color.BLACK, 13, 20.0, 8.0)
			chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			col.add_child(chip)
		if core_pic != null:
			col.alignment = BoxContainer.ALIGNMENT_END
		var name_l: Label = UiTheme.label(card.core_family().to_upper() if core_pic != null else card.name, 15 if core_pic != null else 19)
		name_l.add_theme_color_override("font_outline_color", Color.BLACK)
		name_l.add_theme_constant_override("outline_size", 6)
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(name_l)
		s.tooltip_text = "Already picked" if used else "%s\n%s" % [card.name, card.text]
	else:
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(UiTheme.label(empty_label, 22, Palette.DIM))
		s.tooltip_text = "Hidden until the match" if empty_label.contains("HIDDEN") else "Random"
	s.mouse_entered.connect(func() -> void:
		if clickable:
			s.outline = Palette.GOLD
			s.queue_redraw())
	s.mouse_exited.connect(func() -> void:
		# A picked tile keeps its gold edge (`rest_outline`).
		s.outline = s.get_meta("rest_outline", Color(0, 0, 0, 0))
		s.queue_redraw())
	s.gui_input.connect(func(e: InputEvent) -> void:
		if clickable and e is InputEventMouseButton:
			var mb := e as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				on_click.call())
	return s


func _core_button(slot: int) -> Button:
	var kind: String = Loadout.core_kind(slot)
	var id: String = loadout.cores[slot]
	var card: CardDef = db.catalog.get_card(id) if db != null and not id.is_empty() else null
	var b := Button.new()
	b.flat = true
	b.custom_minimum_size = Vector2(44, 44)
	var empty := StyleBoxEmpty.new()
	for st: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, empty)
	var color: Color = KIND_COLORS.get(kind, Palette.FG)
	# The picked core's value on it (playtest 2026-10-30: B / M / D told nothing).
	var d: UiShape = UiShape.make(UiShape.Kind.DIAMOND, color if card != null else Color(0, 0, 0, 0), Vector2(40, 40),
		_core_short(card) if card != null else "?", 12 if card != null else 18, Color.BLACK if card != null else Palette.DIM)
	if card == null:
		d.outline = Color(color, 0.7)
	d.position = Vector2(2, 2)
	b.add_child(d)
	b.tooltip_text = ("%s core: %s\n%s" % [kind, card.name, card.text]) if card != null else "%s core: random" % kind
	if not _view_only and not _locked:
		b.pressed.connect(_open_core_picker)
	else:
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW
	return b


# --- pickers ----------------------------------------------------------------------------

## One hero slot of a random deck: a hero (not one picked in another slot) or Random. With a
## hero picked the deck is built now; all Random goes back to a deck drawn at the start.
func _pick_hero(slot: int) -> void:
	_open_picker("Hero", slot)


func _pick_stage(slot: int) -> void:
	_open_picker("Stage", slot)


## One window for the three places (Marko 2026-11-27, mockup pickers: A + B with the head H2). On top the three
## places as picture tiles, the one being picked gold, and DONE. Under them the cards on the left, whole stage cards
## or hero pictures, with filters (a stage's terrain; a hero's set and colour) and a search; on the right the card
## under the pointer, big. A click picks the card for the open place and moves on to the next one still left to
## the draw. The window was one grid per place, which twelve stages outgrew.
func _open_picker(kind: String, slot: int) -> void:
	_picker = {"kind": kind, "slot": slot, "filter": "", "color": "", "search": "", "shown": "-"}
	for c: Node in _popup.get_children():
		c.queue_free()
	var room: Vector2 = get_viewport_rect().size * 0.94
	var size_ := Vector2(minf(PICKER_SIZE.x, room.x), minf(PICKER_SIZE.y, room.y))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_popup.add_child(col)
	_picker_head = HBoxContainer.new()
	_picker_head.add_theme_constant_override("separation", 12)
	col.add_child(_picker_head)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	left.add_child(bar)
	_picker_filters = HBoxContainer.new()
	_picker_filters.add_theme_constant_override("separation", 6)
	_picker_filters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_picker_filters)
	var search := LineEdit.new()
	search.placeholder_text = "Search a name…"
	search.custom_minimum_size = Vector2(210, 0)
	search.clear_button_enabled = true
	search.text_changed.connect(func(t: String) -> void:
		_picker["search"] = t.strip_edges()
		_fill_picker_grid())
	bar.add_child(search)
	_picker_grid = ScrollContainer.new()
	_picker_grid.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_picker_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_picker_grid)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size = Vector2(PICKER_BIG_WIDE.x + 20.0, 0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(right)
	_picker_big = VBoxContainer.new()
	_picker_big.add_theme_constant_override("separation", 8)
	_picker_big.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(_picker_big)
	_picker_hint = UiTheme.label("", 14, Palette.MUTED, false)
	_picker_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_picker_hint)
	_fill_picker_head()
	_fill_picker_filters()
	_fill_picker_grid()
	_picker_show("")
	_popup.size = Vector2i.ZERO
	_popup.popup_centered(Vector2i(size_))


## Takes a part's children out now. Only queued to be freed they stand beside the new ones for a frame, and the
## window grows to hold both and does not shrink back.
func _picker_empty(part: Node) -> void:
	for c: Node in part.get_children():
		part.remove_child(c)
		c.queue_free()


func _picker_is_stage() -> bool:
	return str(_picker.get("kind", "")) == "Stage"


## The three picks the picker fills: the stages of the loadout, or the heroes of a random deck.
func _picker_picks() -> PackedStringArray:
	return loadout.stages if _picker_is_stage() else chosen


## The cards the grid shows now: the kind, less what the filters and the search leave out; heroes in the order of
## the sets.
func _picker_cards() -> Array[CardDef]:
	var out: Array[CardDef] = []
	var filter: String = str(_picker["filter"])
	var color: String = str(_picker["color"])
	var search: String = str(_picker["search"])
	for c: CardDef in db.catalog.of_type(str(_picker["kind"])):
		if not filter.is_empty() and _picker_group(c) != filter:
			continue
		if not color.is_empty() and c.color != color:
			continue
		if not search.is_empty() and not c.name.containsn(search):
			continue
		out.append(c)
	if not _picker_is_stage():
		# A series together (where its first set stands), its sets in their order, then the cards.
		var series: PackedStringArray = db.catalog.series_order()
		var sets: Array = db.catalog.set_names.keys()
		var place := func(c: CardDef) -> int:
			var at: int = series.find(db.catalog.series_of(c.id))
			var set_at: int = sets.find(CardCatalog.set_of(c.id))
			return (at if at >= 0 else 999) * 1000 + (set_at if set_at >= 0 else 999)
		out.sort_custom(func(x: CardDef, y: CardDef) -> bool:
			var px: int = place.call(x)
			var py: int = place.call(y)
			return px < py if px != py else x.id < y.id)
	return out


## What a card is filtered by: a stage's terrain ("None" for none), a hero's series (its set's name when the set
## names no series).
func _picker_group(c: CardDef) -> String:
	if c.type == "Stage":
		return Terrain.name_of(c.terrain) if c.terrain != Terrain.Type.NONE else "None"
	return db.catalog.series_of(c.id)


func _picker_slot(slot: int) -> void:
	_picker["slot"] = slot
	_fill_picker_head()
	_fill_picker_grid()
	_picker_show("")


## The card for the open place ("" = Random), then on to the next place still left to the draw.
func _picker_set(id: String) -> void:
	var slot: int = JsonUtil.as_int(_picker["slot"])
	if _picker_is_stage():
		loadout.stages[slot] = id
		_changed()
	else:
		chosen[slot] = id
		if "".join(chosen).is_empty():
			built = {}
			_changed()
		else:
			# The other slots stay "?" (playtest 2026-10-30): the deck is drawn now but only
			# shown after BUILD or REROLL.
			_build_random(false)
	if not id.is_empty():
		var picks: PackedStringArray = _picker_picks()
		for i: int in picks.size():
			if picks[i].is_empty():
				_picker["slot"] = i
				break
	_fill_picker_head()
	_fill_picker_grid()
	_picker_show("")


## The three places as picture tiles, as on the side they belong to; the open one gold, with PICKING.
func _fill_picker_head() -> void:
	_picker_empty(_picker_head)
	var picks: PackedStringArray = _picker_picks()
	var word: String = str(_picker["kind"]).to_upper()
	var open_slot: int = JsonUtil.as_int(_picker["slot"])
	for i: int in picks.size():
		var slot: int = i
		var open: bool = i == open_slot
		var t := card_tile(db, picks[i], Vector2(240, 88), func() -> void: _picker_slot(slot)) as HeroSlice
		t.art_w = ALL_PICTURE
		t.set_mirrored(false)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if open:
			t.outline = Palette.GOLD
			t.outline_width = 4.0
			t.set_meta("rest_outline", Palette.GOLD)
		var chip: UiShape = UiShape.chip("%s %d%s" % [word, i + 1, "  ·  PICKING" if open else ""], Palette.GOLD if open else Color(0.07, 0.07, 0.07),
			Color.BLACK if open else Palette.MUTED, 13, 20.0, 8.0)
		chip.position = Vector2(18, 7)
		t.add_child(chip)
		_picker_head.add_child(t)
	var done := Button.new()
	done.text = "DONE"
	done.theme_type_variation = &"Gold"
	done.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	done.pressed.connect(func() -> void: _popup.hide())
	_picker_head.add_child(done)
	_picker_hint.text = "Click a card to pick it for %s %d" % [word, open_slot + 1]


## The filters over the grid: ALL and a chip per terrain the stages have, or per series the heroes come from, and
## for heroes a diamond per colour.
func _fill_picker_filters() -> void:
	_picker_empty(_picker_filters)
	var groups: Array[String] = []
	var colors: Array[String] = []
	for c: CardDef in db.catalog.of_type(str(_picker["kind"])):
		if not groups.has(_picker_group(c)):
			groups.append(_picker_group(c))
		if not colors.has(c.color):
			colors.append(c.color)
	if _picker_is_stage():
		var terrains: Array[String] = ["None", "Ice", "Ramp", "Wind", "Mud", "Fire", "Mirror"]
		groups.sort_custom(func(x: String, y: String) -> bool: return terrains.find(x) < terrains.find(y))
	else:
		var order: PackedStringArray = db.catalog.series_order()
		groups.sort_custom(func(x: String, y: String) -> bool:
			return (order.find(x) if order.has(x) else 999) < (order.find(y) if order.has(y) else 999))
	var filter: String = str(_picker["filter"])
	var options: Array[String] = [""]
	options.append_array(groups)
	for g: String in options:
		var value: String = g
		var text: String = "ALL" if g.is_empty() else ("NO TERRAIN" if g == "None" else g.to_upper())
		var on: bool = filter == g
		var chip: UiShape = UiShape.chip(text, Palette.FG if on else Palette.SURFACE_2, Color.BLACK if on else Palette.MUTED, 16, 32.0, 14.0)
		_picker_clicks(chip, func() -> void:
			_picker["filter"] = value
			_fill_picker_filters()
			_fill_picker_grid())
		_picker_filters.add_child(chip)
	if _picker_is_stage():
		return
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	_picker_filters.add_child(gap)
	var color: String = str(_picker["color"])
	for name: String in PICKER_COLORS:
		if not colors.has(name):
			continue
		var value: String = name
		var dot: UiShape = UiShape.make(UiShape.Kind.DIAMOND, Palette.hero(name), Vector2(26, 26))
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.tooltip_text = name
		if color == name:
			dot.outline = Palette.FG
			dot.outline_width = 3.0
		elif not color.is_empty():
			dot.modulate.a = 0.4
		_picker_clicks(dot, func() -> void:
			_picker["color"] = "" if str(_picker["color"]) == value else value
			_fill_picker_filters()
			_fill_picker_grid())
		_picker_filters.add_child(dot)


## Makes a drawn shape a button: a hand over it, a left click calls `on_click`.
func _picker_clicks(shape: Control, on_click: Callable) -> void:
	shape.mouse_filter = Control.MOUSE_FILTER_STOP
	shape.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	shape.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
				and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			on_click.call())


## The cards: Random first, then whole stage cards (their effect can be read, playtest 2026-10-30) or hero
## pictures. One picked in another place is dim and says where; the open place's own pick is gold. The pointer
## over a card shows it big.
func _fill_picker_grid() -> void:
	_picker_empty(_picker_grid)
	var stage: bool = _picker_is_stage()
	var grid := GridContainer.new()
	grid.columns = 4 if stage else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_picker_grid.add_child(grid)
	var picks: PackedStringArray = _picker_picks()
	var slot: int = JsonUtil.as_int(_picker["slot"])
	var tile_size: Vector2 = PICKER_STAGE + Vector2(14, 14) if stage else PICKER_HERO
	grid.add_child(card_tile(db, "", tile_size, func() -> void: _picker_set("")))
	for c: CardDef in _picker_cards():
		var id: String = c.id
		var at: int = picks.find(id)
		var used: bool = at >= 0 and at != slot
		var pick := func() -> void: _picker_set(id)
		var tile: Control
		if stage and db.thumb(id) != null:
			tile = _whole_card(id, pick, used, at == slot)
		else:
			tile = card_tile(db, id, tile_size, pick, used)
			if at == slot:
				(tile as HeroSlice).outline = Palette.GOLD
				tile.set_meta("rest_outline", Palette.GOLD)
		tile.mouse_entered.connect(func() -> void: _picker_show(id))
		if at >= 0:
			# On a layer of its own: a whole card is a container and would stretch the tag over the card.
			var over := Control.new()
			over.mouse_filter = Control.MOUSE_FILTER_IGNORE
			over.set_anchors_preset(Control.PRESET_FULL_RECT)
			var tag: UiShape = UiShape.chip("PICKED %d" % (at + 1), Palette.GOLD, Color.BLACK, 13, 20.0, 8.0)
			tag.position = Vector2(10, 8)
			over.add_child(tag)
			tile.add_child(over)
		grid.add_child(tile)


## The card shown big on the right ("" = the open place's pick, else the first card of the grid): its whole
## picture, and for a hero its ability's name and text under it.
func _picker_show(id: String) -> void:
	if id.is_empty():
		id = _picker_picks()[JsonUtil.as_int(_picker["slot"])]
	if id.is_empty():
		var first: Array[CardDef] = _picker_cards()
		id = first[0].id if not first.is_empty() else ""
	if id == str(_picker["shown"]):
		return
	_picker["shown"] = id
	_picker_empty(_picker_big)
	var card: CardDef = db.catalog.get_card(id) if not id.is_empty() else null
	if card == null:
		return
	var tex: Texture2D = db.large(id)
	if tex == null:
		tex = db.thumb(id)
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = PICKER_BIG_TALL if tex.get_height() > tex.get_width() else PICKER_BIG_WIDE
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_picker_big.add_child(pic)
	if card.type != "Hero":
		return
	var ability: String = card.ability_name(0)
	if not ability.is_empty():
		var name_l: Label = UiTheme.label(ability.to_upper(), 20, Palette.GOLD)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_picker_big.add_child(name_l)
	if not card.text.is_empty():
		var text_l := Label.new()
		text_l.text = card.text
		text_l.add_theme_font_size_override("font_size", 15)
		text_l.add_theme_color_override("font_color", Palette.FG)
		text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text_l.custom_minimum_size = Vector2(PICKER_BIG_WIDE.x - 20.0, 0)
		_picker_big.add_child(text_l)


## All six cores in one window (playtest 2026-10-30: one window per slot was awkward): a row per
## kind, two picks each. A click picks a core (the older pick of the row makes room when both
## are taken) or drops a picked one; RANDOM leaves the row to the draw.
func _open_core_picker() -> void:
	for c: Node in _popup.get_children():
		c.queue_free()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_popup.add_child(col)
	col.add_child(UiTheme.label("CORES", 28))
	var hint := Label.new()
	hint.text = "Two of each kind. Click to pick or drop one; ROLL picks two at random. A row with nothing picked is drawn when the match starts."
	hint.add_theme_color_override("font_color", Palette.MUTED)
	# Wrapped to the rows' width (playtest 2026-11-07: one long line left empty room beside the tiles).
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(570, 0)
	col.add_child(hint)
	for k: int in Loadout.CORE_KINDS.size():
		var kind: String = Loadout.CORE_KINDS[k]
		var first: int = k * Loadout.CORES_PER_KIND
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		var row_ids := PackedStringArray()
		var kind_color: Color = KIND_COLORS.get(kind, Palette.FG)
		# The row's name with ROLL right under it (Marko 2026-11-02: at the left, not a bar below).
		var head := VBoxContainer.new()
		head.custom_minimum_size = Vector2(90, 0)
		head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_theme_constant_override("separation", 6)
		row.add_child(head)
		var name_l: Label = UiTheme.label(kind.to_upper(), 18, kind_color)
		head.add_child(name_l)
		var roll := Button.new()
		roll.text = "ROLL"
		roll.focus_mode = Control.FOCUS_NONE
		roll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		roll.add_theme_font_size_override("font_size", 14)
		roll.tooltip_text = "Two %s cores at random" % kind
		head.add_child(roll)
		for c: CardDef in db.catalog.of_type("Core"):
			if c.kind != kind:
				continue
			var id: String = c.id
			var at: int = -1
			for j: int in Loadout.CORES_PER_KIND:
				if loadout.cores[first + j] == id:
					at = first + j
			var tile: HeroSlice = _core_choice(id, at >= 0, func() -> void:
				if at >= 0:
					loadout.cores[at] = ""
				else:
					var free: int = -1
					for j: int in Loadout.CORES_PER_KIND:
						if free < 0 and loadout.cores[first + j].is_empty():
							free = first + j
					if free < 0:
						# Both taken: the older pick goes, the new one comes last.
						for j: int in range(1, Loadout.CORES_PER_KIND):
							loadout.cores[first + j - 1] = loadout.cores[first + j]
						free = first + Loadout.CORES_PER_KIND - 1
					loadout.cores[free] = id
				_core_picked())
			row.add_child(tile)
			row_ids.append(id)
		roll.pressed.connect(func() -> void: _roll_row(first, row_ids))
	var done := Button.new()
	done.text = "DONE"
	done.theme_type_variation = &"Primary"
	done.size_flags_horizontal = Control.SIZE_SHRINK_END
	done.pressed.connect(func() -> void: _popup.hide())
	col.add_child(done)
	if not _popup.visible:
		_popup_fitted()


## A core tile in the picker, gold edged (along its slant) with PICKED when it is one of the row's picks.
func _core_choice(id: String, picked: bool, on_click: Callable) -> HeroSlice:
	var tile: HeroSlice = card_tile(db, id, Vector2(150, 96), on_click)
	if picked:
		_set_edge(tile, true)
	if picked and not id.is_empty():
		# On the tile itself: a container would stretch it over the whole frame.
		var chip: UiShape = UiShape.chip("PICKED", Palette.GOLD, Color.BLACK, 11, 18.0, 7.0)
		chip.position = Vector2(14, 4)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(chip)
	return tile


static func _set_edge(tile: HeroSlice, on: bool) -> void:
	var c: Color = Palette.GOLD if on else Color(0, 0, 0, 0)
	tile.set_meta("rest_outline", c)
	tile.outline = c
	tile.outline_width = 3.0
	tile.queue_redraw()


## ROLL on a row: two of the row's cores at random, at once (Marko 2026-11-02: no slot machine here).
func _roll_row(first: int, ids: PackedStringArray) -> void:
	if ids.size() < Loadout.CORES_PER_KIND:
		return
	var order: Array = range(ids.size())
	order.shuffle()
	for j: int in Loadout.CORES_PER_KIND:
		loadout.cores[first + j] = ids[JsonUtil.as_int(order[j])]
	_core_picked()


func _core_picked() -> void:
	_changed()
	_open_core_picker()


## A core's value in short for its diamond: "+2K", "+2", "−1".
static func _core_short(card: CardDef) -> String:
	if card.bonus.is_empty():
		return card.kind.left(1)
	var key: String = card.bonus.keys()[0]
	var v: int = card.bonus[key]
	var text: String = ("%+dK" % (v / 1000)) if key == "pwr" and v % 1000 == 0 else "%+d" % v
	return text.replace("-", "−")


## A card as its whole picture (a stage with its effect text); dimmed when picked elsewhere, gold edged when
## `picked` (the pick of the place being filled).
func _whole_card(id: String, on_click: Callable, used: bool, picked: bool = false) -> Control:
	var card: CardDef = db.catalog.get_card(id)
	var tile := PanelContainer.new()
	# The hover edge goes around the card, outside the picture and as round as its corners (playtest
	# 2026-11-07: drawn under the picture it only showed as gold bits in the round corners).
	var sb: StyleBoxFlat = UiTheme.box(Color(0, 0, 0, 0), 11, Color(0, 0, 0, 0), 4, 4)
	var rest: Color = Palette.GOLD if picked else Color(0, 0, 0, 0)
	sb.set_border_width_all(3)
	sb.border_color = rest
	sb.anti_aliasing = true
	tile.add_theme_stylebox_override("panel", sb)
	var art := TextureRect.new()
	art.texture = db.thumb(id)
	art.custom_minimum_size = PICKER_STAGE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.modulate = Color(0.4, 0.4, 0.4) if used else Color.WHITE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(art)
	tile.tooltip_text = "Already picked" if used else ("%s\n%s" % [card.name, card.text] if card != null else "")
	tile.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if used else Control.CURSOR_POINTING_HAND
	if not used:
		tile.mouse_entered.connect(func() -> void: sb.border_color = Palette.GOLD)
		tile.mouse_exited.connect(func() -> void: sb.border_color = rest)
		tile.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
					and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				on_click.call())
	return tile


## Opens the popup as big as what it holds now (it kept the size of the last one: the cores
## window opened as big as the stages one, with empty room below and beside).
func _popup_fitted() -> void:
	# The first time it opens the content has not been laid out yet, so the window came up too big
	# (Marko 2026-11-08): size it to the content's minimum, and once more a frame later.
	_popup.size = Vector2i.ZERO
	_popup.reset_size()
	var wanted: Vector2i = _popup_content_size()
	_popup.popup_centered(wanted)
	await get_tree().process_frame
	if not _popup.visible:
		return
	var again: Vector2i = _popup_content_size()
	if again != _popup.size:
		_popup.size = again
		_popup.move_to_center()


## The size the popup's content needs now (its panel's margins included).
func _popup_content_size() -> Vector2i:
	var sb: StyleBox = _popup.get_theme_stylebox("panel")
	var pad: Vector2 = Vector2(sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT), sb.get_margin(SIDE_TOP) + sb.get_margin(SIDE_BOTTOM)) if sb != null else Vector2.ZERO
	var inner: Vector2 = Vector2.ZERO
	for c: Node in _popup.get_children():
		if c is Control:
			inner = inner.max((c as Control).get_combined_minimum_size())
	return Vector2i((inner + pad).ceil())
