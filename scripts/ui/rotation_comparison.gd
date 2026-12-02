extends VBoxContainer

signal prediction_chosen(value: String)
signal discovery_recorded
signal progress_requested

const Style = preload("res://scripts/ui/visual_style.gd")
const Audio = preload("res://scripts/ui_audio.gd")
const QuizStyle = preload("res://scripts/ui/quiz_style.gd")
const Stage = preload("res://scripts/ui/rotation_stage.gd")
const Quiz = preload("res://scripts/ui/quiz_overlay.gd")
const PLAY_SECONDS := 8.0
const CYAN := Color("68edfa")
const GOLD := Color("ffc159")
const INK := Color("e9f2ff")
const MUTED := Color("aec5da")

var earth_period_days: float
var mars_period_days: float
var prediction := ""
var review := false
var fraction := 0.0
var playing := false

var stage: Stage
var timeline: HSlider
var play_button: Button
var freeze_button: Button
var record_button: Button
var quiz: Quiz
var _title: Label
var _status: Label
var _heading: BoxContainer
var _columns: BoxContainer
var _playback: BoxContainer
var _predict: VBoxContainer
var _evidence: VBoxContainer
var _elapsed: Label
var _prompt: Label
var _periods: VBoxContainer
var _wrong_hint: Label
var _end_caption: Label

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_heading = BoxContainer.new()
	_heading.add_theme_constant_override("separation", 16)
	add_child(_heading)
	_title = _label(_heading, "地球和火星，谁自转一圈更久？", 34)
	_status = _label(_heading, "", 15, MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.add_theme_stylebox_override("normal", Style.box(Color("142a3b"), 14, 6))
	_columns = BoxContainer.new()
	_columns.add_theme_constant_override("separation", 12)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_columns)
	stage = Stage.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 2.25
	_columns.add_child(stage)
	var side := _panel(_columns, 18)
	_build_prediction(side)
	_build_evidence(side)
	_build_playback()
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	quiz = Quiz.new()
	layer.add_child(quiz)
	quiz.set_heading("记录我的判断")
	resized.connect(_adapt)
	_adapt()
	fraction = 1.0 if review else 0.0
	set_process(false)
	_refresh()

func _panel(parent: Node, padding: int) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_theme_stylebox_override("panel", Style.box(Color("071625e6"), 16, padding))
	parent.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	frame.add_child(box)
	return box

func _label(parent: Node, caption: String, font_size: int, color := INK) -> Label:
	var result := Label.new()
	result.text = caption
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	parent.add_child(result)
	return result

func _button(parent: Node, caption: String, action: Callable, id: String, accent := CYAN) -> Button:
	var result := Button.new()
	result.name = id
	result.text = caption
	result.accessibility_name = caption
	result.custom_minimum_size.y = 44
	result.mouse_filter = Control.MOUSE_FILTER_PASS
	result.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "hover", "pressed", "focus"]:
		var skin := Style.box(Color("0b2335") if state == "normal" else Color("14374b"), 12, 8)
		skin.border_color = accent.darkened(.40) if state == "normal" else accent
		if state == "focus":
			skin.set_border_width_all(2)
		result.add_theme_stylebox_override(state, skin)
	result.add_theme_color_override("font_color", accent)
	result.pressed.connect(action)
	parent.add_child(result)
	return result

func _build_prediction(parent: Node) -> void:
	_predict = VBoxContainer.new()
	_predict.add_theme_constant_override("separation", 12)
	parent.add_child(_predict)
	_label(_predict, "先猜一猜", 26)
	_label(_predict, "从同一起点同时出发，哪颗行星更晚转满一圈？", 18)
	_button(_predict, "地球", _choose_prediction.bind("earth"), "PredictEarth")
	_button(_predict, "火星", _choose_prediction.bind("mars"), "PredictMars", GOLD)
	_button(_predict, "先看看", _choose_prediction.bind("observe"), "PredictObserve", MUTED)

func _build_evidence(parent: Node) -> void:
	_evidence = VBoxContainer.new()
	_evidence.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_evidence.add_theme_constant_override("separation", 12)
	parent.add_child(_evidence)
	_label(_evidence, "这一刻", 25)
	_elapsed = _label(_evidence, "", 36, CYAN)
	_label(_evidence, "共同经过的时间", 16, MUTED)
	_periods = VBoxContainer.new()
	_periods.add_theme_constant_override("separation", 8)
	_evidence.add_child(_periods)
	_periods.add_child(HSeparator.new())
	_label(_periods, "自转一圈用时", 20)
	_metric("地球", earth_period_days, CYAN)
	_metric("火星", mars_period_days, GOLD)
	_prompt = _label(_evidence, "", 17)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_evidence.add_child(spacer)
	record_button = _button(_evidence, "记录我的判断  →", _open_judgment, "RecordJudgment")

