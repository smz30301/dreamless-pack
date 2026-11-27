extends "res://tests/stage13b03_test_checks.gd"

const Builds04 = preload("res://meta/meta_build_service.gd")
const Validation04 = preload("res://meta/build_validation_service.gd")
const Preset04 = preload("res://meta/build_preset_data.gd")
const Editor04 = preload("res://scenes/build_editor.tscn")
const Content04 = preload("res://meta/meta_content_research_service.gd")
const Deck04 = preload("res://run/run_deck_state.gd")
const Scene04 = preload("res://scenes/build_run_test.tscn")
const TraitReward04 = preload("res://run/run_trait_reward_model.gd")
const CardReward04 = preload("res://run/run_card_reward_model.gd")
var completed04: Array[String] = []
var observations04: Dictionary = {}
var gate04: int = 7


func _run() -> void:
	mode13b = "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	sandbox_path = ProjectSettings.globalize_path(report_dir) + "isolated-" + mode13b + "-" + MetaService.new_run_token() + "/"
	check(DirAccess.make_dir_recursive_absolute(sandbox_path) == OK, "Build tests use isolated saves")
	root.size = Vector2i(1280, 800)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--gate="): gate04 = argument.trim_prefix("--gate=").to_int()
	var before: Dictionary = definitions_snapshot_12a()
	data04()
	completed04.append("build-data")
	if gate04 >= 2:
		await ui04()
		completed04.append("build-ui")
	if gate04 >= 3:
		await presets04()
		completed04.append("presets")
	if gate04 >= 4:
		await traits04()
		completed04.append("trait-research")
	if gate04 >= 5:
		await cards04()
		completed04.append("card-research")
	if gate04 >= 6:
		await integration04()
		completed04.append("integration")
	if gate04 >= 7:
		await actual04()
		check(observations04.get("runs", {}).size() == 8, "All eight required actual Run scenarios completed")
		await lifecycle04()
		restart04()
		completed04.append("runs-lifecycle-restart")
	check(definitions_snapshot_12a() == before, "Builds never mutate formal resource definitions")
	if is_instance_valid(run_screen): run_screen.shutdown(); run_screen.free()
	await frames13b()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Build tests leave no orphan nodes")
	write_json_11bc("checks-" + mode13b + ".json", {"passed": failures == 0, "part": "all", "checks": results.size(), "failures": failures, "completed_parts": completed04, "results": results})
	write_json_11bc("observations-" + mode13b + ".json", observations04)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func data04() -> void:
	var service := Builds04.new(MetaStore.new(sandbox_path + "build-data.json"))
	check(service.open(), "Default Build initializes in the existing MetaStore")
	var id: String = service.selected_id()
	var preset: Dictionary = service.get_preset(id)
	check(not id.is_empty() and service.validate(id).is_empty(), "Default Build can start with the initial unlock pool")
	var saved: Dictionary = service.store.state.export_data()
	check(service.open() and service.store.state.export_data() == saved, "Build initialization is idempotent")
	for index: int in 1000:
		var copy: Dictionary = JSON.parse_string(JSON.stringify(preset))
		var normalizer := MetaState.new()
		var candidate: Dictionary = saved.duplicate(true)
		candidate.build_data.presets[id] = copy
		check(normalizer.import_data(candidate) and normalizer.data.build_data.presets[id] == preset, "Preset serialization roundtrip %d" % index)
		check(Validation04.errors(preset, Validation04.permissions(saved)).is_empty(), "Legal preset validation %d" % index)
	var invalid: Dictionary = preset.duplicate(true)
	invalid.starting_skill_loadouts[0] = ["mend", "mend", ""]
	check(service.save_preset(invalid).is_empty(), "Duplicate skills are rejected")
	invalid.starting_skill_loadouts[0] = ["execute", "mend", ""]
	check(service.save_preset(invalid).is_empty(), "Locked skills cannot enter a preset")
	invalid.starting_skill_loadouts[0] = ["bodyguard", "mend", "brace"]
	check(service.save_preset(invalid).is_empty(), "Third starting skill remains empty")
	invalid = preset.duplicate(true)
	invalid.selected_character_template_ids[0] = "DOBERMAN"
	check(service.save_preset(invalid).is_empty(), "Unowned character cannot enter a preset")
	invalid = preset.duplicate(true)
	invalid.starting_deck_config = ["strike"]
	check(service.save_preset(invalid).is_empty(), "Incomplete starting deck is rejected")
	check(service.store.state.export_data() == saved, "Failed validation leaves the saved preset intact")
	var special := Skills03.SkillData.new()
	special.id = "B04_SPECIAL_FIXTURE"
	special.availability_scope = Skills03.SkillData.AvailabilityScope.SPECIAL_FIXED
	check(Skills03.register_special_skill(special).is_empty(), "Isolated fixture registers a SPECIAL_FIXED definition without adding an effect")
	invalid = preset.duplicate(true)
	invalid.starting_skill_loadouts[0] = [special.id, "mend", ""]
	var spoofed_permissions: Dictionary = Validation04.permissions(saved)
	spoofed_permissions.skills.append(special.id)
	check(not Validation04.errors(invalid, spoofed_permissions).is_empty(), "Canonical normal loadout rejects SPECIAL_FIXED even with spoofed permission")
	Skills03.SPECIAL_SKILLS.erase(special.id)
	invalid.starting_skill_loadouts[0] = ["bodyguard", "mend", "", "brace"]
	check(service.save_preset(invalid).is_empty(), "Four-slot payload cannot bypass the original capacity")
	invalid = preset.duplicate(true)
	invalid.starting_trait_config[0] = "blood_scent"
	check(service.save_preset(invalid).is_empty(), "Special fixed Trait cannot enter a normal starting preset")
	invalid = preset.duplicate(true)
	var forbidden := Node.new()
	invalid["runtime_node"] = forbidden
	check(service.save_preset(invalid).is_empty(), "Build data rejects a live runtime Node")
	forbidden.free()
	var duplicate: Dictionary = preset.duplicate(true)
	duplicate.selected_character_template_ids[1] = duplicate.selected_character_template_ids[0]
	var members: Array = Preset04.members(duplicate)
	check(members[0].run_member_id != members[1].run_member_id and members[0].template_id == members[1].template_id, "Repeated templates create separate Run members")
	members[0].active_skill_ids[0] = "mend"
	check(members[1].active_skill_ids[0] == duplicate.starting_skill_loadouts[1][0] and service.get_preset(id) == preset, "Run changes cannot mutate the other slot or Meta Build")
	var copy_id: String = service.copy_preset(id, "另一套构筑")
	check(not copy_id.is_empty() and copy_id != id and service.rename_preset(copy_id, "重命名构筑"), "Copy uses a new persistent ID and rename preserves configuration")
	check(service.get_preset(copy_id).starting_skill_loadouts == preset.starting_skill_loadouts, "Rename retains the original loadouts")
	check(service.select_preset(copy_id) and service.select_preset(copy_id), "Repeated apply remains valid")
	check(not service.delete_preset(copy_id) and not service.get_preset(copy_id).is_empty(), "Delete requires confirmation")
	check(service.delete_preset(copy_id, true) and service.get_preset(copy_id).is_empty(), "Confirmed delete persists")
	check(service.select_preset(id), "Original Build remains selectable after deleting its copy")
	var before_failure: Dictionary = service.store.state.export_data()
	check(DirAccess.make_dir_absolute(service.store.save_path + ".tmp") == OK, "Block isolated temporary save path")
	preset.display_name = "保存失败不覆盖"
	check(service.save_preset(preset).is_empty() and service.store.state.export_data() == before_failure, "Failed atomic save retains the original Build")
	check(DirAccess.remove_absolute(service.store.save_path + ".tmp") == OK and not service.save_preset(preset).is_empty(), "Build save retries after the blocker is removed")
	var reloaded := Builds04.new(MetaStore.new(service.store.save_path))
	check(reloaded.open() and reloaded.get_preset(id).display_name == preset.display_name, "New service reads persisted Build")
	observations04["data"] = {"validation_checks": 1000, "serialization_checks": 1000, "default_id": id, "same_template_slots_isolated": true}


