class_name Chapter
extends Resource
## One chapter of the campaign: an idea, and the region of the map its levels sit in.

## What CampaignStage.chapter names.
@export var id: String = ""
## Shown on the map, such as "2. Lists".
@export var title: String = ""
## The chapter's idea in a few words, such as "pointers and cycles".
@export var idea: String = ""
## The map region's colour behind its levels.
@export var color: Color = Color(0.15, 0.15, 0.18)
## Played the first time the hero stands in this chapter.
@export var intro: Dialogue
