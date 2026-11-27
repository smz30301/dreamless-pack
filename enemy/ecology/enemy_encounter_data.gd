extends RefCounted

const Composition=preload("res://enemy/ecology/enemy_composition_data.gd")
var encounter_id: String
var chapter: int
var tier: String
var seed_value: int
var composition: RefCounted

func _init(row: Dictionary) -> void:
	encounter_id=str(row.get("id",""));chapter=int(row.get("chapter",0))
	tier=str(row.get("tier",""));seed_value=int(row.get("seed",0))
	composition=Composition.new(row.get("composition",[]))

func validate(known_ids: Array) -> String:
	if encounter_id.is_empty() or chapter<1 or chapter>4 or tier not in ["普通","高难","精英","Boss配套"]:return "实验遭遇身份或难度无效。"
	return composition.validate(known_ids)
