extends SceneTree

const Store = preload("res://scripts/progress_store.gd")
const STATE_PATH := "res://work/rotation-guide-test.json"
var app
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for i in range(10): await process_frame

func capture(label: String) -> void:
	if "--visual" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://work/rotation-guide-" + label + ".png")

func press_named(parent: Node, button_name: String) -> void:
	var button := parent.find_child(button_name,true,false) as BaseButton
	if button == null or not button.is_visible_in_tree() or button.disabled:
		check(false,"Unavailable action: " + button_name)
		return
	button.pressed.emit()

func run() -> void:
	create_timer(60).timeout.connect(func(): quit(2))
	DirAccess.make_dir_recursive_absolute("res://work")
	var legacy := FileAccess.open(STATE_PATH,FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"schema_version":1,"selected":"mars","visited":["mars"],"lessons":["year"],"tasks":[],"comparisons":[]}))
	legacy.close()
	root.size = Vector2i(1280,800)
	app = load("res://scenes/main.tscn").instantiate()
	app.progress.path = STATE_PATH
	app.audio.path = "res://work/rotation-guide-test-audio.cfg"
	var audio_config := ConfigFile.new()
	audio_config.set_value("audio","enabled",false)
	audio_config.save(app.audio.path)
	root.add_child(app)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await settle()
	check(app.progress.data.visited == ["mars"] and not app.progress.data.rotation_discovery.completed,"Older records migrate without losing exploration")
	app._body.get_node("HomePage").rotation_button.pressed.emit()
	var guide = app._rotation_page
	check(app.page == "rotation_guide" and app._nav_buttons.compare.button_pressed,"Home activity opens under Compare")
	await settle()
	press_named(guide,"PredictEarth")
	check(app.progress.data.rotation_discovery.prediction == "earth" and guide.playing,"Choosing a prediction starts synchronized playback")
	guide._process(1.0)
	check(guide.fraction > 0.0 and guide.fraction < 1.0,"Animation advances both planets on one clock")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var paused: float = guide.fraction
	guide._process(1.0)
	check(not guide.playing and is_equal_approx(paused,guide.fraction),"Backgrounding pauses playback")
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	guide.timeline.value = guide.timeline.max_value * 0.5
	check(not guide.playing and absf(guide.fraction - 0.5) < 0.002,"Scrubbing sets the exact paused state")
	guide.freeze_button.pressed.emit()
	check(is_equal_approx(guide.fraction,1.0) and not guide.playing,"One tap lands exactly on Earth's first revolution")
	check(is_equal_approx(guide.earth_period_days,0.99726968) and is_equal_approx(guide.mars_period_days,1.02595676),"Durations come from the app's sidereal catalog")
	await settle()
	check(app._body.get_global_rect().end.y <= app._body_scroll.get_global_rect().end.y + 2,"Tablet shows the timeline without scrolling (%s in %s)" % [app._body.get_global_rect(),app._body_scroll.get_global_rect()])
	check(is_equal_approx(guide.stage._earth_degrees,360.0) and absf(guide.stage._mars_degrees - 349.93393) < 0.0001,"Surface markers and angle readouts agree at the freeze frame")
	await capture("tablet")
	guide.play_button.pressed.emit()
	check(guide.playing and guide.fraction < 0.01,"Replay starts at the common origin")
	guide._process(20.0)
	check(not guide.playing and is_equal_approx(guide.fraction,1.0),"Large frame step still stops on the exact shared endpoint")
	guide.record_button.pressed.emit()
	await settle()
	check(guide.quiz.card.size.y < guide.quiz.size.y * 0.75,"The first judgement dialog fits its content on a tablet")
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(app.page == "rotation_guide" and not guide.quiz.visible,"Android Back dismisses the judgement before leaving the page")
	guide.record_button.pressed.emit()
	press_named(guide,"AnswerEarth")
	check(not app.progress.data.rotation_discovery.completed,"A wrong judgement earns no discovery")
	if not guide.quiz.visible: guide.record_button.pressed.emit()
	press_named(guide,"AnswerMars")
	press_named(guide,"EvidenceTogether")
	check(not app.progress.data.rotation_discovery.completed,"A correct guess without the matching evidence earns no discovery")
	press_named(guide,"EvidenceAligned")
	check(app.progress.data.rotation_discovery.completed,"Correct judgement and evidence create the discovery even after a wrong prediction")
	var saved := Store.new()
	saved.path = STATE_PATH
	saved.load_progress()
	check(saved.data.rotation_discovery == app.progress.data.rotation_discovery and saved.data.comparisons.has("rotation:earth:mars"),"Discovery, comparison credit, and original prediction survive reloading")
	press_named(guide,"ViewProgress")
	check(app.page == "progress","Completion opens the learning record")
	app._body.get_node("ProgressPage").rotation_button.pressed.emit()
	guide = app._rotation_page
	check(guide.review and is_equal_approx(guide.fraction,1.0) and not guide.playing,"Review opens the recorded freeze frame")
	root.size = Vector2i(390,844)
	await settle()
	check(app._body.size.x <= app._body_scroll.size.x + 1,"Mobile layout stays within the viewport")
	await capture("phone")
	app._body_scroll.scroll_vertical = 100000
	await settle()
	check(app._body_scroll.get_global_rect().intersects(guide.timeline.get_global_rect()),"Timeline is reachable on a phone")
	app._go_back()
	check(app.page == "progress","Back from review returns to progress")
	app._reset_learning()
	check(app.progress.data.rotation_discovery == {"prediction":"","completed":false},"Reset also clears the discovery and prediction")
	app.navigate("compare")
	app._compare_mode_from_ui("rotation")
	var link: LinkButton = app._comparison_heading.find_children("*","LinkButton",true,false)[0]
	link.pressed.emit()
	press_named(app._rotation_page,"PredictObserve")
	app._go_back()
	check(app.page == "compare" and app._compare_mode == "rotation","Free comparison keeps its mode after an activity")
	app.navigate("progress")
	app._body.get_node("ProgressPage").recommended_button.pressed.emit()
	check(app.page == "rotation_guide" and app._rotation_page.prediction == "observe" and not app._rotation_page.review,"An unfinished observation resumes from Progress without requiring a guess")
	app.queue_free()
	await settle()
	await create_timer(0.1).timeout
	for path in [STATE_PATH,"res://work/rotation-guide-test-audio.cfg"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("PASS: guided prediction, synchronized rotation, pause/seek/replay, judgement, persisted review and responsive layout" if failures.is_empty() else str(failures))
	quit(0 if failures.is_empty() else 1)
