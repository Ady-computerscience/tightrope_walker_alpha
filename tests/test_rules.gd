extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_rules.gd

const Rules := preload("res://scripts/tightrope_rules.gd")
var failures: Array[String] = []


func _initialize() -> void:
	_test_path()
	_test_safe_checkpoints()
	_test_steps_and_checkpoints()
	_test_checkpoint_respawn()
	_test_gust_warning()
	_test_birds()
	_test_interruption_safe_period()
	_test_tension()
	_test_final_stage_combo()
	_test_determinism()
	_test_full_run(11)
	_test_full_run(29)
	_test_bird_answer_needs_fresh_lean()
	_test_practice_lessons()
	_test_practice_full_run(3)
	_test_practice_full_run(21)
	if failures.is_empty():
		print("PASS: all tightrope rule tests")
		quit(0)
	else:
		for failure in failures:
			printerr("FAIL: ", failure)
		quit(1)


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)


func _test_path() -> void:
	for tower in range(1, Rules.TOWER_COUNT):
		_check(is_equal_approx(Rules.step_z(tower, Rules.STEPS_PER_TOWER), Rules.step_z(tower + 1, 0)), "tower %d path continuity" % tower)
	for tower in range(1, Rules.TOWER_COUNT + 1):
		_check(Rules.rope_at(Rules.step_z(tower, 0)).is_empty(), "tower %d start is on deck" % tower)
		for step in range(1, Rules.STEPS_PER_TOWER):
			_check(Rules.rope_at(Rules.step_z(tower, step)).get("tower", -1) == tower, "tower %d step %d is on rope" % [tower, step])


func _test_safe_checkpoints() -> void:
	for tower_number in range(1, Rules.TOWER_COUNT + 1):
		var run := Rules.new(100 + tower_number)
		run.tower = tower_number
		run.tilt = 0.99
		run.tilt_vel = 2.0
		run.bird_timer = 0.0
		run.tension = 0.99
		var events := run.update(0.1, 1.0)
		_check(events.is_empty() and run.state == "walking" and not run.on_rope and is_zero_approx(run.tilt) and is_zero_approx(run.stage_time), "tower %d checkpoint ignores balance and interruptions" % tower_number)
		_check(run.try_step() == "ok" and run.step == 1 and not run.on_rope, "tower %d first step begins from rooftop" % tower_number)
		for tick in 4:
			events = run.update(0.1, 1.0)
			_check(events.is_empty() and run.state == "walking" and is_zero_approx(run.stage_time), "tower %d first step stays safe until it reaches the rope" % tower_number)
		run.tension = 0.0
		run.reach_rope()
		run.update(1.0 / 60.0, 0.0)
		_check(run.on_rope and run.stage_time > 0.0, "tower %d activates rules after reaching the rope" % tower_number)


func _test_steps_and_checkpoints() -> void:
	var run := Rules.new(1)
	_check(not run.on_rope, "start tower begins off the rope")
	_check(run.try_step() == "ok", "first press steps")
	_check(run.try_step() == "cooldown" and run.step == 1, "rapid second press is ignored")
	run.time += 0.5
	_check(run.try_step() == "blocked" and not run.on_rope, "second step waits for the first step to reach the rope")
	run.reach_rope()
	_check(run.on_rope, "first completed step activates balance")
	for index in Rules.STEPS_PER_TOWER - 1:
		run.time += 0.5
		run.tilt = 0.0
		var result := run.try_step()
		if index == Rules.STEPS_PER_TOWER - 2:
			_check(result == "tower" and run.tower == 2 and run.step == 0, "%d steps reach tower two" % Rules.STEPS_PER_TOWER)
		else:
			_check(result == "ok" and run.tower == 1, "step %d stays on the first rope" % (index + 2))
	run.tower = 3
	run.checkpoint_tower = 3
	run.time += 0.5
	_check(run.try_step() == "ok", "checkpoint first step begins")
	run.reach_rope()
	run.tilt = 0.99
	run.tilt_vel = 2.0
	var events := run.update(1.0 / 60.0, 0.0)
	_check(run.state == "falling" and events.back().get("type") == "fall", "balance fall fires event")
	run.respawn()
	_check(run.state == "walking" and run.tower == 3 and run.step == 0 and not run.on_rope, "fall restarts safely on same tower")


