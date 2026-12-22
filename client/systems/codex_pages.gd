class_name CodexPages
extends RefCounted
## The Codex's pages, built from content: the written ones in content/codex/, every move on one page and
## each on its own (a monster's own moves once it is met), and a page per monster met. Pages are {id, group, title, text}, `text` in BBCode for a RichTextLabel.

const BASICS := "Basics"
const MONSTERS := "Monsters"
const MOVES := "Moves"
## Example ids for a move's example call, enemies and allies.
const EXAMPLE_ENEMIES: Array[String] = ["e1", "e2", "e3", "e4"]
const EXAMPLE_ALLIES: Array[String] = ["knight", "cleric", "mira"]
## The written pages and "moves" in the order the Codex lists them; other content/codex/*.txt files follow.
const ORDER := ["strategy", "functions", "recipes", "state", "moves", "java"]
const CODE_COLOR := "#bfe0ff"
const HEADING_COLOR := "#ffd94d"
## The Copy link after each code block.
const COPY_COLOR := "#9a9aa8"
## What each kind of body is, by the Body script's class name.
const BODY_KINDS := {
	"ArrayBody": "an array: `values`, a list of distinct whole numbers.",
	"SortedArrayBody": "a sorted array: `values`, distinct whole numbers in increasing order, and `target`, one of them.",
	"LinkedListBody": "a singly linked list: `head` is the first node's id, and `nodes` maps each id to `{value, next}`. The table is not in list order, and `next` is `null` at the tail.",
	"CyclicListBody": "a linked list whose tail may point back to an earlier node, so following `next` can go round forever. When it does, no `next` is `null`.",
}
## The seed the example bodies are drawn with, so a page reads the same every time.
const EXAMPLE_SEED := 7
## A link in the markup: {{page id|text}}, such as {{move:heal|Heal}}, {{state|The state}} or {{state#rules|rules}}
## (a heading on that page, by its anchor()).
static var LINK := RegEx.create_from_string("\\{\\{([a-z_]+(?::[a-z0-9_]+)?(?:#[a-z0-9_]+)?)\\|([^}|]+)\\}\\}")


## Every page the player can open: the basics, then a page per monster `is_met.call(unit_id)` accepts.
static func all(is_met: Callable) -> Array[Dictionary]:
	var pages: Array[Dictionary] = []
	var written := Content.list("codex", "txt")
	var ids: Array = ORDER.duplicate()
	for file in written:
		if not file.get_basename() in ids:
			ids.append(file.get_basename())
	var met: Array = monsters().filter(func(def: UnitDef) -> bool: return is_met.call(def.id))
	var players := player_moves()
	var moves := Content.moves()
	moves.sort_custom(func(a: Move, b: Move) -> bool: return a.name < b.name)
	var shown := moves.filter(func(move: Move) -> bool:
		return move in players or met.any(func(def: UnitDef) -> bool: return move in def.moves))
	for id: String in ids:
		var found := moves_page(shown) if id == "moves" else written_page(id)
		if not found.is_empty():
			pages.append(found)
	for move: Move in shown:
		pages.append(move_page(move))
	for def in monsters():
		if is_met.call(def.id):
			pages.append(unit_page(def))
	return pages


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
static func written_page(id: String) -> Dictionary:
	var source := Content.read_text("codex/%s.txt" % id)
	if source.is_empty():
		return {}
	var lines := source.split("\n")
	var title := id.capitalize()
	if lines.size() > 0 and lines[0].begins_with("# "):
		title = lines[0].substr(2).strip_edges()
		lines.remove_at(0)
	return page(id, BASICS, title, "\n".join(lines))


## Every move, with who it hits, what it costs and takes, and whether it can crit; the name of each in
## `linked` (those with a page of their own) links to that page.
static func moves_page(linked: Array = []) -> Dictionary:
	var moves := Content.moves()
	moves.sort_custom(func(a: Move, b: Move) -> bool: return a.name < b.name)
	var text := "Use a move by its id: `Command.use(\"attack\")`. A unit can only use the moves in its own `moves` list. Each move also has its own page, under Moves, with an example.\n"
	for move: Move in moves:
		var title := link(move_page_id(move.id), move.name) if move in linked else move.name
		text += "\n## %s (`%s`)\n%s\n%s\n" % [title, move.id, move.description, _move_facts(move)]
	return page("moves", BASICS, "Moves", text)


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


