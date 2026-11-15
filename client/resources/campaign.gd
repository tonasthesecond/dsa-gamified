class_name Campaign
extends Resource
## The campaign's chapters and levels in order, which levels are open, and how they join up on the map.

@export var chapters: Array[Chapter] = []
@export var stages: Array[CampaignStage] = []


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


## The chapter a level belongs to, or null.
func chapter_of(level_id: String) -> Chapter:
	var found := stage(level_id)
	if found == null:
		return null
	for chapter in chapters:
		if chapter.id == found.chapter:
			return chapter
	return null


## The levels joined to this one by a path: the ones it requires and the ones that require it.
func neighbours(level_id: String) -> Array[String]:
	var found: Array[String] = []
	for other in stages:
		if other.level == level_id:
			found.append_array(other.requires)
		elif other.requires.has(level_id):
			found.append(other.level)
	return found