func _test_checkpoint_respawn() -> void:
	var run := Rules.new(13)
	for reached in range(1, Rules.TOWER_COUNT + 1):
		_check(run.tower == reached and run.checkpoint_tower == reached and not run.on_rope, "tower %d is a safe checkpoint" % reached)
		run.time += 0.5
		_check(run.try_step() == "ok", "tower %d first step begins" % reached)
		run.reach_rope()
		_force_balance_fall(run)
		run.respawn()
		_check(run.tower == reached and run.step == 0 and not run.on_rope, "fall before next tower respawns safely at tower %d" % reached)
		if reached == Rules.TOWER_COUNT:
			break
		for step_number in Rules.STEPS_PER_TOWER:
			run.time += 0.5
			var result := run.try_step()
			if step_number == 0:
				_check(not run.on_rope, "tower %d first step is safe until landing on rope" % reached)
				run.reach_rope()
			if step_number == Rules.STEPS_PER_TOWER - 1:
				_check(result == "tower" and run.tower == reached + 1 and not run.on_rope, "tower %d landing begins safely" % reached)
		_check(run.checkpoint_tower == reached, "checkpoint waits for landing on tower %d" % (reached + 1))
		run.tilt = 0.99
		run.tilt_vel = 2.0
		_check(run.update(1.0 / 60.0, 0.0).is_empty() and run.state == "walking" and is_zero_approx(run.tilt), "balance cannot fail during tower landing")
		run.reach_tower()
		_check(run.checkpoint_tower == reached + 1, "landing saves tower %d checkpoint" % (reached + 1))


func _force_balance_fall(run: TightropeRules) -> void:
	run.tilt = 0.99
	run.tilt_vel = 2.0
	var events := run.update(1.0 / 60.0, 0.0)
	_check(run.state == "falling" and events.back().get("type") == "fall", "balance fall triggers for checkpoint test")


func _enter_rope(run: TightropeRules) -> void:
	_check(run.try_step() == "ok", "first step onto rope begins")
	run.reach_rope()
	_check(run.on_rope, "first step onto rope completes")


func _test_gust_warning() -> void:
	var run := Rules.new(8)
	_check(run.stage_kind() == "Wind", "first section introduces gust warning")
	run.wind_timer = 0.01
	_check(run.update(0.1, 0.0).is_empty() and run.wind_phase == "rest", "gust does not start on the rooftop")
	_enter_rope(run)
	var events := run.update(1.0 / 60.0, 0.0)
	_check(run.wind_phase == "cue" and run.wind_flag_side == -run.wind_dir and events.size() == 1 and events[0]["type"] == "gust_cue" and events[0]["side"] == run.wind_flag_side and is_zero_approx(run.wind_ramp), "congruent flag cue precedes the gust")
	run.wind_timer = 0.0
	events = run.update(1.0 / 60.0, 0.0, run.wind_flag_side)
	_check(run.wind_phase == "react" and is_equal_approx(run.wind_timer, Rules.WIND_RESPONSE_TIME) and run.wind_attempts == 1 and run.wind_response == 0 and events.size() == 1 and events[0]["type"] == "gust", "reaction countdown starts when gust arrives")
	run.wind_dir = 1
	run.wind_flag_side = -1
	run.wind_timer = 0.5
	events = run.update(1.0 / 60.0, 1.0, 1)
	_check(run.wind_phase == "blow" and run.wind_response == 1 and run.wind_passes == 1 and events.any(func(event: Dictionary) -> bool: return event["type"] == "gust_pass"), "lean opposite flag passes and ends countdown early")
	for frame in 36:
		run.update(1.0 / 60.0, 0.0)
	_check(run.state == "walking", "correct gust response survives the blow")
	run.respawn()
	_check(run.wind_attempts == 1 and run.wind_passes == 1 and run.wind_phase == "rest", "gust statistics persist across checkpoint respawns")
	var wrong := Rules.new(9)
	_enter_rope(wrong)
	wrong.wind_phase = "react"
	wrong.wind_timer = 0.5
	wrong.wind_dir = 1
	wrong.wind_flag_side = -1
	events = wrong.update(1.0 / 60.0, -1.0, -1)
	_check(wrong.wind_phase == "blow" and wrong.tilt_vel > 6.0 and events.any(func(event: Dictionary) -> bool: return event["type"] == "gust_fail"), "lean toward left flag triggers strong gust")
	for frame in 36:
		if wrong.state == "falling":
			break
		wrong.update(1.0 / 60.0, -1.0)
	_check(wrong.state == "falling" and wrong.fall_reason == "balance", "lean toward left flag causes a fall")
	var wrong_right := Rules.new(12)
	_enter_rope(wrong_right)
	wrong_right.wind_phase = "react"
	wrong_right.wind_timer = 0.5
	wrong_right.wind_dir = -1
	wrong_right.wind_flag_side = 1
	wrong_right.update(1.0 / 60.0, 1.0, 1)
	for frame in 36:
		if wrong_right.state == "falling":
			break
		wrong_right.update(1.0 / 60.0, 1.0)
	_check(wrong_right.state == "falling" and wrong_right.fall_reason == "balance", "lean toward right flag causes a fall")
	var late := Rules.new(10)
	_enter_rope(late)
	late.wind_phase = "react"
	late.wind_timer = 0.01
	late.wind_dir = -1
	late.wind_flag_side = 1
	events = late.update(1.0 / 60.0, 0.0)
	_check(late.wind_phase == "blow" and late.tilt_vel < -6.0 and events.any(func(event: Dictionary) -> bool: return event["type"] == "gust_fail"), "late response triggers strong gust")
	var last_frame := Rules.new(11)
	_enter_rope(last_frame)
	last_frame.wind_phase = "react"
	last_frame.wind_timer = 0.01
	last_frame.wind_dir = -1
	last_frame.wind_flag_side = 1
	last_frame.update(1.0 / 60.0, -1.0, -1)
	_check(last_frame.wind_passes == 1, "lean in final reaction frame passes")
	var incongruent_cues := 0
	for seed_value in range(1, 401):
		var trial := Rules.new(seed_value)
		trial.wind_timer = 0.0
		_enter_rope(trial)
		trial.update(1.0 / 60.0, 0.0)
		if trial.wind_flag_side == trial.wind_dir:
			incongruent_cues += 1
	_check(incongruent_cues == 0, "all gust flag cues show the actual gust source")
	var later := Rules.new(12)
	later.tower = 3
	_enter_rope(later)
	later.wind_timer = 0.0
	later.update(1.0 / 60.0, 0.0)
	_check(later.wind_phase == "cue" and later.wind_flag_side == -later.wind_dir, "congruent gust warning remains active in later sections")
	var birds := Rules.new(13)
	birds.tower = 2
	_enter_rope(birds)
	birds.bird_phase = "warn"
	birds.bird_timer = 0.5
	birds.wind_timer = 0.0
	birds.update(1.0 / 60.0, 0.0)
	_check(birds.wind_phase == "rest", "gust cue waits for active birds")


