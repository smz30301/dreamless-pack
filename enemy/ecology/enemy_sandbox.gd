extends "res://battlefield_lab/prototypes/prototype_lab.gd"

const Threat=preload("res://enemy/ecology/encounter_threat_evaluator.gd")
var seed_control: SpinBox
var party_control: SpinBox
var count_control: SpinBox
var composition_control: OptionButton
var party_selectors: Array[OptionButton]=[]
var manual_control: CheckButton
var battle_events: Array[String]=[]
var events_view: RichTextLabel
var start_button: Button
var battle_actions: HFlowContainer
var log_button: CheckButton

func _build_ui() -> void:
	super._build_ui()
	var inherited_tools: Node=enemy_selector.get_parent()
	var tools:=VBoxContainer.new();tools.name="EcologyConfiguration"
	inherited_tools.add_child(tools);inherited_tools.move_child(tools,0)
	for child: Node in find_child("LabHeader",true,false).get_children():
		if child is Label:child.text="敌人生态实验室 · 49种敌人";break
	_label(tools,"选择敌人")
	enemy_selector.reparent(tools)
	var show_details:=CheckButton.new();show_details.text="敌人资料与反制";show_details.custom_minimum_size.y=44;tools.add_child(show_details)
	enemy_info.reparent(tools);enemy_info.hide()
	show_details.toggled.connect(func(value: bool)->void:enemy_info.visible=value)
	_label(tools,"固定随机种子")
	seed_control=SpinBox.new();seed_control.min_value=0;seed_control.max_value=2147483647;seed_control.value=16001;tools.add_child(seed_control)
	_label(tools,"玩家人数（临时模板，不使用犬舍）")
	party_control=SpinBox.new();party_control.min_value=2;party_control.max_value=4;party_control.value=2;tools.add_child(party_control)
	var show_party_settings:=CheckButton.new();show_party_settings.text="配置玩家模板";show_party_settings.custom_minimum_size.y=44;tools.add_child(show_party_settings)
	var party_settings:=VBoxContainer.new();party_settings.hide();tools.add_child(party_settings)
	show_party_settings.toggled.connect(func(value: bool)->void:party_settings.visible=value)
	for i: int in 4:
		_label(party_settings,"玩家槽位%d"%(i+1))
		var selector:=OptionButton.new();selector.custom_minimum_size.y=44
		for id: String in Factory.Normal.CHARACTERS:
			selector.add_item(Factory.Normal.CHARACTERS[id].display_name+" · "+id);selector.set_item_metadata(selector.item_count-1,id)
			if id==("DOG_A" if i%2==0 else "DOG_B"):selector.select(selector.item_count-1)
		party_settings.add_child(selector);party_selectors.append(selector)
	_label(tools,"批量添加所选敌人数量")
	count_control=SpinBox.new();count_control.min_value=1;count_control.max_value=12;count_control.value=1;tools.add_child(count_control)
	_button(tools,"批量添加所选敌人",_add_selected)
	_label(tools,"固定遭遇组合")
	composition_control=OptionButton.new();composition_control.custom_minimum_size.y=44
	for row: Dictionary in Threat.encounters():
		var score: Dictionary=Threat.evaluate(row.composition)
		composition_control.add_item("%s · %s · 威胁%.1f"%[row.id,row.tier,score.score])
	tools.add_child(composition_control)
	_button(tools,"装载所选组合",_load_composition)
	manual_control=CheckButton.new();manual_control.text="敌方单步执行";manual_control.button_pressed=true;manual_control.custom_minimum_size.y=44;tools.add_child(manual_control)
	var footer: Node=sidebars[0].get_parent().get_parent()
	start_button=_button(footer,"开始战斗测试",start_test)
	battle_actions=HFlowContainer.new();battle_actions.name="EcologyStepBar";battle_actions.hide();footer.add_child(battle_actions)
	back_button.reparent(battle_actions)
	_button(battle_actions,"结束当前玩家回合",func()->void:
		if is_instance_valid(battle) and battle._can_player_act():battle.end_current_unit_turn())
	_button(battle_actions,"执行一个敌人回合",func()->void:
		if is_instance_valid(battle) and battle.battle_state==battle.BattleState.ENEMY_UNIT_TURN:battle.ecology_enemy_step.emit())
	_button(battle_actions,"重置当前战斗",start_test)
	log_button=CheckButton.new();log_button.text="战斗日志";log_button.custom_minimum_size.y=44;battle_actions.add_child(log_button)
	events_view=RichTextLabel.new();events_view.custom_minimum_size.y=100;events_view.fit_content=false;events_view.hide();footer.add_child(events_view)
	log_button.toggled.connect(func(value: bool)->void:events_view.visible=value)
	for control: Control in [seed_control,party_control,count_control]:control.custom_minimum_size.y=44

