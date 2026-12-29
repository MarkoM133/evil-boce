class_name KoHold
extends RefCounted
## A hero that would be KO'd while its player holds a card that may answer (GDD 10, JO1), as Marko picked it through
## mockups (K2 + S1, 2026-12-01; docs/private/mockups/jo1-look/odabrano.md):
##
## 1. the KO announcement starts as always: the screen goes red, the hero's card lands, KNOCKED OUT stamps on it and
##    Evil Bochet's claws come up to the card;
## 2. there it stops: the table tints blue, a gold THE CLAWS WAIT stamp as big as KNOCKED OUT slams over it, and the
##    player who may answer gets the question beside the card (each card that may answer, PLAY · cost, LET HIM FALL);
## 3. LET HIM FALL: WAIT goes and the same announcement runs on (the claws drag the card down);
## 4. a card that saves the hero: WAIT flies off; for Bucciarati, Sticky Fingers' zipper (Marko's drawing,
##    data/effects/sticky-fingers-zipper.png in the shared folder) opens along KNOCKED OUT and its two halves fall;
##    the claws go back down, the saving Evolution lands on the card with a flash and the card glows, with what the
##    form is (BORROWED TIME · 0 HP · 2 TURNS).
##
## The HUD owns the queue of announcements; this runs one of them and calls `done` when it is over.

const TINT := Color(0.5, 0.7, 1.0, 0.16)
const SOUL := Color("dff1ff")
const ZIPPER_FILE: String = "effects/sticky-fingers-zipper.png"
## The two ends of the zipper in that picture (pixels): the closed top end and the stop past the pull.
const ZIPPER_START := Vector2(121, 21)
const ZIPPER_END := Vector2(1445, 930)

var hud: MatchHud
var hero_id: String = ""
## "" while the answer is not in, then "fall" or "saved".
var next: String = ""
var frozen: bool = false
var done: Callable

var _show: Panel
var _card: Control
var _hand: Node2D
var _stamp: Control
var _halves: Array[Control] = []
var _wait: Control
var _tint: ColorRect
var _ask: Control
var _mid: Vector2
var _hh: float = 350.0
var _ww: float = 250.0
var _grip_y: float = 0.0
var _stamp_size: Vector2


func _init(owner_hud: MatchHud, id: String, on_done: Callable) -> void:
	hud = owner_hud
	hero_id = id
	done = on_done


