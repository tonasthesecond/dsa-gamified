extends CanvasLayer
## The Codex: a reference that opens over any screen (F1, or a Codex button) and pauses the game behind it.
## Pages come from CodexPages and unlock a few at a time, as levels are opened and monsters met. A page not
## read yet has a dot in the list, and the Codex buttons count them.

## The Codex was closed.
signal closed
## The player chose to put an example's code in the editor.
signal code_chosen(code: String)
## The number of pages not read yet changed (a page was read or unlocked).
signal unread_changed(count: int)

## Over every screen and its dialogue; HoverUI's popups (128) stay above.
const LAYER := 100
const BACKDROP := Color(0.0, 0.0, 0.0, 0.6)
## Group headings in the page list.
const GROUP_COLOR := Color(1.0, 0.85, 0.3)
const KEYS_HINT := "F1 or Esc closes"
const UNREAD_COLOR := Color(1.0, 0.95, 0.7)
const LOCKED_COLOR := Color(0.55, 0.55, 0.6)
const LIST_WIDTH := 240
const LINE_GAP := 5
## How long "Copied" shows in the header after a Copy link, in seconds.
const COPIED_SECONDS := 1.5

## The pages as last built: {id, group, title, text, code}.
var pages: Array[Dictionary] = []
## True while a level's editor is on screen to take an example (set by BattleScreen).
var editor_open := false
## The page showing, or last shown; "" once new pages unlock, so the next open() starts on one of those.
var page_id: String = ""

var _root: Control
var _list: ItemList
var _search: LineEdit
var _text: RichTextLabel
var _keys: Label
var _back: Button
var _next: Button
## The pages read before this one, for Back.
var _history: Array[String] = []
var _was_paused := false
## What had the keyboard before the Codex opened (the code editor, say), given it back on close.
var _focus_before: Control
## Bumped on every copy, so only the last one's timer puts the header back.
var _copies := 0


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()
	refresh.call_deferred()


## Builds the pages again from what the player has opened and met; call it after either changes.
func refresh() -> void:
	var before := pages.map(func(p: Dictionary) -> String: return p.id)
	pages = CodexPages.all(Progress.has_met, Progress.has_opened)
	if not before.is_empty() and pages.any(func(p: Dictionary) -> bool: return not p.id in before and is_unread(p.id)):
		page_id = ""
	unread_changed.emit(unread())


## True until the player has looked at this page.
func is_unread(id: String) -> bool:
	return not Progress.has_seen("read:" + id)


## How many of the pages open to the player they haven't read.
func unread() -> int:
	return pages.filter(func(p: Dictionary) -> bool: return is_unread(p.id)).size()


## True while the Codex is on screen.
func is_open() -> bool:
	return _root.visible


## Opens on page `id` (such as "state", "unit:worm" or "state#rules", a heading on it), else on the page last
## shown, where it was scrolled to, else the first one not read yet.
func open(id: String = "") -> void:
	refresh()
	if pages.is_empty():
		return
	_search.text = ""
	_fill_list()
	if not is_open():
		_was_paused = get_tree().paused
		get_tree().paused = true
		_focus_before = get_viewport().gui_get_focus_owner()
		_root.show()
		_text.grab_focus()
	for wanted in [id, page_id]:
		if _index_of(wanted.get_slice("#", 0)) >= 0:
			show_page(wanted)
			return
	var fresh := pages.filter(func(p: Dictionary) -> bool: return is_unread(p.id))
	show_page(fresh[0].id if not fresh.is_empty() else pages[0].id)


## Closes the Codex and lets the game go on.
func close() -> void:
	if not is_open():
		return
	_root.hide()
	get_tree().paused = _was_paused
	if is_instance_valid(_focus_before) and _focus_before.is_visible_in_tree():
		_focus_before.grab_focus()
	_focus_before = null
	closed.emit()


## Opens it, or closes it when it is open.
func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Shows page `id` from its top, or from a heading for "page#anchor" (see CodexPages.anchor); the page
## already showing, unchanged, keeps its scroll. Nothing happens for a page that isn't there.
func show_page(id: String, remember: bool = true) -> void:
	var heading := id.get_slice("#", 1) if "#" in id else ""
	id = id.get_slice("#", 0)
	var at := _index_of(id)
	if at < 0:
		return
	var text := "[font_size=22][b]%s[/b][/font_size]\n\n%s" % [pages[at].title, pages[at].text]
	if id != page_id or text != _text.text:
		_text.text = text
		_text.scroll_to_line(0)
	if remember and not page_id.is_empty() and page_id != id:
		_history.append(page_id)
	page_id = id
	if is_unread(id):
		Progress.mark_seen("read:" + id)
		unread_changed.emit(unread())
	_back.disabled = _history.is_empty()
	_next.visible = at + 1 < pages.size()
	if _next.visible:
		_next.text = "Next: %s ▸" % pages[at + 1].title
	if not heading.is_empty():
		_scroll_to_heading.call_deferred(heading)
	for item in _list.item_count:
		if _list.get_item_metadata(item) == id:
			_list.set_item_text(item, _list_text(pages[at]))
			_list.set_item_custom_fg_color(item, Color())
			_list.select(item)
			_list.ensure_current_is_visible()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("codex"):
		get_viewport().set_input_as_handled()
		toggle()
	elif is_open() and event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		close()


