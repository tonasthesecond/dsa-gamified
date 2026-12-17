# Ideas

Scratch notes for monsters and levels. Rows marked **built** are in the game
(see `ARCHITECTURE.md` section 6); everything else is undecided, so pick from it
when designing. Built since these notes and no longer ideas: enemy statuses
(`poison`, `weaken`, `taunt`, and `cleanse` to take them off) and enemy tactics
(move rotations, low-hp moves, who to aim at), both in `docs/battle.md` 2.7 and 2.9.

## Monsters

Each monster kind is one data structure (its body) and one crit question. A
right answer sent with a move aimed at it is a crit.

| Monster | Body | Crit question | DSA idea |
|---|---|---|---|
| Worm (**built**, 2-1) | linked list | middle value (cut it in half) | fast/slow pointers |
| Ouroboros (**built**, 2-2) | linked list that may loop | node where the cycle starts, or null | Floyd's cycle detection |
| Centipede | linked list | value k from the tail | two pointers |
| Swarm (**built**, 3-1: the index) | array | index of the smallest value, or the array sorted | linear scan, sorting |
| Mimic Row (**built**, 3-4) | sorted array + target k | index of k | binary search |
| Serpent | rotated sorted array | index where it rotates | binary search |
| Leech Trail | array of ints | largest subarray sum | Kadane |
| Twin Imps | array + k | two indices that sum to k | hash map |
| Doppelganger | array | first value seen twice | hash set |
| Bracket Golem | string of brackets | index of the first mismatch, or -1 | stack |
| Ghost Conga | list of queue operations | who is at the front after them | queue |
| Treant | binary tree (node table) | height | recursion |
| Hydra | tree | number of leaves (heads to cut) | traversal |
| Hive Queen | array | is it a valid min-heap, or the k-th smallest | heap |
| Spider | graph of web nodes | fewest hops from a to b | BFS |
| Labyrinth Golem | grid | shortest path length | BFS on a grid |
| Lich Ritual | tasks with prerequisites | a valid order | topological sort |
| Coin Mimic | coins + an amount | fewest coins | DP |
| Mirror Wraith | string | longest palindrome, or "is it one" | two pointers / DP |

## Level rules

On top of the monster crits. Each one either gates (a wrong answer bounces the
move) or gives a bonus.

| Rule | Needs an answer? | DSA idea |
|---|---|---|
| Hit the lowest-hp enemy first (**built**, 3-2) | no, judged from the target | min / priority queue |
| Median of every value in every body (**built**, 3-3, a gate) | yes | sorting / selection |
| Kill enemies in order of some key | no | priority queue |
| Merge every monster's sorted array | yes | k-way merge |
| Values every body shares | yes | set intersection |
| Running median of every value seen this battle | yes | two heaps |
| Has this exact body appeared before? | yes | hashing |

The last two lean on bodies re-rolling after a crit: the student has to keep a
structure in fields across turns, not just call `sort`.

## Open questions

- ~~A first-meeting screen per monster~~: built as the Codex's monster page,
  opened by a stage's `introduces` (`met:<unit>` flags in the save).
- Separate crit answers per target for multi-target moves, e.g. `cleave` on two
  Worms (today one `crit` answer is judged against each target).
- ~~Whether the log should say a crit or a re-roll happened~~: built, as the
  `answer` event and the `body` event (`docs/events.md`).
- Whether a wrong answer should ever cost something, so wrong and none differ.