func _test_birds() -> void:
	var run := Rules.new(4)
	run.tower = 2
	_enter_rope(run)
	run.bird_timer = 0.0
	var events := run.update(1.0 / 60.0, 0.0)
	_check(events.size() == 1 and events[0]["type"] == "birds" and run.bird_phase == "approach", "birds approach before warning")
	_check(run.bird_entry_side == -1 or run.bird_entry_side == 1, "birds enter from a side")
	_check(Rules.BIRD_PATTERNS.has(run.bird_dirs) and run.bird_dir == run.bird_dirs[1], "bird pattern is valid and the center sets the response")
	run.bird_timer = Rules.BIRD_APPROACH * 0.5
	events = run.update(1.0 / 60.0, 0.0)
	_check(run.bird_phase == "approach" and events.is_empty() and is_zero_approx(run.bird_gust_timer), "gust does not trigger during approach")
	run.bird_timer = 0.0
	events = run.update(1.0 / 60.0, 0.0)
	_check(run.bird_phase == "warn" and is_equal_approx(run.bird_timer, 1.0) and events.size() == 1 and events[0]["type"] == "birds_arrived", "one-second reaction countdown starts when birds arrive")
	run.bird_timer = 0.5
	run.tilt_vel = 0.0
	events = run.update(1.0 / 60.0, -float(run.bird_dir), -run.bird_dir)
	_check(run.bird_response == -run.bird_dir and run.bird_phase == "rest" and is_equal_approx(run.bird_timer, Rules.BIRD_REST), "wrong response ends and resets countdown immediately")
	_check(run.state == "falling" and run.fall_dir == -run.bird_dir and events.back().get("reason") == "birds", "wrong lean falls in gust direction")
	_check(events.any(func(event: Dictionary) -> bool: return event["type"] == "bird_gust" and event["dir"] == -run.bird_dir), "gust triggers immediately on wrong response")
	_check(run.tilt_vel * run.bird_dir < 0.0, "bird gust pushes opposite the center bird")
	var correct := Rules.new(5)
	correct.tower = 2
	_enter_rope(correct)
	correct.bird_phase = "warn"
	correct.bird_timer = Rules.BIRD_WARN
	correct.bird_dir = 1
	for tick in 5:
		correct.update(0.1, 0.0)
	_check(correct.bird_phase == "warn" and is_equal_approx(correct.bird_timer, 0.5) and is_zero_approx(correct.bird_gust_timer), "no gust before a half-second response")
	correct.tilt_vel = 0.4
	events = correct.update(1.0 / 60.0, 1.0, 1)
	_check(correct.bird_response == 1 and correct.state == "walking" and correct.bird_phase == "rest" and is_equal_approx(correct.bird_timer, Rules.BIRD_REST) and correct.bird_gust_timer > 0.0 and correct.tilt_vel < 0.0, "half-second response resets countdown and survives immediate gust")
	_check(events.any(func(event: Dictionary) -> bool: return event["type"] == "birds_pass") and events.any(func(event: Dictionary) -> bool: return event["type"] == "bird_gust" and event["dir"] == -1), "success emits pass and gust events")
	var last_frame := Rules.new(7)
	last_frame.tower = 2
	_enter_rope(last_frame)
	last_frame.bird_phase = "warn"
	last_frame.bird_timer = 0.01
	last_frame.bird_dir = -1
	last_frame.update(1.0 / 60.0, -1.0, -1)
	_check(last_frame.state == "walking" and last_frame.bird_response == -1 and last_frame.bird_gust_timer > 0.0, "lean registered in the final countdown frame triggers the gust")
	correct.update(1.0 / 60.0, 1.0)
	_check(correct.push < 0.0 and correct.bird_gust_timer < Rules.BIRD_GUST_DURATION, "bird gust continues briefly after countdown")
	var idle := Rules.new(6)
	idle.tower = 2
	_enter_rope(idle)
	idle.bird_phase = "warn"
	idle.bird_timer = 0.0
	idle.update(1.0 / 60.0, 0.0)
	_check(idle.state == "falling" and idle.fall_dir == -idle.bird_dir, "missing response fails in gust direction")
	var saw_left := false
	var saw_right := false
	var seen_patterns: Array = []
	for seed_value in range(1, 101):
		var flock := Rules.new(seed_value)
		flock.tower = 2
		_enter_rope(flock)
		flock.bird_timer = 0.0
		flock.update(1.0 / 60.0, 0.0)
		saw_left = saw_left or flock.bird_entry_side == -1
		saw_right = saw_right or flock.bird_entry_side == 1
		if not seen_patterns.has(flock.bird_dirs):
			seen_patterns.append(flock.bird_dirs.duplicate())
	_check(saw_left and saw_right, "bird entry side varies across seeded rounds")
	_check(seen_patterns.size() == 4 and seen_patterns.has([-1, -1, -1]) and seen_patterns.has([1, 1, 1]) and seen_patterns.has([-1, 1, -1]) and seen_patterns.has([1, -1, 1]), "all congruent and incongruent bird conditions occur")
	_check(Rules.bird_check(1, 1) and Rules.bird_check(-1, -1), "correct bird lean passes")
	_check(not Rules.bird_check(0, 1) and not Rules.bird_check(-1, 1), "missing or wrong bird lean fails")


