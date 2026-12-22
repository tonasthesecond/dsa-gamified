# The rest of the Godot client

Part of the development guide ([DEVELOPMENT.md](../DEVELOPMENT.md)); section
numbers are kept from the old single file. The battle rules are in
[battle.md](battle.md), the content files in [content.md](content.md).

Open `client/project.godot` in Godot 4.7, start the server, press F5.

## 3.1 The pieces

`main.tscn` is the running game: `Game` shows one screen at a time, and the
world stops moving while it isn't the one showing. The window stretches a
1152×648 base (`canvas_items`, `expand`); input goes through the `move_*`,
`interact` and `menu` actions.

```
Game                 (game.gd)  ← title → world → battle and back
├── WorldMap         (world/world_map.tscn) ← built from content/campaign.json, rebuilt on reload
│   ├── Regions      one region per Chapter in its colour, with its ChapterBackdrop pattern and heading
│   ├── Props        MapProps: grass, torches, roots, pipes... per chapter, seeded, gently moving
│   ├── Nodes        a MapNode per stage and an NpcNode per npc; paths follow `requires`
│   ├── Hero         its sprite, and the Camera that keeps it centred
│   └── Hud          the bar about the stop the hero stands on, and the DialogueBox
└── Screens          CanvasLayer
    ├── BattleScreen       (ui/battle_screen.tscn)  ← wires everything together
    │   ├── Backdrop       a ChapterBackdrop for the level's chapter
    │   ├── ReplaySystem   (systems/replay_system.gd)
    │   ├── BattleDisplay  (ui/battle_display.gd), drawing into Stage
    │   ├── Layout
    │   │   ├── Header     Leave, LevelTitle, CodexButton, ServerButton, TurnLabel
    │   │   ├── Stage      %HeroColumn | %EnemyColumn (UnitCards), %Banner, Hint
    │   │   └── Bottom     CodePanel (ui/code_panel.tscn) beside the %Briefing
    │   ├── Spotlight      (ui/spotlight.gd) lights what a story line points at
    │   └── DialogueBox    story scenes over the battle
    └── TitleScreen        (ui/title_screen.tscn)  ← Continue / New game, over a ChapterBackdrop
```

The map has no level placed by hand: a stage in `content/campaign.json`
names a level (`"camp"` for `content/levels/camp.json`), its `chapter`, its
`position` on the map, and the levels it `requires`; each requirement is also a
path. The hero stands on a node and walks to the open neighbour that lies
closest to the direction pressed (within about 60°), so lay nodes out so each
path points a clear way. A click on a stop walks there along open paths (on
its own stop it enters). `interact` starts the level it stands on, and
`Progress` remembers the node. The next level to play is marked, and a path
lights up the first time it opens.

An npc (`"npcs"` in `campaign.json`: `id` = a character, `near` = the level its
stop is joined to, `position`) is a stop off that level, open whenever it is;
npcs bob in place and turn to face the hero. Everything anyone says, on the
map or over a battle, is a **story scene** ([content.md](content.md)). In a
debug build, F9 on the map (or `-- --unlock-all` on the command line) opens
every level, unsaved, for walking around.
`BattleScreen.open(level)` shows an empty screen for it; once a battle
loads it plays itself one beat every `step_seconds`: an `action`, `death` or
`end` (`ReplaySystem.BEATS`), with the spawns, intents and effects after it
shown at once (Step still goes one event). BattleScreen's Leave (or Esc) emits
`closed` to go back; after a win, Next (`next_requested`) goes straight on to
the map's next level through `WorldMap.go_to`.

**Chapter looks.** `ChapterBackdrop` (`ui/chapter_backdrop.gd`) draws a
chapter's `color` from `campaign.json` as a top-lit gradient with a faint
pattern of its own, picked by chapter id in `paint_pattern`: `basics`
flagstones, `lists` nodes joined by arrows, `arrays` rows of cells. It is the
battle stage's backdrop, the title screen's, and (through
`ChapterBackdrop.paint_pattern`) each map region's. A new chapter id gets the
gradient and no pattern until it has a branch there; `MapProps.KINDS` likewise
gives an unlisted chapter grass.

Plus the **autoloads** (Project Settings → Autoload), in `globals/`: `Config`,
`Content` ([content.md](content.md)), `DevServer`, `BattleRunner`, `HoverUI`,
`Progress` and `Codex`. `DevServer` is for working on the game: in a debug
build on Linux, a `ServerButton` (title screen, battle header) shows whether
the server answers and, when it doesn't, runs `server/`'s `./gradlew run`
(JAVA_HOME from the environment, else `~/.local/jdk-17`; output in
`user://dev_server.log`). The game stops a server it started when it quits; one
started from a terminal is left alone. Release and web builds never show it.

