---
name: new-level
description: Add a campaign level (and any new monster, body, crit question or level rule it needs) to the DSA RPG Godot client, with tests and fixtures. Use when asked to add, design or build a level, a monster, a crit question, a data structure body, or a level rule.
---

# New level

A level teaches **one** data-structure idea: the student should be able to
clear it only by using that idea. Ideas live in `IDEAS.md`; the campaign plan
is `ARCHITECTURE.md` section 6. Everything here is client work; never touch
`server/`, `battle.gd`, `replay_system.gd`, `battle_screen.gd` or
`code_panel.gd`.

## 1. Decide the idea and the win condition

Write down, before any file:
- the idea (e.g. "fast/slow pointers"),
- what a naive student does: it either **loses** (turn limit, a rule that
  bounces moves, as in `gatehouse`) or wins **in clearly more turns** (as in
  `burrow`, `nest`, `pecking_order`),
- what the idea-using student does and why it wins, or wins faster.

If you can't state both, the level doesn't teach anything yet.

## 2. New structure or question? (skip if reusing)

- Body: `client/resources/bodies/<kind>_body.gd`, `class_name <Kind>Body`,
  extends `Body`; `generate(rng)` returns JSON-like data and draws **only**
  from the `rng` given; `values(body)` lists what it holds. Add a row to the
  `kind` table in `docs/runner.md`. A new shape also needs a field on `Unit`
  (`server/api/`), the one case where a level touches `server/`.
- Question: `client/resources/problems/<id>_problem.gd`, extends `Problem`;
  implement `expected(battle, user, target)` (or `is_correct` with
  `takes_answer() == false` when judged from the move alone). Register it in
  `ResourceBuilder.TYPES` under `"Problem"` and add an entry to
  `client/content/problems.json`: `"<id>": {"type": ..., "description": ...}`, the description precise enough to
  answer from (ties, empty cases, 0- or 1-based). Add a row to the crit table
  in `docs/runner.md`.
- One `##` line per class and public function. No nodes, no `await`, no
  `randi()`.

## 3. Monster (if new)

`client/content/units/<id>.json`: `name`, `stats`, `moves` (ids)
(the AI uses the first), and `body` + `crit` for a question monster.
Balance by stats, never by raw numbers in moves.

A question monster also gets a Codex page: `client/content/codex/units/<id>.txt`
with a `## How to ...` worked example (the idea, a short Java snippet), and the
stage that first fields it lists it in `"introduces"` in `campaign.json`, so the
briefing marks it NEW with a link to its page the first time that level opens. A new body kind gets a line in
`CodexPages.BODY_KINDS`.

## 4. The level

`client/content/levels/<id>.json` (keys are the `Level` properties; see docs/content.md and docs/content-guide.md):
- `title` "N. Name" and a `briefing`: the goal, what is new, an example
  command with its answer (`` `attack(enemies[0]).crit(4)` ``, in backticks so the briefing shows it as code).
- `starter_code` = `starters/<id>.java` (in `client/content/starters/`): the Goblin Camp code plus
  this level's wiring, with the idea left as **one `EDIT HERE` method** whose
  placeholder returns a wrong-but-legal answer. It must compile and play as
  given (`smoke_submit` checks), and filling only the TODO must win, or win
  faster.
- `rng_seed`, `max_turns`, `shared_moves` = `["pass", "block"]`.
  Budget the student's calls (one per student unit per turn): a winning run
  under ~30, and `max_turns` × student units ≤ 100 (each is a network round
  trip in production).
- `sides`: side 0 the student's (`StudentController`), then enemies
  (`TelegraphController` or a custom one).
- `rules`: `LevelRule`s; a gate uses `BounceEffect` in `when_wrong`, a bonus
  a `DamageEffect` in `when_right`.
- `"pick_party": true` for a campaign level (the student's `party()` may swap in
  recruits); `"budget"` from chapter 3 on. Test the level with the default party.

Then a stage in `client/content/campaign.json`: `level`, `chapter`
(a `Chapter` there; add one for a new chapter), `position` on the map, and the
levels it `requires`. The map draws a node at `position` and a path from each
requirement, so place it so the path points a clear direction (the hero takes
the path within ~60° of the key pressed) and inside its chapter's region
(`smoke_world` fails if regions overlap). Title it `<chapter>-<n> Name`.

## 5. Tests

In `client/tests/smoke_battle.gd`:
- extend `_campaign_student` so `"lowest"` (every idea) answers this level,
  then in `_campaign` either add the id to the "wins in fewer turns" loop, or
  add explicit checks like gatehouse's: `"naive"` → `won == false`,
  `"lowest"` → `won == true`.
- for a new question: a right, a wrong and a missing answer in `_crits` (or
  `_level_rules`); a wrong answer must never be an error.

Run:

```bash
G=~/applications/godot/godot
$G --headless --path client res://tests/smoke_battle.tscn
$G --headless --path client res://tests/smoke_progress.tscn
$G --headless --path client res://tests/smoke_world.tscn
```

Add a short solution as `demo/<id>.java` (`smoke_submit` checks that it wins).
If the level should play through the real pipeline, add its winning Java to
`client/tests/fixtures/campaign.java`, start the server and re-record:

```bash
export JAVA_HOME=~/.local/jdk-17 PATH=~/.local/jdk-17/bin:$PATH
(cd server && ./gradlew run) &
$G --headless --path client res://tests/smoke_submit.tscn -- --record
$G --headless --path client res://tests/smoke_battle.tscn
$G --headless --path client res://tests/smoke_game.tscn
```

`smoke_battle` must pass after re-recording: it proves the offline battle
equals the recorded one.

## 6. Done means

- [ ] naive loses or is clearly slower, idea wins, checked in `smoke_battle`
- [ ] same seed gives the same battle (no randomness outside `battle.rng`)
- [ ] winning run under ~30 student calls; `max_turns` × student units ≤ 100
- [ ] briefing states the goal and rules and shows one example command; no text (briefing, starter, hints, Codex) gives the plan or algorithm (`docs/story.md`, standard 6)
- [ ] starter compiles and plays; filling only its TODO wins or wins faster
- [ ] `docs/runner.md` rows for any new body kind or crit id
- [ ] a new monster: `codex/units/<id>.txt`, `introduces` on its first stage; `smoke_codex` passes
- [ ] stage in `campaign.json` with chapter and position, readable on the map; fixtures re-recorded if the pipeline covers it
- [ ] scenes in the chapter's `content/story/*.dlg`: `open` (what's new, `-> briefing`/`-> editor`), a first look at the new body (`@ replay intent`, `-> body:e1`), `won`, and a hint on `lost` after `losses >= 2`; a new crit question or rule also gets its first right/wrong answer (`@ replay answer`); `smoke_content` passes
- [ ] all smoke tests green; report any that you could not run
