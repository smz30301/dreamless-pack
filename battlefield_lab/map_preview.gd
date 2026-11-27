extends Control

signal hex_pressed(hex: Vector2i)
var grid: Node2D
var zoom: float = 1.0
var pan: Vector2 = Vector2.ZERO
var dragging: bool = false

func _ready() -> void:
	clip_contents=true;mouse_filter=Control.MOUSE_FILTER_STOP
	resized.connect(fit_board)

func fit_board() -> void:
	if not is_instance_valid(grid) or grid.cells.is_empty():return
	var bounds: Rect2=grid.get_board_bounds()
	var fitted: float=minf((size.x-40)/bounds.size.x,(size.y-40)/bounds.size.y)
	grid.scale=Vector2.ONE*maxf(.05,fitted)*zoom
	grid.position=size*.5-bounds.get_center()*grid.scale+pan

func reset_view() -> void:
	zoom=1;pan=Vector2.ZERO;fit_board()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:dragging=event.pressed;accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.15),.3,3);fit_board();accept_event()
		elif event.pressed and event.button_index==MOUSE_BUTTON_LEFT and is_instance_valid(grid):
			hex_pressed.emit(grid.pixel_to_hex((event.position-grid.position)/grid.scale));accept_event()
	elif event is InputEventMouseMotion and dragging:
		pan+=event.relative;fit_board();accept_event()
