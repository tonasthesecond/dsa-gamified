extends CanvasLayer
## The Codex: a reference that opens over any screen (F1, or a Codex button) and pauses the game behind it.
## Pages come from CodexPages: the basics, every move, and a page per monster met (Progress.has_met).

## The Codex was closed.
signal closed

## Over every screen and its dialogue; HoverUI's popups (128) stay above.
const LAYER := 100
const BACKDROP := Color(0.0, 0.0, 0.0, 0.6)
## Group headings in the page list.
const GROUP_COLOR := Color(1.0, 0.85, 0.3)
const KEYS_HINT := "F1 or Esc closes"
## How long "Copied" shows in the header after a Copy link, in seconds.
const COPIED_SECONDS := 1.5

## The pages as last built: {id, group, title, text, code}.
var pages: Array[Dictionary] = []
## The page showing, or last shown.
var page_id: String = ""

var _root: Control
var _list: ItemList
var _search: LineEdit
var _text: RichTextLabel
var _keys: Label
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


## True while the Codex is on screen.
func is_open() -> bool:
	return _root.visible


## Opens on page `id` (such as "state", "unit:worm" or "state#rules", a heading on it), else on the page last
## shown, where it was scrolled to, else the first.
func open(id: String = "") -> void:
	pages = CodexPages.all(Progress.has_met)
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
	show_page(pages[0].id)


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
func show_page(id: String) -> void:
	var heading := id.get_slice("#", 1) if "#" in id else ""
	id = id.get_slice("#", 0)
	var at := _index_of(id)
	if at < 0:
		return
	var text := "[font_size=22][b]%s[/b][/font_size]\n\n%s" % [pages[at].title, pages[at].text]
	if id != page_id or text != _text.text:
		_text.text = text
		_text.scroll_to_line(0)
	page_id = id
	if not heading.is_empty():
		_scroll_to_heading.call_deferred(heading)
	for item in _list.item_count:
		if _list.get_item_metadata(item) == id:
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
	panel.anchor_left = 0.08
	panel.anchor_right = 0.92
	panel.anchor_top = 0.06
	panel.anchor_bottom = 0.94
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
	_list.custom_minimum_size.x = 200
	_list.item_selected.connect(func(item: int) -> void: show_page(str(_list.get_item_metadata(item))))
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 200
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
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
	split.add_child(_text)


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
		var item := _list.add_item("  " + found.title)
		_list.set_item_metadata(item, found.id)
		if found.id == page_id:
			_list.select(item)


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
