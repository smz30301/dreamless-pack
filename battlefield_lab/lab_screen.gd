extends Control

const Catalog=preload("res://battlefield_lab/catalog.gd")
const Grid=preload("res://scripts/hex_grid.gd")
const Controller=preload("res://battlefield_lab/mechanism_controller.gd")
const Renderer=preload("res://battlefield_lab/mechanism_renderer.gd")
const Preview=preload("res://battlefield_lab/map_preview.gd")
const Thumbnail=preload("res://battlefield_lab/map_thumbnail.gd")
const Factory=preload("res://battlefield_lab/battle_factory.gd")
const Enemies=preload("res://enemy/enemy_catalog.gd")
var current_index: int=0
var definition: Resource
var preview: Control
var controller: RefCounted
var renderer: Node2D
var placements: Array=[]
var selected_enemy: String="grunt"
var selected_placement: int=-1
var edit_mode: int=0
var auto_running: bool=false
var auto_elapsed: float=0
var battle: Node
var battle_host: SubViewportContainer
var battle_viewport: SubViewport
var title_label: Label
var info: Label
var status_label: Label
var event_label: Label
var error_label: Label
var enemy_info: Label
var preset_selector: OptionButton
var enemy_selector: OptionButton
var edit_controls: Array[Control]=[]
var placement_visuals: Node2D
var board_buttons: Array[Button]=[]
var sidebars: Array[Control]=[]
var view_toolbar: Control
var back_button: Button

func _ready() -> void:
	load("res://data/balance/balance_data_service.gd").prepare_runtime()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font:=SystemFont.new();font.font_names=PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC"])
	theme=Theme.new();theme.default_font=font;theme.default_font_size=15
	var panel_style:=StyleBoxFlat.new();panel_style.bg_color=Color("182333");panel_style.content_margin_left=12;panel_style.content_margin_right=12
	theme.set_stylebox("panel","PanelContainer",panel_style)
	_build_ui();select_map(0)

func _button(parent: Node,text: String, action: Callable) -> Button:
	var b:=Button.new();b.text=text;b.custom_minimum_size.y=40;b.pressed.connect(action);parent.add_child(b);return b
func _label(parent: Node,text: String="") -> Label:
	var l:=Label.new();l.text=text;l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(l);return l
