extends SceneTree
## End-to-end run with a simple keyboard bot: title, story, practice level, the three
## crossings and the finish card. The bot plays through the real input actions.
## Run with: godot --headless --fixed-fps 60 --path . --script res://tests/test_playthrough.gd

const Rules := preload("res://scripts/tightrope_rules.gd")
const MAX_SECONDS := 420.0
const RUN_SEED := 77

var game: Node
var hud: GameHUD
var frames := 0
var elapsed := 0.0
var failures: Array[String] = []
var one_shot: Array[StringName] = []
var held := 0
var pending := 0
var last_window := ""
var answered := false
var since_step := 1.0
var foot := "left"
var wait := 0
var saw_story := false
var saw_practice := false
var lessons_seen: Array[String] = []
var toasts_seen: Array[String] = []
var practice_missed_gust := false
var practice_fall_step := -1
var practice_fall_checked := false
var practice_arrows := {"gust": false, "birds": false}
var practice_callout := false
var run_started := false
var run_arrows := {1: 0.0, 2: 0.0, 3: 0.0}
var run_callout := false
var sabotage := 0
var fall_card_checked := false
var marker_seen := false
var marker_passed := false
var finished := false


func _initialize() -> void:
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		printerr("FAIL: main scene cannot be loaded")
		quit(1)


func _check(condition: bool, description: String) -> void:
	if not condition and not failures.has(description):
		failures.append(description)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	one_shot.append(action)


func _set_lean(direction: int) -> void:
	if direction == held:
		return
	if held != 0:
		Input.action_release("lean_left" if held < 0 else "lean_right")
	if direction != 0:
		Input.action_press("lean_left" if direction < 0 else "lean_right")
	held = direction


func _process(delta: float) -> bool:
	frames += 1
	elapsed += delta
	for action in one_shot:
		Input.action_release(action)
	one_shot.clear()
	if frames == 1:
		get_root().size = Vector2i(1152, 648)
	if frames < 4:
		return false
	if game == null:
		game = current_scene
		hud = game.get("hud")
		var run_seed := RUN_SEED
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--seed="):
				run_seed = int(argument.substr(7))
		game.set("rules_seed", run_seed)
		_check(hud.call("is_title_visible"), "the game opens on the title screen")
	if elapsed > MAX_SECONDS:
		_check(false, "the bot did not finish within %d seconds (mode %s, tower %d, step %d, lesson %s)" % [int(MAX_SECONDS), game.get("mode"), game.get("rules").tower, game.get("rules").step, game.get("rules").lesson_kind()])
		return _finish()
	var rules: TightropeRules = game.get("rules")
	var toast: Label = hud.get("_toast")
	if toast.visible and not toasts_seen.has(toast.text):
		toasts_seen.append(toast.text)
	wait = maxi(0, wait - 1)
	match String(game.get("mode")):
		"intro":
			if frames > 40 and wait == 0:
				_tap("skip_intro")
				wait = 20
		"story":
			saw_story = true
			_check(hud.call("is_story_visible") and not hud.call("is_title_visible"), "the story screen replaces the title")
			var story_rect := (hud.get("_story") as Control).get_global_rect()
			var banner_rect := (hud.get_child(0).get_node("Top Banner") as Control).get_global_rect()
			var view := get_root().get_visible_rect()
			_check(not story_rect.intersects(banner_rect) and view.encloses(story_rect), "the story screen fits on screen clear of the status banner")
			if wait == 0:
				_tap("skip_intro")
				wait = 20
		"walking":
			if rules.practice:
				_play_practice(rules, delta)
			elif rules.state == "won":
				return _check_finish(rules)
			else:
				_play_run(rules, delta)
	return false


## Keyboard-style balance: lean is all or nothing, and an answer needs a fresh press.
func _balance(rules: TightropeRules, wrong_answer: bool = false, answer_after: float = 0.0) -> void:
	var window := ""
	var answer := 0
	var window_age := 0.0
	if rules.wind_phase == "react":
		window = "gust%d" % rules.wind_attempts
		answer = -rules.wind_flag_side
		window_age = Rules.WIND_RESPONSE_TIME - rules.wind_timer
	elif rules.bird_phase == "warn":
		window = "bird%d" % rules.lesson_events
		answer = rules.bird_dir
		window_age = Rules.BIRD_WARN - rules.bird_timer
	if window != last_window:
		last_window = window
		answered = false
	var desired := 0
	var predicted := rules.tilt + 0.42 * rules.tilt_vel + 0.22 * rules.push
	if predicted > 0.10:
		desired = -1
	elif predicted < -0.10:
		desired = 1
	if window != "" and not answered and window_age >= answer_after:
		if wrong_answer:
			answer = -answer
		if held != 0 and pending == 0:
			pending = answer
			desired = 0
		else:
			desired = answer
			pending = 0
			answered = true
	_set_lean(desired)


