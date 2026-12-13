class_name BugClip
extends Node
## The last seconds of the screen for a bug report (F8, Marko 2026-12-13: on by default, Settings →
## Interface turns it off). A small SubViewport shows the main screen scaled down and is read back a few
## times a second, so only a 480×270 picture crosses from the GPU, never the full screen.

const SIZE := Vector2i(480, 270)
const FPS: float = 4.0
const SECONDS: float = 10.0

## Oldest first; at most FPS × SECONDS.
var frames: Array[Image] = []
## Nothing is taken while true (a report box is open, a replay, the end screen).
var paused: bool = false

var _vp: SubViewport
var _since: float = 0.0
var _busy: bool = false


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var view := TextureRect.new()
	view.texture = get_viewport().get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.position = Vector2.ZERO
	view.size = Vector2(SIZE)
	_vp.add_child(view)
	add_child(_vp)


func _process(delta: float) -> void:
	if not GameSettings.bug_clip():
		if not frames.is_empty():
			frames.clear()
		return
	if paused or _busy:
		return
	_since += delta
	if _since < 1.0 / FPS:
		return
	_since = 0.0
	_busy = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	_busy = false
	if not is_instance_valid(_vp):
		return
	var img: Image = _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	frames.append(img)
	while frames.size() > int(FPS * SECONDS):
		frames.pop_front()
