extends RefCounted
## Bounded, event-driven policies; all unit effects use the existing resolver.

const Intent = preload("res://scripts/enemy_intent.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Pattern = preload("res://combat/target_pattern.gd")
const Entry = preload("res://scripts/initiative_entry.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Config=preload("res://enemy/ecology/ecology_config.gd")
static var definitions: Dictionary = {}
var battle: Node
var resolver_ref: WeakRef
var resolver: RefCounted:
	get: return resolver_ref.get_ref()
var reacting: bool = false
var last_plan_usec: int = 0
var plan_samples: Array[int]=[]
var plan_count: int=0
var plan_total_usec: int=0

func _init(owner: Node, ability_resolver: RefCounted) -> void:
	battle = owner
	resolver_ref = weakref(ability_resolver)
	if definitions.is_empty():
		if Config.prepare(): definitions=Config.roster

static func initial_state() -> Dictionary:
	return {"charged":false, "cell":Vector2i.ZERO, "target_id":"", "summoned":0, "counter":false}

static func state_error(value: Variant,ecology_id: String="") -> String:
	if not value is Dictionary or value.size() != 5: return "生态状态字段无效。"
	for key: String in initial_state():
		if not value.has(key) or typeof(value[key]) != typeof(initial_state()[key]): return "生态状态类型无效。"
	if value.summoned < 0 or value.summoned > 2: return "召唤次数无效。"
	if not ecology_id.is_empty():
		if not Config.prepare() or not Config.roster.has(ecology_id):return "生态状态身份无效。"
		if value.charged and Config.roster[ecology_id].action not in ["mortar","zone","siege"]:return "该敌人没有蓄力状态。"
		if value.summoned>0 and ecology_id!="brood_mother":return "非召唤者不能携带召唤计数。"
		if value.counter and ecology_id!="revenant_bell":return "非反击者不能携带反击资格。"
	return ""

func profile(actor: Node) -> Dictionary:
	return definitions.get(actor.enemy_data.ecology_id, {})

func valid(actor: Node) -> bool:
	return is_instance_valid(actor) and actor.is_alive()

func same_layer(a: Vector2i, b: Vector2i) -> bool:
	return not battle.grid.has_method("layer_of") or battle.grid.layer_of(a) == battle.grid.layer_of(b)

func distance(a: Vector2i, b: Vector2i) -> int:
	return battle.grid.hex_distance(a,b)

func stable_units(values: Array) -> Array:
	var result: Array = values.filter(func(unit: Node) -> bool: return valid(unit))
	result.sort_custom(func(a: Node,b: Node) -> bool: return a.stable_order < b.stable_order)
	return result

func nearby_units(center: Vector2i, units: Array, radius: int) -> Array:
	return stable_units(units).filter(func(unit: Node) -> bool:
		return same_layer(center,unit.hex_coordinate) and distance(center,unit.hex_coordinate)<=radius)

func choose(actor: Node, row: Dictionary) -> Node:
	var allies: Array = resolver.allies(actor)
	var candidates: Array = stable_units(allies if row.target_ally else battle.player_units)
	var best: Node = null
	var best_score: float = -INF
	for unit: Node in candidates:
		var d: int = distance(actor.hex_coordinate,unit.hex_coordinate)
		var score: float = -d
		if row.action in ["pull","recall","carrier_hunt","push_cone"]:
			var force: Dictionary=battle.effects.forced_move_plan(actor,unit,actor.enemy_data.abilities[0].ecology_distance,row.action!="push_cone")
			if force.get("will_move",false) and legal_target(actor,unit,actor.enemy_data.abilities[0].range):score+=30
		match str(row.selector):
			"wounded": score -= 12.0*unit.hp/unit.max_hp
			"isolated": score -= nearby_units(unit.hex_coordinate,battle.player_units,1).size()*8
			"cluster", "ally_cluster": score += nearby_units(unit.hex_coordinate,candidates,1).size()*7
			"lane": score += 10 if axial(actor.hex_coordinate,unit.hex_coordinate) else 0
			"moved", "moving": score += unit.action_memory.active_move_hexes_this_turn*5
			"backline": score += unit.attack_range*3 + unit.spell_power*0.5 if unit.get("spell_power") != null else 0
			"buffed": score += 12 if unit.statuses.has("guard") or unit.statuses.has("inspired") else 0
			"acted": score += 6 if battle.has_acted(unit) else 0
			"healthy": score += unit.hp*0.5
			"exposed": score += 6 if battle.grid.has_los(actor.hex_coordinate,unit.hex_coordinate) and not battle.grid.is_cover(unit.hex_coordinate) else 0
			"ally_core": score += 8 if unit.enemy_data.ecology_id in ["mortar_morel","siege_urchin","chorus_polyp","brood_mother"] else 0
			"ally_wounded":
				if unit.hp >= unit.max_hp: continue
				score += (1.0-float(unit.hp)/unit.max_hp)*30
			"ally_controlled":
				if not unit.statuses.has("rooted") and not unit.statuses.has("disrupted"): continue
				score += 20
			"ally_fast":
				if unit.statuses.has("enraged"): continue
				score += unit.attack_damage*3 + (6 if not battle.has_acted(unit) else 0)
			"ally_distant": score += d*3
			"hazard":
				var force: Dictionary = battle.effects.forced_move_plan(actor,unit,2,true)
				if force.get("will_move",false):
					score += 10 if battle.grid.is_hazard(force.destination) else 0
					score += nearby_units(force.destination,allies,1).size()*4
			"edge":
				var force: Dictionary = battle.effects.forced_move_plan(actor,unit,1,false)
				score += 8 if force.get("will_move",false) and battle.grid.is_hazard(force.destination) else 0
			"caster": score += unit.loadout.active_skill_ids.size()*2 + unit.spell_power
			"carrier":
				var runtime: RefCounted = battle.get_meta("lab_mechanism") if battle.has_meta("lab_mechanism") else null
				if runtime != null and runtime.get("objective_progress") is Dictionary:
					var carrier: int = int(runtime.objective_progress.get("carrier_id",-1))
					if carrier == int(unit.get_instance_id()): score += 100
		if score > best_score: best_score=score; best=unit
	return best

func axial(a: Vector2i,b: Vector2i) -> bool:
	if not same_layer(a,b): return false
	var aa: Vector2i = battle.grid.cells_info[a].local if battle.grid.get("cells_info") is Dictionary else a
	var bb: Vector2i = battle.grid.cells_info[b].local if battle.grid.get("cells_info") is Dictionary else b
	var delta: Vector2i = bb-aa
	return delta.x==0 or delta.y==0 or delta.x+delta.y==0

func legal_target(actor: Node,target: Node,range_value: int) -> bool:
	return valid(target) and battle.target_invalid_reason(actor,target,range_value,true).is_empty()

func reachable(actor: Node) -> Dictionary:
	var blocked: Array[Vector2i] = []
	for key: Vector2i in battle.reserved_hexes:
		if battle.reserved_hexes[key] != actor: blocked.append(key)
	var result: Dictionary = battle.grid.get_reachable_costs(actor.hex_coordinate,0 if actor.statuses.has("rooted") else actor.move_range,blocked)
	result[actor.hex_coordinate]=0
	return result

func move_hex(actor: Node,target: Vector2i,desired: int=1,retreat: bool=false,flank: bool=false) -> Vector2i:
	var options: Dictionary = reachable(actor)
	var navigation: Dictionary = battle.grid.navigation_costs(target)
	var keys: Array = options.keys(); keys.sort()
	var best: Vector2i = actor.hex_coordinate
	var best_score: float = -INF
	for key: Vector2i in keys:
		var d: int = int(navigation.get(key,9999))
		var score: float = -absi(d-desired)*10-options[key]
		if retreat: score = mini(d,actor.attack_range+1)*8-options[key]
		if battle.grid.is_hazard(key): score -= 25
		if battle.grid.is_cover(key): score += 3
		if flank: score -= nearby_units(key,battle.player_units,1).size()*4
		if profile(actor).get("action","") in ["pull","recall","carrier_hunt"] and axial(key,target):score+=8
		if score>best_score: best_score=score;best=key
	return best

func area(actor: Node,center: Vector2i,radius: int=1,line: bool=false) -> Array[Vector2i]:
	var pattern := Pattern.new()
	pattern.kind = Pattern.Kind.LINE if line else Pattern.Kind.RADIUS
	pattern.radius=radius;pattern.length=actor.attack_range
	return pattern.get_cells(battle.grid,actor.hex_coordinate,center)

func empty_cells(actor: Node,center: Vector2i,range_value: int) -> Array[Vector2i]:
	var result: Array[Vector2i]=[]
	for key: Vector2i in battle.grid.cells:
		if same_layer(actor.hex_coordinate,key) and distance(actor.hex_coordinate,key)<=range_value and not battle.grid.is_blocked(key) and not battle.grid.is_occupied(key) and battle.grid.get_object_at(key)==null and not battle.grid.is_hazard(key):
			result.append(key)
	result.sort_custom(func(a: Vector2i,b: Vector2i) -> bool:
		var da: int=distance(a,center);var db: int=distance(b,center)
		return da<db if da!=db else a<b)
	return result

func fallback(actor: Node,target: Node) -> RefCounted:
	var plan:=Intent.new();plan.target_unit=target;plan.target_hex=actor.hex_coordinate
	if not valid(target): plan.target_reason="没有合法目标";return plan
	if battle.enemy_units.any(func(unit: Node)->bool:return unit==target):
		plan.target_hex=move_hex(actor,target.hex_coordinate,2)
	elif legal_target(actor,target,actor.attack_range):
		plan.type=Intent.Type.ATTACK;plan.target_hex=target.hex_coordinate;plan.base_damage=actor.attack_damage
		plan.damage=int(battle.effects.damage_preview(actor,target,actor.attack_damage).final)
	else: plan.target_hex=move_hex(actor,target.hex_coordinate,actor.attack_range)
	plan.target_reason="特色能力不可用：合法基础攻击／接近"
	return plan

func interaction(actor: Node,mode: String) -> Dictionary:
	var runtime: RefCounted = battle.get_meta("lab_mechanism") if battle.has_meta("lab_mechanism") else null
	if runtime==null or runtime.get("grid")==null: return {}
	var choices: Array=[]
	if runtime.get("interaction_states") is Dictionary:
		for item: Dictionary in runtime.interaction_states.values():
			if not bool(item.get("enemy_usable",true)) or item.kind in ["rescue","chain","pickup"] or bool(item.get("destroyed",false)): continue
			if mode=="transport" and item.kind!="transport": continue
			if mode=="rotate" and item.kind not in ["rotate","lens","switch","valve","control"]: continue
			if item.get("owner","")=="ENEMY" and item.kind!="transport": continue
			choices.append(item)
	elif runtime.get("blueprint")!=null and runtime.blueprint.get("controls") is Dictionary:
		if mode=="transport" or mode=="rotate": return {}
		for id: String in runtime.blueprint.controls: choices.append({"id":id,"hex":runtime.blueprint.controls[id],"kind":"control"})
	choices.sort_custom(func(a: Dictionary,b: Dictionary)->bool:
		if mode=="operate" and (a.get("owner","")=="PLAYER")!=(b.get("owner","")=="PLAYER"):return a.get("owner","")=="PLAYER"
		var da: int=distance(actor.hex_coordinate,a.hex);var db: int=distance(actor.hex_coordinate,b.hex)
		return da<db if da!=db else str(a.id)<str(b.id))
	return choices[0] if not choices.is_empty() else {}

func plan(actor: Node) -> RefCounted:
	var started: int=Time.get_ticks_usec()
	var result: RefCounted=_plan(actor)
	last_plan_usec=Time.get_ticks_usec()-started
	plan_count+=1;plan_total_usec+=last_plan_usec
	if plan_samples.size()<2048:plan_samples.append(last_plan_usec)
	return result

func _plan(actor: Node) -> RefCounted:
	var row: Dictionary=profile(actor)
	var target: Node=choose(actor,row)
	var ability: Resource=actor.enemy_data.abilities[0]
	var state: Dictionary=actor.ecology_state
	if not resolver.is_ready(actor,ability) and not bool(state.charged):return fallback(actor,target)
	var plan:=Intent.new();plan.type=Intent.Type.DEBUFF;plan.ability=ability;plan.target_unit=target
	plan.target_hex=target.hex_coordinate if valid(target) else actor.hex_coordinate
	plan.preview_effect={"damage":0,"healing":0,"statuses":[],"ecology":row.description,"commands":row.commands.duplicate(),"interaction_id":""}
	plan.target_reason=row.selector+"；"+row.counter
	var action: String=row.action
	if action in ["operate","ferry","rotate"]:
		var item: Dictionary=interaction(actor,"transport" if action=="ferry" else action)
		if item.is_empty():return fallback(actor,target)
		plan.target_unit=actor;plan.target_hex=item.hex;plan.preview_effect.interaction_id=str(item.id)
		plan.preview_effect["mode"]="interact" if same_layer(actor.hex_coordinate,item.hex) and distance(actor.hex_coordinate,item.hex)<=1 else "approach"
		if plan.preview_effect.mode=="approach":plan.target_hex=move_hex(actor,item.hex,1)
	elif action=="blockade":
		var runtime: RefCounted=battle.get_meta("lab_mechanism") if battle.has_meta("lab_mechanism") else null
		if runtime==null or runtime.get("blueprint")==null or not runtime.blueprint.get("objective_data") is Dictionary or runtime.blueprint.objective_data.get("kind")!="escort":return fallback(actor,target)
		var route: Array=runtime.blueprint.objective_data.route
		var index: int=mini(int(runtime.objective_progress.get("cargo_index",0))+1,route.size()-1)
		plan.target_hex=move_hex(actor,route[index],0);plan.target_unit=actor
	elif action in ["wall","dam","trap","smoke","summon"]:
		if action=="summon" and (int(state.summoned)>=2 or battle.enemy_units.size()>=12 or battle.initiative_queue.size()>=64):return fallback(actor,target)
		var options: Array[Vector2i]=empty_cells(actor,plan.target_hex,1 if action=="summon" else ability.range)
		if options.is_empty():return fallback(actor,target)
		plan.target_hex=options[0];plan.target_unit=actor
		plan.aoe_cells.assign(options.slice(0,2 if action=="dam" else 1))
	elif action in ["mortar","zone","siege"]:
		if state.charged:
			plan.target_hex=state.cell
			if action=="siege":
				plan.target_unit=battle.grid.get_node_or_null(NodePath(state.target_id))
				if valid(plan.target_unit):plan.target_hex=plan.target_unit.hex_coordinate
			else:plan.target_unit=null
			plan.preview_effect["release"]=true
		else:
			if not legal_target(actor,target,ability.range):return fallback(actor,target)
			plan.preview_effect["release"]=false
		plan.aoe_cells=area(actor,plan.target_hex,0 if action=="siege" else 1)
		plan.preview_effect.ecology=("释放：" if state.charged else "蓄势一轮：")+row.description
	elif action in ["charge","pursuit","flank","carrier_hunt"]:
		if not valid(target):return fallback(actor,target)
		if action=="charge" and not axial(actor.hex_coordinate,target.hex_coordinate):return fallback(actor,target)
		plan.target_hex=move_hex(actor,target.hex_coordinate,1,false,action=="flank")
		if plan.target_hex==actor.hex_coordinate and not legal_target(actor,target,ability.range):return fallback(actor,target)
	elif action=="trample":
		if not legal_target(actor,target,ability.range+actor.move_range) or not axial(actor.hex_coordinate,target.hex_coordinate):return fallback(actor,target)
		var line_pattern:=Pattern.new();line_pattern.kind=Pattern.Kind.LINE;line_pattern.length=actor.move_range+1
		plan.aoe_cells=line_pattern.get_cells(battle.grid,actor.hex_coordinate,target.hex_coordinate)
	elif action in ["counter","quill_aura","chorus"]:
		plan.target_unit=actor;plan.target_hex=actor.hex_coordinate
		plan.aoe_cells=area(actor,actor.hex_coordinate,2 if action=="chorus" else 1)
	elif not legal_target(actor,target,ability.range):return fallback(actor,target)
	if action=="ally_swap":
		var near: Array=nearby_units(target.hex_coordinate,battle.player_units,1)
		plan.preview_effect["attack_target_id"]=str(near[0].name) if not near.is_empty() else ""
	if action=="push_cone":
		for unit: Node in nearby_units(actor.hex_coordinate,battle.player_units,2):
			if distance(target.hex_coordinate,unit.hex_coordinate)<=1:plan.aoe_cells.append(unit.hex_coordinate)
	if action=="line":
		plan.aoe_cells=area(actor,plan.target_hex,1,true)
		if plan.aoe_cells.is_empty():return fallback(actor,target)
	elif action=="ricochet":plan.aoe_cells=area(actor,plan.target_hex)
	if action not in ["guard_link","heal","rally","cleanse","recall","chorus","ally_swap","operate","ferry","rotate","blockade","wall","dam","trap","smoke","summon","counter"]:
		plan.preview_effect.damage=ability.ecology_power
	if action=="heal":plan.preview_effect.healing=ability.ecology_power+int(Config.document.tuning.heal_bonus)
	if plan.aoe_cells.is_empty():plan.aoe_cells.append(plan.target_hex)
	for player: Node in stable_units(battle.player_units):
		if plan.aoe_cells.has(player.hex_coordinate):plan.affected_target_ids.append(str(player.name))
	return plan

func effect(actor: Node,target: Node,kind: int,amount: int=0,status: String="",destination: Vector2i=Vector2i.ZERO) -> Dictionary:
	if not valid(actor) or not valid(target):return {"damage":0,"effects":[]}
	var e:=Effect.make(kind,amount);e.status_id=status;e.distance=actor.enemy_data.abilities[0].ecology_distance if not actor.enemy_data.ecology_id.is_empty() else 1
	if kind==Effect.Type.MOVE_SELF:e.distance=actor.move_range
	return battle.effects.resolve(actor,target,[e],destination,"ENEMY_ECOLOGY")

func move_to(actor: Node,key: Vector2i) -> bool:
	if key==actor.hex_coordinate:return true
	if not battle.effects.can_move(actor,key,actor.move_range):return false
	effect(actor,actor,Effect.Type.MOVE_SELF,0,"",key)
	return actor.hex_coordinate==key

func hit(actor: Node,target: Node,amount: int,range_value: int=-1) -> int:
	if not legal_target(actor,target,actor.attack_range if range_value<0 else range_value):return 0
	return int(effect(actor,target,Effect.Type.DAMAGE,amount).damage)

func status(actor: Node,target: Node,id: String) -> void:
	effect(actor,target,Effect.Type.APPLY_STATUS,0,id)

func execute(actor: Node,plan: RefCounted) -> String:
	var ability: Resource=plan.ability
	var row: Dictionary=profile(actor)
	if actor.statuses.has("disrupted") or actor.ability_cooldowns.get(ability.ability_id,0)>0 and not actor.ecology_state.charged:return "生态能力失败：扰乱或冷却。"
	var target: Node=plan.target_unit
	var action: String=row.action
	var power: int=ability.ecology_power
	var outcome: String="applied"
	var damage: int=0
	var state: Dictionary=actor.ecology_state
	var self_actions: Array=["counter","quill_aura","chorus","wall","dam","trap","smoke","summon","operate","ferry","rotate","blockade"]
	var position_actions: Array=["charge","pursuit","flank","carrier_hunt","trample","mortar","zone","siege"]
	if action not in self_actions+position_actions and not legal_target(actor,target,ability.range):return "生态能力失败：锁定目标失效、超距或视线被阻挡。"
	if action in ["charge","pursuit","flank","carrier_hunt"]:
		if not valid(target) or not move_to(actor,plan.target_hex):return "生态能力失败：目标或移动落点失效。"
		if not legal_target(actor,target,1):return "生态能力：接近完成，尚未进入攻击范围。"
	for command: String in row.commands:
		if not valid(actor):break
		match command:
			"advance","flank": pass
			"damage","adjacent_hit":
				if command=="adjacent_hit" and action=="ally_swap":
					var locked: Node=battle.grid.get_node_or_null(NodePath(str(plan.preview_effect.get("attack_target_id",""))))
					if valid(locked):damage+=hit(actor,locked,power,1)
				else:damage+=hit(actor,target,power)
			"isolated_damage":damage+=hit(actor,target,power+(int(Config.document.tuning.isolation_bonus) if nearby_units(target.hex_coordinate,battle.player_units,1).size()==1 else 0))
			"execution":damage+=hit(actor,target,power+(int(Config.document.tuning.execution_bonus) if battle.has_acted(target) and target.statuses.has("weak") else 0))
			"drain":effect(actor,actor,Effect.Type.HEAL,damage)
			"push","pull","ally_pull","carrier_pull":
				if legal_target(actor,target,ability.range if command!="carrier_pull" else 1):effect(actor,target,Effect.Type.PULL if command in ["pull","ally_pull","carrier_pull"] else Effect.Type.PUSH)
			"guard","brace","vulnerable","enraged","root","disrupt":
				var id: String={"guard":"guard","brace":"braced","vulnerable":"vulnerable","enraged":"enraged","root":"rooted","disrupt":"panicked"}[command]
				if command=="disrupt":effect(actor,target,Effect.Type.ADD_STRESS,int(Config.document.tuning.stress))
				else:status(actor,target,id)
			"self_guard":status(actor,actor,"guard")
			"self_brace":status(actor,actor,"braced")
			"counter":state.counter=true
			"weak_area":
				for unit: Node in nearby_units(actor.hex_coordinate,battle.player_units,1):status(actor,unit,"weak")
			"heal":effect(actor,target,Effect.Type.HEAL,power+int(Config.document.tuning.heal_bonus))
			"cleanse":
				for id: String in ["rooted","disrupted"]:effect(actor,target,Effect.Type.REMOVE_STATUS,0,id)
			"strip":
				for id: String in ["guard","inspired"]:effect(actor,target,Effect.Type.REMOVE_STATUS,0,id)
			"ally_area":
				for ally: Node in nearby_units(actor.hex_coordinate,resolver.allies(actor),2):
					if battle.grid.has_los(actor.hex_coordinate,ally.hex_coordinate):status(actor,ally,"enraged")
			"swap","ally_swap":
				if not same_layer(actor.hex_coordinate,target.hex_coordinate) or actor.statuses.has("rooted") or target.statuses.has("rooted"):outcome="blocked"
				else:effect(actor,target,Effect.Type.SWAP)
			"retreat":move_to(actor,move_hex(actor,target.hex_coordinate,actor.attack_range,true))
			"windup","aim":
				if not bool(plan.preview_effect.get("release",false)):
					if not legal_target(actor,target,ability.range):return "蓄势失败：目标失效。"
					state.charged=true;state.cell=plan.target_hex;state.target_id=str(target.name);outcome="telegraphed"
			"blast","weak_blast","snipe":
				if bool(plan.preview_effect.get("release",false)):
					state.charged=false
					for unit: Node in stable_units(battle.player_units):
						if plan.aoe_cells.has(unit.hex_coordinate) and (command!="snipe" or unit==target):
							damage+=hit(actor,unit,power,ability.range+1)
							if command=="weak_blast":status(actor,unit,"weak")
			"line":
				for unit: Node in stable_units(battle.player_units):
					if plan.aoe_cells.has(unit.hex_coordinate):damage+=hit(actor,unit,power)
			"chain":
				damage+=hit(actor,target,power)
				var others: Array=nearby_units(target.hex_coordinate,battle.player_units,1)
				others.erase(target)
				if not others.is_empty():damage+=hit(actor,others[0],power,ability.range+1)
			"trample":
				var original: Vector2i=actor.hex_coordinate
				for key: Vector2i in plan.aoe_cells.slice(0,actor.move_range):
					var player: Node=battle.get_player_at(key)
					if valid(player):damage+=hit(actor,player,power,actor.move_range+1)
				move_to(actor,move_hex(actor,plan.target_hex,1))
				if original==actor.hex_coordinate and damage==0:outcome="blocked"
			"cone_push":
				for unit: Node in nearby_units(actor.hex_coordinate,battle.player_units,2):
					if distance(target.hex_coordinate,unit.hex_coordinate)<=1:effect(actor,unit,Effect.Type.PUSH)
			"wall","double_wall","trap","smoke":
				var kind: String="ecology_trap" if command=="trap" else "ecology_smoke" if command=="smoke" else "arcane_barrier"
				var limit: int=2 if command=="double_wall" else 1
				var created: int=0
				for key: Vector2i in plan.aoe_cells.slice(0,limit):
					if not same_layer(actor.hex_coordinate,key) or distance(actor.hex_coordinate,key)>ability.range or battle.grid.is_occupied(key):continue
					var e:=Effect.make(Effect.Type.CREATE_OBJECT);e.object_type=kind;e.object_hp=int(Config.document.tuning.object_hp);e.object_blocks_movement=command in ["wall","double_wall"];e.object_blocks_los=command!="trap"
					var result: Dictionary=battle.effects.resolve(actor,actor,[e],key,"ENEMY_ECOLOGY")
					if result.effects.any(func(item: Dictionary)->bool:return item.get("success",false)):created+=1
				if created==0:outcome="blocked"
			"summon":
				if not summon(actor,plan.target_hex):outcome="blocked"
			"operate","transport","rotate":
				if str(plan.preview_effect.get("mode",""))=="approach":
					if not move_to(actor,plan.target_hex):outcome="blocked"
				else:
					var runtime: RefCounted=battle.get_meta("lab_mechanism") if battle.has_meta("lab_mechanism") else null
					if runtime==null:outcome="blocked"
					elif runtime.has_method("interact"):
						if not runtime.interact(actor,str(plan.preview_effect.interaction_id),true):outcome="blocked"
					elif not runtime.operate(actor,true):outcome="blocked"
			"blockade":
				if move_to(actor,plan.target_hex):status(actor,actor,"guard")
				else:outcome="blocked"
	if valid(actor) and outcome!="blocked":actor.ability_cooldowns[ability.ability_id]=0 if state.charged else ability.cooldown
	battle._emit_combat_event("ECOLOGY_ABILITY",{"unit":battle._unit_data(actor),"ability":ability.ability_id,"action":action,"outcome":outcome,"damage":damage,"hex":plan.target_hex})
	return "%s：%s · %s · 伤害%d"%[actor.display_name,ability.ability_name,outcome,damage]

func summon(actor: Node,key: Vector2i) -> bool:
	if actor.ecology_state.summoned>=2 or battle.enemy_units.size()>=12 or battle.initiative_queue.size()>=64 or not empty_cells(actor,key,1).has(key):return false
	var child:=Enemy.new()
	child.enemy_data=load("res://enemy/enemy_catalog.gd").TYPES.grunt
	child.name="BROOD_%s_%d"%[str(actor.name),actor.ecology_state.summoned]
	child.hex_coordinate=key
	var next_order: int=0
	for entry: RefCounted in battle.initiative_queue:next_order=maxi(next_order,entry.stable_order+1)
	# Fallen enemies remain in battle checkpoints even after leaving the next initiative queue.
	for unit: Node in battle.grid.get_children():
		if unit is Enemy: next_order = maxi(next_order, unit.stable_order + 1)
	child.stable_order=next_order
	battle.grid.add_child(child)
	child.position=battle.grid.hex_to_pixel(key);child.scale=Vector2.ONE*battle.grid.hex_size/32.0
	battle.grid.set_occupied(key,true);battle.enemy_units.append(child)
	child.died.connect(battle._on_unit_died.bind(child));child.damaged.connect(battle._on_unit_damaged.bind(child));child.healed.connect(battle._on_unit_healed.bind(child))
	battle.unit_animator.register_unit(child)
	var entry:=Entry.new(child,1);entry.completed=true;battle.initiative_queue.append(entry)
	actor.ecology_state.summoned+=1
	battle._emit_combat_event("ECOLOGY_SUMMON",{"unit":battle._unit_data(actor),"summon":str(child.name),"hex":key,"joins_next_round":true})
	return true

func on_landing(actor: Node) -> void:
	if not valid(actor):return
	var object: Node=battle.grid.get_object_at(actor.hex_coordinate)
	if object==null or object.object_type!="ecology_trap":return
	var owner: Node=battle.grid.get_node_or_null(NodePath(object.owner_stable_id))
	if valid(owner):
		status(owner,actor,"rooted")
		battle._emit_combat_event("ECOLOGY_TRAP",{"target":str(actor.name),"hex":actor.hex_coordinate})
	object.take_damage(object.hp)

func on_effect(data: Dictionary) -> void:
	if reacting or data.get("effect",-1)!=Effect.Type.DAMAGE or int(data.get("actual",0))<=0:return
	var target: Node=battle.grid.get_node_or_null(NodePath(str(data.get("target",""))))
	var source: Node=battle.grid.get_node_or_null(NodePath(str(data.get("unit",{}).get("id",""))))
	if not valid(target) or not valid(source) or target.get("ecology_state")==null or not target.ecology_state.counter or target.statuses.has("disrupted"):return
	if not battle.player_units.any(func(unit: Node)->bool:return unit==source) or not same_layer(target.hex_coordinate,source.hex_coordinate) or distance(target.hex_coordinate,source.hex_coordinate)>1:return
	target.ecology_state.counter=false;reacting=true
	hit(target,source,target.attack_damage,1)
	reacting=false
	battle._emit_combat_event("ECOLOGY_COUNTER",{"unit":battle._unit_data(target),"target":str(source.name)})
