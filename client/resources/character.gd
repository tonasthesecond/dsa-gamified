class_name Character
extends Resource
## Someone who speaks in the story, from content/characters.json: their name, how they look and their
## colour. A dialogue line "Ada: ..." finds them by name or id.

## The key in characters.json; a MapNpc's id names one.
@export var id: String = ""
@export var name: String = ""
## A sprite in content/art/units/ by name, such as "Guide".
@export var look: String = "Guide"
@export var color: Color = Color.WHITE
## Who they are, for whoever writes their lines; never shown.
@export_multiline var about: String = ""
