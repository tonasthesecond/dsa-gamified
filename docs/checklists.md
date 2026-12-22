# Checklists

Part of the development guide ([DEVELOPMENT.md](../DEVELOPMENT.md)); this is
the old section 6. Section numbers (2.x, 3.x) point into
[battle.md](battle.md), [client.md](client.md) and [content.md](content.md).
The same steps with examples, for authors: [content-guide.md](content-guide.md).

**New move (existing effects)**
1. `client/content/moves/<id>.json`; say the numbers in its `description`.
2. Add its id to a unit's `moves` (and its `tactics`, if an AI should use it).
3. Its icon: `content/art/icons/<id>.txt`, 8×8 (`smoke_battle_display` fails without one).

**New move with a new mechanic**
Same, plus `client/resources/effects/<name>_effect.gd`, registered in
`ResourceBuilder.TYPES`. If it can't be built from the primitives
(`deal_damage` / `heal` / `block` / `guard` / `add_status` / `remove_status` /
`spend` / `set_kit`), it needs a new primitive and event (2.9), a row in
`docs/events.md`, and a branch in BattleDisplay.

**New status**
1. A constant on `Battle` (and in `Battle.HARMFUL` if `cleanse` should take it off).
2. A `StatusEffect` subclass in `resources/effects/`, registered under `"Effect"`.
3. Where it takes effect: `_tick_statuses`, `Combatant`, or `Battle.aim` (2.9).
4. Its icon `content/art/icons/<status>.txt`, a line in `docs/events.md` and
   `docs/runner.md` and `content/codex/state.txt`, a case in `smoke_battle.gd`'s `_statuses`.

**New kind of unit**
1. `client/content/units/<id>.json`, and its sprite `content/art/units/<name>.txt` (3.3).
2. For an enemy, its `tactics` and a `"tactics"` controller on its side (2.7).
3. Put it in a level's side.

**New level**
1. `client/content/levels/<id>.json`, with `starter_code` set to
   `starters/<id>.java`: code that compiles and plays as given, with
   the level's idea left as one TODO function (`smoke_submit` builds it).
2. A stage in `content/campaign.json`: its `chapter`, its `position` on
   the map, and the levels it `requires` (each is also a path; `smoke_world`
   checks the map).
3. A title like `2-2 Ouroboros Pit`: chapter, then its place in the chapter.
4. A winning and a losing GDScript student in `tests/smoke_battle.gd`
   (`_campaign` for campaign levels), and a fixture case in `smoke_submit.gd`.
5. Its scenes in the chapter's `story/*.dlg`: at least `open` (what's new,
   pointing at the briefing or editor), a first look at what's new on the
   stage (`replay intent`), a `won` and a `lost` hint after a few losses.
   Check who the enemies really aim at (turn order, tactics) before writing it.
6. Step by step: the `new-level` skill (`.claude/skills/new-level/SKILL.md`).

**New monster with a question**
1. `client/content/units/<id>.json` with a `body` and a `crit` problem id.
2. If the structure or question is new: a `Body` or `Problem` subclass (2.11)
   and a row in `docs/runner.md`.
3. A test level, and a right, a wrong and no answer in `tests/smoke_battle.gd`'s `_crits`.
4. Its Codex page: `content/codex/units/<id>.txt`, and `introduces` on its first stage.

**New level rule**
1. An entry in the level's `rules`: `id`, `problem`, `when_wrong` or `when_right`.
2. A check in `tests/smoke_battle.gd`'s `_level_rules`.

**New AI**
1. Usually none: write `tactics` on the units (2.7).
2. Otherwise `client/resources/controllers/<name>_controller.gd`: a Controller
   subclass, registered in `ResourceBuilder.TYPES` under `"Controller"`.
3. Pick it as a side's controller in a level.

**New chapter**
1. An entry in `campaign.json`'s `chapters` (`id`, `title`, `idea`, `color`).
2. A pattern branch in `ChapterBackdrop.paint_pattern` and props in
   `MapProps.KINDS` (3.1); without them it gets a plain gradient and grass.
3. An `@ enter <chapter>` scene and an npc.

**Nothing in these lists touches** `replay_system.gd`, `battle_screen.gd`,
`code_panel.gd`, `content.gd` or anything in `server/`, and only a new status
or primitive touches `battle.gd`. If you find you need to, stop and rethink.