func _test_interruption_safe_period() -> void:
	var after_wind := Rules.new(14)
	after_wind.tower = 2
	_enter_rope(after_wind)
	after_wind.wind_phase = "blow"
	after_wind.wind_timer = 0.01
	after_wind.bird_timer = 0.0
	after_wind.update(1.0 / 60.0, 0.0)
	_check(after_wind.wind_phase == "rest" and after_wind.bird_phase == "rest" and is_equal_approx(after_wind.interruption_safe_timer, Rules.INTERRUPTION_SAFE_PERIOD), "wind blow starts safe period before birds can approach")
	for frame in 59:
		after_wind.update(1.0 / 60.0, 0.0)
	_check(after_wind.bird_phase == "rest" and after_wind.interruption_safe_timer > 0.0, "birds wait throughout safe period after wind")
	after_wind.update(1.0 / 60.0, 0.0)
	after_wind.update(1.0 / 60.0, 0.0)
	_check(after_wind.bird_phase == "approach", "birds may approach after safe period expires")

	var after_birds := Rules.new(15)
	after_birds.tower = 2
	_enter_rope(after_birds)
	after_birds.bird_gust_timer = 0.01
	after_birds.bird_timer = 100.0
	after_birds.wind_timer = 0.0
	after_birds.update(1.0 / 60.0, 0.0)
	_check(after_birds.wind_phase == "rest" and is_equal_approx(after_birds.interruption_safe_timer, Rules.INTERRUPTION_SAFE_PERIOD), "bird gust starts safe period before wind can cue")
	for frame in 59:
		after_birds.update(1.0 / 60.0, 0.0)
	_check(after_birds.wind_phase == "rest" and after_birds.interruption_safe_timer > 0.0, "wind waits throughout safe period after birds")
	after_birds.update(1.0 / 60.0, 0.0)
	after_birds.update(1.0 / 60.0, 0.0)
	_check(after_birds.wind_phase == "cue", "wind may cue after safe period expires")

	var tower_two := Rules.new(16)
	tower_two.tower = 2
	_enter_rope(tower_two)
	var saw_birds := false
	var saw_flag := false
	for frame in 60 * 7:
		tower_two.tilt = 0.0
		tower_two.tilt_vel = 0.0
		var lean := float(tower_two.bird_dir) if tower_two.bird_phase == "warn" else 0.0
		var response := -tower_two.wind_flag_side if tower_two.wind_phase == "react" else (tower_two.bird_dir if tower_two.bird_phase == "warn" else 0)
		var events := tower_two.update(1.0 / 60.0, lean, response)
		for event in events:
			if event["type"] == "birds":
				saw_birds = true
			elif event["type"] == "gust_cue":
				saw_flag = true
				_check(tower_two.bird_phase == "rest" and tower_two.bird_gust_timer <= 0.0 and tower_two.interruption_safe_timer <= 0.0, "tower two flag starts only after birds and safe period")
		if saw_flag or tower_two.state != "walking":
			break
	_check(saw_birds and saw_flag and tower_two.state == "walking", "tower two shows both bird and flag interruptions")


