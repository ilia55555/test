class_name Radio
extends Control
## Radio talk: lines come from radio/lines.txt and are shown as subtitles at the bottom of the screen.

const TINT := {"COMMAND": Color("ffb84d"), "ASSIST": Color("6fd8ff"), "ENEMY": Color("ff8a7a")}
const ROLE := {"COMMAND": "فرمانده", "ASSIST": "دیدبان", "ENEMY": "دشمن"}
static var cast := {}
static var lines := {}                           ## event -> variants, each a list of [speaker, text]

var queue: Array = []
var cur: Array = []
var _t := 0.0
var _bars := 0.0
var _bold: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
var _thin: Font = preload("res://assets/fonts/Vazirmatn-Medium.ttf")

static func setup() -> void:
	if cast: return
	var ev := ""
	for raw in FileAccess.get_file_as_string("res://radio/lines.txt").split("\n"):
		var l := raw.strip_edges()
		if l == "" or l.begins_with("#"): continue
		if l.begins_with("["):
			ev = l.trim_prefix("[").trim_suffix("]")
			if ev != "cast": lines[ev] = [[]]
		elif ev == "cast": cast[l.get_slice("=", 0).strip_edges()] = l.get_slice("=", 1).strip_edges()
		elif l == "---": lines[ev].append([])
		elif ":" in l: lines[ev][-1].append([l.get_slice(":", 0).strip_edges(), l.substr(l.find(":") + 1).strip_edges()])

func _ready() -> void: setup(); mouse_filter = MOUSE_FILTER_IGNORE

func clear() -> void: queue.clear(); cur = []; _t = 0.0; queue_redraw()

## `now`: push aside what has not been said yet.
func say(ev: String, now := true) -> void:
	if not lines.has(ev): push_warning("no radio lines: " + ev); return
	if now: queue.clear()
	elif cur or queue: return
	queue.append_array(lines[ev].pick_random())

func _process(delta: float) -> void:
	_t -= delta; _bars += delta
	if _t <= 0.0:
		if cur: cur = []; _t = 0.35
		elif queue: cur = queue.pop_front(); _t = 1.6 + cur[1].length() * 0.062; Snd.once("radio", "Voice", -4.0)
	queue_redraw()

func _draw() -> void:
	if cur.is_empty() or not Data.values.subs: return
	var a := clampf(_t * 4.0, 0.0, 1.0); var col := Color(TINT.get(cur[0], Color.WHITE), a); var w := 760.0; var c := Vector2(size.x / 2, size.y - 172)
	var tp := TextParagraph.new(); tp.direction = TextServer.DIRECTION_RTL; tp.alignment = HORIZONTAL_ALIGNMENT_CENTER; tp.width = w; tp.add_string(cur[1], _thin, 22)
	var h := tp.get_size().y; var on := Color(0.01, 0.025, 0.04, 0.62 * a); var off := Color(on, 0.0); var xs := [c.x - 450, c.x - 260, c.x + 260, c.x + 450]
	for i in 3:
		var l := off if i == 0 else on; var r := off if i == 2 else on
		draw_polygon(PackedVector2Array([Vector2(xs[i], c.y - 20), Vector2(xs[i + 1], c.y - 20), Vector2(xs[i + 1], c.y + h + 26), Vector2(xs[i], c.y + h + 26)]), PackedColorArray([l, r, r, l]))
	var nm: String = cast.get(cur[0], cur[0]); var nw := _bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x; var rl: String = ROLE.get(cur[0], ""); var rw := _thin.get_string_size(rl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x; var x := c.x - (nw + rw + 48) / 2
	for i in 4:
		var b := (4 + 10 * absf(sin(_bars * (7 + i * 2.3) + i * 1.7))) if _t > 0.5 else 3.0
		draw_rect(Rect2(x + i * 6, c.y + 6 - b, 3.5, b), col)
	draw_string(_bold, Vector2(x + 32, c.y + 6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col); draw_string(_thin, Vector2(x + 46 + nw, c.y + 5), rl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.6 * a))
	tp.draw_outline(get_canvas_item(), Vector2(c.x - w / 2, c.y + 12), 4, Color(0, 0, 0, 0.7 * a)); tp.draw(get_canvas_item(), Vector2(c.x - w / 2, c.y + 12), Color(1, 1, 1, a))
