---
title: "Test Report: DSA RPG"
date: "22 December 2026"
---

DSA RPG is a coding game for a data structures course. Students write Java that picks each unit's move. It has two parts: a **Godot client** (GDScript, about 8,700 lines) that owns every game rule, and a **Java server** (about 1,100 lines) that compiles and runs untrusted student code in a sandbox.

# 1. Test coverage

## (i) Number of test cases

We count one test case as one checked assertion (an input or scenario with an expected result).

| Suite | Level | What it tests | Cases |
|:--|:--|:---------|--:|
| `smoke_edge_cases` | Unit | Rule primitives, statuses, illegal commands, malformed files | 332 |
| `smoke_battle` | Unit / integration | Battle rules, student errors, determinism, every level | 235 |
| `smoke_codex` | Integration | In-game reference pages, links, search | 151 |
| `smoke_progress` | Integration | Save file, level locks, drafts | 146 |
| `smoke_world` | Integration | Map walking, story scenes | 144 |
| `smoke_ui_polish` | UI | Replay controls, layout, keyboard | 47 |
| `smoke_content` | Unit | Content file formats and error reports | 41 |
| `smoke_replay` | Unit | Replay stepping, skipping, reset | 6 |
| `e2e.sh` | System | Every server endpoint through the real compile and run pipeline | 88 |
| `edge.sh` | System / security | Hostile and boundary requests | 61 |
| **Total** | | | **1,251** |

Scenario scripts not counted above:

- `smoke_submit`: 16 recorded submissions and 12 starter programs, client to real server.
- `smoke_battle_display`: replays recorded battles and checks the screen after each event.
- `smoke_game`: one full run of the client, including a compile error.
- `load_test.py`: 30 simultaneous students.

**Result:** 1,250 of the 1,251 cases pass and all scenario scripts succeed. The one failure is described in section 3.

## (ii) Coverage

We measured coverage by running the suites on an instrumented copy of the code.

| Component | Statement / line | Branch |
|:---------------|--------------:|--------------:|
| Client, all (GDScript) | 89.6% (3838/4284) | 79.7% (1234/1549) |
| &nbsp;&nbsp;&nbsp; battle rules and systems | 93.2% | 87.2% |
| &nbsp;&nbsp;&nbsp; game resources (moves, effects) | 89.9% | 85.9% |
| &nbsp;&nbsp;&nbsp; world map | 94.0% | 84.3% |
| &nbsp;&nbsp;&nbsp; UI | 89.9% | 76.6% |
| &nbsp;&nbsp;&nbsp; global services | 79.1% | 64.3% |
| Server (Java) | 82.6% (452/547) | 67.0% (177/264) |

**Method and its limits**

- *GDScript* has no standard coverage tool, so a script inserted a counter before each statement and around each `if`/`elif`/`while` condition (both outcomes). `match` arms count as one branch each. Ternary expressions and short-circuit sub-conditions are not counted, so this is branch coverage, not condition coverage.
- *Java* used a small bytecode agent that records each executed line and both outcomes of each conditional jump. `switch` cases and exception handlers are not counted as branches.
- Coverage shows that code ran, not that its result was checked. `smoke_submit` and `smoke_game` run much code but assert little.
- The server figure is slightly low for `Sandbox.java` (45% of lines): the control-group (cgroup) test starts its own server, which the agent did not reach. The other server classes are between 87% and 94% of lines.

# 2. Test case design

The strategy combines black-box design from the specification (game rules, HTTP protocol, file formats) with white-box checks of particular functions, at several levels.

## Levels of testing

1. **Unit:** battle primitives (`deal_damage`, `heal`, `guard`, statuses) called directly.
2. **Integration:** whole battles driven by *test doubles*. `ScriptedStudentCode` is a stub written in GDScript that stands in for the server, so rules are tested quickly and without a network.
3. **System / end-to-end:** real Java source sent through `javac`, TeaVM and node.
4. **Regression:** real battle logs are recorded as *golden* fixtures and compared event by event, which gives an exact **test oracle**. A second oracle is **determinism**: the same code and seed must give the same battle.
5. **Non-functional:** security tests against the sandbox and a load test.

## Black-box techniques

**Equivalence partitioning.** Inputs are divided into classes that should behave alike, with at least one representative each.