func _enemy_details() -> void:
	super._enemy_details()
	if not is_instance_valid(enemy_info):return
	var data: Resource=Enemies.TYPES[selected_enemy]
	var document: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://enemy/ecology/roster.json"))
	for row: Dictionary in document.enemies:
		if row.id!=data.ecology_id:continue
		enemy_info.text+="\n速度%d · 射程%d\n%s\nAI：%s\n预告：%s\n反制：%s"%[data.speed,data.attack_range,row.concept,row.selector,row.description,row.counter]
		return
	var abilities: PackedStringArray=[]
	for ability: Resource in data.abilities:abilities.append(ability.ability_name+" · "+ability.ability_id)
	enemy_info.text+="\n速度%d · 射程%d\n旧职责：%s\n能力：%s\n原职责策略与Intent保持"%[data.speed,data.attack_range,load("res://enemy/enemy_data.gd").ROLE_NAMES[data.role],"、".join(abilities)]

func free_placement_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i]=[]
	var occupied: Array=definition.battlefield.default_spawns.values()
	for row: Dictionary in placements:occupied.append(row.hex)
	for key: Vector2i in preview.grid.cells:
		if not occupied.has(key) and not preview.grid.is_blocked(key) and not preview.grid.is_hazard(key):cells.append(key)
	cells.sort()
	return cells

func _add_selected() -> void:
	if is_instance_valid(battle):return
	var cells: Array[Vector2i]=free_placement_cells()
	var amount: int=mini(int(count_control.value),mini(12-placements.size(),cells.size()))
	for i: int in amount:placements.append({"enemy_id":selected_enemy,"hex":cells[i]})
	_draw_placements()
	error_label.text="添加%d个；可点击调整位置，总上限12。"%amount

func _load_composition() -> void:
	if is_instance_valid(battle):return
	var row: Dictionary=Threat.encounters()[composition_control.selected]
	placements.clear();var cells: Array[Vector2i]=free_placement_cells();var index: int=0
	for member: Dictionary in row.composition:
		for count_index: int in int(member.count):
			if index>=cells.size():error_label.text="当前地图可放置格不足。";return
			placements.append({"enemy_id":member.enemy_id,"hex":cells[index]});index+=1
	seed_control.value=row.seed;_draw_placements()

func prepare_test() -> Dictionary:
	var result: Dictionary=ExpansionFactory.prepare(definition,placements,int(seed_control.value)) if definition is ExpansionDefinition else PrototypeFactory.prepare(definition,placements,int(seed_control.value))
	if result.battle==null:return result
	var combat: Node=result.battle
	var board: Node=combat.get_node("HexGrid")
	var players: Array=board.get_children().filter(func(child: Node)->bool:return child is Factory.Player)
	var occupied: Array=[]
	for child: Node in board.get_children():
		if child is Factory.Player or child is Factory.Enemy:occupied.append(child.hex_coordinate)
	var candidates: Array[Vector2i]=[]
	for key: Vector2i in definition.battlefield.valid_cells():
		if occupied.has(key) or definition.battlefield.object_placements.has(key):continue
		if is_instance_valid(preview.grid) and preview.grid.is_blocked(key):continue
		candidates.append(key)
	candidates.sort()
	for i: int in int(party_control.value):
		var player: Node
		if i<players.size():player=players[i]
		else:
			if candidates.is_empty():combat.free();return {"battle":null,"error":"玩家落点不足。"}
			player=Factory.Player.new();player.name="LAB_DOG_"+str(i+1);player.build_slot_id=str(player.name);player.hex_coordinate=candidates.pop_front();board.add_child(player)
		player.character_data=Factory.Normal.CHARACTERS[party_selectors[i].get_item_metadata(party_selectors[i].selected)]
		var loadout:=Factory.Loadout.new();loadout.active_skill_ids.assign(["heavy_blow","arcane_bolt",""]);combat.loadout_overrides[str(player.name)]=loadout
	combat.set_meta("ecology_manual_step",manual_control.button_pressed)
	return result

