# Runner

The HTTP contract between the Godot client and the Java service, and what the
student's code sees. The service knows nothing about the game.

## Student code

```java
public interface Strategy {
    Map<String, Object> decide(Map<String, Object> state);
    default List<String> party(Map<String, Object> scouting) { return null; }
}
```

- `Submission` is public, in the default package, with a no-arg constructor.
  One is made per battle, so fields last for that battle only.
- `decide` returns a **command**, a Map, most easily built with
  `dsagame.api.Command` (which is a `LinkedHashMap`):

  | key | value | builder |
  |---|---|---|
  | `move` | the move id, required | `Command.use("attack")` |
  | `targets` | a list of unit ids | `.at("e1")`, `.at("e1", "e2")` |
  | `crit` | the answer to the target's crit | `.crit(4)` |
  | `rules` | rule id → answer | `.rule("median", 5.5)` |
  | `args` | the move's own input (skills) | `.args(0, 3)` |

  The service writes it as JSON without looking inside; the client checks it.
  A value that isn't a Map, List, String, number, Boolean or null (or a Map
  that contains itself) is a `bad_return` error. A key the client doesn't know
  is an error that names it.
- `party` picks who fights, once, before the first `decide`: up to three ids
  from `scouting.get("roster")`, or null for the level's own party. Without a
  `party` method the default returns null.
- The state is Maps, Lists, Strings, Numbers (whole → `Integer`/`Long`,
  else `Double`), Booleans and null, keys in the order sent. Reading a missing
  key throws, naming it; use `containsKey` for optional keys.

State sample (`server/tests/state.json` is a full one):

```json
{"turn": 1,
 "self":    {"id":"knight","name":"Knight","hp":34,"maxHp":34,"strength":6,"magic":0,"speed":4,"guard":0,
             "statuses":{},"intent":null,
             "moves":[{"id":"attack","name":"Attack","description":"Hit one enemy for 100% of your strength. A crit adds 50%.","target":"enemy","targets":1}, ...],
             "body":null,"crit":null,"unit":"knight","kit":null},
 "allies":  [ ...your side, self included... ],
 "enemies": [{"id":"e3","name":"Wraith","hp":11,"maxHp":11,"strength":2,"magic":3,"speed":7,
              "guard":0,"statuses":{"weaken":{"turns":1,"amount":40}},"intent":"drain cleric","moves":[ ... ],
              "body":null,"crit":null,"unit":"wraith","kit":null}, ...],
 "rules":   []}
```

Lists are fastest first. `intent` is the command that unit will send.
`target` is who a move may hit (`enemy`, `ally`, `self`), `targets` how many
ids it takes at most (0 for `self`). `guard` is damage absorbed before hp.
`statuses` maps each status on the unit to `{"turns", "amount"}` (`{}` for
none): `poison` (loses `amount` hp at each turn's start), `weaken` (its hits do
`amount` percent less) and `taunt` (the AIs aim their enemy moves at it);
`turns` is how many turn starts it has left. An enemy's `intent` already
follows its tactics and any taunt.

## Bodies, crits and rules

Some kinds of unit carry a data structure, their `body`, and a `crit`
question about it; every unit of that kind asks the same question. Units
without one have `"body": null, "crit": null`.

```json
"body": {"kind": "linked_list", "head": "n2",
         "nodes": {"n1": {"value": 7, "next": null},
                   "n2": {"value": 4, "next": "n3"},
                   "n3": {"value": 9, "next": "n1"}}},
"crit": {"id": "middle", "description": "The value of the middle node, ..."}
```

| `kind` | fields |
|---|---|
| `array` | `values`: distinct whole numbers |
| `sorted_array` | `values`: distinct whole numbers in increasing order; `target`: one of them |
| `linked_list` | `head` (a node id), `nodes`: id → `{value, next}`, `next` null at the tail; table order is not list order. An Ouroboros's tail may instead point back to an earlier node (a cycle), so no `next` is null |

| crit `id` | answer |
|---|---|
| `middle` | the middle node's value; with an even length, the second of the two middles |
| `min_index` | the index of the smallest value, from 0 |
| `target_index` | the index of `target` in the sorted `values`, from 0 |
| `cycle_start` | the id of the node the list loops back to (the first reached twice from `head`), or `null` when it ends: `crit n4`, `crit null` |

`rules` lists the level's own questions: `{"id", "description", "answer"}`,
where `answer` is false for a rule judged from the move alone (such as "hit the
enemy with the least hp").

**Answers** go in the command: the crit under `crit`, each rule's under its `id`
in `rules`. They are JSON values, judged as sent (2 and 2.0 are the same):

```java
Command.use("attack").at("e1").crit(4)
Command.use("attack").at("e1").crit(4).rule("median", 5.5)
Command.use("attack").at("e1").crit(List.of(1, 3, 4))
```

A right crit answer on a move aimed at an enemy runs the move's crit (for
`attack`, 50% more of your strength), and the target's body is generated anew.
A rule can bounce the move when its answer is wrong, or add to it when right;
its `description` says which. A wrong, missing or unreadable answer only misses
its reward: it is never an error.

