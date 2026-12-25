class_name UIKit
extends RefCounted
## Comic-book UI parts: inked panels with drop shadows, Bangers lettering, chunky bars and buttons.

const INK := Color(0.05, 0.04, 0.08)
const GOLD := Color(1.0, 0.8, 0.1)
const PAPER := Color(1.0, 0.97, 0.91)
const VIOLET := Color(0.43, 0.17, 0.85)
const NIGHT := Color(0.11, 0.07, 0.21)
const RED := Color(0.91, 0.21, 0.17)

static var _bangers: Font
static var _body: Font


static func bangers() -> Font:
	if _bangers == null:
		_bangers = load("res://assets/fonts/Bangers-Regular.ttf")
	return _bangers


static func body() -> Font:
	if _body == null:
		_body = load("res://assets/fonts/ComicNeue-Bold.ttf")
	return _body


static func panel_style(bg: Color, border := 4, shadow := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = INK
	s.set_border_width_all(border)
	s.shadow_color = INK
	s.shadow_size = 0
	s.shadow_offset = Vector2(shadow, shadow)
	if shadow > 0:
		s.shadow_size = 1
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func panel(bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(bg))
	return p


## Give a panel more breathing room inside its border.
static func pad(p: PanelContainer, h: int, v: int) -> PanelContainer:
	var s := (p.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	s.content_margin_left = h
	s.content_margin_right = h
	s.content_margin_top = v
	s.content_margin_bottom = v
	p.add_theme_stylebox_override("panel", s)
	return p


static func label(text: String, size := 28, color := INK, display := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bangers() if display else body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func outlined(text: String, size := 64, color := GOLD) -> Label:
	var l := label(text, size, color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", int(size * 0.18))
	l.add_theme_color_override("font_shadow_color", RED)
	l.add_theme_constant_override("shadow_offset_x", int(size * 0.07))
	l.add_theme_constant_override("shadow_offset_y", int(size * 0.07))
	return l


static func bar(fill: Color, height := 22) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = NIGHT
	bg.border_color = INK
	bg.set_border_width_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.border_color = INK
	fg.set_border_width_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.max_value = 1.0
	b.step = 0.0
	return b


static func button(text: String, bg := GOLD, size := 34) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", bangers())
	b.add_theme_font_size_override("font_size", size)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, INK)
	var normal := panel_style(bg, 4, 5)
	var hover := panel_style(bg.lightened(0.15), 4, 7)
	var pressed := panel_style(bg.darkened(0.1), 4, 2)
	var focus := panel_style(bg.lightened(0.15), 5, 7)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", panel_style(bg.lerp(Color(0.62, 0.6, 0.68), 0.55), 4, 2))
	b.add_theme_color_override("font_disabled_color", INK)
	b.custom_minimum_size = Vector2(0, size + 26 if not Game.touch else maxi(size + 30, 66))
	b.pressed.connect(func() -> void: Sound.play("click"))
	return b
