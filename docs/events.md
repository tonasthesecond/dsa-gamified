# Events

The battle log `Battle` writes and `ReplaySystem` replays, inside the envelope
`BattleRunner` emits:

```json
{"status": "ok", "message": "", "console": "...",
 "decisions": [{"turn": 1, "unit": "h1", "command": {"move": "attack", "targets": ["e1"]}, "console": "..."}],
 "result": {"won": true, "reason": "All enemies defeated", "error": "", "events": [...]}}
```

`decisions` is one entry per `decide()` call, in order: the turn, the unit it
decided for, the command it returned (null if it threw) and what it printed.
Every student `action` event has the entry with the same `turn` and `unit`.

`status` is `ok`, `compile_error`, `bad_request` or `runtime_error`; `result`
is null unless `ok`. When `error` is set, `reason` repeats it.

Every event has `turn` (0 for deploys and spawns) and `type`. `unit` and `target` are
unit ids from `spawn`. `move` names the move an event came from.

| type | fields | ReplaySystem signal |
|---|---|---|
| `deploy` | `party` (ids), `picked` (false: the level's own), `wages`, `budget?` | none (`stepped`) |
| `spawn` | `unit`, `name`, `team`, `hp`, `maxHp`, `body?`, `kit?` | `spawned` |
| `intent` | `unit`, `action`, `target?`, `targets?`, `move` | `intent` |
| `action` | `unit`, `action`, `target?`, `targets?`, `args?`, `move` | `action` |
| `damage` | `unit`, `amount`, `hp`, `absorbed?`, `status?`, `move` | `effect_applied` |
| `heal` | `unit`, `amount`, `hp`, `move` | `effect_applied` |
| `guard` | `unit`, `amount`, `move` | `effect_applied` |
| `status` | `unit`, `status`, `turns` (left; 0 when it is gone), `amount`, `move` | `effect_applied` |
| `blocked` | `unit`, `reason`, `move` | `effect_applied` |
| `body` | `unit`, `body`, `move` | `effect_applied` |
| `answer` | `unit`, `question`, `problem`, `right`, `sent`, `expected`, `at?`, `move` | `effect_applied` |
| `kit` | `unit`, `kit` (the whole kit after the change), `move?` (none at a turn's start) | `effect_applied` |
| `fizzle` | `unit` (the user), `why`, `partial?` (it landed on fewer targets), `move` | `effect_applied` |
| `death` | `unit` | `died` |
| `end` | `won`, `reason` | `ended` |
| new type with `move` | | `effect_applied` |
| new type without `move` | | `unknown_event` |

- `action` = `move` = the move id. A `self` move has no `target`; a
  multi-target move has `target` = the first and `targets` = all, in order.
- `hp` is after the change. `amount` on `damage` is what got past the guard,
  `absorbed` what the guard took (only when > 0).
- `status` is `poison` (`amount` hp lost at each turn's start), `weaken` (its
  hits do `amount` percent less) or `taunt` (the AIs aim their enemy moves at
  it). It is logged when a move puts it on (replacing one of the same status),
  at each turn's start with a turn less, and with `turns` 0 when it runs out or
  a move (`cleanse`) takes it off. `move` is always the move that put it on,
  except for a taking-off move, which names itself. A turn's start is
  poison's `damage` (with `status`), then the `status`; a unit poisoned to 0
  dies there, before any intent.
- `body` is the unit's data structure, the same JSON the student sees in the
  state: on `spawn` only for a unit with one, and as a `body` event each time
  a crit re-rolls it (after the crit's own events, from the same `move`).
- `answer` is how one answer about a move on `unit` (the target) was judged:
  `question` is `crit` or the rule's id, `problem` the Problem's id, `sent`
  what the student sent (null when nothing was), `expected` a right answer
  (null when there is none to give), and `at` the right answer's position in
  the target's body, in the body's own order (list order for a linked list),
  only when the answer is one place in it. `right` is about the answer, not
  the reward: a bounced move still logs its right crit. A crit's answer is
  logged only when one was sent to a move that can crit that target; every
  rule judging the player's move is logged. Each comes just before what it
  causes: a wrong rule before its `blocked`, the crit after the move's own
  events and before the crit's, a right rule before its bonus.
- A crit or a level rule's bonus is one more `damage` (or other) event with the
  same `move`; a rule that bounces a move is a `blocked` with its reason.
- Fields are only ever added, never renamed or removed.
