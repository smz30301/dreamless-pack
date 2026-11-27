extends RefCounted
## 群犬无梦 / The Dreamless Pack UI kit: one place for colour roles, type scale, spacing and widget styles.
## Art direction: carved stone and salt-lamp brass. Hard 1 px edges, no gloss, warm light
## concentrated at the top edge of a panel. See docs/ART_DIRECTION.md.

const INK := Color("141116")
const BACKGROUND := Color("171319")
const PANEL := Color("231c21")
const PANEL_RAISED := Color("2c2227")
const PANEL_SUNK := Color("191419")
const BORDER := Color("5a443b")
const BORDER_STRONG := Color("8b664e")
const GOLD := Color("e2ae70")
const GOLD_BRIGHT := Color("f6cd93")
const CREAM := Color("f2dfc5")
const MUTED := Color("b8a596")
const DIM := Color("8c7b72")
const DANGER := Color("e08a6a")
const WARNING := Color("f2ac77")
const GOOD := Color("a7c6a2")
const SKY := Color("8fb0bd")

const TYPE_H1 := 56
const TYPE_H2 := 28
const TYPE_H3 := 21
const TYPE_BODY := 17
const TYPE_SMALL := 15
const TYPE_TINY := 14

const SPACE_XS := 4
const SPACE_S := 8
const SPACE_M := 12
const SPACE_L := 16
const SPACE_XL := 24

const PAGE_MARGIN_X := 40
const PAGE_MARGIN_Y := 30
const CONTROL_HEIGHT := 46

static var _base_font: Font
static var _bold_font: Font


