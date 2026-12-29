class_name Look
extends RefCounted
## Colours, type and small parts shared by every screen.

const INK := Color("0d1a1c")
const PANEL := Color(0.043, 0.082, 0.090, 0.90)
const LINE := Color(0.93, 0.89, 0.78, 0.16)
const CREAM := Color("f1e8d2")
const DIM := Color(0.945, 0.91, 0.82, 0.62)
const OCHRE := Color("f0a92b")
const RED := Color("e2553a")
const GREEN := Color("6fbf73")
const TITLE := preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const HEAD := preload("res://assets/fonts/BarlowCondensed-Medium.ttf")
const BODY := preload("res://assets/fonts/Barlow-Regular.ttf")
const STRONG := preload("res://assets/fonts/Barlow-Medium.ttf")

static var _theme: Theme

static func box(c: Color, radius := 3, pad := 12, edge := Color.TRANSPARENT, left := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 4
	s.content_margin_right = pad + 4
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	if edge.a > 0.0:
		s.border_color = edge
		if left > 0:
			s.border_width_left = left
		else:
			s.set_border_width_all(1)
	return s

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = BODY
	t.default_font_size = 18
	t.set_color("font_color", "Label", CREAM)
	for c: String in ["Button", "OptionButton"]:
		t.set_font("font", c, STRONG)
		t.set_stylebox("normal", c, box(Color(1, 0.95, 0.82, 0.08)))
		t.set_stylebox("hover", c, box(Color(1, 0.95, 0.82, 0.17)))
		t.set_stylebox("pressed", c, box(OCHRE.darkened(0.15)))
		t.set_stylebox("disabled", c, box(Color(1, 0.95, 0.82, 0.03)))
		t.set_stylebox("focus", c, box(Color.TRANSPARENT, 3, 12, OCHRE))
		t.set_color("font_color", c, CREAM)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_focus_color", c, CREAM)
		t.set_color("font_pressed_color", c, INK)
		t.set_color("font_disabled_color", c, Color(CREAM, 0.32))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 4, 18))
	t.set_stylebox("panel", "PopupMenu", box(Color(INK, 0.98), 3, 8, LINE))
	t.set_stylebox("hover", "PopupMenu", box(Color(1, 0.95, 0.82, 0.15), 2, 4))
	t.set_stylebox("separator", "HSeparator", _line())
	var bg := box(Color(1, 0.95, 0.82, 0.12), 2, 0)
	bg.content_margin_top = 3
	bg.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", bg)
	t.set_stylebox("grabber_area", "HSlider", box(OCHRE, 2, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(OCHRE, 2, 0))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	_theme = t
	return t

static func _line() -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = LINE
	return l

static func label(text: String, size := 18, colour := CREAM, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func prose(text: String, size := 18, colour := DIM, width := 0.0) -> Label:
	var l := label(text, size, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l

static func button(text: String, act: Callable, main := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void:
		Snd.play("clic", -4)
		act.call())
	if main:
		b.add_theme_stylebox_override("normal", box(OCHRE))
		b.add_theme_stylebox_override("hover", box(OCHRE.lightened(0.2)))
		for c: String in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(c, INK)
	return b

static func row(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h

static func column(gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v

static func spring() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

## The first button that can be used takes the focus, for the gamepad and the keyboard.
static func focus_first(n: Node) -> void:
	for b: Button in n.find_children("*", "Button", true, false):
		if not b.disabled and b.is_visible_in_tree():
			(func() -> void:
				if is_instance_valid(b) and b.is_inside_tree(): b.grab_focus()).call_deferred()
			return

## Name of the key that does something, as printed on the player's own keyboard.
static func key(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k: InputEventKey = e
			var c := k.physical_keycode
			if c == KEY_SPACE:
				return "Espace"
			if DisplayServer.get_name() != "headless":
				c = DisplayServer.keyboard_get_keycode_from_physical(c)
			return OS.get_keycode_string(c)
	return action
