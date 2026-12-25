class_name BattleBand
extends Panel
## How a battle ended, as Marko picked it through mockups (W3 and what grew from it, 2026-12-24; the record is
## docs/private/mockups/cores/odabrano.md): the two sides' bands meet and push, the winner's shoves the loser's back,
## and it is said in words who won and who lost. A tie stops them in the middle; a win nobody can reach lunges and
## falls short. When the loser drops a core, the band stays: his cores fly out onto it, the winner's player clicks one
## and it flies down to where it lies on the table.
##
## It runs on its own clock (`step`), so a click can carry it forward to its end, or to the choice.

signal picked(core: String)
## The chosen core has reached its place on the table.
signal landed(core: String)
signal over

const WON: String = "won"
const FAR: String = "far"
const TIE: String = "tie"
const AGAIN: String = "again"

const MEET: float = 0.24
const HIT: float = 0.52
## The two bands of a tie stop pushing.
const STOP: float = 0.98
const OUT_WON: float = 2.08
const OUT_FAR: float = 2.4
const OUT_TIE: float = 2.5
const LEAVES: float = 0.3
## The loser's cores come out; the one core there is goes by itself.
const FLY: float = 1.75
const ONE_GOES: float = 2.75
## From the click to the table.
const LANDS: float = 0.95
## Somebody else chose: it lights up this long before it goes.
const SHOWN: float = 0.7
const NEVER: float = 1.0e9

## What it tells: {kind, sides: [[hero ids], [hero ids]] by team, winner: team, power: [a, b], hits: [DMG of each
## winner that reaches a loser], cores: [{core, kind, hero}] the loser may lose, by: the slot that chooses}.
var fight: Dictionary = {}
var hud: MatchHud
var clock: float = 0.0
## The core that falls ("" until it is known), and when it was known.
var chosen: String = ""

var _t_go: float = NEVER
var _pic: bool = false
var _page: Control
var _dim: ColorRect
var _side: int = 0
var _fx: float = 1.0
var _y0: float = 0.0
var _y1: float = 0.0
var _inn: Array[float] = [0.0, 0.0]
var _end: float = 0.0
var _gap: float = 0.0
var _mid: float = 0.0
var _cut: float = 0.0
var _back: float = 0.0
var _under: Control
var _over: Control
var _inks: Array[Control] = []
var _winners: Array[Control] = []
var _losers: Array[Control] = []
var _homes: Dictionary[Control, Vector2] = {}
var _title: Label
var _line: Label
var _low: Array[Label] = []
var _rays: Control
var _ray_x: float = 0.0
var _ray_g: float = 0.0
## [{id, kind, who, pic, name, own, at}]
var _cores: Array[Dictionary] = []
var _asks: Array[Label] = []
var _rings: Control
var _hot: String = ""
var _crowd: bool = false
var _big: float = 80.0
var _told_landed: bool = false
var _done: bool = false


func _init(owner_hud: MatchHud, what: Dictionary) -> void:
	hud = owner_hud
	fight = what
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_meta("show", true)


func _ready() -> void:
	size = hud.size
	_pic = GameSettings.battle_look() == "portraits"
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.38)
	_dim.size = size
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_page = Film.layer(self)
	_page.position = ((size - Film.PAGE) * 0.5).max(Vector2.ZERO)
	match _kind():
		TIE, AGAIN:
			_build_tie()
		_:
			_build_won()
	step(0.0)


func _process(delta: float) -> void:
	step(delta / GameSettings.anim_scale())


func _kind() -> String:
	return str(fight.get("kind", WON))


func cores() -> Array:
	return JsonUtil.as_array(fight.get("cores", []))


## The player here clicks the core that falls.
func mine_to_pick() -> bool:
	return cores().size() > 1 and hud.local_slots.has(JsonUtil.as_int(fight.get("by", -1), -1)) and not hud.replay


## The cores are out and nobody has chosen yet: the match goes on until somebody does.
func waits() -> bool:
	return cores().size() > 1 and chosen.is_empty() and clock >= _ready_at()


func _ready_at() -> float:
	return FLY + 0.5 + 0.11 * cores().size()


## The core that fell, as the rules say it.
func fell(id: String) -> void:
	if not chosen.is_empty() or id.is_empty():
		return
	chosen = id
	_t_go = ONE_GOES if cores().size() == 1 else maxf(clock, _ready_at()) + (0.0 if mine_to_pick() else SHOWN)


## When the band leaves the screen.
func _out() -> float:
	match _kind():
		FAR:
			return OUT_FAR
		TIE, AGAIN:
			return OUT_TIE
	if cores().is_empty():
		return OUT_WON
	return _t_go + 0.25


func _ends() -> float:
	if cores().is_empty():
		return _out() + (LEAVES + 0.1 if _kind() != AGAIN else 0.7)
	return _t_go + LANDS + 0.05


