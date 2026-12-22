extends Node
## Debug builds on Linux: watches whether the compile server answers, and can start `server/`'s
## `./gradlew run` from the game (stopped again when the game quits). Never in a release or web build.

enum Status { UNAVAILABLE, DOWN, STARTING, UP }

signal status_changed(status: Status)

const POLL_SECONDS := 2.0
const STARTING_POLL_SECONDS := 0.5
const START_TIMEOUT_MS := 120000  # a cold Gradle build can take a while
const LOG := "user://dev_server.log"

var status: Status = Status.UNAVAILABLE
## Why the last start failed, or "".
var failure: String = ""

var _pid: int = -1  # the process group we started, or -1
var _started_at: int = 0
var _probe: StreamPeerTCP
var _timer := Timer.new()
var _host: String = ""
var _port: int = 0


func _ready() -> void:
	if not _parse_url(Config.settings.server_url) or not can_start():
		return
	_timer.timeout.connect(_poll)
	add_child(_timer)
	_set_status(Status.DOWN)
	_poll()


func _exit_tree() -> void:
	stop()


## True when this build may start the server: a debug build on Linux, a local server_url and
## a `server/gradlew` next to the client folder.
func can_start() -> bool:
	return OS.is_debug_build() and OS.get_name() == "Linux" and not OS.has_feature("web") \
		and _host in ["localhost", "127.0.0.1"] and FileAccess.file_exists(server_dir().path_join("gradlew"))


## The server project's folder: `server/` next to `client/`.
func server_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../server").simplify_path()


## Starts `./gradlew run` in its own process group, with JAVA_HOME from the environment or
## `~/.local/jdk-17`; output goes to user://dev_server.log. Does nothing unless DOWN.
func start() -> void:
	if status != Status.DOWN:
		return
	var script := "if [ -z \"$JAVA_HOME\" ] && [ -d \"$HOME/.local/jdk-17\" ]; then export JAVA_HOME=\"$HOME/.local/jdk-17\"; fi; " \
		+ "[ -n \"$JAVA_HOME\" ] && export PATH=\"$JAVA_HOME/bin:$PATH\"; " \
		+ "cd %s && exec ./gradlew run -q --console=plain > %s 2>&1 < /dev/null" % [
			_shell_quote(server_dir()), _shell_quote(ProjectSettings.globalize_path(LOG))]
	_pid = OS.create_process("bash", ["-c", script])  # Godot makes it a session and group leader
	if _pid <= 0:
		_pid = -1
		failure = "could not run bash"
		_set_status(Status.DOWN)
		return
	failure = ""
	_started_at = Time.get_ticks_msec()
	_set_status(Status.STARTING)
	_poll()


## Stops the server if this game started it; one started from a terminal is left alone.
func stop() -> void:
	if _pid > 0:
		OS.execute("kill", ["-TERM", "--", "-%d" % _pid])
		_pid = -1


## Whether this game started the server that is running.
func started_here() -> bool:
	return _pid > 0


# --- Watching ---

## Connects to the server's port; the next poll reads whether that worked.
func _poll() -> void:
	if _probe:
		_probe.poll()
		var answered := _probe.get_status() == StreamPeerTCP.STATUS_CONNECTED
		var waiting := _probe.get_status() == StreamPeerTCP.STATUS_CONNECTING
		if not waiting:
			_probe.disconnect_from_host()
			_probe = null
			_settle(answered)
	if _probe == null:
		_probe = StreamPeerTCP.new()
		if _probe.connect_to_host(_host, _port) != OK:
			_probe = null
	_timer.start(STARTING_POLL_SECONDS if status == Status.STARTING else POLL_SECONDS)


func _settle(answered: bool) -> void:
	if answered:
		_set_status(Status.UP)
	elif status == Status.STARTING:
		if _pid > 0 and not OS.is_process_running(_pid):
			_give_up("the server exited; see %s" % ProjectSettings.globalize_path(LOG))
		elif Time.get_ticks_msec() - _started_at > START_TIMEOUT_MS:
			stop()
			_give_up("no answer after %d s; see %s" % [START_TIMEOUT_MS / 1000, ProjectSettings.globalize_path(LOG)])
	else:
		_set_status(Status.DOWN)


func _give_up(reason: String) -> void:
	_pid = -1
	failure = reason
	push_warning("DevServer: " + reason)
	_set_status(Status.DOWN)


func _set_status(new_status: Status) -> void:
	if new_status == status:
		return
	status = new_status
	status_changed.emit(status)


## `text` in single quotes, safe as one shell word.
static func _shell_quote(text: String) -> String:
	return "'" + text.replace("'", "'\\''") + "'"


func _parse_url(url: String) -> bool:
	var rest := url.strip_edges().trim_prefix("http://")
	if rest.begins_with("https://"):
		return false
	rest = rest.get_slice("/", 0)
	_host = rest.get_slice(":", 0)
	_port = int(rest.get_slice(":", 1)) if rest.contains(":") else 80
	return not _host.is_empty()
