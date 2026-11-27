extends RefCounted


static func present(screen: Node) -> void:
	var state: RefCounted = screen.run_state
	for control: Control in [screen.setup_ui, screen.result_ui, screen.route_ui, screen.reward_ui, screen.node_ui,
		screen.recruitment_ui, screen.ration_ui, screen.event_ui, screen.shop_ui, screen.battle_frame,
		screen.chapter_ui, screen.result_label, screen.reward_background]: control.hide()
	screen.abandon_button.show()
	if screen._is_finished(): screen._show_summary(); return
	match state.run_phase:
		state.RunPhase.IN_BATTLE:
			screen.battle_frame.show()
			screen.run_header.text = "第 %d 章 · 已恢复战斗 · 食物 %d · 货币 %d" % [state.campaign.current_chapter, state.supply.food, state.supply.currency]
			if state.is_rescue_node(state.route_graph.get_node(state.current_node_id)): screen.run_header.text = "已恢复救援：击败全部守卫；被困者尚未入队。"
		state.RunPhase.ROUTE_SELECTION:
			screen._show_route_selection()
			if screen.ration_model.pending():
				screen._pending_route_selection = screen.route_ui.capture_selection(screen.ration_model.node_id)
				screen.ration_ui.show_rations(state, screen.ration_model)
		state.RunPhase.SKILL_REWARD:
			screen._show_reward()
		state.RunPhase.CARD_REWARD:
			screen.node_ui.show()
			if screen.card_reward_model.resolved: screen.node_ui.show_change("本房间卡牌选择已记录，可继续探索。")
			else: screen.node_ui.show_card_offer(screen.card_reward_model.get_offer(), state.run_deck_state)
		state.RunPhase.TRAIT_REWARD:
			screen.node_ui.show()
			if screen.trait_reward_model.resolved: screen.node_ui.show_trait_change(screen.trait_reward_model.last_change)
			elif not screen.trait_reward_model.pending_trait_id.is_empty(): screen.node_ui.show_trait_confirmation(screen.trait_reward_model.get_recipient(), screen.trait_reward_model.pending_trait_id)
			else: screen._show_trait_reward()
		state.RunPhase.RECRUITMENT:
			screen.recruitment_ui.opportunity_context = preload("res://run/recruitment_opportunity_model.gd").context(state)
			screen.recruitment_ui.show()
			var model: RefCounted = screen.recruitment_model
			if model.resolved: screen.recruitment_ui.show_recruit_change(model.last_change)
			elif model.pending_candidate_id.is_empty(): screen.recruitment_ui.show_offer(model.get_offer(), state.living_members().size(), model.replacement_enabled())
			else:
				var candidate: Dictionary = model._candidate(model.pending_candidate_id)
				if not model.pending_dismissed_member_id.is_empty(): screen.recruitment_ui.show_replacement(candidate, model._active_member(model.pending_dismissed_member_id))
				elif not state.has_recruit_capacity(): screen.recruitment_ui.show_dismissal_selection(candidate, state.living_members())
				else: screen.recruitment_ui.show_pending(candidate)
		state.RunPhase.REST_NODE:
			var node: RefCounted = state.route_graph.get_node(state.current_node_id)
			match node.node_type:
				state.RouteNode.NodeType.EVENT:
					screen.event_ui.show()
					screen._show_event()
				state.RouteNode.NodeType.SHOP:
					screen.shop_ui.show()
					if not screen.shop_model.pending.is_empty(): screen.shop_ui.show_purchase_confirmation(screen.shop_model.pending)
					else: screen._show_shop()
				_:
					screen.node_ui.show()
					if screen.rest_model.resolved: screen.node_ui.show_rest_change(screen.rest_model.last_change)
					else: screen._show_rest_node()
		state.CampaignPhase.CHAPTER_CLEAR, state.CampaignPhase.SECRET_CHOICE: screen._show_chapter_clear()
