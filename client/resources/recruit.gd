class_name Recruit
extends Resource
## Someone who can fight for the player: their unit, how they join and what they cost (content/recruits.json).

## Their character id, also their id in battle.
@export var id: String = ""
@export var unit: UnitDef
## On the roster from the start; otherwise they join by winning `trial`.
@export var starts: bool = false
## The level that recruits them.
@export var trial: String = ""
## What they cost a party, against a level's budget.
@export var wage: int = 0
## One line on what their skill does, for the briefing and scouting.
@export_multiline var skill: String = ""
