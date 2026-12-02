extends VBoxContainer

signal lesson_requested(mode: String)
signal phase_changed(value: float)
signal completed

const Style = preload("res://scripts/ui/visual_style.gd")
const Sound = preload("res://scripts/ui_audio.gd")
const Experiments = preload("res://scripts/experiments.gd")
const OrbitView = preload("res://scripts/ui/moon_orbit.gd")
const LUNATION_DAYS := 29.53059
const PLAYBACK_SECONDS := 20.0
const QUARTER_TOLERANCE := 0.001
const QUARTER_NAMES := ["新月", "上弦月", "满月", "下弦月"]
const BETWEEN_NAMES := ["娥眉月", "盈凸月", "亏凸月", "残月"]
const CYAN := Color("51e8f4")
const INK := Color("edf5fc")
const MUTED := Color("b8ccdf")

var phase := 0.25
var visited_quarters: Array = []
var playing := false
var orbit: OrbitView
var moon_disc: ColorRect
var slider: HSlider
var play_button: Button
var reset_button: Button
var phase_buttons: Array[Button] = []
var phase_label: Label
var percent_label: Label
var age_label: Label

var _title: Label
var _heading: BoxContainer
var _panels: BoxContainer
var _console: BoxContainer
var _tabs: HFlowContainer
var _disc_area: Control
var _explanation: Label
var _orbit_start := 0.0
var _selected_tick := -1


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 9)
	_build_header()
	_panels = BoxContainer.new()
	_panels.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panels.add_theme_constant_override("separation", 12)
	add_child(_panels)
	_build_space_view()
	_build_earth_view()
	_build_console()
	resized.connect(_adapt)
	_adapt()
	phase = clampf(phase, 0, 1)
	_refresh()
	set_process(false)


func _label(parent: Node, caption: String, font_size: int, color := INK, wrap := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Node, caption: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.custom_minimum_size.y = 44
	button.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "hover", "pressed"]:
		var color := Color("38ddeb") if primary else Color("091c2d")
		var skin := Style.box(color if state == "normal" else color.lightened(0.15), 12, 8)
		skin.border_color = CYAN if primary else Color("5485a1")
		button.add_theme_stylebox_override(state, skin)
		button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color("03202d") if primary else INK)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _panel(parent: Node, ratio := 1.0) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = ratio
	var skin := Style.box(Color("051322c2"), 14, 12)
	skin.border_color = Color("3f7c9b")
	frame.add_theme_stylebox_override("panel", skin)
	parent.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	frame.add_child(box)
	return box


