#!/usr/bin/env bash
# Edge cases of the service: hostile or broken student code, oversized and malformed requests, and the
# promise that the log never holds source. Starts its own server on E2E_EDGE_PORT (default 18090),
# so it can run beside e2e.sh. Each student program is written inline below.
set -uo pipefail

cd "$(dirname "$0")/.."

command -v node >/dev/null || { echo "node is required"; exit 1; }
command -v python3 >/dev/null || { echo "python3 is required"; exit 1; }

PORT="${E2E_EDGE_PORT:-18090}"
ROOT="http://localhost:$PORT"
TMP=$(mktemp -d)
SERVER_PID=""
fails=0

cleanup() {
    [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
    rm -rf "$TMP"
}
trap cleanup EXIT

get() { # get <file> <dotted.path>; prints "" for null and for a missing key
    python3 - "$1" "$2" <<'PY'
import json, sys
try:
    cur = json.load(open(sys.argv[1]))
    for part in sys.argv[2].split('.'):
        cur = cur[int(part)] if part.isdigit() else cur[part]
except Exception:
    cur = None
print('' if cur is None else json.dumps(cur, separators=(',', ':')) if isinstance(cur, (dict, list)) else cur)
PY
}

ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }
expect() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
expect_contains() { case "$2" in *"$3"*) ok "$1";; *) bad "$1 (got '$2', want something containing '$3')";; esac; }
expect_not_empty() { if [ -n "$2" ]; then ok "$1"; else bad "$1 (got nothing)"; fi; }

echo "== building and starting the server"
./gradlew -q installDist || { echo "build failed"; exit 1; }
PORT="$PORT" build/install/server/bin/server > "$TMP/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 60); do
    curl -s -o /dev/null -X POST "$ROOT/close" && break
    sleep 1
done

curl() { command curl -m 60 "$@"; }  # nothing may hang the suite
STATE=tests/state.json

# program <name> <body of decide>: writes $TMP/<name>.java, a Submission whose decide() runs the body
program() {
    cat > "$TMP/$1.java" <<JAVA
import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.*;

public class Submission implements Strategy {
    public Map<String, Object> decide(Map<String, Object> state) {
        $2
    }
}
JAVA
}

build() { # build <name>: compiles $TMP/<name>.java into $TMP/<name>.build.json, prints the build id
    curl -s --data-binary @"$TMP/$1.java" "$ROOT/build" -o "$TMP/$1.build.json"
    get "$TMP/$1.build.json" build
}

start() { # start <build> <out> [timeout_ms]
    curl -s -X POST "$ROOT/start?build=$1${3:+&timeout_ms=$3}" -o "$TMP/$2"
    get "$TMP/$2" instance
}

decide() { curl -s --data-binary @"${3:-$STATE}" "$ROOT/decide?instance=$1" -o "$TMP/$2"; }

healthy() { # healthy <label>: the server still answers, and nothing is leaking
    curl -s "$ROOT/health" -o "$TMP/health.json"
    expect "$1: the server is still healthy" "$(get "$TMP/health.json" status)" "ok"
}

echo "== source that fails to compile or is not a Submission"
printf '' > "$TMP/empty.java"
curl -s --data-binary @"$TMP/empty.java" "$ROOT/build" -o "$TMP/empty.build.json"
expect "empty source: compile_error" "$(get "$TMP/empty.build.json" status)" "compile_error"
expect "empty source: no build" "$(get "$TMP/empty.build.json" build)" ""

printf 'public class Other { }\n' > "$TMP/other.java"
curl -s --data-binary @"$TMP/other.java" "$ROOT/build" -o "$TMP/other.build.json"
expect "no Submission class: compile_error" "$(get "$TMP/other.build.json" status)" "compile_error"