func ui04() -> void:
	var service := Builds04.new(MetaStore.new(sandbox_path + "build-ui.json"))
	check(service.open(), "UI uses a separate isolated Meta profile")
	var editor: Control = Editor04.instantiate()
	editor.builds = service
	root.add_child(editor)
	await frames13b()
	for viewport: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = viewport
		editor.present()
		await frames13b()
		check(editor.preset_selector.is_visible_in_tree() and editor.skill_list.item_count == 36, "Build UI shows all formal skills at " + str(viewport))
		for control: Control in [editor.save_button, editor.apply_button, editor.cancel_button, editor.template_selector, editor.trait_selector]:
			check(Rect2(Vector2.ZERO, Vector2(viewport)).encloses(control.get_global_rect()), "Build controls remain inside viewport: " + control.name)
		var locked_index: int = 0
		for index: int in editor.skill_list.item_count:
			if editor.skill_list.get_item_metadata(index) == "execute": locked_index = index
		editor.skill_list.select(locked_index)
		editor._skill_selected(locked_index)
		check(editor.equip_buttons[0].disabled and editor.skill_details.text.contains("AP"), "Locked skill has details but cannot be equipped")
		await capture("13b04-build-%dx%d" % [viewport.x, viewport.y])
		editor.tabs.current_tab = 1
		await frames13b()
		check(editor.draft.starting_deck_config.size() == 12 and editor.deck_counts.size() == 9, "Deck editor preserves twelve cards and all nine definitions")
		await capture("13b04-deck-%dx%d" % [viewport.x, viewport.y])
		editor.tabs.current_tab = 0
		await click13b(editor.cancel_button)
		check(not editor.visible, "Cancel returns without saving")
	editor.present()
	await frames13b()
	await click13b(editor.copy_button)
	check(service.list_presets().size() == 2 and editor.selected_build_id != "BUILD_1", "Actual copy button creates a distinct preset")
	editor.name_input.text = "保护配置"
	await click13b(editor.rename_button)
	check(service.get_preset(editor.selected_build_id).display_name == "保护配置", "Actual rename button persists the name")
	await click13b(editor.save_button)
	check(editor.status_label.text.contains("保存成功"), "Actual save button reports a committed preset")
	await click13b(editor.delete_button)
	check(editor.delete_dialog.visible and service.list_presets().size() == 2, "Delete dialog waits for confirmation")
	editor.delete_dialog.hide()
	editor._pending_delete_id = ""
	for index: int in 100:
		editor.close()
		editor.present()
		check(editor.visible and not editor.save_button.disabled, "Build UI open/close stress %d" % index)
	editor.close()
	editor.free()
	await frames13b()
	observations04["ui"] = {"viewports": ["1152x648", "1280x800"], "open_close": 100, "real_buttons": true}


