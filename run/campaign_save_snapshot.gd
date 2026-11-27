extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")
const State = preload("res://run/run_state.gd")
const Chapter = preload("res://run/chapter_state.gd")
const RUN_SAVE_VERSION: int = 6
const CAMPAIGN_SCHEMA_VERSION: int = 1


static func capture_run(state: State) -> Dictionary:
	var chapters: Dictionary = {}
	for index: int in state.campaign.chapters:
		var chapter: RefCounted = state.campaign.chapters[index]
		var nodes: Dictionary = {}
		for id: String in chapter.graph.nodes: nodes[id] = Fields.capture(chapter.graph.nodes[id], Fields.NODE)
		chapters[str(index)] = {"state": Fields.capture(chapter, Fields.CHAPTER),
			"graph": {"state": Fields.capture(chapter.graph, Fields.GRAPH), "nodes": nodes}}
	var members: Array = []
	for member: RefCounted in state.party_members: members.append(Fields.capture(member, Fields.MEMBER))
	return {"state": Fields.capture(state, Fields.RUN), "members": members,
		"supply": Fields.capture(state.supply, Fields.SUPPLY), "deck": Fields.capture(state.run_deck_state, Fields.DECK),
		"campaign": {"state": Fields.capture(state.campaign, Fields.CAMPAIGN), "chapters": chapters}}


static func restore_run_unchecked(data: Dictionary) -> State:
	# The validator must approve all shapes and typed arrays before this constructor path.
	var state := State.new(data.state.run_seed, data.state.run_id, data.state._reward_offer_mode, data.state.route_profile)
	Fields.apply(state, data.state)
	Fields.apply(state.supply, data.supply)
	Fields.apply(state.run_deck_state, data.deck)
	for row: Dictionary in data.members:
		var member := State.Member.new()
		Fields.apply(member, row)
		state.party_members.append(member)
	state.campaign = State.Campaign.new(data.state.run_seed)
	Fields.apply(state.campaign, data.campaign.state)
	for index: String in data.campaign.chapters:
		var row: Dictionary = data.campaign.chapters[index]
		var chapter := Chapter.new()
		Fields.apply(chapter, row.state)
		chapter.graph = State.RouteGraph.new()
		Fields.apply(chapter.graph, row.graph.state)
		for id: String in row.graph.nodes:
			var node := State.RouteNode.new()
			Fields.apply(node, row.graph.nodes[id])
			chapter.graph.nodes[id] = node
		state.campaign.chapters[int(index)] = chapter
	state.route_graph = state.campaign.current().graph
	state.campaign.integration_adventure = preload("res://content_integration/adventure_routes.gd").enabled(state.route_graph)
	return state


static func capture_controller(controller: Node, battle_snapshot: Dictionary = {}) -> Dictionary:
	var models: Dictionary = {}
	for name: String in Fields.MODELS: models[name] = Fields.capture(controller.get(name), Fields.MODELS[name])
	return {"run_save_version": RUN_SAVE_VERSION, "campaign_schema_version": CAMPAIGN_SCHEMA_VERSION,
		"campaign_id": controller.meta_run_token, "run": capture_run(controller.run_state),
		"controller": Fields.capture(controller, Fields.CONTROLLER), "models": models, "battle": battle_snapshot.duplicate(true)}