| system | file | in plain words |
|---|---|---|
| **CodePanel** | `ui/code_panel.gd`, `ui/code_panel.tscn` | **The code panel**: code editor (`CodeEdit` + `JavaHighlighter`), Submit, spinner, error label, the replay buttons (Step, Skip, Replay), the decision console and Save/Open `.java`; Ctrl+Enter submits from anywhere (a `Shortcut` on Submit), the editor stays editable while a battle runs, the draft saves 2 s after typing stops and on window close, and a compile error's line is marked. A small state machine: `IDLE → SUBMITTING → REPLAYING` or `ERROR`. It knows nothing about battles; it reports clicks through signals and shows what it's told. |
| **BattleRunner** | `globals/battle_runner.gd` | **Build, play, hand over.** `submit(source, level_id)` compiles the source, runs the level's battle on a worker thread, and emits `progress(turn, max_turns)`, then `result_ready(envelope)`, or `submit_failed(reason)` if the server couldn't be reached. |
| **Content** | `globals/content.gd` | **Everything the game is made of**, read from the content roots ([content.md](content.md)): `level(id)`, `unit(id)`, `move(id)`, `problem(id)`, `character(name)`, `recruit(id)`, the lists `level_ids()`, `units()`, `moves()`, `recruits()`, `campaign`, `scenes()`, `read_text(path)`, `list(folder, ext)`, `errors`, `reload()`. |
| **Config** | `globals/config.gd`, `data/server_config.tres` | **Settings** (a `ServerConfig`): `server_url`, `timeout_sec` (the compile step), `default_level`, `decide_timeout_ms` (per call to the student's code, 1 to 10,000). Edit the `.tres`. |
| **Progress** | `globals/progress.gd` | **The save file**: clears and best turns, wins and losses, drafts, the map stop, story flags (`scene:<id>`, `met:<unit>`), recruits. |
| **Codex** | `globals/codex.gd`, `systems/codex_pages.gd` | **The reference** (F1 or a Codex button): written pages, every move on one page and on its own, a page per monster met, a search box, and `{{page|text}}` links ([content.md](content.md)). |
| **ReplaySystem** | `systems/replay_system.gd` | **The replay engine.** Steps through the finished log one event at a time, like a tape player. Keeps each unit's hp and alive/dead, and emits **one signal per event**. No animation, no timers. |
| **BattleDisplay** | `ui/battle_display.gd` | **What the player sees.** Listens to ReplaySystem and keeps one `UnitCard` per unit (the first team to spawn on the left, the rest on the right): `UnitSprite` (a `LookCatalog` sprite tinted by side; hits, heals, guards, bounces, fizzles and answers play on it), name, `HealthBar`, a status row (guard and each status as its icon and turns left), the intent or move in use, its `BodyView`, and a `UnitPopup` on hover. |
| **BattleScreen** | `ui/battle_screen.gd` | **The switchboard.** Every cross-system connection is in its `_ready()`, plus the autoplay timer and the briefing text. |

## 3.2 ReplaySystem signals (what BattleDisplay listens to)

Every event signal carries the raw event `Dictionary` (see `docs/events.md`).
Numbers are already `int`.

| signal | fires for | useful fields | typical visual |
|---|---|---|---|
| `battle_loaded()` | a good envelope arrived | | clear the stage |
| `battle_reset()` | Reset, and right after loading | | remove all unit nodes, start over |
| `submission_failed(message, line)` | compile error etc. | | (CodePanel handles it) |
| `spawned(event)` | `spawn` | `unit` (id like `"e1"`), `name` (`"Goblin"`), `team`, `hp`, `maxHp`, `body?`, `kit?` | create the unit's card, its sprite chosen by `name` |
| `intent(event)` | `intent` | `unit`, `move`, `target`, `targets` | the move's icon on the unit's card, faint |
| `action(event)` | `action` | `unit`, `move`, `target`, `targets` (no target for a `self` move) | the move in use, solid |
| `effect_applied(event)` | **everything a move did**: `damage`, `heal`, `guard`, `status`, `blocked`, `body`, `answer`, `kit`, `fizzle`, any future effect | `type`, `unit` (who was affected), `move`, and `amount`, `hp`, `absorbed`, `status`, `turns` or `reason` | hit flash, damage number, health bar tween, status chip |
| `died(event)` | `death` | `unit` | KO fade |
| `ended(won, reason)` | `end` | | victory/defeat banner |
| `unknown_event(event)` | a new structural event without `move` | | ignore; replay continues |
| `stepped(event)` | every event, after its own signal | the whole event | story scenes on `replay` triggers (BattleScreen) |

Typical sequence for one knight hit that kills a goblin:

```
action          {unit: "knight", move: "smite", target: "e1"}
effect_applied  {type: "damage", unit: "e1", amount: 10, hp: 0, move: "smite"}
died            {unit: "e1"}
```

**Why `effect_applied` is one signal:** every event a move causes carries
`move`, so a new effect (recoil, the `status` event) arrives with **no
change to ReplaySystem**. BattleDisplay and UnitCard decide what it looks like.

At any time: `replay.unit_ids()`, `replay.unit_state("e1")` →
`{name, team, hp, max_hp, alive, body}`, `replay.turn`.

## 3.3 Giving a move or unit its look

Sprites are text files: `#` is white ink (it takes the tint the game gives the
sprite), `.` empty, and any other character a colour from
`content/art/palette.txt` (one `<char>=#rrggbb` per line; a sprite may add or
override colours for itself with the same lines above its grid). A unit's is
`content/art/units/<name>.txt`, 16×16, by its lowercase `name` (`spawn.name`,
not its id `"e1"`); a move's icon (or a status's: `poison`, `weaken`, `taunt`)
is `content/art/icons/<id>.txt`, 8×8. `LookCatalog` turns them into textures
that UnitSprite tints (a coloured sprite only faintly, `LookCatalog.tint_for`,
so its own colours still show); `python3 art/render.py content/art out.png`
(from `client/`) previews them all. `smoke_battle_display` fails while a unit
or move has none. A new event type needs a branch in
`BattleDisplay._on_effect_applied` (and `UnitCard.apply` if the card keeps
it); without one it is printed and the replay carries on. The step by step is
in [content-guide.md](content-guide.md).
