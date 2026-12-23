class_name JavaHighlighter
extends CodeHighlighter
## Colours Java in the code editor: keywords, types, strings, numbers, comments and method calls.

const KEYWORD := Color(1.0, 0.62, 0.45)
const TYPE := Color(0.55, 0.85, 0.95)
const STRING := Color(0.7, 0.9, 0.55)
const NUMBER := Color(0.85, 0.7, 1.0)
const COMMENT := Color(0.5, 0.52, 0.58)
const CALL := Color(1.0, 0.85, 0.45)
const SYMBOL := Color(0.75, 0.75, 0.8)
const TEXT := Color(0.9, 0.9, 0.92)

const KEYWORDS := ["abstract", "break", "case", "catch", "class", "continue", "default", "do", "else",
	"extends", "final", "finally", "for", "if", "implements", "import", "instanceof", "interface", "new",
	"package", "private", "protected", "public", "return", "static", "super", "switch", "this", "throw",
	"throws", "try", "var", "while", "true", "false", "null"]
const TYPES := ["boolean", "byte", "char", "double", "float", "int", "long", "short", "void", "String",
	"Object", "Integer", "Long", "Double", "Boolean", "List", "ArrayList", "LinkedList", "Map", "HashMap",
	"Set", "HashSet", "Deque", "ArrayDeque", "Queue", "PriorityQueue", "Math", "Strategy", "Player", "Command", "Unit", "Node", "Knot", "Arrays", "Collections"]


func _init() -> void:
	number_color = NUMBER
	symbol_color = SYMBOL
	function_color = CALL
	member_variable_color = TEXT
	for word in KEYWORDS:
		add_keyword_color(word, KEYWORD)
	for word in TYPES:
		add_keyword_color(word, TYPE)
	add_color_region("\"", "\"", STRING)
	add_color_region("'", "'", STRING)
	add_color_region("//", "", COMMENT, true)
	add_color_region("/*", "*/", COMMENT)
