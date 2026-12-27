class_name RoundDrum
extends Control
## The revolver's cylinder over a pile of rounds in the hand (Marko 2026-12-27, pick R1): tokens that may be fired
## any number at once lie as one pile, and a click on it opens this. Each chamber holds one of them: a click takes it
## out or puts it back, FIRE plays the ones that are in, all as one play.

signal fired(count: int)
signal closed

const R: float = 74.0
const GOLD := Color("f4b62a")
const INK := Color("131110")
const STEP: float = 0.1

## Each chamber with a round: is it to be fired?
var rounds: Array[bool] = []
## func(n: int) -> String: what n of them give.
var gain: Callable
## The top middle of the pile, in this control's own space.
var pile := Vector2.ZERO

var _open: float = 0.0
var _turn: float = 0.0
var _spent: int = -1
var _hot: int = -1
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 60


func load_rounds(n: int) -> void:
	rounds.clear()
	for _i: int in n:
		rounds.append(true)
	_spent = -1
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "_open", 1.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_turn", TAU, 0.55).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Sound.play(get_tree(), "tick")


## The pile holds `n` now (one was taken away, or more came): the drum follows, new rounds loaded.
func holds(n: int) -> void:
	if is_firing() or n == rounds.size():
		return
	while rounds.size() > n:
		rounds.pop_back()
	while rounds.size() < n:
		rounds.append(true)


func count() -> int:
	return rounds.count(true)


func is_firing() -> bool:
	return _spent >= 0


func toggle(i: int) -> void:
	if is_firing() or i < 0 or i >= rounds.size():
		return
	rounds[i] = not rounds[i]
	Sound.play(get_tree(), "tick")


## Fires what is loaded: the cylinder turns a chamber per round and goes.
func fire() -> void:
	var n: int = count()
	if is_firing() or n == 0:
		return
	_spent = 0
	if _tween != null:
		_tween.kill()
	_open = 1.0
	_tween = create_tween()
	for i: int in n:
		_tween.tween_property(self, "_turn", -TAU / _chambers() * (i + 1), STEP)
		_tween.tween_callback(func() -> void: _spent += 1)
	_tween.tween_property(self, "_open", 0.0, 0.18)
	_tween.tween_callback(func() -> void: closed.emit())
	fired.emit(n)


func shut() -> void:
	if is_firing():
		return
	if _tween != null:
		_tween.kill()
	_spent = 0
	rounds.clear()
	_tween = create_tween()
	_tween.tween_property(self, "_open", 0.0, 0.14)
	_tween.tween_callback(func() -> void: closed.emit())


## A left click at `at` (this control's space): true when it was the drum's.
func press(at: Vector2) -> bool:
	if _open < 0.5 or is_firing():
		return false
	var i: int = chamber_at(at)
	if i >= 0:
		toggle(i)
		return true
	if _fire_rect().has_point(at):
		if count() > 0:
			fire()
		else:
			Sound.play(get_tree(), "nope")
		return true
	# Beside the chambers, but still on the metal: nothing.
	return at.distance_to(middle()) <= R + 6.0


## The chamber with a round at `at`, -1 for none.
func chamber_at(at: Vector2) -> int:
	for i: int in rounds.size():
		if at.distance_to(chamber(i)) <= _bore() + 3.0:
			return i
	return -1


func middle() -> Vector2:
	return pile + Vector2(0, -160.0)


func chamber(i: int) -> Vector2:
	return middle() + Vector2.from_angle(_turn + TAU * i / _chambers() - PI / 2.0) * R * 0.64


func _chambers() -> int:
	return maxi(rounds.size(), 6)


func _bore() -> float:
	return minf(18.0, R * 0.64 * sin(PI / _chambers()) - 2.0)


func _fire_rect() -> Rect2:
	return Rect2(middle() + Vector2(-80, R + 5.0), Vector2(160, 46))


func _process(_delta: float) -> void:
	_hot = chamber_at(get_local_mouse_position()) if not is_firing() else -1
	queue_redraw()