static func font() -> Font:
	if _base_font == null:
		var system := SystemFont.new()
		system.font_names = PackedStringArray([
			"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "WenQuanYi Zen Hei"])
		system.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_base_font = system
	return _base_font


static func bold_font() -> Font:
	if _bold_font == null:
		var variation := FontVariation.new()
		variation.base_font = font()
		variation.variation_embolden = 0.55
		_bold_font = variation
	return _bold_font


static func flat(color: Color, border: Color, radius: int = 0, pad: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad + 12
	box.content_margin_right = pad + 12
	box.content_margin_top = pad + 9
	box.content_margin_bottom = pad + 9
	return box


static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = font()
	result.default_font_size = TYPE_BODY

	result.set_color("font_color", "Label", CREAM)
	result.set_color("font_shadow_color", "Label", Color(0.05, 0.03, 0.04, 0.65))
	result.set_constant("shadow_offset_x", "Label", 1)
	result.set_constant("shadow_offset_y", "Label", 1)

	result.set_color("font_color", "Button", CREAM)
	result.set_color("font_focus_color", "Button", GOLD_BRIGHT)
	result.set_color("font_hover_color", "Button", GOLD_BRIGHT)
	result.set_color("font_pressed_color", "Button", Color("1b1315"))
	result.set_color("font_disabled_color", "Button", Color("786a64"))
	result.set_color("font_color", "OptionButton", CREAM)
	result.set_color("font_focus_color", "OptionButton", GOLD_BRIGHT)
	result.set_color("font_hover_color", "OptionButton", GOLD_BRIGHT)
	result.set_color("font_pressed_color", "OptionButton", GOLD_BRIGHT)
	result.set_color("font_disabled_color", "OptionButton", Color("786a64"))
	result.set_color("font_color", "CheckButton", CREAM)
	result.set_color("font_color", "CheckBox", CREAM)
	result.set_color("font_color", "MenuButton", CREAM)
	result.set_color("font_color", "LineEdit", CREAM)
	result.set_color("font_color", "PopupMenu", CREAM)
	result.set_color("font_color", "TooltipLabel", CREAM)

	for control in ["Button", "OptionButton", "CheckButton", "CheckBox", "MenuButton"]:
		result.set_stylebox("normal", control, flat(PANEL_RAISED, BORDER))
		result.set_stylebox("hover", control, flat(Color("3d2e2b"), BORDER_STRONG))
		result.set_stylebox("pressed", control, flat(Color("4a3529"), GOLD))
		result.set_stylebox("disabled", control, flat(Color("1f1a1e"), Color("3a3033")))
		var focus := flat(Color.TRANSPARENT, GOLD_BRIGHT)
		focus.draw_center = false
		focus.set_border_width_all(2)
		focus.set_expand_margin_all(3)
		result.set_stylebox("focus", control, focus)
		result.set_constant("h_separation", control, 8)
		result.set_constant("icon_max_width", control, 22)
		result.set_constant("outline_size", control, 0)

	result.set_type_variation("PrimaryButton", "Button")
	result.set_stylebox("normal", "PrimaryButton", flat(GOLD, GOLD_BRIGHT))
	result.set_color("font_color", "PrimaryButton", Color("1b1315"))
	result.set_color("font_focus_color", "PrimaryButton", Color("120d10"))
	result.set_color("font_hover_color", "PrimaryButton", Color("120d10"))
	result.set_color("font_pressed_color", "PrimaryButton", Color("120d10"))
	result.set_stylebox("hover", "PrimaryButton", flat(GOLD_BRIGHT, Color("ffe7bd")))
	result.set_stylebox("pressed", "PrimaryButton", flat(Color("c08f55"), Color("f6cd93")))
	result.set_stylebox("disabled", "PrimaryButton", flat(Color("4a3c33"), Color("5c4a3d")))
	result.set_color("font_disabled_color", "PrimaryButton", Color("8f7d70"))

	result.set_type_variation("GhostButton", "Button")
	result.set_stylebox("normal", "GhostButton", flat(Color(0, 0, 0, 0), BORDER))
	result.set_stylebox("hover", "GhostButton", flat(Color(1, 1, 1, 0.05), BORDER_STRONG))
	result.set_stylebox("pressed", "GhostButton", flat(Color(1, 1, 1, 0.09), GOLD))

	result.set_type_variation("DangerButton", "Button")
	result.set_stylebox("normal", "DangerButton", flat(Color("372326"), DANGER))
	result.set_color("font_color", "DangerButton", Color("f4c3af"))

	result.set_stylebox("panel", "PanelContainer", flat(PANEL, BORDER, 0, 4))
	result.set_type_variation("CardPanel", "PanelContainer")
	result.set_stylebox("panel", "CardPanel", flat(PANEL, BORDER, 0, 4))
	result.set_type_variation("SunkPanel", "PanelContainer")
	result.set_stylebox("panel", "SunkPanel", flat(PANEL_SUNK, BORDER, 0, 2))
	result.set_type_variation("FlatPanel", "PanelContainer")
	result.set_stylebox("panel", "FlatPanel", flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))

	result.set_stylebox("panel", "PopupMenu", flat(Color("261e23"), BORDER_STRONG, 0, 2))
	result.set_stylebox("hover", "PopupMenu", flat(Color("4a3529"), GOLD, 0, 2))
	result.set_stylebox("normal", "LineEdit", flat(PANEL_SUNK, BORDER))
	result.set_stylebox("focus", "LineEdit", flat(PANEL_SUNK, GOLD_BRIGHT))
	result.set_stylebox("panel", "TooltipPanel", flat(Color("261e23"), BORDER_STRONG, 0, 2))

	var separator := StyleBoxLine.new()
	separator.color = Color("4a3a35")
	separator.thickness = 1
	result.set_stylebox("separator", "HSeparator", separator)
	result.set_constant("separation", "HSeparator", 10)

	var scroll := StyleBoxFlat.new()
	scroll.bg_color = Color(0.06, 0.05, 0.06, 0.55)
	scroll.set_corner_radius_all(0)
	scroll.content_margin_left = 2
	scroll.content_margin_right = 2
	result.set_stylebox("panel", "ScrollContainer", scroll)

	return result


static func label(parent: Control, text: String, size: int = TYPE_BODY, color: Color = CREAM,
		bold: bool = false) -> Label:
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.04, 0.6))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_constant_override("shadow_offset_y", 1)
	if bold:
		node.add_theme_font_override("font", bold_font())
	parent.add_child(node)
	return node