## One move's page: what it does, who it hits, what it costs, who knows it, and the Command that uses it.
static func move_page(move: Move) -> Dictionary:
	var text := "%s\n\n## At a glance\n- Targets: %s\n" % [move.description, _targets_text(move)]
	var costs: PackedStringArray = []
	for resource: String in move.cost:
		costs.append("%d %s from your kit" % [int(move.cost[resource]), resource])
	text += "- Cost: %s\n" % (", ".join(costs) if not costs.is_empty() else "nothing")
	if not move.args.is_empty():
		text += "- Args: %s, after the targets with `.args(...)`\n" % ", ".join(move.args)
	text += "- Crits: %s\n" % ("yes, with `.crit(...)` on a monster with a body" if not move.crit_effects.is_empty() else "no")
	if move.skill != null:
		text += "- Its question: %s\n" % move.skill.description
	var shared := Content.level_ids().any(func(id: String) -> bool: return move in Content.level(id).shared_moves)
	var knowers: PackedStringArray = []
	for def: UnitDef in Content.units():
		if move in def.moves:
			knowers.append(def.name)
	text += "- Known by: %s\n" % ("every unit" if shared else ", ".join(knowers))
	text += "\n## Using it\n```\nreturn %s;\n```\n" % example_call(move)
	if not move in player_moves():
		text += "\nOnly monsters use this one. You see it coming as their `intent`, such as `\"%s\"`.\n" % \
			Combatant.command(move, [Combatant.new("knight", Content.unit("knight"), 0, 1, [])])
	return page(move_page_id(move.id), MOVES, move.name, text)


## The Command that uses a move on example ids, with example args and, for a move that can crit, a crit.
static func example_call(move: Move) -> String:
	var call := "Command.use(\"%s\")" % move.id
	var ids: Array[String] = EXAMPLE_ENEMIES if move.target == Move.Target.ENEMY else EXAMPLE_ALLIES
	if move.target_count() > 0:
		var named := ids.slice(0, mini(move.target_count(), ids.size()))
		call += ".at(%s)" % ", ".join(named.map(func(id: String) -> String: return "\"%s\"" % id))
	if not move.args.is_empty():
		call += ".args(%s)" % ", ".join(move.args.map(func(kind: String) -> String: return "\"e1\"" if kind == "id" else "0"))
	if not move.crit_effects.is_empty():
		call += ".crit(4)"
	return call


## A monster's page: its numbers and moves, its body with an example, its crit and that example's answer,
## and content/codex/units/<id>.txt if there is one.
static func unit_page(def: UnitDef) -> Dictionary:
	var stats := def.stats
	var text := "hp %d · strength %d · speed %d" % [stats.hp, stats.strength, stats.speed]
	if stats.magic > 0:
		text += " · magic %d" % stats.magic
	text += "\n\n## Moves\n"
	for move in def.moves:
		text += "- **%s** (`%s`): %s\n" % [link(move_page_id(move.id), move.name), move.id, move.description]
	if not def.tactics.is_empty():
		text += "\n## How it fights\nIt telegraphs the first of these that holds each turn:\n"
		for tactic in def.tactics:
			text += "- %s\n" % _tactic_text(tactic)
		text += "A unit with `taunt` in its `statuses` draws every move it aims at your side.\n"
	if def.body != null:
		var kind: String = def.body.get_script().get_global_name()
		text += "\n## Its body\nIn the state, `body` is %s\n" % BODY_KINDS.get(kind, "a data structure.")
		var example := _example(def)
		text += "\nFor example:\n```\n%s\n```\n" % _format_body(example.body_value)
		if def.crit != null:
			var answer: Variant = def.crit.expected(null, null, example)
			text += "\n## Its crit: `%s`\n%s\n\nAnswer it with `.crit(...)` on a move aimed at it. In the example above the answer is `%s`: `Command.use(\"attack\").at(\"e1\").crit(%s)`. A right answer crits (an attack hits for 50%% more) and the body is drawn anew; a wrong one is just a normal hit.\n" % [
				def.crit.id, def.crit.description, JSON.stringify(answer), _java_literal(answer)]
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
## Each block ends in a Copy link, [url=copy:<n>], n counting the blocks from 0 (see code_blocks()).
static func to_bbcode(markup: String) -> String:
	var out: PackedStringArray = []
	var in_block := false
	var opening := ""  # a block's opening tags, put before its first line so no blank line shows
	var blocks := 0
	for raw in markup.split("\n"):
		var line := raw.replace("[", "[lb]")
		if raw.strip_edges().begins_with("```"):
			in_block = not in_block
			if in_block:
				opening = "[indent][color=%s][code]" % CODE_COLOR
			else:
				out.append(opening + "[/code][/color]   [url=copy:%d][color=%s]Copy[/color][/url][/indent]" % [blocks, COPY_COLOR])
				opening = ""
				blocks += 1
			continue
		if in_block:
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
			return "yourself; name no target"
		Move.Target.ALLY:
			return "one ally, or yourself" if move.max_targets == 1 else "up to %d allies" % move.max_targets
	if move.max_targets == 0:
		return "none named; its args say where it lands"
	return "one enemy" if move.max_targets == 1 else "up to %d enemies, in the order named" % move.max_targets