## A click: on to the end, or to the choice.
func hurry() -> void:
	if waits():
		return
	var to: float = _out()
	if not cores().is_empty():
		to = _t_go if clock < _t_go and _t_go < NEVER else _t_go + LANDS if _t_go < NEVER else _ready_at()
	if to > clock:
		step(to - clock)


func step(delta: float) -> void:
	if _done:
		return
	var next: float = clock + delta
	if not cores().is_empty() and chosen.is_empty():
		next = minf(next, _ready_at())
	clock = next
	var out: float = Film.ease01(clock, _out(), LEAVES)
	_dim.modulate.a = Film.ease01(clock, 0.0, 0.2) * (1.0 - Film.ease01(clock, _out() + 0.15, 0.25))
	match _kind():
		TIE, AGAIN:
			_step_tie(out)
		FAR:
			_step_far(out * out)
		_:
			_step_won(out * out)
	if not _cores.is_empty():
		_step_cores()
	for i: Control in _inks:
		i.queue_redraw()
	if _rays != null:
		_rays.queue_redraw()
	if clock >= _ends():
		_done = true
		_tell_landed()
		over.emit()


func _exit_tree() -> void:
	_tell_landed()


func _tell_landed() -> void:
	if not chosen.is_empty() and not _told_landed:
		_told_landed = true
		landed.emit(chosen)


# --- laying it out ----------------------------------------------------------------------------------------------

## Where everything stands with `nw` heroes on the near side and `nl` on the other.
func _lay(nw: int, nl: int) -> Dictionary:
	var w: int = clampi(nw, 1, 3) - 1
	var l: int = clampi(nl, 1, 3) - 1
	var big: int = maxi(w, l)
	var y: float = ([384.0, 424.0, 528.0] if _pic else [474.0, 490.0, 548.0])[big]
	var tall: float = ([220.0, 212.0, 200.0] if _pic else [202.0, 202.0, 198.0])[big]
	return {"y0": y, "y1": y + tall, "inn": [500.0, 580.0, 630.0][w], "end": [1262.0, 1170.0, 1126.0][l],
		"wx": ([[262.0], [410.0, 164.0], [492.0, 316.0, 138.0]] if _pic else [[270.0], [390.0, 190.0], [482.0, 312.0, 146.0]])[w],
		"wh": [[342.0], [288.0, 256.0], [250.0, 230.0, 216.0]][w], "ww": [[396.0], [304.0, 280.0], [246.0, 224.0, 214.0]][w],
		"wg": [[46.0], [44.0, 14.0], [36.0, 12.0, -6.0]][w], "lx": [[1424.0], [1310.0, 1466.0], [1212.0, 1338.0, 1462.0]][l],
		"lh": [246.0, 222.0, 196.0][l], "lw": [214.0, 176.0, 150.0][l], "lt": [160.0, 138.0, 118.0][l]}


static func _num(lay: Dictionary, key: String, i: int = -1) -> float:
	return JsonUtil.as_float(lay[key] if i < 0 else JsonUtil.as_array(lay[key])[i])


## Three heroes a side fit; a side never has more.
func _heroes(team: int) -> Array[HeroState]:
	var out: Array[HeroState] = []
	var sides: Array = JsonUtil.as_array(fight.get("sides", []))
	for id: String in JsonUtil.as_strings(sides[team] if team < sides.size() else []):
		var h: HeroState = hud.state.hero(id)
		if h != null and hud.engine.stat_card(h) != null and out.size() < 3:
			out.append(h)
	return out


func _names(list: Array[HeroState]) -> String:
	var out := PackedStringArray()
	for h: HeroState in list:
		out.append(hud.hero_name(h).to_upper())
	return " + ".join(out)


func _team_name(team: int) -> String:
	for p: PlayerState in hud.state.players:
		if hud.state.team_of(p.slot) == team:
			return hud.player_name(p.slot).to_upper()
	return ""


## Who beat whom by the heroes' names; when those do not fit, the players do it.
func _beats(ws: Array[HeroState], ls: Array[HeroState], room: float) -> String:
	var line: String = "%s %s %s" % [_names(ws), "BEAT" if ws.size() > 1 else "BEATS", _names(ls)]
	return line if Film.wide(line, 23) <= room else "%s BEATS %s" % [_team_name(_side), _team_name(1 - _side)]


## The team this screen plays for: -1 when it is both, or none (one screen for two, a spectator, a replay).
func _own_team() -> int:
	var team: int = -1
	for slot: int in hud.local_slots:
		if team >= 0 and hud.state.team_of(slot) != team:
			return -1
		team = hud.state.team_of(slot)
	return team


## BATTLE WON or BATTLE LOST, as it is for whoever looks; where nobody's side is meant, the winner by name.
func _head() -> Array:
	var own: int = _own_team()
	if own < 0:
		return ["%s WINS" % _team_name(_side), Palette.GOLD]
	return ["BATTLE WON", Palette.GOLD] if own == _side else ["BATTLE LOST", Film.GREY]


