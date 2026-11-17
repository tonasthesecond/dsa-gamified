class_name ServerStudentCode
extends StudentCode
## The student's code on the compile service: /start per battle, /decide per call.

## Added to the per-call timeout for the round trip.
const SLACK_MS := 5000

var _connection: ServerConnection
var _build: String
var _timeout_ms: int
var _instance: String = ""


func _init(connection: ServerConnection, build: String, timeout_ms: int) -> void:
	_connection = connection
	_build = build
	_timeout_ms = timeout_ms


func start() -> Dictionary:
	var path := "/start?build=%s&timeout_ms=%d" % [_build.uri_encode(), _timeout_ms]
	var reply := _checked(_connection.post_when_free(path, "", _timeout_ms + SLACK_MS))
	if reply.has("abort"):
		return reply
	_instance = reply.instance
	return {"error": reply.error}


func party(scouting: Dictionary) -> Dictionary:
	var reply := _call("/party?instance=%s" % _instance.uri_encode(), JSON.stringify(scouting, "", false))
	if reply.has("abort"):
		return reply
	return {"party": reply.get("party"), "error": reply.error}


func decide(state: Dictionary) -> Dictionary:
	var reply := _call("/decide?instance=%s" % _instance.uri_encode(), JSON.stringify(state, "", false))
	if reply.has("abort"):
		return reply
	return {"action": reply.action, "error": reply.error, "console": str(reply.get("console", ""))}


func _call(path: String, body: String) -> Dictionary:
	return _checked(_connection.post(path, body, _timeout_ms + SLACK_MS))


## Turns a reply that is not "ok" into {"abort": ...}, and keeps what the code printed.
func _checked(reply: Dictionary) -> Dictionary:
	if reply.has("transport"):
		return {"abort": reply.transport, "transport": true}
	if reply.get("status") != "ok":
		return {"abort": "%s: %s" % [reply.get("status"), reply.get("message")]}
	console += str(reply.get("console", ""))
	return reply
