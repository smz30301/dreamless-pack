extends RefCounted

signal changed

const SPEEDS: Array[float] = [1.0, 2.0, 4.0]

var speed: float = 1.0:
	set(value):
		if not SPEEDS.has(value) or speed == value:
			return
		speed = value
		changed.emit()
var skip_animations: bool = false:
	set(value):
		if skip_animations == value:
			return
		skip_animations = value
		changed.emit()
var headless_realtime: bool = false:
	set(value):
		if headless_realtime == value:
			return
		headless_realtime = value
		changed.emit()


func _init() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	skip_animations = arguments.has("--skip-animations")
	headless_realtime = arguments.has("--animation-mode")
	for argument: String in arguments:
		if not argument.begins_with("--animation-mode="):
			continue
		var mode: String = argument.trim_prefix("--animation-mode=")
		if mode in ["1", "2", "4", "skip"]:
			headless_realtime = true
			if mode == "skip":
				skip_animations = true
			else:
				speed = float(mode)


func set_speed(value: float) -> bool:
	if not SPEEDS.has(value):
		return false
	speed = value
	return true


func should_skip() -> bool:
	return skip_animations or (DisplayServer.get_name() == "headless" and not headless_realtime)


func duration(base_seconds: float) -> float:
	return 0.0 if should_skip() else maxf(0.0, base_seconds) / speed