## A point counted from the winner's end of the page.
func _x(x: float) -> float:
	return x if _side == 0 else Film.PAGE.x - x


func _span(c: Control, a: float, b: float, grow: float, col: Color) -> void:
	c.draw_colored_polygon(Film.piece(minf(_x(a), _x(b)), maxf(_x(a), _x(b)), _y0 - grow, _y1 + grow), col)


func _put(on: Control, h: HeroState, x: float, tall: float, box: Vector2, rim: Color, flip: bool) -> Control:
	var n: Control
	if _pic:
		n = Film.tile(on, hud, h, box, rim)
		Film.at_mid(n, Vector2(x, (_y0 + _y1) * 0.5 + Film.up(x)))
	else:
		n = Film.figure(on, hud, h, Vector2(x, _y1 - 14.0 + Film.up(x)), tall, flip)
	_homes[n] = n.position
	return n


## Two pieces of text side by side around `at`, low in the band.
func _low_line(on: Control, parts: Array, size_: int, at: float, gap: float, y: float) -> void:
	var whole: float = gap * (parts.size() - 1)
	for p: Array in parts:
		whole += Film.wide(str(p[0]), size_)
	var x: float = at - whole * 0.5
	for p: Array in parts:
		var w: float = Film.wide(str(p[0]), size_)
		var c: Color = p[1]
		_low.append(Film.words(on, str(p[0]), size_, c, Vector2(x + w * 0.5, y + Film.up(x + w * 0.5))))
		x += w + gap


func _power() -> Array[int]:
	var p: Array = JsonUtil.as_array(fight.get("power", []))
	return [JsonUtil.as_int(p[0]) if p.size() > 0 else 0, JsonUtil.as_int(p[1]) if p.size() > 1 else 0]


## "3 DMG", "2 + 2 + 4 DMG": what each winner that reaches a loser hits for.
func hits_line() -> String:
	var out := PackedStringArray()
	for n: Variant in JsonUtil.as_array(fight.get("hits", [])):
		out.append(str(JsonUtil.as_int(n)))
	return "" if out.is_empty() else " + ".join(out) + " DMG"


func _build_won() -> void:
	_side = clampi(JsonUtil.as_int(fight.get("winner", 0)), 0, 1)
	_fx = 1.0 if _side == 0 else -1.0
	var far: bool = _kind() == FAR
	var ws: Array[HeroState] = _heroes(_side)
	var ls: Array[HeroState] = _heroes(1 - _side)
	var l: Dictionary = _lay(ws.size(), ls.size())
	_y0 = _num(l, "y0")
	_y1 = _num(l, "y1")
	_inn[0] = _num(l, "inn")
	var nl: int = clampi(ls.size(), 1, 3) - 1
	_end = [1130.0, 1086.0, 1050.0][nl] if far else _num(l, "end")
	_gap = [1262.0, 1206.0, 1160.0][nl]
	var col: Color = Palette.team(_side)
	var lose: Color = Palette.team(1 - _side)
	var tall: float = _y1 - _y0
	_under = Film.layer(_page)
	_over = Film.layer(_page)
	# The loser's half under, the winner's over it.
	_inks.append(Film.ink(_under, func(c: Control) -> void:
		if far:
			_span(c, _back, 2600.0, 0.0, lose.darkened(0.5))
			_span(c, _back, _back + 12.0, 0.0, lose)
		else:
			_span(c, _cut - 60.0, 2600.0, 2.0, Film.RIM)
			_span(c, _cut - 60.0, 2600.0, 0.0, lose.darkened(0.55))))
	for i: int in ls.size():
		_losers.append(_put(_under, ls[i], _x(_num(l, "lx", i) + (24.0 if far else 0.0)), _num(l, "lh"), Vector2(_num(l, "lw"), _num(l, "lt")), lose, _side == 0))
	_inks.append(Film.ink(_over, func(c: Control) -> void:
		_span(c, -1200.0, _cut, 2.0, Film.RIM)
		_span(c, -1200.0, _cut, 0.0, Film.BLACK)
		var i_: float = minf(_inn[0], _cut - 60.0)
		_span(c, -1200.0, i_, 0.0, col.darkened(0.5))
		_span(c, i_ - 24.0, i_, 0.0, col)
		_span(c, i_ + 14.0, i_ + 28.0, 0.0, col)
		# The edge that pushes: gold, because this is where it was decided.
		_span(c, _cut - 10.0, _cut, 0.0, Palette.GOLD)))
	for i: int in range(ws.size() - 1, -1, -1):
		_winners.append(_put(_over, ws[i], _x(_num(l, "wx", i)), _num(l, "wh", i), Vector2(_num(l, "ww", i), tall + _num(l, "wg", i)), col, _side != 0))
	var a: float = _inn[0] + (40.0 if far else 46.0)
	var b: float = _end - (26.0 if far else 44.0)
	_mid = _x((a + b) * 0.5)
	var room: float = b - a - (74.0 if far else 64.0)
	var head: Array = _head()
	var head_col: Color = head[1]
	_title = Film.words(_over, str(head[0]), Film.fit(str(head[0]), int(tall * 0.5), room + 14.0), head_col, Vector2(_mid, (_y0 + _y1) * 0.5 - 1.0 + Film.up(_mid)))
	var line: String = _beats(ws, ls, room)
	_line = Film.words(_over, line, Film.fit(line, 30, room), Palette.FG, Vector2(_mid + 14.0, _y0 + 27.0 + Film.up(_mid + 14.0)))
	var pw: Array[int] = _power()
	var parts: Array = [["%d VS %d" % pw, Film.GREY]]
	if far:
		parts.append(["OUT OF REACH, NO HIT", Palette.FG])
	elif not hits_line().is_empty():
		parts.append([hits_line(), Film.HURT])
	var low: int = 28 if far else 34
	while low > 20 and Film.wide(str(parts[0][0]) + str(parts[-1][0]), low) + 30.0 > room + 20.0:
		low -= 1
	_low_line(_over, parts, low, _mid - 14.0, 30.0, _y1 - 31.0)
	if not far:
		_rays = Film.ink(_page, func(c: Control) -> void: Film.burst(c, Vector2(_ray_x, (_y0 + _y1) * 0.5 + Film.up(_ray_x)), _ray_g, tall))
		_build_cores(ls)


