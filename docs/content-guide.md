# Content guide

One page for writing game content: moves, statuses, enemies, sprites, levels,
dialogue and Codex pages. Everything here is a plain file under
`client/content/`; no code. The full references are
[content.md](content.md) (formats, story, Codex) and [battle.md](battle.md)
(what the battle does with it).

**Loop:** edit a file, press **Ctrl+R** in a debug build (everything reloads),
and look at the title screen: any mistake is listed there with its file and
line, and that one file is left out. Before you finish, run
`smoke_content`, `smoke_world`, `smoke_codex`, `smoke_battle_display` and
`smoke_battle` ([testing.md](testing.md)).

To try a change without touching the shipped files, put the changed file in
`user://content/<same path>` or pass `-- --content <dir>`; later roots win file
by file.

## A move

`content/moves/<id>.json`. The file name is the id students type
(`use("sting", enemies[0])`) and the `move` on every event; never rename it.

```json
{
  "name": "Sting",
  "description": "Hit one enemy for 50% of your strength and poison it: it loses 100% of your strength at the start of each of the next 3 turns.",
  "effects": [{"type": "damage", "percent": 50}, {"type": "poison", "percent": 100, "turns": 3}]
}
```

| field | meaning (default) |
|---|---|
| `name`, `description` | shown in the Codex and the state; the description is the only rules text students read, so give the percentages |
| `target` | `"enemy"` (default), `"ally"` (an ally or yourself) or `"self"` (no id) |
| `max_targets` | how many ids the command may name (1); effects run once per target |
| `effects` | run in order per target |
| `crit_effects` | run after `effects` on a right crit; leave out and the move never crits |
| `cost`, `args`, `skill` | for recruits' kits and skills ([battle.md](battle.md) 2.12) |

**Effects** (`"type"` is a key of `ResourceBuilder.TYPES["Effect"]`). Numbers
are always a `percent` of a stat of the **user** (`"hp"`, `"strength"`,
`"magic"`, `"speed"`), rounded down; there are no raw numbers.

| type | fields (default) | does |
|---|---|---|
| `damage` | `stat` (strength), `percent` (100) | hurts the target, less the user's weaken; through its guard |
| `heal` | `stat` (magic), `percent` (100), `on_user` (false), `from_context` ("") | heals; `from_context: "damage"` takes `percent` of what this move's damage landed (`drain`) |
| `guard` | `stat` (strength), `percent` (100) | absorbs that much damage until the target's next action (`block`, `fade`) |
| `poison` | `stat` (strength), `percent` (100, at least 1 hp), `turns` (2) | status: loses that much at each turn start |
| `weaken` | `percent` (30), `turns` (2) | status: its hits do that percent less |
| `taunt` | `turns` (2) | status: the AIs aim their enemy moves at it |
| `cleanse` | | takes poison and weaken off the target |
| `restore` | `key` ("mana"), `amount` (2) | gives back kit resource, up to its `max…` |
| `bounce` | `why` | always bounces the move, logged as `blocked` (for level rules) |
| `immunity` | | the base for code-defined bounces; not useful on its own |

Then: add the id to a unit's `moves`, and draw its icon (below). Shared moves
every unit has are a level's `shared_moves` (`pass`, `block`).

## A status on a move

Statuses are poison, weaken and taunt; a move puts one on with the effect of
the same name, and `cleanse` takes the harmful ones off. Only one of each per
unit: putting it on again replaces it.

`turns` counts **turn starts**: `2` is the rest of this turn and all of the
next; `3` is this turn and the next two. Poison hurts at each of those turn
starts (so `"turns": 3` ticks at the next 3 turn starts). Say it the same way in
the description: "for 2 turns (this one and the next)".

```json
{"name": "Goo", "description": "Gum up one enemy: its hits do 30% less for 2 turns (this one and the next).",
 "effects": [{"type": "weaken", "percent": 30, "turns": 2}]}
```

A taunt goes on the user with a `self` move (`taunt`: `{"type": "taunt",
"turns": 3}` then a `guard`). Students check one with
`unit.has("poison")` and see it in the replay as icons
on the unit's card. A brand-new *kind* of status is code ([checklists.md](checklists.md)).

## An enemy with tactics

`content/units/<id>.json`, plus `"controller": "tactics"` on its side in the
level. Each turn the unit telegraphs the **first tactic that holds**, then does
it; with none holding it uses its first move at the first opponent.

```json
{
  "name": "Wraith",
  "stats": {"hp": 10, "strength": 2, "magic": 3, "speed": 7},
  "moves": ["drain", "fade"],
  "tactics": [
    {"move": "fade", "hp_under": 50, "every": 2},
    {"move": "drain"}
  ]
}
```

| tactic field | meaning (default) |
|---|---|
| `move` | a move id from the unit's `moves` (or the level's `shared_moves`) |
| `aim` | for an enemy move: `"first"` (default), the first opponent in **turn order** (fastest first), or `"weakest"`, least hp. A taunting opponent always comes first. Ally moves go to the ally with the least hp, self moves to itself |
| `every` | only on turns that are a multiple of it: `3` = turns 3, 6, 9 (1) |
| `hp_under` | only while hp is under this percent of max (0 = any hp) |

So put the special cases first and a plain fallback (`{"move": "attack"}`)
last. The Codex writes the tactics out on the monster's page.

Mind who "first" is: the cleric (speed 6) moves before the knight (4), so a
plain `"first"` enemy goes for the cleric, as the wraiths at Wraith Ford do.