func presets04() -> void:
	var service := Builds04.new(MetaStore.new(sandbox_path + "presets.json"))
	check(service.open(), "Preset management starts with a default")
	var first: String = service.selected_id()
	for index: int in 100:
		var id: String = service.copy_preset(first, "构筑 %d" % index)
		check(not id.is_empty() and service.select_preset(id) and service.select_preset(first), "Preset create and switch %d" % index)
		check(service.delete_preset(id, true) and service.list_presets().size() == 1, "Preset delete stress %d" % index)
	for index: int in 7: check(not service.copy_preset(first, "保存槽 %d" % index).is_empty(), "Eight presets are supported")
	check(service.copy_preset(first, "第九个").is_empty() and service.list_presets().size() == 8, "Central preset capacity rejects a ninth preset")
	var old: Dictionary = service.store.state.export_data()
	old.erase("build_data")
	old.currency.research_points = 77
	old.settings["preserved"] = "中文设置"
	old.kennel_data.character_history.DOG_A.runs = 11
	write_text13b(sandbox_path + "old-build.json", JSON.stringify(old))
	var migrated := Builds04.new(MetaStore.new(sandbox_path + "old-build.json"))
	check(migrated.open(), "Missing Build field migrates to a default preset")
	var after: Dictionary = migrated.store.state.export_data()
	for key: String in ["currency", "unlocked_content", "kennel_data", "settings", "pending_rewards", "claimed_runs"]:
		check(after[key] == old[key], "Build migration preserves " + key)
	check(migrated.open() and migrated.store.state.export_data() == after, "Repeated Build migration does not rewrite data")
	var malformed: Dictionary = migrated.get_preset(migrated.selected_id())
	malformed.starting_skill_loadouts = []
	after.build_data.presets[malformed.build_id] = malformed
	check(migrated.store.save_data(after) and migrated.open() and not migrated.validate(malformed.build_id).is_empty(), "Structurally obsolete preset is retained and marked invalid on read")
	var editor: Control = Editor04.instantiate()
	editor.builds = migrated
	root.add_child(editor)
	await frames13b()
	editor.present()
	check(editor.save_button.disabled and editor.status_label.text.contains("原数据已保留"), "Invalid preset UI explains repair and blocks apply")
	editor.restore_default()
	check(not editor.save_button.disabled and migrated.get_preset(malformed.build_id) == malformed, "Explicit restore shows a legal draft without silently overwriting the original")
	check(editor.save_draft() and migrated.validate(malformed.build_id).is_empty(), "Saving the repaired draft makes the preset legal")
	editor.free()
	var future: Dictionary = migrated.store.state.export_data()
	future.build_data.version = 99
	var bytes: String = JSON.stringify(future)
	write_text13b(sandbox_path + "future-build.json", bytes)
	var protected_service := Builds04.new(MetaStore.new(sandbox_path + "future-build.json"))
	check(not protected_service.open() and protected_service.store.read_only and FileAccess.get_file_as_string(protected_service.store.save_path) == bytes, "Future Build schema remains read-only with unchanged bytes")
	observations04["presets"] = {"create_delete": 100, "switch": 100, "capacity": 8, "migration_preserved": true, "explicit_repair": true}


func traits04() -> void:
	var service := Content04.new(MetaStore.new(sandbox_path + "content.json"))
	check(service.open() and service.unlocked_ids("traits").size() == 4 and Content04.Catalog.Traits.ids().size() == 16, "Fresh profile has four initial Traits from sixteen formal definitions")
	var saved: Dictionary = service.store.state.export_data()
	check(service.open() and service.store.state.export_data() == saved, "Content research initialization is idempotent")
	check(not service.research("traits", "guardian_instinct") and service.points() == 0, "Insufficient balance cannot research a Trait")
	saved.currency.research_points = 24
	check(service.store.save_data(saved), "Trait fixture receives isolated test funds")
	check(not service.research("traits", "blood_scent") and not service.research("traits", "missing"), "SPECIAL and unknown Traits are excluded")
	check(DirAccess.make_dir_absolute(service.store.save_path + ".tmp") == OK, "Trait fixture blocks only its own temporary save")
	check(not service.research("traits", "guardian_instinct") and service.points() == 24 and not service.unlocked_ids("traits").has("guardian_instinct"), "Trait write failure changes neither currency nor permission")
	check(DirAccess.remove_absolute(service.store.save_path + ".tmp") == OK and service.research("traits", "guardian_instinct") and service.points() == 12, "Trait retry commits fee and unlock together")
	var committed: Dictionary = service.store.state.export_data()
	for index: int in 100:
		check(not service.research("traits", "guardian_instinct") and service.store.state.export_data() == committed, "Trait duplicate confirmation rejects a second fee %d" % index)
	for index: int in 1000:
		var state := MetaState.new()
		check(state.import_data(committed) and Content04.Catalog.valid_ids("traits", state.data.unlocked_content.traits), "Trait research state legality %d" % index)
	var old: Dictionary = committed.duplicate(true)
	old.erase("content_research")
	old.unlocked_content.erase("cards")
	old.settings["legacy-content"] = true
	write_text13b(sandbox_path + "legacy-content.json", JSON.stringify(old))
	var migrated := Content04.new(MetaStore.new(sandbox_path + "legacy-content.json"))
	check(migrated.open() and migrated.unlocked_ids("traits").size() == 16, "Legacy profile retains the previously unrestricted Trait pool")
	for key: String in ["currency", "kennel_data", "skill_research", "settings", "pending_rewards", "claimed_runs"]:
		check(migrated.store.state.data[key] == old[key], "Content migration retains " + key)
	check(migrated.unlocked_ids("skills") == service.unlocked_ids("skills"), "Content migration retains exact skill permissions")
	var future: Dictionary = committed.duplicate(true)
	future.content_research.version = 99
	var bytes: String = JSON.stringify(future)
	write_text13b(sandbox_path + "future-content.json", bytes)
	var protected_service := Content04.new(MetaStore.new(sandbox_path + "future-content.json"))
	check(not protected_service.open() and protected_service.store.read_only and FileAccess.get_file_as_string(protected_service.store.save_path) == bytes, "Future Trait/Card research version remains read-only")
	var ui: Control = preload("res://scenes/skill_lab.tscn").instantiate()
	ui.research = Research03.new(service.store)
	ui.content_research = service
	root.add_child(ui)
	await frames13b()
	ui.present()
	await click13b(ui.page_buttons.traits)
	check(ui.current_kind == "traits" and ui.skill_list.item_count == 16, "Actual Trait tab shows the canonical catalog")
	for index: int in ui.skill_list.item_count:
		if ui.skill_list.get_item_metadata(index) == "tenacious": ui.skill_list.select(index); ui._select(index)
	await click13b(ui.research_button)
	check(ui.cancel_button.visible and service.points() == 12, "Trait confirmation preview does not charge")
	await capture("13b04-trait-confirm")
	await click13b(ui.research_button)
	check(service.points() == 0 and service.unlocked_ids("traits").has("tenacious"), "Actual Trait confirmation charges once and persists")
	await capture("13b04-trait-success")
	ui.free()
	await frames13b()
	observations04["traits"] = {"formal": 16, "initial": 4, "price": 12, "validation_checks": 1000, "duplicate_confirmations": 100, "shared_transaction": true}


