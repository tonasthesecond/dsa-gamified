class_name Dialogue
extends Resource
## A few lines someone says on the map, each written "Speaker: text"; a line without a speaker is narration.

const MAX_SPEAKER := 20  # a longer "...: " prefix is part of the text, not a name

@export var lines: PackedStringArray = []


## Returns line `index` as {speaker, text}; `speaker` is "" for narration.
func line(index: int) -> Dictionary:
	var raw := lines[index]
	var colon := raw.find(": ")
	var speaker := raw.substr(0, colon) if colon > 0 else ""
	if speaker.length() <= MAX_SPEAKER and not speaker.contains("\""):
		return {"speaker": speaker, "text": raw.substr(colon + 2) if colon > 0 else raw}
	return {"speaker": "", "text": raw}
