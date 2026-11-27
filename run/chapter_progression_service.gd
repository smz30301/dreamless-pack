extends RefCounted

const Config = preload("res://run/chapter_config.gd")


static func complete_chapter(state: Variant) -> bool:
	if state == null or state.campaign == null or state.run_phase != state.RunPhase.BATTLE_RESULT: return false
	var campaign: Variant = state.campaign
	var chapter: Variant = campaign.current()
	if chapter == null or chapter.status == "CLEARED" or campaign.completed_chapters.has(campaign.current_chapter): return false
	if chapter.boss_result.get("result_type") != "VICTORY" or not chapter.boss_result.get("defeated", false): return false
	if state.route_graph != chapter.graph or not state.current_node_id.is_empty() or state.completed_node_ids.size() != Config.floors(campaign.current_chapter).size(): return false
	if state.living_members().is_empty() or not state.transition_to(state.CampaignPhase.CHAPTER_CLEAR): return false
	chapter.status = "CLEARED"
	campaign.completed_chapters.append(campaign.current_chapter)
	if campaign.current_chapter == Config.STANDARD_CHAPTERS: campaign.campaign_completed = true
	if campaign.current_chapter == Config.SECRET_CHAPTER: campaign.secret_chapter_completed = true
	var battles: Array = state.completed_battles.filter(func(row: Dictionary) -> bool: return row.get("chapter_index", 0) == campaign.current_chapter)
	chapter.clear_record = {"chapter_index": campaign.current_chapter, "route": chapter.graph.visited_node_ids.duplicate(),
		"entry_snapshot": chapter.entry_snapshot.duplicate(true),
		"battle_count": battles.size(), "elite_count": battles.filter(func(row: Dictionary) -> bool: return row.get("room_type", -1) == Config.Room.NodeType.ELITE_BATTLE).size(),
		"boss_result": chapter.boss_result.duplicate(true), "party_members": state.party_member_history,
		"supply_state": state.supply.export_data(), "run_deck_state": state.run_deck_state.export_data()}
	return true


static func continue_chapter(state: Variant) -> bool:
	if not _cleared(state) or state.campaign.current_chapter not in [1, 2]: return false
	return _advance(state, state.campaign.current_chapter + 1)


static func offer_secret(state: Variant) -> bool:
	return _cleared(state) and state.campaign.secret_eligible() and state.transition_to(state.CampaignPhase.SECRET_CHOICE)


static func enter_secret(state: Variant) -> bool:
	if state == null or state.campaign == null or state.run_phase != state.CampaignPhase.SECRET_CHOICE or not state.campaign.secret_eligible(): return false
	return _advance(state, Config.SECRET_CHAPTER)


static func finish(state: Variant) -> bool:
	if state == null or state.campaign == null or state.run_phase not in [state.CampaignPhase.CHAPTER_CLEAR, state.CampaignPhase.SECRET_CHOICE]: return false
	var campaign: Variant = state.campaign
	if campaign.current_chapter not in [3, 4] or not campaign.completed_chapters.has(campaign.current_chapter): return false
	if not state.transition_to(state.RunPhase.RUN_VICTORY): return false
	campaign.final_ending = "SECRET_VICTORY" if campaign.secret_chapter_completed else "STANDARD_VICTORY"
	return true


static func _cleared(state: Variant) -> bool:
	return state != null and state.campaign != null and state.run_phase == state.CampaignPhase.CHAPTER_CLEAR and state.campaign.current().status == "CLEARED" and not state.living_members().is_empty()


static func _advance(state: Variant, index: int) -> bool:
	if state.living_members().is_empty() or not state.can_transition_to(state.CampaignPhase.CHAPTER_TRANSITION): return false
	var next: Variant = state.campaign.generate_chapter(index)
	if next == null or not next.graph.visited_node_ids.is_empty(): return false
	if not state.transition_to(state.CampaignPhase.CHAPTER_TRANSITION): return false
	state.campaign.current_chapter = index
	next.entry_snapshot = {"party_members": state.party_member_history, "supply_state": state.supply.export_data(), "run_deck_state": state.run_deck_state.export_data()}
	state.campaign.secret_entered = index == Config.SECRET_CHAPTER
	state.route_graph = next.graph
	# Chapter transition and the first room of each chapter are free; only in-map moves consume rations.
	return state.transition_to(state.RunPhase.ROUTE_SELECTION)
