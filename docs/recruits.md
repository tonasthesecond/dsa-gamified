# Recruits, commands and skills (design)

Status: decided with the user on 2026-11-16. Built: step 1 of section 8 (commands as
Maps, `party()`, kits and skills, Mira, Pip and Wren with trials). Not built: the
other recruits (step 2). A read-only terminal was planned and then dropped.

## 1. Three kinds of question, by who owns them

Every question in a battle has exactly one owner. The owner decides where it
shows up, what it asks about and what a wrong answer costs.

| | **Crit** | **Rule** | **Skill** (move mechanic) |
|---|---|---|---|
| Owned by | a monster kind | a level | a recruit's signature move |
| Travels | with the monster, to every level it is in | nowhere: this level only | with the recruit, to every level they fight in |
| Asks about | the **target's body** (its list, array, tree) | the **whole field**: every body, every hp, turn order | the **recruit's own kit**: mana, rope, hive, the battle's history |
| Written as | `.crit(4)` | `.rule("median", 21.5)` | `.args(0, 3)`: the move's own input |
| Wrong answer | the bonus is lost; the move still lands | a gate bounces the move; a bonus is lost | the move **fizzles**: the turn is spent and nothing happens, with nothing worse |
| Teaches | know your enemy | know the place | know your tools |
| Colour / tag | red `CRIT` | gold `RULE` | blue `SKILL` |

A wrong answer costs more as you go right: a crit is free to try, a skill is
a bet. Malformed input is still an error, as today: an unknown move, an
unknown target, a move this unit doesn't have, args of the wrong type or
count. Well-formed but wrong skill input fizzles and is logged.

The colour and tag mean the same thing everywhere: the briefing sections
(ENEMIES, RULES, YOUR PARTY), hover popups, replay effects, and
the scenes that teach them.

## 2. Commands are Maps

`decide` returns a Map, from the first level on. The string form
(`"attack e1 | crit 4"`) is gone.

```json
{"move": "attack", "targets": ["e1"], "crit": 4, "rules": {"median": 21.5}, "args": [0, 3]}
```

- `move` is required. `targets`, `crit`, `rules` and `args` are optional and
  default to none.
- Rule answers sit under `rules`, keyed by the rule's id, so a level's rule
  can never clash with a command key.
- Answers are JSON values, judged as now: whole numbers match whether they
  arrive as 2 or 2.0; a wrong or missing answer is wrong, never an error.
- An unknown key is an error that names it (it's almost always a typo, like
  `"crti"`).

`Command`, in `dsagame.api`, builds that Map so code reads well. It **is** a
`Map<String, Object>` (it extends `HashMap`), so students can also build one
by hand or inspect it:

```java
return Command.use("attack").at("e1");
return Command.use("cleave").at("e1", "e2");
return Command.use("attack").at("e1").crit(4).rule("median", 21.5);
return Command.use("brew").args(0, 3);
return Command.use("pass");
```

Students now write `attack(enemies[0])` and `use("pull").args(2)` on `Player`
([runner.md](runner.md)); the Map and `Command` are what those build. The
interface underneath:

```java
public interface Strategy {
    /** What one of your units does now. */
    Map<String, Object> decide(Map<String, Object> state);

    /** Who fights this battle (up to 3 ids from scouting.get("roster")); null: the level's default party. */
    default List<String> party(Map<String, Object> scouting) { return null; }
}
```

- **Old drafts.** A saved draft whose `decide` returns `String` no longer
  compiles; it loads as it is, and Reset to starter replaces it.
- **What changes:** every starter, `tests/fixtures/*.java`, the server
  `examples/`, and `StudentController.parse`, which reads the Map. Its string
  parser goes. The event log keeps `action` as today, the command written out as
  text, so replays and fixtures read the same.

## 3. Recruits

A recruit is a character who fights. Each one is a `characters.json` entry
(name, portrait, colour, voice) and a `units/` entry (stats, moves, kit), plus
one in `recruits.json`:

```json
{"mira": {"unit": "mage", "trial": "trial_mira", "wage": 0, "pitch": "Mana is a number. Spend it, wait, spend it again."},
 "pip":  {"unit": "pathfinder", "trial": "trial_pip", "wage": 0, "pitch": "..."},
 "wren": {"unit": "archer", "trial": "trial_wren", "wage": 3, "pitch": "..."}}
```

- **They wait on the map** as NPCs near their chapter. Talking plays their
  scenes, and once their trial is open, offers it.
- **The trial** is a short level with `"recruits": "mira"`, and the recruit
  fights it **alone**: the purest test of the skill. Winning adds them to
  `Progress.roster` and plays `@ won trial_mira`.
- **The roster** starts as the knight and the cleric. Recruits never level up
  or change: same code, same level, same party, same battle.
- **Guides who join:** Pip (chapter 2) and Bea (chapter 3) join as recruits
  after their trials and stay guides on the map too. Ada stays a guide only:
  she teaches the basics and `party()`.