func _build_ui() -> void:
	var bg:=ColorRect.new();bg.color=Color("0b121c");bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);bg.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(bg)
	var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge:String in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+edge,12)
	add_child(margin)
	var root_column:=VBoxContainer.new();root_column.add_theme_constant_override("separation",10);margin.add_child(root_column)
	var header:=HBoxContainer.new();header.name="LabHeader";root_column.add_child(header)
	var heading:=_label(header,"战场实验室 2.0");heading.add_theme_font_size_override("font_size",24);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var privacy_hint:=_label(header,"独立临时战斗 · 不记录冒险或犬舍数据")
	privacy_hint.autowrap_mode=TextServer.AUTOWRAP_OFF
	privacy_hint.custom_minimum_size.x=345
	_button(header,"关闭实验室",func()->void:
		shutdown()
		if get_window().has_meta("lab_popup"):get_window().queue_free()
		else:get_tree().quit())
	back_button=_button(header,"返回预览",stop_test);back_button.hide()
	var columns:=HBoxContainer.new();columns.size_flags_vertical=Control.SIZE_EXPAND_FILL;columns.add_theme_constant_override("separation",12);root_column.add_child(columns)
	var list_scroll:=ScrollContainer.new();sidebars.append(list_scroll);list_scroll.custom_minimum_size.x=210;list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;columns.add_child(list_scroll)
	var list:=VBoxContainer.new();list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;list_scroll.add_child(list)
	for i:int in map_definitions().size():
		var button:=_button(list,map_definitions()[i].battlefield.display_name+"\n"+map_definitions()[i].mechanism.display_name,select_map.bind(i));button.custom_minimum_size=Vector2(198,105)
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT;button.add_theme_constant_override("outline_size",0)
		var thumb:=Thumbnail.new();thumb.map=map_definitions()[i].battlefield;thumb.position=Vector2(112,40);thumb.size=Vector2(75,58);thumb.mouse_filter=Control.MOUSE_FILTER_IGNORE;button.add_child(thumb)
		button.tooltip_text=map_definitions()[i].battlefield.battlefield_id;board_buttons.append(button)
	var center:=VBoxContainer.new();center.size_flags_horizontal=Control.SIZE_EXPAND_FILL;columns.add_child(center)
	title_label=_label(center);title_label.add_theme_font_size_override("font_size",20)
	var toolbar:=HFlowContainer.new();view_toolbar=toolbar;center.add_child(toolbar)
	_button(toolbar,"−",func()->void:preview.zoom=clampf(preview.zoom/1.2,.3,3);preview.fit_board())
	_button(toolbar,"＋",func()->void:preview.zoom=clampf(preview.zoom*1.2,.3,3);preview.fit_board())
	_button(toolbar,"重置视角",func()->void:preview.reset_view())
	for text:String in ["坐标","机关范围","出生位置","危险地形"]:
		var c:=CheckButton.new();c.text=text;c.button_pressed=text!="坐标";toolbar.add_child(c)
		c.toggled.connect(func(value:bool)->void:
			if not is_instance_valid(renderer):return
			match text:
				"坐标":renderer.show_coordinates=value
				"机关范围":renderer.show_range=value
				"出生位置":renderer.show_spawns=value
				"危险地形":
					renderer.show_hazards=value
					for cell:Node in preview.grid.cells.values():cell.modulate.a=1.0 if value or not cell.terrain.is_hazard else .2
		)
	preview=Preview.new();preview.size_flags_vertical=Control.SIZE_EXPAND_FILL;preview.custom_minimum_size=Vector2(260,260);preview.hex_pressed.connect(edit_hex);center.add_child(preview)
	battle_host=SubViewportContainer.new();battle_host.size_flags_vertical=Control.SIZE_EXPAND_FILL;battle_host.stretch=true;battle_host.hide();center.add_child(battle_host)
	battle_viewport=SubViewport.new();battle_viewport.size=Vector2i(1152,648);battle_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;battle_host.add_child(battle_viewport)
	battle_host.resized.connect(_fit_battle_viewport)
	status_label=_label(center);status_label.custom_minimum_size.y=60
	event_label=_label(center);event_label.custom_minimum_size.y=90;event_label.add_theme_font_size_override("font_size",13)
	var tools_scroll:=ScrollContainer.new();sidebars.append(tools_scroll);tools_scroll.custom_minimum_size.x=270;tools_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;columns.add_child(tools_scroll)
	var tools:=VBoxContainer.new();tools.custom_minimum_size.x=250;tools.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tools.add_theme_constant_override("separation",7);tools_scroll.add_child(tools)
	info=_label(tools)
	for row:Array in [["自动运行",func()->void:auto_running=true],["暂停",func()->void:auto_running=false],["下一回合",step_round],["单独触发机关",func()->void:controller.trigger()],["重置机关",reset_mechanism],["关闭机关",func()->void:controller.set_enabled(false)],["恢复机关",func()->void:controller.set_enabled(true)]]:
		edit_controls.append(_button(tools,row[0],row[1]))
	_label(tools,"敌方编组")
	preset_selector=OptionButton.new();preset_selector.custom_minimum_size.y=40;tools.add_child(preset_selector);edit_controls.append(preset_selector)
	for label:String in ["默认","均衡防守","远程压制","侧翼突袭","精英守卫"]:preset_selector.add_item(label)
	preset_selector.item_selected.connect(func(index:int)->void:apply_preset(preset_selector.get_item_text(index)))
	enemy_selector=OptionButton.new();enemy_selector.custom_minimum_size.y=40;tools.add_child(enemy_selector);edit_controls.append(enemy_selector)
	for id:String in Enemies.TYPES:enemy_selector.add_item(Enemies.TYPES[id].display_name+" · "+id);enemy_selector.set_item_metadata(enemy_selector.item_count-1,id)
	enemy_selector.item_selected.connect(func(index:int)->void:selected_enemy=enemy_selector.get_item_metadata(index);_enemy_details())
	enemy_info=_label(tools)
	var mode:=OptionButton.new();mode.custom_minimum_size.y=40;tools.add_child(mode);edit_controls.append(mode)
	for label:String in ["点击放置敌人","选择敌人，再点目的格","点击删除敌人"]:mode.add_item(label)
	mode.item_selected.connect(func(index:int)->void:edit_mode=index;selected_placement=-1)
	edit_controls.append(_button(tools,"清空布阵",func()->void:placements.clear();_draw_placements()))
	edit_controls.append(_button(tools,"恢复默认布阵",func()->void:apply_preset("默认")))
	edit_controls.append(_button(tools,"添加演示单位（双方）",add_demo_units))
	_button(tools,"开始战斗测试",start_test)
	_button(tools,"返回预览 / 结束测试",stop_test)
	error_label=_label(tools);error_label.modulate=Color("ffc56d")
	_label(tools,"预览：滚轮缩放，中键/右键拖动。\n同一机关先预警整轮，再结算。\n机关只随实际战斗Round推进。")
	_enemy_details()

