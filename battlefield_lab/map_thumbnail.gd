extends Control
var map: Resource
func _draw() -> void:
	if map==null:return
	var points: Array=map.cell_coordinates.map(func(h:Vector2i)->Vector2:return Vector2(sqrt(3.0)*(h.x+h.y*.5),1.5*h.y))
	var bounds:=Rect2(points[0],Vector2.ZERO)
	for point:Vector2 in points:bounds=bounds.expand(point)
	var scale_value:float=minf((size.x-8)/(bounds.size.x+2),(size.y-8)/(bounds.size.y+2))
	for point:Vector2 in points:draw_circle(size*.5+(point-bounds.get_center())*scale_value,maxf(1,scale_value*.85),Color("6a94ba"))
