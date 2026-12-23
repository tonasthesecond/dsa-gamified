#!/usr/bin/env bash
# End-to-end: starts the service and drives /build, /start, /party, /decide and /close
# with every examples/ case, through the real javac -> TeaVM -> node pipeline.
set -uo pipefail

cd "$(dirname "$0")/.."

command -v node >/dev/null || { echo "node is required"; exit 1; }
command -v python3 >/dev/null || { echo "python3 is required (used to read the responses)"; exit 1; }

# Its own ports (PORT to PORT+3), so a server you left running on 8080 is never the one tested.
PORT="${E2E_PORT:-18080}"
ROOT="http://localhost:$PORT"
TMP=$(mktemp -d)
SERVER_PID=""
BUSY_PID=""
CGROUP_UNIT=""
fails=0

cleanup() {
    [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
    [ -n "$BUSY_PID" ] && kill "$BUSY_PID" 2>/dev/null
    [ -n "$CGROUP_UNIT" ] && systemctl --user stop "$CGROUP_UNIT" 2>/dev/null
    rm -rf "$TMP"
}
trap cleanup EXIT

# Read one field out of a response: get <file> <dotted.path>
get() {
    python3 - "$1" "$2" <<'PY'
import json, sys
cur = json.load(open(sys.argv[1]))
for part in sys.argv[2].split('.'):
    cur = cur[int(part)] if part.isdigit() else cur[part]
print('' if cur is None else json.dumps(cur, separators=(',', ':')) if isinstance(cur, (dict, list)) else cur)
PY
}

ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

expect() { # expect <label> <actual> <expected>
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi
}

expect_contains() { # expect_contains <label> <haystack> <needle>
    case "$2" in *"$3"*) ok "$1";; *) bad "$1 (got '$2', want something containing '$3')";; esac
}

expect_matches() { # expect_matches <label> <haystack> <regex>
    if echo "$2" | grep -Eq "$3"; then ok "$1"; else bad "$1 (got '$2', want /$3/)"; fi
}

# This checkout's host.js: every battle this suite starts names it (bwrap binds it), and a
# server you left running from another checkout does not.
HOST_JS="$PWD/runner/host.js"

echo "== building and starting the server"
./gradlew -q installDist || { echo "build failed"; exit 1; }
PORT="$PORT" build/install/server/bin/server > "$TMP/server.log" 2>&1 &
SERVER_PID=$!
wait_for() { # wait_for <root> <log>: stops the suite, with the log, if no server answers
    for _ in $(seq 1 60); do
        curl -s -o /dev/null -X POST "$1/close" && return
        sleep 1
    done
    echo "FAIL: no server at $1; its log:"; cat "$2"; exit 1
}
wait_for "$ROOT" "$TMP/server.log"
expect_contains "the server sandboxes battles with bwrap" "$(cat "$TMP/server.log")" "sandbox: bwrap"

echo "== cases"

STATE=tests/state.json

build() { # build <case>: writes $TMP/<case>.build.json, prints the build id
    curl -s --data-binary @"examples/$1/Submission.java" "$ROOT/build" -o "$TMP/$1.build.json"
    get "$TMP/$1.build.json" build
}

start() { # start <build> <out> [timeout_ms]: prints the instance id
    curl -s -X POST "$ROOT/start?build=$1${3:+&timeout_ms=$3}" -o "$TMP/$2"
    get "$TMP/$2" instance
}

decide() { # decide <instance> <out> [state file]
    curl -s --data-binary @"${3:-$STATE}" "$ROOT/decide?instance=$1" -o "$TMP/$2"
}

party() { # party <instance> <out> [scouting file]
    curl -s --data-binary @"${3:-tests/scouting.json}" "$ROOT/party?instance=$1" -o "$TMP/$2"
}

close_build() { # close_build <build> <out>
    curl -s -X POST "$ROOT/close?build=$1" -o "$TMP/$2"
}

