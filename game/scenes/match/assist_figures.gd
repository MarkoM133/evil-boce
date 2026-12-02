class_name AssistFigures
extends Node3D
## The Assists in play as figures on the table (Marko 2026-12-01/02, chosen through mockups,
## docs/private/mockups/assist-look/odabrano.md): each one's pixel sprite, the size of a hero's, on a flat pedestal
## with its player's rim, at the outer end of its player's start zone; while a card has no sprite its card stands on
## the pedestal. A companion is not here (it is its own token on the map).
##
## - Coming into play: Evil Bochet's start zone hand brings it and sets it down (Bochet.set_down); without him it
##   drops onto its pedestal and squats.
## - Acting (a "triggered" line of its card): a jump, a turn towards the hero, its pedestal flashes and a spark flies
##   to the hero. A passive one's pedestal glows softly all the time.
## - A ball that rolls out into the start zone knocks it over on its way; it gets up by itself. It changes nothing
##   the rules or the physics see.
## - Leaving play: Bochet crushes it with one finger (Bochet.crush); without him it falls back and is gone.
##
## It draws only, for the viewer's own screen; the match feeds it the state (sync) and every frame (tick).

const PEDESTAL_R: float = 0.62
const RIM_OUT: float = 0.72
const PEDESTAL_H: float = 0.1
## Along the strip from its outer end: the first figure, and at most this far apart.
const FIRST: float = 1.3
const GAP_MOST: float = 2.3
const GLOW := Color("f4b62a")

var db: CardDb
var engine: RulesEngine
var arena: Arena
var bochet: Bochet
var tuning: PhysicsTuning
var flipped: bool = false
## The match's balls, by hero id (for the spark's target and for knocking figures over).
var bodies: Dictionary[String, BallBody] = {}

## "slot|card" -> {root, pivot, fig, base (material), spot, slot, card, passive, down, busy}
var _figs: Dictionary[String, Dictionary] = {}
var _log_n: int = 0
## Where each ball was a frame ago: a ball moves when it has moved (on a guest the host moves them, frozen).
var _last: Dictionary[String, Vector3] = {}
var _t: float = 0.0


func setup(db_: CardDb, engine_: RulesEngine, arena_: Arena, tuning_: PhysicsTuning, bochet_: Bochet, flipped_: bool) -> void:
	db = db_
	engine = engine_
	arena = arena_
	tuning = tuning_
	bochet = bochet_
	flipped = flipped_


## How tall a figure stands: a hero's standee on a ball of WT 2.
func height() -> float:
	return tuning.radius(2) * BallView.FIGURE_HEIGHT


## Brings the figures in line with the state. \`quiet\`: no animations (a loaded match, a jump in a replay).
func sync(state: GameState, quiet: bool) -> void:
	if state.log.size() < _log_n:
		quiet = true
	var want: Dictionary[String, bool] = {}
	for p: PlayerState in state.players:
		var mine: Array[String] = _figure_cards(p)
		for cid: String in mine:
			want["%d|%s" % [p.slot, cid]] = true
	# Gone first, so their places are free; a figure keeps its place while it stands (one that leaves is crushed
	# where it stood, the others do not move up).
	for key: String in _figs.keys():
		if not want.has(key):
			var gone: Dictionary = _figs[key]
			_figs.erase(key)
			if quiet:
				var gone_root: Node3D = gone["root"]
				gone_root.queue_free()
			else:
				_leave(gone)
	for p: PlayerState in state.players:
		var mine: Array[String] = _figure_cards(p)
		if quiet:
			# Put down without a show: in a row from the end, in the order they were played.
			for k: int in mine.size():
				var key: String = "%d|%s" % [p.slot, mine[k]]
				if _figs.has(key):
					_place(_figs[key], state, k)
		for cid: String in mine:
			var key: String = "%d|%s" % [p.slot, cid]
			if _figs.has(key):
				continue
			var at: int = _free_place(p.slot, mine.size())
			var nf: Dictionary = _make(state, p.slot, cid, _spot(state, p.slot, at, mine.size()))
			nf["place"] = at
			_figs[key] = nf
			if not quiet:
				_enter(nf)
	# A card of a figure on the table fired: it acts.
	if not quiet:
		for i: int in range(_log_n, state.log.size()):
			var e: Dictionary = state.log[i]
			if str(e.get("type", "")) != "triggered":
				continue
			var cid: String = str(e.get("card", ""))
			for f: Dictionary in _figs.values():
				if f["card"] == cid:
					_act(f, state, str(e.get("hero", "")))
	_log_n = state.log.size()