## Copies the current page's code block `n` (its Copy link) to the clipboard; "Copied" shows in the header.
func copy_code(n: int) -> void:
	var code: Array = pages[_index_of(page_id)].get("code", [])
	if n < 0 or n >= code.size():
		return
	DisplayServer.clipboard_set(code[n])
	_copies += 1
	var mine := _copies
	_keys.text = "Copied"
	get_tree().create_timer(COPIED_SECONDS).timeout.connect(func() -> void:
		if mine == _copies:
			_keys.text = KEYS_HINT)


## Closes the Codex and hands the current page's code block `n` to the editor; says so when no level is open.
func try_code(n: int) -> void:
	var code: Array = pages[_index_of(page_id)].get("code", [])
	if n < 0 or n >= code.size():
		return
	if not editor_open:
		_keys.text = "Open a level first, then try it there"
		return
	close()
	code_chosen.emit(code[n])


## Goes back to the page read before this one.
func go_back() -> void:
	while not _history.is_empty():
		var id: String = _history.pop_back()
		if _index_of(id) >= 0:
			show_page(id, false)
			return


## Goes on to the page after this one in the list.
func go_next() -> void:
	var at := _index_of(page_id)
	if at + 1 < pages.size():
		show_page(pages[at + 1].id)


## Scrolls the page so the heading with this anchor is at the top; stays put if there is none.
func _scroll_to_heading(heading: String) -> void:
	var lines := _text.get_parsed_text().split("\n")
	for i in lines.size():
		if CodexPages.anchor(lines[i]) == heading:
			_text.scroll_to_paragraph(i)
			return


func _on_meta(meta: Variant) -> void:
	var target := str(meta)
	if target.begins_with("copy:"):
		copy_code(int(target.trim_prefix("copy:")))
	elif target.begins_with("try:"):
		try_code(int(target.trim_prefix("try:")))
	else:
		show_page(target)


func _index_of(id: String) -> int:
	for i in pages.size():
		if pages[i].id == id:
			return i
	return -1


# --- Layout ---

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(func(event: InputEvent) -> void:  # a click outside closes it; the wheel doesn't
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close())
	_root.add_child(backdrop)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left = 0.04
	panel.anchor_right = 0.96
	panel.anchor_top = 0.04
	panel.anchor_bottom = 0.96
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "Codex"
	title.theme_type_variation = &"HeaderLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keys = Label.new()
	_keys.text = KEYS_HINT
	_keys.theme_type_variation = &"MutedLabel"
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.pressed.connect(close)
	header.add_child(title)
	header.add_child(_keys)
	header.add_child(close_button)
	column.add_child(header)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	_list = ItemList.new()
	_list.custom_minimum_size.x = LIST_WIDTH
	_list.item_selected.connect(func(item: int) -> void: show_page(str(_list.get_item_metadata(item))))
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = LIST_WIDTH
	_search = LineEdit.new()
	_search.placeholder_text = "Search, e.g. heal"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _fill_list())
	_search.text_submitted.connect(func(_text: String) -> void: _show_first_match())
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_search)
	side.add_child(_list)
	split.add_child(side)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.selection_enabled = true
	_text.focus_mode = Control.FOCUS_ALL
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.meta_clicked.connect(_on_meta)
	_text.add_theme_constant_override("line_separation", LINE_GAP)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var reader := VBoxContainer.new()
	reader.add_theme_constant_override("separation", 8)
	reader.add_child(_text)
	var footer := HBoxContainer.new()
	_back = Button.new()
	_back.text = "◂ Back"
	_back.pressed.connect(go_back)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next = Button.new()
	_next.pressed.connect(go_next)
	for part: Control in [_back, gap, _next]:
		footer.add_child(part)
	reader.add_child(footer)
	split.add_child(reader)


## Lists the pages, under their groups; with a search, only those whose title or text has it.
func _fill_list() -> void:
	_list.clear()
	var group := ""
	for found in matching(_search.text):
		if found.group != group:
			group = found.group
			var heading := _list.add_item(group.to_upper())
			_list.set_item_selectable(heading, false)
			_list.set_item_custom_fg_color(heading, GROUP_COLOR)
			_list.set_item_metadata(heading, "")
		var item := _list.add_item(_list_text(found))
		_list.set_item_metadata(item, found.id)
		if is_unread(found.id):
			_list.set_item_custom_fg_color(item, UNREAD_COLOR)
		if found.id == page_id:
			_list.select(item)


	var locked := CodexPages.total() - pages.size()
	if locked > 0 and _search.text.strip_edges().is_empty():
		var note := _list.add_item("%d more unlock as you play" % locked)
		_list.set_item_selectable(note, false)
		_list.set_item_custom_fg_color(note, LOCKED_COLOR)
		_list.set_item_metadata(note, "")


## A page's line in the list, with a dot until it is read.
func _list_text(found: Dictionary) -> String:
	return ("● " if is_unread(found.id) else "   ") + str(found.title)


## The pages whose title or text holds `query`, ignoring case; every page for an empty one.
func matching(query: String) -> Array[Dictionary]:
	query = query.strip_edges()
	if query.is_empty():
		return pages
	var found: Array[Dictionary] = []
	found.assign(pages.filter(func(p: Dictionary) -> bool: return p.title.containsn(query) or p.text.containsn(query)))
	return found


func _show_first_match() -> void:
	var found := matching(_search.text)
	if not found.is_empty():
		show_page(found[0].id)