func start_test() -> void:
	battle_events.clear()
	if is_instance_valid(events_view):events_view.text=""
	super.start_test()
	if is_instance_valid(battle):
		battle.combat_event.connect(_record_event)
		title_label.hide();interaction_hint.hide();demo_button.hide()
		start_button.hide();battle_actions.show()
		events_view.visible=log_button.button_pressed
		_fit_battle_viewport.call_deferred()

func stop_test() -> void:
	super.stop_test()
	if is_instance_valid(title_label):title_label.show()
	if is_instance_valid(interaction_hint):interaction_hint.show()
	if is_instance_valid(demo_button):demo_button.show()
	if is_instance_valid(start_button):start_button.show()
	if is_instance_valid(battle_actions):battle_actions.hide()
	if is_instance_valid(events_view):events_view.hide()

func _fit_battle_viewport() -> void:
	if not is_instance_valid(battle_viewport) or not is_instance_valid(battle_host) or battle_host.size.x<1 or battle_host.size.y<1:return
	var aspect: float=battle_host.size.x/battle_host.size.y
	var virtual_height: float=maxf(640.0,1000.0/aspect)
	battle_viewport.size_2d_override=Vector2i(roundi(virtual_height*aspect),roundi(virtual_height))
	battle_viewport.size_2d_override_stretch=true
	if is_instance_valid(battle) and battle.is_node_ready():_fit_active_view.call_deferred()

func _adapt_battle_hud() -> void:
	super._adapt_battle_hud()
	if not is_instance_valid(battle) or not battle.is_node_ready() or battle.has_meta("ecology_hud_adapted"):return
	battle.get_node("DebugUI/Title").hide()
	var panel: Control=battle.get_node("DebugUI/Panel")
	panel.offset_left=-300;panel.offset_top=8;panel.offset_right=-8;panel.offset_bottom=-8
	var order: Control=battle.get_node("DebugUI/TurnOrder")
	order.anchor_right=1;order.offset_left=16;order.offset_right=-316;order.offset_top=8;order.offset_bottom=60
	var info: Node=panel.find_child("Info",true,false)
	battle.preview_label.reparent(info)
	battle.preview_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	battle.preview_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var hand: Control=battle.get_node("DebugUI/HandUI")
	hand.offset_left=12;hand.offset_right=-316;hand.offset_top=-188;hand.offset_bottom=-8
	var skills: Control=battle.get_node("DebugUI/Skills")
	skills.offset_left=12;skills.offset_right=-316;skills.offset_top=-254;skills.offset_bottom=-194
	battle.set_meta("ecology_hud_adapted",true)

func _fit_active_view() -> void:
	if not is_instance_valid(battle):
		if is_instance_valid(preview):preview.fit_board()
		return
	var board: Node=_target_grid()
	if not is_instance_valid(board) or board.cells.is_empty() or not battle.is_node_ready():return
	_adapt_battle_hud();battle._layout_board()
	var viewport_size: Vector2=Vector2(battle_viewport.size_2d_override)
	var area:=Rect2(Vector2(16,66),Vector2(maxf(100,viewport_size.x-332),maxf(100,viewport_size.y-326)))
	var bounds: Rect2=board.get_board_bounds().grow(24)
	var fitted: float=minf(area.size.x/maxf(1,bounds.size.x),area.size.y/maxf(1,bounds.size.y))
	board.scale=Vector2.ONE*fitted*battle_zoom
	board.position=area.get_center()-bounds.get_center()*board.scale+battle_pan

func _record_event(event: Dictionary) -> void:
	battle_events.append("R%d %s %s"%[event.get("round",0),event.kind,str(event).left(220)])
	if battle_events.size()>200:battle_events.pop_front()
	if is_instance_valid(events_view):events_view.text="\n".join(battle_events.slice(-8))