b=$(build first_enemy)
expect "first enemy: build status" "$(get "$TMP/first_enemy.build.json" status)" "ok"
i=$(start "$b" first_enemy.start.json)
expect "first enemy: start status" "$(get "$TMP/first_enemy.start.json" status)" "ok"
expect "first enemy: start has no error" "$(get "$TMP/first_enemy.start.json" error)" ""
decide "$i" first_enemy.decide.json
expect "first enemy: decide status" "$(get "$TMP/first_enemy.decide.json" status)" "ok"
expect "first enemy: the command comes back as a Map" "$(get "$TMP/first_enemy.decide.json" action)" '{"move":"attack","targets":["e3"]}'
party "$i" first_enemy.party.json
expect "no party(): status" "$(get "$TMP/first_enemy.party.json" status)" "ok"
expect "no party(): null, the level's own party" "$(get "$TMP/first_enemy.party.json" party)" ""
expect "no party(): no error" "$(get "$TMP/first_enemy.party.json" error)" ""
decide "$i" first_enemy.bad_state.json <(echo 'not json')
expect "a state that is not JSON: status" "$(get "$TMP/first_enemy.bad_state.json" status)" "bad_request"
expect_contains "a state that is not JSON: message" "$(get "$TMP/first_enemy.bad_state.json" message)" "not JSON"
decide "$i" first_enemy.after_bad.json
expect "a bad state does not end the battle" "$(get "$TMP/first_enemy.after_bad.json" action)" '{"move":"attack","targets":["e3"]}'
close_build "$b" first_enemy.close.json
expect "close: status" "$(get "$TMP/first_enemy.close.json" status)" "ok"
close_build "$b" first_enemy.close_again.json
expect "close twice: status" "$(get "$TMP/first_enemy.close_again.json" status)" "unknown_build"
decide "$i" first_enemy.after_close.json
expect "decide after close: status" "$(get "$TMP/first_enemy.after_close.json" status)" "unknown_instance"

b=$(build persists)
i=$(start "$b" persists.start.json)
decide "$i" persists.1.json
decide "$i" persists.2.json
expect "fields persist within a battle: first call" "$(get "$TMP/persists.1.json" action.args.0)" "1"
expect "fields persist within a battle: second call" "$(get "$TMP/persists.2.json" action.args.0)" "2"
i2=$(start "$b" persists.restart.json)
decide "$i2" persists.3.json
expect "a new /start is a fresh Submission" "$(get "$TMP/persists.3.json" action.args.0)" "1"
decide "$i" persists.old.json
expect "the replaced battle is gone" "$(get "$TMP/persists.old.json" status)" "unknown_instance"
close_build "$b" persists.close.json

build missing_semicolon > /dev/null
expect "missing semicolon: status" "$(get "$TMP/missing_semicolon.build.json" status)" "compile_error"
expect_matches "missing semicolon: message points at a line" \
    "$(get "$TMP/missing_semicolon.build.json" message)" "Submission\.java:[0-9]+"
expect "missing semicolon: no build" "$(get "$TMP/missing_semicolon.build.json" build)" ""

build old_string > /dev/null
expect "decide returning a String: status" "$(get "$TMP/old_string.build.json" status)" "compile_error"
expect_contains "decide returning a String: javac says why" "$(get "$TMP/old_string.build.json" message)" "String"

b=$(build command)
i=$(start "$b" command.start.json)
party "$i" command.party.json
expect "party(): status" "$(get "$TMP/command.party.json" status)" "ok"
expect "party(): the ids it picked" "$(get "$TMP/command.party.json" party)" '["knight","mira"]'
decide "$i" command.decide.json
expect "Command: every part, in order" "$(get "$TMP/command.decide.json" action)" \
    '{"move":"volley","targets":["e3","e1"],"crit":4,"rules":{"median":21.5,"lowest":null},"args":[0,3,"LRL"]}'
curl -s --data-binary 'not json' "$ROOT/party?instance=$i" -o "$TMP/command.bad_party.json"
expect "party with bad scouting: status" "$(get "$TMP/command.bad_party.json" status)" "bad_request"
close_build "$b" command.close.json

b=$(build player)
expect "Player: build status" "$(get "$TMP/player.build.json" status)" "ok"
i=$(start "$b" player.start.json)
party "$i" player.party.json
expect "Player: party() with team()" "$(get "$TMP/player.party.json" party)" '["cleric","knight"]'
expect "Player: party() sees the enemies" "$(get "$TMP/player.party.json" console)" "party: 1 e1 Goblin 0/0 hp me=null"
decide "$i" player.1.json tests/player_state.json
expect "Player: an order with every answer, a Node and a Unit sent as ids" "$(get "$TMP/player.1.json" action)" \
    '{"move":"attack","targets":["e1"],"crit":"n3","rules":{"median":5.5},"args":[1,"e1"]}'
