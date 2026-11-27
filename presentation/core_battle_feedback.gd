extends Node2D

signal finished

const Settings = preload("res://presentation/animation_settings.gd")
const Unit = preload("res://run/core_unit.gd")
const Art = preload("res://presentation/demo_art.gd")
const GOLD := Color("ffd57e")
const ALLY := Color("c1e69e")
const ENEMY := Color("ef9b7b")
const MAGIC := Color("bba9ff")

var settings := Settings.new()
var playing := false
var board: Control
var path := PackedVector2Array()
var cue_from := Vector2.ZERO
var cue_to := Vector2.ZERO
var cue_color := GOLD
var cue_kind := ""
var cue_progress := 0.0:
	set(value):
		cue_progress = value
		queue_redraw()
var sound := AudioStreamPlayer.new()
var sounds := {}


func _ready() -> void:
	z_index = 380
	sound.max_polyphony = 4
	sound.volume_db = -15
	add_child(sound)


func play(events: Array[Dictionary]) -> void:
	playing = true
	var moved := {}
	var health := {}
	for event in events:
		var unit: Unit = event.get("unit")
		if not is_instance_valid(unit):
			continue
		var visual := unit.visual_root
		visual.demo_playing = true
		if event.has("path") and not moved.has(unit):
			moved[unit] = true
			var origin: Vector2 = board.surface(event.origin)
			_position_unit(unit, origin)
			visual.show_demo_unit(unit, origin)
		if event.has("hp") and not health.has(unit):
			health[unit] = true
			visual.demo_hp = int(event.hp) + int(event.amount) * (1 if event.kind == "hit" else -1)
		if event.kind == "fall":
			unit.show()
		visual.queue_redraw()
	_replay.call_deferred(events)


func _replay(events: Array[Dictionary]) -> void:
	for event in events:
		var unit: Unit = event.get("unit")
		if event.kind == "object_hit":
			await _impact(board.surface(event.hex), "−%d" % event.amount, ENEMY, "hit")
		elif not is_instance_valid(unit) or not is_instance_valid(unit.visual_root):
			continue
		else:
			match String(event.kind):
				"move", "shove":
					await _move(unit, event)
				"attack", "skill", "guard":
					await _pose(unit, event)
				"hit", "heal", "block", "stress":
					await _health_feedback(unit, event)
				"fall":
					await _fall(unit)
	for unit: Unit in board.battle.actors:
		var visual := unit.visual_root
		visual.demo_playing = false
		visual.demo_hp = -1
		visual.queue_redraw()
	playing = false
	finished.emit()


func _position_unit(unit: Unit, point: Vector2) -> void:
	var visual := unit.visual_root
	visual.position = point.round() - unit.position
	visual.z_index = 64 + roundi(point.y)


func _move(unit: Unit, event: Dictionary) -> void:
	var visual := unit.visual_root
	var start: Vector2 = board.surface(event.origin)
	path = PackedVector2Array([start])
	for at: Vector2i in event.path:
		path.append(board.surface(at))
	cue_color = ENEMY if unit.enemy else ALLY
	cue_kind = "path"
	queue_redraw()
	for index in range(1, path.size()):
		var from := path[index - 1]
		var to := path[index]
		visual.show_demo_unit(unit, to)
		var duration := 0.10 if event.kind == "shove" else 0.14
		if from.distance_to(to) > 70.0:
			duration += 0.055
		var motion := create_tween()
		motion.tween_method(func(progress: float) -> void:
			_position_unit(unit, from.lerp(to, progress))
			visual.demo_offset = Vector2(0, -sin(progress * PI) * 5.0).round(),
			0.0, 1.0, settings.duration(duration)).set_trans(Tween.TRANS_SINE)
		await motion.finished
		_play_sound("step")
	path.clear()
	await _impact(path_endpoint(unit), "", cue_color, "", 0.09)


func path_endpoint(unit: Unit) -> Vector2:
	return unit.position + unit.visual_root.position


func _pose(unit: Unit, event: Dictionary) -> void:
	var visual := unit.visual_root
	var origin: Vector2 = board.surface(event.origin)
	var to: Vector2 = board.surface(event.hex)
	var direction := origin.direction_to(to)
	cue_kind = String(event.kind)
	cue_color = GOLD if cue_kind == "guard" else (MAGIC if cue_kind == "skill" else (ENEMY if unit.enemy else ALLY))
	cue_from = origin
	cue_to = to
	cue_progress = 0.0
	_play_sound(cue_kind)
	var lunge := 16.0 if cue_kind == "attack" and origin.distance_to(to) < 64.0 else 6.0
	var tween := create_tween()
	tween.tween_property(visual, "demo_offset", -direction * 5.0, settings.duration(0.055))
	tween.tween_property(visual, "demo_offset", direction * lunge, settings.duration(0.075)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "cue_progress", 1.0, settings.duration(0.075))
	tween.tween_property(visual, "demo_offset", Vector2.ZERO, settings.duration(0.045))
	await tween.finished
	cue_kind = ""
	queue_redraw()


