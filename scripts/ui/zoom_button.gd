extends Button

const Style := preload("res://scripts/ui/visual_style.gd")
var zooms_in := false

func _ready() -> void:
	custom_minimum_size = Vector2(48, 44)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessibility_name = "放大" if zooms_in else "缩小"
	tooltip_text = accessibility_name
	accessibility_description = "也可双指张开或滚轮向上" if zooms_in else "也可双指捏合或滚轮向下"

	add_theme_stylebox_override("normal", _segment(Color("0e2234"), Color("436780")))
	add_theme_stylebox_override("hover", _segment(Color("15384b"), Color("5a91a7")))
	var pressed_style := _segment(Color("1b4a5b"), Style.ACCENT)
	add_theme_stylebox_override("pressed", pressed_style)
	add_theme_stylebox_override("hover_pressed", pressed_style)
	var focus_style := _segment(Color.TRANSPARENT, Style.ACCENT)
	focus_style.set_border_width_all(2)
	add_theme_stylebox_override("focus", focus_style)

func _segment(fill: Color, border: Color) -> StyleBoxFlat:
	var style := Style.box(fill, 0, 0)
	style.border_color = border
	style.set_border_width_all(1)
	if zooms_in:
		style.corner_radius_top_right = 18
		style.corner_radius_bottom_right = 18
		style.border_width_left = 0
	else:
		style.corner_radius_top_left = 18
		style.corner_radius_bottom_left = 18
		style.border_width_right = 0
	return style

func _draw() -> void:
	var lens := size * 0.5 - Vector2(2, 2)
	var ink := Color("ddf7ff")
	draw_line(lens + Vector2(5.5, 5.5), lens + Vector2(12, 12), ink, 2.4, true)
	draw_arc(lens, 8.5, 0, TAU, 40, ink, 1.8, true)
	draw_line(lens - Vector2(4.5, 0), lens + Vector2(4.5, 0), Style.ACCENT, 2, true)
	if zooms_in:
		draw_line(lens - Vector2(0, 4.5), lens + Vector2(0, 4.5), Style.ACCENT, 2, true)
	else:
		draw_line(Vector2(size.x - 0.5, 11), Vector2(size.x - 0.5, size.y - 11), Color("416278"), 1)