func _build_header() -> void:
	_heading = BoxContainer.new()
	_heading.add_theme_constant_override("separation", 20)
	add_child(_heading)
	_title = _label(_heading, "月亮为什么会变形？", 36)
	_label(_heading, "实验 04 · 月相", 18, MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tabs = HFlowContainer.new()
	_tabs.add_theme_constant_override("h_separation", 8)
	_tabs.add_theme_constant_override("v_separation", 4)
	add_child(_tabs)
	for mode: String in Experiments.TITLES:
		var tab := _button(_tabs, Experiments.TITLES[mode], _switch_lesson.bind(mode), mode == "moon")
		tab.accessibility_name = "实验：" + tab.text


func _switch_lesson(mode: String) -> void:
	if mode != "moon":
		Sound.play_from(self, "select")
		lesson_requested.emit(mode)


func _build_space_view() -> void:
	var panel := _panel(_panels, 1.32)
	_label(panel, "从太空看", 26)
	_label(panel, "拖动月球，观察地球上看到的变化。", 16, MUTED, true)
	orbit = OrbitView.new()
	orbit.phase_changed.connect(_seek)
	orbit.drag_started.connect(func():
		_orbit_start = phase
		pause_playback())
	orbit.drag_ended.connect(func():
		if not is_equal_approx(_orbit_start, phase): Sound.play_from(self, "adjust"))
	panel.add_child(orbit)


func _build_earth_view() -> void:
	var panel := _panel(_panels)
	var header := HBoxContainer.new()
	panel.add_child(header)
	_label(header, "从地球看", 26)
	_label(header, "示意方向 · 北朝上", 15, MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_disc_area = Control.new()
	_disc_area.custom_minimum_size.y = 200
	_disc_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(_disc_area)
	moon_disc = ColorRect.new()
	moon_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://assets/shaders/moon_phase.gdshader")
	surface.set_shader_parameter("surface_map", preload("res://assets/textures/moon.jpg"))
	moon_disc.material = surface
	_disc_area.add_child(moon_disc)
	_disc_area.resized.connect(_fit_moon)
	phase_label = _label(panel, "", 31)
	percent_label = _label(panel, "", 19)
	_explanation = _label(panel, "", 16, MUTED, true)
	for label in [phase_label, percent_label, _explanation]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _fit_moon() -> void:
	var diameter := minf(_disc_area.size.x, _disc_area.size.y)
	moon_disc.size = Vector2.ONE * diameter
	moon_disc.position = (_disc_area.size - moon_disc.size) / 2.0


func _build_console() -> void:
	var panel := _panel(self)
	_console = BoxContainer.new()
	_console.add_theme_constant_override("separation", 12)
	panel.add_child(_console)
	age_label = _label(_console, "", 20)
	age_label.custom_minimum_size.x = 158
	age_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var timeline := VBoxContainer.new()
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.add_theme_constant_override("separation", 0)
	_console.add_child(timeline)
	slider = HSlider.new()
	slider.name = "PhaseTimeline"
	slider.accessibility_name = "月相时间轴"
	slider.max_value = 1.0
	slider.step = 0.001
	slider.custom_minimum_size.y = 32
	slider.scrollable = false
	var track := Style.box(Color("34516b"), 4, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)
	var fill: StyleBoxFlat = track.duplicate()
	fill.bg_color = CYAN
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := Image.new()
	knob.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26"><circle cx="13" cy="13" r="13" fill="#42e6f4" opacity=".23"/><circle cx="13" cy="13" r="9" fill="#46dfed"/><circle cx="13" cy="13" r="4" fill="white"/></svg>')
	var handle := ImageTexture.create_from_image(knob)
	for state in ["grabber", "grabber_highlight"]: slider.add_theme_icon_override(state, handle)
	slider.tick_count = 5
	slider.ticks_on_borders = true
	slider.drag_started.connect(pause_playback)
	slider.value_changed.connect(_seek)
	Sound.bind_slider(slider)
	timeline.add_child(slider)
	var ticks := HBoxContainer.new()
	ticks.add_theme_constant_override("separation", 0)
	timeline.add_child(ticks)
	for i in range(5):
		var tick := _button(ticks, QUARTER_NAMES[i % 4], _jump_to.bind(i))
		tick.accessibility_name = "下一次新月" if i == 4 else tick.text
		tick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tick.size_flags_stretch_ratio = 0.5 if i in [0,4] else 1.0
		tick.alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT if i == 4 else HORIZONTAL_ALIGNMENT_CENTER
		tick.add_theme_font_size_override("font_size", 15)
		for state in ["normal", "hover", "pressed"]:
			tick.add_theme_stylebox_override(state, Style.box(Color.TRANSPARENT if state == "normal" else Color("103449"), 7, 3))
		phase_buttons.append(tick)
	var actions := HBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_console.add_child(actions)
	play_button = _button(actions, "▶ 播放月相", _toggle_playback, true)
	reset_button = _button(actions, "重置", _reset)


func _adapt() -> void:
	var narrow := size.x < 820
	_panels.vertical = narrow
	_console.vertical = narrow
	_heading.vertical = size.x < 560
	_heading.add_theme_constant_override("separation", 2 if _heading.vertical else 20)
	_title.add_theme_font_size_override("font_size", 29 if narrow else 36)
	_disc_area.custom_minimum_size.y = clampf(size.x * 0.58, 190, 300) if narrow else 200
	_tabs.add_theme_constant_override("h_separation", 4 if narrow else 8)
	for tab in _tabs.get_children():
		tab.add_theme_font_size_override("font_size", 15 if narrow else 17)
		tab.custom_minimum_size.x = 0 if narrow else 136


# Cardinal phases are instants. Use a narrow tolerance for hand positioning.
func _quarter_at(value: float) -> int:
	var tick := roundi(value * 4.0)
	return tick % 4 if absf(value - tick * 0.25) <= QUARTER_TOLERANCE else -1


func _observe(quarter: int) -> void:
	if quarter < 0 or visited_quarters.has(quarter): return
	visited_quarters.append(quarter)
	if visited_quarters.size() == 4: completed.emit()


func _seek(value: float) -> void:
	pause_playback()
	_set_phase(value)
	_observe(_quarter_at(phase))


func _jump_to(index: int) -> void:
	var target := index * 0.25
	if playing or not is_equal_approx(target, phase): Sound.play_from(self, "adjust")
	_seek(target)


func _toggle_playback() -> void:
	if playing:
		Sound.play_from(self, "toggle_off")
		pause_playback()
		return
	if phase >= 1.0: _set_phase(0)
	_observe(_quarter_at(phase))
	playing = true
	set_process(true)
	play_button.text = "Ⅱ 暂停"
	Sound.play_from(self, "toggle_on")


func pause_playback() -> void:
	playing = false
	set_process(false)
	play_button.text = "▶ 播放月相"


func _reset() -> void:
	if playing or not is_equal_approx(phase, 0.25): Sound.play_from(self, "reset")
	pause_playback()
	_set_phase(0.25)


func _process(delta: float) -> void:
	if not playing: return
	var previous := phase
	_set_phase(minf(1.0, phase + delta / PLAYBACK_SECONDS))
	for i in range(1,5):
		var boundary := i * 0.25
		if previous < boundary and phase >= boundary: _observe(i % 4)
	if phase >= 1.0: pause_playback()


func _set_phase(value: float) -> void:
	phase = clampf(value, 0, 1)
	_refresh()
	phase_changed.emit(phase)


func _refresh() -> void:
	orbit.set_phase(phase)
	moon_disc.material.set_shader_parameter("phase_fraction", phase)
	slider.set_value_no_signal(phase)
	age_label.text = "月龄约 %.1f 天" % (phase * LUNATION_DAYS)
	var fraction_lit := 0.5 * (1.0 - cos(TAU * phase))
	percent_label.text = "可见月面亮了约 %d%%" % roundi(fraction_lit * 100)
	var quarter := _quarter_at(phase)
	if quarter >= 0:
		phase_label.text = QUARTER_NAMES[quarter]
		_explanation.text = [
			"月球受阳光照亮的一面几乎全部背向地球。",
			"我们看到的是月球朝向地球的一面，其中一半被太阳照亮。",
			"月球受阳光照亮的一面几乎全部朝向地球。",
			"面向地球的月面约有一半明亮，此时亮在左侧。"
		][quarter]
	else:
		phase_label.text = BETWEEN_NAMES[mini(3, floori(phase * 4))]
		_explanation.text = "月球绕地球运行，我们看到的明亮部分正逐渐增大。" if phase < 0.5 else "月球绕地球运行，我们看到的明亮部分正逐渐缩小。"
	var tick := roundi(phase * 4.0) if quarter >= 0 else -1
	if tick != _selected_tick:
		if _selected_tick >= 0: phase_buttons[_selected_tick].add_theme_color_override("font_color", INK)
		if tick >= 0: phase_buttons[tick].add_theme_color_override("font_color", CYAN)
		_selected_tick = tick