func _draw() -> void:
	if _open <= 0.02:
		return
	var o: Vector2 = middle()
	draw_set_transform(o * (1.0 - _open) + Vector2(0, 90.0 * (1.0 - _open)), 0.0, Vector2.ONE * _open)
	draw_circle(o + Vector2(0, 5), R + 5.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	for ring: Array in [[4.0, INK], [0.0, Color("5c626b")], [-5.0, Color("7c838d")], [-9.0, Color("666d77")]]:
		var wide: float = ring[0]
		var c: Color = ring[1]
		draw_circle(o, R + wide, c, true, -1.0, true)
	var n: int = _chambers()
	for i: int in n:
		draw_circle(o + Vector2.from_angle(_turn + TAU * (i + 0.5) / n - PI / 2.0) * (R + 3.0), 66.0 / n, INK, true, -1.0, true)
	# While it fires the rounds leave in turn, only the ones that were in.
	var out: int = maxi(_spent, 0)
	var bore: float = _bore()
	for i: int in n:
		var p: Vector2 = chamber(i)
		draw_circle(p, bore + 1.5, Color("2a2d32"), true, -1.0, true)
		draw_circle(p, bore, Color("0f1012"), true, -1.0, true)
		if i >= rounds.size():
			continue
		var on: bool = rounds[i]
		if on and out > 0:
			out -= 1
			continue
		_round(p, bore - 1.0, on)
		if i == _hot:
			draw_arc(p, bore + 3.0, 0.0, TAU, 32, Color.WHITE, 2.5, true)
	draw_circle(o, 22.0, INK, true, -1.0, true)
	var k: int = count() - maxi(_spent, 0)
	_text(str(k), o + Vector2(0, 11), 31, GOLD)
	if gain.is_valid() and count() > 0 and not (_spent >= 0 and rounds.is_empty()):
		var says: String = gain.call(count())
		if not says.is_empty():
			var w: float = maxf(UiTheme.display_heavy().get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 28.0, 120.0)
			_slant(Rect2(o + Vector2(-w * 0.5, -R - 38.0), Vector2(w, 27)), INK, 7.0)
			_text(says, o + Vector2(0, -R - 18.0), 18, Color("ffe9a8"))
	if _spent < 0:
		var mid: Vector2 = _fire_rect().get_center()
		var hover: bool = _fire_rect().has_point(get_local_mouse_position())
		var can: bool = count() > 0
		_slant(Rect2(mid - Vector2(74, 21), Vector2(148, 42)), INK, 11.0)
		_slant(Rect2(mid - Vector2(71, 18), Vector2(142, 36)), (GOLD.lightened(0.3) if hover else GOLD) if can else Color("5b5344"), 10.0)
		_text("FIRE ×%d" % count(), mid + Vector2(0, 9), 24, INK)
	draw_set_transform(Vector2.ZERO)


## A round seen from behind: brass when it is to be fired, dull when it was taken out.
func _round(p: Vector2, r: float, on: bool) -> void:
	var rim: Color = Color("a8741a") if on else Color("4b4437")
	for c: Array in [[1.0, rim], [0.87, Color("ffcf57") if on else Color("6b6250")], [0.45, rim], [0.34, Color("e0a02c") if on else Color("5b5344")]]:
		var k: float = c[0]
		var col: Color = c[1]
		draw_circle(p, r * k, col, true, -1.0, true)


func _slant(r: Rect2, c: Color, lean: float) -> void:
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(lean, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(lean, 0), Vector2(r.position.x, r.end.y)]), c)


func _text(t: String, at: Vector2, px: int, c: Color) -> void:
	var f: Font = UiTheme.display_heavy()
	draw_string(f, at - Vector2(f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)


## The mark of a pile in the hand: two more edges behind the card and ×N on its corner.
class Pile:
	extends Control

	const VIOLET := Color("9a7bff")

	var many: int = 1

	func _init(n: int, card: Vector2) -> void:
		many = n
		size = card
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for k: int in mini(many - 1, 2):
			var e: float = 5.0 * (k + 1)
			draw_polyline(PackedVector2Array([Vector2(14.0 + e, -e), Vector2(size.x + e, -e), Vector2(size.x + e, size.y)]), Color(VIOLET, 0.95 - 0.35 * k), 3.0, true)
		var at := Vector2(size.x - 8.0, 2.0)
		draw_circle(at, 23.0, INK, true, -1.0, true)
		draw_circle(at, 20.0, VIOLET, true, -1.0, true)
		var f: Font = UiTheme.display_heavy()
		var t: String = "×%d" % many
		draw_string(f, at + Vector2(-f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x * 0.5, 8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color.WHITE)
