# Architecture

DSA RPG is a browser game for a data structures course. Students write Java
that picks each unit's move in a turn-based battle. The game plays the whole
battle against that code, then replays it as an animation. Each level is built
so that one data-structure idea is the way to win.

This file describes the **full product**: what is built now and what still has
to be built. Every component has a status:

- **built**: in the repo and covered by a test
- **partial**: exists, but the product needs more
- **planned**: designed here, not written yet

Detailed contracts: `docs/runner.md` (HTTP + student state), `docs/events.md`
(battle log). How-to recipes: `DEVELOPMENT.md`, an index of the guides in
`docs/` (for content authors, `docs/content-guide.md`). Agent rules: `CLAUDE.md`.

---

## 1. Goals and non-goals

**Goals**
- A student needs only a browser: no JDK, no install, no account.
- Every rule is in one place (the Godot client), so content is mostly data.
- The same code on the same level always gives the same battle.
- Mistakes in student code are part of playing (a lost battle with an
  explanation), never a crash.
- One developer can run the server for one course (~100 students, ~30 at once).

**Non-goals (for this product)**
- Accounts, grading, leaderboards. The client is trusted with its own result.
  Section 8 shows how grading could be added later without a redesign.
- Multiplayer, or student code fighting other students' code.
- Languages other than Java.

---

## 2. System overview

**Style:** client–server. The client is split into layers and treats content as
data. A battle is played in full first, then replayed.

```
 Student's browser                                  One host (VPS), one origin: https://<host>/
┌──────────────────────────────────────┐          ┌────────────────────────────────────────────────┐
│ Godot web export (client/)           │          │ Caddy (TLS, static files, rate limit)          │
│                                      │  GET /   │   /       → client web export (COOP/COEP)      │
│  Screens      Title, WorldMap,       │◄─────────┤   /api/*  → compile service on 127.0.0.1:8080  │
│               BattleScreen, Codex    │          │                                                │
│  Coordination BattleRunner,          │ POST     │ Compile service (server/, systemd unit)        │
│               Progress, Config       │ /api/... │   Server ─ Builds ─ Instance ─ Sandbox         │
│                                      ├─────────►│   javac + TeaVM 0.13 → JS program per build    │
│  Game logic   Battle, ReplaySystem,  │ state →  │                                                │
│               StudentCode            │ ← command│ Sandbox (bubblewrap + cgroup, per battle)      │
│  Content      content/ (JSON, .dlg)  │          │   node host.js + student program               │
│                                      │          │   no network, read-only fs, mem/pid limits     │
│  Save: user:// (IndexedDB on web)    │          │                                                │
└──────────────────────────────────────┘          └────────────────────────────────────────────────┘
```

The client and server share no code and no game knowledge. The only things
they agree on are the HTTP contract (`docs/runner.md`) and the fact that state
and commands are plain JSON and strings. Test for this: the server could host a
different game without changing.

### 2.1 One submission, end to end

1. The student presses **Submit** in `CodePanel`. `BattleRunner` POSTs the
   source to `/build`. A compile error comes back as `compile_error` with line
   numbers and is shown in the editor. It never becomes a battle.
2. `BattleRunner` loads the `Level`, builds a `Battle` and runs it on a worker
   thread.
3. `Battle.run()` calls `/start` once (a fresh `Submission`), then `/decide`
   once per student unit per turn. Enemies follow their `Controller`.
4. Each command (a Map: `Command.use("attack").at("e1").crit(4)`) is read by `StudentController`,
   checked by `Battle.use_error`, and run by `Battle.use`. Effects change the
   battle only through `Battle`'s primitives, and the primitives write the log.
5. The battle ends with a win, a loss, the turn limit, or a student error.
   `/close` is called and the envelope (`docs/events.md`) goes back to the main
   thread.
6. `ReplaySystem` steps through the log. `BattleDisplay` animates it.
   `Progress` records the result and the code.

**Timing.** Measured on localhost: ~190 ms to start a battle, ~2 ms per
`/decide`. Over the internet every `/decide` also pays one round trip on a kept
connection (30–80 ms). The recorded winning runs of the five campaign levels
make **8–16 calls**, so they take about 0.5–1.5 s. The slow case is a losing
run that hits the turn limit: 50 turns × 2 units = 100 calls, or **3–8 s**,
with nothing on screen until it ends. So:
- host the server near the students (a Singapore region for Vietnam),
- (built) `Battle.on_turn` reports each turn; `BattleRunner` re-emits it as
  `progress(turn, max_turns)` on the main thread, and `CodePanel` shows
  "Compiling…", then "Playing turn 7 / 50…",