func cards04() -> void:
	var service := Content04.new(MetaStore.new(sandbox_path + "cards.json"))
	check(service.open() and service.unlocked_ids("cards") == Content04.Catalog.Cards.ids() and service.unlocked_ids("cards").size() == 9, "All nine existing starting definitions retain baseline permissions")
	check(Content04.Catalog.COSTS.cards == 8 and not Content04.Catalog.Cards.ids().has("leash_test"), "Card research has a central price and excludes test content")
	var saved: Dictionary = service.store.state.export_data()
	saved.currency.research_points = 16
	check(service.store.save_data(saved), "Card fixture has research points")
	var before: Dictionary = service.store.state.export_data()
	for id: String in service.unlocked_ids("cards"):
		check(not service.research("cards", id) and service.store.state.export_data() == before, "Existing foundational card never charges a redundant research fee: " + id)
	check(not service.research("cards", "leash_test") and not service.research("cards", "missing") and service.points() == 16, "Test and unknown cards cannot be researched")
	for index: int in 1000:
		var state := MetaState.new()
		var candidate: Dictionary = before.duplicate(true)
		if index % 2 == 0: candidate.unlocked_content.cards.append("leash_test")
		check(state.import_data(candidate) == (index % 2 == 1), "Card research state accepts legal and rejects injected content %d" % index)
	var allowed: Array[String] = service.unlocked_ids("cards")
	var ids: Array[String] = ["strike", "strike", "strike", "dash", "dash", "dash", "first_aid", "first_aid", "first_aid", "shove", "shove", "shove"]
	var deck := Deck04.new()
	check(deck.configure_initial(ids, allowed) and deck.validate().is_empty() and deck.card_definition_ids.size() == 12, "Explicit Build initialization accepts a different legal twelve-card deck")
	ids[0] = "leash_test"
	allowed.clear()
	check(deck.validate().is_empty() and deck.initial_card_ids[0] == "strike", "Caller arrays cannot mutate the stored starting deck or permissions")
	check(not deck.configure_initial(Content04.Catalog.Cards.Catalog.initial_deck_ids(), service.unlocked_ids("cards")), "Starting deck snapshot cannot be reset after initialization")
	check(not deck.add_card("strike") and deck.add_card("heavy_bite") and deck.validate().is_empty() and deck.card_definition_ids.size() == 13 and deck.cards_acquired == ["heavy_bite"], "Card reward preserves copy limits and initial-plus-acquired conservation")
	deck.card_definition_ids.append("mend")
	check(not deck.validate().is_empty(), "Unknown card injection fails Run deck validation")
	var excessive: Array[String] = ["strike", "strike", "strike", "strike", "dash", "dash", "dash", "first_aid", "first_aid", "first_aid", "shove", "shove"]
	check(not Deck04.new().configure_initial(excessive, service.unlocked_ids("cards")), "Starting deck rejects a fourth copy")
	var ui: Control = preload("res://scenes/skill_lab.tscn").instantiate()
	ui.research = Research03.new(service.store)
	ui.content_research = service
	root.add_child(ui)
	await frames13b()
	for viewport: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = viewport
		ui.present()
		await click13b(ui.page_buttons.cards)
		check(ui.current_kind == "cards" and ui.skill_list.item_count == 9 and ui.research_button.disabled and ui.status_label.text.contains("基础内容"), "Card page explains baseline permissions without a fabricated research target")
		check(root.get_visible_rect().encloses(ui.back_button.get_global_rect()) and root.get_visible_rect().encloses(ui.details.get_global_rect()), "Research pages fit " + str(viewport))
		await capture("13b04-card-page-%dx%d" % [viewport.x, viewport.y])
	ui.free()
	await frames13b()
	observations04["cards"] = {"formal": 9, "initial": 9, "research_targets": 0, "future_price": 8, "validation_checks": 1000, "starting_size": 12, "max_copies": 3, "custom_deck": true}


