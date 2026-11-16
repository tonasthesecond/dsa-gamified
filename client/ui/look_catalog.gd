class_name LookCatalog
extends RefCounted
## Turns the 1-bit text sprites in content/art/ into white textures, keyed like the events.

const INK := "#"

static var _cache: Dictionary = {}  # path -> Texture2D, or null when missing


# --- Lookups ---

## The 16×16 sprite for a UnitDef name ("Slime"), or null when it has none.
static func unit(unit_name: String) -> Texture2D:
	return _texture("art/units/%s.txt" % unit_name.to_lower().replace(" ", "_"))


## The 8×8 icon for a Move id ("attack"), or null when it has none.
static func icon(move_id: String) -> Texture2D:
	return _texture("art/icons/%s.txt" % move_id)


# --- Parsing ---

## Reads a text sprite: `#` is white ink, anything else transparent; null when empty.
static func parse(text: String) -> Image:
	var rows := PackedStringArray()
	for line in text.split("\n"):
		if not line.strip_edges().is_empty():
			rows.append(line.strip_edges())
	if rows.is_empty():
		return null
	var width := 0
	for row in rows:
		width = maxi(width, row.length())
	var image := Image.create_empty(width, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == INK:
				image.set_pixel(x, y, Color.WHITE)
	return image


## Forgets every texture, so the next lookup reads the files again (after Content reloads).
static func clear() -> void:
	_cache.clear()


static func _texture(relative: String) -> Texture2D:
	if not _cache.has(relative):
		var texture: Texture2D = null
		var image := parse(Content.read_text(relative))
		if image:
			texture = ImageTexture.create_from_image(image)
		_cache[relative] = texture
	return _cache[relative]