func _test_tension() -> void:
	var run := Rules.new(5)
	run.tower = 3
	_check(run.release() == "none", "tension cannot be released on checkpoint")
	_enter_rope(run)
	run.tension = 0.7
	_check(run.release() == "released" and run.tension == 0.0, "release resets tension")
	_check(run.release() == "cooldown", "release has cooldown")
	run.tension = 0.995
	var events := run.update(0.1, 0.0)
	_check(run.state == "falling" and events.back().get("reason") == "snap", "full tension snaps rope")


func _test_final_stage_combo() -> void:
	var run := Rules.new(17)
	run.tower = Rules.TOWER_COUNT
	_check(run.stage_kind() == "Tension" and run.birds_enabled() and run.tension_enabled(), "final stage enables birds and tension alongside wind")
	_check(Rules.new(1).birds_enabled() == false and Rules.new(1).tension_enabled() == false, "first stage has wind only")
	var second := Rules.new(1)
	second.tower = 2
	_check(second.birds_enabled() and not second.tension_enabled(), "second stage adds birds and keeps tension for the final stage")
	_enter_rope(run)
	var saw_birds := false
	var saw_wind := false
	var released_tension := false
	for frame in 60 * 12:
		run.tilt = 0.0
		run.tilt_vel = 0.0
		var lean := float(run.bird_dir) if run.bird_phase == "warn" else 0.0
		var response := -run.wind_flag_side if run.wind_phase == "react" else (run.bird_dir if run.bird_phase == "warn" else 0)
		for event in run.update(1.0 / 60.0, lean, response):
			if event["type"] == "birds_pass":
				saw_birds = true
			elif event["type"] == "gust_pass":
				saw_wind = true
		if run.tension > 0.5:
			released_tension = run.release() == "released" or released_tension
		if saw_birds and saw_wind and released_tension:
			break
	_check(run.state == "walking" and saw_birds and saw_wind and released_tension, "final stage runs all three interruptions and lets the player pass them")

	var step_run := Rules.new(18)
	step_run.tower = Rules.TOWER_COUNT
	_enter_rope(step_run)
	step_run.time += 0.5
	step_run.tension = 0.1
	_check(step_run.try_step() == "ok" and is_equal_approx(step_run.tension, 0.1 + Rules.TENSION_PER_STEP), "final stage step adds tension")
	_check(step_run.release() == "released" and is_zero_approx(step_run.tension), "final stage can release tension")
	step_run.tension = 0.995
	var snap_events := step_run.update(0.1, 0.0)
	_check(step_run.state == "falling" and snap_events.any(func(event: Dictionary) -> bool: return event.get("reason") == "snap"), "final stage wire still snaps at full tension")


func _test_determinism() -> void:
	var first := Rules.new(42)
	var second := Rules.new(42)
	_enter_rope(first)
	_enter_rope(second)
	for tick in 180:
		var lean := sin(float(tick) * 0.12)
		first.update(1.0 / 60.0, lean)
		second.update(1.0 / 60.0, lean)
		_check(first.wind_dir == second.wind_dir and first.wind_phase == second.wind_phase and first.wind_flag_side == second.wind_flag_side and is_equal_approx(first.tilt, second.tilt), "seeded run diverges at tick %d" % tick)


func _test_full_run(seed_value: int) -> void:
	var run := Rules.new(seed_value)
	var since_step := 0.0
	var final_stage_birds := false
	var final_stage_wind := false
	var final_stage_tension := false
	for tick in 60 * 400:
		var target := 0.0
		if run.birds_enabled() and run.bird_phase == "warn":
			target = 0.3 * run.bird_dir
		var lean: float = clampf(-((run.tilt - target) * 2.5 + run.tilt_vel * 1.4) - (run.push + run.tilt * Rules.INSTABILITY) / Rules.LEAN_POWER, -1.0, 1.0)
		var lean_press := -run.wind_flag_side if run.wind_phase == "react" else 0
		if run.birds_enabled() and run.bird_phase == "warn":
			lean_press = run.bird_dir
		var events := run.update(1.0 / 60.0, lean, lean_press)
		for event in events:
			if run.tower == Rules.TOWER_COUNT:
				final_stage_birds = final_stage_birds or event["type"] == "birds"
				final_stage_wind = final_stage_wind or event["type"] == "gust_cue"
			if event["type"] == "fall":
				run.respawn()
		if run.tension_enabled() and run.tension > 0.6:
			final_stage_tension = final_stage_tension or run.tower == Rules.TOWER_COUNT
			run.release()
		since_step += 1.0 / 60.0
		var can_step := since_step > 0.5 and absf(run.tilt) < 0.35
		if run.birds_enabled() and run.bird_phase == "warn":
			can_step = false
		# On the last rope, hold short of the roof until the wind and the birds have
		# both had a turn, so the test proves they stack with the tension gauge.
		if run.tower == Rules.TOWER_COUNT and run.step >= Rules.STEPS_PER_TOWER - 2 and not (final_stage_birds and final_stage_wind):
			can_step = false
		if can_step:
			var result := run.try_step()
			if result != "cooldown":
				since_step = 0.0
			if run.step == 1 and not run.on_rope:
				run.reach_rope()
			if result == "tower":
				run.reach_tower()
			if result == "won":
				_check(run.state == "won" and run.tower == Rules.TOWER_COUNT, "seed %d win state" % seed_value)
				_check(final_stage_birds and final_stage_wind and final_stage_tension, "seed %d encountered all three minigames in the final stage" % seed_value)
				return
	_check(false, "seed %d could not complete course" % seed_value)


