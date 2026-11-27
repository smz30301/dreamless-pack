extends AcceptDialog

const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")

var summary: RichTextLabel
var snapshot: Dictionary = {}


func _ready() -> void:
	title = "队伍概览"
	ok_button_text = "返回冒险"
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 16
	scroll.offset_right = -16
	scroll.offset_top = 12
	scroll.offset_bottom = -58
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	summary = RichTextLabel.new()
	summary.fit_content = true
	summary.scroll_active = false
	summary.selection_enabled = true
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_font_size_override("normal_font_size", 17)
	scroll.add_child(summary)


func show_squad(data: Dictionary) -> void:
	snapshot = data.duplicate(true)
	var living: int = snapshot.get("active_party_member_ids", []).size()
	var lines := PackedStringArray(["当前存活 %d / 4 · 成员历史 %d\n" % [living, snapshot.get("party_members", []).size()]])
	if snapshot.has("campaign"):
		lines.append("第%d章 · 食物%d · 货币%d" % [snapshot.campaign.current_chapter, snapshot.supply_state.food, snapshot.supply_state.currency])
		var counts: Dictionary = {}
		for id: String in snapshot.get("run_deck_state", {}).get("card_definition_ids", []): counts[id] = int(counts.get(id, 0)) + 1
		var names := PackedStringArray()
		for id: String in counts: names.append("%s×%d" % [Cards.get_card(id).display_name, counts[id]])
		lines.append("跨章共享牌库：%s\n" % "、".join(names))
	for index: int in snapshot.get("party_members", []).size():
		var member: Dictionary = snapshot.party_members[index]
		var stats: Dictionary = member.get("stats_snapshot", {})
		var names := PackedStringArray()
		for id: String in member.active_skill_ids:
			if not id.is_empty(): names.append(Skills.get_skill(id).display_name)
		var trait_definition := Traits.get_trait(member.trait_id)
		var source := "初始成员" if member.get("source", "INITIAL") == "INITIAL" else "第 %d 战后招募" % member.joined_after_battle
		var status := "逃跑 FLED" if member.get("departure_reason") == "FLED" else ("离队 DISMISSED" if not member.get("is_active", true) else ("存活" if member.is_alive and member.current_hp > 0 else "已阵亡"))
		lines.append("队员 %d · %s · %s\n%s · HP %d/%d · 压力 %d · 饥饿 %d\n攻击 %d · 敏捷 %d · 法术 %s · 镇定 %s\n技能：%s\n特质：%s\n" % [index + 1, member.display_name, status, source, member.current_hp, int(stats.get("max_hp", Normal.get_character(member.template_id).max_hp)), member.current_stress, int(member.get("hunger", 0)), int(stats.get("attack_power", 0)), int(stats.get("agility", 0)), preload("res://meta/persistent_dog_view.gd").hidden_value(member, "spell_power"), preload("res://meta/persistent_dog_view.gd").hidden_value(member, "composure"), "、".join(names), trait_definition.display_name if trait_definition != null else "无"])
		for injury: Dictionary in member.get("injuries", []):
			lines.append("腿伤 · %s · 来源 %s · 移动惩罚 %d" % ["已治疗" if injury.recovery_progress == injury.severity else ("重度" if injury.severity == 2 else "轻度"), injury.source_battle_id, injury.active_effects.move_penalty])
		summary.tooltip_text = "只读队伍信息。技能与特质通过正式奖励更换。"
	summary.text = "\n".join(lines)
	var viewport_size := get_viewport().get_visible_rect().size
	popup_centered(Vector2i(minf(760, viewport_size.x - 48), minf(540, viewport_size.y - 72)))
