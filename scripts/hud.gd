class_name Hud
extends Control
## Crosshair, hit marker and score.

var gap := 10.0                                  ## crosshair opening in pixels
var show_cross := true
var _mark := 0.0
var _text := ""

func hit(points: int) -> void:
	_mark = 1.0; _text = str(points) if points > 0 else "0"

func _process(delta: float) -> void:
	_mark = move_toward(_mark, 0.0, delta * 1.6); queue_redraw()

func _draw() -> void:
	var c := size / 2.0; var col := Color(1, 1, 1, 0.8)
	if show_cross:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + 9.0), Color(0, 0, 0, 0.5), 4.0); draw_line(c + d * gap, c + d * (gap + 9.0), col, 2.0)
	if _mark > 0.0:
		var m := Color(1, 0.35, 0.25, _mark)
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + d * 9.0, c + d * 17.0, m, 2.5)
		draw_string(ThemeDB.fallback_font, c + Vector2(28, -20 - 20 * (1.0 - _mark)), "+" + _text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 0.9, 0.5, _mark))