## A tactic as a line, such as "`cheap_shot` at the enemy with the least hp, on every 3rd turn".
static func _tactic_text(tactic: Tactic) -> String:
	var line := "`%s`" % tactic.move.id
	if tactic.move.target == Move.Target.ENEMY:
		line += " at the enemy with the least hp" if tactic.aim == Tactic.Aim.WEAKEST else " at the first enemy in turn order"
	var when: PackedStringArray = []
	if tactic.every > 1:
		when.append("on every %s turn" % _ordinal(tactic.every))
	if tactic.hp_under > 0:
		when.append("while under %d%% of its hp" % tactic.hp_under)
	line += (", " + " and ".join(when)) if not when.is_empty() else ", otherwise"
	return line


static func _ordinal(n: int) -> String:
	match n:
		2: return "2nd"
		3: return "3rd"
	return "%dth" % n


static func _move_facts(move: Move) -> String:
	var facts: PackedStringArray = []
	match move.target:
		Move.Target.SELF:
			facts.append("on yourself, no target")
		Move.Target.ALLY:
			facts.append("on %s" % ("an ally" if move.max_targets == 1 else "up to %d allies" % move.max_targets))
		_:
			facts.append("on %s" % ("an enemy" if move.max_targets == 1 else "up to %d enemies" % move.max_targets))
	if not move.args.is_empty():
		facts.append("args: %s" % ", ".join(move.args))
	for resource: String in move.cost:
		facts.append("costs %d %s" % [int(move.cost[resource]), resource])
	if not move.crit_effects.is_empty():
		facts.append("can crit")
	return " · ".join(facts)


## A unit of this kind with a body drawn from EXAMPLE_SEED.
static func _example(def: UnitDef) -> Combatant:
	var unit := Combatant.new("e1", def, 1, def.stats.hp, [])
	var rng := RandomNumberGenerator.new()
	rng.seed = EXAMPLE_SEED
	unit.reroll_body(rng)
	return unit


## A body as JSON, one top-level key a line and one entry a line inside a table such as `nodes`.
static func _format_body(body: Dictionary) -> String:
	var lines: PackedStringArray = []
	for key: String in body:
		var value: Variant = body[key]
		if value is Dictionary and not value.is_empty() and value.values()[0] is Dictionary:
			var rows: PackedStringArray = []
			for entry: String in value:
				rows.append("    %s: %s" % [JSON.stringify(entry), JSON.stringify(Problem.normalized(value[entry]), "", false)])
			lines.append("  %s: {\n%s\n  }" % [JSON.stringify(key), ",\n".join(rows)])
		else:
			lines.append("  %s: %s" % [JSON.stringify(key), JSON.stringify(Problem.normalized(value), "", false)])
	return "{\n%s\n}" % ",\n".join(lines)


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
