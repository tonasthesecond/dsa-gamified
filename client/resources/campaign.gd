class_name Campaign
extends Resource
## The campaign's chapters, levels in order and the people on the map; which levels are open, and how they join up.

@export var chapters: Array[Chapter] = []
@export var stages: Array[CampaignStage] = []
@export var npcs: Array[MapNpc] = []
## The stop a new player stands on: a level or npc id; "" for the first stage.
@export var start: String = ""


## True when every level `level_id` requires is cleared; a level outside the campaign is always open.
func is_unlocked(level_id: String, is_cleared: Callable) -> bool:
	for stage in stages:
		if stage.level == level_id:
			return stage.requires.all(func(required: String) -> bool: return is_cleared.call(required))
	return true


## The stage for a level, or null when the level is not in the campaign.
func stage(level_id: String) -> CampaignStage:
	for found in stages:
		if found.level == level_id:
			return found
	return null


## The chapter a level, or the level an npc stands near, belongs to; or null.
func chapter_of(stop_id: String) -> Chapter:
	var near := npc(stop_id)
	var found := stage(near.near if near else stop_id)
	if found == null:
		return null
	for chapter in chapters:
		if chapter.id == found.chapter:
			return chapter
	return null


## Where a new player stands, and where the hero goes back to when their saved stop is locked.
func start_stop() -> String:
	return start if not start.is_empty() else stages[0].level


## The stops joined to this one by a path: for a level, the levels it requires, the levels that require it
## and the npcs near it; for an npc, the level it stands near.
func neighbours(stop_id: String) -> Array[String]:
	var found: Array[String] = []
	for npc in npcs:
		if npc.id == stop_id:
			found.append(npc.near)
		elif npc.near == stop_id:
			found.append(npc.id)
	for other in stages:
		if other.level == stop_id:
			found.append_array(other.requires)
		elif other.requires.has(stop_id):
			found.append(other.level)
	return found


## The npc with this id, or null.
func npc(npc_id: String) -> MapNpc:
	for found in npcs:
		if found.id == npc_id:
			return found
	return null
