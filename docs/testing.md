# Testing

Part of the development guide ([DEVELOPMENT.md](../DEVELOPMENT.md)); this is
the old section 5. What each check covers in full is the table in
[ARCHITECTURE.md](../ARCHITECTURE.md) section 7.

Headless checks, from the repo root (`godot` is your Godot 4.7 binary; on the
dev machine `~/applications/godot/godot`). Each exits 1 on failure.

```bash
godot --headless --path client res://tests/smoke_battle.tscn          # the rules; no server
godot --headless --path client res://tests/smoke_replay.tscn          # ReplaySystem, from fixtures
godot --headless --path client res://tests/smoke_battle_display.tscn  # BattleDisplay and every sprite/icon, from fixtures
godot --headless --path client res://tests/smoke_progress.tscn        # the save file, locks, drafts, title → world → battle
godot --headless --path client res://tests/smoke_content.tscn         # content files: formats, overrides, errors, Story
godot --headless --path client res://tests/smoke_world.tscn           # the map and the story over it
godot --headless --path client res://tests/smoke_codex.tscn           # the Codex: pages, markup, links, search, first meetings
godot --headless --path client res://tests/smoke_submit.tscn          # real pipeline (needs server)
godot --headless --path client res://tests/smoke_game.tscn            # whole client (needs server)
cd server && tests/e2e.sh                                             # Java
python3 scripts/load_test.py --url <server>                           # 30 students at once
```

Client tests use `server_config.tres`'s `:8080`; `-- --server <url>` points
them (or the game) at another server. Tests that touch the save file call
`Progress.use_file("user://<test>.json")` first, or they overwrite the
player's drafts.

**`tests/smoke_battle`** plays battles with students written in GDScript
(`ScriptedStudentCode`), so the rules are tested with no server. It checks:

- the battles recorded through the real pipeline (`tests/fixtures/*.json`),
  event for event, so nothing is lost on the way to Java and back;
- every rule that ends a battle early, with its exact message;
- every malformed or illegal command;
- turn order by speed, and damage as a percent of a stat;
- every student error kind, and the service going away mid-battle;
- the same code giving the same battle, and another seed giving another;
- the swapped level;
- crits, cycles, level rules, parties, kits and skills (`_crits`, `_cycles`,
  `_level_rules`, `_party`, `_mana`, `_rope`, `_volley`);
- enemy tactics (`_tactics`, on `tests/content/levels/tactics_test.json`) and
  statuses: poison, weaken, taunt, cleanse (`_statuses`);
- every campaign level, with and without its idea (`_campaign`).

To test new content, add a GDScript student to it that wins and one that
doesn't, as `_demo_win` and `_demo_lose` do, or a case in `_campaign` (whose
`_campaign_student` plays the campaign levels).

**Fixtures** in `tests/fixtures/` are real envelopes, recorded by
`smoke_submit` from a Java source per level: `Submission.java` → `smoke.json`,
`demo_win.java` → `demo.json`, `worm_crit.java` → `worm_test.json`,
`campaign.java` → each campaign level's `<level>.json`, `recruits.java` → the
trials and `party_test.json` (the list is `CASES` at the top of
`tests/smoke_submit.gd`). It also plays every starter, every solution in
`demo/` (each must win its level) and the Codex's programs. Re-record them with:

```bash
godot --headless --path client res://tests/smoke_submit.tscn -- --record
```

Re-record them when a rule or a level's numbers change on purpose, then run
`smoke_battle`: it tells you whether the offline battles still agree.
`smoke_submit` also builds and plays every level's starter code, so a starter
that stops compiling fails it.
