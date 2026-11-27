extends "res://scripts/hex_grid.gd"

var blueprint: Resource
var network: Dictionary = {}
var active_floor: int = -1
var view_preset: int = 1
var runtime: RefCounted
var last_moves: Dictionary = {}
const PrototypeCell=preload("res://battlefield_lab/prototypes/prototype_cell.gd")

func _ready() -> void:
	set_meta("prototype_layered",true)
	mechanism_state={"round":0,"opened":[]}
	var keys:Array=blueprint.cells_info.keys()
	keys.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return height_of(a)<height_of(b))
	for key:Vector2i in keys:
		var cell:=PrototypeCell.new();cell.coordinate=key;cell.radius=hex_size
		var terrain_id:String=battlefield_data.terrain_placements.get(key,"floor")
		cell.terrain=TERRAINS[terrain_id];cell.walkable=cell.terrain.walkable
		cell.projection_y_scale=1.0 if view_preset==0 else .72
		cell.position=hex_to_pixel(key);cell.z_index=layer_of(key)*10+3;cells[key]=cell;add_child(cell)
	set_network(blueprint.networks[0])

func local_hex(key:Vector2i)->Vector2i:
	return blueprint.cells_info[key].local if blueprint.cells_info.has(key) else key
func layer_of(key:Vector2i)->int:
	return int(blueprint.cells_info.get(key,{}).get("floor",0))
func height_of(key:Vector2i)->int:
	return int(blueprint.cells_info.get(key,{}).get("height",0))
func planar_distance(a:Vector2i,b:Vector2i)->int:
	return super.hex_distance(local_hex(a),local_hex(b))
func hex_distance(a:Vector2i,b:Vector2i)->int:
	for edge:Dictionary in blueprint.links:
		if edge.group=="permanent" and absi(height_of(a)-height_of(b))==1 and planar_distance(a,b)<=1 and ((edge.a==a and edge.b==b) or (edge.b==a and edge.a==b)):return 1
	return maxi(planar_distance(a,b),2*absi(height_of(a)-height_of(b)))
func hex_to_pixel(key:Vector2i)->Vector2:
	var point:Vector2=super.hex_to_pixel(local_hex(key))
	if view_preset!=0:point.y*=.72;point.y-=height_of(key)*hex_size*.9
	if view_preset==2:point.x+=layer_of(key)*hex_size*9
	return point
func pixel_to_hex(pixel:Vector2)->Vector2i:
	var best:=Vector2i(-999,-999);var score:float=INF
	for key:Vector2i in cells:
		if active_floor>=0 and layer_of(key)!=active_floor:continue
		var delta:Vector2=pixel-hex_to_pixel(key)
		var value:float=delta.length_squared()-height_of(key)*.01
		if value<score and delta.length()<hex_size*1.05:best=key;score=value
	return best
func edge_enabled(edge:Dictionary)->bool:
	return edge.group=="permanent" or bool(network.get(edge.group,false))
func movement_neighbors(key:Vector2i)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	for direction:Vector2i in DIRECTIONS:
		var next:Vector2i=key+direction
		if not cells.has(next) or layer_of(next)!=layer_of(key) or height_of(next)!=height_of(key):continue
		if not _surface_open(key) or not _surface_open(next):continue
		result.append(next)
	for edge:Dictionary in blueprint.links:
		if not edge_enabled(edge):continue
		if edge.a==key:result.append(edge.b)
		elif edge.b==key:result.append(edge.a)
	return result
func _surface_open(key:Vector2i)->bool:
	var zone:String=str(blueprint.cells_info[key].get("zone",""))
	if zone=="shallow":return bool(network.get("shallow",true))
	if zone=="lift_low":return bool(network.get("lift_low",true))
	if zone=="lift_high":return bool(network.get("lift_high",false))
	return true
func set_network(value:Dictionary)->void:
	network=value.duplicate(true)
	for key:Vector2i in cells:
		cells[key].walkable=TERRAINS[battlefield_data.terrain_placements.get(key,"floor")].walkable and _surface_open(key)
		cells[key].position=hex_to_pixel(key)
	battlefield_changed.emit();queue_redraw()
func get_shortest_path(start:Vector2i,target:Vector2i,max_steps:int,blocked_hexes:Array[Vector2i]=[],ignore_units:bool=false)->Array[Vector2i]:
	var distance:Dictionary={start:0};var previous:Dictionary={};var queue:Array[Vector2i]=[start]
	for current:Vector2i in queue:
		if distance[current]>=max_steps:continue
		for next:Vector2i in movement_neighbors(current):
			if distance.has(next) or not cells.has(next) or not cells[next].walkable or blocked_hexes.has(next):continue
			if (is_occupied(next) and (not ignore_units or next==target)) or get_object_at(next)!=null:continue
			distance[next]=distance[current]+1;previous[next]=current;queue.append(next)
	var path:Array[Vector2i]=[]
	if not previous.has(target):return path
	var key:Vector2i=target
	while key!=start:path.push_front(key);key=previous[key]
	return path
