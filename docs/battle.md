# The battle (`client/systems/battle/`, `client/resources/`)

Part of the development guide ([DEVELOPMENT.md](../DEVELOPMENT.md)). Section
numbers are kept from the old single file, so "2.12" still means the same
thing everywhere. For the content formats see [content.md](content.md); for a
short author's page see [content-guide.md](content-guide.md).

## 2.1 The pieces

Rules that are data (moves, units, levels, AIs) are Resources in
`resources/`; the fight itself is plain objects in `systems/battle/`.

| piece | file | what it is |
|---|---|---|
| **Effect** | `resources/effects/effect.gd` + `DamageEffect`, `HealEffect`, `GuardEffect`, `ImmunityEffect`, `BounceEffect`, `RestoreEffect`, `StatusEffect` (`PoisonEffect`, `WeakenEffect`, `TauntEffect`), `CleanseEffect` | One step of a move. A Resource with one method, `apply(battle, user, target, move_context)`. |
| **MoveContext** | `resources/effects/move_context.gd` | Notepad shared by the effects of one move use, so a later effect can read what an earlier one did (drain heals by the damage that landed). |
| **Move** | `resources/move.gd` | A Resource: `id`, `name`, `description`, `target` (`ENEMY`, `ALLY` or `SELF`, relative to the user's side), `max_targets`, a **list of effects** run in order, `crit_effects`, and for skills `args`, `cost` and `skill` (2.12). No numbers of its own: its effects scale off the user's stats. |
| **Stats** | `resources/stats.gd` | A Resource: `hp`, `strength`, `magic`, `speed`. `scaled(stat, percent)` is how every effect turns a stat into a number. |
| **UnitDef** | `resources/unit_def.gd` | A Resource: what a kind of unit is. `name`, `stats`, `moves`, `tactics` (for the `tactics` AI), and optionally `body`, `crit`, `kit`. Nothing about sides or who controls it. |
| **Controller** | `resources/controllers/controller.gd` | Picks the actions of one side's units. The battle assigns it to a side. |
| **TelegraphController** | `resources/controllers/telegraph_controller.gd` | The plain AI (`"telegraph"`): telegraphs its first move at the first living opponent in turn order (a taunting one first), then does it. |
| **TacticsController**, **Tactic** | `resources/controllers/tactics_controller.gd`, `tactic.gd` | The data-driven AI (`"tactics"`): each turn telegraphs the first of the UnitDef's `tactics` that holds (2.7). |
| **StudentController** | `resources/controllers/student_controller.gd` | Asks the student's code, through the `StudentCode` in the battle's context. Turns every runner error into a message for the player. |
| **Combatant** | `systems/battle/combatant.gd` | One unit in one battle: id, side, its own copy of the stats, hp, guard, `statuses`, `kit`, `body_value`, moves, this turn's intent. The only thing that changes during a fight. Its `unit` is the shared UnitDef. |
| **BattleSide** | `systems/battle/battle_side.gd` | A side: a `team` label for the log, a controller, its combatants. |
| **Battle** | `systems/battle/battle.gd` | One fight. Holds the turn loop (`run`), turn order (`turn_order`), who an AI aims at (`aim`, `weakest`), the one legality check (`use_error`), `use` (runs a move), the **primitives** (`deal_damage`, `heal`, `block`, `guard`, `add_status`, `remove_status`, and for kits `spend`, `set_kit`), and `state_for`, the state the student sees. |
| **BattleLog** | `systems/battle/battle_log.gd` | Builds the events. Only `Battle` writes to it. |
| **BattleResult** | `systems/battle/battle_result.gd` | `won`, `reason`, `error`, `events`; `abort` if the battle could not finish at all. |
| **Level** | `resources/level.gd` + `LevelSide`, `LevelUnit` | A battle written down as data: sides, their controllers and units, `rng_seed`, `max_turns`, `player_side`, `shared_moves`, `rules`, `pick_party`, `budget`. `create_battle(context)` turns it into a Battle. |
| **Body** | `resources/bodies/body.gd` + `ArrayBody`, `LinkedListBody`, `CyclicListBody` | A data structure a kind of unit carries: `generate(rng)` builds it as JSON-like data for the state, `values(body)` lists what it holds. |
| **Problem** | `resources/problems/problem.gd` + `MiddleValueProblem`, `MinIndexProblem`, `CycleStartProblem`, `MedianOfAllProblem`, `LowestHpTargetProblem` | A question Godot answers itself: `expected(battle, user, target)` and `is_correct(...)`. A UnitDef's `crit` and a LevelRule both use one. |
| **LevelRule** | `resources/level_rule.gd` | A level's own question: `id` (the answer's label), a `problem`, and the effects for `when_wrong` (a gate) and `when_right` (a bonus). |
| **Kit**, **MoveSkill** | `resources/kits/`, `resources/skills/` | A recruit's own resources (`ManaKit`, `RopeKit`) and a move's own question (`VolleySkill`, `TagSkill`, `PullSkill`); 2.12. |