- size a level by its calls, not its turns: a winning run should stay under
  ~30 calls, and `max_turns` × student units should stay ≤ 100.

---

## 3. Client (`client/`, Godot 4.7, GDScript)

Four layers. Each layer uses only the layers below it. The battle rules can be
tested with no screen and no server, and screens can change without touching
the rules.

### 3.1 Screens (`ui/`, `main.tscn`)

| component | status | role |
|---|---|---|
| `Game` (`main.tscn`, `game.gd`) | built | Shows one screen at a time (title, world, battle); the world is paused while another shows. The window stretches a 1152×648 base. |
| `TitleScreen` | partial | Built: Continue (only with a save, showing levels cleared) and New game (asks first; the old save is kept as `.bak`). Built: a line saying whether the server answers `GET /health` and whether every battle slot is in use (`ServerStatus`, every 10 s while shown). Planned: Settings. |
| `WorldMap` (`world/world_map.tscn`) | partial | A node map built from `content/campaign.json` (rebuilt when content reloads): a region and heading per chapter in its colour with the chapter's `ChapterBackdrop` pattern and `MapProps` (seeded, gently moving), a `MapNode` per level (its monster's sprite, locked, open or cleared with its best turns), and paths along `requires`, dashed while closed. The hero stands on a node, walks along an open path in the direction pressed, and `interact` starts the level; the camera keeps it centred, a panel describes where it stands, and `Progress` remembers the node. NPCs (`MapNpc`, one guide per chapter, drawn as their `Character`) are stops off a level that talk on `interact`, with a "!" while they have a one-time scene to play. Story scenes play on arriving in a chapter, talking, and before a level, in a `DialogueBox` with the speaker's portrait. Debug builds: F9 opens every level. Planned: gates between chapters, a menu, mouse clicks on nodes. |
| `BattleScreen` | built | The switchboard. It wires `CodePanel`, `BattleRunner`, `ReplaySystem` and `BattleDisplay` together and autoplays the replay. Layout: a header (Map button, level title, turn), the stage, then the editor beside the briefing (BBCode, quoted commands as code), so the briefing stays readable during a fight. Esc or Map saves the draft and goes back. |
| `CodePanel` | built | Editor, Submit, replay controls, errors. Built: the player's draft per level, saved on Submit and Leave and restored on open, the level's starter code when there is no draft, the progress line (2.1), a `CodeEdit` with line numbers and Java highlighting (`JavaHighlighter`), Ctrl+Enter to submit, a compile error's line marked and scrolled to, the decision console (3.6), and **Save .java** / **Open .java** (`Submission.java`: a save or open dialog on desktop; on web a download and the browser's file picker, not yet tried in a browser), a backup since browser storage can be cleared; an opened file becomes the level's draft, and one without `class Submission` or over 200 KB is refused. |
| `BattleDisplay` | built | One `UnitCard` per unit (`UnitSprite`, name, `HealthBar` with hp, a drain ghost and guard, a move slot showing the telegraphed intent faint and the move in use solid, and a `UnitPopup` on hover with its hp and how each answer about it was last judged), the unit's `BodyView` when it has a body, and a turn counter; the sprite is a `LookCatalog` sprite (or a ColorRect when missing) tinted by side; effects play on the target (a hit stamps the move's icon then blinks and shakes, heal pulses green, guard stamps the shield, numbers float up, a right crit floats `CRIT!`, any other answer its question with ✓ or ✗), a status row (guard and each status as its icon with turns left), and a KO fade. The stage sits on the chapter's `ChapterBackdrop` (`ui/chapter_backdrop.gd`: the chapter colour as a gradient with a pattern per chapter, also used by the title and the map). Later: the `BodyView`s still planned (3.5). |
| `Story` (`systems/story/`) | built | Which `StoryScene` plays at a moment: the first, in file order, whose trigger matches (`enter`, `talk`, `before`, `open`, `replay <event>`, `won`, `lost`) and whose conditions hold (`once`, `cleared`, `seen`, `level`, `outcome`, `losses`/`wins`/`turns` compared, `event` fields). Scenes chain with `>>`, fill in `{turns}` and the like, and point at parts of the battle screen, which a `Spotlight` lights while the replay waits. Tutorials, level intros, reactions and npc talk are all scenes. |
| `Codex` | built | A reference over any screen (F1, or the Codex button on the title, the map and the battle header); it pauses the game. Pages (`CodexPages`): the `Strategy` API, the state shape, every move (generated) and a page per move the player can meet (its targets, cost, who knows it, the `Command` that uses it), what Java works under TeaVM (checked against the real pipeline, 2026-11-18), and a page per monster met: its numbers and moves, its body with an example drawn from a fixed seed, its crit with that example's real answer, its tactics in words, and a written worked example (`content/codex/units/`). A search box filters pages by title or text; `{{move:<id>|text}}` / `{{unit:<id>|text}}` in the markup are links. A stage's `introduces` marks a new monster NEW in that level's briefing the first time it opens; every enemy's name in the briefing links to its page. |
| `HoverUI` + `HoverComponent` | built | Hover popups on any Control or Area2D. |