## Playtest issue 10: a lean the player was already holding for balance counted as the
## answer on the first frame after the birds arrived, so the gust blew "early".
func _test_bird_answer_needs_fresh_lean() -> void:
	var held := Rules.new(31)
	held.tower = 2
	_enter_rope(held)
	held.bird_phase = "approach"
	held.bird_timer = 0.01
	held.bird_dir = 1
	held.bird_dirs = [1, 1, 1]
	var events := held.update(1.0 / 60.0, -1.0)
	_check(held.bird_phase == "warn" and events.size() == 1 and events[0]["type"] == "birds_arrived", "birds arrive while a lean is held")
	var early_gust := false
	for frame in 30:
		held.tilt = 0.0
		held.tilt_vel = 0.0
		for event in held.update(1.0 / 60.0, -1.0):
			early_gust = early_gust or event["type"] == "bird_gust" or event["type"] == "fall"
	_check(not early_gust and held.bird_phase == "warn" and held.bird_response == 0 and held.state == "walking", "a lean held from before the birds arrived does not end the countdown early")
	_check(held.bird_timer < Rules.BIRD_WARN * 0.55 and held.bird_timer > 0.0, "the countdown keeps running while the old lean is held")
	events = held.update(1.0 / 60.0, 1.0, 1)
	_check(held.bird_response == 1 and held.state == "walking" and events.any(func(event: Dictionary) -> bool: return event["type"] == "birds_pass"), "a fresh lean toward the centre bird passes after a held lean was ignored")

	var never := Rules.new(32)
	never.tower = 2
	_enter_rope(never)
	never.bird_phase = "warn"
	never.bird_timer = Rules.BIRD_WARN
	never.bird_dir = 1
	var gust_time := -1.0
	for frame in 80:
		never.tilt = 0.0
		never.tilt_vel = 0.0
		for event in never.update(1.0 / 60.0, 1.0):
			if event["type"] == "bird_gust" and gust_time < 0.0:
				gust_time = float(frame + 1) / 60.0
		if never.state != "walking":
			break
	_check(gust_time >= Rules.BIRD_WARN - 0.02 and never.state == "falling" and never.fall_reason == "birds", "with no fresh lean the gust waits for the full countdown, then counts as a miss")

	var first_frame := Rules.new(33)
	first_frame.tower = 2
	_enter_rope(first_frame)
	first_frame.bird_phase = "approach"
	first_frame.bird_timer = 0.01
	first_frame.bird_dir = -1
	first_frame.bird_dirs = [-1, -1, -1]
	first_frame.update(1.0 / 60.0, 1.0, 1)
	_check(first_frame.bird_phase == "warn" and first_frame.bird_response == 0, "a lean pressed on the arrival frame is not an answer yet")


func _balance_lean(run: TightropeRules, target: float = 0.0) -> float:
	return clampf(-((run.tilt - target) * 2.5 + run.tilt_vel * 1.4) - (run.push + run.tilt * Rules.INSTABILITY) / Rules.LEAN_POWER, -1.0, 1.0)


func _practice_step(run: TightropeRules) -> String:
	run.time += Rules.STEP_COOLDOWN + 0.05
	var result := run.try_step()
	if run.step == 1 and not run.on_rope:
		run.reach_rope()
	return result


func _has_event(events: Array[Dictionary], type: String) -> bool:
	return events.any(func(event: Dictionary) -> bool: return event["type"] == type)