## 2.2 What happens in `Battle.run`

1. Every side's controller `begin`s once. For the student that is `/start`;
   a constructor that throws ends the battle on turn 1.
2. On a level with `pick_party`, the player side's controller `pick_party`s
   from `Battle.scouting()` (for the student, `/party`): null keeps the side's
   own units, a legal list of roster ids replaces them (`Battle.party_error`
   says what is illegal). A `deploy` event says who. Then every unit with a
   `kit` generates it from `battle.rng`, and a `spawn` event is logged for every
   combatant, side by side.
3. Each turn:
   1. From turn 2, the turn's start: every living unit's kit `tick`s (mana
      back; a change is a `kit` event), then statuses tick (`_tick_statuses`):
      poison hurts (a `damage` event with `status`), then every status has a
      turn less (a `status` event; `turns` 0 when it runs out). A unit
      poisoned to 0 dies here, and the battle can end here.
   2. Every living unit's controller may `plan` an intent. The AIs do; the
      student's does not. Intents are logged and every later state shows them.
   3. Everyone acts in `turn_order()`: the living, **fastest first**; equal
      speed goes by side order, then position on the side. Anyone who died
      earlier in the turn is skipped.
      Its guard from last turn drops first. The controller's `act` returns an
      action, `{"move": id, "targets": [ids], "args": [...], "answers": {...}}`;
      for the student that is their command Map, checked by
      `StudentController.parse`.
   4. `use_error` checks it: the move is known, the target exists, is alive and
      is the right kind, and the args match the move's `args` in count and
      kind. If not, the controller's `refuse` decides: the student loses with
      that message; the AI's move fizzles (its target died first) and the
      battle goes on.
   5. `use` pays the move's `cost` from the kit and asks its `skill` what it
      lands on; too little to pay, or a skill's `fizzle`, logs a `fizzle` and
      ends the move (2.12). Then it runs the move's effects. The effects call
      the primitives, and the primitives log the events. With answers or rules
      in play, the order per target is in 2.11.
   6. After every action: if every other side is wiped out the player's side
      won; if the player's side is, it lost.
4. Out of turns is a loss: "Turn limit reached".

## 2.3 Rules you must not break

- **Never change a Resource during a battle.** Godot shares loaded Resources,
  so a Move or UnitDef changed in one fight is changed in every fight. Anything
  that changes lives on `Combatant` (or the Battle).
- **No branch on what kind of unit it is.** If you are about to write
  `if enemy`, the behaviour belongs on a Controller (who decides and what
  happens when they get it wrong) or on data (a Move, a UnitDef, its
  `tactics`). Win and loss are relative to `player_side`, not to a team name.
- **An effect never builds an event.** It calls a primitive (`deal_damage`,
  `heal`, `block`, `guard`, `add_status`, `remove_status`, `spend`,
  `set_kit`), which logs for it and names the move.
- **Randomness only from `battle.rng`** (seeded from the Level), never
  `randi()` or `randf()`. The same code against the same level must give the
  same battle; `tests/smoke_battle` checks it.
- **No nodes, no scene tree, no `await` in `systems/battle/`.** It runs on a
  worker thread and blocks while the student's code thinks.
- **New content should not touch `battle.gd`.** The one exception is a
  genuinely new primitive or a new kind of status (2.9).

## 2.4 Adding a move

A move is a JSON file in `client/content/moves/`, named by its id
([content.md](content.md) 3.4 has the format rules).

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

(The shipped `fireball` also has a mana `cost`; 2.12.)

The `id` (the file name) is the student's `use("fireball", enemy)`, and the
`move` field on every event the move causes, which BattleDisplay keys off.
Pick it once and don't rename it.

