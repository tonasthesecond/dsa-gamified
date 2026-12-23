class_name CodexPages
extends RefCounted
## The Codex's pages, built from content: the written ones in content/codex/ (their groups, order and the
## levels that unlock them in codex/index.json), each fighter's moves, and a page per monster met. Pages are
## {id, group, title, text, code}, `text` in BBCode for a RichTextLabel.

const MONSTERS := "Monsters"
## The group of a written page that codex/index.json doesn't list (one an author dropped in).
const OTHER := "More"
## The heading over one fighter's moves, and over the moves everyone has.
const MOVES_OF := "%s's moves"
const SHARED_MOVES := "Moves everyone has"
## Example ids for a move's example call, enemies and allies.
const EXAMPLE_ENEMIES: Array[String] = ["e1", "e2", "e3", "e4"]
const EXAMPLE_ALLIES: Array[String] = ["knight", "cleric", "mira"]
## Moves with a method of their own in the student API's Player; the rest go through use("<id>", ...).
const SHORT_ORDERS: Array[String] = ["attack", "heal", "block", "pass"]
const CODE_COLOR := "#bfe0ff"
const HEADING_COLOR := "#ffd94d"
## A // comment inside a code block.
const COMMENT_COLOR := "#8fce8f"
## The Copy link after each code block.
const COPY_COLOR := "#9a9aa8"
## What each kind of body is, by the Body script's class name.
const BODY_KINDS := {
	"ArrayBody": "a row of numbers (an array). `enemy.values` holds them, and no number appears twice.",
	"SortedArrayBody": "a row of numbers sorted from smallest to largest. `enemy.values` holds them, and `enemy.target` is one of them.",
	"LinkedListBody": "a chain (a singly linked list). `enemy.head` is the first node. Each node has a `value` and a `next`, the node after it. The last node's `next` is `null`.",
	"CyclicListBody": "a chain (a linked list) whose last node may point back to an earlier one. If it does, following `next` goes round forever and never reaches `null`. `enemy.head` is the first node. Each node has a `value` and a `next`, the node after it.",
}
## The seed the example bodies are drawn with, so a page reads the same every time.
const EXAMPLE_SEED := 7
## A link in the markup: {{page id|text}}, such as {{move:heal|Heal}}, {{state|The state}} or {{state#rules|rules}}
## (a heading on that page, by its anchor()).
static var LINK := RegEx.create_from_string("\\{\\{([a-z_]+(?::[a-z0-9_]+)?(?:#[a-z0-9_]+)?)\\|([^}|]+)\\}\\}")


## Every page the player can open: the written pages and moves whose level `is_opened.call(level_id)` accepts,
## then a page per monster `is_met.call(unit_id)` accepts.
static func all(is_met: Callable, is_opened: Callable) -> Array[Dictionary]:
	var pages: Array[Dictionary] = []
	var listed := {}
	for entry: Dictionary in Content.codex_index.get("pages", []):
		listed[entry.id] = true
		if _is_unlocked(entry.get("unlock", []), is_opened):
			pages.append(written_page(entry.id, entry.group))
	for file in Content.list("codex", "txt"):
		if not listed.has(file.get_basename()):
			pages.append(written_page(file.get_basename(), OTHER))
	pages.assign(pages.filter(func(p: Dictionary) -> bool: return not p.is_empty()))
	var groups := move_groups()
	for group: String in groups:
		for move: Move in groups[group]:
			if _is_unlocked(move_unlock(move), is_opened):
				pages.append(move_page(move, group))
	for def in monsters():
		if is_met.call(def.id):
			pages.append(unit_page(def))
	return pages


## How many pages there are once everything is unlocked.
static func total() -> int:
	var anything := func(_id: String) -> bool: return true
	return all(anything, anything).size()


## The written pages that opening `level_id` unlocks, as {id, title}: example programs first, being
## the closest to what the level asks for, then how fights work, then the rest.
static func unlocked_by(level_id: String) -> Array[Dictionary]:
	var by_group := {}
	for entry: Dictionary in Content.codex_index.get("pages", []):
		if level_id in entry.get("unlock", []):
			var made := written_page(entry.id, entry.group)
			if not made.is_empty():
				by_group.get_or_add(entry.group, []).append({"id": entry.id, "title": made.title})
	var groups := by_group.keys()
	groups.reverse()
	var found: Array[Dictionary] = []
	for group: String in groups:
		found.append_array(by_group[group])
	return found