## Builds the announcement on `show` and runs it up to the stop.
func start(show: Panel) -> void:
	_show = show
	var h: HeroState = hud.state.hero(hero_id)
	var team: Color = Palette.team(hud.state.team_of(h.owner))
	_mid = Vector2(hud.size.x * 0.5, hud.size.y * 0.5 - 10.0)
	var dim := ColorRect.new()
	dim.color = Color(0.22, 0.0, 0.0, 0.7)
	dim.position = Vector2(-40, -40)
	dim.size = hud.size + Vector2(80, 80)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.modulate.a = 0.0
	_show.add_child(dim)
	var held := Control.new()
	held.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show.add_child(held)
	_grip_y = _mid.y + _hh * 0.5 + 125.0
	var pic: Texture2D = _card_picture(hud.engine.stat_card(h).id)
	_card = _card_node(pic, team, Color(1.0, 0.82, 0.82))
	_card.position = _mid
	_card.rotation_degrees = -3.0
	_card.modulate.a = 0.0
	_card.scale = Vector2.ONE * 1.3
	held.add_child(_card)
	if hud.bochet:
		_hand = Node2D.new()
		_hand.position = Vector2(_mid.x, _grip_y + 560.0)
		held.add_child(_hand)
		hud._claws_2d(_hand)
	_stamp = _split_stamp("KNOCKED OUT", Palette.ACCENT, Palette.FG)
	_stamp.position = _mid
	_stamp.rotation_degrees = -8.0
	_stamp.modulate.a = 0.0
	_stamp.scale = Vector2.ONE * 2.6
	held.add_child(_stamp)
	var t: Tween = _show.create_tween()
	t.tween_property(dim, "modulate:a", 1.0, 0.15)
	t.parallel().tween_property(_card, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(_card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.22)
	t.tween_property(_stamp, "modulate:a", 1.0, 0.04)
	t.parallel().tween_property(_stamp, "scale", Vector2.ONE, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for off: Vector2 in [Vector2(9, -7), Vector2(-7, 6), Vector2(5, -3), Vector2(-2, 2), Vector2.ZERO]:
		t.tween_property(_show, "position", off, 0.035)
	t.parallel().tween_property(_card, "scale", Vector2.ONE * 0.97, 0.05)
	t.tween_property(_card, "scale", Vector2.ONE, 0.08)
	if _hand != null:
		t.tween_interval(0.45)
		t.tween_property(_hand, "position:y", _grip_y, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.12)
	t.tween_callback(_freeze)


## The stop: blue tint, THE CLAWS WAIT over KNOCKED OUT, and the question. An answer that came before the
## announcement could stop goes straight on.
func _freeze() -> void:
	if not is_instance_valid(_show):
		return
	if not next.is_empty():
		frozen = true
		go()
		return
	_tint = ColorRect.new()
	_tint.color = TINT
	_tint.position = Vector2(-40, -40)
	_tint.size = hud.size + Vector2(80, 80)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.modulate.a = 0.0
	_show.add_child(_tint)
	_wait = _split_stamp("THE CLAWS WAIT", Palette.GOLD, Color("111111"), true)
	_wait.position = _mid
	_wait.rotation_degrees = 4.0
	_wait.scale = Vector2.ONE * 1.9
	_wait.modulate.a = 0.0
	_show.add_child(_wait)
	var t: Tween = _show.create_tween()
	t.tween_property(_tint, "modulate:a", 1.0, 0.25)
	t.parallel().tween_property(_wait, "modulate:a", 1.0, 0.06)
	t.parallel().tween_property(_wait, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_ask = _question()
		if _ask != null:
			_show.add_child(_ask)
			var to: float = _ask.position.x
			_ask.position.x += 160.0
			_ask.modulate.a = 0.0
			var a: Tween = _show.create_tween()
			a.tween_property(_ask, "position:x", to, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			a.parallel().tween_property(_ask, "modulate:a", 1.0, 0.2)
		frozen = true
		if not next.is_empty():
			go())


## The answer is in (`next` set): on with the announcement.
func go() -> void:
	if not frozen or not is_instance_valid(_show):
		return
	frozen = false
	var t: Tween = _show.create_tween()
	t.tween_interval(0.01)
	if _ask != null:
		t.parallel().tween_property(_ask, "modulate:a", 0.0, 0.15)
	if _tint != null:
		t.parallel().tween_property(_tint, "modulate:a", 0.0, 0.35)
	# WAIT flies off.
	if _wait != null:
		t.parallel().tween_property(_wait, "position", _wait.position + Vector2(30, -140), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(_wait, "rotation_degrees", 14.0, 0.3)
		t.parallel().tween_property(_wait, "modulate:a", 0.0, 0.3)
	t.tween_callback(_fall if next == "fall" else _saved)


## LET HIM FALL (or the answer did not save him): the claws drag the card down, as in every KO announcement.
func _fall() -> void:
	hud.ko_due.emit(PackedStringArray([hero_id]))
	var waited: float = 0.0
	while hud._ko_waits(PackedStringArray([hero_id])) and waited < MatchHud.KO_WAIT_MOST:
		await hud.get_tree().process_frame
		if not is_instance_valid(_show):
			return
		waited += hud.get_process_delta_time()
	var t: Tween = _show.create_tween()
	if _hand != null:
		t.tween_callback(hud._ko_drag_one.bind(_show, _card, _hand, _stamp, _grip_y, 0.0, 2.5))
		t.tween_interval(0.17 + 0.06 + 0.3 + 0.36 + 0.3)
	else:
		t.tween_interval(1.2 * GameSettings.anim_scale())
	_finish(t)


## A card saved the hero: the stamp opens (Sticky Fingers' zipper for Bucciarati), the claws go, the form lands.
func _saved() -> void:
	var h: HeroState = hud.state.hero(hero_id)
	var t: Tween = _show.create_tween()
	var zipper: Texture2D = hud.db.texture(hud.db.data_dir().path_join(ZIPPER_FILE)) if _is_bucciarati(h) else null
	if zipper != null:
		var zip: Control = _zipper(zipper)
		_stamp.add_child(zip)
		var k: float = zip.scale.x
		zip.scale = Vector2.ONE * k * 0.04
		zip.modulate.a = 0.0
		t.tween_property(zip, "scale", Vector2.ONE * k, 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(zip, "modulate:a", 1.0, 0.07)
		t.tween_interval(0.35)
		t.tween_property(zip, "modulate:a", 0.0, 0.4).set_delay(0.2)
		# The two halves of KNOCKED OUT: the top one jumps a little first.
		t.parallel().tween_property(_halves[0], "position", _halves[0].position + Vector2(-60, 340), 0.95) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(_halves[0], "rotation_degrees", -22.0, 0.95)
		t.parallel().tween_property(_halves[0], "modulate:a", 0.0, 0.95)
		t.parallel().tween_property(_halves[1], "position", _halves[1].position + Vector2(60, 360), 0.8) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(_halves[1], "rotation_degrees", 15.0, 0.8)
		t.parallel().tween_property(_halves[1], "modulate:a", 0.0, 0.8)
	else:
		t.tween_property(_stamp, "modulate:a", 0.0, 0.35)
		t.parallel().tween_property(_stamp, "scale", Vector2.ONE * 1.3, 0.35)
	if _hand != null:
		t.parallel().tween_property(_hand, "position:y", _grip_y + 560.0, 0.6).set_delay(0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# The form that saved it lands on the card.
	var form: String = h.temp_evo if h != null and not h.temp_evo.is_empty() else (h.evolutions[-1] if h != null and not h.evolutions.is_empty() else "")
	var pic: Texture2D = _card_picture(form) if not form.is_empty() else null
	if pic != null:
		var evo: Control = _card_node(pic, SOUL, Color.WHITE)
		evo.position = _mid
		evo.rotation_degrees = -3.0
		evo.modulate.a = 0.0
		evo.scale = Vector2.ONE * 1.35
		_show.add_child(evo)
		var flash := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.WHITE
		sb.set_corner_radius_all(22)
		flash.add_theme_stylebox_override("panel", sb)
		flash.size = Vector2(_ww + 22.0, _hh + 22.0)
		flash.position = -flash.size * 0.5
		flash.modulate.a = 0.0
		flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		evo.add_child(flash)
		t.tween_property(evo, "modulate:a", 1.0, 0.1)
		t.parallel().tween_property(evo, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(flash, "modulate:a", 0.85, 0.12)
		t.tween_property(flash, "modulate:a", 0.0, 0.3)
	# What the hero is now, under the card.
	var line: String = _form_line(h, form)
	if not line.is_empty():
		var tag: UiShape = UiShape.chip(line, Color("e9f6ff"), Color("10202e"), 26, 40.0, 16.0)
		tag.position = Vector2(_mid.x - tag.custom_minimum_size.x * 0.5, _mid.y + _hh * 0.5 + 34.0)
		tag.modulate.a = 0.0
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_show.add_child(tag)
		t.tween_property(tag, "modulate:a", 1.0, 0.3)
	t.tween_interval(1.7 * GameSettings.anim_scale())
	_finish(t)


func _finish(t: Tween) -> void:
	t.tween_property(_show, "modulate:a", 0.0, 0.25)
	t.tween_callback(func() -> void:
		if is_instance_valid(_show):
			_show.queue_free()
		done.call())


# --- pieces -------------------------------------------------------------------------------------------------

func _card_picture(card_id: String) -> Texture2D:
	return hud.db.large(card_id) if hud.db.large(card_id) != null else hud.db.thumb(card_id)


## A card as the KO announcement shows it: a rim and a glow in `rim`'s colour round the picture, centred on 0.
func _card_node(pic: Texture2D, rim: Color, shade: Color) -> Control:
	_ww = _hh * 0.716
	if pic != null:
		_ww = _hh * float(pic.get_width()) / maxf(float(pic.get_height()), 1.0)
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(rim, 0.25)
	sb.border_color = rim.lightened(0.15)
	sb.set_border_width_all(7)
	sb.set_corner_radius_all(22)
	sb.shadow_color = Color(rim, 0.55)
	sb.shadow_size = 26
	frame.add_theme_stylebox_override("panel", sb)
	frame.size = Vector2(_ww + 22.0, _hh + 22.0)
	frame.position = -frame.size * 0.5
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame)
	var tr := TextureRect.new()
	tr.texture = pic
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size = Vector2(_ww, _hh)
	tr.position = -tr.size * 0.5
	tr.modulate = shade
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(tr)
	return card


## A stamp centred on 0 in two halves (top and bottom), so that a zipper can open it. `keep` builds it whole.
func _split_stamp(text: String, bg: Color, fg: Color, keep: bool = false) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var probe: UiShape = UiShape.chip(text, bg, fg, 70, 96.0, 30.0)
	var sz: Vector2 = probe.custom_minimum_size
	probe.free()
	if not keep:
		_stamp_size = sz
		_halves.clear()
	for half: int in (1 if keep else 2):
		var clip := Control.new()
		clip.clip_contents = not keep
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.position = Vector2(-sz.x * 0.5 - 8.0, -sz.y * 0.5 - 8.0 + (0.0 if half == 0 else sz.y * 0.5 + 8.0))
		clip.size = Vector2(sz.x + 16.0, sz.y + 16.0) if keep else Vector2(sz.x + 16.0, sz.y * 0.5 + 8.0)
		clip.pivot_offset = clip.size * 0.5
		var chip: UiShape = UiShape.chip(text, bg, fg, 70, 96.0, 30.0)
		chip.outline = Color.BLACK
		chip.outline_width = 4.0
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.position = Vector2(8.0, 8.0 - (0.0 if half == 0 else sz.y * 0.5 + 8.0))
		clip.add_child(chip)
		root.add_child(clip)
		if not keep:
			_halves.append(clip)
	return root


## Marko's zipper laid along the stamp, left to right, as long as the stamp is wide and a little more; its open
## middle on the stamp's middle line. Grows from its left end.
func _zipper(tex: Texture2D) -> Control:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size = tex.get_size()
	var along: Vector2 = ZIPPER_END - ZIPPER_START
	var length: float = _stamp_size.x + 60.0
	var k: float = length / along.length()
	tr.pivot_offset = ZIPPER_START
	tr.rotation = -along.angle()
	tr.scale = Vector2.ONE * k
	# Its open belly hangs below the line between its ends: lifted so the opening sits on the cut.
	tr.position = Vector2(-length * 0.5, -length * 0.06) - ZIPPER_START
	return tr


func _is_bucciarati(h: HeroState) -> bool:
	if h == null:
		return false
	var card: CardDef = hud.engine.stat_card(h)
	return card != null and (card.name.contains("Bucciarati") or card.hero.contains("Bucciarati"))


## "BORROWED TIME · 0 HP · 2 TURNS": the form's own name, the HP it is at and how long it lasts.
func _form_line(h: HeroState, form: String) -> String:
	if h == null:
		return ""
	var card: CardDef = hud.engine.catalog.get_card(form) if not form.is_empty() else null
	var name: String = card.name if card != null else ""
	if name.contains(","):
		name = name.get_slice(",", 1).strip_edges()
	var parts := PackedStringArray()
	if not name.is_empty():
		parts.append(name.to_upper())
	parts.append("%d HP" % h.hp)
	if not h.temp_evo.is_empty() and h.temp_until > 0:
		var left: int = h.temp_until - hud.state.turn + 1
		parts.append("%d TURN%s" % [left, "" if left == 1 else "S"])
	return " · ".join(parts)


## The question beside the card, for the player who may answer at this screen; for anyone else, who decides.
func _question() -> Control:
	var d: Dictionary = hud._ko_react_pending()
	if d.is_empty() or str(d.get("hero", "")) != hero_id:
		return null
	var who: int = JsonUtil.as_int(d.get("player", -1), -1)
	var h: HeroState = hud.state.hero(hero_id)
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Color("0b0b0b"), 0.96)
	sb.border_color = Palette.GOLD
	sb.border_width_top = 4
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 20
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size = Vector2(430, 0)
	box.position = Vector2(minf(_mid.x + _ww * 0.5 + 70.0, hud.size.x - 450.0), _mid.y - 170.0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	box.add_child(col)
	col.add_child(UiTheme.label("WOULD BE KO'D", 14, Palette.GOLD))
	col.add_child(UiTheme.label("SAVE %s?" % hud.hero_name(h).to_upper(), 34))
	if not hud.local_slots.has(who):
		col.add_child(UiTheme.label("%s DECIDES" % hud.player_name(who).to_upper(), 18, Palette.MUTED))
		return box
	var react: Array = JsonUtil.as_array(JsonUtil.as_dict(JsonUtil.as_dict(d.get("resume", {})).get("ctx", {})).get("react", []))
	var savers: Array = JsonUtil.as_array(JsonUtil.as_dict(JsonUtil.as_dict(d.get("resume", {})).get("ctx", {})).get("react_by", []))
	for i: int in react.size():
		var cid: String = str(react[i])
		var card: CardDef = hud.engine.catalog.get_card(cid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		col.add_child(row)
		hud.zoomable(row, cid)
		var thumb: Texture2D = hud.db.thumb(cid) if hud.db != null else null
		if thumb != null:
			var pic := TextureRect.new()
			pic.texture = thumb
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2(92, 130)
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(pic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UiTheme.label(card.name if card != null else cid, 17))
		if card != null:
			var text: Label = UiTheme.label(card.text.replace("\n", " "), 13, Palette.MUTED)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.custom_minimum_size.x = 260
			text.max_lines_visible = 4
			info.add_child(text)
		var cost: int = hud.engine.card_cost(hud.state, hud.state.player(who), card) if card != null else 0
		var play := Button.new()
		play.text = "PLAY  ·  %d" % cost
		# Played for another hero, which has the falling one in its range.
		if i < savers.size() and h != null and str(savers[i]) != h.id:
			play.text = "PLAY WITH %s  ·  %d" % [hud.hero_name(hud.state.hero(str(savers[i]))).to_upper(), cost]
		play.theme_type_variation = &"Primary"
		play.focus_mode = Control.FOCUS_NONE
		play.custom_minimum_size = Vector2(0, 52)
		play.pressed.connect(func() -> void: hud.choose_pressed.emit(who, i + 1))
		col.add_child(play)
	var fall := Button.new()
	fall.text = "LET HIM FALL"
	fall.theme_type_variation = &"Ghost"
	fall.focus_mode = Control.FOCUS_NONE
	fall.custom_minimum_size = Vector2(0, 46)
	fall.pressed.connect(func() -> void: hud.choose_pressed.emit(who, 0))
	col.add_child(fall)
	return box
