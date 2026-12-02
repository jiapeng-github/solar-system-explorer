extends Control

signal phase_changed(value: float)
signal drag_started
signal drag_ended

const SHADER = preload("res://assets/shaders/moon_phase.gdshader")
const CYAN := Color("52e8f5")
const GOLD := Color("ffd363")
const INK := Color("e4f1fe")

var phase_fraction := 0.25
var orbit_center := Vector2.ZERO
var orbit_radius := 0.0
var moon_center := Vector2.ZERO
var _earth: ColorRect
var _moon: ColorRect
var _earth_radius := 0.0
var _moon_radius := 0.0
var _dragging := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	accessibility_name = "地月轨道，左右方向键调整月球位置"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_earth = _disc(preload("res://assets/textures/earth.png"), true)
	_moon = _disc(preload("res://assets/textures/moon.jpg"), false)
	resized.connect(_layout_orbit)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_layout_orbit()

func _disc(surface: Texture2D, is_earth: bool) -> ColorRect:
	var disc := ColorRect.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("surface_map", surface)
	mat.set_shader_parameter("space_view", true)
	mat.set_shader_parameter("earth", is_earth)
	if is_earth:
		mat.set_shader_parameter("clouds", preload("res://assets/textures/clouds.jpg"))
	disc.material = mat
	add_child(disc)
	return disc

func _layout_orbit() -> void:
	custom_minimum_size.y = clampf(size.x * 0.65, 232.0, 325.0)
	orbit_center = size * Vector2(0.45, 0.50)
	orbit_radius = maxf(1.0, minf(size.x * 0.285, size.y * 0.405 - 4.0))
	_earth_radius = orbit_radius * 0.375
	_moon_radius = orbit_radius * 0.16
	_earth.size = Vector2.ONE * _earth_radius * 2.0
	_earth.position = orbit_center - _earth.size * 0.5
	_moon.size = Vector2.ONE * _moon_radius * 2.0
	set_phase(phase_fraction)

func _orbit_point(fraction: float) -> Vector2:
	var angle := fraction * TAU
	return orbit_center + Vector2(cos(angle), -sin(angle)) * orbit_radius

func set_phase(fraction: float) -> void:
	phase_fraction = clampf(fraction, 0.0, 1.0)
	if is_instance_valid(_moon):
		moon_center = _orbit_point(phase_fraction)
		_moon.position = moon_center - _moon.size * 0.5
		_moon.material.set_shader_parameter("phase_fraction", phase_fraction)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_moon): return
	var font_size := clampi(roundi(size.x * 0.029), 13, 20)
	var direction := orbit_center.direction_to(moon_center)
	draw_arc(orbit_center, orbit_radius, 0.0, TAU, 150, Color("65bbdc"), 1.4, true)
	for quarter in range(4):
		draw_circle(_orbit_point(quarter * 0.25), 3.6, Color("accaeb"), true, -1.0, true)
	draw_dashed_line(orbit_center + direction * (_earth_radius + 1.0), moon_center - direction * (_moon_radius + 5.0), CYAN, 1.8, 6.0, true, true)
	var sight_pos := orbit_center + direction * ((_earth_radius + orbit_radius - _moon_radius) * 0.5)
	var label_side := direction.orthogonal()
	if label_side.y > 0.1 or (absf(label_side.y) < 0.1 and label_side.x < 0.0):
		label_side = -label_side
	var sight_text_width := get_theme_default_font().get_string_size("视线", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	sight_pos += label_side * (font_size * 0.95 + 5.0)
	_caption(sight_pos + Vector2(-sight_text_width * 0.5, font_size * 0.35), "视线", font_size, CYAN)
	var earth_label := orbit_center + Vector2(_earth_radius * 0.86 + 6.0, _earth_radius * 0.87 + font_size * 0.5)
	if direction.x > 0.45 and direction.y > 0.20:
		earth_label.y = orbit_center.y - _earth_radius * 0.8
	_caption(earth_label, "地球", font_size, INK)
	var ring := _moon_radius + 3.0
	draw_arc(moon_center, ring, 0.0, TAU, 80, CYAN, 2.0, true)
	for side in [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN]:
		draw_circle(moon_center + side * ring, 3.1, CYAN, true, -1.0, true)
	var label_offset := Vector2(ring + 9.0, font_size * 0.35)
	if direction.x > 0.65:
		label_offset = Vector2(-font_size, -ring - 7.0)
	elif direction.x < -0.5:
		label_offset.x = -ring - 7.0 - font_size * 2.0
	_caption(moon_center + label_offset, "月球", font_size, INK)
	_draw_sunlight(font_size)
	if has_focus() and not _dragging:
		draw_arc(moon_center, ring + 5.0, 0.0, TAU, 80, Color("68e8f87a"), 1.0, true)

func _draw_sunlight(font_size: int) -> void:
	var left := size.x * 0.82
	var right := size.x * 0.98
	var separation := clampf(orbit_radius * 0.18, 12.0, 25.0)
	var arrow := clampf(size.x * 0.015, 5.5, 10.0)
	for i in range(-1, 2):
		var tip := Vector2(left, orbit_center.y + i * separation)
		draw_line(tip + Vector2.RIGHT * arrow, Vector2(right, tip.y), GOLD, 2.5, true)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(arrow, -arrow * 0.52), tip + Vector2(arrow, arrow * 0.52)]), GOLD)
	_caption(Vector2((right + left) * 0.5 - font_size * 1.5, orbit_center.y - separation - 12.0), "太阳光", font_size, GOLD)

func _caption(baseline: Vector2, caption: String, font_size: int, tint: Color) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	baseline.x = clampf(baseline.x, 2.0, maxf(2.0, size.x - width - 2.0))
	baseline.y = clampf(baseline.y, font_size, maxf(font_size, size.y - 2.0))
	draw_string_outline(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color("081522cf"))
	draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)

func _choose_position(point: Vector2, snap: bool) -> void:
	var offset := point - orbit_center
	if offset.length() < orbit_radius * 0.27: return
	var fraction := fposmod(atan2(-offset.y, offset.x) / TAU, 1.0)
	if snap:
		var quarter := roundf(fraction * 4.0) * 0.25
		if point.distance_to(_orbit_point(quarter)) <= 15.0:
			fraction = quarter
	if is_zero_approx(fraction) and phase_fraction > 0.75: fraction = 1.0
	if not is_equal_approx(fraction, phase_fraction):
		set_phase(fraction)
		phase_changed.emit(fraction)

func _gui_input(event: InputEvent) -> void:
	# Touch is translated to these mouse events by the project. Consume only
	# gestures that begin on the orbit, leaving other swipes to the page scroll.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var near_ring := absf(event.position.distance_to(orbit_center) - orbit_radius) <= maxf(22.0, _moon_radius + 6.0)
			if not near_ring: return
			_dragging = true
			grab_focus()
			drag_started.emit()
			if event.position.distance_to(moon_center) > _moon_radius + 3.0:
				_choose_position(event.position, true)
		elif _dragging:
			_finish_drag()
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_choose_position(event.position, false)
		accept_event()
	elif event is InputEventKey and event.pressed and has_focus():
		var step := 1.0 / 120.0
		if event.is_action_pressed("ui_left", true): step = -step
		elif not event.is_action_pressed("ui_right", true): return
		var next := clampf(phase_fraction + step, 0.0, 1.0)
		drag_started.emit()
		set_phase(next)
		phase_changed.emit(next)
		drag_ended.emit()
		accept_event()

func _finish_drag() -> void:
	if _dragging:
		_dragging = false
		drag_ended.emit()
		queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE]:
		_finish_drag()
