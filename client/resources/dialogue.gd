class_name Dialogue
extends Resource
## Lines to show one at a time, each written "Speaker: text"; a line without a speaker is narration.
## A line may point at part of the screen (`focus`), such as "editor" on the battle screen.

const MAX_SPEAKER := 20  # a longer "...: " prefix is part of the text, not a name

@export var lines: PackedStringArray = []
## Per line, what it points at, or "" for nothing; shorter than `lines` means "" for the rest.
@export var focus: PackedStringArray = []


## Returns line `index` as {speaker, text, focus}; `speaker` is "" for narration.
func line(index: int) -> Dictionary:
	var raw := lines[index]
	var pointed := focus[index] if index < focus.size() else ""
	var colon := raw.find(": ")
	var speaker := raw.substr(0, colon) if colon > 0 else ""
	if speaker.length() <= MAX_SPEAKER and not speaker.contains("\""):
		return {"speaker": speaker, "text": raw.substr(colon + 2) if colon > 0 else raw, "focus": pointed}
	return {"speaker": "", "text": raw, "focus": pointed}