func _lean_arrows_ok(rules: TightropeRules) -> bool:
	var arrows: Control = hud.get("_lean_arrows")
	if not arrows.visible:
		return false
	var expected := 0
	if rules.wind_phase == "react":
		expected = -rules.wind_flag_side
	elif rules.bird_phase == "warn":
		expected = rules.bird_dir
	_check(expected == 0 or hud.get("_lean_direction") == expected, "lean arrows point the way to lean")
	return expected != 0


func _play_practice(rules: TightropeRules, delta: float) -> void:
	if not saw_practice:
		saw_practice = true
		_check(not hud.call("is_story_visible") and rules.lesson_kind() == "step", "the practice level starts after the story")
	var lesson_panel: Control = hud.get("_lesson")
	var kind := rules.lesson_kind()
	if not lessons_seen.has(kind):
		lessons_seen.append(kind)
	if rules.state == "falling":
		_set_lean(0)
		if practice_fall_step < 0:
			practice_fall_step = rules.step
		_check(not (hud.get("_fall_card") as Control).visible, "practice falls do not show the run's fall card")
		return
	if practice_fall_step >= 0 and not practice_fall_checked:
		practice_fall_checked = true
		_check(rules.step == practice_fall_step and rules.on_rope and is_equal_approx(game.get("visual_z"), Rules.step_z(1, practice_fall_step)), "a practice fall puts the player back at the same step")
	if frames % 30 == 0:
		_check(lesson_panel.visible and (hud.get("_lesson_prompt") as Label).text.length() > 10, "the practice prompt stays on screen")
		var prompt_rect := lesson_panel.get_global_rect()
		_check(get_root().get_visible_rect().encloses(prompt_rect) and prompt_rect.size.y < 130.0, "the practice prompt fits on screen in a short panel")
	if kind == "step":
		since_step += delta
		if since_step > 0.6 and rules.step < Rules.PRACTICE_STEP_GOAL:
			_tap("step_left" if foot == "left" else "step_right")
			foot = "right" if foot == "left" else "left"
			since_step = 0.0
		return
	# Miss the first practice gust on purpose to check that a fall costs nothing.
	var miss_now := kind == "gust" and not practice_missed_gust
	if miss_now and rules.wind_phase == "blow":
		practice_missed_gust = true
	_balance(rules, miss_now)
	if kind == "gust" or kind == "birds":
		if _lean_arrows_ok(rules):
			practice_arrows[kind] = true
			_check(is_equal_approx(hud.get("_lean_strength"), 1.0), "practice arrows are at full strength")
	if kind == "tension" and rules.lesson_pause <= 0.0:
		if (hud.get("_tension_callout") as Control).visible:
			practice_callout = true
		if rules.tension >= Rules.TENSION_WARNING_START + 0.08:
			_tap("release")