expect "Player: every field" "$(get "$TMP/player.1.json" console)" "calls 1 turn 1
me pip Pip 20/24 hp truetruefalsetrue
stats 4 1 6 2
statuses truefalsefalse
mana 2/6 and 0
rope r2 (e1) -> r1 (e4) -> null
intents [cheap_shot pip] []
row [2, 5, 8] target 5 head null
list n2 (8) -> n1 (1) -> null
plain null0null
all [7, 4, 9, 1, 8, 2, 5, 8]
rules truefalse"
on_turn() { sed "s/^{\"turn\":1/{\"turn\":$1/" tests/player_state.json; }
decide "$i" player.2.json <(on_turn 2)
expect "Player: an order by id" "$(get "$TMP/player.2.json" action)" '{"move":"heal","targets":["knight"]}'
decide "$i" player.3.json <(on_turn 3)
expect "Player: an array of targets, and a null crit" "$(get "$TMP/player.3.json" action)" \
    '{"move":"volley","targets":["e1","e2","e3","e4"],"crit":null}'
decide "$i" player.4.json <(on_turn 4)
expect "Player: a null target says so" "$(get "$TMP/player.4.json" error.message)" 'the target of "attack" is null'
close_build "$b" player.close.json

build player_typo > /dev/null
expect "Player: a misspelt field: status" "$(get "$TMP/player_typo.build.json" status)" "compile_error"
expect_contains "Player: a misspelt field: its line in the student's file" \
    "$(get "$TMP/player_typo.build.json" message)" "Submission.java:6: error: cannot find symbol"

b=$(build bad_return)
i=$(start "$b" bad_return.start.json)
decide "$i" bad_return.decide.json
expect "a command holding an Object: error kind" "$(get "$TMP/bad_return.decide.json" error.kind)" "bad_return"
expect_contains "a command holding an Object: names it" "$(get "$TMP/bad_return.decide.json" error.message)" "java.lang.Object"
expect "a command holding an Object: no action" "$(get "$TMP/bad_return.decide.json" action)" ""
party "$i" bad_return.party.json
expect "a party that contains itself: error kind" "$(get "$TMP/bad_return.party.json" error.kind)" "bad_return"
expect_contains "a party that contains itself: says so" "$(get "$TMP/bad_return.party.json" error.message)" "contain itself"
close_build "$b" bad_return.close.json

build package_line > /dev/null
expect "package line: status" "$(get "$TMP/package_line.build.json" status)" "compile_error"

build js_interop > /dev/null
expect "js interop: status" "$(get "$TMP/js_interop.build.json" status)" "compile_error"
expect_contains "js interop: org.teavm is not visible" \
    "$(get "$TMP/js_interop.build.json" message)" "org.teavm.jso"

b=$(build infinite_loop)
i=$(start "$b" infinite_loop.start.json 700)
started=$(date +%s%N)
decide "$i" infinite_loop.decide.json
elapsed_ms=$((($(date +%s%N) - started) / 1000000))
expect "infinite loop: status" "$(get "$TMP/infinite_loop.decide.json" status)" "ok"
expect "infinite loop: error kind" "$(get "$TMP/infinite_loop.decide.json" error.kind)" "timeout"
expect_contains "infinite loop: message has the timeout the client chose" \
    "$(get "$TMP/infinite_loop.decide.json" error.message)" "700 ms"
if [ "$elapsed_ms" -ge 600 ] && [ "$elapsed_ms" -le 3000 ]; then
    ok "infinite loop: took ${elapsed_ms} ms (700 ms timeout)"
else
    bad "infinite loop: took ${elapsed_ms} ms, expected about 700"
fi
decide "$i" infinite_loop.again.json
expect "infinite loop: the battle is over after a timeout" \
    "$(get "$TMP/infinite_loop.again.json" status)" "unknown_instance"
start "$b" infinite_loop.restart.json > /dev/null
expect "infinite loop: the same build can start again" "$(get "$TMP/infinite_loop.restart.json" status)" "ok"
curl -s -X POST "$ROOT/start?build=$b&timeout_ms=0" -o "$TMP/timeout_zero.json"
expect "timeout_ms=0: status" "$(get "$TMP/timeout_zero.json" status)" "bad_request"
close_build "$b" infinite_loop.close.json

b=$(build throws)
i=$(start "$b" throws.start.json)
decide "$i" throws.decide.json
expect "throws: status" "$(get "$TMP/throws.decide.json" status)" "ok"
expect "throws: error kind" "$(get "$TMP/throws.decide.json" error.kind)" "threw"
expect "throws: exception class" "$(get "$TMP/throws.decide.json" error.exception)" "java.lang.IllegalStateException"
expect "throws: message, quote and newline intact" "$(get "$TMP/throws.decide.json" error.message)" \
    "$(printf 'he said "boom"\nand then it broke')"
close_build "$b" throws.close.json

