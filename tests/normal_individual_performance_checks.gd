extends "res://tests/stage14b_campaign_restore_checks.gd"

const DogRecord = preload("res://meta/persistent_dog_record.gd")
const DogService = preload("res://meta/persistent_dog_service.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Opportunities = preload("res://run/recruitment_opportunity_model.gd")
var rows: Array = []

class CountingOwnership extends "res://meta/character_ownership_manager.gd":
	var open_calls: int = 0
	func open() -> bool:
		open_calls += 1
		return super.open()


func _run() -> void:
	for count: int in [100, 500]:
		var memory_before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
		sandbox = report_path.get_base_dir().path_join("roster-%d" % count)
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		await _settle()
		var candidate: Dictionary = screen.meta.state_data()
		var dogs: Dictionary = candidate.kennel_data.persistent_dogs
		var breeds: Array = Normal.CHARACTERS.keys()
		for index: int in range(dogs.size(), count):
			var id: String = "DOG_PERFORMANCE_%d" % index
			var dog: Dictionary = DogRecord.create(breeds[index % breeds.size()], id, 10000 + index)
			for cycle: int in 10:
				dog.adventure_history.append({"receipt_id": "PERF_HISTORY:%s:%d" % [id, cycle], "run_token": "PERF_HISTORY_%d" % cycle,
					"run_id": "PERF_FIXTURE", "run_member_id": "RUN_" + id, "outcome": "RETREATED", "valid_adventure": true,
					"battles": 1, "kills": 0, "boss_battles": 0, "chapter": 1, "returned": true, "departure_reason": "",
					"display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)})
			if index % 10 == 0:
				var event: Dictionary = {"persistent_dog_id": id, "receipt_id": "PERF_DEAD:" + id, "run_token": "PERF_TERMINAL", "run_id": "PERF_FIXTURE", "run_member_id": "RUN_" + id,
					"chapter": 1, "battle_id": "PERF_BATTLE", "reason": "CONTROLLED_PERFORMANCE_FIXTURE", "display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)}
				dog.life_status = "DEAD"; dog.death_record = event; dog.history.deaths = 1
			elif index % 10 == 1:
				var event: Dictionary = {"persistent_dog_id": id, "receipt_id": "PERF_MISSING:" + id, "run_token": "PERF_TERMINAL", "run_id": "PERF_FIXTURE", "run_member_id": "RUN_" + id,
					"chapter": 1, "battle_id": "PERF_NODE", "reason": "FLED", "display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true), "recovered": false, "recovery_receipt_id": ""}
				dog.life_status = "MISSING"; dog.missing_reason = "FLED"; dog.missing_record = event; dog.history.fled = 1
			dogs[id] = dog
		for breed: String in breeds:
			if not candidate.kennel_data.owned_characters.has(breed): candidate.kennel_data.owned_characters.append(breed)
			if not candidate.kennel_data.discovered_characters.has(breed): candidate.kennel_data.discovered_characters.append(breed)
		var start: int = Time.get_ticks_usec()
		check(screen.meta.store.save_data(candidate), "History-expanded %d-dog Meta saves: %s" % [count, screen.meta.store.error_message])
		var write_usec: int = Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		check(screen.meta.open(), "History-expanded %d-dog Meta loads" % count)
		var read_usec: int = Time.get_ticks_usec() - start
		var memory_loaded: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
		start = Time.get_ticks_usec()
		screen.open_kennel()
		await _settle()
		var kennel_usec: int = Time.get_ticks_usec() - start
		check(screen.kennel_ui.character_list.item_count == count + 16, "Kennel shows every individual and breed at %d dogs" % count)
		screen.kennel_ui.close()
		start = Time.get_ticks_usec()
		screen.open_build_editor()
		await _settle()
		var build_usec: int = Time.get_ticks_usec() - start
		check(screen.build_editor.template_selector.item_count == count, "Editor retains %d distinct permanent choices" % count)
		screen.build_editor.close()
		start = Time.get_ticks_usec()
		check(screen.builds.validate(screen.builds.selected_id()).is_empty(), "Large-kennel selected Build validates")
		var validation_usec: int = Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		check(screen.start_run(42, screen.setup_ui.get_members()), "Large-kennel Campaign starts")
		await _settle()
		var start_run_usec: int = Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		check(screen.save_checkpoint(), "Large-kennel Run checkpoint saves")
		var checkpoint_usec: int = Time.get_ticks_usec() - start
		check(screen.run_state.content_snapshot().individual_dogs.size() == 2, "Run freezes only its initial pair rather than the whole kennel")
		var stored: Dictionary = screen.run_store.inspect()
		var counter := CountingOwnership.new(screen.meta.store)
		screen.ownership = counter
		var meta_hash: String = FileAccess.get_sha256(screen.meta.store.save_path)
		var meta_revision: int = screen.meta.state_data().revision
		var repeated: Array = []
		for repeat: int in 3:
			var sequence: int = screen.run_store.inspect().sequence
			check(screen.run_state.supply.grant("PERF_CHECKPOINT_%d" % repeat, "CONTROLLED_PERFORMANCE_FIXTURE", 1, 0), "Recorded supply change requires a distinct real Run checkpoint")
			start = Time.get_ticks_usec()
			check(screen.save_checkpoint(), "Changed Run checkpoint persists without new permanent facts")
			repeated.append(Time.get_ticks_usec() - start)
			check(screen.run_store.inspect().sequence > sequence, "Changed checkpoint commits a new physical Run generation")
		check(counter.open_calls == 0 and screen.meta.state_data().revision == meta_revision and FileAccess.get_sha256(screen.meta.store.save_path) == meta_hash, "Three changed Run checkpoints perform zero ownership reloads and preserve exact Meta bytes")
		start = Time.get_ticks_usec()
		var opportunity: Dictionary = {"candidate_cache": {}, "candidate_seed": 1337, "source_id": "PERF_RECRUIT", "source_type": "EVENT_INVITE"}
		var offer: Dictionary = Opportunities.ensure_candidates(screen.run_state, opportunity)
		var recruitment_usec: int = Time.get_ticks_usec() - start
		check(not offer.get("candidates", []).is_empty(), "Real recruitment generator produces frozen individual candidates without accepting them")
		start = Time.get_ticks_usec()
		check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Large-kennel Campaign enters a real Battle")
		await _stable(screen.battle)
		var battle_initialization_usec: int = Time.get_ticks_usec() - start
		check(screen.save_checkpoint(), "Large-kennel actual Battle checkpoint persists")
		var memory_battle: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
		var meta_file := FileAccess.open(screen.meta_save_path, FileAccess.READ)
		var bytes: int = meta_file.get_length(); meta_file.close()
		start = Time.get_ticks_usec()
		await _reopen()
		check(screen.continue_saved_run(), "Large-kennel Campaign restores")
		await _settle()
		var restore_usec: int = Time.get_ticks_usec() - start
		check(is_instance_valid(screen.battle), "Large-kennel restore includes the actual Battle")
		rows.append({"dogs": count, "history_rows_per_added_dog": 10, "dead": dogs.values().filter(func(dog: Dictionary) -> bool: return dog.life_status == "DEAD").size(),
			"missing": dogs.values().filter(func(dog: Dictionary) -> bool: return dog.life_status == "MISSING").size(), "meta_bytes": bytes,
			"meta_write_usec": write_usec, "meta_read_usec": read_usec, "kennel_open_usec": kennel_usec, "editor_open_usec": build_usec,
			"checkpoint_usec": checkpoint_usec, "restore_with_scene_usec": restore_usec, "saved_initial_dogs": stored.snapshot.run.state._content_snapshot.individual_dogs.size(),
			"build_validation_usec": validation_usec, "start_run_usec": start_run_usec, "recruitment_generation_usec": recruitment_usec,
			"battle_initialization_usec": battle_initialization_usec, "changed_checkpoint_usec": repeated, "changed_checkpoint_meta_loads": counter.open_calls,
			"memory_scope": "Godot static allocated bytes; process includes retained test dictionaries and resource caches; not OS resident memory",
			"static_memory_before_bytes": memory_before, "static_memory_roster_bytes": memory_loaded, "static_memory_battle_bytes": memory_battle,
			"static_memory_restored_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC))})
		screen.shutdown(); screen.free(); screen = null
		await process_frame
		rows[-1]["static_memory_scene_released_bytes"] = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Performance fixtures release all scenes")
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures, "observations": rows, "scope": "CONTROLLED_HISTORY_GROWTH_AND_REAL_UI_SAVE_RESTORE_TIMING", "natural_play_samples": 0}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result)); quit(0 if failures.is_empty() else 1)
