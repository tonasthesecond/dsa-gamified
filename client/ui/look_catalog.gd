class_name LookCatalog
extends RefCounted
## Turns the text sprites in content/art/ into textures, keyed like the events: `#` is white ink,
## `.` empty, and any other character a colour from art/palette.txt (or the sprite's own
## `<char>=#rrggbb` lines above its grid).

const INK := "#"
const PALETTE_FILE := "art/palette.txt"
## How much of a tint's saturation a coloured sprite keeps (its own colours carry who it is).
const PALETTE_TINT_SATURATION := 0.25

static var _cache: Dictionary = {}  # path -> Texture2D, or null when missing
static var _palette: Dictionary = {}  # char -> Color, read once per reload
static var _palette_read := false
static var _entry := RegEx.create_from_string("^(\\S)=#?([0-9a-fA-F]{6})\\b")


# --- Lookups ---

## The 16×16 sprite for a UnitDef name ("Slime"), or null when it has none.
static func unit(unit_name: String) -> Texture2D:
	return _texture("art/units/%s.txt" % unit_name.to_lower().replace(" ", "_"))


## The 8×8 icon for a Move id ("attack") or a status ("poison"), or null when it has none.
static func icon(move_id: String) -> Texture2D:
	return _texture("art/icons/%s.txt" % move_id)


## True when a texture from here has colours of its own (not only white ink).
static func is_coloured(texture: Texture2D) -> bool:
	return texture != null and texture.get_meta("coloured", false)


## The modulate that tints `texture` toward `color`: the colour itself on a 1-bit sprite, a pale cast
## of it (same brightness) on a coloured one, so its own colours still show.
static func tint_for(texture: Texture2D, color: Color) -> Color:
	if not is_coloured(texture):
		return color
	return Color.from_hsv(color.h, color.s * PALETTE_TINT_SATURATION, color.v, color.a)


# --- Parsing ---

## Reads a text sprite into an image (null when empty); `palette` adds to or overrides the shared one.
static func parse(text: String, palette: Dictionary = {}) -> Image:
	var colours := shared_palette().duplicate()
	colours.merge(palette, true)
	var rows := PackedStringArray()
	for line in text.split("\n"):
		var row := line.strip_edges()
		if row.is_empty():
			continue
		var entry := _entry.search(row)
		if entry:
			colours[entry.get_string(1)] = Color.html(entry.get_string(2))
		else:
			rows.append(row)
	if rows.is_empty():
		return null
	var width := 0
	for row in rows:
		width = maxi(width, row.length())
	var image := Image.create_empty(width, rows.size(), false, Image.FORMAT_RGBA8)
	var coloured := false
	for y in rows.size():
		for x in rows[y].length():
			var ch := rows[y][x]
			if ch == INK:
				image.set_pixel(x, y, Color.WHITE)
			elif colours.has(ch):
				image.set_pixel(x, y, colours[ch])
				coloured = true
	image.set_meta("coloured", coloured)
	return image


## The shared colours from art/palette.txt, char -> Color.
static func shared_palette() -> Dictionary:
	if not _palette_read:
		_palette_read = true
		_palette.clear()
		for line in Content.read_text(PALETTE_FILE).split("\n"):
			var entry := _entry.search(line.strip_edges())
			if entry and entry.get_string(1) != INK:
				_palette[entry.get_string(1)] = Color.html(entry.get_string(2))
	return _palette


## Forgets every texture and the palette, so the next lookup reads the files again (after Content reloads).
static func clear() -> void:
	_cache.clear()
	_palette_read = false


static func _texture(relative: String) -> Texture2D:
	if not _cache.has(relative):
		var texture: Texture2D = null
		var image := parse(Content.read_text(relative))
		if image:
			texture = ImageTexture.create_from_image(image)
			texture.set_meta("coloured", image.get_meta("coloured", false))
		_cache[relative] = texture
	return _cache[relative]