func _play_run(rules: TightropeRules, delta: float) -> void:
	if not run_started:
		run_started = true
		_set_lean(0)
		_check(lessons_seen == ["step", "balance", "gust", "birds", "tension"], "the practice ran its five lessons in order: %s" % [lessons_seen])
		_check(rules.time < 1.0 and rules.falls == 0 and rules.tower == 1 and rules.step == 0, "the run starts fresh after the practice")
		_check(not (hud.get("_lesson") as Control).visible, "the practice prompt is gone in the run")
	var fall_card: Control = hud.get("_fall_card")
	var marker: Node3D = game.get("best_marker")
	if rules.state == "falling":
		_set_lean(0)
		if sabotage == 1:
			sabotage = 2
		if sabotage == 2 and not fall_card_checked:
			fall_card_checked = true
			var best: Array = game.get("best_steps")
			_check(fall_card.visible and (hud.get("_fall_title") as Label).text == "YOU REACHED STEP 5 OF %d" % Rules.STEPS_PER_TOWER and best[0] == 5, "a fall shows how far the player got: %s" % (hud.get("_fall_title") as Label).text)
		return
	if marker.visible:
		marker_seen = true
		var best_now: Array = game.get("best_steps")
		_check(rules.step < best_now[rules.tower - 1] and absf(marker.position.z - Rules.step_z(rules.tower, best_now[rules.tower - 1])) < 0.01, "the best marker sits on the rope at the best step")
	elif marker_seen and rules.tower == 1 and rules.step >= 5:
		marker_passed = true
	# One deliberate fall on the first rope to check the fall card and the marker.
	if sabotage == 0 and rules.tower == 1 and rules.step == 5 and rules.on_rope and rules.wind_phase == "rest":
		sabotage = 1
	if sabotage == 1:
		_set_lean(1)
		return
	# On the second crossing the arrows are a late hint, so the bot answers slowly there.
	_balance(rules, false, 0.5 if rules.tower == 2 else 0.0)
	if _lean_arrows_ok(rules):
		run_arrows[rules.tower] = maxf(run_arrows[rules.tower], hud.get("_lean_strength"))
	if rules.tension_enabled():
		if (hud.get("_tension_callout") as Control).visible:
			run_callout = true
			_check(rules.tension >= Rules.TENSION_WARNING_START, "the tension warning only shows from the yellow range")
		if rules.tension >= Rules.TENSION_WARNING_START + 0.08:
			_tap("release")
	since_step += delta
	var calm := absf(rules.tilt) < 0.3 and absf(rules.tilt_vel) < 0.6 and rules.wind_phase == "rest" and rules.bird_phase != "warn"
	if since_step > 0.6 and (calm or not rules.on_rope) and game.get("step_duration") <= 0.0:
		_tap("step_left" if foot == "left" else "step_right")
		foot = "right" if foot == "left" else "left"
		since_step = 0.0


func _check_finish(rules: TightropeRules) -> bool:
	if finished:
		return false
	# Give the last step a moment to land and the finish card to open.
	if game.get("step_duration") > 0.0:
		return false
	finished = true
	_set_lean(0)
	var win: Control = hud.get("_win")
	var best: Array = game.get("best_steps")
	_check(win.visible and (hud.get("_win_text") as Label).text.contains("Falls: %d" % rules.falls), "the finish card opens with the time and falls")
	_check(rules.falls >= 1, "the deliberate fall was counted")
	_check(best == [Rules.STEPS_PER_TOWER, Rules.STEPS_PER_TOWER, Rules.STEPS_PER_TOWER], "every rope is marked as crossed: %s" % [best])
	_check(not (game.get("best_marker") as Node3D).visible and not (hud.get("_lean_arrows") as Control).visible and not (hud.get("_tension_callout") as Control).visible, "run helpers are hidden on the finish card")
	return _finish()


func _finish() -> bool:
	_set_lean(0)
	_check(saw_story, "the story screen was shown")
	_check(saw_practice and practice_missed_gust and practice_fall_checked, "the practice level ran, including a missed gust that cost nothing")
	_check(practice_arrows["gust"] and practice_arrows["birds"], "practice showed lean arrows for the flag and the birds")
	_check(practice_callout, "practice showed the tension warning beside the stuntman")
	for title in ["PRACTICE", "BALANCE", "GUST WARNING", "FLANKER BIRDS", "WIRE TENSION", "TRY AGAIN", "PRACTICE COMPLETE", "TOWER 1: Wind", "TOWER 2: Birds", "TOWER 3: Tension", "PASS", "MISS"]:
		_check(toasts_seen.has(title), "the '%s' message was shown" % title)
	_check(fall_card_checked and marker_seen and marker_passed, "the fall card and the best marker worked (card %s, marker %s, passed %s)" % [fall_card_checked, marker_seen, marker_passed])
	_check(is_equal_approx(run_arrows[1], 1.0), "the first crossing shows full lean arrows: %s" % run_arrows[1])
	_check(is_equal_approx(run_arrows[2], 0.5), "the second crossing shows faded lean arrows: %s" % run_arrows[2])
	_check(is_zero_approx(run_arrows[3]), "the last crossing shows no lean arrows: %s" % run_arrows[3])
	_check(run_callout, "the last crossing shows the tension warning beside the stuntman")
	if failures.is_empty():
		print("PASS: bot played the title, story, practice and all three crossings in %.0f game seconds" % elapsed)
		quit(0)
	else:
		for failure in failures:
			printerr("FAIL: ", failure)
		quit(1)
	return true