## The player's moves by who has them: the ones everyone has, then each recruit's own, in recruits.json's order.
static func move_groups() -> Dictionary:
	var owners := {}  # Move -> the names of the recruits whose own move it is
	for recruit: Recruit in Content.recruits():
		for move in recruit.unit.moves:
			owners.get_or_add(move, []).append(recruit.unit.name)
	var groups := {SHARED_MOVES: []}
	for move in player_moves():
		var names: Array = owners.get(move, [])
		var group: String = MOVES_OF % names[0] if names.size() == 1 else SHARED_MOVES
		groups.get_or_add(group, []).append(move)
	return groups


## The levels that unlock a move's page: codex/index.json's, else the trial of the recruit who has it.
static func move_unlock(move: Move) -> Array:
	var listed: Dictionary = Content.codex_index.get("moves", {})
	if listed.has(move.id):
		return listed[move.id]
	for recruit: Recruit in Content.recruits():
		if move in recruit.unit.moves and not recruit.trial.is_empty():
			return [recruit.trial]
	return []


## True when any of `levels` is opened, or there are none to wait for.
static func _is_unlocked(levels: Array, is_opened: Callable) -> bool:
	return levels.is_empty() or levels.any(func(id: String) -> bool: return is_opened.call(id))


## The page id for a monster's page.
static func unit_page_id(unit_id: String) -> String:
	return "unit:" + unit_id


## Every kind of unit that fights against the player, in the order the campaign meets them, then the rest.
static func monsters() -> Array[UnitDef]:
	var level_ids: Array = []
	for stage in Content.campaign.stages:
		level_ids.append(stage.level)
	for id in Content.level_ids():
		if not id in level_ids:
			level_ids.append(id)
	var found: Array[UnitDef] = []
	for id: String in level_ids:
		for def in enemies_in(Content.level(id)):
			if not def in found:
				found.append(def)
	return found


## The kinds of unit on the sides of `level` that are not the player's, each once.
static func enemies_in(level: Level) -> Array[UnitDef]:
	var found: Array[UnitDef] = []
	if level == null:
		return found
	for i in level.sides.size():
		if i == level.player_side:
			continue
		for placed in level.sides[i].units:
			if placed.unit != null and not placed.unit in found:
				found.append(placed.unit)
	return found


## content/codex/<id>.txt as a page; empty when there is no such file.
static func written_page(id: String, group: String) -> Dictionary:
	var source := Content.read_text("codex/%s.txt" % id)
	if source.is_empty():
		return {}
	var lines := source.split("\n")
	var title := id.capitalize()
	if lines.size() > 0 and lines[0].begins_with("# "):
		title = lines[0].substr(2).strip_edges()
		lines.remove_at(0)
	return page(id, group, title, "\n".join(lines))


## The page id for a move's page.
static func move_page_id(move_id: String) -> String:
	return "move:" + move_id


## The moves the player's units can use: every recruit's, and every level's shared moves.
static func player_moves() -> Array[Move]:
	var found: Array[Move] = []
	for recruit: Recruit in Content.recruits():
		for move in recruit.unit.moves:
			if not move in found:
				found.append(move)
	for id: String in Content.level_ids():
		for move in Content.level(id).shared_moves:
			if not move in found:
				found.append(move)
	return found


## One move's page: what it does, the order that uses it, who it hits and what it costs.
static func move_page(move: Move, group: String) -> Dictionary:
	var text := "%s\n\n## Use it like this\n```\nreturn %s;\n```\n\n## Good to know\n- Who it can target: %s.\n" % [
		move.description, example_call(move), _targets_text(move)]
	for resource: String in move.cost:
		text += "- It costs %d %s from the fighter's {{skills|kit}}.\n" % [int(move.cost[resource]), resource]
	if not move.args.is_empty():
		text += "- It needs a number or an id of its own, sent with `.args(...)`.\n"
	if not move.crit_effects.is_empty():
		text += "- It can {{crits|crit}}: add `.crit(yourAnswer)` when the enemy has a question.\n"
	if move.skill != null:
		text += "- To land it: %s\n" % move.skill.description
	return page(move_page_id(move.id), group, move.name, text)


## The order that uses a move on example ids, with example args.
static func example_call(move: Move) -> String:
	var ids: Array[String] = EXAMPLE_ENEMIES if move.target == Move.Target.ENEMY else EXAMPLE_ALLIES
	var inside: Array = ids.slice(0, mini(move.target_count(), ids.size())).map(
		func(id: String) -> String: return "\"%s\"" % id)
	var call: String
	if move.id in SHORT_ORDERS:
		call = "%s(%s)" % [move.id, ", ".join(inside)]
	else:
		inside.push_front("\"%s\"" % move.id)
		call = "use(%s)" % ", ".join(inside)
	if not move.args.is_empty():
		call += ".args(%s)" % ", ".join(move.args.map(func(kind: String) -> String: return "\"e1\"" if kind == "id" else "0"))
	return call


