extends Node2D

const DemoArt = preload("res://presentation/demo_art.gd")
var _appearance: Dictionary = {}
var _demo_unit: Node2D
var _demo_at := Vector2.ZERO
var demo_sprite_rect := Rect2(-20, -45, 40, 55)
var demo_badge_at := Vector2(0, -69)
var demo_sequenced := false
var demo_playing := false
var demo_hp := -1
var demo_offset := Vector2.ZERO:
	set(value):
		demo_offset = value
		queue_redraw()
var _direction := "left"
var _walk := 0.0
var _damage_flash := 0.0
var _heal_flash := 0.0
var animation_settings: RefCounted
var acting_phase: float = 0.0
var ring_radius: float = 26.0
var ring_alpha: float = 1.0
var _presentation_stopped: bool = false


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _presentation_stopped:
		animation_settings.changed.connect(_on_settings_changed)
	_sync_breathing()


func apply_snapshot(appearance: Dictionary) -> void:
	_appearance = appearance.duplicate(true)
	_sync_breathing()
	queue_redraw()


func snapshot() -> Dictionary:
	return _appearance.duplicate(true)


func reset_pose() -> void:
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE


func stop_presentation() -> void:
	_presentation_stopped = true
	_disconnect_settings()
	_reset_breathing()
	set_process(false)


func _process(delta: float) -> void:
	if is_instance_valid(_demo_unit):
		_walk = maxf(0.0, _walk - delta)
		_damage_flash = maxf(0.0, _damage_flash - delta)
		_heal_flash = maxf(0.0, _heal_flash - delta)
	var speed: float = 1.0 if animation_settings == null else float(animation_settings.speed)
	acting_phase = fmod(acting_phase + delta * speed * TAU / 1.2, TAU)
	var pulse: float = (1.0 - cos(acting_phase)) * 0.5
	ring_radius = 26.0 + pulse * 0.8
	ring_alpha = 1.0 - pulse * 0.24
	queue_redraw()


func _sync_breathing() -> void:
	var skip: bool = DisplayServer.get_name() == "headless" if animation_settings == null else bool(animation_settings.should_skip())
	var active: bool = (is_instance_valid(_demo_unit) or bool(_appearance.get("acting", false))) and not _presentation_stopped and not skip
	set_process(active)
	if not active:
		_reset_breathing()


func _reset_breathing() -> void:
	acting_phase = 0.0
	ring_radius = 26.0
	ring_alpha = 1.0
	queue_redraw()


func _on_settings_changed() -> void:
	_sync_breathing()


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_on_settings_changed):
		animation_settings.changed.disconnect(_on_settings_changed)


func _exit_tree() -> void:
	stop_presentation()


func show_demo_unit(unit: Node2D, at: Vector2) -> void:
	if _demo_unit == null:
		_demo_unit = unit
		_direction = "right" if not unit.enemy else "left"
		unit.damaged.connect(func(_amount: int) -> void:
			if not demo_sequenced and is_processing():
				show_demo_impact(false))
		unit.healed.connect(func(_amount: int) -> void:
			if not demo_sequenced and is_processing():
				show_demo_impact(true))
		_sync_breathing()
	elif at != _demo_at:
		var move := at - _demo_at
		if absf(move.x) >= absf(move.y) * 0.7:
			_direction = "right" if move.x > 0 else "left"
		else:
			_direction = "front" if move.y > 0 else "back"
		_walk = 0.28 if is_processing() else 0.0
	_demo_at = at
	queue_redraw()


func show_demo_impact(healing: bool) -> void:
	if healing:
		_heal_flash = 0.34
	else:
		_damage_flash = 0.26
	queue_redraw()


