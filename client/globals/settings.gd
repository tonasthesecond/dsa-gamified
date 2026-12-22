extends Node
## The player's settings, apart from the save: window size, fullscreen (F11 toggles it) and the map's
## zoom, in user://settings.cfg. Tests switch to their own file with use_file, like Progress.

const DEFAULT_PATH := "user://settings.cfg"
const FULLSCREEN_KEY := KEY_F11
const SAVE_DELAY := 0.5  # seconds after the last resize before the size is written
const MIN_WINDOW := Vector2i(800, 500)

var path: String = DEFAULT_PATH
var _config := ConfigFile.new()
var _resize_timer: Timer


func _ready() -> void:
	_resize_timer = Timer.new()
	_resize_timer.one_shot = true
	_resize_timer.wait_time = SAVE_DELAY
	_resize_timer.timeout.connect(_remember_window)
	add_child(_resize_timer)
	use_file(DEFAULT_PATH)
	if _has_window():
		_apply_window()
		get_window().size_changed.connect(_resize_timer.start)


## Switches to another settings file and loads it; tests use their own.
func use_file(file_path: String) -> void:
	path = file_path
	_config = ConfigFile.new()
	_config.load(file_path)  # a missing or unreadable file leaves the defaults


## The world map's camera zoom, 1 by default.
func map_zoom() -> float:
	return float(_config.get_value("map", "zoom", 1.0))


## Remembers the world map's zoom.
func set_map_zoom(zoom: float) -> void:
	if is_equal_approx(zoom, map_zoom()):
		return
	_config.set_value("map", "zoom", zoom)
	_save()


## True when the game fills the screen.
func is_fullscreen() -> bool:
	return bool(_config.get_value("window", "fullscreen", false))


## Fills the screen, or goes back to the window, and remembers it.
func set_fullscreen(on: bool) -> void:
	_config.set_value("window", "fullscreen", on)
	_save()
	if _has_window():
		_apply_window()


## The window size last chosen, or (0, 0) when none was saved.
func window_size() -> Vector2i:
	return _config.get_value("window", "size", Vector2i.ZERO)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == FULLSCREEN_KEY:
		get_viewport().set_input_as_handled()
		set_fullscreen(not is_fullscreen())


# --- Window ---

## False when headless (tests): there is no window to size.
func _has_window() -> bool:
	return DisplayServer.get_name() != "headless" and not OS.has_feature("web")


func _apply_window() -> void:
	var window := get_window()
	if is_fullscreen():
		window.mode = Window.MODE_FULLSCREEN
		return
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED
	var size := window_size()
	if size.x >= MIN_WINDOW.x and size.y >= MIN_WINDOW.y and window.mode == Window.MODE_WINDOWED:
		var screen := DisplayServer.screen_get_usable_rect(window.current_screen)
		window.size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
		window.position = screen.position + (screen.size - window.size) / 2


## Keeps the size of a plain window (not fullscreen or maximized), once resizing settles.
func _remember_window() -> void:
	var window := get_window()
	if window.mode != Window.MODE_WINDOWED or window.size == window_size():
		return
	_config.set_value("window", "size", window.size)
	_save()


func _save() -> void:
	_config.save(path)