func create04(name: String, path: String = "") -> void:
	if is_instance_valid(run_screen): run_screen.shutdown(); run_screen.free()
	run_screen = Scene04.instantiate()
	run_screen.meta_save_path = path if not path.is_empty() else sandbox_path + name + ".json"
	root.add_child(run_screen)
	current_scene = run_screen
	await frames13b()


func integration04() -> void:
	await create04("integration")
	var screen: Variant = run_screen
	check(screen.builds.list_presets().size() == 1 and screen.content_research.unlocked_ids("traits").size() == 4, "Formal entry initializes Build and unified permissions")
	for viewport: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = viewport
		await frames13b()
		check(root.get_visible_rect().encloses(screen.setup_ui.start_button.get_global_rect()) and root.get_visible_rect().encloses(screen.build_selector.get_global_rect()), "Formal start and preset selection fit " + str(viewport))
		await capture("13b04-formal-setup-%dx%d" % [viewport.x, viewport.y])
		await click13b(screen.kennel_button)
		check(screen.kennel_ui.build_button.visible and not screen.kennel_ui.build_button.disabled, "Owned kennel character exposes Build editing")
		await click13b(screen.kennel_ui.build_button)
		check(screen.build_editor.visible and not screen.kennel_ui.visible, "Actual kennel button opens Build editor")
		await click13b(screen.build_editor.cancel_button)
	seed(123456)
	var expected: int = randi()
	seed(123456)
	var saved: Dictionary = screen.meta.store.state.export_data()
	for index: int in 100:
		screen.open_build_editor()
		screen.build_editor.close()
	check(randi() == expected and screen.meta.store.state.export_data() == saved, "Build UI visits consume no global RNG and do not save temporary drafts")
	check(screen.start_run(42, screen.setup_ui.get_members()), "Formal default Build starts an actual Run")
	var access: Dictionary = screen.run_state.content_snapshot()
	check(access.skills.size() == 12 and access.traits.size() == 4 and access.cards.size() == 9 and access.characters == ["DOG_A", "DOG_B"] and access.build.build_id == screen.builds.selected_id(), "Run freezes all five permission and Build components")
	var modified: Dictionary = screen.run_state.content_snapshot()
	modified.skills.clear()
	modified.build.starting_skill_loadouts[0][0] = "execute"
	check(screen.run_state.content_snapshot() == access and not screen.run_state.set_content_snapshot(access), "Run snapshot getter is a deep copy and cannot be replaced")
	var generator := Generator03.new()
	for index: int in 100:
		var first: Dictionary = generator.generate(screen.run_state, index, "test-node", 0)
		var second: Dictionary = generator.generate(screen.run_state, index, "test-node", 0)
		check(first == second and first.candidates.size() == 3 and first.candidates.all(func(row: Dictionary) -> bool: return access.traits.has(row.trait_id) and row.active_skill_ids.all(func(id: String) -> bool: return access.skills.has(id))), "Direct recruiter respects fixed permission snapshots and determinism %d" % index)
	var trait_model := TraitReward04.new(screen.run_state)
	var card_model := CardReward04.new(screen.run_state)
	check(trait_model.candidate_pool.size() == 4 and card_model.candidate_pool.size() == 9, "Formal reward models filter candidates before using original planners")
	var funded: Dictionary = screen.meta.store.state.export_data()
	funded.currency.research_points = 24
	check(screen.meta.store.save_data(funded) and screen.content_research.research("traits", "guardian_instinct") and screen.content_research.research("skills", "execute"), "Separate Meta research can add new content while an old Run exists")
	check(screen.run_state.content_snapshot() == access, "Meta research cannot change current Run permissions or selected Build")
	check(screen.select_route_node("L0_N1"), "Formal Build chooses the original first battle")
	await wait13b(func() -> bool: return screen.battle != null and not screen.battle.presentation_busy(), "Formal Battle finishes initialization")
	check(screen.battle.player_units[0].loadout.active_skill_ids == access.build.starting_skill_loadouts[0], "Actual Battle actor uses the selected preset skills")
	check(screen.battle.deck.hand.size() + screen.battle.deck.draw_pile.size() + screen.battle.deck.discard_pile.size() == 12, "Actual Battle creates exactly twelve physical card instances")
	await capture("13b04-default-real-battle")
	check(screen.request_abandon() and screen.confirm_abandon(), "Original abandon flow safely releases the Battle")
	check(screen.restart_same_seed(), "Completed Run returns to Build selection")
	check(screen.start_run(42, screen.setup_ui.get_members()) and screen.run_state.trait_pool_snapshot().has("guardian_instinct") and screen.run_state.skill_pool_snapshot().has("execute"), "Next Run reads the latest permanent permissions")
	check(screen.request_abandon() and screen.confirm_abandon(), "Prepared second Run can abandon without a Battle")
	observations04["integration"] = {"five_snapshots": true, "deterministic_recruit_seeds": 100, "latest_next_run": true, "actual_battle_loadout": true, "physical_cards": 12}


