# Development guide

How the whole thing fits together, what each piece is called and where it
lives, and step-by-step recipes for adding moves, units, levels and AIs, and
for dropping the battle into some other kind of game.

This file is the map: the big picture is below, the recipes are in topic
files under `docs/`. Section numbers (2.4, 3.4...) are the same as when this
was one file, so older references still point at the right place.

| file | sections | what |
|---|---|---|
| [docs/battle.md](docs/battle.md) | 2.1–2.12 | the battle: pieces, the turn loop, rules, moves, units, levels, AIs (tactics), statuses, bodies and crits, recruits and kits |
| [docs/client.md](docs/client.md) | 3.1–3.3 | the rest of the Godot client: screens, map, autoloads, ReplaySystem signals, sprites and icons |
| [docs/content.md](docs/content.md) | 3.4 | content files and overrides, story files, the Codex, who's who |
| [docs/content-guide.md](docs/content-guide.md) | | one page for authors: a move, a status, an enemy with tactics, a sprite, a level, a scene, a Codex page |
| [docs/java.md](docs/java.md) | 4 | the Java server: pieces, rules, testing |
| [docs/testing.md](docs/testing.md) | 5 | headless checks, fixtures |
| [docs/checklists.md](docs/checklists.md) | 6 | what to touch for each kind of change |

The detailed references are:

- [docs/runner.md](docs/runner.md): the HTTP contract between Godot and Java,
  and the state and command the student's code sees.
- [docs/events.md](docs/events.md): the envelope and every event in the battle log.
- [docs/recruits.md](docs/recruits.md): the design of recruits, parties, kits and skills.
- [ARCHITECTURE.md](ARCHITECTURE.md): the full product, built and planned, deployment, security.
- [CLAUDE.md](CLAUDE.md): the short version for agents. Ideas not yet built: [IDEAS.md](IDEAS.md).
- Old reports (feasibility, code review prep): [docs/archive/](docs/archive/).

---

## 1. The big picture

```
 ┌──────────────────────── Godot client (client/) ───────────────────────┐          ┌─── Java server (server/) ───┐
 │                                                                       │          │                             │
 │  CodePanel (UI) ──submit_pressed──► BattleRunner                      │          │                             │
 │                                  │  1. POST /build (source) ──────────┼──────────┼─► javac + TeaVM             │
 │                                  │                                    │          │                             │
 │                                  ▼  on a worker thread                │          │                             │
 │                            Battle.run()  ── every rule lives here     │          │                             │
 │                                  │  2. POST /start ───────────────────┼──────────┼─► node, new Submission()    │
 │                                  │  3. POST /decide (state) ──────────┼──────────┼─► decide(state) → action    │
 │                                  │     ... once per student unit      │          │                             │
 │                                  │         per turn ...               │          │                             │
 │                                  │  4. POST /close ───────────────────┼──────────┼─► process and build gone    │
 │                                  ▼                                    │          │                             │
 │  ReplaySystem ◄──result_ready(envelope)── the finished event log      │          └─────────────────────────────┘
 │     │  one signal per event, on Step                                  │
 │     ▼                                                                 │
 │  BattleDisplay  (draws it: a UnitCard per unit, effects on each)      │
 └───────────────────────────────────────────────────────────────────────┘
```

The important idea: **Godot plays the whole battle first, then replays it.**
Every rule (units, moves, damage, turn order, enemy AI, win/loss, the seed)
is in Godot. When one of the student's units has to act, Godot sends the
current state to Java, Java runs the student's `decide`, and the action comes
back. Nothing is shown until the battle is over; then the finished log goes to
ReplaySystem and BattleDisplay, which replay it one event at a time.

