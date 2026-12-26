# Demo script (about 5 minutes)

Solutions are in this folder, one per level: `<level>.java`.
`demo.sh` preloads them; **Open .java** in the code panel loads one again.

## Before you go on
- Start the game with `demo/demo.sh`. It opens a fresh demo save (all levels open, code already in every editor, story scenes skipped). Your own save is untouched, and each launch resets the demo.
- Server running: `cd server && ./gradlew run` (or the "Start server" button on the title). Title shows it green.
- Click **Continue**. Don't click New game: it would clear the loaded code.
- If the network or server dies, show a replay you already ran.

## Keys
- **F10** (on a level): put the winning code in the editor. Ctrl+Z brings yours back.
- **F12**: wipe the save and go back to the title. A copy of the old save is kept.

## The pitch (20 s)
"Students write real Java. Their code picks each unit's move, and the game plays the battle back. The twist: bonus damage (a crit) needs a correct data-structure answer."

## 1. Training Yard (1 min): the loop
1. The editor holds the starter. Submit it as is. It passes every turn, so you lose: "out of turns".
2. Change one line: `return attack("e1");`
3. Submit and watch the replay win.
Say: "Edit, submit, watch. That's the whole loop."

## 2. Goblin Camp (1 min): one `decide()`, many units
1. The code is already loaded.
2. Point out `enemies[0]`, and that `me` is the unit acting: "`decide()` runs once per unit, on its turn."
3. Show the replay speed control.

## 3. Ouroboros Pit (2 min): the wow
1. Open the briefing and point at YOUR JOB and EXAMPLE.
2. Click **Reset to starter** and submit: it never answers right, so no crits, and the party is defeated. Say: "Without the answer, they lose."
3. **Open .java** `ouroboros.java` again. Walk through: a `HashSet`, walk from the head, the first repeat is the cycle start.
4. Replay: the party wins, with the cycle answers marked right. Hover a unit to show its linked list.
Say: "They learn cycle detection because it makes their attack stronger."

## 4. Mimic Row (optional, 1 min): binary search
The code is already loaded. The `budget` shows why halving the range matters.

## If asked
- **Safe?** Student code runs in a sandbox (bwrap + node). Mistakes are a lost battle with an error line, never a crash.
- **Add content?** Levels, monsters and dialogue are plain files in `client/content/` (no engine code).
- **Cost to run?** One small server for the class; tested with 30 students at once (`scripts/load_test.py`).

## Backup plan
Keep a replay open from a run you did earlier, or show the Codex (F1) and the code panel only.