### 3.2 Coordination (`globals/`, autoloads)

| component | status | role |
|---|---|---|
| `BattleRunner` | built | `submit(source, level_id)`: build, play on a worker thread, emit `result_ready(envelope)` or `submit_failed(reason)`. Built: the `progress` signal, the envelope's `decisions` (3.6), and retrying `/start` with growing waits (~15 s in all, `ServerStudentCode`) while the server answers `busy`. |
| `Config` | built | `ServerConfig` resource: `server_url`, timeouts, `default_level`. On web, the page's own origin + `web_path` (`/api`). |
| `Progress` | partial | The save file `user://progress.json`: `{version, cleared: {level: {turns, at}}, drafts: {level: source}, at: stop, flags: {flag: true}, results: {level: {wins, losses}}}` (v4; `at` is the map stop stood on, `flags` the story scenes played, `scene:<id>`). Built: it keeps the fewest turns per level, writes through a `.tmp` file on every change, migrates an older version forward, keeps an unreadable or unknown-version file as `.bak`, and New game keeps the old save as `.bak`. On web, Godot keeps `user://` in IndexedDB. Built: monsters met, as `met:<unit>` flags (no new version). Planned: settings. Export and import of code are in `CodePanel`. |

### 3.3 Game logic (`systems/`)

| component | status | role |
|---|---|---|
| `Battle` | built | Turn loop, turn order (speed), who an AI aims at (`aim`: a taunting opponent first), the one legality check `use_error`, `use`, the primitives (`deal_damage`, `heal`, `block`, `guard`, `add_status`, `remove_status`, `spend`, `set_kit`), statuses ticking at each turn's start, and `state_for` (what the student sees). No nodes, no `await`. Runs on a worker thread. |
| `BattleLog`, `BattleResult`, `BattleSide`, `Combatant` | built | The log writer, the result, a side, and per-fight unit state. `Combatant` is the only thing that changes during a fight. |
| `StudentCode` | built | How `StudentController` reaches student code: `ServerStudentCode` (blocking HTTP through `ServerConnection`) or `ScriptedStudentCode` (GDScript, for tests). |
| `ReplaySystem` | built | A tape player over a finished log. It emits one signal per event, has no timers and no drawing. |

### 3.4 Content (`resources/` classes, `content/` files)

Everything a designer changes is a plain file in `client/content/`: JSON for
the campaign, characters, levels, units, moves and questions, `.dlg` scripts for
everything anyone says, `.java` starters and text sprites. The `Content`
autoload reads them from its roots (shipped, then `user://content`, then
`--content <dir>`, later files replacing earlier ones), builds the Resources
below with `ResourceBuilder` (JSON keys = exported properties; mechanics named
in `ResourceBuilder.TYPES`), checks references across files, and collects
mistakes in `Content.errors` instead of failing. Debug builds reload with
Ctrl+R. Code is written only for a new *kind* of thing. Format: `docs/content.md`.

