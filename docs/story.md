# Story bible and dialogue standards

This is the reference for everything the characters say (`client/content/story/*.dlg`),
and for how briefings and tutorial lines are framed. Mechanics live in
`content.md`; this file is about what the fiction is and how it should read.

## Voice (current)

Modern, casual English with contractions. Java is named openly and treated as a
quaint ancient craft (the order book "is written in the ancient language of
Java"). The party does what the book says literally, played for humour, not as
a solemn oath. Narration is short plain action lines ("Ada hands you a thick
book. You take it."). Scenes are chatty, with back-and-forth, interruptions and
reactions. The Warden stays ALL CAPS. The Hale/bees/lamp plot stays, with a
lighter touch. Where the sections below say otherwise, this section wins.

## Premise

East of the camp, the road runs to **Harrow**, a walled market town. Three years
ago the **Gatehouse** at its wall shut. **Sergeant Hale** took six people through
it the night it closed. Ada's company sat outside for a season with rams and
ladders, never worked out what the gate wanted, and was recalled. Ada stayed, on
a contract that pays the camp's debts if the company gets through.

The player is the fourth commander on that contract. The last one read it and
went home. Hale is introduced on the required path (`basics.arrive`): Ada was in
"the Company", the Knight and Cleric are the last who stayed, and she keeps his
name in the ledger ("that's accounting").

**The goal** is to open the Gatehouse and find out whether Hale is alive.
**The gate** wants a number, the median of everything in front of it, so the road
to it runs through the two kinds of thing the valley is built from: chains
(Pip's tunnels, lists) and rows (Bea's stores, arrays).

**Why the party obeys code.** The company is *sworn to the letter*: a soldier
does what the order book says, exactly, and nothing it doesn't. A company that
keeps to the letter cannot be talked out of a plan by a frightened officer, and
cannot improvise either, so the book has to be right. This is the fiction for
"the computer does what you wrote". Java is named openly
and treated as a quaint ancient craft; the order book is the editor, `decide` is
the question each soldier asks it, and a mistake is a bad order. Real terms
(compiler, null, linked list) are named where the student needs the word itself.

**Why monsters have data.** Everything in the valley has a shape, and every shape
has a weak point. A worm is a chain whose heart is its middle link. A swarm is a
row of numbered bees held together by its runt. An ouroboros is a chain that
bites its own tail. A mimic is a sorted row copying something real. The crit is
"find the weak point"; the lesson is how.

## The arc

| Beat | Where | What changes |
|---|---|---|
| Hook | `basics.arrive` | The contract, the gate, the oath to the letter |
| Method | yard, camp | Write, send, watch, fix. The camp's oats are the first small win |
| Pressure | ford | The book must keep people alive, not only kill things |
| Choice | `ford.won.first` | The road forks: Pip north, Bea south |
| Secret | `ford.won.first` | Ada's guess: the gate wants something, from both chains and rows |
| Hope | `pip.rope` (required: the Gatehouse needs both chapters) | Pip's rope through the tunnel is pulled from the far end: three tugs, which the company used to mean "all well"; Ada tells the story in `ada.tugs` (Hale pulled slow, everyone else fast) |
| Cost | nest | The swarms were Bea's bees |
| Opening | `gatehouse.won.first/.ada` | The Warden: "a sergeant and six... no one has come out"; Ada closes the ledger, the Knight offers the lantern |
| Hook out | `mimic_row.won.first`, `ada.harrow` | A lamp in a window in Harrow; the merchants' clerk arrives Thursday to witness the company in the town, or the offer leaves with him |

Money is real: the contract pays the camp, Bea holds the chest, every recruit has
a wage and every job a budget. That is the fiction for `budget` and `wage`.

## Standards every scene is held to

These are the usual tests for dialogue and for teaching inside a story. A scene
that fails one should be restructured, not reworded.

1. **Want and obstacle.** Every speaker wants something in the scene and
   something is in the way. A scene where everyone agrees and explains is a
   manual with names on it.
2. **No "as you know, Bob".** Nobody tells the player something both speakers
   already know just so the player hears it. If a fact is needed, someone
   needs it or hides it.
3. **Subtext.** The most important feelings go unsaid: Ada's ledger standing in
   for Hale, Bea's bees. A line that states a character's feeling outright is
   usually the weaker version.
4. **Cover-the-names voice test.** Cover the speaker names. Ada is dry and
   exact. Pip is warm and concrete and trails off when scared. Bea is slow and
   spare. The Cleric is sharp and protective. The Knight is literal and
   sincere. If two characters could swap lines, one is wrong.
5. **Stay inside the fiction.** No narrator-of-the-game voice, no jokes about
   code, no "great, isn't it" about the lesson. Characters react to the world,
   not to the curriculum.
6. **Just-in-time teaching.** Teach one idea when the player needs it, in the
   place they need it, and let the screen do the pointing (`-> editor`). Say the
   exact code wording once, in the briefing and the scene that first needs it.
7. **Hint ladder on failure.** First loss: react and point at the area. Second:
   say the method. Third and later: nearly spell it out, kindly. Never repeat
   the same hint.
8. **Earn the payoff.** Anything set up is paid off: the arm, the rope, the
   bet, the bees, the toll.
9. **Room to breathe.** Dialogue is not compact. Introduce every person
   (who they are, what they did before, what they want), every place (what it
   looks like, why it matters) and the stakes, slowly and in conversation.
   Exposition is fine when someone asks for it, wants to give it, or is
   interrupted while giving it. Cut repetition, never context.
10. **No stock quips.** "Wonderful.", "Lovely.", "Noted." (unless a character
    owns it), "It's great." and "I know, right?" are filler. Humour comes
    from what a character wants and what the Knight takes literally.

## Why the first version failed these

- **The hook was a tour.** The player met a stranger who greeted them and
  recited what the game was. No stake, no goal, and a character saying
  "you write orders in Java" breaks the fiction in the first line (5, 1).
- **No through-line.** Chapters were three unrelated lessons (8).
- **Characters existed to explain.** Pip loved lists, Bea loved arrays, and
  that was all either wanted (1, 3).
- **Exposition as dialogue.** "Each turn the game calls decide() for each of
  your units" is the narrator speaking through Ada (2, 5).
- **Stock quips and echoes.** "Box 3 is the fourth box." / "Box 3 is the fourth
  box." and "Wonderful." (10).
- **Hints repeated the briefing.** Failure scenes restated instructions
  instead of climbing a ladder (7).
