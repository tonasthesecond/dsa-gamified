#!/usr/bin/env bash
# Headless playtest: scripts/playtest.sh <level-id> <Submission.java>
# Uses a server on :18090 (started on first use, left running; stop with scripts/playtest.sh --stop).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export JAVA_HOME=~/.local/jdk-17 PATH=~/.local/jdk-17/bin:$PATH
PORT=${PLAYTEST_PORT:-18090}
PIDF=/tmp/dsa-playtest-server.pid
if [ "${1:-}" = "--stop" ]; then [ -f $PIDF ] && pkill -P "$(cat $PIDF)"; kill "$(cat $PIDF)" 2>/dev/null; rm -f $PIDF; exit 0; fi
if ! curl -sf localhost:$PORT/health >/dev/null; then
  (cd "$ROOT/server" && PORT=$PORT setsid ./gradlew run -q >/tmp/dsa-playtest-server.log 2>&1 & echo $! >$PIDF)
  for i in $(seq 60); do curl -sf localhost:$PORT/health >/dev/null && break; sleep 2; done
fi
~/applications/godot/godot --headless --path "$ROOT/client" res://tests/play_level.tscn -- --server http://localhost:$PORT --level "$1" --source "$(realpath "$2")" 2>&1 | grep -v -E "^(Godot Engine|\s*$|WARNING: .*ObjectDB|ERROR: .*resources still in use|\s+at: (cleanup|clear))"
