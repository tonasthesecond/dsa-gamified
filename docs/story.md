# Story and dialogue standards

Reference for everything the characters say (`client/content/story/*.dlg`) and
how briefings and tutorial lines are framed. Mechanics live in `content.md`.
The fantasy is a light backdrop; the dialogue is for introducing people and
teaching the code.

## Voice

Plain, casual English with contractions, for a reader who is new to both games
and documentation. The player writes **code**, and people call it that ("the
code", "your code"): no "order book" or other name for it. The party does what
the code says, word for word, played for humour (the Knight passing five times
and asking if that was right). Short sentences, one thing a line. Say what a
thing is before naming its rule. Narration is one short plain action line. Scenes are chatty, with
back-and-forth and reactions. The Warden stays ALL CAPS with no contractions.
No stock quips, no recap or thesis lines.

## Premise

The Lantern Company is a small mercenary outfit camped at Tallow Camp; the
player is its new commander. The road east leads to **Harrow**, a market town
whose gate has been shut for years, so the valley is broke and the camp is in
debt. The merchants will clear the camp's debts if the gate is opened.
The gate's guard, the **Warden**, opens only for someone who pays the toll: the
median of every value in front of him. That is the whole plot: open the gate.
After it opens the party crosses the market street (the mimic row), and Ada
says the debts are cleared.

The party obeys the code literally; that is the fiction for "the computer does
what you wrote". Real terms (compiler, null, linked list) are named where the
student needs the word. Money is real but light: Bea holds the pay chest, every
recruit has a wage (Mira 2, Pip 2, Wren 3) and every job a budget.

## Cast

- **Ada**: runs the camp (supplies, paperwork, complaints); dry, brisk.
- **Knight** and **Cleric**: the party. Knight literal and sincere; Cleric dry and protective.
- **Pip**: tunnel surveyor, warm and quick, scared of the pit monster that ate his rope. Teaches chains (lists).
- **Bea**: storekeeper, slow, spare, blunt; counts from the door. Teaches rows (arrays).
- **Mira** (counts mana before casting) and **Wren** (ranks before shooting): recruits.
- **Warden**: the gate, ALL CAPS.

## Arc

Yard and camp (write, send, fix) -> ford (keep people alive; the road forks:
Pip north, Bea south) -> burrow and ouroboros (chains) -> nest and pecking
order (rows) -> gatehouse (the median toll opens the gate) -> mimic row.

## Standards

1. Introduce every person in a few chatty lines: who they are, what they do, why they're here.
2. Nobody tells the player what both speakers already know; someone needs or asks for it.
3. Cover-the-names test: Pip trails off when scared, Bea is spare, the Cleric is dry, the Knight is literal. Swapped lines mean one is wrong.
4. Stay in the fiction: characters react to the world, not to the curriculum.
5. Teach one idea where it's needed and let the screen point (`-> editor`). Give the exact code wording once.
6. Never give the solution. Dialogue, briefings, starter comments and Codex pages state the goal, the rules and the API; the plan (when to heal, whom to hit, any threshold) and the algorithm are the student's. The Training Yard is the one exception: it teaches typing an order.
   Hint ladder on failure: first loss reacts, second asks a question about what the code should notice, third gives a way to test or trace it (print, paper, a small case). No rung names the steps. Never repeat a hint. Error outcomes get their own lesson. Hints point only at what the stubs and the Codex really contain (`decide()`, the named blank function, a Codex page by its title); the stubs are short, so the dialogue never refers to helpers, TODOs or wired-up loops that are not there. Each chapter level has a `<level>.lost.first` reaction; a `lost.third` scene is `once`, so a hint never blocks later retries.
7. Keep scenes chatty enough that nothing reads clipped; cut repetition, never context. Arrivals and recruit
   introductions stay at about eight lines: who, the goal, what the player needs to do next.
8. Someone who is talked about is on screen or has been met. The Knight fights the yard alone, so the Cleric speaks on arrival at Tallow Camp and then not until the Goblin Camp.
9. The hero starts at Tallow Camp, beside Ada, so walking (WASD) works before the first level.
10. No stock quips ("Wonderful.", "Lovely.", "I know, right?").
