extends SceneTree

const Store = preload("res://scripts/progress_store.gd")
const STATE_PATH := "res://work/moon-lab-test-progress.json"
var app
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(10): await process_frame

func button_named(parent: Node, caption: String) -> Button:
	for node in parent.find_children("*","Button",true,false):
		if node.text == caption: return node
	return null

func capture(label: String) -> void:
	if "--visual" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://work/moon-lab-" + label + ".png")

func drag_moon(orbit: Control) -> void:
	var start: Vector2 = orbit.global_position + orbit.moon_center
	var finish: Vector2 = orbit.global_position + orbit.orbit_center + Vector2.DOWN * orbit.orbit_radius
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = start
	press.pressed = true
	root.push_input(press,true)
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.relative = finish - start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = finish
	root.push_input(release,true)

# A correct percentage alone would miss a reversed light direction in the shader.
func check_lit_side(disc: ColorRect, right_is_lit: bool) -> void:
	if "--visual" not in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var rect := disc.get_global_rect()
	var left := Vector2i(rect.get_center() - Vector2.RIGHT * rect.size.x * 0.23)
	var right := Vector2i(rect.get_center() + Vector2.RIGHT * rect.size.x * 0.23)
	var diff := image.get_pixelv(right).get_luminance() - image.get_pixelv(left).get_luminance()
	check((diff if right_is_lit else -diff) > 0.12,"Rendered lunar disk lights the expected half at quadrature")

func run() -> void:
	create_timer(60).timeout.connect(func(): quit(2))
	DirAccess.make_dir_recursive_absolute("res://work")
	root.size = Vector2i(1280,800)
	var legacy := FileAccess.open(STATE_PATH,FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"schema_version":1,"selected":"earth","visited":["earth"],"lessons":["day","year","seasons"]}))
	legacy.close()
	app = load("res://scenes/main.tscn").instantiate()
	app.progress.path = STATE_PATH
	app.audio.path = "res://work/moon-lab-test-audio.cfg"
	var config := ConfigFile.new()
	config.set_value("audio","enabled",false)
	config.save(app.audio.path)
	root.add_child(app)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await settle()
	check(app._body.get_node("HomePage").lesson_label.text.contains("3 / 4"),"Old learning records show the fourth experiment as available")
	app._nav_buttons.lab.pressed.emit()
	var tab := button_named(app._body,"月相变化")
	check(tab != null,"The fourth experiment is reachable from the lab")
	if tab == null:
		quit(1)
		return
	tab.pressed.emit()
	await settle()
	var lab = app._moon_lab
	await settle()
	check(app.page == "lab" and is_equal_approx(lab.phase,0.25),"First visit opens the design's paused first-quarter scene")
	check(lab.phase_label.text == "上弦月" and lab.percent_label.text.contains("50%") and lab.age_label.text.contains("7.4"),"Both observatories open at first quarter, age 7.4 days and half lit")
	check(not lab.playing and not app.progress.data.lessons.has("moon"),"Opening the page does not award completion")
	check(app._body.get_global_rect().end.y <= app._body_scroll.get_global_rect().end.y + 2,"Landscape tablet fits the controls on the first screen")
	await capture("tablet")
	await check_lit_side(lab.moon_disc,true)
	drag_moon(lab.orbit)
	await settle()
	check(is_equal_approx(lab.phase,0.75) and lab.phase_label.text == "下弦月","Dragging the moon to the bottom of the orbit selects the waning quarter")
	await check_lit_side(lab.moon_disc,false)
	lab.slider.value = lab.slider.max_value * 0.125
	check(is_equal_approx(lab.phase,0.125) and lab.percent_label.text.contains("15%"),"The timeline updates the illuminated portion continuously")
	lab.play_button.pressed.emit()
	lab._process(0.25)
	check(lab.playing and lab.phase > 0.125,"Playback advances continuously from the selected lunar age")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var previous: float = lab.phase
	lab._process(0.5)
	check(not lab.playing and is_equal_approx(lab.phase,previous),"Suspending freezes the simulation")
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app._open_lesson("year")
	button_named(app._body,"月相变化").pressed.emit()
	await settle()
	lab = app._moon_lab
	check(is_equal_approx(lab.phase,previous) and not lab.playing,"Switching experiments preserves the current observation")
	lab.phase_buttons[2].pressed.emit()
	check(lab.phase_label.text == "满月" and lab.percent_label.text.contains("100%"),"Full moon readout")
	lab.phase_buttons[4].pressed.emit()
	check(is_equal_approx(lab.phase,1.0) and lab.phase_label.text == "新月" and lab.age_label.text.contains("29.5"),"Last new moon is at the end of a synodic month")
	lab.phase_buttons[1].pressed.emit()
	var stored := Store.new()
	stored.path = STATE_PATH
	stored.load_progress()
	check(stored.data.lessons.size() == 4 and stored.data.lessons.has("moon"),"Observation credit persists alongside the three older lessons")
	lab.reset_button.pressed.emit()
	check(not lab.playing and is_equal_approx(lab.phase,0.25) and app.progress.data.lessons.size() == 4,"Reset restores the initial view and preserves earned credit")
	app.navigate("progress")
	app._body.get_node("ProgressPage").lesson_buttons[3].pressed.emit()
	await settle()
	lab = app._moon_lab
	check(lab != null and app._nav_buttons.lab.button_pressed,"The progress card reopens the moon experiment")
	root.size = Vector2i(390,844)
	await settle()
	check(app._body.size.x <= app._body_scroll.size.x+1,"Phone layout fits the viewport")
	await capture("phone")
	app._body_scroll.scroll_vertical = 100000
	await settle()
	check(app._body_scroll.get_global_rect().intersects(lab.reset_button.get_global_rect()),"Phone users can reach playback controls")
	app._reset_learning()
	app._open_lesson("moon")
	lab = app._moon_lab
	check(lab.visited_quarters.is_empty() and not app.progress.data.lessons.has("moon"),"Resetting learning clears moon progress")
	lab.play_button.pressed.emit()
	lab._process(25.0)
	check(not lab.playing and lab.phase == 1.0 and app.progress.data.lessons == ["moon"],"Playback counts crossed phases and stops at the next new moon even across a delayed frame")
	lab.play_button.pressed.emit()
	check(lab.playing and lab.phase == 0.0,"Replaying a finished month starts at the first new moon")
	lab.phase_buttons[1].pressed.emit()
	check(not lab.playing and app.progress.data.lessons == ["moon"],"Picking a phase pauses playback and keeps credit unique")
	app.queue_free()
	await settle()
	await create_timer(0.1).timeout
	for path in [STATE_PATH,"res://work/moon-lab-test-audio.cfg"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("PASS: Moon observation, quarter lighting, shared time, learning records, navigation and layout" if failures.is_empty() else str(failures))
	quit(0 if failures.is_empty() else 1)