func _build_tie() -> void:
	var teams: Array = [_heroes(0), _heroes(1)]
	var lays: Array[Dictionary] = []
	for t: int in 2:
		var own: Array[HeroState] = teams[t]
		var other: Array[HeroState] = teams[1 - t]
		lays.append(_lay(own.size(), other.size()))
	_y0 = _num(lays[0], "y0")
	_y1 = _num(lays[0], "y1")
	_inn = [_num(lays[0], "inn"), Film.PAGE.x - _num(lays[1], "inn")]
	_cut = Film.PAGE.x * 0.5
	_back = _cut
	_under = Film.layer(_page)
	_inks.append(Film.ink(_under, func(c: Control) -> void:
		if _back - _cut > 4.0:
			c.draw_colored_polygon(Film.piece(_cut - 10.0, _back + 10.0, _y0 - 2.0, _y1 + 2.0), Film.RIM)
			c.draw_colored_polygon(Film.piece(_cut - 10.0, _back + 10.0, _y0, _y1), Film.BLACK)))
	for s: int in 2:
		var half: Control = Film.layer(_page)
		var col: Color = Palette.team(s)
		var fx: float = 1.0 if s == 0 else -1.0
		_inks.append(Film.ink(half, func(c: Control) -> void:
			var e: float = _cut if s == 0 else _back
			for part: Array in [[e, -1200.0 if s == 0 else 2800.0, col.darkened(0.5)], [e - fx * 34.0, e - fx * 10.0, col], [e - fx * 62.0, e - fx * 48.0, col], [e - fx * 6.0, e + fx * 2.0, Palette.GOLD]]:
				var p: float = part[0]
				var q: float = part[1]
				var ink_: Color = part[2]
				c.draw_colored_polygon(Film.piece(minf(p, q), maxf(p, q), _y0, _y1), ink_)))
		var crew: Array[HeroState] = teams[s]
		for i: int in range(crew.size() - 1, -1, -1):
			var x: float = _num(lays[s], "wx", i)
			var n: Control = _put(half, crew[i], x if s == 0 else Film.PAGE.x - x, _num(lays[s], "wh", i) - (16.0 if crew.size() == 1 else 0.0),
				Vector2(_num(lays[s], "ww", i) - 16.0, _y1 - _y0 + _num(lays[s], "wg", i) - 4.0), col, s == 1)
			if s == 0:
				_winners.append(n)
			else:
				_losers.append(n)
	_mid = (_inn[0] + _inn[1]) * 0.5
	var room: float = _inn[1] - _inn[0] - 80.0
	var a: Array[HeroState] = teams[0]
	var b: Array[HeroState] = teams[1]
	var top: String = "%s VS %s" % [_names(a), _names(b)]
	if Film.wide(top, 23) > room:
		top = "%s VS %s" % [_team_name(0), _team_name(1)]
	_line = Film.words(_page, top, Film.fit(top, 30, room), Palette.FG, Vector2(_mid, _y0 + 27.0 + Film.up(_mid)))
	var big: String = "TIED AGAIN" if _kind() == AGAIN else "BATTLE TIED"
	_title = Film.words(_page, big, Film.fit(big, int((_y1 - _y0) * 0.5), room - 10.0), Palette.FG, Vector2(_mid, (_y0 + _y1) * 0.5 - 1.0 + Film.up(_mid)))
	var next: String = "REMATCH NEXT TURN" if _kind() == TIE else "BOTH FLY BACK" if a.size() + b.size() == 2 else "ALL FLY BACK"
	var parts: Array = [["%d VS %d" % _power(), Film.GREY], [next, Palette.FG]]
	# No room for both: the numbers go, the bar above has them.
	if Film.wide(str(parts[0][0]) + next, 30) + 34.0 > room + 20.0:
		parts.remove_at(0)
	_low_line(_page, parts, 30, _mid - 6.0, 34.0, _y1 - 31.0)
	for w: Label in _words():
		_homes[w] = w.position
	_rays = Film.ink(_page, func(c: Control) -> void: Film.burst(c, Vector2(_ray_x, (_y0 + _y1) * 0.5 + Film.up(_ray_x)), _ray_g, _y1 - _y0))