static func kicker(parent: Control, text: String) -> Label:
	var node := label(parent, text.to_upper(), TYPE_TINY, GOLD, true)
	node.autowrap_mode = TextServer.AUTOWRAP_OFF
	node.add_theme_constant_override("outline_size", 0)
	return node


static func heading(parent: Control, text: String, size: int = TYPE_H1) -> Label:
	return label(parent, text, size, CREAM, true)


static func muted(parent: Control, text: String, size: int = TYPE_SMALL) -> Label:
	return label(parent, text, size, MUTED)


static func rule(parent: Control, color: Color = Color("4a3a35"), height: int = 1) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size.y = height
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	return line


static func card(parent: Control, pad: int = 16, variation: String = "CardPanel") -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = variation
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := flat(PANEL, BORDER, 0, 0)
	style.set_content_margin_all(pad)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SPACE_S)
	panel.add_child(column)
	return column


static func pill(parent: Control, text: String, color: Color = MUTED) -> PanelContainer:
	var holder := PanelContainer.new()
	holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := flat(Color(color, 0.10), Color(color, 0.55), 0, 0)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	holder.add_theme_stylebox_override("panel", style)
	parent.add_child(holder)
	var node := label(holder, text, TYPE_TINY, color)
	node.autowrap_mode = TextServer.AUTOWRAP_OFF
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	return holder


static func chip_row(parent: Control, entries: Array, gap: int = 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	for entry in entries:
		if entry is Array:
			pill(row, str(entry[0]), entry[1] if entry.size() > 1 else MUTED)
		else:
			pill(row, str(entry))
	return row


static func primary(button: Button) -> Button:
	button.theme_type_variation = "PrimaryButton"
	button.custom_minimum_size.y = CONTROL_HEIGHT
	return button


static func ghost(button: Button) -> Button:
	button.theme_type_variation = "GhostButton"
	button.custom_minimum_size.y = CONTROL_HEIGHT
	return button


static func style_button(button: Button, kind: String = "secondary") -> Button:
	match kind:
		"primary":
			primary(button)
		"ghost":
			ghost(button)
		_:
			button.custom_minimum_size.y = CONTROL_HEIGHT
	return button


static func bar(parent: Control, value: float, maximum: float, fill: Color, height: int = 6) -> ProgressBar:
	var bar_node := ProgressBar.new()
	bar_node.max_value = maxf(maximum, 1.0)
	bar_node.value = clampf(value, 0.0, bar_node.max_value)
	bar_node.show_percentage = false
	bar_node.custom_minimum_size.y = height
	bar_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("100d11")
	background.set_corner_radius_all(0)
	var foreground := StyleBoxFlat.new()
	foreground.bg_color = fill
	foreground.set_corner_radius_all(0)
	bar_node.add_theme_stylebox_override("background", background)
	bar_node.add_theme_stylebox_override("fill", foreground)
	parent.add_child(bar_node)
	return bar_node


static func section_label(parent: Control, text: String, color: Color = GOLD) -> Label:
	var node := label(parent, text, TYPE_TINY, color, true)
	node.add_theme_constant_override("line_spacing", 4)
	return node


static func spacer(parent: Control, height: int) -> Control:
	var node := Control.new()
	node.custom_minimum_size.y = height
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


static func keycap(parent: Control, key: String) -> PanelContainer:
	var holder := PanelContainer.new()
	var style := flat(Color("171216"), BORDER_STRONG, 0, 0)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	holder.add_theme_stylebox_override("panel", style)
	parent.add_child(holder)
	var node := label(holder, key, TYPE_TINY, GOLD_BRIGHT, true)
	node.autowrap_mode = TextServer.AUTOWRAP_OFF
	return holder