func _metric(caption: String, period: float, color: Color) -> void:
	var row := HBoxContainer.new()
	_periods.add_child(row)
	_label(row, caption, 18, color).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(row, _duration(period), 18).autowrap_mode = TextServer.AUTOWRAP_OFF

func _build_playback() -> void:
	var controls := _panel(self, 10)
	_playback = BoxContainer.new()
	_playback.add_theme_constant_override("separation", 16)
	controls.add_child(_playback)
	play_button = _button(_playback, "▶  开始播放", _toggle_playback, "Play")
	play_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tracks := VBoxContainer.new()
	tracks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tracks.add_theme_constant_override("separation", 0)
	_playback.add_child(tracks)
	timeline = HSlider.new()
	timeline.name = "Timeline"
	timeline.min_value = 0.0
	timeline.max_value = 1.0
	timeline.step = .0025
	timeline.self_modulate = CYAN
	timeline.custom_minimum_size.y = 34
	timeline.accessibility_name = "双星自转进度"
	timeline.scrollable = false
	var track := Style.box(Color("223b50"), 4, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	timeline.add_theme_stylebox_override("slider", track)
	var filled: StyleBoxFlat = track.duplicate()
	filled.bg_color = CYAN
	for state in ["grabber_area", "grabber_area_highlight"]:
		timeline.add_theme_stylebox_override(state, filled)
	timeline.value_changed.connect(_seek)
	timeline.drag_started.connect(pause_playback)
	Audio.bind_slider(timeline)
	tracks.add_child(timeline)
	var ticks := HBoxContainer.new()
	tracks.add_child(ticks)
	_label(ticks, "同时出发", 14, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	freeze_button = _button(ticks, "停在地球转满一圈", _freeze, "Freeze")
	freeze_button.add_theme_font_size_override("font_size", 14)
	_end_caption = _label(ticks, "地球转满一圈", 15, CYAN)
	_end_caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	_end_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_end_caption.custom_minimum_size.y = freeze_button.custom_minimum_size.y

func _adapt() -> void:
	var phone := size.x < 760
	_columns.vertical = phone
	# Stretch ratios refer to height when stacked, so retain natural stage/guide heights.
	stage.size_flags_vertical = Control.SIZE_FILL if phone else Control.SIZE_EXPAND_FILL
	_columns.size_flags_vertical = Control.SIZE_FILL if phone else Control.SIZE_EXPAND_FILL
	_heading.vertical = size.x < 560
	_heading.add_theme_constant_override("separation", 4 if _heading.vertical else 16)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _heading.vertical else Control.SIZE_SHRINK_BEGIN
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _heading.vertical else TextServer.AUTOWRAP_OFF
	_title.add_theme_font_size_override("font_size", 25 if phone else 34)
	_elapsed.add_theme_font_size_override("font_size", 31 if size.x < 1020 else 46)
	_evidence.add_theme_constant_override("separation", 11 if phone else 16)
	_playback.vertical = size.x < 460

func _duration(days: float) -> String:
	var minutes := roundi(days * 24 * 60)
	return "%d 小时 %02d 分" % [floori(minutes / 60.0), minutes % 60]

func _choose_prediction(value: String) -> void:
	if not prediction.is_empty() or review:
		return
	prediction = value
	prediction_chosen.emit(value)
	Audio.play_from(self, "select")
	_set_playing(true)
	play_button.grab_focus()

func _toggle_playback() -> void:
	if prediction.is_empty() and not review:
		return
	if fraction >= 1.0:
		fraction = 0.0
	Audio.play_from(self, "toggle_off" if playing else "toggle_on")
	_set_playing(not playing)

func _set_playing(enabled: bool) -> void:
	playing = enabled
	set_process(enabled)
	_refresh()

func pause_playback() -> void:
	if playing:
		_set_playing(false)

func _freeze() -> void:
	if (prediction.is_empty() and not review) or fraction >= 1.0:
		return
	fraction = 1.0
	_set_playing(false)
	Audio.play_from(self, "adjust")

func _seek(value: float) -> void:
	if prediction.is_empty() and not review:
		return
	fraction = clampf(value, 0.0, 1.0)
	_set_playing(false)

func _process(delta: float) -> void:
	if not playing:
		return
	fraction = minf(1.0, fraction + delta / PLAY_SECONDS)
	if fraction >= 1.0:
		_set_playing(false)
	else:
		_refresh()

func _refresh() -> void:
	var predicting := prediction.is_empty() and not review
	var at_end := fraction >= 1.0
	stage.set_angles(360.0 * fraction, 360.0 * fraction * earth_period_days / mars_period_days)
	timeline.set_value_no_signal(fraction)
	timeline.editable = not predicting
	_predict.visible = predicting
	_evidence.visible = not predicting
	_periods.visible = at_end
	play_button.disabled = predicting
	freeze_button.disabled = predicting or at_end
	freeze_button.visible = not at_end
	_end_caption.visible = at_end
	record_button.visible = at_end
	record_button.text = "查看我的发现  →" if review else "记录我的判断  →"
	record_button.accessibility_name = record_button.text
	_status.text = "待预测" if predicting else ("播放中" if playing else "已暂停")
	_elapsed.text = _duration(earth_period_days * fraction)
	_prompt.text = "观察火星的标记，它回到起点了吗？" if at_end else "观察地表标记与起点的位置。"
	if at_end:
		play_button.text = "▷  重新播放"
	elif playing:
		play_button.text = "Ⅱ  暂停"
	else:
		play_button.text = "▷  继续播放" if fraction > 0.0 else "▷  开始播放"
	play_button.accessibility_name = play_button.text

func _clear_quiz() -> void:
	for child in quiz.content.get_children():
		quiz.content.remove_child(child)
		child.queue_free()
	_wrong_hint = null

func _open_judgment() -> void:
	if fraction < 1.0:
		return
	Audio.play_from(self, "tap")
	if review:
		_show_discovery()
		return
	_clear_quiz()
	_label(quiz.content, "根据这一刻的观察，谁自转一圈更久？", 22)
	var first := _option("地球", 0, "AnswerEarth", _wrong.bind("再看看哪颗行星的标记还没有回到起点。"))
	_option("火星", 1, "AnswerMars", _open_evidence)
	_add_retry()
	quiz.present()
	first.grab_focus()

func _option(caption: String, i: int, id: String, action: Callable) -> Button:
	var btn := _button(quiz.content, caption, action, id)
	QuizStyle.option(btn, i)
	return btn

func _add_retry() -> void:
	_wrong_hint = _label(quiz.content, "", 17)
	_wrong_hint.hide()
	_button(quiz.content, "返回再观察", quiz.dismiss, "Reobserve", MUTED)

func _wrong(message: String) -> void:
	_wrong_hint.text = message
	QuizStyle.feedback(_wrong_hint, false)
	_wrong_hint.show()
	quiz.arrange()
	quiz.call_deferred("arrange")
	Audio.play_from(self, "retry")

func _open_evidence() -> void:
	Audio.play_from(self, "select")
	_clear_quiz()
	_label(quiz.content, "哪个现象支持你的判断？", 22)
	var first := _option("两颗行星的地表标记同时回到起点。", 0, "EvidenceTogether", _wrong.bind("把两个实心标记分别和各自的空心起点对照。"))
	_option("地球的标记回到起点时，火星的还差一点。", 1, "EvidenceAligned", _record)
	_add_retry()
	quiz.present()
	first.grab_focus()

func _record() -> void:
	if not review:
		review = true
		discovery_recorded.emit()
		Audio.play_from(self, "complete")
		_refresh()
	_show_discovery()

func _show_discovery() -> void:
	_clear_quiz()
	_label(quiz.content, "我的发现", 25, CYAN)
	if prediction in ["earth", "mars"]:
		_label(quiz.content, "我最初猜的是" + ("地球" if prediction == "earth" else "火星") + "。", 17, MUTED)
	var remaining := 360.0 * (1.0 - earth_period_days / mars_period_days)
	_label(quiz.content, "地球已经转满一圈，火星还差 %.1f°。火星自转一圈用时更久。" % remaining, 20)
	var next := _button(quiz.content, "前往学习进度  →", _open_progress, "ViewProgress")
	_button(quiz.content, "回看这一刻", quiz.dismiss, "ReviewFrame", MUTED)
	quiz.present()
	next.grab_focus()

func _open_progress() -> void:
	Audio.play_from(self, "navigate")
	progress_requested.emit()

func dismiss_overlay() -> bool:
	if quiz.visible:
		quiz.dismiss()
		return true
	return false
