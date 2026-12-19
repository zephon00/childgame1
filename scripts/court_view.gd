class_name CourtView
extends Node2D
## コートと得点表示の見た目だけを担当する。パックやマレットより下の層に描かれる。

const LEFT_EDGE := 12.0
const RIGHT_EDGE := 1268.0
const WALL_WIDTH := 16.0

var rink := Rect2()
var goal_height := 240.0
var score_player := 0
var score_cpu := 0
var corner := 90.0
var time_left := 0.0
var time_total := 1.0
var overtime := false


func setup(new_rink: Rect2, new_goal_height: float, new_corner: float) -> void:
	rink = new_rink
	goal_height = new_goal_height
	corner = new_corner
	queue_redraw()


func set_time(new_time_left: float, new_time_total: float, is_overtime: bool) -> void:
	time_left = new_time_left
	time_total = new_time_total
	overtime = is_overtime
	queue_redraw()


func set_score(player: int, cpu: int) -> void:
	score_player = player
	score_cpu = cpu
	queue_redraw()


func _draw() -> void:
	var center := rink.get_center()
	var goal_top := center.y - goal_height / 2.0

	# 壁と氷
	draw_rect(rink.grow(WALL_WIDTH), Palette.WALL)
	draw_rect(rink, Palette.ICE)

	# 斜めに切った4つの角(壁の色で三角形をかぶせる)
	var corners := [
		[rink.position, 1.0, 1.0],
		[Vector2(rink.end.x, rink.position.y), -1.0, 1.0],
		[Vector2(rink.position.x, rink.end.y), 1.0, -1.0],
		[rink.end, -1.0, -1.0],
	]
	for c in corners:
		var origin: Vector2 = c[0]
		var sx: float = c[1]
		var sy: float = c[2]
		draw_colored_polygon(
			PackedVector2Array([origin, origin + Vector2(sx * corner, 0.0), origin + Vector2(0.0, sy * corner)]),
			Palette.WALL
		)

	# センターラインとサークル
	draw_line(Vector2(center.x, rink.position.y), Vector2(center.x, rink.end.y), Palette.LINE, 6.0)
	draw_arc(center, 90.0, 0.0, TAU, 64, Palette.LINE, 6.0)
	draw_circle(center, 10.0, Palette.LINE)

	# ゴール前の半円
	var crease := goal_height / 2.0 + 20.0
	draw_arc(Vector2(rink.position.x, center.y), crease, -PI / 2.0, PI / 2.0, 48, Palette.PLAYER, 5.0)
	draw_arc(Vector2(rink.end.x, center.y), crease, PI / 2.0, PI * 1.5, 48, Palette.CPU, 5.0)

	# 得点(大きなうすい数字と、先取点までの丸)
	_draw_score(center)

	# ゴール(壁をあけて、色つきのくぼみにする)
	var left_w := rink.position.x - LEFT_EDGE
	draw_rect(Rect2(LEFT_EDGE - 4.0, goal_top - 8.0, left_w + 4.0, goal_height + 16.0), Palette.WALL)
	draw_rect(Rect2(LEFT_EDGE, goal_top, left_w, goal_height), Palette.PLAYER_DARK)
	var right_w := RIGHT_EDGE - rink.end.x
	draw_rect(Rect2(rink.end.x, goal_top - 8.0, right_w + 4.0, goal_height + 16.0), Palette.WALL)
	draw_rect(Rect2(rink.end.x, goal_top, right_w, goal_height), Palette.CPU_DARK)


func _draw_score(center: Vector2) -> void:
	var player_color := Palette.PLAYER
	player_color.a = 0.28
	var cpu_color := Palette.CPU
	cpu_color.a = 0.28
	_draw_centered_text(str(score_player), Vector2(center.x - 200.0, center.y + 78.0), 220, player_color)
	_draw_centered_text(str(score_cpu), Vector2(center.x + 200.0, center.y + 78.0), 220, cpu_color)

	_draw_time_bar(center)


## 残り時間のバー。最後の10秒はオレンジ、延長戦は金色になる
func _draw_time_bar(center: Vector2) -> void:
	var width := 460.0
	var height := 16.0
	var frame := Rect2(center.x - width / 2.0, rink.position.y + 18.0, width, height)
	draw_rect(frame, Palette.LINE)
	var fraction := clampf(time_left / time_total, 0.0, 1.0)
	var color := Palette.PLAYER
	if overtime:
		color = Palette.WIN
	elif time_left <= 10.0:
		color = Palette.PUCK_RIM
	draw_rect(Rect2(frame.position, Vector2(width * fraction, height)), color)


func _draw_centered_text(text: String, baseline_center: Vector2, size: int, color: Color) -> void:
	var width := 400.0
	draw_string(
		ThemeDB.fallback_font,
		Vector2(baseline_center.x - width / 2.0, baseline_center.y),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		width,
		size,
		color
	)
