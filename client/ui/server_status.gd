class_name ServerStatus
extends Label
## One line saying whether the compile service answers `GET /health`, and how busy it is;
## checked every few seconds while shown.

const POLL_SECONDS := 10.0
const TIMEOUT_SECONDS := 5.0

var _request := HTTPRequest.new()
var _timer := Timer.new()


func _ready() -> void:
	_request.timeout = TIMEOUT_SECONDS
	_request.request_completed.connect(_on_answer)
	add_child(_request)
	_timer.wait_time = POLL_SECONDS
	_timer.timeout.connect(check)
	add_child(_timer)
	visibility_changed.connect(_on_visibility_changed)
	text = "Checking the server…"
	_on_visibility_changed()


## Asks the server now; does nothing while a check is under way.
func check() -> void:
	if _request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var url := Config.settings.server_url.trim_suffix("/") + "/health"
	if _request.request(url) != OK:
		show_answer({})


## Shows a /health reply; an empty one means no answer.
func show_answer(reply: Dictionary) -> void:
	if reply.get("status") != "ok":
		text = "✗ The game server is not answering, so code can't run yet. It is checked again shortly."
		tooltip_text = Config.settings.server_url
		return
	var running := int(reply.get("instances", 0))
	var most := int(reply.get("max_instances", 0))
	if most > 0 and running >= most:
		text = "● The server is busy (%d battles running); a submit may wait a little." % running
	else:
		text = "● The server is ready."
	tooltip_text = "%s: %d of %d battle slots in use, %d compiling" % [Config.settings.server_url,
		running, most, int(reply.get("compiling", 0))]


func _on_answer(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var reply: Variant = JSON.parse_string(body.get_string_from_utf8()) \
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	show_answer(reply if reply is Dictionary else {})


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		check()
		_timer.start()
	else:
		_timer.stop()