func navigation_costs(target:Vector2i)->Dictionary:
	var result:Dictionary={target:0};var queue:Array[Vector2i]=[target]
	for current:Vector2i in queue:
		for next:Vector2i in movement_neighbors(current):
			if result.has(next) or not cells.has(next) or not cells[next].walkable:continue
			result[next]=result[current]+1;queue.append(next)
	return result
func get_hex_line(start:Vector2i,finish:Vector2i)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	for point:Vector2i in super.get_hex_line(local_hex(start),local_hex(finish)):
		result.append(Vector2i(point.x+32*layer_of(start),point.y))
	return result
func los_result(start:Vector2i,finish:Vector2i)->Dictionary:
	if not cells.has(start) or not cells.has(finish):return {"clear":false,"reason":"目标无楼板"}
	if layer_of(start)!=layer_of(finish) and local_hex(start)==local_hex(finish):
		var opening:bool=blueprint.links.any(func(edge:Dictionary)->bool:return edge.group=="permanent" and ((edge.a==start and edge.b==finish) or (edge.a==finish and edge.b==start)))
		if not opening:return {"clear":false,"reason":"重叠实心楼板遮挡"}
	var line:Array[Vector2i]=super.get_hex_line(local_hex(start),local_hex(finish))
	for i:int in range(1,line.size()-1):
		for key:Vector2i in cells:
			if local_hex(key)!=line[i]:continue
			if cells[key].terrain.blocks_los and height_of(key)>=mini(height_of(start),height_of(finish)):return {"clear":false,"reason":"高墙阻挡"}
	return {"clear":true,"reason":"样板简化高差视线"}
func has_los(start:Vector2i,finish:Vector2i)->bool:return los_result(start,finish).clear
func prototype_damage_bonus(a:Vector2i,b:Vector2i)->int:
	return 1 if cells.has(a) and cells.has(b) and height_of(a)>height_of(b) and hex_distance(a,b)>=2 else 0
func prototype_moved(actor:Node,previous:Vector2i)->void:
	actor.z_index=layer_of(actor.hex_coordinate)*10+5
	last_moves[actor.get_instance_id()]={"from":previous,"to":actor.hex_coordinate,"fall":maxi(0,height_of(previous)-height_of(actor.hex_coordinate))}
func prototype_enemy_action(actor:Node,plan:RefCounted)->bool:
	if runtime==null:return false
	if runtime.operate(actor,true):return true
	if not plan.is_movement():return false
	var target:Vector2i=runtime.enemy_destination(actor,plan)
	if target!=actor.hex_coordinate:plan.target_hex=target
	return false
func update_projection()->void:
	for key:Vector2i in cells:
		cells[key].projection_y_scale=1.0 if view_preset==0 else .72;cells[key].queue_redraw()
		cells[key].position=hex_to_pixel(key);cells[key].visible=active_floor<0 or layer_of(key)==active_floor
	for child:Node in get_children():
		if child is Node2D and child.get("hex_coordinate")!=null:
			child.position=hex_to_pixel(child.hex_coordinate);child.z_index=layer_of(child.hex_coordinate)*10+5;child.visible=child.is_alive() and (active_floor<0 or layer_of(child.hex_coordinate)==active_floor)
	for child:Node in get_children():
		if not child.has_meta("prototype_placements"):continue
		for label:Node in child.get_children():
			if not label.has_meta("prototype_hex"):continue
			var key:Vector2i=label.get_meta("prototype_hex")
			label.position=hex_to_pixel(key)-Vector2(10,12)
			label.visible=active_floor<0 or layer_of(key)==active_floor
	queue_redraw()

func prototype_pattern(kind:int,source:Vector2i,center:Vector2i,radius:int,length:int,secondary_radius:int)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	if kind==0:
		if cells.has(center):result.append(center)
	elif kind in [1,3]:
		for key:Vector2i in cells:
			if layer_of(key)==layer_of(center) and planar_distance(center,key)<=(secondary_radius if kind==3 else radius):result.append(key)
	elif kind==2 and layer_of(source)==layer_of(center):
		var delta:Vector2i=center-source;var distance:int=planar_distance(source,center)
		for direction:Vector2i in DIRECTIONS:
			if distance==0 or direction*distance!=delta:continue
			for i:int in range(1,length+1):
				var key:Vector2i=source+direction*i
				if not cells.has(key) or blocks_los(key):break
				result.append(key)
	return result