printf 'public class Submission { }\n' > "$TMP/nostrategy.java"
curl -s --data-binary @"$TMP/nostrategy.java" "$ROOT/build" -o "$TMP/nostrategy.build.json"
nostrategy_status=$(get "$TMP/nostrategy.build.json" status)
if [ "$nostrategy_status" = "compile_error" ]; then ok "a Submission that does not implement Strategy is refused at build"; else
    nsb=$(get "$TMP/nostrategy.build.json" build)
    start "$nsb" nostrategy.start.json > /dev/null
    if [ -n "$(get "$TMP/nostrategy.start.json" error.kind)" ] || [ "$(get "$TMP/nostrategy.start.json" status)" != "ok" ]; then
        ok "a Submission that does not implement Strategy: reported, not played"
    else
        bad "a Submission that does not implement Strategy: started as if fine"
    fi
    curl -s -X POST "$ROOT/close?build=$nsb" -o /dev/null
fi

python3 -c "print('public class Submission { String s = \"' + 'x' * 60000 + '\"; }')" > "$TMP/huge.java"
curl -s --data-binary @"$TMP/huge.java" "$ROOT/build" -o "$TMP/huge.build.json"
expect "a 60 KB source: bad_request" "$(get "$TMP/huge.build.json" status)" "bad_request"
expect_contains "a 60 KB source: says the limit" "$(get "$TMP/huge.build.json" message)" "50000"

printf 'public class Submission implements dsagame.api.Strategy { public java.util.Map<String,Object> decide(java.util.Map<String,Object> s) { return null; } } \xff\xfe\n' > "$TMP/badutf.java"
curl -s --data-binary @"$TMP/badutf.java" "$ROOT/build" -o "$TMP/badutf.build.json"
expect_not_empty "invalid UTF-8 in the source still gets a JSON answer" "$(get "$TMP/badutf.build.json" status)"
curl -s -X POST "$ROOT/close?build=$(get "$TMP/badutf.build.json" build)" -o /dev/null

program unicode 'return Command.use("pass").at("日本語");'
b=$(build unicode)
expect "unicode in the source builds" "$(get "$TMP/unicode.build.json" status)" "ok"
i=$(start "$b" unicode.start.json)
decide "$i" unicode.decide.json
expect "unicode survives the round trip" "$(get "$TMP/unicode.decide.json" action.targets.0)" "日本語"
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null

echo "== source never reaches the log"
MARK="SECRET_MARKER_$$"
program leak_compile "int $MARK = ;  return null;"
build leak_compile > /dev/null
expect "a compile error answers with the line" "$(get "$TMP/leak_compile.build.json" status)" "compile_error"
program leak_throw "throw new IllegalStateException(\"$MARK\");"
b=$(build leak_throw)
i=$(start "$b" leak_throw.start.json)
decide "$i" leak_throw.decide.json
expect "a throw carries its message to the client" "$(get "$TMP/leak_throw.decide.json" error.message)" "$MARK"
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null
expect "no source or message text in the server log" "$(grep -c "$MARK" "$TMP/server.log")" "0"
expect "no class text in the server log" "$(grep -c 'public class Submission' "$TMP/server.log")" "0"

echo "== hostile code"
program stack 'return decide(state);'
b=$(build stack)
i=$(start "$b" stack.start.json)
decide "$i" stack.decide.json
expect "infinite recursion: status" "$(get "$TMP/stack.decide.json" status)" "ok"
expect_not_empty "infinite recursion: an error for the student" "$(get "$TMP/stack.decide.json" error.kind)"
expect "infinite recursion: no action" "$(get "$TMP/stack.decide.json" action)" ""
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null
healthy "after a stack overflow"

program oom 'List<long[]> hog = new ArrayList<>(); while (true) hog.add(new long[10_000_000]); '
b=$(build oom)
i=$(start "$b" oom.start.json 10000)
decide "$i" oom.decide.json
expect_not_empty "out of memory: an error for the student" "$(get "$TMP/oom.decide.json" error.kind)"
expect "out of memory: no action" "$(get "$TMP/oom.decide.json" action)" ""
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null
healthy "after a memory hog"

program exit 'System.exit(3); return null;'
b=$(build exit)
i=$(start "$b" exit.start.json)
decide "$i" exit.decide.json
exit_status=$(get "$TMP/exit.decide.json" status)
if [ "$exit_status" = "ok" ] || [ "$exit_status" = "unknown_instance" ]; then ok "System.exit: a JSON answer ($exit_status)"; else bad "System.exit: status '$exit_status'"; fi
expect "System.exit: no action" "$(get "$TMP/exit.decide.json" action)" ""
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null
healthy "after System.exit"

