extends Node
## Builds the demo save for demo/demo.sh: every level's code preloaded, story and Codex already seen.
## Only writes inside the demo's own data folder, never over a player's save.

## The demo script changes this level's starter live, so its draft is the starter.
const LIVE_EDIT := "yard"


func _ready() -> void:
	if not OS.get_user_data_dir().contains("dsa-rpg-demo"):
		printerr("make_demo_save: run it through demo/demo.sh")
		get_tree().quit(2)
		return
	DirAccess.remove_absolute(Progress.DEFAULT_PATH)
	Progress.use_file(Progress.DEFAULT_PATH)
	var levels: Array = Content.campaign.stages.map(func(s: CampaignStage) -> String: return s.level)
	levels.append_array(["trial_mira", "trial_pip", "trial_wren"])
	for id: String in levels:
		var source := _source(id)
		if source.is_empty():
			printerr("make_demo_save: no code for ", id)
			get_tree().quit(1)
			return
		Progress.save_draft(id, source)
		Progress.mark_opened(id)
		for side: LevelSide in Content.level(id).sides:
			for entry: LevelUnit in side.units:
				Progress.meet(entry.unit.id)
	for scene: StoryScene in Content.scenes():
		if scene.is_once():
			Progress.mark_seen(Story.flag(scene))
	print("demo save ready: %d levels" % levels.size())
	get_tree().quit(0)


## The code to preload: the demo folder's own file, else the test solution that wins the level.
func _source(id: String) -> String:
	if id == LIVE_EDIT:
		return FileAccess.get_file_as_string(Content.level(id).starter_code)
	var own := ProjectSettings.globalize_path("res://").path_join("../demo/%s.java" % id).simplify_path()
	if FileAccess.file_exists(own):
		return FileAccess.get_file_as_string(own)
	var fixture := "recruits" if id.begins_with("trial_") else "campaign"
	return FileAccess.get_file_as_string("res://tests/fixtures/%s.java" % fixture)