func _test_practice_lessons() -> void:
	_check(not Rules.new(1).practice and Rules.new(1).lesson_kind() == "", "a normal run is not a practice run")
	_check(Rules.PRACTICE_LESSONS == ["step", "balance", "gust", "birds", "tension"], "practice teaches stepping, balance and the three interruptions one at a time")
	var run := Rules.new(40, true)
	_check(run.practice and run.lesson_kind() == "step" and is_equal_approx(run.lesson_goal(), 3.0), "practice starts with the stepping lesson")
	_check(not run.wind_enabled() and not run.birds_enabled() and not run.tension_enabled() and run.balance_assisted(), "the stepping lesson has no interruptions and holds the pole steady")
	_check(run.release() == "none", "wire tension cannot be released before its lesson")
	_check(_practice_step(run) == "ok" and run.on_rope, "practice first step reaches the rope")
	run.tilt = 0.6
	run.tilt_vel = 1.5
	var events := run.update(1.0 / 60.0, 1.0)
	_check(run.state == "walking" and run.tilt < 0.6 and is_zero_approx(run.tilt_vel) and events.is_empty(), "the stepping lesson cannot be lost to balance")
	_check(is_equal_approx(run.lesson_progress, 1.0), "the stepping lesson counts steps")
	_practice_step(run)
	_practice_step(run)
	events = run.update(1.0 / 60.0, 0.0)
	_check(_has_event(events, "lesson_done") and events[0]["lesson"] == "step" and run.lesson_pause > 0.0 and is_equal_approx(run.lesson_progress, 3.0), "three steps finish the stepping lesson")
	_check(run.balance_assisted() and not run.wind_enabled(), "the pause between lessons is calm")
	var started := false
	for frame in int(Rules.PRACTICE_LESSON_PAUSE * 60.0) + 2:
		events = run.update(1.0 / 60.0, 0.0)
		if _has_event(events, "lesson_started"):
			started = true
			_check(events[0]["lesson"] == "balance" and is_zero_approx(run.lesson_progress), "balance follows stepping and starts its count at zero")
	_check(started and run.lesson_kind() == "balance" and run.lesson_progress < 0.1 and not run.balance_assisted(), "the balance lesson starts after the pause")
	_practice_step(run)
	_practice_step(run)
	_check(run.step == Rules.PRACTICE_MAX_STEP and _practice_step(run) == "blocked" and run.step == Rules.PRACTICE_MAX_STEP, "practice keeps the player near the first tower")

	# A fall in practice keeps the player's place and only restarts the balance count.
	for frame in 60:
		run.update(1.0 / 60.0, _balance_lean(run))
	_check(run.lesson_progress > 0.9 and run.state == "walking", "balancing adds to the balance lesson")
	run.tilt = 0.99
	run.tilt_vel = 2.0
	events = run.update(1.0 / 60.0, 0.0)
	_check(run.state == "falling" and _has_event(events, "fall") and is_zero_approx(run.lesson_progress), "a fall restarts the balance count")
	var step_before := run.step
	_check(run.respawn() == 1 and run.state == "walking" and run.step == step_before and run.on_rope and run.lesson_kind() == "balance" and is_zero_approx(run.tilt), "a practice fall puts the player back where they were")
	var done := false
	for frame in int(Rules.PRACTICE_BALANCE_GOAL * 60.0) + 4:
		events = run.update(1.0 / 60.0, _balance_lean(run))
		done = done or _has_event(events, "lesson_done")
	_check(done and run.lesson_pause > 0.0, "five seconds of balance finish the balance lesson")
	for frame in int(Rules.PRACTICE_LESSON_PAUSE * 60.0) + 2:
		run.update(1.0 / 60.0, 0.0)
	_check(run.lesson_kind() == "gust" and run.wind_enabled() and not run.birds_enabled() and not run.tension_enabled(), "the gust lesson runs the flag alone")

	# Gust lesson: the flag alternates sides, a miss costs no progress, two passes finish it.
	var sides: Array[int] = []
	var passes := 0
	var failed_once := false
	var finished := false
	var blow_seen_after_last_pass := false
	for frame in 60 * 40:
		var press := 0
		if run.wind_phase == "react":
			# Miss the first gust on purpose, then answer correctly.
			press = run.wind_flag_side if not failed_once else -run.wind_flag_side
		events = run.update(1.0 / 60.0, _balance_lean(run), press)
		for event in events:
			match event["type"]:
				"gust_cue": sides.append(int(event["side"]))
				"gust_fail": failed_once = true
				"gust_pass": passes += 1
				"lesson_done": finished = true
		if passes == Rules.PRACTICE_PASS_GOAL and not finished and run.wind_phase == "blow":
			blow_seen_after_last_pass = true
		if run.state == "falling":
			_check(is_equal_approx(run.lesson_progress, float(passes)), "a practice miss keeps the passes already earned")
			run.respawn()
		if finished:
			break
	_check(failed_once and passes == Rules.PRACTICE_PASS_GOAL and finished, "two passed gusts finish the gust lesson even after a miss")
	_check(blow_seen_after_last_pass, "the last practice gust still blows before the lesson ends")
	var alternates := sides.size() >= 3
	for index in range(1, sides.size()):
		alternates = alternates and sides[index] == -sides[index - 1]
	_check(alternates, "practice flags alternate sides: %s" % [sides])
	for frame in int(Rules.PRACTICE_LESSON_PAUSE * 60.0) + 2:
		run.update(1.0 / 60.0, 0.0)
	_check(run.lesson_kind() == "birds" and run.birds_enabled() and not run.wind_enabled() and not run.tension_enabled(), "the bird lesson runs the birds alone")

	# Bird lesson: a matching flock first, a mixed flock second, centre direction alternates.
	var flocks: Array = []
	finished = false
	for frame in 60 * 40:
		var press := run.bird_dir if run.bird_phase == "warn" else 0
		events = run.update(1.0 / 60.0, _balance_lean(run, 0.3 * run.bird_dir if run.bird_phase == "warn" else 0.0), press)
		for event in events:
			if event["type"] == "birds":
				flocks.append(run.bird_dirs.duplicate())
			elif event["type"] == "lesson_done":
				finished = true
		if run.state == "falling":
			run.respawn()
		if finished:
			break
	_check(finished and flocks.size() >= 2, "two passed flocks finish the bird lesson")
	if flocks.size() >= 2:
		_check(flocks[0][0] == flocks[0][1] and flocks[0][1] == flocks[0][2], "the first practice flock all points one way: %s" % [flocks[0]])
		_check(flocks[1][0] == -flocks[1][1] and flocks[1][2] == -flocks[1][1], "the second practice flock has outer birds pointing the other way: %s" % [flocks[1]])
		_check(flocks[1][1] == -flocks[0][1], "the centre bird changes direction between practice flocks")
	for frame in int(Rules.PRACTICE_LESSON_PAUSE * 60.0) + 2:
		run.update(1.0 / 60.0, 0.0)
	_check(run.lesson_kind() == "tension" and run.tension_enabled() and not run.wind_enabled() and not run.birds_enabled(), "the tension lesson runs the gauge alone")

	# Tension lesson: an early release works but does not count; two timely ones finish it.
	run.tension = 0.3
	_check(run.release() == "released" and is_zero_approx(run.tension), "an early practice release still empties the gauge")
	run.update(1.0 / 60.0, _balance_lean(run))
	_check(is_zero_approx(run.lesson_progress), "a release before the warning range does not count toward the lesson")
	run.time += Rules.RELEASE_COOLDOWN
	run.tension = Rules.TENSION_WARNING_START + 0.02
	_check(run.release() == "released", "a release in the warning range works")
	run.update(1.0 / 60.0, _balance_lean(run))
	_check(is_equal_approx(run.lesson_progress, 1.0), "a release in the warning range counts toward the lesson")
	run.tension = 0.995
	events = run.update(0.1, 0.0)
	_check(run.state == "falling" and run.fall_reason == "snap", "the practice wire still snaps at full tension")
	step_before = run.step
	run.respawn()
	_check(run.state == "walking" and run.step == step_before and run.on_rope and is_zero_approx(run.tension) and is_equal_approx(run.lesson_progress, 1.0), "a snapped practice wire costs no place and no progress")
	run.time += Rules.RELEASE_COOLDOWN
	run.tension = Rules.TENSION_COUNTDOWN_START + 0.05
	_check(run.release() == "released", "a release in the red range works")
	done = false
	for frame in 10:
		events = run.update(1.0 / 60.0, _balance_lean(run))
		done = done or _has_event(events, "lesson_done")
	_check(done, "two timely releases finish the tension lesson")
	var practice_done := false
	for frame in int(Rules.PRACTICE_LESSON_PAUSE * 60.0) + 2:
		events = run.update(1.0 / 60.0, 0.0)
		practice_done = practice_done or _has_event(events, "practice_done")
	_check(practice_done and run.practice_complete, "practice ends after the last lesson")
	_check(run.tower == 1 and run.checkpoint_tower == 1 and run.step <= Rules.PRACTICE_MAX_STEP and run.state == "walking", "practice never leaves the first rope")
	events = run.update(1.0, 0.0)
	_check(events.is_empty(), "a finished practice stays quiet")