b=$(build throws_in_constructor)
start "$b" throws_in_constructor.start.json > /dev/null
expect "constructor throws: status" "$(get "$TMP/throws_in_constructor.start.json" status)" "ok"
expect "constructor throws: error kind" "$(get "$TMP/throws_in_constructor.start.json" error.kind)" "threw"
expect "constructor throws: where" "$(get "$TMP/throws_in_constructor.start.json" error.in)" "constructor"
expect "constructor throws: message" "$(get "$TMP/throws_in_constructor.start.json" error.message)" "not ready"
close_build "$b" throws_in_constructor.close.json

b=$(build returns_null)
i=$(start "$b" returns_null.start.json)
decide "$i" returns_null.decide.json
expect "returns null: error kind" "$(get "$TMP/returns_null.decide.json" error.kind)" "returned_null"
close_build "$b" returns_null.close.json

b=$(build missing_key)
i=$(start "$b" missing_key.start.json)
decide "$i" missing_key.decide.json
expect "missing key: error kind" "$(get "$TMP/missing_key.decide.json" error.kind)" "threw"
expect_contains "missing key: message names the key" "$(get "$TMP/missing_key.decide.json" error.message)" '"hpp"'
close_build "$b" missing_key.close.json

b=$(build fake_marker)
i=$(start "$b" fake_marker.start.json)
decide "$i" fake_marker.decide.json
expect "fake reply line: the real action wins" "$(get "$TMP/fake_marker.decide.json" action)" '{"move":"pass"}'
expect_contains "fake reply line: console has the printed text" \
    "$(get "$TMP/fake_marker.decide.json" console)" "thinking about my move"
expect_contains "fake reply line: console has the fake line" \
    "$(get "$TMP/fake_marker.decide.json" console)" '"action":{"move":"win"}'
expect_contains "fake reply line: console has an unfinished line" \
    "$(get "$TMP/fake_marker.decide.json" console)" "no newline at the end"
close_build "$b" fake_marker.close.json

b=$(build floods_output)
i=$(start "$b" floods_output.start.json 10000)
decide "$i" floods_output.decide.json
expect "floods output: error kind" "$(get "$TMP/floods_output.decide.json" error.kind)" "output_limit"
close_build "$b" floods_output.close.json

build tries_network > /dev/null
expect "opening a socket: status" "$(get "$TMP/tries_network.build.json" status)" "compile_error"
expect_contains "opening a socket: names the class and line" \
    "$(get "$TMP/tries_network.build.json" message)" "Submission.java:9: Class java.net.Socket was not found"
build tries_process > /dev/null
expect "starting a process: status" "$(get "$TMP/tries_process.build.json" status)" "compile_error"
expect_contains "starting a process: names the class" \
    "$(get "$TMP/tries_process.build.json" message)" "java.lang.ProcessBuilder was not found"
rm -f /tmp/escaped.txt
b=$(build tries_file)
i=$(start "$b" tries_file.start.json)
decide "$i" tries_file.decide.json
expect_contains "writing a file: it fails inside the student's code" \
    "$(get "$TMP/tries_file.decide.json" action.args.0)" "FileNotFoundException"
expect "writing a file: nothing lands on disk" "$([ -e /tmp/escaped.txt ] && echo written || echo none)" "none"
close_build "$b" tries_file.close.json

curl -s -X POST "$ROOT/start?build=nope" -o "$TMP/unknown_build.json"
expect "start an unknown build: status" "$(get "$TMP/unknown_build.json" status)" "unknown_build"

echo "== cache and health"
close_build "$(build first_enemy)" uncached.close.json
started=$(date +%s%N)
b=$(build first_enemy)
elapsed_ms=$((($(date +%s%N) - started) / 1000000))
if [ "$elapsed_ms" -le 300 ]; then ok "the same source again comes from the cache (${elapsed_ms} ms)"; \
    else bad "the same source again took ${elapsed_ms} ms; want the cache"; fi
i=$(start "$b" cached.start.json)
decide "$i" cached.decide.json
expect "a cached build plays" "$(get "$TMP/cached.decide.json" action)" '{"move":"attack","targets":["e3"]}'
curl -s "$ROOT/health" -o "$TMP/health.json"
expect "health: status" "$(get "$TMP/health.json" status)" "ok"
expect "health: counts the running battle" "$(get "$TMP/health.json" instances)" "1"
expect "health: nothing compiling" "$(get "$TMP/health.json" compiling)" "0"
close_build "$b" cached.close.json
expect_contains "the log has one line per request" "$(cat "$TMP/server.log")" '{"endpoint":"/health","status":"ok"'
expect "the log never holds source" "$(grep -cE 'implements Strategy|extends Player' "$TMP/server.log")" "0"