func _health_feedback(unit: Unit, event: Dictionary) -> void:
	var visual := unit.visual_root
	var at := path_endpoint(unit)
	match String(event.kind):
		"block":
			await _impact(at, "格挡", GOLD, "guard", 0.11)
		"stress":
			await _impact(at, "压力 +%d" % event.amount, MAGIC, "skill")
		"heal":
			visual.demo_hp = int(event.hp)
			visual.show_demo_impact(true)
			await _impact(at, "+%d" % event.amount, ALLY, "heal")
		"hit":
			visual.demo_hp = int(event.hp)
			visual.show_demo_impact(false)
			var heavy := int(event.amount) >= 12 or int(event.hp) == 0
			var recoil := Vector2(1 if unit.enemy else -1, -0.4) * (9 if heavy else 5)
			var tween := create_tween()
			tween.tween_property(visual, "demo_offset", recoil, settings.duration(0.04))
			if heavy:
				tween.tween_interval(settings.duration(0.05))
			tween.tween_property(visual, "demo_offset", Vector2.ZERO, settings.duration(0.08))
			await _impact(at, "−%d" % event.amount, ENEMY, "heavy" if heavy else "hit", 0.18 if heavy else 0.13)


func _impact(at: Vector2, caption: String, color: Color, sound_id: String, duration: float = 0.14) -> void:
	cue_kind = "impact"
	cue_from = at
	cue_color = color
	cue_progress = 0.0
	_play_sound(sound_id)
	if not caption.is_empty():
		var label := Label.new()
		label.text = caption
		label.position = at + Vector2(-44, -58)
		label.custom_minimum_size.x = 88
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", board.get_theme_default_font())
		label.add_theme_font_size_override("font_size", 23 if sound_id == "heavy" else 18)
		label.add_theme_color_override("font_color", color)
		label.add_theme_color_override("font_outline_color", Color("251c22"))
		label.add_theme_constant_override("outline_size", 6)
		add_child(label)
		var floating := label.create_tween().set_parallel()
		floating.tween_property(label, "position:y", label.position.y - 30.0, settings.duration(0.43)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		floating.tween_property(label, "modulate:a", 0.0, settings.duration(0.16)).set_delay(settings.duration(0.27))
		floating.chain().tween_callback(label.queue_free)
	var tween := create_tween()
	tween.tween_property(self, "cue_progress", 1.0, settings.duration(duration))
	await tween.finished
	cue_kind = ""
	queue_redraw()


func _fall(unit: Unit) -> void:
	var visual := unit.visual_root
	_play_sound("fall")
	var tween := create_tween().set_parallel()
	tween.tween_property(visual, "rotation", 0.26 if unit.enemy else -0.26, settings.duration(0.20))
	tween.tween_property(visual, "demo_offset", Vector2(0, 9), settings.duration(0.20))
	tween.tween_property(visual, "modulate:a", 0.0, settings.duration(0.20))
	await tween.finished
	unit.hide()
	visual.reset_pose()
	visual.demo_offset = Vector2.ZERO


func _draw() -> void:
	var ink := cue_color
	match cue_kind:
		"path":
			draw_polyline(path, Color(ink, 0.75), 2.3, true)
			for point: Vector2 in path:
				draw_circle(point, 3.0, ink)
		"attack", "skill":
			if cue_progress <= 0.0:
				return
			var from := cue_from - Vector2(0, 19)
			var to := cue_to - Vector2(0, 19)
			if from.distance_squared_to(to) > 1.0:
				var reach := from.lerp(to, cue_progress)
				draw_line(reach.lerp(from, 0.32), reach, Color(ink, 0.82), 3.0, true)
				draw_circle(reach, 3.5, ink)
			Art.ground_rune(self, cue_to, Color(ink, 0.76))
		"guard":
			var center := cue_from - Vector2(0, 14)
			draw_arc(center, 21.0, -2.6, 0.6, 18, Color(ink, 0.75), 3.0, true)
			draw_arc(center, 25.0, 0.7, 2.8, 18, Color(ink, 0.58), 2.0, true)
		"impact":
			ink.a = 1.0 - cue_progress
			for index in 7:
				var direction := Vector2.from_angle(index * TAU / 7.0)
				var point := cue_from - Vector2(0, 10) + direction * (8.0 + cue_progress * 16.0)
				draw_line(point, point + direction * 5.0, ink, 2.0, true)


func _play_sound(id: String) -> void:
	if id.is_empty() or DisplayServer.get_name() == "headless":
		return
	if not sounds.has(id):
		sounds[id] = _make_sound(id)
	sound.stream = sounds[id]
	sound.play()


func _make_sound(id: String) -> AudioStreamWAV:
	# Short synthesized cues keep the demo independent of external audio assets.
	var tones := {"step": [108.0, 0.070, 0.24], "attack": [210.0, 0.060, 0.74], "hit": [104.0, 0.105, 0.57],
		"heavy": [70.0, 0.145, 0.60], "guard": [510.0, 0.15, 0.19], "skill": [350.0, 0.15, 0.14],
		"heal": [660.0, 0.20, 0.06], "fall": [54.0, 0.20, 0.27]}
	var spec: Array = tones[id]
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var count := roundi(float(spec[1]) * stream.mix_rate)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for index in count:
		var seconds := float(index) / stream.mix_rate
		var ratio := float(index) / count
		var phase := TAU * float(spec[0]) * seconds * (1.0 - 0.30 * ratio)
		var envelope := minf(1.0, ratio * 40.0) * pow(1.0 - ratio, 2.4)
		var blend := lerpf(sin(phase) * 0.75 + sin(phase * 2.03) * 0.25, rng.randf_range(-1.0, 1.0), float(spec[2]))
		var level := 0.48 if id == "step" else 0.82
		samples.encode_s16(index * 2, roundi(30000.0 * level * blend * envelope))
	stream.data = samples
	return stream