func _words() -> Array[Label]:
	var out: Array[Label] = [_title, _line]
	out.append_array(_low)
	return out


# --- moving it --------------------------------------------------------------------------------------------------

func _shake(strong: float) -> Vector2:
	return Vector2(sin(clock * 95.0), cos(clock * 83.0)) * strong


func _pop(l: Control, at: float, from: float, takes: float) -> void:
	l.scale = Vector2.ONE * maxf(0.01, lerpf(from, 1.0, Film.out_back(Film.ease01(clock, at, takes)))) * float(clock > at)


func _step_won(out: float) -> void:
	var w: float = Film.PAGE.x
	var come: float = 1.0 - pow(1.0 - Film.ease01(clock, 0.1, 0.16), 3)
	var hit: float = clock - HIT
	var shake: Vector2 = Vector2.ZERO
	if hit > 0.0:
		shake = _shake(9.0 * (1.0 - Film.ease01(hit, 0.0, 0.22)))
	elif clock > MEET - 0.03:
		shake = _shake(5.0)
	var hold: float = Film.ease01(clock, MEET - 0.04, 0.06) * (1.0 - Film.ease01(hit, 0.0, 0.05))
	var push: float = Film.out_back(Film.ease01(hit, 0.0, 0.2))
	_cut = lerpf(w * 0.5 + sin(clock * 62.0) * 13.0 * hold, _end, push)
	_over.position = Vector2(-_fx * (size.x + 300.0) * (1.0 - come + out), 0) + shake
	_under.position = Vector2(_fx * (size.x * 0.6 + 200.0) * (1.0 - come + out), 0) + shake
	for i: int in _winners.size():
		var n: Control = _winners[i]
		var met: float = clock - MEET
		var lean: float = 11.0 * (1.0 - come) if met < 0.0 else -7.0 * exp(-7.0 * met) * cos(16.0 * met)
		var shove: float = 26.0 * sin(Film.ease01(hit, -0.02, 0.24) * PI)
		n.rotation_degrees = _fx * (lean + 9.0 * out + shove * 0.3)
		n.scale = Vector2.ONE * (1.0 + 0.07 * exp(-9.0 * maxf(hit, 0.0)) * float(hit > 0.0))
		n.position = _homes[n] + Vector2(_fx * shove, -3.0 * sin(clock * 5.0 + i))
	for n: Control in _losers:
		n.position = _homes[n] + Vector2(_fx * (26.0 * push - 190.0 * (1.0 - push)), 0)
		n.rotation_degrees = _fx * 13.0 * push
		var lit: float = lerpf(1.0, 0.55, Film.ease01(hit, 0.05, 0.25))
		n.modulate = Color(lit, lit, lit).lerp(Color(2.4, 2.2, 2.0), (1.0 - Film.ease01(hit, 0.0, 0.14)) * float(hit > 0.0))
	var say: float = HIT + 0.12
	_pop(_title, say, 1.7, 0.16)
	_line.modulate.a = Film.ease01(clock, say + 0.12, 0.12)
	for i: int in _low.size():
		_pop(_low[i], say + 0.18 + 0.12 * i, 0.0, 0.18)
	_ray_x = _x(_end) if hit > 0.0 else w * 0.5
	_ray_g = Film.ease01(hit, 0.0, 0.34) if hit > 0.0 else Film.ease01(clock, MEET - 0.02, 0.28)