| resource | status | what it is |
|---|---|---|
| `Move` + `Effect`s | built | A list of effects that scale off a user stat by `percent`. `crit_effects` run on a right crit answer. Effects include the statuses `poison`, `weaken`, `taunt` (`StatusEffect`s, lasting `turns` turn starts) and `cleanse`. |
| `UnitDef` + `Stats` | built | A kind of unit: name, stats, moves, `tactics` (for `TacticsController`), and optionally a `body` (`Body`), a `crit` (`Problem`) and a `kit`. |
| `Level`, `LevelSide`, `LevelUnit`, `LevelRule` | built | A battle as data: sides, controllers, seed, turn limit, rules, `title`, `briefing`, and `starter_code`: a `.java` in `content/starters/` that compiles and plays as given, with the level's idea left as one TODO function (the export preset includes these files). |
| `Controller`s | built | `TelegraphController` (first move at the first opponent), `TacticsController` (`"tactics"`: the first of the unit's `Tactic`s that holds: a move, `aim` first or weakest, `every` n turns, `hp_under` a percent) and `StudentController`. The campaign's enemy sides use `tactics` from 1-2 on; the yard and the trials use `telegraph`. New AIs are subclasses. |
| `Body`s | partial | Built: `ArrayBody`, `LinkedListBody`, `CyclicListBody` (a `linked_list` whose tail may loop back). Planned for the campaign: `SortedArrayBody`, `BracketStringBody`, `TreeBody` (node table), `GraphBody` (adjacency), `GridBody`. |
| `Problem`s | partial | Built: `MiddleValueProblem`, `MinIndexProblem`, `MedianOfAllProblem`, `LowestHpTargetProblem`, `CycleStartProblem`. Planned: one per campaign idea (`IDEAS.md`). |
| `Character`, `StoryScene` | built | `characters.json`: who speaks (name, look, colour, notes on their voice). `story/*.dlg`: scenes with triggers, conditions, lines, focus and `>>`. |
| `Campaign`, `CampaignStage`, `Chapter`, `MapNpc` | partial | `content/campaign.json`: the chapters (`title`, `idea`, `color`) and the stages in order, each a `level`, its `chapter`, its map `position` and the levels it `requires` (also the map's paths). `Campaign.is_unlocked(level, is_cleared)`; a level outside the campaign is always open; `neighbours(level)` is the map's graph. `introduces`: the units the briefing marks NEW (with a link to their Codex page) the first time the level opens. |
| `UnitLook`, `MoveLook`, `LookCatalog` | partial | Art keyed by `UnitDef.name` and `Move.id`, the same keys the events carry. A missing look falls back to the plain box and never stops a replay. Built: `LookCatalog` (`ui/`) reads text sprites from `content/art/` (16×16 units, 8×8 move and status icons; `#` white ink, other letters from `art/palette.txt`) into textures. Planned: `UnitLook`/`MoveLook` for per-move hit effects. |

### 3.5 Showing data structures

The point of the game is the data structures, so the replay draws them. This
needs two **additive** log changes (`docs/events.md` only ever gains fields),
both built:

- `spawn` gains `body` (the unit's body, the same JSON the student saw).
- A new `body` event, `{unit, body, move}`, is logged when a crit re-rolls a
  body. It has a `move`, so it arrives through `effect_applied` with no change
  to `ReplaySystem`.

`BodyView` (partial, `ui/body_views/`) is one drawn Control per `Body.kind`,
on the unit's `UnitCard`. Built: `array` → a row of cells with indices,
`linked_list` → nodes in list order from `head`, with arrows and node ids,
ending in `null` or an arrow back to the node it loops to; a
re-roll flashes, a dead unit's body fades, and a kind without a view shows a
plain tag. An `answer` with `at` outlines that cell or node, green when the
answer was right and red when it was wrong, until the next answer or body.
Planned: `tree` → a laid-out tree, `graph` → a force layout.

A third built log addition, `answer`, says how each crit or rule answer was
judged (`right`, what was `sent`, what was `expected`, and `at`, where the
answer sits in the target's body, from `Problem.position`), so the replay can
show a right or wrong answer on the target and its body.

### 3.6 Debugging student code

Students need to see why their code did what it did. The envelope gains
`decisions` (built): one entry per `/decide`, `{turn, unit, command,
console}`, recorded by `StudentController` (also the call that threw or
answered badly, so its prints show). `CodePanel` shows the entry for the
action being replayed under the editor, and the last one when the battle
ends in an error. `console` stays as the whole battle's output. The full
state is not logged, because a student can print it.

### 3.7 Web export

- The worker thread needs the web export's **Thread Support** option, and a
  threaded web build only runs when the page is cross-origin isolated. Caddy
  serves the page with `Cross-Origin-Opener-Policy: same-origin` and
  `Cross-Origin-Embedder-Policy: require-corp`. Serving the client and `/api`
  from **one origin** also means there is no CORS to configure.
- **Checked (2026-11-16, Godot 4.7.2, Chromium 156 headless):** `ServerConnection`
  polling `HTTPClient` from the worker thread works on web: a debug export built,
  started, decided, closed, replayed, won, and kept its save across a reload.
  Two web-only details, both in `ServerConnection`: Godot's `HTTPClientWeb` reads the
  status before the reply state, so a reply landing between the two comes back as
  code 0 with a good body (taken as the service's 200 when it is a JSON object); and
  each poll is handed to the main thread, so a call costs several frames (~0.3 s at
  30 fps in software rendering).
- **Measured (2026-11-17, Chromium 156 with a GPU, 60 fps, localhost):** 15
  `/decide` calls over three Training Yard battles took 56 ms each (median;
  20–169 ms), of which the service took 11 ms; one call started every 69 ms
  (median). So a 30-call battle spends ~2 s on calls, plus the network's round
  trip per call, which is not measured yet. `/build` took 1.1–2.0 s, `/start`
  0.4–0.6 s.
- **Checked (2026-11-17, headless Chromium, a real background tab):** a battle
  whose tab was hidden right after `/start`, for 10 s and for 70 s, played to
  the end while hidden (calls ~60 ms apart) and replayed when the tab came
  back, so switching tabs mid-battle is safe. Only a page that gets no
  frames at all (the desktop app's hidden Browser pane) stalls.
  Fallback if calls are too slow: run `Battle` on the main thread as a step machine
  (`Battle.step()` per action) that waits on an async `HTTPRequest` between steps.
  The rules, the log and the tests stay the same; only `BattleRunner` and the loop
  driver change.
- Built: the `Web` preset in `client/export_presets.cfg` (thread support on,
  output `client/build/web/`), and `scripts/serve_web.py`, which serves it the
  way Caddy will (COOP/COEP, `/api` proxied) for local testing.
- The desktop export stays as the fallback for a lab session.

---

## 4. Compile service (`server/`, Java 17 + TeaVM 0.13 + node)

Knows nothing about the game. It compiles one Java file and runs `decide`.

| component | status | role |
|---|---|---|
| `Server` | built | `/build`, `/start`, `/decide`, `/close`, `GET /health` (`{status, builds, instances, max_instances, compiling, waiting}`). Always HTTP 200 with a `status`. Logs one JSON line per request (`endpoint`, `status`, `ms`, the student error's `kind`), never source. |
| `Compiler` | built | javac in a child process (256 MB heap, killed at the deadline), then TeaVM in-process (cancelled through its progress listener), with the source in a temp directory. Two compile slots; a request waits up to 8 s for one, then gets `busy`. 20 s per compile. A cache of the last 64 sources by SHA-256 (classes.js or the compile errors; never a timeout). See 4.1. |
| `Builds` | partial | Builds by id, one running instance each, closed after 60 s idle. Built: a cap on running instances (`DSA_MAX_INSTANCES`, default 8, sized from memory in 4.3); over it, `/start` answers `busy`. Stopping the service closes every build. |
| `Instance` | built | One node process per battle, with a per-call timeout and an output cap, started through `Sandbox`. |
| `Sandbox` | built | Starts node with `bwrap --unshare-all --die-with-parent --new-session --clearenv`: no network, a read-only root holding `/usr`, `host.js` and the build's `classes.js` only, a fresh `tmpfs` `/tmp`. `DSA_SANDBOX=off` runs node bare, for a machine without bwrap; the service refuses to start if bwrap was asked for and does not work. With `DSA_CGROUP=delegate` (the systemd unit sets it with `Delegate=yes`) each instance gets its own cgroup (`memory.max` 320 MB, no swap, `pids.max` 16), joined before node starts and killed with `cgroup.kill`; the service first moves itself into a `service` child, since cgroup v2 only hands controllers to children of a cgroup with no processes. `e2e.sh` runs it under a user systemd unit with `Delegate=yes` (`systemd-run --user`) and checks the limits, that node is inside, and that the cgroup goes when the battle closes. No `RLIMIT_AS`: V8 reserves far more address space than it uses, so an address-space limit breaks node. |
| `runner/` (`Runner`, `Json`, `StrictMap`, `host.js`) | built | Inside TeaVM, next to the student's code. Flat, default package, TeaVM subset only. |
| `api/` (`Strategy`) | built | What students implement. `dsagame-api.jar` is for students who want to code in their own IDE. |

### 4.1 Compiling untrusted source

The compile step had three gaps, all fixed:

| gap | why it matters | fix |
|---|---|---|
| **Fixed:** javac ran with no `-classpath` | In-process javac used the server's own classpath, which includes `teavm-jso`. A student could write `@JSBody(script = "...")` and run any JavaScript in node (shown: it returned node's version). | javac now gets `-classpath <build dir>` and `-proc:none`, so `org.teavm` doesn't resolve. `examples/js_interop` checks it in `e2e.sh`. |
| **Fixed:** no limit on compiles at once | javac + TeaVM take hundreds of MB each, so 30 submits at once can exhaust the JVM. | A semaphore of 2 compile slots; a request waits up to 8 s for one, then gets `busy` (8 s + 20 s stays under the client's 30 s). The client retries `busy` for ~15 s. |
| **Fixed:** no compile time limit | Source written to make javac slow ties up a slot. | 20 s per compile. javac runs as a child process (about 0.4 s of JVM start) that is killed at the deadline, since an in-process javac does not stop when interrupted; TeaVM checks the deadline through its progress listener. `DSA_COMPILE_TIMEOUT_MS` can only lower it (e2e uses 50 ms). |

### 4.2 Security model

Student code is untrusted. The defences, from outside in:

1. **Caddy** (`deploy/Caddyfile`, written, not yet on a host): TLS, a 1 MB
   request limit, and per-IP rate limits on `/api/build` (120 a minute) and
   `/api/start` (240) from the `caddy-ratelimit` module, so Caddy is built
   with `xcaddy`. The limits are loose because a classroom often shares one
   address; the compile slots and `busy` protect the service itself.
2. **systemd unit** (`deploy/dsa-rpg.service`): the service runs as its own
   user, listening on 127.0.0.1 only (`BIND`), with `ProtectSystem=strict`,
   `ProtectHome=yes`, `PrivateTmp=yes`, `PrivateDevices=yes`,
   `NoNewPrivileges=yes`, `MemoryMax=3G`, `TasksMax=512`, `Delegate=yes`.
   Left out on purpose: `RestrictNamespaces`, `ProtectControlGroups`, and
   `ProtectKernelTunables`/`ProtectKernelLogs`/`ProtectHostname`, which mount
   over parts of `/proc` so that bwrap can no longer mount its own. Checked
   (2026-11-18) by running the unit's settings with `systemd-run --user`:
   battles play, each in bwrap and its own cgroup. Nothing else runs on the
   host, and it holds no secrets.
3. **Contract limits** (built): source ≤ 50 KB, state ≤ 1 MB, call timeout
   1–10,000 ms, output ≤ 2,000,000 chars a battle, node heap 256 MB.
4. **Compile isolation** (4.1, built): no JS interop, two compile slots, 20 s each.
5. **Sandbox** (built): no network,
   nothing writable except `/tmp`, memory and process count limited per
   battle, killed with the service.

Not defended: a student editing the client to report a win. That is
acceptable while there is no grading (section 1).

### 4.3 Deployment

- One small VPS (2–4 vCPU, 4 GB, near the students), Ubuntu LTS.
- **No containers.** bubblewrap needs unprivileged user namespaces, which
  Docker's default seccomp profile blocks. Running bwrap in Docker would mean
  weakening the container. Instead: Caddy as a system service, and the compile
  service as a hardened systemd unit (4.2). Deployment check:
  `bwrap --unshare-all true` must succeed as the service user. Recent Ubuntu
  releases allow this through an AppArmor profile for bwrap.
- `scripts/deploy.sh <ssh host> <public url>` (written, not yet run against a
  host): exports the Godot web build, runs `./gradlew installDist`, rsyncs both
  (and `api/`, `runner/`) to `/opt/dsa-rpg`, checks bwrap as the service user,
  installs the unit and Caddyfile, restarts, then checks `/api/health`, the
  COOP/COEP headers, and one real battle (`load_test.py --students 1`) through
  the public URL. The host needs a `dsa-rpg` user, a JDK 17 at
  `/opt/dsa-rpg/jdk`, node, bwrap and Caddy with `caddy-ratelimit`.
- Logs (built): one JSON line per request (endpoint, status, ms, error kind, never
  source code) to the journal. An uptime check polls `GET /health`.
- **Capacity:** a running battle is one node process, about 60 MB in normal
  use and at most 320 MB (its cgroup). With ~2.5 GB for instances,
  `MAX_INSTANCES` = 8 covers the worst case. A battle holds its instance for a
  few seconds, so 30 students submitting in the same minute wait briefly on
  `busy` retries instead of failing. The load test (section 7) checks these
  numbers before the student trial.

---

## 5. Data contracts

| contract | file | rule |
|---|---|---|
| HTTP + student state + command | `docs/runner.md` | Fields and statuses are only added. A rename breaks submissions. |
| Battle log + envelope | `docs/events.md` | Fields and event types are only added. Any new event caused by a move carries `move`. |
| Save file | `globals/progress.gd` | Has a `version` and migrates forward. A broken file is renamed to `.bak` and a fresh one is started. |

Built: `spawn.body`, the `body` event, the `answer` event, the `status` event and
`damage.status`, `statuses` in the state, `envelope.decisions`, the `busy`
status, `GET /health`.

---

## 6. Content plan (the campaign)

Each chapter introduces one idea, and its levels are built so that the idea
wins, or wins clearly faster. **Built** campaign levels, by chapter: 1-1 Training
Yard (returning a command; the starter's "pass" loses on purpose), 1-2 Goblin
Camp (targets by id, two units), 1-3 Wraith Ford (reading allies' hp, healing:
attacking alone loses); 2-1 Worm Burrow (linked-list middle, fast/slow pointers), 2-2
Ouroboros Pit (where a list loops back, Floyd's cycle detection); 3-1 Swarm
Nest (array min index), 3-2 Pecking Order (lowest hp first), 3-3 Gatehouse
(median of all values), 3-4 Mimic Row (index of a target in a sorted array, binary search). Chapters 2 and 3 both open after Wraith Ford. Tutorials are story scenes on the
moment they matter: the editor, briefing and Submit on the first level, ids and
intents on the first replay, crits when the first crit monster opens, the first
right and wrong answer and body re-roll as they happen, rules at Pecking Order,
the gate's bounce at the Gatehouse, and compile errors, exceptions, running out
of turns and repeated losses whenever they first happen. `demo`, `smoke`, `swapped` and the `*_test` levels
are for tests only and are not on the map.

| chapter | idea | monsters / rules (from `IDEAS.md`) |
|---|---|---|
| 1 Basics | reading state, commands | goblins, slimes, wraiths |
| 2 Lists | pointers, cycles | Worm, Ouroboros, Centipede |
| 3 Arrays | scan, sort, binary search | Swarm, Mimic Row, Serpent |
| 4 Hashing | maps and sets | Twin Imps, Doppelganger, "seen this body before" rule |
| 5 Stacks and queues | matching, order | Bracket Golem, Ghost Conga |
| 6 Trees and heaps | recursion, priority | Treant, Hydra, Hive Queen, running-median rule |
| 7 Graphs | BFS, topological order | Spider, Labyrinth Golem, Lich Ritual |
| 8 Finale | mixed | a boss with several bodies and rules |

Every level ships with: a `levels/<id>.json`, a starter `.java`, a briefing, a
stage in `campaign.json` (its chapter and place on the map), its scenes in the
chapter's `.dlg` (opening, a first look, won, a hint after losses), and scripted students in `tests/smoke_battle.gd`
that show the idea wins and the naive approach loses or is slower
(`.claude/skills/new-level/SKILL.md` walks through it).

---

## 7. Testing

| check | needs | covers |
|---|---|---|
| `smoke_battle` | nothing | every rule, every student error, determinism, every campaign level with and without its idea |
| `smoke_replay`, `smoke_battle_display` | nothing | replay and display from recorded fixtures |
| `smoke_submit` | server | the real pipeline. `--record` re-records `tests/fixtures/*.json`. |
| `smoke_game` | server | the whole client |
| `server/tests/e2e.sh` | JDK, node | every endpoint and error kind under real TeaVM |
| `smoke_progress` | nothing | save and reload, best turns, corrupt and other-version files, campaign locks, drafts in the editor, the title → world → battle flow |
| `smoke_world` | nothing | a stop per stage and npc, chapter regions, walking stop to stop, locked paths, arrival scenes once, npc scenes and their "!", a level's before and open scenes, replay scenes pausing, won/lost/compile-error scenes with numbers filled in, the dev unlock, a content reload, the saved stop, v1–v3 saves migrating |
| `smoke_content` | nothing | the shipped content loads clean; JSON and .dlg formats; mistakes reported with file and line; a later root overriding a file; Story's first-match, once, counts, events and placeholders |
| `e2e.sh` hardening cases | bwrap | `@JSBody`, a socket and a `ProcessBuilder` are compile errors; writing a file fails inside the student's code and leaves nothing on disk; the server says it sandboxes with bwrap and a running battle is inside it; `busy` appears over the cap and clears when a slot frees; a compile over the limit stops; the same source comes from the cache; `/health` counts; the log has no source. |
| `scripts/load_test.py` | server | N students at once (`--students`, default 30), each its own source (no cache hits), a battle of `--decides` calls, busy retried like the client. Reports p50/p95/max per endpoint, busy counts and when busy first came. **Measured (2026-11-18, the 12-core dev machine, 30 × 30):** every student finished in 30 s; `/decide` p95 11 ms, `/start` p95 0.5 s; compiling is the queue: `/build` p50 8 s, 32 busy answers after the 8 s wait, all through on retry. Run it on the VPS before the student trial. |
| Web build check (planned) | browser | the exported page plays one battle against the live server (3.7) |

---

## 8. Extension points

- **Grading.** Same code + same level = same battle, so a `Verifier` (headless
  Godot next to the compile service) could re-run a submission and sign the
  result. Only `Server` and a new `/verify` route change. The rules are
  reused as they are.
- **Status effects**: built for poison, weaken and taunt (`Combatant.statuses`,
  `Battle.add_status`/`remove_status`, the `status` event). Another kind
  (stun, a stat buff) follows the same path (`docs/battle.md` 2.9).
- **Other games.** `Battle` takes plain sides, so a roguelike or an overworld
  encounter can build battles without a `Level` (`docs/battle.md` 2.8).

---

## 9. Decisions and their reasons

| decision | why | cost |
|---|---|---|
| Godot owns every rule, the server none | Content and rules change in one place. The server stays a small, auditable sandbox. | One HTTP round trip per student move (2.1). |
| TeaVM + node rather than a JVM per battle | It starts fast (~190 ms) and runs in a small process. An earlier WebAssembly attempt failed. | A subset of the Java library. `e2e.sh` is the only judge. |
| Play first, then replay | Rules are separate from animation. Replays can step, skip and reset. Results are deterministic. | Nothing is shown until the battle ends, so a progress line is needed. |
| Commands are Maps built with `Command` (`.use().at().crit()`) | Students write one line, and a typo is a compile error, not a parse error. The server passes the Map through as JSON without knowing questions exist. | An unknown key still has to be explained well (`StudentController.parse` names it). |
| A wrong answer only misses its reward | Students experiment without being punished. | A wrong answer and no answer look the same. |
| Progress in the browser, not on the server | No accounts, no personal data, no database. | Clearing browser data loses progress. Export/Import code is the mitigation. |
| One origin behind Caddy | No CORS. Cross-origin isolation for threads. TLS in one place. | One host. That is enough for one course. |
| systemd + bwrap, not Docker | bwrap works without weakening a container, and one process manager is enough. | The host is set up by a script, not an image. |

---

## 10. Risks

| risk | mitigation |
|---|---|
| Blocking HTTP from a worker thread fails on web (3.7) | Test it first. Fallback: a step-machine battle on the main thread. |
| Network latency makes battles slow (2.1) | A host near the students, a progress line, a call budget per level. Measure from campus. |
| Untrusted code escapes | The classpath fix (4.1, done), then the sandbox, the hardened unit, and no secrets on the host. |
| Too many battles or compiles at once | Compile slots, `MAX_INSTANCES`, `busy` + retry. Load test before the student trial. |
| TeaVM rejects code a JVM accepts | The Codex lists what works. Compile errors are shown clearly. Common cases go in `e2e.sh`. |
| Level design takes longer than planned | Levels are data. Chapters 1–3 come first. Later chapters can ship with fewer levels. |