- **Battle ids** are character ids (`mira`, `pip`), so `heal("mira")`
  means the same thing in every level.

## 4. Choosing the party in code

`party(scouting)` runs once, before turn 1:

```json
{"level": "burrow", "slots": 3, "budget": null,
 "roster":  [{"id": "knight", "name": "Knight", "unit": "knight", "wage": 0, "hp": 34, "strength": 6, "magic": 0, "speed": 4,
              "moves": [...], "skill": null},
             {"id": "mira", "name": "Mira", "unit": "mage", "wage": 0, ..., "skill": {"id": "mana", "description": "..."}}],
 "enemies": [{"id": "e1", "name": "Worm", "hp": 20, ..., "body": {"kind": "linked_list"}, "crit": {"id": "middle", ...}}],
 "rules":   [...]}
```

- **Three slots, always.** A party is one to three ids from the roster. With
  `null` (no `party()`, or it returns null), the level's `default_party`
  fights, so a level always works before the student writes one.
- **Wages and a budget, from chapter 3 on.** From chapter 3, recruits have a
  `wage` and levels a `budget`, and the party's wages must fit within it.
  Choosing a party becomes a small optimisation: the best counters to these
  enemies, within the budget. Wages are fixed per recruit (knight, cleric, Mira
  and Pip 2, Wren 3); before chapter 3, `budget` is null, so they don't matter
  yet. The budget (6 in chapter 3) is set by the level, not earned.
- **An illegal party** (an id not on the roster, a duplicate, more than 3,
  over budget, or empty) loses the battle with an error naming the problem,
  like an illegal command.
- **Logged:** a `deploy` event at turn 0, before the `spawn`s, lists who was
  picked and why it was legal (wages / budget).
- **Calls:** `party` is one more round trip, on a `/party?instance=` endpoint
  next to `/decide`. Every campaign level keeps **`max_turns` 50** (trials and
  the Training Yard may be shorter). That makes the worst case 50 × 3 + 1 = 151
  calls, for a party that stalls until time runs out, or about 15–45 s of
  waiting on the web build (0.1–0.3 s a call). A winning run should still stay
  under ~30 calls, and the replaced cap in CLAUDE.md becomes `max_turns` ≤ 50.
- **`decide` state gains two fields:** `self.unit` (the kind, e.g. `"mage"`)
  and `self.kit` (section 5). Student code branches on `self.id`, and each
  starter has that `switch` already written.

## 5. Skills (move mechanics)

### 5.1 Data

- **A unit's kit:** a unit gets `kit`, its own resources, generated from
  `battle.rng` like a body. It's shown as `kit` on every unit view (yours and
  your allies'):

  ```json
  "kit": {"mana": 2, "maxMana": 6}
  "kit": {"rope": {"head": null, "nodes": {}}}
  "kit": {"hive": [3, 0, 7, 2]}
  ```

- **A move's skill:** a move gets `skill`, a `MoveSkill` resource (like
  `Problem`), and `args`, the types it takes (`index`, `int`, `id`). The skill
  reads the args and the user's kit, judges them, and returns
  `{ok, power, why}`. It never changes the battle itself; effects do that.
  `cost` is paid from the kit.

  ```json
  {"name": "Fireball", "args": [], "cost": {"mana": 3}, "skill": {"type": "mana"},
   "effects": [{"type": "damage", "stat": "magic", "percent": 220}]}
  ```

- **New `Battle` primitives:**
  - `Battle.spend(unit, key, amount)` and `Battle.set_kit(unit, key, value)`
    change a kit and log a `kit` event.
  - A failed skill logs a `fizzle` event with `why`.

  As now, only `Battle` changes the battle.
- **Turn only:** a fizzle spends the turn, logs why, and costs nothing else.
  It doesn't pay the cost or hurt anyone.

### 5.2 Catalogue

Chapter is where the recruit's trial is. Chapter 1's skills are plain
programming, so recruits arrive before any data structure does.