**A move never holds a raw number.** Every effect names a **stat of the user**
(`hp`, `strength`, `magic`, `speed`; `strength` when left out, `magic` for
`heal`) and a **`percent`** of it, rounded down: the basic `attack` is 100% of
strength, `smite` 170%, `cleave` 70% per target, `heal` 100% of magic. So the
same move hits harder in a stronger unit's hands, and balancing is done on
units' stats. The description is the only place the student reads what a move
does (the Codex shows it too), so say the percentage there.

**(b) It combines existing effects.** Still just data. Effects run in order and
share one MoveContext. The real `drain` is a `damage` (magic, 100%), then a
`heal` with `on_user` on and `from_context` = `damage`: with `from_context`
set, `percent` is taken of that number instead of a stat. `sting` is a
`damage` then a `poison`; `taunt` a `taunt` then a `guard`. The effect types
are the `"Effect"` keys in `ResourceBuilder.TYPES` (table in
[content-guide.md](content-guide.md)).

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
has 2, so `.at("e1", "e2")` and `.at("e1")` are both legal, and the effects
run once per target in that order. A `self` move takes no id at all.

`block` (a `guard` effect, strength, 100%) is not `ImmunityEffect`. `block` the
move gives its user a **guard**: damage up to its strength, taken before its
next action, is absorbed. `ImmunityEffect` is an immunity check that makes a
move bounce off a target, logged as `blocked`.

For a move that should *refuse* under some condition ("can't hit a flying
unit"), subclass `ImmunityEffect`, override `reason(battle, user, target)` to
return a message or `""`, and put it **first** in the effects. If it returns a
reason it logs a `blocked` event and the rest of the move is skipped.

**Giving the move to someone:** add it to a UnitDef's `moves`. A move nobody
has does nothing. Moves every unit gets (today, `pass` and `block`) are the
Level's `shared_moves`, added after the unit's own.

## 2.5 Adding a kind of unit

A JSON file in `client/content/units/`, named by its id (what levels use):
`name` (shown to the student and in every `spawn` event, so treat it as an id),
`stats` (`hp`, `strength`, `magic`, `speed`), `moves` by id, in order,
`tactics` for the `tactics` AI (2.7), and for a monster with a question a
`body` and a `crit` (2.11):

```json
{"name": "Worm", "stats": {"hp": 30, "strength": 2, "speed": 1},
 "moves": ["attack"], "body": "linked_list", "crit": "middle"}
```

A battle copies the stats per combatant, so a future buff can change
`combatant.stats` freely. Its sprite is `content/art/units/<name>.txt`
([client.md](client.md) 3.3).

There is no hero or monster: the same UnitDef can be on the party's side in one
level and the enemy's in the next (`tests/content/levels/swapped.json` does exactly that).
Order matters only to an AI that cares: the TelegraphController always uses the
**first** move, and the TacticsController falls back to it when no tactic holds.

## 2.6 Adding a level

A JSON file in `client/content/levels/`, named by the level's id
(`content/levels/yard.json` is the smallest real one):

| field | meaning |
|---|---|
| `title`, `briefing` | shown on the map and the battle screen; in the briefing, `` `backticked` `` text (quotes and all) and `"quoted"` words show as code |
| `starter_code` | `starters/<id>.java`: what the editor opens with before the player has a draft |
| `rng_seed` | everything random in this level comes from it |
| `max_turns` | turn limit before it's a loss (default 20; keep it ≤ 50) |
| `player_side` | the index of the side whose win or loss is reported (default 0) |
| `shared_moves` | moves every unit gets, by id; `["pass", "block"]` |
| `sides` | in side order, which breaks speed ties. Each: `team` (a label for the log, `hero` or `enemy`), `controller` (`"student"`, `"telegraph"`, `"tactics"`, or your own), `units` |
| `units` | each: `id` (unique in the battle, like `e1`), `unit` (a unit id), `bonus_max_hp` (up to this much extra max hp, rolled from the seed) |
| `rules` | level rules (2.11) |
| `pick_party`, `budget`, `recruits` | the party question and a recruit's trial (2.12) |

`BattleRunner.submit(source, "example")` plays `content/levels/example.json`.
To play it in the game, give it a stage in `content/campaign.json`
([client.md](client.md) 3.1); `default_level` in `data/server_config.tres` is
what a BattleScreen opens before the map sets one. Levels only tests use live in
`tests/content/levels/`, which tests add as a content root (`Content.add_root`).

## 2.7 Adding an AI

**Most enemy behaviour is data.** Give a side `"controller": "tactics"` and
give its units `tactics` in their unit file: each turn the unit telegraphs the
first tactic that holds, then does it.

```json
"moves": ["attack", "cheap_shot"],
"tactics": [
  {"move": "cheap_shot", "aim": "weakest", "every": 3},
  {"move": "attack"}
]
```

| `Tactic` field | meaning |
|---|---|
| `move` | a move id; it must also be in the unit's `moves` (or the level's `shared_moves`), or the tactic never holds |
| `aim` | for an enemy move: `"first"` (default), the first opponent in turn order, or `"weakest"`, the one with the least hp. A taunting opponent comes before either (`Battle.aim`). An ally move always goes to the ally with the least hp; a self move to the unit itself |
| `every` | holds only on turns that are a multiple of it: 3 is turns 3, 6, 9; 1 (default) every turn |
| `hp_under` | holds only while the unit's hp is under this percent of its max; 0 (default) for any hp |

