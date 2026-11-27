extends "res://tests/stage14b_save_contract_checks.gd"

const Setup=preload("res://run/battle_setup_data.gd")
const Adapter=preload("res://run/run_battle_adapter.gd")
const BattleSnapshot=preload("res://run/battle_save_snapshot.gd")
const Restore=preload("res://run/battle_restore_adapter.gd")
const BattleValidator=preload("res://run/battle_save_validator.gd")
const Enemies=preload("res://enemy/enemy_catalog.gd")
const Enemy=preload("res://scripts/enemy_unit.gd")
const Effect=preload("res://combat/combat_effect_data.gd")

func _run() -> void:
	for id: String in Enemies.TYPES:
		if Enemies.TYPES[id].ecology_id.is_empty():continue
		var state: RefCounted=Fixture.make_state(4242)
		check(state.select_route_node(state.route_graph.layers[0][0]),id+" fixture node")
		var prepared: Dictionary=Adapter.prepare(Setup.from_state(state))
		if prepared.battle==null:check(false,id+" prepare");continue
		var b: Node=prepared.battle
		b.animations_enabled=false;b.enemy_turn_delay=.001;root.add_child(b)
		state.transition_to(state.RunPhase.IN_BATTLE)
		await stable(b)
		var actor: Node=b.enemy_units[0] if not b.enemy_units.is_empty() else null
		if actor==null:check(false,id+" survives startup");b.shutdown();b.free();continue
		actor.configure(Enemies.TYPES[id])
		actor.ecology_state.charged=id in ["mortar_morel","bell_moth","siege_urchin"]
		actor.ecology_state.cell=b.player_units[0].hex_coordinate;actor.ecology_state.target_id=str(b.player_units[0].name)
		actor.ecology_state.summoned=1 if id=="brood_mother" else 0;actor.ecology_state.counter=id=="revenant_bell"
		if id in ["spore_mine","smoke_nautilus","brood_mother"]:
			var cells: Array=b.enemy_actions.ecology.empty_cells(actor,actor.hex_coordinate,1)
			check(not cells.is_empty(),id+" actual transient object/summon fixture")
			if not cells.is_empty():
				if id=="brood_mother":check(b.enemy_actions.ecology.summon(actor,cells[0]),"Actual summon joins saved initiative")
				else:
					var e:=Effect.make(Effect.Type.CREATE_OBJECT);e.object_type="ecology_trap" if id=="spore_mine" else "ecology_smoke";e.object_blocks_movement=false;e.object_blocks_los=id=="smoke_nautilus"
					b.effects.resolve(actor,actor,[e],cells[0],"ENEMY_ECOLOGY")
		b.refresh_enemy_intents();await process_frame;await stable(b)
		var data: Dictionary=BattleSnapshot.capture(b)
		var error: String=BattleValidator.validate(data,state) if not data.is_empty() else "empty"
		check(error.is_empty(),id+" versioned real Battle snapshot validates: "+error)
		if error.is_empty():
			var codec:=Codec.new();var wire: Dictionary=codec.decode(JSON.parse_string(JSON.stringify(codec.encode(data))))
			check(codec.error_message.is_empty() and wire==data,id+" exact ecology JSON roundtrip")
			var restored: Node=Restore.prepare_unchecked(wire)
			restored.animations_enabled=false;restored.enemy_turn_delay=.001;root.add_child(restored);await process_frame
			check(BattleSnapshot.capture(restored)==data,id+" exact true Battle restoration including RNG, intent and ecology")
			var bad: Dictionary=data.duplicate(true);bad.erase("ecology_version")
			check(not BattleValidator.validate(bad,state).is_empty(),id+" missing ecology version rejected")
			bad=data.duplicate(true)
			for unit: Dictionary in bad.units:
				if unit.has("ecology_state"):unit.ecology_state.summoned=20;break
			check(not BattleValidator.validate(bad,state).is_empty(),id+" invalid state rejected before construction")
			restored.shutdown();restored.free()
		b.shutdown();b.free();await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==0,"Save/restore no orphan nodes")
	var result: Dictionary={"passed":failures.is_empty(),"checks":checks,"failures":failures}
	FileAccess.open(report_path,FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	quit(0 if failures.is_empty() else 1)

func stable(b: Node) -> void:
	for index: int in 600:
		await process_frame
		if BattleSnapshot.safe_error(b).is_empty():return
