extends MarginContainer

signal compare_requested
signal explore_requested

const Style := preload("res://scripts/ui/visual_style.gd")
const Skins := preload("res://scripts/ui/compare_controls.gd")
const Sound := preload("res://scripts/ui_audio.gd")

var article: Dictionary
var scroll: ScrollContainer
var _rail := Control.new()
var _toc := VBoxContainer.new()
var _picker := OptionButton.new()
var _cover := TextureRect.new()
var _header := BoxContainer.new()
var _heading: Label
var _chapters: Array[Label] = []
var _entries: Array[Button] = []
var _active := -1

func _ready() -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 20)
	add_child(page)
	var hero := _panel(page)
	hero.add_child(_header)
	_header.add_theme_constant_override("separation", 18)
	var cover_path := "res://assets/knowledge_earth/earth.webp"
	_cover.texture = load(cover_path) if ResourceLoader.exists(cover_path) else preload("res://assets/thumbnails/earth.png")
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_cover)
	var intro := VBoxContainer.new()
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.add_child(intro)
	_text(intro, "地球知识卡", 15, Style.ACCENT)
	_heading = _text(intro, article.title, 30)
	_text(intro, article.intro, 18)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	page.add_child(columns)
	_rail.custom_minimum_size.x = 216
	columns.add_child(_rail)
	_rail.add_child(_toc)
	_toc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toc.add_theme_constant_override("separation", 4)
	_text(_toc, "章节目录", 18, Style.ACCENT)
	var group := ButtonGroup.new()
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 16)
	columns.add_child(column)
	_picker.accessibility_name = "选择章节"
	_picker.custom_minimum_size.y = 48
	_picker.fit_to_longest_item = false
	Skins.option(_picker)
	column.add_child(_picker)
	_picker.item_selected.connect(_jump_to)
	for index in range(article.chapters.size()):
		var chapter: Dictionary = article.chapters[index]
		var caption := "%02d  %s" % [index + 1, chapter.title]
		_picker.add_item(caption)
		var entry := _button(_toc, caption)
		entry.toggle_mode = true
		entry.button_group = group
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.add_theme_font_size_override("font_size", 16)
		entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.pressed.connect(_jump_to.bind(index))
		_entries.append(entry)
		_add_chapter(column, chapter, index)

	var actions := HFlowContainer.new()
	column.add_child(actions)
	var compare := _button(actions, "与木星比较", "primary")
	compare.pressed.connect(func():
		Sound.play_from(self, "navigate")
		compare_requested.emit())
	_button(actions, "返回行星探索").pressed.connect(explore_requested.emit)
	scroll.resized.connect(_adapt)
	scroll.get_v_scroll_bar().value_changed.connect(_track_reading, CONNECT_DEFERRED)
	_rail.resized.connect(_track_reading)
	_adapt()
	_track_reading.call_deferred()

func _add_chapter(parent: Container, chapter: Dictionary, index: int) -> void:
	var card := _panel(parent)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 14)
	card.add_child(text)
	var marker := _text(text, "第 %d 章" % (index + 1), 15, Style.ACCENT)
	_chapters.append(marker)
	_text(text, chapter.title, 25)
	for paragraph in chapter.paragraphs:
		_text(text, paragraph, 19)
	var path: String = chapter.get("image", "")
	if not path.is_empty() and ResourceLoader.exists(path):
		var figure := TextureRect.new()
		figure.texture = load(path)
		figure.expand_mode = TextureRect.EXPAND_FIT_HEIGHT_PROPORTIONAL
		figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_child(figure)
		if not chapter.get("caption", "").is_empty():
			_text(text, chapter.caption, 15, Color("b4c9dc"))
	_text(text, "本章来源（联网）", 15, Color("a1b7ce"))
	var links := VBoxContainer.new()
	links.add_theme_constant_override("separation", 0)
	text.add_child(links)
	for source in chapter.sources:
		var link := Button.new()
		link.text = source.label
		link.flat = true
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		link.custom_minimum_size.y = 44
		link.add_theme_font_size_override("font_size", 16)
		link.add_theme_color_override("font_color", Style.ACCENT)
		link.mouse_filter = Control.MOUSE_FILTER_PASS
		link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		link.pressed.connect(_open_source.bind(source.url))
		links.add_child(link)

func _panel(parent: Container) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.box(Color("091a29ec"), 18, 20))
	parent.add_child(panel)
	return panel

func _text(parent: Container, value: String, font_size: int, ink := Color("e4edf8")) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_constant_override("line_spacing", 5)
	parent.add_child(label)
	return label

func _button(parent: Container, caption: String, kind := "secondary") -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Skins.button(button, kind)
	parent.add_child(button)
	return button

func _adapt() -> void:
	var narrow := scroll.size.x < 820
	_rail.visible = not narrow
	_picker.visible = narrow
	_header.vertical = scroll.size.x < 600
	_cover.custom_minimum_size = Vector2(122, 120) if _header.vertical else Vector2(198, 180)
	_heading.add_theme_font_size_override("font_size", 26 if narrow else 32)
	var margin := maxi(0, floori((scroll.size.x - 1040) * 0.5))
	add_theme_constant_override("margin_left", margin)
	add_theme_constant_override("margin_right", margin)
	_track_reading.call_deferred()

func _jump_to(index: int) -> void:
	var distance := _chapters[index].global_position.y - scroll.global_position.y - 16
	scroll.scroll_vertical += roundi(distance)
	Sound.play_from(self, "select")
	_track_reading.call_deferred()

func _track_reading(_position := 0.0) -> void:
	if not is_inside_tree() or _chapters.is_empty(): return
	var top := scroll.global_position.y
	_toc.position.y = clampf(top - _rail.global_position.y + 8, 0, maxf(0, _rail.size.y - _toc.size.y))
	var index := 0
	for i in range(1, _chapters.size()):
		if _chapters[i].global_position.y > top + 24: break
		index = i
	if index == _active: return
	_active = index
	_picker.select(index)
	for i in range(_entries.size()):
		_entries[i].set_pressed_no_signal(i == index)
		Skins.button(_entries[i], "active" if i == index else "secondary")

func _open_source(url: String) -> void:
	Sound.play_from(self, "navigate")
	OS.shell_open(url)