## A monster's page: its numbers and moves, its body with an example, its crit and that example's answer,
## and content/codex/units/<id>.txt if there is one.
static func unit_page(def: UnitDef) -> Dictionary:
	var stats := def.stats
	var text := "## Its numbers\n- HP %d: how much damage it can take.\n- Strength %d: how hard it hits.\n" % [stats.hp, stats.strength]
	if stats.magic > 0:
		text += "- Magic %d: how strong its magic is.\n" % stats.magic
	text += "- Speed %d: higher speed acts earlier in the turn.\n" % stats.speed
	text += "\n## What it can do\n"
	for move in def.moves:
		text += "- **%s** (`%s`): %s\n" % [move.name, move.id, move.description]
	if not def.tactics.is_empty():
		text += "\n## How it picks a move\nEach turn it goes down this list and takes the first one that fits. You see its choice before anyone acts.\n"
		for tactic in def.tactics:
			text += "- %s\n" % _tactic_text(tactic)
	if def.body != null:
		var kind: String = def.body.get_script().get_global_name()
		text += "\n## Its body\nIt is %s\n" % BODY_KINDS.get(kind, "a data structure.")
		var example := _example(def)
		text += "\nHere is one:\n```\n%s\n```\n" % _format_body(example.body_value)
		if def.crit != null:
			var answer: Variant = def.crit.expected(null, null, example)
			text += "\n## Its question (for a {{crits|crit}})\n%s\n\n" % def.crit.description
			if answer is String:  # a node's id; students send the Node itself
				text += "For the one above, the answer is the node `%s`.\n" % answer
			else:
				text += "For the one above, the answer is `%s`:\n```\nreturn attack(enemies[0]).crit(%s);\n```\n" % [
					JSON.stringify(answer), _java_literal(answer)]
			text += "After a right answer its numbers change.\n"
	var extra := Content.read_text("codex/units/%s.txt" % def.id)
	if not extra.is_empty():
		text += "\n" + extra.strip_edges() + "\n"
	return page(unit_page_id(def.id), MONSTERS, def.name, text)


## A page from Codex markup: {id, group, title, text (BBCode), code (each ``` block's lines, for its Copy link)}.
static func page(id: String, group: String, title: String, markup: String) -> Dictionary:
	markup = markup.strip_edges()
	return {"id": id, "group": group, "title": title, "text": to_bbcode(markup), "code": code_blocks(markup)}


## The text of each ``` block in `markup`, in order.
static func code_blocks(markup: String) -> Array[String]:
	var blocks: Array[String] = []
	var lines: PackedStringArray = []
	var in_block := false
	for raw in markup.split("\n"):
		if raw.strip_edges().begins_with("```"):
			if in_block:
				blocks.append("\n".join(lines))
				lines.clear()
			in_block = not in_block
		elif in_block:
			lines.append(raw)
	return blocks


## A heading's anchor for a {{page#anchor|text}} link: lower case, a run of anything else than letters and
## digits as one "_", such as "reading_it_in_java" for "Reading it in Java".
static func anchor(heading: String) -> String:
	var out := ""
	for c in heading.strip_edges().to_lower():
		var plain := (c >= "a" and c <= "z") or (c >= "0" and c <= "9")
		if plain:
			out += c
		elif not out.ends_with("_"):
			out += "_"
	return out.trim_prefix("_").trim_suffix("_")


## Codex markup for a link to page `page_id` that reads `text`, such as {{move:attack|Attack}}.
static func link(page_id: String, text: String) -> String:
	return "{{%s|%s}}" % [page_id, text]