| Recruit | Skill | Kit | Command | Right → | Wrong → | Idea |
|---|---|---|---|---|---|---|
| **Mira**, mage (ch 1) | Mana | `mana`, `maxMana`, +1 each turn | `fireball` at e1, costs 3 | 220% magic | too little mana: fizzle | a variable that changes; `if` |
| **Tomo**, monk (ch 1) | Focus | `charge` 0–5 | `focus` +1; `release` at e1 | 2^charge damage, charge back to 0 | release at 0: fizzle | counters, powers of two |
| **Pip**, pathfinder (ch 2) | Rope | `rope`: a linked list of the enemies he has tagged | `tag` at e2 adds to the tail; `pull`, args k | hits the k-th tagged enemy from the head and cuts it out of the rope | k past the end: fizzle | walking and removing in a linked list |
| **Wren**, archer (ch 3) | Volley | – | `volley` at e3, e1, e2 (up to 4) | each arrow lands while the targets go up in hp | stops at the first target out of order | sorting with a key |
| **Bea**, beekeeper (ch 3) | Hive | `hive`: an array of bee counts | `release`, args i | sends `hive[i]` bees; best on the largest | an empty cell: fizzle | indexing, max scan |
| **Sol**, alchemist (ch 4) | Brew | `pouch` (array), `recipe` | `brew`, args i, j | `pouch[i] + pouch[j] == recipe`: heals the party | anything else: fizzle | two-sum with a hash map |
| **Echo**, bard (ch 4) | Encore | reads `history` | `encore`, args k | repeats the k-th last action, as Echo | k past the start: fizzle | indexing from the end; scan for the best |
| **Vex**, necromancer (ch 5) | Grave | `grave`: a stack of the fallen | `raise` | the top of the stack returns at half hp, on your side | an empty grave: fizzle | a stack: only the top |
| **Quill**, ranger (ch 5) | Quiver | `quiver`: a queue of arrow kinds | `shoot` at e1 fires the front; `skip` sends it to the back | the front arrow matching the target's weakness: triple damage | no fizzle; a mismatch is a normal hit | a queue: plan ahead |
| **Oak**, druid (ch 6) | Grove | `grove`: a binary tree of sprouts | `grow`, args `"LRL"` | heals by the sum along the path | a missing node: fizzle | tree paths, recursion |

### 5.3 How they combine

- **In one command:** `use("volley", "e3", "e1", "e2").crit(4).rule("median", 21.5)`.
  The skill is the move; the crit is judged on each target the volley
  reaches, and the rule on each, as now.
- **Levels can point the layers at each other.** Pecking Order's rule rewards
  lowest-hp-first, and Wren's volley rewards sorted order: one sort, used
  twice. A Worm's middle crit and Pip's rope are both linked lists, which
  makes a chapter-2 finale.
- **Choosing the party is the fourth question,** asked once per battle: which
  skills answer these crits and rules, within the budget?

## 6. Teaching it

- **Ada's first lesson** (Training Yard) teaches `attack("e1")`.
  `.crit` comes with the first crit monster, `.rule` with Pecking Order.
- **Trials** teach each skill: a scene for the first right and the first wrong
  use (`@ replay skill`, `? event right false`, as for crits now).
- **`party()`** is taught at Mira's recruitment ("you'll want me in the party;
  that's your `party` function"). The starters get the function from then on.
- **The briefing** gets YOUR PARTY: each roster member, their skill line in
  blue, and the budget once chapter 3 starts.
- **Illegal parties and fizzles** each get a tutorial scene the first time.

## 7. What changes where

| Part | Change |
|---|---|
| `server/api` | `Command`; `Strategy.decide` returns a Map; `party` default method |
| `server/runner`, service | serialise a returned Map (a `Command` included), `/party?instance=`; `e2e.sh` cases (a Map, a Command, an old String rejected, `party`) |
| `docs/runner.md` | commands as Maps, `party`, `scouting`, `self.unit`, `kit`, `args`, the skill table |
| `docs/events.md` | `deploy`, `kit`, `fizzle` |
| `resources/` | `MoveSkill` (+ `skills/*`), `Move.args`, `Move.skill`, `Move.cost`, `UnitDef.kit` (+ kit generators), `Level.budget`, `default_party`, `recruits` |
| `content/` | `recruits.json`; recruit units, moves and characters; trial levels; scenes; every starter rewritten to `Command` |
| `systems/battle/` | `Battle.spend`/`set_kit`, fizzles, a kit on `Combatant`, the party step before turn 1, `StudentController` reads Maps |
| `ResourceBuilder.TYPES` | `Skill`: `mana`, `rope`, `volley`, … |
| `Progress` | `roster` (v5); flag old String drafts |
| UI | YOUR PARTY in the briefing; kits on `UnitCard` (a mana bar, a rope list, a hive row); `fizzle` and `deploy` in the replay; CRIT/RULE/SKILL tags |
| Tests | per skill, right, wrong and missing in `smoke_battle`; party legal, illegal and default; trials won and lost; Command Maps in `smoke_submit`; fixtures re-recorded |

## 8. Build order

1. **Recruits.**
   - `Command` and Map commands, with the server change and every starter
     rewritten.
   - `party()`, `/party` and the `deploy` event.
   - The skill layer: kit, `MoveSkill`, `fizzle`.
   - Mira (mana), Pip (rope) and Wren (volley), each with a trial, scenes, a
     starter section and tests.

   Map commands come first because a skill's input is `.args(...)` on a
   Command; building skills on the old string would mean redoing them.
2. **The rest of the catalogue,** as chapters 4–6 are written: Tomo, Bea, Sol,
   Echo, Vex, Quill, Oak.

## 9. Decided, and still open

- **Decided:** `max_turns` stays 50 everywhere (section 4), and the default party stays
  knight + cleric. `party()` is first taught when Mira is recruited. Starters
  before that point don't have it; the default party fights.
- **Dropped:** the read-only terminal for browsing the state. Students see the
  state through their own `System.out.println` and the replay's hover popups.
