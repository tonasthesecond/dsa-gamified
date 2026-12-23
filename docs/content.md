# Content files

Part of the development guide ([DEVELOPMENT.md](../DEVELOPMENT.md)); this is
the old section 3.4 (story files, the Codex, who's who). For a one-page
author's walkthrough see [content-guide.md](content-guide.md); for what the
battle does with the data see [battle.md](battle.md).

## 3.4 Content files

Everything the game is made of, but not how it works, is a plain file under
`client/content/`. The `Content` autoload reads them all at start, builds the
same Resources the battle has always used, and checks them against each other.
Code keeps only the mechanics (effects, AIs, body kinds, questions, kits,
skills), which the files name by type.

```
content/
  campaign.json      chapters (id, title, idea, color), stages (level, chapter, position, requires, introduces), npcs (near, position, place), start (where a new player stands)
  characters.json    who speaks: name, look (a sprite), color, about (notes for writers)
  recruits.json      who can fight: unit, starts or trial, wage, skill line
  problems.json      crit and rule questions by id: {"type": ..., "description": ...}
  levels/<id>.json   moves/<id>.json   units/<id>.json
  starters/<id>.java the editor's starting code per level
  story/*.dlg        every scene: chapter arrivals, npcs, tutorials, reactions
  codex/index.json   which level unlocks each Codex page and move
  codex/*.txt        the Codex's written pages; codex/units/<unit>.txt adds to a monster's page
  art/palette.txt    the shared sprite colours
  art/units/*.txt    art/icons/*.txt
```

**Overriding.** Files are searched in *roots*, later ones winning file by file:
`res://content` (shipped), then `user://content` if it exists, then
`-- --content <dir>` on the command line. Drop a changed `levels/camp.json`
into `user://content/levels/` and only that level changes; add a
`story/extra.dlg` and its scenes join the rest. In a debug build **Ctrl+R**
reloads every file, and the map rebuilds.

**JSON fields** are the Resource's exported properties, by name. Enums by name
(`"target": "ally"`, `"stat": "magic"`, `"aim": "weakest"`), colours as
`"#rrggbb"`, positions as `[x, y]`. A move, unit or problem is named by its id;
an effect, controller, body, kit or skill is `{"type": <name>, ...its fields}`,
or just the name when it has none (`"controller": "tactics"`). The names are
`ResourceBuilder.TYPES`: a new mechanic is a class plus one line there.

**Mistakes never crash.** Each becomes a message naming the file and the place
(`units/worm.json: moves[1]: no Move "atack"`, `story/lists.dlg:12: ...`),
pushed as a warning, listed on the title screen in debug builds, and failed by
`smoke_content` and `smoke_world`. The broken file is left out; the rest loads.

### Story files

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
=> trial_mira                 or: afterwards, start that level (on the map: a recruit's trial)
```

**When a scene plays** (`@ <trigger> <id or *>`):

| trigger | when | where |
|---|---|---|
| `enter <chapter>` | the hero arrives at a stop in that chapter | map |
| `talk <npc>` | interact on the npc | map |
| `before <level>` | interact on the level, before its battle opens | map |
| `open <level>` | its battle screen opens | battle |
| `replay <event type>` | the replay reaches such an event (`intent`, `answer`, `heal`, `status`, `body`, `blocked`...; `docs/events.md`), pausing until the scene ends | battle |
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
| `recruited <id>` | that recruit has joined (won their trial) |
| `level <id>` | the moment is about that level (`replay`, `won`, `lost`, a stop on the map) |
| `outcome <x>` | the battle ended `won`, `lost`, `out_of_turns`, `error` (an exception) or `compile_error` |
| `losses`, `wins`, `turns` `<op> <n>` | this level's losses or wins in this save, or this battle's turns; op is `< <= == != >= >` |
| `event <field> [value]` | the replay event has that field (equal to value, written as in the log: `true`, `null`, `4`, `drain`) |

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

### The Codex

The `Codex` autoload (F1, or the Codex button on the title, the map and the
battle header) pauses the game and shows a reference. Pages come from
`CodexPages` (`systems/codex_pages.gd`). They are written for someone who has
never used documentation: one idea a page, plain words, full programs. Groups:

- **Start here**, **How fights work**, **Example programs**: the written pages,
  `content/codex/<id>.txt`. `codex/index.json` gives each its group, its order
  and the levels that `unlock` it (opening any one of them does); a file it
  doesn't list goes under "More", always open. An example program solves a
  *neighbour* of the level's problem, so the level's
  answer is never printed. Pages state facts only: no coaching, no comments on the example. `smoke_submit` compiles and plays every one.
- **Moves everyone has**, **Knight's moves**, **Cleric's moves**...: one page a
  move, grouped by the recruit whose move it is. `index.json`'s `moves` says
  when each unlocks; a move it leaves out comes with its recruit's trial.
- **Monsters**: one per monster met, built from its unit file: numbers, moves,
  how it picks one (its `tactics`, in words), its body with an example drawn
  from a fixed seed, its crit with that example's real answer, then
  `content/codex/units/<unit>.txt` (where to start).

A page not read yet has a dot, and the Codex buttons count them. The briefing's
"Help for this level" links the pages that level unlocks. A code block with a
whole `Submission` class gets a "Put this code in my editor" link (Ctrl+Z undoes it).

The search box above the list keeps only the pages whose title or text holds
what is typed (any case); Enter opens the first match.

**Markup** of the written pages (and `codex/units/*.txt`): the first line
`# Title` is the title; the rest is `## heading`, `- item`, `**bold**`,
`` `code` ``, ``` blocks (each ends in a Copy link that puts the block on
the clipboard), and **links** `{{page id|text}}`, which show `text` and open
that page when clicked: `move:<move id>` (`{{move:heal|Heal}}`), `unit:<unit id>`
(`{{unit:worm|the Worm}}`, a page only once the Worm is met), or a written
page's id (`{{state|The state}}`). `#anchor` after the id scrolls to a heading,
lower case with `_` between words (`{{state#one_fighter|...}}`). Square
brackets stay text, so Java's `int[]` needs nothing.

Opening a level meets every enemy kind in it (`Progress.has_met`, a `met:<unit>`
flag). A stage's `"introduces": ["worm"]` opens that monster's page the first
time, after the level's opening scenes. A new monster: write its
`codex/units/<id>.txt` and add it to its first stage's `introduces`.

### Who's who

The characters' voices are in `characters.json`'s `about` fields. In short:
**you** are the commander, never on screen; the **knight** does exactly what
he's told and reports it plainly; the **cleric** is the sharp one, dry and
brief; **Ada** (chapter 1) runs the camp and wants the gate open;
**Pip** (chapter 2) surveys the tunnels and fears the Ouroboros; **Bea** (chapter
3) counts from zero; the **Warden** is the Gatehouse, all capitals, only the
toll; **Mira** and **Wren** are recruits (mana like money in a purse; arrows in
order). Write tutorials as things these people would say, and let the party
react to what the code made them do.

Keep the story true to the numbers. The AIs aim at the first opponent in turn
order unless a tactic says `weakest` or someone taunts, and the cleric (speed
6) moves before the knight (4), so at Wraith Ford the wraiths drain the
**cleric**, not the knight, until the knight taunts. When a scene says who
gets hit, check it against the level's recorded fixture
(`tests/fixtures/<level>.json`) or a scripted run.
