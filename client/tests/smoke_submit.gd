extends Node
## Plays the fixture submissions, every level's starter code, demo/'s solutions and the Codex's example programs through the server; `-- --record` rewrites the fixtures. Exits 1 if a starter or an example does not build and play, or a solution does not win.

const CASES := [
	["smoke", "res://tests/fixtures/Submission.java", "res://tests/fixtures/smoke.json"],
	["demo", "res://tests/fixtures/demo_win.java", "res://tests/fixtures/demo.json"],
	["worm_test", "res://tests/fixtures/worm_crit.java", "res://tests/fixtures/worm_test.json"],
	["yard", "res://tests/fixtures/campaign.java", "res://tests/fixtures/yard.json"],
	["camp", "res://tests/fixtures/campaign.java", "res://tests/fixtures/camp.json"],
	["ford", "res://tests/fixtures/campaign.java", "res://tests/fixtures/ford.json"],
	["burrow", "res://tests/fixtures/campaign.java", "res://tests/fixtures/burrow.json"],
	["nest", "res://tests/fixtures/campaign.java", "res://tests/fixtures/nest.json"],
	["pecking_order", "res://tests/fixtures/campaign.java", "res://tests/fixtures/pecking_order.json"],
	["gatehouse", "res://tests/fixtures/campaign.java", "res://tests/fixtures/gatehouse.json"],
	["ouroboros", "res://tests/fixtures/campaign.java", "res://tests/fixtures/ouroboros.json"],
	["mimic_row", "res://tests/fixtures/campaign.java", "res://tests/fixtures/mimic_row.json"],
	["trial_mira", "res://tests/fixtures/recruits.java", "res://tests/fixtures/trial_mira.json"],
	["trial_pip", "res://tests/fixtures/recruits.java", "res://tests/fixtures/trial_pip.json"],
	["trial_wren", "res://tests/fixtures/recruits.java", "res://tests/fixtures/trial_wren.json"],
	["party_test", "res://tests/fixtures/recruits.java", "res://tests/fixtures/party_test.json"],
]
## Its own save file, so the roster is the starting one and no draft or recruit is the player's.
const PROGRESS_FILE := "user://smoke_submit_progress.json"


func _ready() -> void:
	Content.add_root("res://tests/content")  # the "smoke" level
	DirAccess.remove_absolute(PROGRESS_FILE)
	Progress.use_file(PROGRESS_FILE)
	var record := "--record" in OS.get_cmdline_user_args()
	for case: Array in CASES:
		var started := Time.get_ticks_msec()
		BattleRunner.submit(FileAccess.get_file_as_string(case[1]), case[0])
		var outcome: Array = await _next_outcome()
		var took := Time.get_ticks_msec() - started
		if outcome[0] == "failed":
			print("%s: submit_failed: %s" % [case[0], outcome[1]])
			continue
		var envelope: Dictionary = outcome[1]
		var result: Variant = envelope.result
		print("%s: status=%s message=%s won=%s events=%d, %d ms including the compile" % [
			case[0], envelope.status, envelope.message,
			result.won if result else "-", result.events.size() if result else 0, took])
		if record and envelope.status == "ok":
			var file := FileAccess.open(case[2], FileAccess.WRITE)
			file.store_string(JSON.stringify(envelope, "", false) + "\n")
			print("  recorded ", case[2])
	var failures := await _starters() + await _demo_solutions() + await _codex_programs()
	DirAccess.remove_absolute(PROGRESS_FILE)
	Progress.use_file(Progress.DEFAULT_PATH)
	get_tree().quit(1 if failures > 0 else 0)


## Every campaign and trial starter compiles and plays with no error; Goblin Camp's wins as its briefing says,
## and the Training Yard's ("pass") and every trial's lose until their TODO is written.
func _starters() -> int:
	var failures := 0
	for level_id: String in _level_ids():
		var stage := {"level": level_id}
		var spec: Level = Content.level(stage.level)
		BattleRunner.submit(FileAccess.get_file_as_string(spec.starter_code), stage.level)
		var outcome: Array = await _next_outcome()
		var envelope: Dictionary = outcome[1] if outcome[0] == "ok" else {}
		var result: Variant = envelope.get("result")
		var fine: bool = envelope.get("status") == "ok" and result != null and result.error == "" \
			and (stage.level != "camp" or result.won) and (stage.level != "yard" or not result.won) \
			and (not stage.level.begins_with("trial_") or not result.won)
		print("%s starter: %s" % [stage.level, "ok, won=%s in %s" % [result.won, result.reason] if fine
			else "FAIL: %s" % (outcome[1] if outcome[0] == "failed" else envelope)])
		if not fine:
			failures += 1
	return failures


## demo/ has a solution for every campaign level and trial, and each wins its own.
func _demo_solutions() -> int:
	var failures := 0
	var folder := ProjectSettings.globalize_path("res://").path_join("../demo").simplify_path()
	for level_id: String in _level_ids():
		BattleRunner.submit(FileAccess.get_file_as_string(folder.path_join(level_id + ".java")), level_id)
		var outcome: Array = await _next_outcome()
		var envelope: Dictionary = outcome[1] if outcome[0] == "ok" else {}
		var result: Variant = envelope.get("result")
		var fine: bool = result != null and result.won
		print("%s solution: %s" % [level_id, "ok, won" if fine else "FAIL: %s" % [outcome]])
		if not fine:
			failures += 1
	return failures


## Every campaign level and every trial.
func _level_ids() -> Array:
	var levels: Array = Content.campaign.stages.map(func(s: CampaignStage) -> String: return s.level)
	levels.append_array(Content.recruits().filter(func(r: Recruit) -> bool: return not r.starts).map(
		func(r: Recruit) -> String: return r.trial))
	return levels


## Every whole program in the Codex compiles, and plays the levels that unlock its page with no error.
func _codex_programs() -> int:
	var failures := 0
	for entry: Dictionary in Content.codex_index.pages:
		for code: String in CodexPages.written_page(entry.id, entry.group).code:
			if not "class Submission" in code:
				continue
			for level_id: String in entry.unlock:
				BattleRunner.submit(code, level_id)
				var outcome: Array = await _next_outcome()
				var envelope: Dictionary = outcome[1] if outcome[0] == "ok" else {}
				var result: Variant = envelope.get("result")
				var fine: bool = envelope.get("status") == "ok" and result != null and result.error == ""
				print("codex %s on %s: %s" % [entry.id, level_id, "ok, won=%s" % result.won if fine else "FAIL: %s" % [outcome]])
				if not fine:
					failures += 1
	return failures


func _next_outcome() -> Array:
	var outcome: Array = []
	var on_result := func(envelope: Dictionary) -> void: outcome.assign(["ok", envelope])
	var on_fail := func(reason: String) -> void: outcome.assign(["failed", reason])
	BattleRunner.result_ready.connect(on_result, CONNECT_ONE_SHOT)
	BattleRunner.submit_failed.connect(on_fail, CONNECT_ONE_SHOT)
	while outcome.is_empty():
		await get_tree().process_frame
	if BattleRunner.result_ready.is_connected(on_result):
		BattleRunner.result_ready.disconnect(on_result)
	if BattleRunner.submit_failed.is_connected(on_fail):
		BattleRunner.submit_failed.disconnect(on_fail)
	return outcome