func select_map(index: int) -> void:
	stop_test();auto_running=false;current_index=index;definition=map_definitions()[index]
	if is_instance_valid(preview.grid):preview.grid.free()
	var bundle:Dictionary=preview_components()
	var board:Node=bundle.board;board.battlefield_data=definition.battlefield.duplicate(true);preview.grid=board;preview.add_child(board)
	controller=bundle.controller;controller.bind(definition.mechanism,board)
	renderer=bundle.renderer;renderer.controller=controller;renderer.z_index=3;board.add_child(renderer)
	placement_visuals=Node2D.new();placement_visuals.z_index=2;board.add_child(placement_visuals)
	title_label.text=definition.battlefield.display_name
	info.text=definition.battlefield.battlefield_id+"\n"+definition.mechanism.display_name+"\n"+definition.mechanism.description+"\n%d 格 · %d 个初始障碍"%[board.cells.size(),board.objects.size()]
	for i:int in board_buttons.size():board_buttons[i].button_pressed=i==index
	apply_preset("默认");preview.reset_view();step_round()

func step_round() -> void:
	if controller!=null and not is_instance_valid(battle):controller.advance(controller.state.round_number+1)
func reset_mechanism() -> void:
	auto_running=false;controller.reset();step_round()
func apply_preset(label: String) -> void:
	placements=definition.presets[label].duplicate(true);selected_placement=-1;_draw_placements()
func _enemy_details() -> void:
	if not is_instance_valid(enemy_info):return
	var data:Resource=Enemies.TYPES[selected_enemy]
	enemy_info.text="%s · HP %d · 移动 %d · 攻击 %d"%[data.display_name,data.max_hp,data.move_range,data.attack_damage]
func edit_hex(hex: Vector2i) -> void:
	if is_instance_valid(battle) or not preview.grid.cells.has(hex):return
	if preview.grid.is_blocked(hex) or definition.battlefield.default_spawns.values().has(hex):error_label.text="该格不可放置。";return
	var existing:int=-1
	for i:int in placements.size():
		if placements[i].hex==hex:existing=i;break
	match edit_mode:
		0:
			if existing>=0:error_label.text="该格已有敌人。";return
			if placements.size()>=12:error_label.text="最多12个测试敌人。";return
			placements.append({"enemy_id":selected_enemy,"hex":hex})
		1:
			if existing>=0:selected_placement=existing
			elif selected_placement>=0:placements[selected_placement].hex=hex;selected_placement=-1
		2:
			if existing>=0:placements.remove_at(existing)
	error_label.text="";_draw_placements()
func _draw_placements() -> void:
	if not is_instance_valid(placement_visuals):return
	for child:Node in placement_visuals.get_children():child.free()
	for row:Dictionary in placements:
		var label:=Label.new();label.text=Enemies.TYPES[row.enemy_id].marker;label.position=preview.grid.hex_to_pixel(row.hex)-Vector2(10,12);label.modulate=Color("f7a896");label.mouse_filter=Control.MOUSE_FILTER_IGNORE;placement_visuals.add_child(label)
	if is_instance_valid(error_label):error_label.text="敌人 %d / 12 · 占位 %d 格"%[placements.size(),placements.size()]