func visit04(id: String) -> void:
	var screen: Variant = run_screen
	check(screen.select_route_node(id), "Actual Run selects " + id)
	if screen.ration_model.pending():
		for member_id: String in screen.run_state.active_party_member_ids.slice(0, screen.run_state.supply.food): screen.select_ration_member(member_id)
		check(screen.confirm_rations(), "Original ration confirmation remains legal")
	await wait13b(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Route animation drains before next action")
	if screen.battle != null:
		screen.battle.enemy_turn_delay = 60.0
		await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Actual Build Battle initializes")


func role04(name: String, skills: Array, deck: Array = []) -> Dictionary:
	await create04("role-" + name)
	var screen: Variant = run_screen
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.display_name = name
	preset.starting_skill_loadouts[0] = skills.duplicate()
	if name == "保护构筑": preset.selected_character_template_ids[1] = preset.selected_character_template_ids[0]
	if not deck.is_empty(): preset.starting_deck_config = deck.duplicate()
	check(not screen.builds.save_preset(preset).is_empty(), "Custom Build saves through MetaStore: " + name)
	screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()), "Custom Build starts a formal Run: " + name)
	await visit04("L0_N1")
	var engine: Variant = screen.battle
	var actor: Variant = engine.player_units[0]
	var ally: Variant = engine.player_units[1]
	var enemy: Variant = engine.enemy_units[0]
	check(actor.loadout.active_skill_ids == skills and engine.deck.total_cards == 12 and engine.deck.validate_deck_integrity(), "Actual Battle uses Build and valid physical deck: " + name)
	check(engine.player_units[1].loadout.active_skill_ids == preset.starting_skill_loadouts[1] and actor.build_slot_id != engine.player_units[1].build_slot_id, "Actual same-template actors retain independent slot identities and loadouts")
	var helper := Members13B.new()
	helper.suite = self
	helper.force_turn(engine, actor)
	await wait13b(func() -> bool: return not engine.presentation_busy(), "Controlled action starts on the actual Run actor")
	var origin: Vector2i = actor.hex_coordinate
	var adjacent: Array = engine.grid.get_movement_range(origin, 1)
	if not adjacent.is_empty(): engine._move_actor(ally, adjacent[0])
	ally.hp = maxi(1, ally.max_hp - 5)
	ally.stress = 4
	if name == "控制构筑":
		var destination: Vector2i = Vector2i(-999, -999)
		for tile: Vector2i in engine.grid.get_movement_range(origin, 3):
			if engine.grid.hex_distance(origin, tile) == 2: destination = tile; break
		if destination != Vector2i(-999, -999): engine._move_actor(enemy, destination)
	engine._resolve_battlefield_change()
	await wait13b(func() -> bool: return not engine.presentation_busy(), "Controlled positions are ready")
	var effects_seen: Array[String] = []
	for id: String in skills.slice(0, 2):
		var definition: Resource = Skills03.get_skill(id)
		var target: Variant = enemy if name == "控制构筑" else ally
		var hp_before: int = target.hp
		var stress_before: int = ally.stress
		var hex_before: Vector2i = target.hex_coordinate
		var ap_before: int = actor.ap
		engine.select_skill(definition)
		var success: bool = engine.play_selected_skill(target.hex_coordinate)
		check(success and actor.ap == ap_before - definition.ap_cost and actor.skill_cooldowns.get(id, 0) == definition.cooldown, "Actual configured skill uses original AP/CD: " + id)
		await wait13b(func() -> bool: return not engine.presentation_busy(), "Actual skill presentation completes: " + id)
		if id == "bodyguard": check(ally.statuses.has("guard"), "Protection Build applies the original guard status"); effects_seen.append("guard")
		if id == "gravity_grip": check(target.hex_coordinate != hex_before and target.hp < hp_before, "Control Build performs original damage and forced movement"); effects_seen.append("pull")
		if id == "mark_prey": check(target.statuses.has("vulnerable"), "Control Build applies original Vulnerable"); effects_seen.append("vulnerable")
		if id == "mend": check(ally.hp > hp_before, "Support Build performs actual healing"); effects_seen.append("healing")
		if id == "calm_rally": check(ally.stress < stress_before, "Support Build removes actual stress"); effects_seen.append("calm")
		if name == "保护构筑": break
	var physical: Array = engine.deck.hand + engine.deck.draw_pile + engine.deck.discard_pile
	var physical_ids: Array = physical.map(func(card: RefCounted) -> int: return card.instance_id)
	var unique_ids: Dictionary = {}
	for id: int in physical_ids: unique_ids[id] = true
	var actual_definitions: Array = physical.map(func(card: RefCounted) -> String: return card.data.id)
	actual_definitions.sort()
	var expected_definitions: Array = preset.starting_deck_config.duplicate()
	expected_definitions.sort()
	check(actual_definitions == expected_definitions, "Actual physical CardInstances use exactly the preset definition multiset")
	check(unique_ids.size() == 12 and engine.deck.total_cards == 12, "Configured skills preserve all twelve distinct physical card identities")
	engine.deck.discard_hand()
	engine.deck.draw_cards(12)
	check(engine.deck.validate_deck_integrity() and engine.deck.hand.size() + engine.deck.draw_pile.size() + engine.deck.discard_pile.size() == 12, "Custom deck draw/discard/reshuffle preserves physical conservation")
	await wait13b(func() -> bool: return not engine.presentation_busy(), "Deck presentation drains")
	await capture("13b04-real-" + {"保护构筑": "protection", "控制构筑": "control", "支援构筑": "support"}[name])
	var record: Dictionary = {"skills": actor.loadout.active_skill_ids.duplicate(), "starting_deck": actual_definitions, "effects": effects_seen, "physical_cards": 12}
	check(screen.request_abandon() and screen.confirm_abandon(), "Role Run exits through original abandon flow")
	return record


