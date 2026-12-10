extends RefCounted

const DISPLAY := preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const INK := Color("#0e1729")
const PAPER := Color("#f7f3e9")
const MUTED := Color("#a6b5cd")
const GOLD := Color("#ffcc68")
const PANEL := Color(0.07, 0.105, 0.18, 0.96)
const LINE := Color(0.46, 0.58, 0.77, 0.32)


static func panel(parent: Control, rect: Rect2, background: Color = PANEL, border: Color = LINE, radius: int = 14) -> Panel:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style(background, border, radius))
	parent.add_child(node)
	return node


static func label(parent: Control, value: String, rect: Rect2, size: int, color: Color = PAPER, display: bool = false) -> Label:
	var node := Label.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.text = value
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	if display:
		node.add_theme_font_override("font", DISPLAY)
	parent.add_child(node)
	return node


static func button(parent: Control, value: String, rect: Rect2, action: Callable, primary: bool = false) -> Button:
	var node := Button.new()
	node.position = rect.position
	node.size = rect.size
	node.text = value
	var fill := GOLD if primary else Color("#192640")
	var edge := fill if primary else LINE
	var ink := INK if primary else PAPER
	node.add_theme_font_override("font", DISPLAY)
	node.add_theme_font_size_override("font_size", 24)
	for state in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
		node.add_theme_color_override(state, ink)
	node.add_theme_stylebox_override("normal", style(fill, edge, 9))
	node.add_theme_stylebox_override("hover", style(fill.lightened(0.13), edge.lightened(0.25), 9))
	node.add_theme_stylebox_override("pressed", style(fill.darkened(0.13), edge, 9))
	node.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, PAPER, 9, 2))
	node.pressed.connect(action)
	parent.add_child(node)
	return node


static func style(fill: Color, border: Color, radius: int, border_width: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	return box


static func tint(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var node := ColorRect.new()
	node.position = rect.position
	node.size = rect.size
	node.color = color
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node
