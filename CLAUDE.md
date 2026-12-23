# CLAUDE.md

## Project
- A coding game for a data structures course: students write Java that picks
  each unit's move, Godot plays the battle and replays it.
- **Client** (`client/`): Godot 4.7, GDScript. Owns every rule.
- **Server** (`server/`): Java 17 + TeaVM + node. Compiles and runs student
  code only; knows nothing about the game (only `api/` names state fields).
- Machine: JDK at `~/.local/jdk-17` (`export JAVA_HOME=~/.local/jdk-17
  PATH=~/.local/jdk-17/bin:$PATH`), Godot at `~/applications/godot/godot`.

## Commands
```bash
cd server && ./gradlew run                     # serve on :8080
cd server && tests/e2e.sh                      # Java suite (own servers on :18080-18083)
godot --headless --path client res://tests/smoke_battle.tscn   # rules, no server
godot --headless --path client res://tests/smoke_game.tscn     # whole client, needs server
godot --headless --path client res://tests/smoke_submit.tscn -- --record   # re-record fixtures
```
Other checks: `smoke_replay`, `smoke_battle_display`, `smoke_progress`, `smoke_world`, `smoke_content`, `smoke_codex` (no server),
`smoke_submit` (server). `python3 scripts/load_test.py --url <server>`: 30 students at once.
Client tests use `server_config.tres`'s :8080; `-- --server <url>`
points them (or the game) at another server, e.g. this checkout's on another `PORT`.

## Architecture
- **Screens**: `main.tscn` is `Game`, which switches `TitleScreen` →
  `WorldMap` (`world/`) → `BattleScreen` (`ui/battle_screen.tscn`).
- **One battle**: `interact` on a `MapNode` → `Game.show_battle` → `BattleScreen.open(level)` → Submit in
  `CodePanel` → `BattleRunner` (`/build`, then `Battle.run()` on a worker
  thread, `/decide` per student unit per turn) → envelope → `ReplaySystem` →
  `BattleDisplay`.