program bigaction 'Map<String,Object> m = new HashMap<>(); m.put("move", "x".repeat(5_000_000)); return m;'
b=$(build bigaction)
i=$(start "$b" bigaction.start.json 10000)
decide "$i" bigaction.decide.json
expect "a 5 MB action: a JSON answer" "$(get "$TMP/bigaction.decide.json" status)" "ok"
actionlen=$(get "$TMP/bigaction.decide.json" action.move | wc -c)
if [ "$actionlen" -lt 5000000 ] || [ -n "$(get "$TMP/bigaction.decide.json" error.kind)" ]; then ok "a 5 MB action is limited or refused, not forwarded whole"; else bad "a 5 MB action came back whole"; fi
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null
healthy "after a huge action"

program chatty 'for (int i = 0; i < 2000; i++) System.out.println("line " + i); return Command.use("pass");'
b=$(build chatty)
i=$(start "$b" chatty.start.json 10000)
decide "$i" chatty.decide.json
expect "2000 console lines then a command: the action wins" "$(get "$TMP/chatty.decide.json" action.move)" "pass"
expect_contains "2000 console lines: the console has the start" "$(get "$TMP/chatty.decide.json" console)" "line 0"
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null

program slow_start_field 'return Command.use("pass");'
cat > "$TMP/hang_ctor.java" <<'JAVA'
import dsagame.api.Command;
import dsagame.api.Strategy;
import java.util.Map;

public class Submission implements Strategy {
    public Submission() { while (true) { } }
    public Map<String, Object> decide(Map<String, Object> state) { return Command.use("pass"); }
}
JAVA
b=$(build hang_ctor)
started=$(date +%s%N)
curl -s -X POST "$ROOT/start?build=$b&timeout_ms=600" -o "$TMP/hang_ctor.start.json"
elapsed_ms=$((($(date +%s%N) - started) / 1000000))
expect "a constructor that never returns: a timeout error" "$(get "$TMP/hang_ctor.start.json" error.kind)" "timeout"
if [ "$elapsed_ms" -le 4000 ]; then ok "a hung constructor is cut off in ${elapsed_ms} ms"; else bad "a hung constructor took ${elapsed_ms} ms"; fi
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null

program sleeper 'try { Thread.sleep(60000); } catch (InterruptedException e) { } return Command.use("pass");'
b=$(build sleeper)
i=$(start "$b" sleeper.start.json 800)
started=$(date +%s%N)
decide "$i" sleeper.decide.json
elapsed_ms=$((($(date +%s%N) - started) / 1000000))
if [ "$elapsed_ms" -le 5000 ]; then ok "a sleeping student is cut off in ${elapsed_ms} ms"; else bad "a sleeping student took ${elapsed_ms} ms"; fi
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null

echo "== malformed requests"
curl -s -X POST "$ROOT/decide" -o "$TMP/no_instance.json"
expect "decide with no instance: unknown_instance" "$(get "$TMP/no_instance.json" status)" "unknown_instance"
curl -s -X POST "$ROOT/decide?instance=" -o "$TMP/blank_instance.json"
expect "decide with a blank instance: unknown_instance" "$(get "$TMP/blank_instance.json" status)" "unknown_instance"
curl -s -X POST "$ROOT/start" -o "$TMP/no_build.json"
expect "start with no build: unknown_build" "$(get "$TMP/no_build.json" status)" "unknown_build"
curl -s -X POST "$ROOT/close" -o "$TMP/close_nothing.json"
expect "close with no build: unknown_build" "$(get "$TMP/close_nothing.json" status)" "unknown_build"
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$ROOT/decide?instance=%zz")
expect "a bad percent escape is refused by the HTTP layer" "$code" "400"
healthy "after a bad percent escape"
curl -s -X POST "$ROOT/decide?instance=../../etc/passwd" -o "$TMP/traversal.json"
expect "a path in the instance id: unknown_instance" "$(get "$TMP/traversal.json" status)" "unknown_instance"
curl -s -X POST "$ROOT/start?build=../../etc" -o "$TMP/traversal_build.json"
expect "a path in the build id: unknown_build" "$(get "$TMP/traversal_build.json" status)" "unknown_build"
code=$(curl -s -o /dev/null -w '%{http_code}' "$ROOT/no/such/endpoint")
if [ "$code" = "404" ] || [ "$code" = "200" ]; then ok "an unknown endpoint answers ($code)"; else bad "an unknown endpoint gave $code"; fi
curl -s -X GET "$ROOT/health" -o "$TMP/get_health.json"
expect "GET /health works" "$(get "$TMP/get_health.json" status)" "ok"
curl -s -X GET "$ROOT/build" -o "$TMP/get_build.json"
expect_not_empty "GET /build (no body) still answers JSON" "$(get "$TMP/get_build.json" status)"

