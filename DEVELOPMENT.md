# Development guide

How the whole thing fits together, what each piece is called and where it
lives, and step-by-step recipes for adding moves, units, levels and AIs, and
for dropping the battle into some other kind of game.

The detailed references are:

- `docs/runner.md`: the HTTP contract between Godot and Java, and the
  state and command the student's code sees.
- `docs/events.md`: the envelope and every event in the battle log.
- `CLAUDE.md`: the short version of this file.

This file is the map. Start here.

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
 │  BattleDisplay  (draws it: today, print calls)                        │
 └───────────────────────────────────────────────────────────────────────┘
```

The important idea: **Godot plays the whole battle first, then replays it.**
Every rule (units, moves, damage, turn order, enemy AI, win/loss, the seed)
is in Godot. When one of the student's units has to act, Godot sends the
current state to Java, Java runs the student's `decide`, and the action comes
back. Nothing is shown until the battle is over; then the finished log goes to
ReplaySystem and BattleDisplay, which replay it one event at a time.

Java knows nothing about the game. It compiles `Submission.java`, and then
passes a Map in and a Map out. The test for that: Java could host a completely
different game without a code change.

So:

- A new **rule, move, unit, level or AI** is Godot work, and usually just data.
- A new **visual** is Godot work in BattleDisplay.
- Java changes only if the way student code is compiled or run changes.

### 1.1 One battle, start to finish

1. Player clicks **Submit**. `BattleRunner` POSTs the source to `/build`. A
   compile error comes back as `status: compile_error` and never becomes a
   battle.
2. `BattleRunner` loads the level (a `Level`), builds a `Battle` from it
   and runs it on a worker thread.
3. The battle calls `/start` once (a fresh `Submission`), then `/decide` once
   per student unit per turn, until someone wins or the turn limit hits.
4. Anything the student's code does wrong (throws, returns null, times out,
   returns something that is not an action, makes an illegal move) ends the
   battle as a **loss with `error` set**. It is part of playing, not a failure
   of the game, so `status` stays `ok`.
5. `/close`, then the envelope is emitted on the main thread and replayed.

### 1.2 Where things live

Folders are by role: what a file *is*, not which feature it belongs to.

```
client/
  content/           what the game is made of, as plain files (section 3.4): campaign.json,
                     characters.json, problems.json, levels/ units/ moves/ *.json, story/*.dlg,
                     starters/*.java, art/ sprites
  globals/           autoloads: Config, Content (loads content/), DevServer, BattleRunner, HoverUI,
                     Progress (the save file)
  resources/         Resource classes: Stats, UnitDef, Move, Level, LevelSide, LevelUnit, LevelRule,
                     Campaign, CampaignStage, Chapter, MapNpc, Character, Dialogue, StoryScene, ServerConfig
    effects/         Effect and its subclasses, MoveContext
    controllers/     Controller, TelegraphController, StudentController
  systems/
    battle/          the battle: Battle, BattleLog, BattleSide, BattleResult, Combatant; no nodes, no network
    student_code/    StudentCode: how StudentController reaches student code, on the server or in GDScript for tests
    content/         ResourceBuilder (JSON → Resources), StoryParser (.dlg → StoryScenes)
    story/           Story: which scene plays when
    replay_system.gd ReplaySystem: steps through a finished battle log
  ui/                theme.tres (the project theme), TitleScreen, BattleScreen (wires a battle together),
                     CodePanel (editor, buttons), JavaHighlighter, BattleDisplay (draws the stage),
                     DialogueBox, Spotlight
  world/             WorldMap (the node map), MapNode (one level on it), NpcNode (someone on it)
  data/              server_config.tres
  art/               fonts/, render.py (previews content/art)
  tests/             headless checks, fixtures/, and content/ (test-only levels)
  game.gd, main.tscn Game: switches between the title, the world and a battle
server/
  src/main/java/compileservice/   the HTTP service
  runner/            what runs inside TeaVM next to the student's code
  api/               the Strategy interface students implement
  examples/          one Submission.java per test case
  tests/             e2e.sh, the Java suite, and the state.json it sends
docs/                runner.md, events.md
```

### 1.3 The envelope

What `BattleRunner.result_ready` hands to `ReplaySystem.load_battle` (the full
field list is `docs/events.md`):

```json
{"status": "ok", "message": "", "console": "what the student printed",
 "result": {"won": true, "reason": "All enemies defeated", "error": "",
            "events": [{"turn": 0, "type": "spawn", "unit": "hero", ...}, ...]}}
```

`status` is `ok`, or `compile_error`, `bad_request`, `runtime_error`, in
which case `result` is `null` and `message` says why. `console` is cut at
4,000 characters. Events and the envelope only ever gain fields.

---

## 2. The battle (`client/systems/battle/`, `client/resources/`)

### 2.1 The pieces

Rules that are data (moves, units, levels, AIs) are Resources in
`resources/`; the fight itself is plain objects in `systems/battle/`.

| piece | file | what it is |
|---|---|---|
| **Effect** | `resources/effects/effect.gd` + `DamageEffect`, `HealEffect`, `ImmunityEffect`, `GuardEffect` | One step of a move. A Resource with one method, `apply(battle, user, target, move_context)`. |
| **MoveContext** | `resources/effects/move_context.gd` | Notepad shared by the effects of one move use, so a later effect can read what an earlier one did (drain heals by the damage that landed). |
| **Move** | `resources/move.gd` | A Resource: `id`, `name`, `description`, `target` (`ENEMY`, `ALLY` or `SELF`, relative to the user's side), `max_targets`, and a **list of effects** run in order. No numbers of its own: its effects scale off the user's stats. |
| **Stats** | `resources/stats.gd` | A Resource: `hp`, `strength`, `magic`, `speed`. `scaled(stat, percent)` is how every effect turns a stat into a number. |
| **UnitDef** | `resources/unit_def.gd` | A Resource: what a kind of unit is. `name`, `stats`, `moves`. Nothing about sides or who controls it. |
| **Controller** | `resources/controllers/controller.gd` | Picks the actions of one side's units. The battle assigns it to a side. |
| **TelegraphController** | `resources/controllers/telegraph_controller.gd` | The plain AI: telegraphs its first move at the first living opponent, then does it. |
| **StudentController** | `resources/controllers/student_controller.gd` | Asks the student's code, through the `StudentCode` in the battle's context. Turns every runner error into a message for the player. |
| **Combatant** | `systems/battle/combatant.gd` | One unit in one battle: id, side, its own copy of the stats, hp, guard, moves, this turn's intent. The only thing that changes during a fight. Its `unit` is the shared UnitDef. |
| **BattleSide** | `systems/battle/battle_side.gd` | A side: a `team` label for the log, a controller, its combatants. |
| **Battle** | `systems/battle/battle.gd` | One fight. Holds the turn loop (`run`), turn order (`turn_order`), the one legality check (`use_error`), `use` (runs a move), the **primitives** (`deal_damage`, `heal`, `block`, `guard`), and `state_for`, the state the student sees. |
| **BattleLog** | `systems/battle/battle_log.gd` | Builds the events. Only `Battle` writes to it. |
| **BattleResult** | `systems/battle/battle_result.gd` | `won`, `reason`, `error`, `events`; `abort` if the battle could not finish at all. |
| **Level** | `resources/level.gd` + `LevelSide`, `LevelUnit` | A battle written down as data: sides, their controllers and units, `rng_seed`, `max_turns`, `player_side`, `shared_moves`. `create_battle(context)` turns it into a Battle. |
| **Body** | `resources/bodies/body.gd` + `ArrayBody`, `LinkedListBody` | A data structure a kind of unit carries: `generate(rng)` builds it as JSON-like data for the state, `values(body)` lists what it holds. |
| **Problem** | `resources/problems/problem.gd` + `MiddleValueProblem`, `MinIndexProblem`, `MedianOfAllProblem`, `LowestHpTargetProblem` | A question Godot answers itself: `expected(battle, user, target)` and `is_correct(...)`. A UnitDef's `crit` and a LevelRule both use one. |
| **LevelRule** | `resources/level_rule.gd` | A level's own question: `id` (the answer's label), a `problem`, and the effects for `when_wrong` (a gate) and `when_right` (a bonus). |

### 2.2 What happens in `Battle.run`

1. Every side's controller `begin`s once. For the student that is `/start`;
   a constructor that throws ends the battle on turn 1.
2. On a level with `pick_party`, the player side's controller `pick_party`s
   from `Battle.scouting()` (for the student, `/party`): null keeps the side's
   own units, a legal list of roster ids replaces them (`Battle.party_error`
   says what is illegal). A `deploy` event says who. Then every unit with a
   `kit` generates it from `battle.rng`, and a `spawn` event is logged for every
   combatant, side by side.
3. Each turn:
   1. Every living unit's controller may `plan` an intent. The
      TelegraphController does; the student's does not. Intents are logged and
      every later state shows them.
   2. Everyone acts in `turn_order()`: the living, **fastest first**; equal
      speed goes by side order, then position on the side. Anyone who died
      earlier in the turn is skipped.
      Its guard from last turn drops first. The controller's `act` returns an
      action, `{"move": id, "targets": [ids], "args": [...], "answers": {...}}`;
      for the student that is their command Map, checked by
      `StudentController.parse`.
   0. From turn 2, every living unit's kit `tick`s (mana back); a change is a `kit` event.
   3. `use_error` checks it: the move is known, the target exists, is alive and
      is the right kind, and the args match the move's `args` in count and kind. If not, the controller's `refuse` decides: the student
      loses with that message; the AI's move fizzles (its target died first)
      and the battle goes on.
   4. `use` pays the move's `cost` from the kit and asks its `skill` what it
      lands on; too little to pay, or a skill's `fizzle`, logs a `fizzle` and
      ends the move (2.12). Then it runs the move's effects. The effects call
      the primitives, and the primitives log the events. With answers or rules
      in play, the order per target is in 2.11.
   5. After every action: if every other side is wiped out the player's side
      won; if the player's side is, it lost.
4. Out of turns is a loss: "Turn limit reached".

### 2.3 Rules you must not break

- **Never change a Resource during a battle.** Godot shares loaded Resources,
  so a Move or UnitDef changed in one fight is changed in every fight. Anything
  that changes lives on `Combatant` (or the Battle).
- **No branch on what kind of unit it is.** If you are about to write
  `if enemy`, the behaviour belongs on a Controller (who decides and what
  happens when they get it wrong) or on data (a Move, a UnitDef). Win and loss
  are relative to `player_side`, not to a team name.
- **An effect never builds an event.** It calls `battle.deal_damage`,
  `battle.heal`, `battle.block` or `battle.guard`, which log for it and name the move.
- **Randomness only from `battle.rng`** (seeded from the Level), never
  `randi()` or `randf()`. The same code against the same level must give the
  same battle; `tests/smoke_battle` checks it.
- **No nodes, no scene tree, no `await` in `systems/battle/`.** It runs on a worker
  thread and blocks while the student's code thinks.
- **New content should not touch `battle.gd`.** The one exception is a
  genuinely new primitive (2.9).

### 2.4 Adding a move

A move is a JSON file in `client/content/moves/`, named by its id (3.4 has the
format rules).

**(a) A plain hit or heal with different numbers.** Just data,
`content/moves/fireball.json`:

```json
{
  "name": "Fireball",
  "description": "Hit one enemy for 150% of your magic.",
  "target": "enemy",
  "effects": [{"type": "damage", "stat": "magic", "percent": 150}]
}
```

The `id` (the file name) is the first word of the student's command (`"fireball e1"`), and the
`move` field on every event the move causes, which BattleDisplay can key off.
Pick it once and don't rename it.

**A move never holds a raw number.** Every effect names a **stat of the user**
(`Hp`, `Strength`, `Magic`, `Speed`) and a **`percent`** of it, rounded down:
the basic `attack` is 100% of strength, `smite` 170%, `cleave` 70% per target,
`heal` 100% of magic. So the same move hits harder in a stronger unit's hands,
and balancing is done on units' stats. The description is the only place the
student reads what a move does, so say the percentage there.

**(b) It combines existing effects.** Still just data. Effects run in order and
share one MoveContext. The real `drain` is a `DamageEffect` (Magic, 100%), then
a `HealEffect` with `on_user` on and `from_context` = `damage`: with
`from_context` set, `percent` is taken of that number instead of a stat.

**(c) It needs a new mechanic.** Write a new Effect subclass, then use it in a
move. Example, a reckless hit whose user takes half the damage as recoil:

`client/resources/effects/recoil_effect.gd`:

```gdscript
class_name RecoilEffect
extends Effect
## Hurts the user by a fraction of the damage an earlier effect of this move landed.

@export var divisor: int = 2


func apply(battle: Battle, user: Combatant, _target: Combatant, move_context: MoveContext) -> void:
	battle.deal_damage(user, move_context.get_value(MoveContext.DAMAGE) / divisor)
```

Register it in `ResourceBuilder.TYPES` (`"recoil": preload(...)` under
`"Effect"`), then `content/moves/reckless.json`: `"effects": [{"type": "damage",
"percent": 200}, {"type": "recoil", "divisor": 2}]`. In the log that is an `action`, then two `damage`
events with `"move": "reckless"`, one on the target and one on the user. No
client change is needed for it to replay.

`max_targets` (default 1) is how many ids the command may name: `cleave`
has 2, so `"cleave e1 e2"` and `"cleave e1"` are both legal, and the effects
run once per target in that order. A `Self` move takes no id at all.

`block` (`GuardEffect`, Strength, 100%) is not `ImmunityEffect`. `block` the
move gives its user a **guard**: damage up to its strength, taken before its
next action, is absorbed. `ImmunityEffect` is an immunity check that makes a move bounce off a
target, logged as `blocked`.

For a move that should *refuse* under some condition ("can't hit a flying
unit"), subclass `ImmunityEffect`, override `reason(battle, user, target)` to
return a message or `""`, and put it **first** in the effects. If it returns a
reason it logs a `blocked` event and the rest of the move is skipped.

**Giving the move to someone:** add it to a UnitDef's `moves`. A move nobody
has does nothing. Moves every unit gets (today, `pass` and `block`) are the
Level's `shared_moves`, added after the unit's own.

### 2.5 Adding a kind of unit

A JSON file in `client/content/units/`, named by its id (what levels use):
`name` (shown to the student and in every `spawn` event, so treat it as an id),
`stats` (`hp`, `strength`, `magic`, `speed`), `moves` by id, in order, and for a
monster with a question a `body` and a `crit` (2.11):

```json
{"name": "Worm", "stats": {"hp": 30, "strength": 2, "speed": 1},
 "moves": ["attack"], "body": "linked_list", "crit": "middle"}
```

A battle copies the stats per combatant, so a future buff can change
`combatant.stats` freely. Its sprite is `content/art/units/<name>.txt` (3.3).

There is no hero or monster: the same UnitDef can be on the party's side in one
level and the enemy's in the next (`tests/content/levels/swapped.json` does exactly that).
Order matters only to an AI that cares: the TelegraphController always uses the
**first** move.

### 2.6 Adding a level

A JSON file in `client/content/levels/`, named by the level's id
(`content/levels/yard.json` is the smallest real one):

| field | meaning |
|---|---|
| `title`, `briefing` | shown on the map and the battle screen; `"quoted"` words in the briefing show as code |
| `starter_code` | `starters/<id>.java`: what the editor opens with before the player has a draft |
| `rng_seed` | everything random in this level comes from it |
| `max_turns` | turn limit before it's a loss (default 20) |
| `player_side` | the index of the side whose win or loss is reported (default 0) |
| `shared_moves` | moves every unit gets, by id; `["pass", "block"]` |
| `sides` | in side order, which breaks speed ties. Each: `team` (a label for the log, `hero` or `enemy`), `controller` (`"student"`, `"telegraph"`, or your own), `units` |
| `units` | each: `id` (unique in the battle, like `e1`), `unit` (a unit id), `bonus_max_hp` (up to this much extra max hp, rolled from the seed) |
| `rules` | level rules (2.11) |

`BattleRunner.submit(source, "example")` plays `content/levels/example.json`.
To play it in the game, give it a stage in `content/campaign.json` (3.1);
`default_level` in `data/server_config.tres` is what a BattleScreen opens
before the map sets one. Levels only tests use live in `tests/content/levels/`,
which tests add as a content root (`Content.add_root`).

### 2.7 Adding an AI

Subclass `Controller`, or `TelegraphController` to keep "telegraph, then do
it", and override what differs. Example, an AI that goes for the weakest
opponent:

```gdscript
class_name WeakestFirstController
extends TelegraphController
## Telegraphs its first move at the living opponent with the least hp.


func plan(battle: Battle, unit: Combatant) -> Dictionary:
	var weakest: Combatant = null
	for other in battle.turn_order():
		if other.side != unit.side and (weakest == null or other.hp < weakest.hp):
			weakest = other
	return {"move": unit.moves[0], "targets": [weakest] as Array[Combatant]}
```

Then pick it as a side's `controller` in a level. The four methods, all
optional:

| method | when | returns |
|---|---|---|
| `begin(battle)` | once, before turn 1 | `{}`, `{"error": msg}` to end the battle as a loss, `{"abort": ...}` |
| `plan(battle, unit)` | start of each turn | `{"move": Move, "targets": Array[Combatant]}` to telegraph, `{}` for nothing |
| `act(battle, unit)` | the unit's turn | `{"action": {"move": id, "targets": [ids]}}`, `{"error": msg}`, `{"abort": ...}` |
| `refuse(battle, unit, problem)` | its action was illegal | the error that ends the battle, or `""` to let it fizzle |

Use `battle.rng` for anything random. Controllers hold no state (they are
shared Resources); anything an AI needs to remember goes on the Combatant or in
`battle.context`.

### 2.8 Using the battle somewhere else

A Level is only one way to start a battle. `Battle` takes plain sides, so a
roguelike carrying hp between floors, or an overworld starting a fight on
contact, builds them itself:

```gdscript
var shared: Array[Move] = [Content.move("pass"), Content.move("block")]
var party: Array[Combatant] = []
for member in run_state.party:              # whatever your game keeps
	var unit := Combatant.new(member.id, member.unit_def, 0, member.max_hp, shared)
	unit.hp = member.hp                     # carried over from the last fight
	party.append(unit)
var foes: Array[Combatant] = [Combatant.new("e1", Content.unit("goblin"), 1, 14, shared)]

var rng := RandomNumberGenerator.new()
rng.seed = run_state.seed + run_state.floor
var battle := Battle.new(
	[BattleSide.new("hero", StudentController.new(), party),
	 BattleSide.new("enemy", TelegraphController.new(), foes)] as Array[BattleSide],
	0, 20, rng, {StudentController.CONTEXT_KEY: client})
var result := battle.run()
# result.won, result.events; read hp back off `party` for the next fight.
```

A combatant's `side` (third argument) must be the index of the BattleSide it
is in. The events go to `ReplaySystem.load_battle` wrapped in an envelope (1.3),
or anywhere else.

With the student's code in the loop, `run` blocks on HTTP, so call it off the
main thread and create the client the way `BattleRunner._build_and_run` does:
`/build` once, a `ServerStudentCode` per battle, `/close` at the end. One
build can play any number of battles; each `/start` is a fresh `Submission`.
For a fight with no student at all, give every side an AI and `run` needs no
network.

### 2.9 When you really do need to touch `Battle`

Only for a mechanic that can't be expressed as damage, heal, block or guard:
status effects over turns (poison, stun), buffs to a stat. Those need state
on `Combatant`, a new primitive on `Battle` that changes it, and a new event
from `BattleLog`. `guard` is the worked example: `Combatant.guard`,
`Battle.guard`, `deal_damage` reading it, `BattleLog.guard`, and `GuardEffect`. Give the event a `move` field (the primitive
gets it from `_resolving`) and the client's `effect_applied` signal picks it
up with no change to ReplaySystem. Add it to the event table in
`docs/events.md`, and teach BattleDisplay's `_on_effect_applied` what it looks like.

### 2.10 What the student sees

`Battle.state_for(unit)` builds it, in the shape of `docs/runner.md`:

```json
{"turn": 1,
 "self":    {"id": "knight", "name": "Knight", "hp": 34, "maxHp": 34,
             "strength": 6, "magic": 0, "speed": 4, "guard": 0, "intent": null,
             "moves": [{"id": "attack", "name": "Attack", "description": "...", "target": "enemy", "targets": 1}, ...]},
 "allies":  [ ...the living on its side, itself included, fastest first... ],
 "enemies": [ ...the living on every other side, fastest first, each with its "intent"... ]}
```

The student answers with a **command**, a Map built with `Command`:
`Command.use("smite").at("e1")`, `.at("e1", "e2")`, `Command.use("block")`
(`docs/runner.md` has every key). An intent in the state is still text, the
command written out: `"attack knight"`. `StudentController.parse` reads the Map
(an unknown key is an error); `Battle.use_error` checks it. Tests may write
commands as text: `ScriptedStudentCode` turns `"attack e1 | crit 4 | median 5.5"`
into the Map. A new field is one more key
in `_view` or `state_for` plus a line in `docs/runner.md`; students read it
with `get`. Removing or renaming one breaks every submission that reads it.

---

### 2.11 Bodies, crits and level rules

A kind of unit can carry a data structure (its **body**) and a question about
it (its **crit**), set on the UnitDef. Every unit of that kind asks the same
question; only the generated data differs. A level can add its own **rules**
on top. The student answers in the same command:
`Command.use("attack").at("e1").crit(4).rule("median", 5.5)` (`docs/runner.md`).
Java passes the Map through as JSON and never knows a question exists.

- `Level.create_battle` rolls each body from the level's rng, only for units
  that have one, so levels without bodies draw exactly what they did before.
  The value lives on `Combatant.body_value`, never on the Resource.
- `StudentController.parse` gathers `crit` and each `rules` entry into
  `action.answers`, kept as sent, so a bad answer is only wrong, never an error.
- `Battle.use`, per target: judge every rule and the crit first (on the body
  the student saw), then run the wrong rules' `when_wrong`, the move's
  `effects`, the move's `crit_effects` if the crit was right (then re-roll the
  target's body from `battle.rng`), and the right rules' `when_right`. A
  bounce anywhere halts the rest.
- A move crits only on a target with a `crit` and only if the move has
  `crit_effects`; the size of a crit is per move. Rules judge only the
  player's side: the AIs never answer.

**A new question** is a `Problem` subclass in `resources/problems/` with
`expected` (or `is_correct` and `takes_answer() == false` for one judged from
the move alone), registered in `ResourceBuilder.TYPES` under `"Problem"`, and
an entry in `content/problems.json`: `"<id>": {"type": "<registered name>",
"description": "..."}`. Units name it by that id in `crit`. Its answer is compared after `Problem.normalized`, so 2 and 2.0
match.

**A new structure** is a `Body` subclass in `resources/bodies/` with
`generate` (drawing only from the rng it is given) and `values`, registered in
`ResourceBuilder.TYPES` under `"Body"`, a row in
`docs/runner.md`, and a `BodyView` subclass in `ui/body_views/` (`_measure`
and `_draw`) added to `BodyView.create` and to `tests/smoke_battle_display`.
Until it has one, the replay shows the kind as a plain tag.

**A gate** is a LevelRule whose `when_wrong` has a `bounce` effect; **a bonus**
one whose `when_right` has a `damage` effect. `tests/content/levels/median_gate_test.json`
and `lowest_first_test.json` are one of each:

```json
"rules": [{"id": "median", "description": "...", "problem": "median_of_all",
           "when_wrong": [{"type": "bounce", "why": "The median was wrong."}]}]
```

### 2.12 Recruits, parties, kits and skills

Three kinds of question, by owner (`docs/recruits.md` has the design): a
monster kind's **crit** (its body), a level's **rule** (the whole field) and a
recruit's **skill** (its own kit). A wrong crit or rule only misses its reward
or bounces; a wrong skill **fizzles**: the turn is spent and nothing happens.

- **Recruits** (`content/recruits.json` → `Recruit`): a character id, its
  `unit`, `starts` (on the roster from the beginning) or a `trial` level whose
  `"recruits": "<id>"` adds them when won, a `wage` and a `skill` line for the
  briefing and scouting. `Progress.roster()` is who may be picked.
- **Party**: a level with `"pick_party": true` asks the student's `party()`
  once; `"budget"` caps the wages (-1, the default, is none). The roster comes
  in the battle context under `"roster"`. Recruits picked spawn with no bonus hp
  and the level's shared moves. Battles that keep the level's party draw from
  the rng exactly as before.
- **Kit** (`resources/kits/`, `UnitDef.kit`): a unit's own resources, as
  JSON-like data on `Combatant.kit`, shown to the student as `kit`. `generate`
  draws only from `battle.rng`; `tick` runs at the start of each turn from turn 2.
  Change it only through `Battle.spend` and `Battle.set_kit`, which log `kit`.
- **Moves**: `args` (`"index"`, `"int"`, `"id"`) are checked by `use_error`
  for count and kind only; `cost` (`{"mana": 3}`) is paid from the kit;
  `skill` (`resources/skills/`, a `MoveSkill`) `resolve`s what the move lands
  on, or `{"fizzle": why}`, and runs `after` it (to change the kit). A skill may
  land on fewer targets than named, with a `why`: a partial fizzle.
- A new kit or skill is a subclass registered in `ResourceBuilder.TYPES`
  (`"Kit"`, `"MoveSkill"`), with its `id` and `description` set in `_init`, a
  row in `docs/runner.md`, and tests for a right, a wrong and a malformed use
  in `smoke_battle` (`_mana`, `_rope`, `_volley` are the models).
- A trial is a level fought by the recruit alone, started from a scene on the
  map with `=> trial_<id>`; `? recruited <id>` tells the scenes apart once they
  have joined.

---

## 3. The rest of the Godot client

Open `client/project.godot` in Godot 4.7, start the server, press F5.

### 3.1 The pieces

`main.tscn` is the running game: `Game` shows one screen at a time, and the
world stops moving while it isn't the one showing. The window stretches a
1152×648 base (`canvas_items`, `expand`); input goes through the `move_*`,
`interact` and `menu` actions.

```
Game                 (game.gd)  ← title → world → battle and back
├── WorldMap         (world/world_map.tscn) ← built from content/campaign.json, rebuilt on reload
│   ├── Regions      one coloured region and heading per Chapter (drawn by WorldMap)
│   ├── Nodes        a MapNode per stage and an NpcNode per npc; paths follow `requires`
│   ├── Hero         its sprite, and the Camera that keeps it centred
│   └── Hud          the bar about the stop the hero stands on, and the DialogueBox
└── Screens          CanvasLayer
    ├── BattleScreen       (ui/battle_screen.tscn)  ← wires everything together
    │   ├── ReplaySystem   (systems/replay_system.gd)
    │   ├── BattleDisplay  (ui/battle_display.gd), drawing into Stage
    │   ├── Stage          %HeroColumn | %EnemyColumn, %Banner
    │   ├── CodePanel      (ui/code_panel.tscn), beside the %Briefing
    │   ├── Spotlight      (ui/spotlight.gd) lights what a story line points at
    │   └── DialogueBox    story scenes over the battle
    └── TitleScreen        (ui/title_screen.tscn)  ← Continue / New game
```

The map has no level placed by hand: a stage in `content/campaign.json`
names a level (`"camp"` for `content/levels/camp.json`), its
`chapter`, its `position` on the map, and the levels it `requires`; each
requirement is also a path. The hero stands on a node and walks to the open
neighbour that lies closest to the direction pressed (within about 60°), so lay
nodes out so each path points a clear way. `interact` starts the level it
stands on, and `Progress` remembers the node.

An npc (`"npcs"` in `campaign.json`: `id` = a character, `near` = the level its
stop is joined to, `position`) is a stop off that level, open whenever it is.
Everything anyone says, on the map or over a battle, is a **story scene**
(3.4). In a debug build, F9 on the map (or `-- --unlock-all` on the command
line) opens every level, unsaved, for walking around.
`BattleScreen.open(level)` shows an empty screen for it; once a battle
loads it plays itself one event every `step_seconds`, and BattleScreen's Leave (or Esc) emits
`closed` to go back.

Plus the **autoloads** (Project Settings → Autoload), in `globals/`: `Config`,
`Content` (3.4), `DevServer`, `BattleRunner`, `HoverUI` and `Progress`. `DevServer` is for working on
the game: in a debug build on Linux, a `ServerButton` (title screen, battle header) shows
whether the server answers and, when it doesn't, runs `server/`'s `./gradlew run`
(JAVA_HOME from the environment, else `~/.local/jdk-17`; output in
`user://dev_server.log`). The game stops a server it started when it quits; one
started from a terminal is left alone. Release and web builds never show it.

| system | file | in plain words |
|---|---|---|
| **CodePanel** | `ui/code_panel.gd`, `ui/code_panel.tscn` | **The code panel**: code editor, Submit, spinner, error label, and the replay buttons (Step, Skip, Replay); Ctrl+Enter submits and a compile error's line is marked. A small state machine: `IDLE → SUBMITTING → REPLAYING` or `ERROR`. It knows nothing about battles; it reports clicks through signals and shows what it's told. |
| **BattleRunner** | `globals/battle_runner.gd` | **Build, play, hand over.** `submit(source, level_id)` compiles the source, runs the level's battle on a worker thread, and emits `result_ready(envelope)`, or `submit_failed(reason)` if the server couldn't be reached. |
| **Content** | `globals/content.gd` | **Everything the game is made of**, read from the content roots (3.4): `level(id)`, `unit(id)`, `move(id)`, `problem(id)`, `character(name)`, `campaign`, `scenes()`, `read_text(path)`, `errors`, `reload()`. |
| **Config** | `globals/config.gd`, `data/server_config.tres` | **Settings** (a `ServerConfig`): `server_url`, `timeout_sec` (the compile step), `default_level`, `decide_timeout_ms` (per call to the student's code, 1 to 10,000). Edit the `.tres`. |
| **ReplaySystem** | `systems/replay_system.gd` | **The replay engine.** Steps through the finished log one event at a time, like a tape player. Keeps each unit's hp and alive/dead, and emits **one signal per event**. No animation, no timers. |
| **BattleDisplay** | `ui/battle_display.gd` | **What the player sees.** Listens to ReplaySystem, prints each signal, and with a `stage` draws each unit as a ColorRect with a `name hp/max [guard n]` label: the first team to spawn on the left, the rest on the right, the unit acting in yellow, the dead in grey. **This is the file you rebuild with sprites, tweens and health bars.** |
| **BattleScreen** | `ui/battle_screen.gd` | **The switchboard.** Every cross-system connection is in its `_ready()`, plus the autoplay timer. |

### 3.2 ReplaySystem signals (what BattleDisplay listens to)

Every event signal carries the raw event `Dictionary` (see `docs/events.md`).
Numbers are already `int`.

| signal | fires for | useful fields | typical visual |
|---|---|---|---|
| `battle_loaded()` | a good envelope arrived | | clear the stage |
| `battle_reset()` | Reset, and right after loading | | remove all unit nodes, start over |
| `submission_failed(message, line)` | compile error etc. | | (CodePanel handles it) |
| `spawned(event)` | `spawn` | `unit` (id like `"e1"`), `name` (`"Goblin"`), `team`, `hp`, `maxHp` | create the unit's sprite, chosen by `name` |
| `intent(event)` | `intent` | `unit`, `move`, `target`, `targets` | an icon over the unit of what it will do |
| `action(event)` | `action` | `unit`, `move`, `target`, `targets` (no target for a `self` move) | the user's attack/cast animation, chosen by `move` |
| `effect_applied(event)` | **everything a move did**: `damage`, `heal`, `guard`, `blocked`, any future effect | `type`, `unit` (who was affected), `move`, and `amount`, `hp`, `absorbed` or `reason` | hit flash, damage number, health bar tween |
| `died(event)` | `death` | `unit` | death animation |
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
`move`, so a new effect (recoil, a future `poison` event) arrives with **no
change to ReplaySystem**. BattleDisplay decides what it looks like.

At any time: `replay.unit_ids()`, `replay.unit_state("e1")` →
`{name, team, hp, max_hp, alive}`, `replay.turn`.

### 3.3 Giving a move or unit its look

Sprites are text files: `#` is white ink, `.` empty, and any other character a
colour from `content/art/palette.txt` (a sprite may add its own `x=#rrggbb`
lines above its grid). A unit's is `content/art/units/<name>.txt`, 16×16, by its
lowercase `name` (`spawn.name`, not its id `"e1"`); a move's icon (or a
status's: `poison`, `weaken`, `taunt`) is `content/art/icons/<id>.txt`, 8×8.
`LookCatalog` turns them into textures that UnitSprite tints (a coloured sprite
only faintly, `LookCatalog.tint_for`, so its own colours still show);
`python3 art/render.py content/art out.png` previews them all.
`smoke_battle_display` fails while a unit or move has none. A new event type
needs a branch in `BattleDisplay._on_effect_applied`; without one it is
printed and the replay carries on.

### 3.4 Content files

Everything the game is made of, but not how it works, is a plain file under
`client/content/`. The `Content` autoload reads them all at start, builds the
same Resources the battle has always used, and checks them against each other.
Code keeps only the mechanics (effects, AIs, body kinds, questions), which the
files name by type.

```
content/
  campaign.json      chapters, stages (level, chapter, position, requires, introduces), npcs
  characters.json    who speaks: name, look (a sprite), color, about (notes for writers)
  recruits.json      who can fight: unit, starts or trial, wage, skill line
  problems.json      crit and rule questions by id: {"type": ..., "description": ...}
  levels/<id>.json   moves/<id>.json   units/<id>.json
  starters/<id>.java the editor's starting code per level
  story/*.dlg        every scene: chapter arrivals, npcs, tutorials, reactions
  codex/*.txt        the Codex's written pages; codex/units/<unit>.txt adds to a monster's page
  art/units/*.txt    art/icons/*.txt
```

**Overriding.** Files are searched in *roots*, later ones winning file by file:
`res://content` (shipped), then `user://content` if it exists, then
`-- --content <dir>` on the command line. Drop a changed `levels/camp.json`
into `user://content/levels/` and only that level changes; add a
`story/extra.dlg` and its scenes join the rest. In a debug build **Ctrl+R**
reloads every file, and the map rebuilds.

**JSON fields** are the Resource's exported properties, by name. Enums by name
(`"target": "ally"`, `"stat": "magic"`), colours as `"#rrggbb"`, positions as
`[x, y]`. A move, unit or problem is named by its id; an effect, controller or
body is `{"type": <name>, ...its fields}`, or just the name when it has none
(`"controller": "student"`). The names are `ResourceBuilder.TYPES`: a new
mechanic is a class plus one line there.

**Mistakes never crash.** Each becomes a message naming the file and the place
(`units/worm.json: moves[1]: no Move "atack"`, `story/lists.dlg:12: ...`),
pushed as a warning, listed on the title screen in debug builds, and failed by
`smoke_content` and `smoke_world`. The broken file is left out; the rest loads.

#### Story files

A `.dlg` file is a list of scenes:

```
# a comment
=== burrow.won.first          the scene's id, unique across every file
@ won burrow                  plays on this moment (several @ lines: any of them)
? once                        only if this holds (several ? lines: all of them)
? turns <= 8
Pip: {turns} turns! I'm writing that on the wall.
-> body:e1                    the lines after this point at e1's body ("-> none" stops)
Pip: Look at it!
Narration has no "Name:".
>> tutorial.crits             afterwards, run straight into that scene (if it holds)
```

**When a scene plays** (`@ <trigger> <id or *>`):

| trigger | when | where |
|---|---|---|
| `enter <chapter>` | the hero arrives at a stop in that chapter | map |
| `talk <npc>` | interact on the npc | map |
| `before <level>` | interact on the level, before its battle opens | map |
| `open <level>` | its battle screen opens | battle |
| `replay <event type>` | the replay reaches such an event (`intent`, `answer`, `heal`, `body`, `blocked`...; `docs/events.md`), pausing until the scene ends | battle |
| `won <level>`, `lost <level>` | a battle's result, once per loaded battle; a compile error counts as `lost` | battle |

For a moment, **the first scene that holds plays**, in file order (files
sorted by name). So put specific scenes above general ones: an npc's later
scenes first and a plain fallback last, a level's own `lost` scene in its
chapter file and the `lost *` lessons in `tutorials.dlg`, which sorts last.

**Conditions** (`? ...`, `not` in front negates):

| condition | holds when |
|---|---|
| `once` | this scene hasn't played to its end in this save |
| `cleared <level>`, `seen <scene>` | that level is cleared / that scene has played |
| `level <id>` | the moment is about that level (`replay`, `won`, `lost`, a stop on the map) |
| `outcome <x>` | the battle ended `won`, `lost`, `out_of_turns`, `error` (an exception) or `compile_error` |
| `losses`, `wins`, `turns` `<op> <n>` | this level's losses or wins in this save, or this battle's turns; op is `< <= == != >= >` |
| `event <field> [value]` | the replay event has that field (equal to value, written as in the log: `true`, `null`, `4`) |

**Lines**: `{turns}`, `{best}`, `{wins}` and `{losses}` are filled in. A
speaker is a character's name or id, shown with their portrait and colour.
`-> <target>` lights part of the battle screen while the line shows: `editor`,
`briefing`, `submit`, `replay`, `error`, `stage`, `heroes`, `enemies`, `turn`,
`map`, `banner`, a unit id (its card), `body:<id>`, or `target` / `body:target`
(the unit of the replay event that started the scene). The box moves to the
other half of the screen.

**Progress** remembers a scene once its last line is dismissed (`scene:<id>`),
which is what `once` and `seen` read; a scene cut short plays again. An npc
shows a "!" while the scene that would play for them is a `once` scene not yet
played, so new progress gives them something new to say, and their fallback
lines are never news.

**The Codex** (`Codex` autoload, F1 or a Codex button on every screen; pages
from `CodexPages`) pauses the game and shows a reference. Its pages:

- the written ones, `content/codex/<id>.txt`: `strategy`, `state`, `moves`
  (built from every move) and `java` come first, then any other file. The
  first line `# Title` is the title; the rest is a small markup: `## heading`,
  `- item`, `**bold**`, `` `code` `` and ``` blocks (square brackets stay
  text, so Java's `int[]` needs nothing).
- one per monster met, built from its unit file: numbers, moves, its body
  with an example drawn from a fixed seed, its crit with that example's real
  answer, then `content/codex/units/<unit>.txt` (a worked example).

Opening a level meets every enemy kind in it (`Progress.has_met`, a `met:<unit>`
flag). A stage's `"introduces": ["worm"]` opens that monster's page the first
time, after the level's opening scenes. A new monster: write its
`codex/units/<id>.txt` and add it to its first stage's `introduces`.

**Who's who** is in `characters.json`'s `about` fields: the knight does exactly
what he's told, the cleric is the sharp one, Ada keeps the ledger and wants the
Gatehouse open, Pip loves pointers and fears the Ouroboros, Bea counts from
zero. Write tutorials as things these people would say, and let the party react
to what the code made them do.

---

## 4. Java (`server/`)

Needs JDK 17 (`JAVA_HOME` pointing at it) and `node` on the PATH. Run
everything from `server/`: the service reads `runner/` and `api/` from its
working directory.

```bash
./gradlew run      # serve on :8080
tests/e2e.sh       # the Java test suite: builds, starts its own server
scripts/build-api-jar.sh   # dsagame-api.jar, what students compile against
```

### 4.1 The pieces

| piece | file(s) | what it does |
|---|---|---|
| **Server** | `src/main/java/compileservice/Server.java` | The endpoints: `/build` (javac + TeaVM, keeps the build), `/start`, `/decide`, `/close`. Always HTTP 200 with a `status`. |
| **Builds** | `Builds.java` | Compiled submissions by id, each with at most one running battle. Closes builds idle for 60 s. |
| **Instance** | `Instance.java` | One node process for one battle. Sends a request, waits for the reply with the per-call timeout, kills the process on a timeout. |
| **Strategy** | `api/dsagame/api/Strategy.java` | What students implement: `Map<String, Object> decide(Map<String, Object> state)`, returning a command built with `Command` (same package), and `party(scouting)`, which defaults to null. The only named package. |
| **Runner** | `runner/Runner.java` | The TeaVM main class. Makes the `Submission`, turns the state JSON into Maps, calls `decide`, turns the answer back into JSON, and reports anything that went wrong as an error `kind`. |
| **Json, StrictMap** | `runner/Json.java`, `runner/StrictMap.java` | Hand-rolled JSON to Map/List and back. Every JSON object becomes a StrictMap, whose `get` throws, naming the key, for a key that isn't there. |
| **host.js** | `runner/host.js` | The node side: loads the compiled program once, calls `main` once per request, captures everything the student prints. |

### 4.2 Rules you must not break

- **Java knows nothing about the game.** No unit, move, hp or side anywhere in
  `server/`. A key the client adds to the state needs no Java change.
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

### 4.3 Testing Java changes

Each `examples/<case>/Submission.java` is one case, driven through
`/build`, `/start` and `/decide` with `tests/state.json` and asserted in
`tests/e2e.sh`. They cover compile errors, the package line, fields lasting a
battle, and every error kind.

By hand, against a running server:

```bash
curl -s --data-binary @examples/first_enemy/Submission.java localhost:8080/build
curl -s -X POST "localhost:8080/start?build=<build>&timeout_ms=1000"
curl -s --data-binary @tests/state.json "localhost:8080/decide?instance=<instance>"
curl -s -X POST "localhost:8080/close?build=<build>"
```

---

## 5. Testing

Headless checks, from the repo root (`godot` is your Godot 4.7 binary):

```bash
godot --headless --path client res://tests/smoke_battle.tscn        # the rules; no server; exits 1 on failure
godot --headless --path client res://tests/smoke_replay.tscn    # ReplaySystem, from fixtures
godot --headless --path client res://tests/smoke_battle_display.tscn  # BattleDisplay, from a fixture
godot --headless --path client res://tests/smoke_content.tscn   # content files: formats, overrides, errors, Story
godot --headless --path client res://tests/smoke_world.tscn     # the map and the story over it
godot --headless --path client res://tests/smoke_codex.tscn     # the Codex: pages, markup, first meetings
godot --headless --path client res://tests/smoke_submit.tscn        # real pipeline (needs server)
godot --headless --path client res://tests/smoke_game.tscn          # whole client (needs server)
cd server && tests/e2e.sh                                           # Java
```

**`tests/smoke_battle`** plays battles with students written in GDScript
(`ScriptedStudentCode`), so the rules are tested with no server. It checks:

- the battles recorded through the real pipeline (`smoke.json`, `demo.json`),
  event for event, so nothing is lost on the way to Java and back;
- every rule that ends a battle early, with its exact message;
- every malformed or illegal command;
- turn order by speed, and damage as a percent of a stat;
- every student error kind, and the service going away mid-battle;
- the same code giving the same battle, and another seed giving another;
- the swapped level.

To test new content, add a GDScript student to it that wins and one that
doesn't, as the `_demo_win` and `_demo_lose` there do.

**Fixtures** in `tests/fixtures/` are real envelopes. `smoke.json` and
`demo.json` are recorded from `Submission.java` and `demo_win.java` by:

```bash
godot --headless --path client res://tests/smoke_submit.tscn -- --record
```

Re-record them when a rule or a level's numbers change on purpose, then run
`smoke_battle`: it tells you whether the offline battles still agree.

---

## 6. Checklists

**New move (existing effects)**
1. `client/content/moves/<id>.json`.
2. Add its id to a unit's `moves`.
3. Its icon: `content/art/icons/<id>.txt`, 8×8.

**New move with a new mechanic**
Same, plus `client/resources/effects/<name>_effect.gd`, registered in
`ResourceBuilder.TYPES`. If it can't be built
from `deal_damage` / `heal` / `block` / `guard`, it needs a new primitive and
event (2.9), a row in `docs/events.md`, and a branch in BattleDisplay.

**New kind of unit**
1. `client/content/units/<id>.json`, and its sprite `content/art/units/<name>.txt`.
2. Put it in a level's side.

**New level**
1. `client/content/levels/<id>.json`, with `starter_code` set to
   `starters/<id>.java`: code that compiles and plays as given, with
   the level's idea left as one TODO function (`smoke_submit` builds it).
2. A stage in `content/campaign.json`: its `chapter`, its `position` on
   the map, and the levels it `requires` (each is also a path; `smoke_world`
   checks the map).
3. A title like `2-2 Ouroboros Pit`: chapter, then its place in the chapter.
4. A winning and a losing GDScript student in `tests/smoke_battle.gd`.
5. Its scenes in the chapter's `story/*.dlg`: at least `open` (what's new,
   pointing at the briefing or editor), a first look at what's new on the
   stage (`replay intent`), a `won` and a `lost` hint after a few losses.

**New monster with a question**
1. `client/content/units/<id>.json` with a `body` and a `crit` problem id.
2. If the structure or question is new: a `Body` or `Problem` subclass (2.11)
   and a row in `docs/runner.md`.
3. A test level, and a right, a wrong and no answer in `tests/smoke_battle.gd`'s `_crits`.

**New level rule**
1. An entry in the level's `rules`: `id`, `problem`, `when_wrong` or `when_right`.
2. A check in `tests/smoke_battle.gd`'s `_level_rules`.

**New AI**
1. `client/resources/controllers/<name>_controller.gd`: a Controller subclass.
2. Pick it as a side's controller in a level.

**Nothing in these lists touches** `battle.gd`, `replay_system.gd`,
`battle_screen.gd`, `code_panel.gd`, `content.gd` or anything in `server/`. If you find you
need to, stop and rethink, or it's a genuinely new primitive.