- `client/globals/`: autoloads `Config`, `DevServer` (debug builds on Linux: the
  "Start server" button on the title and battle header runs `server/`'s `./gradlew run`,
  stopped when the game quits), `BattleRunner`, `HoverUI`, `Progress`
  (save file: clears, wins/losses, drafts, the map stop stood on, scenes seen),
  `Codex` (the reference overlay, F1; pages from `systems/codex_pages.gd`: written, one per move grouped by
  character, one per monster met; `content/codex/index.json` says which level unlocks each; unread count; search; `{{move:<id>|text}}`/`{{unit:<id>|text}}` links; a level's enemies are
  "met", and a stage's `introduces` marks a monster NEW in the briefing, its name a Codex link),
  `Content` (loads `client/content/`; `Content.level(id)`, `.unit`, `.move`,
  `.problem`, `.character`, `.campaign`, `.scenes()`, `.errors`).
- `client/content/`: everything the game is made of, as plain files (`docs/content.md`):
  `campaign.json` (chapters, stages with position and `requires`, npcs),
  `characters.json`, `recruits.json` (who can fight: unit, starts or trial, wage),
  `problems.json`, `levels/` `units/` `moves/` `*.json`,
  `starters/*.java`, `codex/*.txt` (Codex pages, unlocked by `codex/index.json`; whole programs in them are run by `smoke_submit`; `codex/units/<unit>.txt` adds a worked example), `story/*.dlg` (every line anyone says: triggers, conditions,
  `-> focus`, `>> next`, `=> level` to start a fight from the map), `art/units/*.txt` 16×16 and `art/icons/*.txt` 8×8 sprites
  (`#` ink, other letters `art/palette.txt` colours). Later roots override file by file: `user://content`, `-- --content <dir>`;
  Ctrl+R reloads in debug builds. JSON keys are the Resource's exported properties;
  mechanics are named by `ResourceBuilder.TYPES`.
- `client/resources/`: Resource classes — `Stats`, `UnitDef`, `Move`,
  `Level`, `LevelSide`, `LevelUnit`, `LevelRule`, `Campaign`,
  `CampaignStage`, `Chapter`, `MapNpc`, `Character`, `Recruit`, `Dialogue`, `StoryScene`,
  `effects/`, `controllers/`,
  `bodies/`, `problems/`, `kits/` (a unit's own resources), `skills/` (a move's own question).
- `client/systems/`: `battle/` (Battle, BattleLog, Combatant...), `content/`
  (`ResourceBuilder`, `StoryParser`), `story/` (`Story`: which scene plays),
  `student_code/` (`StudentCode` on the server or scripted for tests),
  `ReplaySystem`.
- `client/world/`: `WorldMap` (the node map built from `campaign.json`: hero walks
  stop to stop along open paths, camera centred on it), `MapNode` (a level),
  `NpcNode` (someone to talk to). Debug builds: F9 (or `-- --unlock-all`) opens
  every level for walking around.
- `client/ui/`: `theme.tres` (the project theme: palette, buttons incl. the
  `AccentButton` variation, panels, `MutedLabel`/`HeaderLabel`/`TitleLabel`, the
  mono editor font), `TitleScreen` (with `ServerStatus`: `/health`), `DialogueBox`, `BattleScreen` (header, stage,
  editor beside the briefing; wires a battle together), `CodePanel` (`CodeEdit` with
  `JavaHighlighter`, Ctrl+Enter submits, the error line marked; replay buttons; Save/Open `.java`), `BattleDisplay` (the stage: one `UnitCard` per unit), `UnitCard`
  (sprite, `HealthBar`, intent, body, a `UnitPopup` on hover), `UnitSprite`
  (its hit and answer effects),
  `body_views/` (a `BodyView` per body kind), `LookCatalog` (text sprites →
  textures), `ChapterBackdrop` (a chapter's stage and map-region look).
- `client/data/server_config.tres`. `client/art/`: `fonts/` (Noto Sans Mono, OFL),
  `render.py` (`python3 art/render.py content/art out.png` previews sprites).
- `client/tests/content/levels/`: test-only levels; tests call
  `Content.add_root("res://tests/content")`.
- `server/`: `src/` the service, `runner/` runs inside TeaVM, `api/` what
  students use (`Player`, `Unit`, `Node`, `Knot`; `Strategy` under it), `examples/` one case each for `e2e.sh`.
- References: `ARCHITECTURE.md` (full product: built vs planned, deployment,
  security), `docs/runner.md` (HTTP + student state), `docs/events.md` (log),
  `DEVELOPMENT.md` (big picture + index of `docs/battle.md`, `client.md`, `content.md`,
  `content-guide.md` (authors), `java.md`, `testing.md`, `checklists.md`; section numbers
  kept). Old reports: `docs/archive/`.
- `deploy/`: the systemd unit and Caddyfile; `scripts/deploy.sh <ssh host> <url>` ships
  both (no Docker: it blocks bwrap). Not yet run against a real host.

## Coding Style
- snake_case files, `class_name` on every custom type, PascalCase classes.
- One `##` line per class and public function; `# --- Section ---` dividers.
- Folders by role, flat until a group grows.

## Key Patterns
- **Moves are data**: a `Move` is a list of `Effect`s; effects scale off a
  user `Stats` stat by `percent` and change the battle only through `Battle`'s
  primitives (`deal_damage`, `heal`, `block`, `guard`, `add_status`/`remove_status`,
  `spend`/`set_kit`), which log the events.
- **Statuses** `poison`, `weaken`, `taunt` live on `Combatant.statuses`, last `turns`
  turn starts, tick in `Battle._tick_statuses`, log `status` events and show in the state.
- **Controllers** decide for a side: `TelegraphController` (AI),
  `TacticsController` (`"tactics"`: the first of the UnitDef's `tactics` that holds),
  `StudentController` (reads the command Map). No `if enemy` anywhere. AIs aim
  via `Battle.aim`: a taunter, else first in turn order (the cleric, speed 6, before the knight).
- **Commands**: students `extends Player` and return a Map built by its orders
  (`attack(enemies[0]).crit(4).rule("median", 5.5)`, `use("cleave", a, b)`); tests may write
  `"attack e1 | crit 4"`, which `ScriptedStudentCode` turns into one. `Battle.use_error` is the one
  legality check, `Battle.turn_order` (speed) the one turn order.
- Student mistakes are a lost battle with `error` set, never a server error.
- **Questions**, by owner (`docs/recruits.md`): a monster kind's `crit` (about its
  `body`), a level's `rules` (the whole field), a recruit's move `skill` (its own
  `kit`, via `.args(...)`). Godot judges them in `Battle.use`; a wrong crit or rule
  only misses its reward, a wrong skill fizzles (the turn is spent); never an error.
- **Party**: levels with `pick_party` ask the student's `party(scouting)` once; the
  roster (`Progress.roster()`) comes in the battle context; a trial (`"recruits"`)
  adds a recruit when won. `docs/battle.md` 2.12.

## Common Tasks
- New move: `content/moves/<id>.json` with effects, add to a unit's `moves`, icon in `content/art/icons/`.
- New mechanic: an `Effect` subclass in `resources/effects/`, registered in
  `ResourceBuilder.TYPES`; a new primitive
  on `Battle` only if damage/heal/block/guard can't express it.
- New unit: `content/units/<id>.json` with `stats`, sprite in `content/art/units/`.
- New level: `content/levels/<id>.json` (`title`, `briefing`,
  `starter_code` = `starters/<id>.java`) + a stage in `content/campaign.json`
  (`chapter`, map `position`, `requires`) + its scenes in `content/story/` + a winning and losing
  student in `tests/smoke_battle.gd`
  (`_campaign` for the campaign levels). Step by step: skill `new-level`.
- Hover popup: a `HoverComponent` child on a Control or Area2D, `scene` set
  to a Control scene with an optional `setup(data)`; `HoverUI` shows it.
- New AI: usually just `tactics` on the unit (`docs/battle.md` 2.7); else a `Controller` subclass
  in `resources/controllers/`, registered in `ResourceBuilder.TYPES`.
- New monster: a unit with `body` + `crit`; new question or structure: a
  `Problem` or `Body` subclass (`docs/battle.md` 2.11), registered in
  `ResourceBuilder.TYPES` (a question also gets a `problems.json` entry). Its Codex page:
  `content/codex/units/<id>.txt` and `introduces` on its first stage. Ideas: `IDEAS.md`.
- New dialogue or tutorial: a scene in `content/story/*.dlg`; first match per
  moment wins, so specific scenes go above general ones. Characters and their
  voices: `content/characters.json` (`about`).

## Gotchas
- Style through `ui/theme.tres` and its variations, not per-node overrides; colours
  that drawing code needs stay as constants in that script.
- Never change a Resource mid-battle; per-fight state is on `Combatant`.
- Randomness only from `battle.rng`; same code + level = same battle.
- No nodes or `await` in `systems/battle/`: it runs on a worker thread.
- `server/runner/` stays flat in the default package and inside the TeaVM
  subset (no reflection, `String.format`, streams, records). A JVM accepts code
  TeaVM rejects: only `e2e.sh` counts.
- Re-record `tests/fixtures/*.json` when a rule or number changes on purpose.
- The event log and student state only gain fields; renames break the client
  or submissions.
- Web export: one origin (client + `/api`), Thread Support + COOP/COEP;
  blocking `HTTPClient` from a worker on web is unverified (ARCHITECTURE 3.7).
- Tests that touch the save file call `Progress.use_file("user://<test>.json")`
  first, or they overwrite the player's drafts.
- Content mistakes never crash: they land in `Content.errors` (shown on the title
  in debug builds); `smoke_content` and `smoke_world` fail on any.
- Student code is untrusted: never relax a server limit, never log source.
  The server runs node in bwrap and won't start without it (`DSA_SANDBOX=off`
  only on a dev machine without bwrap); `PORT`, `BIND`, `DSA_MAX_INSTANCES`,
  `DSA_CGROUP=delegate` are its other settings (ARCHITECTURE 4); `DSA_COMPILE_TIMEOUT_MS` can
  only lower the 20 s compile limit, for tests.
  javac must not see the server's classpath (`teavm-jso` = raw JS in node).
- Each `/decide` is a network round trip in production: keep a winning run
  under ~30 calls and `max_turns` ≤ 50 (a party is at most 3, so ≤ 151 calls).
- Kits change only through `Battle.spend`/`set_kit`, and generate only from
  `battle.rng`, after the party is picked.
