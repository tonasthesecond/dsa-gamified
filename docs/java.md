# Java (`server/`)

Part of the development guide ([DEVELOPMENT.md](../DEVELOPMENT.md)); section
numbers are kept from the old single file. The HTTP contract is
[runner.md](runner.md); deployment and the sandbox are in
[ARCHITECTURE.md](../ARCHITECTURE.md) section 4.

Needs JDK 17 (`JAVA_HOME` pointing at it) and `node` on the PATH; the server
runs node inside `bwrap` and won't start without it (`DSA_SANDBOX=off` only on
a dev machine without bwrap). Run everything from `server/`: the service reads
`runner/` and `api/` from its working directory.

```bash
./gradlew run      # serve on :8080
tests/e2e.sh       # the Java test suite: builds, starts its own servers (:18080-18083)
scripts/build-api-jar.sh   # dsagame-api.jar, what students compile against
```

## 4.1 The pieces

| piece | file(s) | what it does |
|---|---|---|
| **Server** | `src/main/java/compileservice/Server.java` | The endpoints: `/build` (javac + TeaVM, keeps the build), `/start`, `/decide`, `/party`, `/close`, `GET /health`. Always HTTP 200 with a `status`. |
| **Compiler** | `Compiler.java` | javac in a child process, then TeaVM; two compile slots, 20 s each, a cache by source hash. |
| **Builds** | `Builds.java` | Compiled submissions by id, each with at most one running battle. Closes builds idle for 60 s; caps running instances (`DSA_MAX_INSTANCES`). |
| **Instance** | `Instance.java` | One node process for one battle. Sends a request, waits for the reply with the per-call timeout, kills the process on a timeout. |
| **Sandbox** | `Sandbox.java` | Starts node under bwrap (and its own cgroup with `DSA_CGROUP=delegate`). |
| **Strategy**, **Command** | `api/dsagame/api/Strategy.java`, `Command.java` | What students implement: `Map<String, Object> decide(Map<String, Object> state)`, returning a command built with `Command` (same package), and `party(scouting)`, which defaults to null. The only named package. |
| **Runner** | `runner/Runner.java` | The TeaVM main class. Makes the `Submission`, turns the state JSON into Maps, calls `decide`, turns the answer back into JSON, and reports anything that went wrong as an error `kind`. |
| **Json, StrictMap** | `runner/Json.java`, `runner/StrictMap.java` | Hand-rolled JSON to Map/List and back. Every JSON object becomes a StrictMap, whose `get` throws, naming the key, for a key that isn't there. |
| **host.js** | `runner/host.js` | The node side: loads the compiled program once, calls `main` once per request, captures everything the student prints. |

## 4.2 Rules you must not break

- **Java knows nothing about the game.** No unit, move, hp, status or side
  anywhere in `server/`. A key the client adds to the state needs no Java
  change.
- **`runner/` stays flat, in the default package.** Java can't reference the
  default package from a named one, so a packaged runner could not create
  `Submission`; and `copySources` keeps directories, so a subfolder would
  become a package.
- **TeaVM subset** for everything in `runner/`: `StringBuilder`, `ArrayList`,
  `LinkedHashMap`, `Math`, index loops. No reflection, `String.format`,
  streams, records, `java.time`, files, threads. JSON is built by hand for
  this reason.
- **A JVM accepts code TeaVM gets wrong**, so only `tests/e2e.sh` counts. Two
  that bit us: TeaVM's `java.util.Random` ignores its seed, and its
  `LinkedHashMap` calls `get` from its own methods, so overriding `get` in a
  subclass recursed forever (hence StrictMap wraps one instead).
- **Student misbehaviour is not a server error.** Throws, nulls, bad shapes,
  timeouts, crashes and too much output come back as `status: ok` with
  `error` set, and the client decides what that means for the battle.
- **Student code is untrusted.** Never relax a limit, never log source; javac
  must not see the server's classpath (`teavm-jso` would be raw JS in node).

## 4.3 Testing Java changes

Each `examples/<case>/Submission.java` is one case, driven through
`/build`, `/start` and `/decide` with `tests/state.json` and asserted in
`tests/e2e.sh`. They cover compile errors, the package line, fields lasting a
battle, every error kind, and the sandbox.

By hand, against a running server:

```bash
curl -s --data-binary @examples/first_enemy/Submission.java localhost:8080/build
curl -s -X POST "localhost:8080/start?build=<build>&timeout_ms=1000"
curl -s --data-binary @tests/state.json "localhost:8080/decide?instance=<instance>"
curl -s -X POST "localhost:8080/close?build=<build>"
```
