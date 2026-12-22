class_name Shortcuts
## Names the keys behind an input action, for tooltips: `Shortcuts.tip("Back to the title screen", "menu")`
## is "Back to the title screen (Esc)".

## Nicer names for keys Godot spells out.
const NAMES := {"Escape": "Esc", "Enter": "Enter", "Kp Enter": "Enter"}


## `text` with the keys of `action` after it in brackets; a name that is not an action ("Ctrl+Enter")
## is shown as it is.
static func tip(text: String, action: String) -> String:
	var keys := keys_of(action)
	return "%s (%s)" % [text, keys] if not keys.is_empty() else text


## The keys bound to `action`, as "E or Enter"; `action` itself when no such action exists.
static func keys_of(action: String) -> String:
	if not InputMap.has_action(action):
		return action
	var names: Array[String] = []
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key == null:
			continue
		var name := key.as_text_physical_keycode() if key.physical_keycode else key.as_text_keycode()
		name = NAMES.get(name, name)
		if name not in names:
			names.append(name)
	return " or ".join(names)
