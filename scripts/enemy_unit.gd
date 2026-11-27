extends Node2D

const EnemyData = preload("res://enemy/enemy_data.gd")
const UnitVisual = preload("res://presentation/unit_visual.gd")
var visual_root: Node2D
@export var enemy_data: EnemyData
var ecology_state: Dictionary = {"charged":false,"cell":Vector2i.ZERO,"target_id":"","summoned":0,"counter":false}
var ability_cooldowns: Dictionary = {}
var aim_target_stable_id: String = ""
var aim_active: bool = false

const EnemyIntent = preload("res://scripts/enemy_intent.gd")
const StatusState = preload("res://combat/status_state.gd")
const ActionMemory = preload("res://combat/combat_action_memory.gd")
var statuses := StatusState.new()
var action_memory := ActionMemory.new()

signal died
signal damaged(amount: int)
signal healed(amount: int)

@export var display_name: String = "敌人 A"
@export var marker: String = "A":
	set(value):
		marker = value
		_refresh_visual()
@export_range(0, 100, 1) var speed: int = 5
@export_range(1, 100, 1) var max_hp: int = 8
@export_range(0, 20, 1) var move_range: int = 2
@export_range(1, 20, 1) var attack_range: int = 1
@export_range(1, 100, 1) var attack_damage: int = 2
@export var attack_requires_los: bool = true
@export var hex_coordinate: Vector2i = Vector2i(8, 3)

var hp: int = 8
var intent: EnemyIntent = null
var stable_order: int = -1
var acting: bool = false
var death_reason: String = ""


func set_acting(value: bool) -> void:
	acting = value
	_refresh_visual()


func _ready() -> void:
	if enemy_data != null: configure(enemy_data)
	hp = max_hp
	visual_root = UnitVisual.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)
	_refresh_visual()

func configure(data: EnemyData) -> void:
	action_memory.reset_all()
	clear_aim()
	death_reason = ""
	enemy_data = data
	display_name = data.display_name
	marker = data.marker
	max_hp = data.max_hp
	speed = data.speed
	move_range = data.move_range
	attack_range = data.attack_range
	attack_damage = data.attack_damage
	hp = max_hp
	_refresh_visual()

func is_archetype() -> bool:
	return enemy_data != null and enemy_data.role != EnemyData.EnemyRole.GRUNT

func is_ecology() -> bool:
	return enemy_data != null and not enemy_data.ecology_id.is_empty()

func begin_ability_turn() -> void:
	if is_ecology():
		ecology_state.counter=false
		if statuses.has("disrupted"): ecology_state.charged=false
	for id: String in ability_cooldowns:
		ability_cooldowns[id] = maxi(0,int(ability_cooldowns[id])-1)

func role_name() -> String:
	return EnemyData.ROLE_NAMES[enemy_data.role] if enemy_data != null else "步兵"


func is_alive() -> bool:
	return hp > 0


func set_aim(target: Node2D) -> void:
	aim_target_stable_id = String(target.name)
	aim_active = true


func clear_aim() -> void:
	aim_target_stable_id = ""
	aim_active = false


func take_damage(amount: int) -> void:
	if not is_alive() or amount <= 0:
		return
	var previous_hp := hp
	hp = maxi(0, hp - amount)
	damaged.emit(previous_hp - hp)
	if hp == 0:
		_die("DAMAGE")


func force_defeat_for_debug() -> bool:
	if not is_alive():
		return false
	hp = 0
	_die("DEBUG_CLEAR")
	return true


func _die(reason: String) -> void:
	ecology_state = {"charged":false,"cell":Vector2i.ZERO,"target_id":"","summoned":0,"counter":false}
	death_reason = reason
	action_memory.reset_all()
	clear_aim()
	statuses.entries.clear()
	ability_cooldowns.clear()
	intent = null
	hide()
	died.emit()


func visual_snapshot() -> Dictionary:
	var tint: Color = [Color("e67878"),Color("93aacc"),Color("bf8be5"),Color("91c57c"),Color("f0bb72"),Color("c398df"),Color("c5c0ab"),Color("9ac96b"),Color("dfaa86")][enemy_data.role if enemy_data != null else 0]
	return {"shape": "ENEMY", "marker": marker, "tint": tint, "selected": false, "acting": acting}


func _refresh_visual() -> void:
	if is_instance_valid(visual_root):
		visual_root.apply_snapshot(visual_snapshot())
