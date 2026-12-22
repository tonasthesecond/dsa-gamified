class_name UnitDef
extends Resource
## A kind of unit: name, stats and moves, with no side or controller.

## Its file name in content/units/; set by Content, shown to the student as "unit".
@export var id: String = ""
## Shown to the student and in the log.
@export var name: String = ""
@export var stats: Stats
## TelegraphController uses the first.
@export var moves: Array[Move] = []
## What TacticsController picks, the first that holds each turn; empty, or none holding, plays like
## TelegraphController.
@export var tactics: Array[Tactic] = []
## The data structure this kind of unit shows the student, or null for a plain unit.
@export var body: Body
## The question about the body whose right answer makes a hit on this unit a crit.
@export var crit: Problem
## This unit's own resources for its skills, such as mana; null for none.
@export var kit: Kit