## He lunges a little too far for his own balance and sinks back; the other one is gone first. Nothing hit him.
func _step_far(out: float) -> void:
	const GO: float = 0.34
	var w: float = Film.PAGE.x
	var come: float = 1.0 - pow(1.0 - Film.ease01(clock, 0.08, 0.18), 3)
	var away: float = 1.0 - pow(1.0 - Film.ease01(clock, GO - 0.02, 0.2), 3)
	_cut = lerpf(w * 0.5 - 70.0, _end, Film.out_back(Film.ease01(clock, GO, 0.3)))
	_back = lerpf(w * 0.5 + 70.0, _gap, away)
	_over.position = Vector2(-_fx * (size.x + 300.0) * (1.0 - come + out), 0)
	_under.position = Vector2(_fx * (size.x * 0.6 + 200.0) * (1.0 - come + out), 0)
	var reach: float = sin(Film.ease01(clock, GO, 0.42) * PI)
	for i: int in _winners.size():
		var n: Control = _winners[i]
		n.rotation_degrees = _fx * (11.0 * (1.0 - come) + 10.0 * reach + 9.0 * out)
		n.position = _homes[n] + Vector2(_fx * 46.0 * reach, -3.0 * sin(clock * 5.0 + i))
	var hop: float = sin(Film.ease01(clock, GO - 0.02, 0.3) * PI)
	for i: int in _losers.size():
		var n: Control = _losers[i]
		n.position = _homes[n] + Vector2(-_fx * 192.0 * (1.0 - away), -62.0 * hop - 3.0 * sin(clock * 5.0 + 2.0 + i))
		n.rotation_degrees = _fx * 9.0 * hop
	var say: float = GO + 0.26
	_pop(_title, say, 1.5, 0.16)
	_line.modulate.a = Film.ease01(clock, say + 0.12, 0.12)
	for i: int in _low.size():
		_low[i].modulate.a = Film.ease01(clock, say + 0.22 + 0.18 * i, 0.13)


## To him, to me, to him, and neither gives.
func _step_tie(out: float) -> void:
	var again: bool = _kind() == AGAIN
	var leave: float = out if again else out * out
	var come: float = 1.0 - pow(1.0 - Film.ease01(clock, 0.08, 0.17), 3)
	var u: float = clampf((clock - MEET) / (STOP - MEET), 0.0, 1.0)
	var settled: float = Film.ease01(clock, STOP, 0.1)
	var push: float = 0.0
	if clock > MEET and u < 1.0:
		push = sin(u * TAU * 1.5) * 105.0 * (1.0 - u * 0.75) + sin(clock * 70.0) * 9.0
	var open: float = Film.out_back(Film.ease01(clock, STOP, 0.2))
	_cut = lerpf(Film.PAGE.x * 0.5 + push, _inn[0], open)
	_back = lerpf(Film.PAGE.x * 0.5 + push, _inn[1], open)
	var shake: Vector2 = Vector2.ZERO
	if clock >= STOP:
		shake = _shake(9.0 * (1.0 - Film.ease01(clock, STOP, 0.2)))
	elif clock > MEET - 0.03:
		shake = _shake(5.0)
	_under.position = shake
	# The black closes as they leave.
	_under.modulate.a = 1.0 - Film.ease01(clock, OUT_TIE, 0.12)
	for s: int in 2:
		var fx: float = 1.0 if s == 0 else -1.0
		var crew: Array[Control] = _winners if s == 0 else _losers
		var off := Vector2(-fx * (size.x * 0.6 + 260.0) * (1.0 - come + leave), 0)
		for i: int in crew.size():
			var n: Control = crew[i]
			(n.get_parent() as Control).position = off + shake
			var lean: float = 11.0 * (1.0 - come) if clock < MEET else 7.0 * (1.0 - Film.ease01(clock, STOP, 0.15)) + 4.0 * sin(u * TAU * 1.5) * fx * (1.0 - u)
			n.rotation_degrees = fx * (lean - (0.0 if again else 9.0 * leave))
			n.position = _homes[n] + Vector2(push * 0.35 * (1.0 - settled), -3.0 * sin(clock * 5.0 + i))
			var v: float = maxf(0.0, clock - OUT_TIE)
			if again and v > 0.0:
				# The second time they are thrown: not with the band, which is gone at once; up and over in an arc.
				n.pivot_offset = n.size * 0.5
				n.rotation_degrees -= fx * 330.0 * v
				n.position += Vector2(-fx * 560.0 * v, -820.0 * v + 1250.0 * v * v) - off
	var bye: float = 1.0 - Film.ease01(clock, OUT_TIE - 0.02, 0.1)
	_pop(_title, STOP + 0.12, 1.35, 0.16)
	_title.modulate.a = bye
	_line.modulate.a = Film.ease01(clock, STOP + 0.22, 0.12) * bye
	for i: int in _low.size():
		_low[i].modulate.a = Film.ease01(clock, STOP + 0.32 + 0.18 * i, 0.13) * bye
	for w: Label in _words():
		w.position = _homes[w] + shake
	_ray_x = Film.PAGE.x * 0.5
	_ray_g = Film.ease01(clock, MEET - 0.02, 0.28) if clock < STOP else Film.ease01(clock, STOP, 0.3)


# --- the core that falls ----------------------------------------------------------------------------------------

