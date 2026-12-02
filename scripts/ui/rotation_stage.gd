extends Control

const Style = preload("res://scripts/ui/visual_style.gd")
const DISC_SHADER = preload("res://assets/shaders/home_planet.gdshader")
const EARTH_COLOR := Color("52e8f5")
const MARS_COLOR := Color("ffbe51")
const INK := Color("edf5ff")
const MUTED := Color("b2c5da")

var _earth: ColorRect
var _mars: ColorRect
var _earth_degrees := 0.0
var _mars_degrees := 0.0
var _radius := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	accessibility_name = "地球和火星的自转对照图"
	accessibility_description = "白色圆环代表固定起点，彩色圆点随地表自转。两颗球等大显示。"

	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.show_behind_parent = true
	panel.add_theme_stylebox_override("panel", Style.box(Color("061320c7"), 16, 0))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_earth = _make_globe(preload("res://assets/textures/earth.png"), true)
	_mars = _make_globe(preload("res://assets/textures/mars.jpg"), false)
	resized.connect(_layout_globes)
	_layout_globes()
	set_angles(_earth_degrees, _mars_degrees)


func _make_globe(surface: Texture2D, is_earth: bool) -> ColorRect:
	var globe := ColorRect.new()
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	globe.show_behind_parent = true
	var surface_material := ShaderMaterial.new()
	surface_material.shader = DISC_SHADER
	surface_material.set_shader_parameter("surface_map", surface)
	surface_material.set_shader_parameter("earth", is_earth)
	if is_earth:
		surface_material.set_shader_parameter("clouds", preload("res://assets/textures/clouds.jpg"))
	globe.material = surface_material
	add_child(globe)
	return globe


func set_angles(earth_degrees: float, mars_degrees: float) -> void:
	_earth_degrees = earth_degrees
	_mars_degrees = mars_degrees
	if not is_instance_valid(_earth):
		return
	_earth.material.set_shader_parameter("rotation_angle", deg_to_rad(_earth_degrees))
	_mars.material.set_shader_parameter("rotation_angle", deg_to_rad(_mars_degrees))
	queue_redraw()


func _layout_globes() -> void:
	var compact := size.x < 550.0
	var title_band := 40.0 if compact else 62.0
	var readout_band := 76.0 if compact else 108.0
	var globe_diameter := size.x * 0.424
	# A stacked page needs enough height for a full-width pair. On a short
	# landscape viewport, let the playback controls share the first screen.
	var height_budget := maxf(320.0, get_viewport_rect().size.y * 0.55)
	custom_minimum_size.y = minf(ceilf(title_band + globe_diameter + readout_band), height_budget)
	var available_height := maxf(2.0, size.y - title_band - readout_band)
	_radius = minf(globe_diameter, available_height) * 0.5
	var center_y := title_band + available_height * 0.5
	_earth.size = Vector2.ONE * (_radius * 2.0)
	_mars.size = _earth.size
	_earth.position = Vector2(size.x * 0.255, center_y) - _earth.size * 0.5
	_mars.position = Vector2(size.x * 0.745, center_y) - _mars.size * 0.5
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_mars):
		return
	var label_size := clampi(roundi(size.x * 0.04), 18, 36)
	var degree_size := clampi(roundi(size.x * 0.064), 25, 56)
	var terminal := is_equal_approx(_earth_degrees, 360.0)
	_draw_observation(_earth, _earth_degrees, "A  地球", EARTH_COLOR, label_size, degree_size, terminal)
	_draw_observation(_mars, _mars_degrees, "B  火星", MARS_COLOR, label_size, degree_size, terminal)
	var legend_size := 13 if size.x < 550 else 16
	_centered_text(Vector2(size.x * 0.5, size.y - 15.0), "○ 起点     ● 地表标记    |    球体等大示意", legend_size, MUTED)


func _draw_observation(globe: ColorRect, degrees: float, title: String, accent: Color, label_size: int, degree_size: int, terminal: bool) -> void:
	var center := globe.position + globe.size * 0.5
	var up := Vector2.UP * (_radius - 1.0)
	_centered_text(Vector2(center.x, maxf(label_size + 3.0, globe.position.y - 10.0)), title, label_size, accent)
	draw_dashed_line(center + up, center - up, Color("1b2637ae"), 3.6, 6.0, true, true)
	draw_dashed_line(center + up, center - up, Color("f7fcfff0"), 1.8, 6.0, true, true)
	var dot_radius := clampf(_radius * 0.042, 3.0, 7.5)
	# The orthographic disc shader samples longitude minus rotation. The point that
	# began at longitude zero therefore appears at x = sin(rotation) on its front.
	var angle := deg_to_rad(degrees)
	var point := center + Vector2.RIGHT * (sin(angle) * _radius)
	draw_circle(center, dot_radius + 1.0, Color("0c1826c0"), true, -1.0, true)
	draw_arc(center, dot_radius + 1.0, 0.0, TAU, 32, INK, 1.8, true)
	if cos(angle) > 0.000001:
		draw_circle(point, dot_radius, accent, true, -1.0, true)
	if terminal:
		_draw_endpoint_note(globe == _earth, center, point, dot_radius)
	var baseline := center.y + _radius + degree_size + 6.0
	_centered_text(Vector2(center.x, baseline), "%.1f°" % degrees, degree_size, accent)


func _draw_endpoint_note(is_earth: bool, center: Vector2, point: Vector2, dot_radius: float) -> void:
	var font_size := clampi(roundi(size.x * 0.024), 11, 20)
	var label_text := "回到起点" if is_earth else "还差 %.1f°" % (360.0 - _mars_degrees)
	var direction := 1 if is_earth else -1
	var elbow := point + Vector2(direction * _radius * 0.18, -_radius * 0.21)
	var tail := elbow + Vector2(direction * _radius * 0.09, 0)
	var start := point + point.direction_to(elbow) * (dot_radius + 2.0)
	var leader := PackedVector2Array([start, elbow, tail])
	draw_polyline(leader, Color("091420a0"), 3.8, true)
	draw_polyline(leader, INK, 1.7, true)
	var width := get_theme_default_font().get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var text_x := tail.x if is_earth else tail.x - width
	text_x = clampf(text_x, size.x * 0.5 + 3.0 if not is_earth else 5.0, (size.x * 0.5 if is_earth else size.x) - width - 4.0)
	var baseline := Vector2(text_x, tail.y - 5.0)
	draw_string_outline(get_theme_default_font(), baseline, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color("071420df"))
	draw_string(get_theme_default_font(), baseline, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
	if not is_earth and center.x - point.x > dot_radius * 3.4:
		var end := center - Vector2.RIGHT * (dot_radius + 3.0)
		draw_line(point + Vector2.RIGHT * (dot_radius + 2.0), end, INK, 1.4, true)
		draw_polyline(PackedVector2Array([end + Vector2(-3,-2.5), end, end + Vector2(-3,2.5)]), INK, 1.4, true)


func _centered_text(baseline: Vector2, value: String, font_size: int, tint: Color) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, baseline - Vector2.RIGHT * width * 0.5, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