func actual04() -> void:
	var runs: Dictionary = {}
	await create04("run-a")
	var screen: Variant = run_screen
	check(screen.start_run(42, screen.setup_ui.get_members()), "Run A default Build starts")
	await visit04("L0_N1")
	await clear_battle13b()
	check(screen.run_state.completed_battles.size() == 1, "Run A completes an actual Battle")
	runs.A = {"default": true, "completed_battles": 1}
	check(screen.request_abandon() and screen.confirm_abandon(), "Run A finishes through original summary")
	runs.B = await role04("保护构筑", ["bodyguard", "brace", ""])
	var custom_deck: Array = ["strike", "strike", "strike", "dash", "dash", "dash", "first_aid", "first_aid", "first_aid", "shove", "shove", "shove"]
	runs.C = await role04("控制构筑", ["gravity_grip", "mark_prey", ""], custom_deck)
	runs.D = await role04("支援构筑", ["mend", "calm_rally", ""])
	runs.F = {"different_skills": runs.B.skills != runs.C.skills, "different_decks": runs.B.starting_deck != runs.C.starting_deck}
	check(runs.F.different_skills and runs.F.different_decks, "Run F has different actual skills and physical deck definitions across presets")
	await create04("run-e")
	screen = run_screen
	var funded: Dictionary = screen.meta.store.state.export_data()
	funded.currency.research_points = 24
	check(screen.meta.store.save_data(funded) and screen.content_research.research("skills", "execute"), "Run E researches an actual locked skill")
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts[0] = ["execute", "mend", ""]
	check(not screen.builds.save_preset(preset).is_empty(), "Run E saves a Build using the new skill")
	var path: String = screen.meta.store.save_path
	await create04("run-e-reopened", path)
	screen = run_screen
	check(screen.start_run(42, screen.setup_ui.get_members()), "Run E recreated game starts the persisted preset")
	await visit04("L0_N1")
	check(screen.battle.player_units[0].loadout.active_skill_ids == ["execute", "mend", ""], "Run E actual Battle uses the persisted researched skill")
	await capture("13b04-restarted-build-battle")
	runs.E = {"persisted_skill": "execute", "actual_battle": true}
	check(screen.request_abandon() and screen.confirm_abandon(), "Run E exits safely")
	check(screen.restart_same_seed(), "Run G returns to Setup")
	var invalid: Dictionary = screen.meta.store.state.export_data()
	invalid.build_data.presets[screen.builds.selected_id()].starting_skill_loadouts[0][0] = "ground_slam_test"
	check(screen.meta.store.save_data(invalid) and not screen.prepare_run(42, screen.setup_ui.get_members()) and screen.battle == null and not screen.validation_error.is_empty(), "Run G business layer rejects injected illegal preset before Battle")
	await capture("13b04-illegal-preset")
	runs.G = {"business_rejected": true, "battle_created": false}
	await create04("run-h")
	screen = run_screen
	var route_seed: int = -1
	var route_path: Array[String] = []
	for candidate_seed: int in 100:
		var candidate_state := State03.new(candidate_seed)
		if not candidate_state.initialize_route_graph().is_empty(): continue
		for initial_id: String in candidate_state.route_graph.layers[0]:
			route_path = path04(candidate_state.route_graph, initial_id)
			if not route_path.is_empty(): break
		if not route_path.is_empty(): route_seed = candidate_seed; break
	check(route_seed >= 0 and route_path.size() == 8, "Run H uses a real generated connected path through recruit, Trait and Card rooms")
	if route_path.is_empty(): return
	check(screen.start_run(route_seed, screen.setup_ui.get_members()), "Run H starts the real reward loop")
	for floor_index: int in 8:
		await visit04(route_path[floor_index])
		if screen.battle != null:
			check(screen.battle.debug_clear_battle(), "Controlled Run H Battle completes")
			await wait13b(func() -> bool: return screen.battle == null, "Run H releases Battle before reward")
			if screen.run_state.has_skill_reward():
				var recipient: String = screen.run_state.living_members()[0].run_member_id
				check(screen.select_reward_member(recipient), "Run H selects a real skill reward recipient")
				var plan: Dictionary = screen.reward_model.get_offer(recipient)
				check(plan.ids.all(func(id: String) -> bool: return screen.run_state.skill_pool_snapshot().has(id)), "Actual Build Run skill reward respects the fixed permission pool")
				var selected: int = screen.choose_reward_skill(plan.ids[0])
				if selected == screen.reward_model.SelectionResult.NEEDS_REPLACEMENT: check(screen.confirm_reward_replacement(2), "Existing skill replacement accepts authorized reward")
				check(screen.advance_room(), "Actual skill reward returns to route")
		elif floor_index in [1, 3]:
			var plan: Dictionary = screen.recruitment_model.get_offer()
			check(plan.candidates.all(func(row: Dictionary) -> bool: return screen.run_state.trait_pool_snapshot().has(row.trait_id)), "Actual Run recruit Traits respect fixed permissions")
			if floor_index == 1:
				check(screen.select_recruit_candidate(plan.candidates[0].candidate_id) and screen.confirm_recruitment(), "Actual Build Run accepts an authorized generated recruit")
			else: check(screen.skip_recruitment(), "Run H keeps original recruitment skip flow")
			check(screen.finish_utility_node(), "Recruitment completion syncs ownership and returns to route")
		elif floor_index == 5:
			check(screen.select_trait_reward_member("RUN_DOG_1"), "Actual Trait room selects its recipient")
			var plan: Dictionary = screen.trait_reward_model.get_offer("RUN_DOG_1")
			check(not plan.ids.is_empty() and plan.ids.all(func(id: String) -> bool: return screen.run_state.trait_pool_snapshot().has(id)), "Actual Trait reward offers only authorized content")
			var selected: int = screen.choose_reward_trait(plan.ids[0])
			if selected == TraitReward04.SelectionResult.NEEDS_REPLACEMENT: check(screen.confirm_trait_replacement(), "Original Trait replacement respects existing slot")
			check(screen.trait_reward_model.resolved and screen.finish_utility_node(), "Actual Trait reward completes through the original flow")
		else:
			var plan: Dictionary = screen.card_reward_model.get_offer()
			if not plan.get("ids", []).is_empty(): check(screen.choose_reward_card(plan.ids[0]), "Actual Card reward grants an authorized card")
			else: check(screen.skip_card_reward(), "Original empty Card offer may skip")
			check(screen.finish_utility_node(), "Card room returns to route")
	check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.completed_battles.size() == 4, "Run H completes four actual controlled battles and reaches victory")
	var token: String = screen.meta_run_token
	var reward: int = screen.meta.reward(token).research_points
	check(screen.claim_meta_reward(token) and screen.content_research.research("traits", "guardian_instinct"), "Actual Run Research reward funds a permanent Trait")
	check(not screen.content_research.research("cards", "strike"), "Foundational Card stays available without a duplicate purchase")
	check(screen.restart_same_seed(), "Run H returns to Setup after research")
	preset = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_trait_config[0] = "guardian_instinct"
	check(not screen.builds.save_preset(preset).is_empty(), "Run H saves the newly researched starting Trait")
	screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()), "Run H starts the next adventure with updated Build")
	await visit04("L0_N1")
	check(screen.battle.player_units[0].loadout.trait_id == "guardian_instinct", "Next actual Battle carries the researched Trait in the existing slot")
	await capture("13b04-run-reward-to-trait")
	check(screen.request_abandon() and screen.confirm_abandon(), "Next Run closes safely")
	runs.H = {"victory": true, "battles": 4, "seed": route_seed, "path": route_path, "research_reward": reward, "trait_researched": "guardian_instinct", "card_research_targets": 0}
	observations04["runs"] = runs