## Kits and skills

A recruit's unit may have a **kit**, its own resources, in every view of it as
`kit` (null without one); `unit` is its kind. Its moves may take **args** after
the targets, `.args(0, 3)`, listed in the move's view as `"args": ["index"]`,
and may have a `cost` (`{"mana": 3}`) and a `skill` (`{"id", "description"}`).
Wrong args of the right kind, or too little to pay, **fizzle** the move: the
turn is spent and nothing happens, never an error. The wrong number or kind of
args is an error, like a bad target.

| kit `id` | fields | changes |
|---|---|---|
| `mana` | `mana`, `maxMana` | +1 at the start of each turn, up to `maxMana`; moves spend it |
| `rope` | `rope`: `{head, nodes: id → {target, next}}`, table in id order, `next` null at the tail | `tag` ties a knot at the tail; `pull` cuts one out |

| skill `id` | move | args | lands on | fizzles when |
|---|---|---|---|---|
| `tag` | `tag` | | its target, and ties a knot to it | the target is already on the rope |
| `pull` | `pull` | `index` k | whoever the k-th knot from the head is tied to (0 is the head) | k is past the end, or that enemy is down |
| `volley` | `volley` | | each target in order while its hp ≥ the one before | (partly) the first out of order stops it |

## Party

`party(scouting)` runs once, before the first `decide`, on levels that ask:

```json
{"level": "nest", "slots": 3, "budget": 6,
 "roster":  [{"id": "knight", "name": "Knight", "unit": "knight", "wage": 2, "hp": 34, "maxHp": 34,
              "strength": 6, "magic": 0, "speed": 4, "moves": [...], "kit": null, "skill": null}, ...],
 "enemies": [ ...as in decide's state, intent null... ],
 "rules":   [ ...as in decide's state... ]}
```

`budget` is null when there is none. Return up to `slots` distinct roster ids
whose `wage`s fit the budget, or null for the level's own party. Anything else
loses the battle with an error that says why.

## Endpoints

All `POST` with a plain-text body except `/health` (`GET`); always HTTP 200 with `status` and `message`.

| endpoint | body | answer |
|---|---|---|
| `/build` | `Submission.java`, ≤ 50,000 bytes | `build` |
| `/start?build=<id>&timeout_ms=<n>` | | `instance`, `console`, `error` |
| `/decide?instance=<id>` | state JSON, ≤ 1,000,000 bytes | `console`, `action`, `error` |
| `/party?instance=<id>` | scouting JSON, ≤ 1,000,000 bytes | `console`, `party`, `error` |
| `/close?build=<id>` | | |
| `/health` | | `builds`, `instances`, `max_instances`, `compiling`, `waiting` |

- `/build` compiles against `api/` and `runner/`, javac then TeaVM. A failure,
  or a `package` line, is `compile_error` with `Submission.java:N: error: ...`;
  Java the game lacks (`java.net`, `ProcessBuilder`) is a TeaVM problem,
  `Submission.java:N: Class ... was not found`. Two compile at once and a
  compile stops after 20 s (a `compile_error` that says so). The same source
  again comes from a cache.
- `/start` starts a node process and a fresh `Submission`, replacing the
  build's previous one. `timeout_ms` is per call, 1–10,000, default 1,000.
- `/close` deletes the build. Builds idle for 60 s are closed anyway.

| status | when |
|---|---|
| `ok` | the call worked; check `error` |
| `compile_error` | `/build` failed |
| `unknown_build` / `unknown_instance` | closed, expired, replaced, or never made |
| `busy` | `/build`: no compile slot freed up within 8 s; `/start`: every battle slot (`DSA_MAX_INSTANCES`) is in use. Try again in a few seconds (the client retries for ~15 s) |
| `bad_request` | bad `timeout_ms`, body too large, state not a JSON object |
| `runtime_error` | the service itself failed |

## Errors

The student's mistakes are `status: ok` with `error` = `{kind, message}`:

| kind | when | afterwards |
|---|---|---|
| `threw` | constructor, `decide` or `party` threw; adds `exception`, `in` | battle can go on |
| `bad_return` | returned something that isn't JSON-like, or contains itself | battle can go on |
| `returned_null` | `decide` returned null | battle can go on |
| `timeout` | took longer than `timeout_ms` | process killed |
| `output_limit` | printed over 2,000,000 chars this battle | process gone |
| `crashed` | node died | process gone |

`console` is what was printed during the call, cut at 4,000 chars.

## Notes

- node loads the program once per battle and calls `main` per request, so the
  static `Submission` in `Runner` lives for the battle. Replies are prefixed
  with a per-call nonce the student never sees, so printing a fake one does
  nothing.
- ~190 ms to start a battle, ~2 ms per `/decide` from Godot.
- Student code runs in node inside bwrap (no network, read-only files, and
  per-battle memory and process limits with `DSA_CGROUP=delegate`;
  ARCHITECTURE.md 4.2). Not solved: the client is trusted with the result.