With no tactic holding (or none written) it plays like the TelegraphController.
The Codex prints a monster's tactics on its page ("How it fights"), and
`tests/smoke_battle.gd`'s `_tactics` checks the shipped ones against
`tests/content/levels/tactics_test.json`.

**A new kind of AI** is code. Subclass `Controller`, or `TelegraphController`
to keep "telegraph, then do it", and override what differs. Example, an AI that
always goes for the weakest opponent with its first move:

```gdscript
class_name WeakestFirstController
extends TelegraphController
## Telegraphs its first move at the living opponent with the least hp (a taunting one first).


func plan(battle: Battle, unit: Combatant) -> Dictionary:
	return {"move": unit.moves[0], "targets": [battle.aim(unit, true)] as Array[Combatant]}
```

Register it in `ResourceBuilder.TYPES` under `"Controller"`, then pick it as a
side's `controller` in a level. The methods, all optional:

| method | when | returns |
|---|---|---|
| `begin(battle)` | once, before turn 1 | `{}`, `{"error": msg}` to end the battle as a loss, `{"abort": ...}` |
| `pick_party(battle, scouting)` | once, on a `pick_party` level, player side only | `{"party": [ids] or null}`, `{"error": ...}`, `{"abort": ...}` |
| `plan(battle, unit)` | start of each turn | `{"move": Move, "targets": Array[Combatant]}` to telegraph, `{}` for nothing |
| `act(battle, unit)` | the unit's turn | `{"action": {"move": id, "targets": [ids]}}`, `{"error": msg}`, `{"abort": ...}` |
| `refuse(battle, unit, problem)` | its action was illegal | the error that ends the battle, or `""` to let it fizzle |

Use `battle.rng` for anything random. Controllers hold no state (they are
shared Resources); anything an AI needs to remember goes on the Combatant or in
`battle.context`.

## 2.8 Using the battle somewhere else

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
	 BattleSide.new("enemy", TacticsController.new(), foes)] as Array[BattleSide],
	0, 20, rng, {StudentController.CONTEXT_KEY: client})
