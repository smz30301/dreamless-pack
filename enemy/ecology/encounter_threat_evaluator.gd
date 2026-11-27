extends RefCounted

const Tactics=preload("res://enemy/ecology/tactics.gd")
const Config=preload("res://enemy/ecology/ecology_config.gd")
const Encounter=preload("res://enemy/ecology/enemy_encounter_data.gd")
static var configuration: Dictionary={}
static var error_message: String=""

static func config() -> Dictionary:
	if configuration.is_empty():configuration=JSON.parse_string(FileAccess.get_file_as_string("res://enemy/ecology/encounters.json"))
	return configuration

static func validate(data: Variant) -> String:
	if not Config.prepare():return Config.error_message
	if not data is Dictionary or data.get("version")!=1 or not data.get("weights") is Dictionary or not data.get("enemy_scores") is Dictionary or not data.get("encounters") is Array or not data.get("profiles") is Array or not data.get("synergies") is Array:return "遭遇配置结构无效。"
	for weight: Variant in data.weights.values():
		if typeof(weight) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(weight)) or float(weight)<0 or float(weight)>100:return "威胁权重无效。"
	for score: Variant in data.enemy_scores.values():
		if typeof(score) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(score)) or float(score)<=0:return "独立威胁分数无效。"
	var known: Array=data.enemy_scores.keys()
	var ids: Dictionary={};var tiers: Dictionary={}
	for row: Variant in data.encounters:
		if not row is Dictionary:return "遭遇记录无效。"
		var encounter:=Encounter.new(row)
		var error: String=encounter.validate(known)
		if not error.is_empty():return error
		if ids.has(encounter.encounter_id):return "遭遇ID重复。"
		ids[encounter.encounter_id]=true;tiers[encounter.tier]=int(tiers.get(encounter.tier,0))+1
	for pair: Dictionary in data.synergies:
		if not known.has(pair.get("a")) or not known.has(pair.get("b")) or pair.a==pair.b:return "协同引用无效。"
	if data.synergies.size()<12 or tiers.get("普通",0)<8 or tiers.get("高难",0)<6 or tiers.get("精英",0)<6 or tiers.get("Boss配套",0)<3:return "协同或遭遇数量不足。"
	if data.profiles.size()!=4:return "章节曲线必须覆盖4章。"
	for i: int in 4:
		var row: Dictionary=data.profiles[i]
		if row.get("chapter")!=i+1:return "章节预算顺序无效。"
		for key: String in ["normal_budget","high_budget","elite_budget","boss_budget"]:
			if not row.get(key) is Array or row[key].size()!=2 or float(row[key][0])<0 or float(row[key][0])>float(row[key][1]):return "章节预算无效。"
	return ""

static func evaluate(composition: Array,map_pressure: float=0.0) -> Dictionary:
	var data: Dictionary=config()
	var base: float=0
	var count: int=0
	var ids: Array[String]=[]
	var categories: Dictionary={}
	var extra: float=0
	Config.prepare()
	var roster: Dictionary=Config.document
	var by_id: Dictionary={}
	for row: Dictionary in roster.enemies:by_id[row.id]=row
	for row: Dictionary in roster.get("legacy",[]):by_id[row.id]=row
	for row: Dictionary in composition:
		var id: String=str(row.get("enemy_id",""));var n: int=int(row.get("count",0))
		if not by_id.has(id) or n<1 or n>12:return {"valid":false,"error":"未知敌人或数量无效。"}
		count+=n;ids.append(id);categories[by_id[id].category]=true
		base+=float(data.enemy_scores[id])*n
		if by_id[id].category=="F":extra+=float(data.weights.control)*n
		if by_id[id].category=="C":extra+=float(data.weights.ranged)*n
		if by_id[id].category=="D":extra+=float(data.weights.backline)*n
		if by_id[id].category=="H":extra+=float(data.weights.objective)*n
	if count<1 or count>12:return {"valid":false,"error":"总敌人数须为1至12。"}
	var pairs: Array[String]=[]
	for pair: Dictionary in data.synergies:
		if ids.has(pair.a) and ids.has(pair.b):pairs.append(pair.id)
	var score: float=base+maxi(0,count-1)*float(data.weights.quantity)+maxi(0,categories.size()-1)*float(data.weights.role_diversity)+extra+pairs.size()*float(data.weights.synergy)+maxf(0,map_pressure)
	return {"valid":true,"score":snappedf(score,.01),"base":base,"count":count,"synergies":pairs,"map_pressure":maxf(0,map_pressure)}

static func encounters() -> Array:
	return config().encounters.duplicate(true)

static func profile(chapter: int) -> Dictionary:
	for row: Dictionary in config().profiles:
		if row.chapter==chapter:return row.duplicate(true)
	return {}
