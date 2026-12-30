class_name Hud
extends Control
## Crosshair, hit marker, score, ammunition and key hints.

var gap := 10.0                                  ## crosshair opening in pixels
var show_cross := true
var cross := true                                ## settings
var hints := true
var score := ""
var ammo := ""
var ammo_low := false
var hint_lines: Array = []                       ## [[key, text]]
var notice: Array = []                           ## lines at the top left, e.g. missing files
var _mark := 0.0
var _text := ""

static func fa(s: String) -> String:
	for i in 10: s = s.replace(str(i), String.chr(0x06F0 + i))
	return s

func hit(points: int) -> void:
	_mark = 1.0; _text = fa(str(points))

func _process(delta: float) -> void:
	_mark = move_toward(_mark, 0.0, delta * 1.6); queue_redraw()

func _say(at: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, wide := -1.0) -> void:
	var f := ThemeDB.fallback_font
	draw_string_outline(f, at, s, align, wide, px, 6, Color(0, 0, 0, 0.55 * col.a)); draw_string(f, at, s, align, wide, px, col)

func _draw() -> void:
	var c := size / 2.0; var col := Color(1, 1, 1, 0.8)
	if show_cross and cross:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + 9.0), Color(0, 0, 0, 0.5), 4.0); draw_line(c + d * gap, c + d * (gap + 9.0), col, 2.0)
	if _mark > 0.0:
		var m := Color(1, 0.35, 0.25, _mark)
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + d * 9.0, c + d * 17.0, m, 2.5)
		_say(c + Vector2(28, -20 - 20 * (1.0 - _mark)), "+" + _text, 30, Color(1, 0.9, 0.5, _mark))
	_say(Vector2(size.x - 640, 52), score, 26, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 610)
	for i in notice.size(): _say(Vector2(30, 52 + 30 * i), notice[i], 21, Color(1, 0.8, 0.45))
	if ammo != "": _say(Vector2(30, size.y - 34), ammo, 44, Color(1, 0.45, 0.35) if ammo_low else Color.WHITE)
	if hints:
		var y := size.y - 34.0 - 40.0 * (hint_lines.size() - 1)
		for h: Array in hint_lines:
			var w := maxf(ThemeDB.fallback_font.get_string_size(h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 20, 34)
			var box := Rect2(size.x - 30 - w, y - 24, w, 32)
			draw_rect(box, Color(0, 0, 0, 0.55)); draw_rect(box, Color(1, 1, 1, 0.55), false, 1.5)
			draw_string(ThemeDB.fallback_font, Vector2(box.position.x, y - 1), h[0], HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color.WHITE)
			_say(Vector2(box.position.x - 412, y), h[1], 21, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 400); y += 40.0
