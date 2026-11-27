extends RefCounted

static var document: Dictionary={}
static var roster: Dictionary={}
static var error_message: String=""

static func prepare() -> bool:
	if not document.is_empty():return true
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://enemy/ecology/roster.json"))
	var error: String=validate(parsed)
	if not error.is_empty():error_message=error;return false
	document=parsed
	for row: Dictionary in document.enemies:roster[row.id]=row
	return true

static func validate(parsed: Variant) -> String:
	if not parsed is Dictionary or parsed.get("version")!=1 or not parsed.get("enemies") is Array or parsed.enemies.size()!=40 or not parsed.get("tuning") is Dictionary:return "生态配置版本或目录无效。"
	var ids: Dictionary={};var categories: Dictionary={}
	var commands: Array=["advance","damage","push","drain","isolated_damage","trample","guard","brace","self_guard","counter","weak_area","self_brace","wall","windup","blast","line","vulnerable","chain","aim","snipe","ally_swap","adjacent_hit","flank","retreat","strip","execution","heal","enraged","cleanse","ally_pull","ally_area","pull","cone_push","root","disrupt","swap","summon","double_wall","trap","smoke","weak_blast","operate","transport","rotate","blockade","carrier_pull"]
	for row: Variant in parsed.enemies:
		if not row is Dictionary:return "生态敌人记录无效。"
		for key: String in ["id","name","category","selector","action","description","counter"]:
			if not row.get(key) is String or row[key].is_empty():return "生态文本字段无效。"
		if ids.has(row.id) or row.category not in ["A","B","C","D","E","F","G","H"] or not row.get("commands") is Array or row.commands.is_empty() or not row.get("target_ally") is bool:return "生态ID、分类或指令无效。"
		for command: Variant in row.commands:
			if command not in commands:return "未知生态指令。"
		ids[row.id]=true;categories[row.category]=int(categories.get(row.category,0))+1
	for category: String in ["A","B","C","D","E","F","G","H"]:
		if categories.get(category,0)<5:return "生态类别不足5种。"
	for key: String in ["isolation_bonus","execution_bonus","heal_bonus","stress","object_hp"]:
		if typeof(parsed.tuning.get(key)) not in [TYPE_FLOAT,TYPE_INT] or float(parsed.tuning[key])<0 or float(parsed.tuning[key])>128:return "生态技能参数无效。"
	return ""