`stats`: `hp`, `strength`, `magic`, `speed` (each 0 when left out, hp 1).
`name` is shown to students and keys the sprite. For a monster with a
question, add `body` and `crit` ([battle.md](battle.md) 2.11).

## A unit sprite or icon

A text file: `content/art/units/<name>.txt` (the unit's `name` in lower case,
16×16) or `content/art/icons/<move or status id>.txt` (8×8).

- `.` is empty; `#` is white ink, which takes the tint the game gives the unit
  (its side's colour).
- Any other character is a colour from `content/art/palette.txt`, one
  `<char>=#rrggbb` per line (`k` outline, `d` dark grey, `g` steel, `r` red,
  `o` orange, `y` gold, `n` brown, `t` tan, `s` skin, `e` dark green,
  `l` light green, `b` blue, `c` cyan, `p` purple, `v` lavender, `m` pink).
- A sprite may add or override colours for itself with the same lines above
  its grid, such as `z=#ff00ff`.
- A sprite with colours of its own is tinted only faintly, so its colours show.

```
.....vvvvvv.....
....vvvvvvvv....
...vvkcvvkcvv...      (top of the wraith: lavender body, outlined cyan eyes)
```

Preview everything with `python3 art/render.py content/art out.png` from
`client/`. `smoke_battle_display` fails while a unit or move lacks art of the
right size.

## A level

`content/levels/<id>.json`, a starter `content/starters/<id>.java`, and a
stage in `content/campaign.json`.

```json
{
  "title": "1-3 Wraith Ford",
  "briefing": "Three wraiths guard the ford... `heal(\"knight\")`...",
  "starter_code": "starters/ford.java",
  "rng_seed": 107,
  "max_turns": 20,
  "shared_moves": ["pass", "block"],
  "sides": [
    {"team": "hero", "controller": "student",
     "units": [{"id": "knight", "unit": "knight"}, {"id": "cleric", "unit": "cleric"}]},
    {"team": "enemy", "controller": "tactics",
     "units": [{"id": "e1", "unit": "wraith", "bonus_max_hp": 8}]}
  ]
}
```

- The briefing gives the goal, the rules and the API, never the plan or the algorithm ([story.md](story.md), standard 6).
- In the briefing, `` `backticks` `` and `"quoted"` words show as code.
- Same code + same level = same battle: all randomness comes from `rng_seed`.
- Keep a winning run under ~30 `decide` calls (turns × student units) and
  `max_turns` ≤ 50.
- Optional: `rules` (level questions), `pick_party` / `budget` (the student
  picks the party), `recruits` (a trial).
- The starter compiles and plays as given, with the level's idea left as one
  `EDIT HERE` method. Keep it flat and short: `decide()` first, a blank line
  between steps, one-line comments.
- The stage: `{"level": "ford", "chapter": "basics", "position": [0, 0],
  "requires": ["camp"], "introduces": []}`; each `requires` is also a path on
  the map, and `introduces` opens a new monster's Codex page.
- Tests: a winning and a losing scripted student in `tests/smoke_battle.gd`.
  The `new-level` skill walks through all of it.

## A dialogue scene

In `content/story/*.dlg` (files are read in name order; `tutorials.dlg` last).

```
=== ford.first_look
@ replay intent
? level ford
? once
-> enemies
Ada: Follow their intents. They're all aimed at the cleric.
-> knight
Knight: I can taunt. For two turns they'd have to aim at me.
```

- `=== id` starts a scene; `@ trigger id` says when (`enter`, `talk`,
  `before`, `open`, `replay <event type>`, `won`, `lost`; `*` for any).
- `? condition` lines must all hold: `once`, `cleared`, `seen`, `recruited`,
  `level`, `outcome`, `losses`/`wins`/`turns <op> n`, `event <field> [value]`;
  `not` negates.
- `Speaker: text` (a character's name or id), or plain narration;
  `{turns}`, `{best}`, `{wins}`, `{losses}` are filled in.
- `-> target` lights a part of the screen (`editor`, `briefing`, `enemies`, a
  unit id, `body:e1`, `target`...; `-> none` stops).
- `>> scene` chains on; `=> level` starts a level from the map.
- The first scene that holds plays, so specific scenes go above general ones.
- Voices are in `characters.json`'s `about`. Check facts against a real run
  (who is hit, how many turns) before writing them; the fixtures in
  `client/tests/fixtures/<level>.json` are a record of one.

## A Codex page

A written page is `content/codex/<id>.txt` (list it in `codex/index.json` with its group and the levels that unlock it); a
monster's worked example is `content/codex/units/<unit id>.txt`, added under
the generated part of its page. Move pages and monster numbers are generated
from the JSON; don't write them.

~~~
# The state

## Statuses
- `poison` loses `amount` hp at each turn's start.
- **Cleanse** it with {{move:cleanse|Cleanse}}.

```
if (ally.has("poison")) {
    return use("cleanse", ally);
}
```
~~~

- First line `# Title`; then `## heading`, `- item`, `**bold**`, `` `code` ``,
  and ``` blocks. Square brackets are plain text.
- **Links**: `{{page id|text}}` shows `text` and opens the page when clicked.
  Page ids that can be linked are `move:<move id>` and `unit:<unit id>` (a
  monster page exists only once that monster is met; clicking a link to a page
  that isn't there does nothing). Written pages such as `state` have no prefix
  and can't be linked.
- A new monster's page opens itself the first time its level opens if the
  stage lists it in `introduces`.
- An example program shows a technique on a **different** problem from the level that unlocks it, so pasting it
  or changing one word never solves the level. State facts only: no coaching, no comments on the example or
  the player's choices.
- The Codex's search box finds a page by any word in its title or text.
