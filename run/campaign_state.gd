extends RefCounted

const Chapter = preload("res://run/chapter_state.gd")
const Config = preload("res://run/chapter_config.gd")
const Seeds = preload("res://run/run_seed.gd")
const Generator = preload("res://run/run_route_graph_generator.gd")
const Profile = preload("res://run/run_route_profile.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
var run_seed: int = 0
var current_chapter: int = 1
var chapters: Dictionary = {}
var completed_chapters: Array[int] = []
var elite_results: Dictionary = {}
var clues: Dictionary = {}
var secret_entered: bool = false
var campaign_completed: bool = false
var secret_chapter_completed: bool = false
var final_ending: String = "IN_PROGRESS"
var integration_adventure: bool = false


func _init(seed_value: int = 0, integrated: bool = false) -> void:
	run_seed = seed_value
	integration_adventure = integrated


func generate_chapter(index: int) -> Chapter:
	if not Config.valid_chapter(index): return null
	if chapters.has(index): return chapters[index]
	var chapter := Chapter.new()
	chapter.chapter_index = index
	chapter.chapter_seed = Seeds.chapter_seed(run_seed, index)
	var previous_layouts: Array = []
	var previous_events: Array[String] = []
	for previous_index: int in range(1,index):
		if not chapters.has(previous_index): continue
		if integration_adventure:
			for node: RefCounted in chapters[previous_index].graph.nodes.values():
				if node.preview_data.has("adventure_event_id"): previous_events.append(node.preview_data.adventure_event_id)
		for id: String in chapters[previous_index].graph.visited_node_ids:
			var node: RefCounted = chapters[previous_index].graph.get_node(id)
			if Config.is_battle(node.node_type): previous_layouts.append(node.preview_data.battlefield_id)
	chapter.graph = Generator.generate(run_seed, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_CAMPAIGN_V4,
		index, previous_layouts, integration_adventure, previous_events)
	if not chapter.graph.validate().is_empty(): return null
	chapters[index] = chapter
	return chapter


func current() -> Chapter:
	return chapters.get(current_chapter) as Chapter


func secret_eligible() -> bool:
	return current_chapter == 3 and completed_chapters == [1, 2, 3] and clues.size() >= Config.SECRET_CLUES_REQUIRED and not secret_entered


func all_rooms() -> Dictionary:
	var rooms: Dictionary = {}
	for index: int in chapters:
		var chapter: Chapter = chapters[index]
		for id: String in chapter.graph.nodes: rooms[id] = chapter.graph.get_node(id).export_data()
	return rooms


func visited_ids(completed_only: bool = false) -> Array[String]:
	var ids: Array[String] = []
	for index: int in range(1, current_chapter + 1):
		if chapters.has(index):
			ids.append_array(chapters[index].graph.completed_node_ids if completed_only else chapters[index].graph.visited_node_ids)
	return ids


func export_data() -> Dictionary:
	var exported: Dictionary = {}
	for index: int in chapters: exported[str(index)] = chapters[index].export_data()
	return {"version": 1, "run_seed": run_seed, "current_chapter": current_chapter,
		"chapters": exported, "completed_chapters": completed_chapters.duplicate(), "elite_results": elite_results.duplicate(true),
		"secret_clue_count": clues.size(), "clues": clues.duplicate(true), "secret_eligible": secret_eligible(),
		"secret_entered": secret_entered, "campaign_completed": campaign_completed,
		"secret_chapter_completed": secret_chapter_completed, "final_ending": final_ending}