var result := battle.run()
# result.won, result.events; read hp back off `party` for the next fight.
```

A combatant's `side` (third argument) must be the index of the BattleSide it
is in. The events go to `ReplaySystem.load_battle` wrapped in an envelope
([DEVELOPMENT.md](../DEVELOPMENT.md) 1.3), or anywhere else.

With the student's code in the loop, `run` blocks on HTTP, so call it off the
main thread and create the client the way `BattleRunner._build_and_run` does:
`/build` once, a `ServerStudentCode` per battle, `/close` at the end. One
build can play any number of battles; each `/start` is a fresh `Submission`.
For a fight with no student at all, give every side an AI and `run` needs no
network.

## 2.9 When you really do need to touch `Battle`

Only for a mechanic that can't be expressed with the primitives: a new kind
of status, a buff to a stat. Those need state on `Combatant`, a new primitive
on `Battle` that changes it, and a new event from `BattleLog`. Two worked
examples:

- **guard**: `Combatant.guard`, `Battle.guard`, `deal_damage` reading it,
  `BattleLog.guard`, and `GuardEffect`.
- **statuses**: `Combatant.statuses` (`{id: {turns, amount, source}}`),
  `Battle.add_status` / `remove_status`, `Battle._tick_statuses` at a turn's
  start, `BattleLog.status`, the base `StatusEffect` (with `turns`) and one
  subclass per status naming its id (`Battle.POISON`, `WEAKEN`, `TAUNT`) and
  amount. What a status *does* is where it is read: poison in
  `_tick_statuses`, weaken in `Combatant.weakened` (called by `DamageEffect`),
  taunt in `Battle.aim`. `Battle.HARMFUL` is what `cleanse` takes off.

A **new status** is a constant on `Battle`, a `StatusEffect` subclass
registered under `"Effect"`, the line where it takes effect, an 8×8 icon
`content/art/icons/<status>.txt` (UnitCard's status row shows it), a line in
`docs/events.md` and `docs/runner.md`, and a test in `smoke_battle.gd`'s
`_statuses`. Putting an *existing* status on with new numbers is just a move
(2.4).

Give a new event a `move` field (the primitive gets it from `_resolving`) and
the client's `effect_applied` signal picks it up with no change to
ReplaySystem. Add it to the event table in `docs/events.md`, and teach
BattleDisplay / UnitCard what it looks like.

## 2.10 What the student sees

`Battle.state_for(unit)` builds it, in the shape of `docs/runner.md`:

```json
{"turn": 1,
 "self":    {"id": "knight", "name": "Knight", "hp": 34, "maxHp": 34,
             "strength": 6, "magic": 0, "speed": 4, "guard": 0, "statuses": {}, "intent": null,
             "moves": [{"id": "attack", "name": "Attack", "description": "...", "target": "enemy", "targets": 1}, ...],
             "body": null, "crit": null, "unit": "knight", "kit": null},
 "allies":  [ ...the living on its side, itself included, fastest first... ],
 "enemies": [ ...the living on every other side, fastest first, each with its "intent"... ],
 "rules":   [ ...the level's questions... ]}
```

The student answers with a **command**, a Map underneath:
`use("smite", enemy)`, `use("cleave", a, b)`, `block()`
(`docs/runner.md` has every key). An intent in the state is still text, the
command written out: `"attack knight"`. `StudentController.parse` reads the Map
(an unknown key is an error); `Battle.use_error` checks it. Tests may write
commands as text: `ScriptedStudentCode` turns `"attack e1 | crit 4 | median 5.5"`
into the Map. A new field is one more key in `_view` or `state_for` plus a line
in `docs/runner.md` (and `content/codex/state.txt`); students see it once
`Unit` or `Player` in `server/api/` has a field for it. Removing or renaming one breaks every submission that reads it.

## 2.11 Bodies, crits and level rules

A kind of unit can carry a data structure (its **body**) and a question about
it (its **crit**), set on the UnitDef. Every unit of that kind asks the same
question; only the generated data differs. A level can add its own **rules**
on top. The student answers in the same command:
`attack(enemy).crit(4).rule("median", 5.5)` (`docs/runner.md`).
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
"description": "..."}`. Units name it by that id in `crit`. Its answer is
compared after `Problem.normalized`, so 2 and 2.0 match.

**A new structure** is a `Body` subclass in `resources/bodies/` with
`generate` (drawing only from the rng it is given) and `values`, registered in
`ResourceBuilder.TYPES` under `"Body"`, a row in `docs/runner.md`, a line in
`CodexPages.BODY_KINDS`, and a `BodyView` subclass in `ui/body_views/`
(`_measure` and `_draw`) added to `BodyView.create` and to
`tests/smoke_battle_display`. Until it has one, the replay shows the kind as a
plain tag.

**A gate** is a LevelRule whose `when_wrong` has a `bounce` effect; **a bonus**
one whose `when_right` has a `damage` effect. `tests/content/levels/median_gate_test.json`
and `lowest_first_test.json` are one of each:

```json
"rules": [{"id": "median", "description": "...", "problem": "median_of_all",
           "when_wrong": [{"type": "bounce", "why": "The median was wrong."}]}]
```

## 2.12 Recruits, parties, kits and skills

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
  Change it only through `Battle.spend` and `Battle.set_kit`, which log `kit`
  (the `restore` effect is one way a move does).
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