The Java service knows nothing about the game (only `api/`, what students
extend, names the state's fields). It compiles `Submission.java`, and then
passes a Map in and a Map out. The test for that: Java could host a completely
different game without a code change.

So:

- A new **rule, move, status, unit, level or AI** is Godot work, and usually
  just data ([docs/content-guide.md](docs/content-guide.md)).
- A new **visual** is Godot work in BattleDisplay.
- Java changes only if the way student code is compiled or run changes.

### 1.1 One battle, start to finish

1. Player clicks **Submit**. `BattleRunner` POSTs the source to `/build`. A
   compile error comes back as `status: compile_error` and never becomes a
   battle.
2. `BattleRunner` loads the level (a `Level`), builds a `Battle` from it
   and runs it on a worker thread.
3. The battle calls `/start` once (a fresh `Submission`), on a `pick_party`
   level `/party` once, then `/decide` once per student unit per turn, until
   someone wins or the turn limit hits. The enemies follow their controller
   (usually `tactics`, [docs/battle.md](docs/battle.md) 2.7).
4. Anything the student's code does wrong (throws, returns null, times out,
   returns something that is not an action, makes an illegal move) ends the
   battle as a **loss with `error` set**. It is part of playing, not a failure
   of the game, so `status` stays `ok`.
5. `/close`, then the envelope is emitted on the main thread and replayed.

### 1.2 Where things live

Folders are by role: what a file *is*, not which feature it belongs to.

```
client/
  content/           what the game is made of, as plain files (docs/content.md): campaign.json,
                     characters.json, recruits.json, problems.json, levels/ units/ moves/ *.json,
                     story/*.dlg, starters/*.java, codex/*.txt, art/ (palette.txt, units/, icons/)
  globals/           autoloads: Config, Content (loads content/), DevServer, BattleRunner, HoverUI,
                     Progress (the save file), Codex (the reference overlay)
  resources/         Resource classes: Stats, UnitDef, Move, Level, LevelSide, LevelUnit, LevelRule,
                     Campaign, CampaignStage, Chapter, MapNpc, Character, Recruit, Dialogue, StoryScene,
                     ServerConfig
    effects/         Effect and its subclasses (damage, heal, guard, statuses...), MoveContext
    controllers/     Controller, TelegraphController, TacticsController + Tactic, StudentController
    bodies/ problems/ kits/ skills/   a monster's data structure and question, a recruit's kit and skill
  systems/
    battle/          the battle: Battle, BattleLog, BattleSide, BattleResult, Combatant; no nodes, no network
    student_code/    StudentCode: how StudentController reaches student code, on the server or in GDScript for tests
    content/         ResourceBuilder (JSON → Resources), StoryParser (.dlg → StoryScenes)
    story/           Story: which scene plays when
    codex_pages.gd   CodexPages: the Codex's pages, built from content
    replay_system.gd ReplaySystem: steps through a finished battle log
  ui/                theme.tres (the project theme), TitleScreen, BattleScreen (wires a battle together),
                     CodePanel (editor, buttons), JavaHighlighter, BattleDisplay (the stage), UnitCard,
                     UnitSprite, HealthBar, UnitPopup, body_views/, LookCatalog (text sprites → textures),
                     ChapterBackdrop (a chapter's look), DialogueBox, Spotlight
  world/             WorldMap (the node map), MapNode (one level on it), NpcNode (someone on it), MapProps
  data/              server_config.tres
  art/               fonts/, render.py (previews content/art)
  tests/             headless checks, fixtures/, and content/ (test-only levels)
  game.gd, main.tscn Game: switches between the title, the world and a battle
server/
  src/main/java/compileservice/   the HTTP service
  runner/            what runs inside TeaVM next to the student's code
  api/               Player, Unit, Node, Knot, Command: what students use, over the Strategy interface
  examples/          one Submission.java per test case
  tests/             e2e.sh, the Java suite, and the state.json it sends
docs/                the topic guides (table above), runner.md, events.md, recruits.md, uml/, archive/
```

### 1.3 The envelope

What `BattleRunner.result_ready` hands to `ReplaySystem.load_battle` (the full
field list is [docs/events.md](docs/events.md)):

```json
{"status": "ok", "message": "", "console": "what the student printed",
 "decisions": [{"turn": 1, "unit": "knight", "command": {"move": "attack", "targets": ["e1"]}, "console": ""}],
 "result": {"won": true, "reason": "All enemies defeated", "error": "",
            "events": [{"turn": 0, "type": "spawn", "unit": "hero", ...}, ...]}}
```

`status` is `ok`, or `compile_error`, `bad_request`, `runtime_error`, in
which case `result` is `null` and `message` says why. `console` is cut at
4,000 characters. `decisions` is one entry per `decide()` call, which
CodePanel shows beside the replay. Events and the envelope only ever gain fields.