func _draw_demo() -> void:
	var unit := _demo_unit
	var foot := Vector2(0, 9)
	var team_color := Color("b5d4aa") if not unit.enemy else Color("e08d78")
	var shadow := PackedVector2Array([foot+Vector2(-17,-2),foot+Vector2(-11,-5),foot+Vector2(11,-5),
		foot+Vector2(17,-2),foot+Vector2(17,1),foot+Vector2(10,5),foot+Vector2(-10,5),foot+Vector2(-17,1)])
	draw_colored_polygon(shadow, Color(0.09,0.07,0.10,0.83))
	var ring := shadow.duplicate()
	ring.append(shadow[0])
	var acting := not demo_playing and bool(_appearance.get("acting", false))
	if acting or bool(_appearance.get("selected", false)):
		draw_polyline(ring, Color(0.98,0.77,0.42,ring_alpha), 2)
	var textures: Array[Texture2D]
	if not unit.template_id.is_empty():
		var sprite_id: String = "B01" if unit.template_id == "B03" else unit.template_id
		var actor := DemoArt.texture("enemies", sprite_id)
		if actor == null:
			actor = DemoArt.texture("enemies", ["EN01","EN02","EN03"][absi(String(unit.marker).hash()) % 3])
		textures.append(actor)
	else:
		var key := String(unit.get_meta("persistent_dog_id", unit.display_name))
		var breed := String(unit.get_meta("demo_breed", unit.character_id))
		textures = DemoArt.dog_layers(key, breed, _direction, clampi(ceili(_walk * 10.5), 0, 3))
	var bob := -1 if acting_phase > PI and unit.enemy else 0
	var sprite_top := -32.0
	var sprite_rect := Rect2()
	for layer: Texture2D in textures:
		if layer == null:
			continue
		var offset := Vector2(-floorf(layer.get_width() * 0.5), -layer.get_height() + 14 + bob) + demo_offset
		if _damage_flash > 0.10:
			draw_texture(layer, foot + offset, Color("ffc4b5"))
		else:
			draw_texture(layer, foot + offset, Color("c7a7eb") if unit.template_id == "B03" else Color.WHITE)
		var rect := Rect2(DemoArt.bounds(layer))
		rect.position += foot + offset
		sprite_rect = rect if not sprite_rect.has_area() else sprite_rect.merge(rect)
		sprite_top = minf(sprite_top, rect.position.y - 4.0)
	if sprite_rect.has_area():
		demo_sprite_rect = sprite_rect
	var width := 34.0 if unit.enemy else 32.0
	var health_y := 15.0 if unit.enemy else sprite_top
	draw_rect(Rect2(-width / 2 - 1, health_y - 1, width + 2, 5), DemoArt.INK)
	draw_rect(Rect2(-width / 2, health_y, width, 3), Color("69423d"))
	var hp: int = unit.hp if demo_hp < 0 else demo_hp
	draw_rect(Rect2(-width / 2, health_y, floorf(width * hp / maxi(1, unit.max_hp)), 3), team_color)
	var status_index := 0
	for id: String in unit.statuses.entries:
		var badge := DemoArt.icon(id)
		if badge == null:
			continue
		draw_texture_rect(badge, Rect2(-17 + 12 * status_index, sprite_top - 14, 13, 13), false)
		status_index += 1
		if status_index == 3:
			break
	demo_badge_at = Vector2(0, sprite_top - (25 if status_index > 0 else 11))
	if _damage_flash > 0.0 or _heal_flash > 0.0:
		var hurt := _damage_flash > 0.0
		var ratio := _damage_flash / 0.26 if hurt else _heal_flash / 0.34
		var tint := Color("ffb17b") if hurt else Color("bedda0")
		tint.a = ratio
		for point: Vector2 in [Vector2(-8,-8), Vector2(10,-4), Vector2(-15,4), Vector2(14,3)]:
			var spark := (Vector2(0,-17) + point * (1.25 - ratio * 0.44) + Vector2(0,-9 * (1.0 - ratio))).round()
			draw_rect(Rect2(spark, Vector2(2,2)), tint)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-21, 8), String(unit.marker), HORIZONTAL_ALIGNMENT_RIGHT, 10, 11, team_color)


func _draw() -> void:
	if is_instance_valid(_demo_unit):
		_draw_demo()
		return
	var marker: String = String(_appearance.get("marker", ""))
	if _appearance.get("shape", "DOG") == "DOG":
		draw_circle(Vector2.ZERO, 17.0, Color("f3c568"))
		draw_arc(Vector2.ZERO, 17.0, 0.0, TAU, 48, Color("211d22"), 2.0, true)
		draw_string(ThemeDB.fallback_font, Vector2(-6, 6), marker, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("211d22"))
		if bool(_appearance.get("selected", false)):
			draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 48, Color("ffffff"), 2.0, true)
	else:
		var tint: Color = _appearance.get("tint", Color("e67878"))
		draw_rect(Rect2(-16.0, -16.0, 32.0, 32.0), tint)
		draw_rect(Rect2(-16.0, -16.0, 32.0, 32.0), Color("351c24"), false, 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(-6, 6), marker, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("351c24"))
	if bool(_appearance.get("acting", false)):
		draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 48, Color(0.41, 0.89, 0.93, ring_alpha), 3.0, true)
