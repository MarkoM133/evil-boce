class_name RealTime
extends RefCounted
## Seconds of real time for what must go on while the game clock stands still (a paused replay sets
## Engine.time_scale to 0, so every `_process` gets a delta of 0): the camera, the bug box, the network's pings.

static func step(delta: float) -> float:
	if Engine.time_scale > 1.0:
		# A replay at 2× or 4×: the camera keeps its own pace.
		return delta / Engine.time_scale
	if Engine.time_scale > 0.0:
		return delta
	return 1.0 / maxf(Engine.get_frames_per_second(), 10.0)