## A simple player finishes the whole practice from a cold start.
func _test_practice_full_run(seed_value: int) -> void:
	var run := Rules.new(seed_value, true)
	var since_step := 1.0
	var order: Array[String] = []
	for tick in 60 * 240:
		var press := 0
		if run.wind_phase == "react":
			press = -run.wind_flag_side
		elif run.bird_phase == "warn":
			press = run.bird_dir
		var events := run.update(1.0 / 60.0, _balance_lean(run, 0.3 * run.bird_dir if run.bird_phase == "warn" else 0.0), press)
		for event in events:
			if event["type"] == "lesson_done":
				order.append(String(event["lesson"]))
			elif event["type"] == "practice_done":
				_check(order == ["step", "balance", "gust", "birds", "tension"], "seed %d finished the lessons in order: %s" % [seed_value, order])
				return
		if run.state == "falling":
			run.respawn()
		if run.tension_enabled() and run.tension >= Rules.TENSION_WARNING_START + 0.05:
			run.release()
		since_step += 1.0 / 60.0
		if run.lesson_kind() == "step" and since_step > 0.5:
			if run.try_step() != "cooldown":
				since_step = 0.0
			if run.step == 1 and not run.on_rope:
				run.reach_rope()
	_check(false, "seed %d could not finish the practice: %s" % [seed_value, order])