func _build_cores(ls: Array[HeroState]) -> void:
	var list: Array = cores()
	var n: int = list.size()
	if n == 0:
		return
	var by: int = JsonUtil.as_int(fight.get("by", -1), -1)
	var one: bool = n == 1
	var first: Dictionary = list[0]
	# The line on top: how the battle ended stays, beside it what is asked now.
	var head: Array = _head()
	var ask: String = ("%s LOSES A CORE" % hud.hero_name(hud.state.hero(str(first.get("hero", "")))).to_upper()) if one \
			else "KNOCK OUT A CORE" if mine_to_pick() else "%s PICKS A CORE" % hud.player_name(by).to_upper()
	var small: int = 28
	var room: float = absf(_end - _inn[0]) - 130.0
	while small > 18 and Film.wide(str(head[0]) + ask, small) + 34.0 > room:
		small -= 1
	var wa: float = Film.wide(str(head[0]), small)
	var wb: float = Film.wide(ask, small)
	var x0: float = _mid - (wa + wb + 34.0) * 0.5
	for p: Array in [[head[0], head[1], x0 + wa * 0.5], [ask, Palette.FG, x0 + wa + 34.0 + wb * 0.5]]:
		var px: float = p[2]
		var pc: Color = p[1]
		_asks.append(Film.words(_page, str(p[0]), small, pc, Vector2(px, _y0 + 24.0 + Film.up(px))))
	_crowd = n > 3
	var two: bool = ls.size() > 1
	var per: float = 72.0 if ls.size() < 3 else 58.0
	_big = (74.0 if two else 80.0) if not _crowd else (62.0 if ls.size() < 3 else 50.0)
	_rings = Film.ink(_page, _draw_rings)
	_inks.append(_rings)
	var ids := PackedStringArray()
	for h: HeroState in ls:
		ids.append(h.id)
	var seen: Dictionary[int, int] = {}
	for i: int in n:
		var d: Dictionary = list[i]
		var kind: String = str(d.get("kind", ""))
		var who: int = maxi(0, ids.find(str(d.get("hero", ""))))
		var x: float = _mid + (i - (n - 1) * 0.5) * (200.0 if n < 3 else 176.0)
		var gx: float = x
		var nth: int = seen.get(who, 0)
		seen[who] = nth + 1
		if _crowd:
			# In a crowd the cores stand by whose they are, with his name under them.
			var mates: int = list.filter(func(e: Dictionary) -> bool: return str(e.get("hero", "")) == str(d.get("hero", ""))).size()
			gx = _mid + (who - (ls.size() - 1) * 0.5) * (per * 2.0 + (52.0 if ls.size() < 3 else 24.0))
			x = gx + (nth - (mates - 1) * 0.5) * per
		var pic: Control = Film.core(_page, kind, _big)
		var id: String = str(d.get("core", ""))
		if mine_to_pick():
			pic.mouse_filter = Control.MOUSE_FILTER_STOP
			pic.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			pic.mouse_entered.connect(func() -> void: _hot = id)
			pic.mouse_exited.connect(func() -> void: _hot = "" if _hot == id else _hot)
			pic.gui_input.connect(func(e: InputEvent) -> void:
				var mb := e as InputEventMouseButton
				if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and waits():
					_hot = id
					picked.emit(id))
		var ny: float = _y1 - (42.0 if two else 25.0)
		var hero: String = hud.hero_name(hud.state.hero(str(d.get("hero", "")))).to_upper()
		var name_at := Vector2(gx, ny + (22.0 if _crowd else 0.0))
		var own_at := Vector2(gx, ny + (-2.0 if _crowd else 22.0))
		var name_l: Label = Film.words(_page, str(CoreLooks.NAMES.get(kind, kind)), 21 if _crowd else 23, Palette.FG, name_at + Vector2(0, Film.up(gx)))
		var own_l: Label = Film.words(_page, hero, Film.fit(hero, 20 if _crowd else 17, per * 2.0 + 30.0 if _crowd else 170.0), Color("d8d1c4") if _crowd else Film.GREY, own_at + Vector2(0, Film.up(gx)))
		own_l.visible = two and (not _crowd or nth == 0)
		_cores.append({"id": id, "kind": kind, "who": who, "pic": pic, "name": name_l, "own": own_l,
			"at": Vector2(x, _y0 + (_y1 - _y0) * 0.5 - (14.0 if two else 5.0) + Film.up(x)), "ring": 0.0})


