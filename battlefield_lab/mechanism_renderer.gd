extends Node2D

var controller: RefCounted
var age: float = 0.0
var angle: float = 0.0
var show_range: bool = true
var show_coordinates: bool = false
var show_spawns: bool = true
var show_hazards: bool = true
var overlay_grid: Node
var definition: Resource

func _process(delta: float) -> void:
	age+=delta
	if controller==null or controller.grid==null:return
	var direction: Vector2i=controller.definition.phases[controller.state.index].direction
	var vector: Vector2=controller.grid.hex_to_pixel(direction)
	var destination: float=vector.angle()
	angle=lerp_angle(angle,destination,minf(1.0,delta*5.0))
	queue_redraw()

func _draw() -> void:
	if controller==null or controller.grid==null:return
	var grid: Node=controller.grid;var data: Resource=controller.definition
	var phase: int=controller.state.phase
	var warning: bool=phase==controller.State.Phase.WARNING
	var active: bool=phase==controller.State.Phase.ACTIVE
	var region: Array=controller.state.warning_cells if warning else controller.state.actual_cells
	var color:=Color("f8bd58") if warning else Color("77d3ed")
	color.a=0.7+0.15*sin(age*5.0) if warning else 0.7
	var center: Vector2=grid.hex_to_pixel(data.center)
	var unit: float=grid.hex_size
	if show_range and (warning or active):
		for hex: Vector2i in region:
			var at: Vector2=grid.hex_to_pixel(hex)
			draw_circle(at,unit*.72,Color(color,color.a*.18))
			draw_arc(at,unit*.8,0,TAU,24,color,2.3,true)
			if active:_effect_at(at,data.visual_kind,color,unit)
	if active and data.visual_kind in ["clock","lighthouse"] and show_range:
		for hex: Vector2i in controller.state.warning_cells:draw_arc(grid.hex_to_pixel(hex),unit*.85,0,TAU,24,Color("f8bd58"),2.5,true)
	var radius: float=unit*4.0
	match data.visual_kind:
		"clock","lighthouse":
			var endpoint: Vector2=center+Vector2(cos(angle),sin(angle))*radius
			draw_arc(center,unit*1.1,0,TAU,48,Color("a7bed3"),3,true)
			draw_line(center,endpoint,color,5 if data.visual_kind=="clock" else 10,true)
			if data.visual_kind=="clock":draw_circle(center,unit*.3,Color("c6d4e5"))
			else:draw_colored_polygon(PackedVector2Array([center,endpoint+Vector2(-15,20),endpoint+Vector2(15,-20)]),Color(color,.18))
		"ribs","vines":
			for hex: Vector2i in region:
				var point: Vector2=grid.hex_to_pixel(hex)
				draw_arc(point,unit*.8,angle,angle+PI,12,Color("b9b09c") if data.visual_kind=="ribs" else Color("76bd7b"),6 if active else 3,true)
		"tide":
			for hex: Vector2i in region:
				var at: Vector2=grid.hex_to_pixel(hex)
				for j: int in 3:draw_arc(at+Vector2(0,j*7-10),unit*.5,sin(age)*.2,PI+sin(age)*.2,12,Color("64aada"),2,true)
		"runes","neural":
			for i: int in region.size():
				var point: Vector2=grid.hex_to_pixel(region[i])
				draw_circle(point,unit*.18,Color("c1a1ff") if data.visual_kind=="neural" else Color("d4ca83"))
				if i>0 and float(i)/region.size()<fmod(age*.4,1.0):draw_line(grid.hex_to_pixel(region[i-1]),point,color,4,true)
		"wind","gravity":
			for hex: Vector2i in region:
				var point: Vector2=grid.hex_to_pixel(hex)
				var direction: Vector2=Vector2(data.phases[controller.state.index].direction).normalized()
				if data.visual_kind=="gravity":direction=(center-point).normalized()*(1 if controller.state.index%2==0 else -1)
				var end: Vector2=point+direction*unit*.7
				draw_line(point,end,color,3,true)
				draw_line(end,end-direction.rotated(.6)*12,color,3,true);draw_line(end,end-direction.rotated(-.6)*12,color,3,true)
			if data.visual_kind=="gravity":draw_arc(center,unit*(1.0+fmod(age,1.0)),0,TAU,40,Color("c4a7ff"),2,true)
		"statue","crane":
			if controller.state.obstacle_hex!=null:
				var at: Vector2=grid.hex_to_pixel(controller.state.obstacle_hex)
				draw_rect(Rect2(at-Vector2.ONE*unit*.5,Vector2.ONE*unit),Color("9b9faa") if data.visual_kind=="statue" else Color("b48d59"))
			if data.visual_kind=="crane" and not region.is_empty():
				var at: Vector2=grid.hex_to_pixel(region[0]);draw_line(center,at-Vector2(0,unit),color,5,true);draw_line(at-Vector2(0,unit),at,color,2,true);draw_arc(at,unit*.3,0,PI,12,color,3,true)
		"mirror":
			for hex: Vector2i in region:draw_arc(grid.hex_to_pixel(hex),unit*.55,0,TAU,16,Color("bee8ff"),3,true)
	if show_coordinates:
		for hex: Vector2i in grid.cells:
			draw_string(ThemeDB.fallback_font,grid.hex_to_pixel(hex)+Vector2(-15,7),"%d,%d"%[hex.x,hex.y],HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color.WHITE)
	if show_spawns and not is_instance_valid(controller.battle):
		for hex: Vector2i in grid.battlefield_data.default_spawns.values():draw_arc(grid.hex_to_pixel(hex),unit*.9,0,TAU,20,Color("70e4ad"),4,true)

func _effect_at(at: Vector2, kind: String, color: Color, unit: float) -> void:
	match kind:
		"pollen":
			for i: int in 5:draw_circle(at+Vector2(cos(age+i*2.0),sin(age+i*2.0))*unit*.4,unit*.26,Color(.85,.8,.35,.3))
		"nails","spines":
			for i: int in 3:
				var x: float=(i-1)*unit*.4
				draw_colored_polygon(PackedVector2Array([at+Vector2(x-6,10),at+Vector2(x,-unit*.65),at+Vector2(x+6,10)]),Color("e0c2a0"))
		"lift":
			var height: float=sin(age*2.0)*unit*.18
			draw_rect(Rect2(at+Vector2(-unit*.65,-unit*.2+height),Vector2(unit*1.3,unit*.4)),Color("b1b9c6"))
			draw_line(at+Vector2(-unit*.7,-unit),at+Vector2(-unit*.7,unit),color,2,true)
			draw_line(at+Vector2(unit*.7,-unit),at+Vector2(unit*.7,unit),color,2,true)
		"curtain","prison":
			for i: int in 4:draw_line(at+Vector2((i-2)*unit*.35,-unit*.65),at+Vector2((i-2)*unit*.35,unit*.65),Color("a880c0") if kind=="curtain" else Color("b1b9c6"),4,true)
		"steam":
			for i: int in 3:draw_arc(at+Vector2((i-1)*12,0),unit*.5,age+i,age+i+PI,12,Color(.85,.9,.95,.6),4,true)
		"altar":draw_arc(at,unit*(.3+fmod(age,1.0)*.6),0,TAU,24,Color("bb85e8"),4,true)
		_:pass