func add_demo_units() -> void:
	for child:Node in preview.grid.get_children():
		if child is Factory.Player or child is Factory.Enemy:return
	var cells:Array=controller.state.warning_cells.duplicate()
	if cells.size()<2:return
	for i:int in 2:
		var actor:Node=Factory.Player.new() if i==0 else Factory.Enemy.new();actor.name="DEMO_PLAYER" if i==0 else "DEMO_ENEMY"
		if i==0:actor.character_data=Factory.Normal.get_character("DOG_A");actor.build_slot_id="DEMO_PLAYER"
		else:actor.enemy_data=Enemies.TYPES.grunt
		actor.hex_coordinate=cells[i];actor.position=preview.grid.hex_to_pixel(cells[i]);actor.z_index=2;preview.grid.add_child(actor);preview.grid.set_occupied(cells[i],true)
func start_test() -> void:
	stop_test();auto_running=false
	var prepared:Dictionary=prepare_test()
	if prepared.battle==null:error_label.text=prepared.error;return
	battle=prepared.battle;battle_viewport.add_child(battle)
	preview.hide();battle_host.show();_fit_battle_viewport()
	for sidebar:Control in sidebars:sidebar.hide()
	view_toolbar.hide();event_label.hide();status_label.hide();back_button.show()
	for control:Control in edit_controls:control.set("disabled",true)
func _fit_battle_viewport() -> void:
	if not is_instance_valid(battle_viewport) or battle_host.size.x<1:return
	battle_viewport.size_2d_override=Vector2i(1152,maxi(1,roundi(battle_host.size.y*1152.0/battle_host.size.x)))
	battle_viewport.size_2d_override_stretch=true

func stop_test() -> void:
	if is_instance_valid(battle):battle.shutdown();battle.free()
	battle=null
	for sidebar:Control in sidebars:sidebar.show()
	if is_instance_valid(view_toolbar):view_toolbar.show()
	if is_instance_valid(event_label):event_label.show()
	if is_instance_valid(status_label):status_label.show()
	if is_instance_valid(back_button):back_button.hide()
	if is_instance_valid(preview):preview.show()
	if is_instance_valid(battle_host):battle_host.hide()
	for control:Control in edit_controls:control.set("disabled",false)
func _process(delta: float) -> void:
	if auto_running and not is_instance_valid(battle):
		auto_elapsed+=delta
		if auto_elapsed>=1.0:auto_elapsed=0;step_round()
	var runtime:RefCounted=battle.get_meta("lab_mechanism") if is_instance_valid(battle) else controller
	if runtime==null or runtime.definition==null:return
	var state:RefCounted=runtime.state
	var next_round: int=state.entered_round+runtime.definition.warning_duration
	if state.phase==state.Phase.ACTIVE:
		next_round=state.round_number+1 if runtime.definition.visual_kind in ["clock","lighthouse"] else state.entered_round+runtime.definition.active_duration+runtime.definition.cooldown+runtime.definition.interval-1+runtime.definition.warning_duration
	elif state.phase==state.Phase.COOLDOWN:
		next_round=state.entered_round+runtime.definition.cooldown+runtime.definition.interval-1+runtime.definition.warning_duration
	status_label.text="第 %d 轮 · %s · 阶段 %d/%d · 周期 %d\n下一触发：第 %d 轮 · 预警 %d 格 / 实际 %d 格 · %s"%[state.round_number,state.Phase.keys()[state.phase],state.index+1,runtime.definition.phases.size(),state.cycle+1,next_round,state.warning_cells.size(),state.actual_cells.size(),"运行" if state.enabled else "关闭"]
	var lines:PackedStringArray=[]
	for event:Dictionary in state.events.slice(-4):lines.append("R%d %s %s"%[event.round,event.kind,str(event.payload).left(100)])
	event_label.text="最近机关事件\n"+"\n".join(lines)
func shutdown() -> void:
	auto_running=false;stop_test()
func _exit_tree() -> void:
	if is_instance_valid(battle):battle.shutdown()

func map_definitions()->Array:return Catalog.MAPS
func preview_components()->Dictionary:return {"board":Grid.new(),"controller":Controller.new(),"renderer":Renderer.new()}
func prepare_test()->Dictionary:return Factory.prepare(definition,placements)