func path04(graph: RefCounted, id: String) -> Array[String]:
	var node: RefCounted = graph.get_node(id)
	var required: Dictionary = {1: Room13B.NodeType.RECRUIT, 3: Room13B.NodeType.RECRUIT, 5: Room13B.NodeType.TRAIT_REWARD, 6: Room13B.NodeType.CARD_REWARD}
	if required.has(node.layer_index) and node.node_type != required[node.layer_index]: return []
	if node.layer_index == 7: return [id]
	for next_id: String in node.next_node_ids:
		var rest: Array[String] = path04(graph, next_id)
		if not rest.is_empty():
			var result: Array[String] = [id]
			result.append_array(rest)
			return result
	return []


func lifecycle04() -> void:
	await create04("lifecycle")
	var screen: Variant = run_screen
	var ended_battles: Array[WeakRef] = []
	var ended_states: Array[WeakRef] = []
	for index: int in 50:
		check(screen.start_run(42, screen.setup_ui.get_members()), "Lifecycle Run starts %d" % index)
		await visit04("L0_N1")
		ended_battles.append(weakref(screen.battle))
		ended_states.append(weakref(screen.run_state))
		check(screen.request_abandon() and screen.confirm_abandon() and screen.restart_same_seed(), "Original abandon/restart releases Build Battle and Run %d" % index)
		await frames13b()
		check(not is_instance_valid(ended_battles[-1].get_ref()) and not is_instance_valid(ended_states[-1].get_ref()), "No old Battle or Run is retained %d" % index)
	check(ended_battles.all(func(item: WeakRef) -> bool: return item.get_ref() == null) and ended_states.all(func(item: WeakRef) -> bool: return item.get_ref() == null), "All fifty Battle and Run weak references release")
	observations04["lifecycle"] = {"run_restarts": 50, "battle_created": 50, "battle_released": 50, "old_run_released": 50}


func restart04() -> void:
	var path: String = sandbox_path + "restart04.json"
	var research := Content04.new(MetaStore.new(path))
	var builds := Builds04.new(research.store)
	check(research.open() and builds.open(), "Independent restart fixture initializes")
	var funded: Dictionary = research.store.state.export_data()
	funded.currency.research_points = 36
	check(research.store.save_data(funded), "Independent restart fixture funds exact transactions")
	for mode: String in ["before", "after", "replay"]:
		var output_path: String = sandbox_path + mode + "-restart.json"
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", sandbox_path + mode + "-restart.log", "--script", "res://tests/stage13b04_restart_probe.gd", "--", "--save-path=" + path, "--mode=" + mode, "--output=" + output_path])
		var output: Array = []
		var code: int = OS.execute(OS.get_executable_path(), args, output, true)
		var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_path)) if FileAccess.file_exists(output_path) else null
		var terminated: bool = result is Dictionary and not OS.is_process_running(int(result.get("pid", -1))) and not FileAccess.file_exists(output_path + ".normal-exit")
		check(result is Dictionary and result.get("passed", false) and terminated and (code == 0 if mode == "replay" else result.kill_requested), "Independent process validates Build/research crash boundary " + mode)
		check(research.open() and builds.open() and research.points() == (36 if mode == "before" else 24) and research.unlocked_ids("traits").has("guardian_instinct") == (mode != "before"), "Independent restart preserves atomic permission and fee " + mode)
		if mode == "replay": check(result.actual_restarted_battle and builds.get_preset(builds.selected_id()).display_name == "重启构筑", "Independent restarted game actually enters Battle with saved Build")
	observations04["restart"] = {"independent_processes": 3, "before_commit": true, "after_commit": true, "duplicate_after_restart": true, "restarted_actual_battle": true}