| Input | Valid classes | Invalid classes |
|:-----|:----------|:--------------|
| Student command | legal move and target | unknown move, wrong case, unknown target, dead target, friend vs. enemy mismatch, too many targets, unexpected arguments |
| Value returned by `decide()` | a command | null, number, list, empty map, blank move |
| Java submission | compiles and runs | syntax error, missing class, exception, infinite loop, forbidden API (network, file, process) |
| Save file | current or older version | corrupt, wrong value types, unknown version |

**Boundary value analysis.** Values at and just beyond each limit:

- Damage and heal: negative, 0, more than the remaining HP, past maximum HP.
- Status duration: negative, 0, exactly the last turn before expiry.
- Weaken percentage: 0, 30, 100, 250.
- `timeout_ms`: 0, 1 (minimum), 10000 (maximum), 10001, a huge number, empty, non-numeric.
- Source size: a 60 KB file against the 50,000 limit.

**State transition testing.** The code panel moves through Idle, Submitting, Replaying and Error. The replay moves through play, pause, step, skip, reset and finished, including "stepping a finished replay does nothing". The story tests check that once-only scenes do not repeat.

**Error guessing.** Cases based on where mistakes are likely: a byte-order mark at the start of a dialogue file, a bad percent escape in a URL, a path inside an instance id, invalid UTF-8, a 5 MB reply, `System.exit`, stack overflow, running out of memory, and a constructor that never returns.

**Scenario testing.** Every campaign level is played once by a strategy that uses the level's idea (expected to win) and once without it, which checks both correctness and level design.

## White-box techniques

Statement and branch coverage were measured *after* the tests were written, to identify gaps (section 4); the tests were not generated from coverage. Some tests are written from knowledge of the code, such as `find()` receiving a non-string id.

# 3. Bugs detected

| Bug | Effect | Status |
|:----------------|:--------------|:----------|
| Looking up a unit by a non-string id was not guarded | A student's odd command could cause a script error instead of a lost battle | Fixed |
| Save file with values of the wrong type was accepted | Errors when reading progress, instead of backing up the file and starting fresh | Fixed |
| Byte-order mark at the start of a dialogue file | The first line of the story file was not parsed correctly | Fixed |
| Position given as non-numbers in a content file | Script error instead of a content error message | Fixed |
| Replaying a battle from the start duplicated unit cards | Visual defect on the battle screen | Fixed, with a regression test |
| Cgroup is still present when a battle's close request returns | One failing `e2e.sh` case; reproduced on repeated runs | **Open** |

The first four were fixed in the same change that added the edge-case suite.

For the open bug, reading the code suggests the cause: killing the processes is asynchronous, so the directory is not yet empty when the server tries to remove it, and a later periodic sweep is left to do it. If so, the effect is a delayed cleanup rather than a leak, and the test expects more than the code promises. This explanation has not been confirmed by an experiment.

**Load test (not a bug, but a limit):** all 30 students finished 30 decisions each in 18.6 s. `/decide` took 7 ms at the 95th percentile. Compiling is the bottleneck: `/build` took 8.2 s at the 95th percentile, and 19 "server busy" answers were retried successfully.

# 4. Testing limitations

| Not tested, or tested weakly | Reason |
|:----------------------|:----------------------------|
| Mouse hover popups (14% statement coverage) | Tests run headless; hover timing with a real mouse was checked only in part |
| Settings and the developer "Start server" button (42% and 55%) | Developer or convenience features that do not affect game results |
| Cgroup limits inside coverage, and running with the sandbox switched off | Need a particular systemd setup; running unsandboxed is for development only |
| Web export (browser build) | Planned feature, not yet shipped |
| Deployment on a real remote server | The deploy scripts have not yet been run against a real host |
| Operating systems other than Linux | The sandbox depends on Linux (`bwrap`, cgroups) |
| Visual correctness and usability | Layout bounds are checked automatically, but appearance, readability and fun need human playtesting |
| More than 30 concurrent students; long-running (soak) tests | 30 matches the expected class size |
| All combinations of moves, statuses and units | The number of combinations is too large; we tested each mechanic and the interactions most likely to conflict |

Exhaustive testing is impossible here, because students can submit any Java program. We therefore test the *boundary* between student code and the game (every error kind becomes a lost battle and never a server crash) rather than particular programs.