## Turns the Codex's markup into BBCode: "## heading", "- item", **bold**, `code`, ``` blocks and
## {{page|text}} links (the Codex opens the page); square brackets stay text, so Java's int[] needs no escaping.
## Each block ends in a Copy link, [url=copy:<n>], n counting the blocks from 0 (see code_blocks()); a whole
## program (one with a Submission class) also gets [url=try:<n>], which puts it in the editor.
static func to_bbcode(markup: String) -> String:
	var out: PackedStringArray = []
	var in_block := false
	var opening := ""  # a block's opening tags, put before its first line so no blank line shows
	var blocks := 0
	var whole := false  # the block holds a whole program
	var under_heading := false
	for raw in markup.split("\n"):
		if under_heading and raw.strip_edges().is_empty():
			continue  # no gap between a heading and what it heads
		under_heading = raw.begins_with("## ") and not in_block
		var line := raw.replace("[", "[lb]")
		if raw.strip_edges().begins_with("```"):
			in_block = not in_block
			if in_block:
				opening = "[indent][color=%s][code]" % CODE_COLOR
				whole = false
			else:
				var links := "   [url=copy:%d][color=%s]Copy[/color][/url]" % [blocks, COPY_COLOR]
				if whole:
					links = "\n\n[url=try:%d]▸ Put this code in my editor[/url]%s" % [blocks, links]
				out.append(opening + "[/code][/color]%s[/indent]" % links)
				opening = ""
				blocks += 1
			continue
		if in_block:
			whole = whole or "class Submission" in line
			var comment := line.find("//")
			if comment >= 0:
				line = "%s[color=%s]%s[/color]" % [line.substr(0, comment), COMMENT_COLOR, line.substr(comment)]
			out.append(opening + line)
			opening = ""
			continue
		if line.begins_with("## "):
			line = "[b][color=%s]%s[/color][/b]" % [HEADING_COLOR, line.substr(3)]
		elif line.begins_with("- "):
			line = "  • " + line.substr(2)
		line = LINK.sub(line, "[url=$1]$2[/url]", true)
		line = _inline(line, "**", "[b]", "[/b]")
		line = _inline(line, "`", "[color=%s][code]" % CODE_COLOR, "[/code][/color]")
		out.append(line)
	# A block's closing tag sits on the line after its code: join them so the block has no blank last line.
	return "\n".join(out).replace("\n[/code]", "[/code]")


# --- Helpers ---

static func _targets_text(move: Move) -> String:
	match move.target:
		Move.Target.SELF:
			return "only the fighter using it, so it names nobody"
		Move.Target.ALLY:
			return "one fighter on your side, the one using it included" if move.max_targets == 1 else "up to %d fighters on your side" % move.max_targets
	if move.max_targets == 0:
		return "nobody by name; the number in `.args(...)` decides who is hit"
	return "one enemy, by its id" if move.max_targets == 1 else "up to %d enemies, in the order named" % move.max_targets


## A tactic as a line, such as "`cheap_shot` at the enemy with the least hp, on every 3rd turn".
static func _tactic_text(tactic: Tactic) -> String:
	var line := "`%s`" % tactic.move.id
	if tactic.move.target == Move.Target.ENEMY:
		line += " at whoever on your side has the least HP" if tactic.aim == Tactic.Aim.WEAKEST else " at whoever on your side acts first"
	var when: PackedStringArray = []
	if tactic.every > 1:
		when.append("on every %s turn" % _ordinal(tactic.every))
	if tactic.hp_under > 0:
		when.append("while it has under %d%% of its HP" % tactic.hp_under)
	line += (", " + " and ".join(when)) if not when.is_empty() else ", otherwise"
	return line


static func _ordinal(n: int) -> String:
	match n:
		2: return "2nd"
		3: return "3rd"
	return "%dth" % n


## A unit of this kind with a body drawn from EXAMPLE_SEED.
static func _example(def: UnitDef) -> Combatant:
	var unit := Combatant.new("e1", def, 1, def.stats.hp, [])
	var rng := RandomNumberGenerator.new()
	rng.seed = EXAMPLE_SEED
	unit.reroll_body(rng)
	return unit


## A body as the student's fields hold it: `enemy.values` and `enemy.target`, or a chain from `enemy.head`,
## a node a line.
static func _format_body(body: Dictionary) -> String:
	var lines: PackedStringArray = []
	if not body.has("nodes"):
		lines.append("enemy.values: %s" % ", ".join(body.values.map(func(v: Variant) -> String: return str(int(v)))))
		if body.has("target"):
			lines.append("enemy.target: %d" % int(body.target))
		return "\n".join(lines)
	var seen := {}
	var at: Variant = body.head
	while at != null and not seen.has(at):
		seen[at] = true
		var node: Dictionary = body.nodes[at]
		lines.append("%s: value %d, next %s" % [at, int(node.value), "null" if node.next == null else node.next])
		at = node.next
	return "\n".join(lines)


static func _java_literal(value: Variant) -> String:
	if value == null:
		return "null"
	return JSON.stringify(Problem.normalized(value))


## Replaces each pair of `mark` in `line` with `open` and `close`; an unpaired mark stays as it is.
static func _inline(line: String, mark: String, open: String, close: String) -> String:
	var parts := line.split(mark)
	if parts.size() < 3:
		return line
	var out := parts[0]
	var paired := (parts.size() - 1) / 2 * 2  # marks that have a partner; an odd last one stays text
	for i in range(1, parts.size()):
		if i <= paired:
			out += (open if i % 2 == 1 else close) + parts[i]
		else:
			out += mark + parts[i]
	return out
