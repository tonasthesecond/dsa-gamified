# Demo script (about 5 minutes)

Solutions are in this folder: `yard.java`, `camp.java`, `ouroboros.java`, `mimic_row.java`.
In the game, use **Open .java** in the code panel to load one (or paste it).

## Before you go on
- Server running: `cd server && ./gradlew run` (or the "Start server" button on the title). Title shows it green.
- Open the game and click **New game** (twice to confirm) so the story scenes play again and no old drafts load. Do this once: a second New game overwrites the backup of your old save.
- Then press **F9** to unlock every level.
- **Esc** skips a dialogue scene. There are two before the first fight (arrival and Training Yard), so skip the arrival one.
- Have these four files ready. If the network or server dies, show a replay you already ran.

## The pitch (20 s)
"Students write real Java. Their code picks each unit's move, and the game plays the battle back. The twist: bonus damage (a crit) needs a correct data-structure answer."

## 1. Training Yard (1 min): the loop
1. Submit the **starter** as is. It passes every turn, so you lose: "out of turns".
2. Change one line: `return Command.use("attack").at("e1");`
3. Submit and watch the replay win.
Say: "Edit, submit, watch. That's the whole loop."

## 2. Goblin Camp (1 min): one `decide()`, many units
1. Load `camp.java` (the starter already wins).
2. Point out `state.get("self")` and `enemies`: "`decide()` runs once per unit, on its turn."
3. Show the replay speed control.

## 3. Ouroboros Pit (2 min): the wow
1. Open the briefing: "Find where the list loops back."
2. Submit the starter: it never answers right, so no crits, and the party is defeated. Say: "Without the answer, they lose."
3. Load `ouroboros.java`. Walk through: a `HashSet`, walk from the head, the first repeat is the cycle start.
4. Replay: the party wins, with the cycle answers marked right. Hover a unit to show its linked list.
Say: "They learn cycle detection because it makes their attack stronger."

## 4. Mimic Row (optional, 1 min): binary search
Load `mimic_row.java`. The `budget` shows why halving the range matters.

## If asked
- **Safe?** Student code runs in a sandbox (bwrap + node). Mistakes are a lost battle with an error line, never a crash.
- **Add content?** Levels, monsters and dialogue are plain files in `client/content/` (no engine code).
- **Cost to run?** One small server for the class; tested with 30 students at once (`scripts/load_test.py`).

## Backup plan
Keep a replay open from a run you did earlier, or show the Codex (F1) and the code panel only.