echo "== sandbox and busy"
b=$(build first_enemy)
start "$b" sandbox.start.json > /dev/null
# bwrap forks once into its own pid namespace, so a battle is two bwrap processes.
expect "a running battle is inside bwrap" "$([ "$(pgrep -fc 'bwrap .*/runner/host.js')" -ge 1 ] && echo yes)" "yes"
expect "no node runs host.js outside the sandbox" "$(pgrep -fc "^[^ ]*node[^ ]* .*$HOST_JS")" "0"
close_build "$b" sandbox.close.json

MAIN_ROOT="$ROOT"
ROOT="http://localhost:$((PORT + 1))"
PORT=$((PORT + 1)) DSA_MAX_INSTANCES=1 build/install/server/bin/server > "$TMP/busy.log" 2>&1 &
BUSY_PID=$!
wait_for "$ROOT" "$TMP/busy.log"
b1=$(build first_enemy)
b2=$(build first_enemy)
start "$b1" busy.start1.json > /dev/null
start "$b2" busy.start2.json > /dev/null
expect "over the cap: busy" "$(get "$TMP/busy.start2.json" status)" "busy"
close_build "$b1" busy.close1.json
start "$b2" busy.start3.json > /dev/null
expect "a slot freed: ok" "$(get "$TMP/busy.start3.json" status)" "ok"
close_build "$b2" busy.close2.json
kill "$BUSY_PID"; wait "$BUSY_PID" 2>/dev/null; BUSY_PID=""

echo "== compile time limit"
ROOT="http://localhost:$((PORT + 2))"
PORT=$((PORT + 2)) DSA_COMPILE_TIMEOUT_MS=50 build/install/server/bin/server > "$TMP/slow.log" 2>&1 &
BUSY_PID=$!
wait_for "$ROOT" "$TMP/slow.log"
build first_enemy > /dev/null
expect "too slow to compile: status" "$(get "$TMP/first_enemy.build.json" status)" "compile_error"
expect_contains "too slow to compile: says so" "$(get "$TMP/first_enemy.build.json" message)" "longer than 50 ms"
kill "$BUSY_PID"; wait "$BUSY_PID" 2>/dev/null; BUSY_PID=""

echo "== per-battle cgroup (a user systemd unit with Delegate=yes)"
UNIT="dsa-e2e-$$"
ROOT="http://localhost:$((PORT + 3))"
if systemd-run --user --quiet --unit="$UNIT" -p Delegate=yes --setenv=PORT=$((PORT + 3)) \
        --setenv=DSA_CGROUP=delegate --setenv=PATH="$PATH" --setenv=JAVA_HOME="${JAVA_HOME:-}" \
        --working-directory="$PWD" "$PWD/build/install/server/bin/server" 2>/dev/null; then
    CGROUP_UNIT="$UNIT"
    wait_for "$ROOT" <(journalctl --user -u "$UNIT" --no-pager)
    CG="/sys/fs/cgroup$(systemctl --user show -P ControlGroup "$UNIT")"
    b=$(build first_enemy)
    i=$(start "$b" cgroup.start.json)
    decide "$i" cgroup.decide.json
    expect "in a cgroup: the battle plays" "$(get "$TMP/cgroup.decide.json" action)" '{"move":"attack","targets":["e3"]}'
    expect "in a cgroup: the service moved into service/" "$(wc -l < "$CG/service/cgroup.procs")" "1"
    expect "in a cgroup: memory.max" "$(cat "$CG/$i/memory.max" 2>/dev/null)" "335544320"
    expect "in a cgroup: no swap" "$(cat "$CG/$i/memory.swap.max" 2>/dev/null)" "0"
    expect "in a cgroup: pids.max" "$(cat "$CG/$i/pids.max" 2>/dev/null)" "16"
    expect "in a cgroup: node is inside it" \
        "$(for p in $(cat "$CG/$i/cgroup.procs"); do ps -o args= -p "$p"; done | grep -c '/runner/host.js')" "3"
    close_build "$b" cgroup.close.json
    expect "in a cgroup: removed when the battle closes" "$([ -d "$CG/$i" ] && echo still || echo gone)" "gone"
    systemctl --user stop "$UNIT"; CGROUP_UNIT=""
else
    echo "skip: no user systemd here"
fi
ROOT="$MAIN_ROOT"

expect "no build dirs left behind" "$(ls -d /tmp/dsagame-build* 2>/dev/null | wc -l)" "0"
expect "no node hosts left running" "$(pgrep -fc "$HOST_JS")" "0"

if [ "$fails" -eq 0 ]; then
    echo "ALL TESTS PASSED"
else
    echo "$fails CHECK(S) FAILED"
fi
exit "$fails"