program echo 'return Command.use("pass");'
b=$(build echo)
for bad_timeout in abc -1 1.5 0 10001 99999999999999999999 ""; do
    curl -s -X POST "$ROOT/start?build=$b&timeout_ms=$bad_timeout" -o "$TMP/t.json"
    expect "timeout_ms='$bad_timeout': bad_request" "$(get "$TMP/t.json" status)" "bad_request"
done
curl -s -X POST "$ROOT/start?build=$b&timeout_ms=10000" -o "$TMP/t_max.json"
expect "timeout_ms=10000 (the most): ok" "$(get "$TMP/t_max.json" status)" "ok"
curl -s -X POST "$ROOT/start?build=$b&timeout_ms=1" -o "$TMP/t_min.json"
expect "timeout_ms=1 (the least): ok" "$(get "$TMP/t_min.json" status)" "ok"

i=$(start "$b" echo.start.json)
python3 -c "print('[' + '1,' * 600000 + '1]')" > "$TMP/big_state.json"
decide "$i" big_state.json "$TMP/big_state.json"
# The server answers without reading the rest of the body, so the client may see a reset instead.
big_status=$(get "$TMP/big_state.json" status)
if [ "$big_status" = "bad_request" ] || [ -z "$big_status" ]; then ok "a 1.2 MB state is refused ('$big_status')"; else bad "a 1.2 MB state: status '$big_status'"; fi
printf '{"turn":1,\n"self":\r\n{"id":"x"}}' > "$TMP/multiline_state.json"
decide "$i" multiline.json "$TMP/multiline_state.json"
expect "a state with line breaks between tokens is fine" "$(get "$TMP/multiline.json" status)" "ok"
printf '' > "$TMP/empty_state.json"
decide "$i" empty_state.json "$TMP/empty_state.json"
expect_not_empty "an empty state gets a JSON answer" "$(get "$TMP/empty_state.json" status)"
decide "$i" after_all.json
expect "after all that the battle still plays" "$(get "$TMP/after_all.json" action.move)" "pass"

echo "== several calls at once on one battle"
pids=""
for n in 1 2 3 4 5 6; do
    curl -s --data-binary @"$STATE" "$ROOT/decide?instance=$i" -o "$TMP/par$n.json" &
    pids="$pids $!"
done
wait $pids  # not a bare wait: that would wait for the server too
good=0
for n in 1 2 3 4 5 6; do [ "$(get "$TMP/par$n.json" action.move)" = "pass" ] && good=$((good + 1)); done
expect "six parallel decides all answer" "$good" "6"
curl -s -X POST "$ROOT/close?build=$b" -o /dev/null

echo "== many builds, many closes"
for n in 1 2 3 4 5; do
    nb=$(build echo)
    curl -s -X POST "$ROOT/close?build=$nb" -o /dev/null
done
healthy "after repeated builds"
expect "no instances left running" "$(get "$TMP/health.json" instances)" "0"

expect "no build dirs left behind" "$(ls -d /tmp/dsagame-build* 2>/dev/null | wc -l)" "0"
expect "no node hosts left running by this suite" "$(pgrep -fc "$PWD/runner/host.js")" "0"
expect "the log never holds source" "$(grep -c 'implements Strategy' "$TMP/server.log")" "0"

if [ "$fails" -eq 0 ]; then
    echo "ALL EDGE TESTS PASSED"
else
    echo "$fails CHECK(S) FAILED"
fi
exit "$fails"