## The first place along the strip of slot that no figure of its stands on.
func _free_place(slot: int, n: int) -> int:
	var taken: Dictionary[int, bool] = {}
	for f: Dictionary in _figs.values():
		if f["slot"] == slot:
			var at: int = f.get("place", 0)
			taken[at] = true
	for k: int in maxi(n, 1) + taken.size():
		if not taken.has(k):
			return k
	return taken.size()


func _place(f: Dictionary, state: GameState, k: int) -> void:
	var slot: int = f["slot"]
	var spot: Vector3 = _spot(state, slot, k, 0)
	f["place"] = k
	f["spot"] = spot
	var root: Node3D = f["root"]
	root.position = spot
	var fig: Sprite3D = f["fig"]
	fig.flip_h = _on_right(spot)


## The Assists of a player that stand as figures: all in play but companions.
func _figure_cards(p: PlayerState) -> Array[String]:
	var out: Array[String] = []
	for cid: String in p.assists:
		if db.subtypes.get(cid, "") == "Companion" or out.has(cid):
			continue
		out.append(cid)
	return out


## Where the k-th figure of \`slot\` stands: from the outer end of its start zone in, clear of the heroes' spots.
func _spot(state: GameState, slot: int, k: int, _n: int) -> Vector3:
	var team: int = state.team_of(slot)
	var xr: Vector2 = arena.strip_x_range(team)
	var width: float = xr.y - xr.x
	# The heroes wait at a quarter of the strip and further in (Match._strip_spot): the figures keep before that.
	var room: float = width / float(maxi(state.heroes_of(slot).size(), 1) + 1) - tuning.radius(4) - RIM_OUT
	var gap: float = clampf((room - FIRST) / 2.0, PEDESTAL_R * 2.2, GAP_MOST)
	var along: float = FIRST + gap * k
	# Each player's at the end on their own left: the left end for the blue seat, the right one for red.
	var x: float = xr.x + along if team == 0 else xr.y - along
	return arena.to_global(arena.strip_point(team, x)) if arena.is_inside_tree() else arena.strip_point(team, x)