func _step_cores() -> void:
	var gone: float = Film.ease01(clock, FLY - 0.12, 0.14)
	if clock > FLY - 0.12:
		for w: Label in _words():
			w.modulate.a = minf(w.modulate.a, 1.0 - gone)
	var asking: float = Film.ease01(clock, FLY + 0.1, 0.16) * (1.0 - Film.ease01(clock, _t_go + 0.02, 0.12))
	for l: Label in _asks:
		l.modulate.a = asking
	var mine: bool = mine_to_pick()
	var one: bool = _cores.size() == 1
	var lit: String = chosen if not chosen.is_empty() else _hot
	# He is shaken as they come out of him.
	var jolt: float = (1.0 - Film.ease01(clock, FLY, 0.4)) * float(clock > FLY)
	for i: int in _losers.size():
		_losers[i].position.x += sin(clock * 80.0) * 9.0 * jolt
		if jolt > 0.0:
			_losers[i].modulate = _losers[i].modulate.lerp(Color(1.7, 1.6, 1.5), jolt * 0.7)
	for i: int in _cores.size():
		var c: Dictionary = _cores[i]
		var pic: Control = c["pic"]
		var there: Vector2 = c["at"]
		var man: Control = _losers[mini(JsonUtil.as_int(c["who"]), _losers.size() - 1)]
		var here: Vector2 = _homes[man] + man.size * 0.5
		var go: float = Film.ease01(clock, FLY + i * 0.11, 0.38)
		var e: float = Film.out_back(go)
		var at: Vector2 = here.lerp(there, e) - Vector2(0, sin(go * PI) * 60.0)
		var big: float = lerpf(0.25, 1.0, e)
		var turn: float = Film.tilt() - _fx * (1.0 - e) * 200.0
		var this: bool = c["id"] == lit and not one
		var bright: float = 1.0
		if this:
			big *= 1.08
		elif not one and not lit.is_empty():
			bright = 0.65
		var pic_a: float = 1.0
		if clock > _t_go:
			if c["id"] == chosen:
				var fly: float = Film.ease01(clock, _t_go + 0.22, LANDS - 0.22)
				big *= 1.0 + 0.3 * sin(Film.ease01(clock, _t_go, 0.22) * PI)
				if CoreLooks.is_big(str(c["kind"])):
					# One of Bochet's is gone the moment it is lost: it swells and bursts where it hangs.
					var pop: float = Film.ease01(clock, _t_go + 0.1, 0.24)
					big *= 1.0 + 0.75 * pop
					pic_a = 1.0 - pop
					bright = 1.0 + 1.8 * pop
				else:
					at = there.lerp(_table_point(there), fly) - Vector2(0, sin(fly * PI) * 150.0)
					turn = Film.tilt() + 540.0 * fly
					big *= lerpf(1.0, 0.75, fly)
					if fly >= 1.0:
						pic_a = 0.0
						_tell_landed()
			else:
				var back: float = Film.smooth(Film.ease01(clock, _t_go + 0.04, 0.22))
				at = there.lerp(here, back)
				big = lerpf(1.0, 0.2, back)
				pic_a = 1.0 - float(back >= 1.0)
		pic.visible = go > 0.0 and pic_a > 0.0
		Film.at_mid(pic, at)
		pic.scale = Vector2.ONE * maxf(big, 0.01)
		pic.rotation_degrees = turn
		pic.modulate = Color(bright, bright, bright, pic_a)
		c["ring"] = 0.0
		if mine:
			c["ring"] = Film.ease01(clock, FLY + 0.36 + i * 0.11, 0.12) * (1.0 - Film.ease01(clock, _t_go + 0.04, 0.1)) * (1.0 if this else 0.75 if bright >= 1.0 else 0.5)
			c["wide"] = 5.0 if this else 3.0
			c["mid"] = at
			c["r"] = _big * 0.5 * big + (10.0 if this else 8.0)
		var said: float = Film.ease01(clock, FLY + 0.32 + i * 0.11, 0.14) * (1.0 - Film.ease01(clock, _t_go, 0.12))
		var name_l: Label = c["name"]
		var own_l: Label = c["own"]
		name_l.modulate = Color(Palette.GOLD / Palette.FG if this else Color.WHITE, said * minf(bright, 1.0) * (1.0 if not _crowd or this else 0.0))
		own_l.modulate.a = said * (minf(bright, 1.0) if not _crowd else 1.0)


func _draw_rings(c: Control) -> void:
	for d: Dictionary in _cores:
		var a: float = d["ring"]
		if a <= 0.0:
			continue
		var pts := PackedVector2Array()
		var o: Vector2 = d["mid"]
		for i: int in 7:
			pts.append(o + Vector2.from_angle(deg_to_rad(60.0 * i - 90.0 + Film.tilt())) * JsonUtil.as_float(d["r"]))
		c.draw_polyline(pts, Color(Palette.GOLD, a), JsonUtil.as_float(d["wide"]), true)


## Where the fallen core lies on the table, on this page; without a table (a test) it falls straight down.
func _table_point(from: Vector2) -> Vector2:
	if not hud.core_spot.is_valid():
		return from + Vector2(0, 300)
	var at: Vector2 = hud.core_spot.call(chosen)
	return at - _page.position
