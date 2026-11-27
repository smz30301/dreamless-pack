extends RefCounted

var members: Array=[]

func _init(rows: Array=[]) -> void:
	members=rows.duplicate(true)

func validate(known_ids: Array) -> String:
	var count: int=0
	for row: Variant in members:
		if not row is Dictionary or row.size()!=2 or not row.has("enemy_id") or not row.has("count") or not row.enemy_id is String or typeof(row.count) not in [TYPE_INT,TYPE_FLOAT]:return "编组字段无效。"
		if not is_finite(float(row.count)) or float(row.count)!=floor(float(row.count)):return "敌人数量必须是整数。"
		if not known_ids.has(row.enemy_id) or row.count<1 or row.count>12:return "敌人ID或数量无效。"
		count+=row.count
	return "" if count>=1 and count<=12 else "编组总数须为1至12。"

func expanded_ids() -> Array[String]:
	var result: Array[String]=[]
	for row: Dictionary in members:
		for i: int in int(row.count):result.append(str(row.enemy_id))
	return result