func _make(state: GameState, slot: int, cid: String, spot: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.position = spot
	add_child(root)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PEDESTAL_R
	cyl.bottom_radius = PEDESTAL_R + 0.06
	cyl.height = PEDESTAL_H
	cyl.radial_segments = 32
	base.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color("262b2e")
	bm.roughness = 0.6
	bm.emission_enabled = true
	bm.emission = GLOW
	bm.emission_energy_multiplier = 0.0
	base.material_override = bm
	base.position.y = PEDESTAL_H * 0.5
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(base)
	var rim := MeshInstance3D.new()
	rim.mesh = MeshKit.annulus(PEDESTAL_R, RIM_OUT, true, 48)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Palette.team(state.team_of(slot))
	rim.material_override = rm
	rim.position.y = PEDESTAL_H + 0.005
	root.add_child(rim)
	var pivot := Node3D.new()
	pivot.position.y = PEDESTAL_H
	root.add_child(pivot)
	var fig := Sprite3D.new()
	var tex: Texture2D = db.sprite_of(cid)
	var is_card: bool = tex == null
	if is_card:
		tex = db.thumb(cid)
	fig.texture = tex
	fig.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	fig.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	fig.shaded = false
	fig.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if is_card else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if tex != null:
		var size: Vector2 = tex.get_size()
		var h: float = height() * (0.72 if is_card else 1.0)
		var r: float = tuning.radius(2)
		fig.pixel_size = minf(h / size.y, r * BallView.FIGURE_MAX_WIDTH / size.x)
		fig.offset = Vector2(0, size.y * 0.5)
	# A sprite faces the middle of the table.
	fig.flip_h = _on_right(spot)
	pivot.add_child(fig)
	var card: CardDef = engine.catalog.get_card(cid)
	var passive: bool = false
	if card != null:
		for e: FxEffect in card.effects:
			passive = passive or e.when == "PASSIVE"
	return {"root": root, "pivot": pivot, "fig": fig, "base": bm, "spot": spot, "slot": slot, "card": cid,
		"passive": passive, "down": false, "busy": false}


## Whether \`p\` shows on the right half of this viewer's screen.
func _on_right(p: Vector3) -> bool:
	return (p.x > 0.0) != flipped


## The figure under the mouse ray, or "" (its card id).
func card_at(from: Vector3, dir: Vector3) -> String:
	var best: String = ""
	var near: float = INF
	for f: Dictionary in _figs.values():
		var spot: Vector3 = f["spot"]
		# A column round the figure: the pedestal's width, the figure's height.
		var axis_pt: Vector3 = spot + Vector3(0, height() * 0.5, 0)
		var to: Vector3 = axis_pt - from
		var along: float = to.dot(dir)
		if along <= 0.0:
			continue
		var closest: Vector3 = from + dir * along
		var off: Vector3 = closest - axis_pt
		if absf(off.y) < height() * 0.55 and Vector2(off.x, off.z).length() < RIM_OUT and along < near:
			near = along
			best = f["card"]
	return best


func _process(delta: float) -> void:
	_t += delta
	# Passive ones glow softly; one that has just flashed is left to its flash.
	for f: Dictionary in _figs.values():
		var bm: StandardMaterial3D = f["base"]
		if f["passive"] and not f.get("flashing", false):
			bm.emission_energy_multiplier = 0.12 + 0.43 * (0.5 + 0.5 * sin(_t * TAU / 1.8))
	_knocks(delta)


## A ball rolling through a figure's pedestal knocks it over (the start zone's balls are rings-out: they go on as
## the rules say; this is only the picture).
func _knocks(delta: float) -> void:
	var moving: Dictionary[String, bool] = {}
	for id: String in bodies:
		var b: BallBody = bodies[id]
		if not is_instance_valid(b):
			continue
		var now: Vector3 = b.global_position
		if _last.has(id) and delta > 0.0 and now.distance_to(_last[id]) / delta > 0.8:
			moving[id] = true
		_last[id] = now
	for f: Dictionary in _figs.values():
		if f["down"] or f["busy"]:
			continue
		var spot: Vector3 = f["spot"]
		for id: String in moving:
			var b: BallBody = bodies[id]
			if not b.visible:
				continue
			var at: Vector3 = b.global_position
			var flat := Vector2(at.x - spot.x, at.z - spot.z)
			if flat.length() < RIM_OUT + b.radius() * 0.8:
				_knock(f, Vector3(-flat.x, 0, -flat.y).normalized() if flat.length() > 0.01 else Vector3.FORWARD)
				break


func _knock(f: Dictionary, away: Vector3) -> void:
	f["down"] = true
	var pivot: Node3D = f["pivot"]
	var fig: Sprite3D = f["fig"]
	# Fixed to face the camera now, so the fall shows; it turns with the camera again when it is up.
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var to_cam: Vector3 = cam.global_position - pivot.global_position
		fig.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		fig.rotation.y = atan2(to_cam.x, to_cam.z)
	var axis: Vector3 = Vector3.UP.cross(away).normalized()
	if axis == Vector3.ZERO:
		axis = Vector3.RIGHT
	var t: Tween = pivot.create_tween()
	var tilt := func(a: float) -> void: pivot.basis = Basis(axis, a)
	t.tween_method(tilt, 0.0, 1.45, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_method(tilt, 1.45, 1.3, 0.07)
	t.tween_method(tilt, 1.3, 1.45, 0.07)
	t.tween_interval(1.0)
	t.tween_method(tilt, 1.45, -0.12, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_method(tilt, -0.12, 0.0, 0.1)
	t.tween_callback(func() -> void:
		fig.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		fig.rotation = Vector3.ZERO
		f["down"] = false)


## Coming into play: set down by Bochet, else a drop onto the pedestal and a squat.
func _enter(f: Dictionary) -> void:
	var pivot: Node3D = f["pivot"]
	var spot: Vector3 = f["spot"]
	f["busy"] = true
	var landed := func() -> void:
		pivot.top_level = false
		pivot.position = Vector3(0, PEDESTAL_H, 0)
		pivot.visible = true
		_dust(spot)
		_flash(f, 0.6)
		var sq: Tween = pivot.create_tween()
		sq.tween_property(pivot, "scale", Vector3(1.15, 0.85, 1.0), 0.07)
		sq.tween_property(pivot, "scale", Vector3.ONE, 0.12)
		sq.tween_callback(func() -> void: f["busy"] = false)
	if bochet != null and is_instance_valid(bochet):
		pivot.top_level = true
		pivot.visible = false
		if bochet.set_down(pivot, spot + Vector3(0, PEDESTAL_H, 0), height(), landed):
			# Shown once the fingers holding it are out of the dark.
			get_tree().create_timer(0.12).timeout.connect(func() -> void:
				if is_instance_valid(pivot):
					pivot.visible = true)
			return
		pivot.top_level = false
		pivot.visible = true
	pivot.position = Vector3(0, PEDESTAL_H + 2.5, 0)
	var t: Tween = pivot.create_tween()
	t.tween_property(pivot, "position:y", PEDESTAL_H, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(landed)


## Acting: a jump and a turn towards the hero, the pedestal flashes, a spark flies to the hero.
func _act(f: Dictionary, state: GameState, hero_id: String) -> void:
	if f["busy"] or f["down"]:
		return
	var pivot: Node3D = f["pivot"]
	var fig: Sprite3D = f["fig"]
	var spot: Vector3 = f["spot"]
	var target: BallBody = bodies.get(hero_id)
	if target == null:
		var owner_slot: int = f["slot"]
		var h: HeroState = state.active_hero(owner_slot)
		target = bodies.get(h.id) if h != null else null
	var t: Tween = pivot.create_tween()
	t.tween_property(pivot, "position:y", PEDESTAL_H + 0.8, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# The turn: it faces the other way for a moment (towards the table, where its hero is).
	t.parallel().tween_callback(func() -> void: fig.flip_h = not fig.flip_h).set_delay(0.07)
	t.tween_property(pivot, "position:y", PEDESTAL_H, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(_flash.bind(f, 2.2))
	if target != null and target.visible:
		t.tween_callback(_spark.bind(spot + Vector3(0, height() * 0.6, 0), target))
	t.tween_interval(1.3)
	t.tween_callback(func() -> void: fig.flip_h = _on_right(spot))


func _flash(f: Dictionary, energy: float) -> void:
	var bm: StandardMaterial3D = f["base"]
	f["flashing"] = true
	var t: Tween = create_tween()
	t.tween_property(bm, "emission_energy_multiplier", energy, 0.08)
	t.tween_property(bm, "emission_energy_multiplier", 0.0, 0.5)
	t.tween_callback(func() -> void: f["flashing"] = false)


## A spark in an arc from the figure to the hero's ball, with a short trail, and a puff where it lands.
func _spark(from: Vector3, target: BallBody) -> void:
	var s := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.16
	sph.height = 0.32
	s.mesh = sph
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ffe9a8")
	s.material_override = m
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	var trail := MeshInstance3D.new()
	trail.mesh = ImmediateMesh.new()
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.vertex_color_use_as_albedo = true
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail.material_override = tm
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)
	var pts := PackedVector3Array()
	var t: Tween = create_tween()
	t.tween_method(func(k: float) -> void:
		if not is_instance_valid(target):
			return
		var to: Vector3 = target.global_position + Vector3(0, 0.6, 0)
		var p: Vector3 = from.lerp(to, k) + Vector3(0, sin(k * PI) * 3.0, 0)
		s.global_position = p
		pts.append(p)
		var im: ImmediateMesh = trail.mesh
		im.clear_surfaces()
		if pts.size() > 1:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			MeshKit.ribbon(im, PackedVector3Array(pts.slice(maxi(0, pts.size() - 10))), 0.12, Color(1.0, 0.91, 0.66, 0.8))
			im.surface_end(), 0.0, 1.0, 0.45)
	t.tween_callback(func() -> void:
		var at: Vector3 = s.global_position
		s.queue_free()
		trail.queue_free()
		_dust(Vector3(at.x, 0.0, at.z), Color(1.0, 0.91, 0.66)))


## Leaving play: crushed by Bochet's finger, else it falls back and is gone.
func _leave(f: Dictionary) -> void:
	var root: Node3D = f["root"]
	var pivot: Node3D = f["pivot"]
	var spot: Vector3 = f["spot"]
	if bochet != null and is_instance_valid(bochet) and bochet.crush(spot + Vector3(0, PEDESTAL_H, 0), height(), _crushed.bind(f)):
		return
	var fig: Sprite3D = f["fig"]
	var cam: Camera3D = get_viewport().get_camera_3d()
	var away: Vector3 = Vector3.FORWARD
	if cam != null:
		var to_cam: Vector3 = cam.global_position - pivot.global_position
		fig.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		fig.rotation.y = atan2(to_cam.x, to_cam.z)
		away = -Vector3(to_cam.x, 0, to_cam.z).normalized()
	var axis: Vector3 = Vector3.UP.cross(away).normalized()
	var t: Tween = root.create_tween()
	t.tween_method(func(a: float) -> void: pivot.basis = Basis(axis, a), 0.0, 1.5, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_interval(0.3)
	t.tween_property(fig, "modulate:a", 0.0, 0.35)
	t.parallel().tween_property(root, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.15)
	t.tween_callback(root.queue_free)


func _crushed(f: Dictionary) -> void:
	var root: Node3D = f["root"]
	var pivot: Node3D = f["pivot"]
	var fig: Sprite3D = f["fig"]
	var spot: Vector3 = f["spot"]
	if not is_instance_valid(root):
		return
	var t: Tween = root.create_tween()
	t.tween_property(pivot, "scale", Vector3(1.6, 0.1, 1.0), 0.06)
	t.tween_interval(0.9)
	t.tween_property(fig, "modulate:a", 0.0, 0.35)
	t.parallel().tween_property(root, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.2)
	t.tween_callback(root.queue_free)
	_dust(spot)
	# Pixels fly out: small squares in the figure's colours.
	var cols: Array[Color] = [Color("f3efe7"), Color("e8b53a"), Color("7a4a2a"), Palette.team(0), Color("1b1f20"), Color("c0392b")]
	for i: int in 14:
		var q := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3.ONE * 0.09
		q.mesh = bx
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = cols[i % cols.size()]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		q.global_position = spot + Vector3(0, 0.2, 0)
		var a: float = TAU * i / 14.0
		var to: Vector3 = spot + Vector3(cos(a) * randf_range(0.6, 1.2), randf_range(0.3, 0.9), sin(a) * randf_range(0.6, 1.2))
		var p: Tween = q.create_tween()
		p.tween_property(q, "global_position", to, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		p.tween_property(q, "global_position:y", 0.05, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		p.tween_property(m, "albedo_color:a", 0.0, 0.4)
		p.tween_callback(q.queue_free)


## A ring of dust on the ground at \`at\`.
func _dust(at: Vector3, col: Color = Color(0.85, 0.8, 0.72)) -> void:
	var ring := MeshInstance3D.new()
	ring.mesh = MeshKit.annulus(0.55, 0.68, true, 48)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(col, 0.9)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = at + Vector3(0, PEDESTAL_H + 0.03, 0)
	var r: Tween = ring.create_tween()
	r.tween_property(ring, "scale", Vector3(2.6, 1, 2.6), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	r.parallel().tween_property(rm, "albedo_color:a", 0.0, 0.4)
	r.tween_callback(ring.queue_free)
