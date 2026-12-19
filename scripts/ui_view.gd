class_name UiView
extends Node2D
## メニュー・ゴール演出・結果画面の見た目だけを担当する。
## 文字は英数字のみ(日本語フォントを同梱するまでの暫定)。難易度などは星の数や図形で伝える。

const SCREEN := Rect2(0.0, 0.0, 1280.0, 720.0)

## "menu" / "play" / "goal" / "extra" / "over"
var mode := "menu"
## "win" / "lose" / "draw"
var result := "win"
var last_scorer_is_player := true
var menu_buttons: Array[Rect2] = []
var over_buttons: Array[Rect2] = []


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	match mode:
		"menu":
			_draw_menu()
		"goal":
			_draw_goal()
		"extra":
			_draw_extra()
		"over":
			_draw_over()


func _draw_menu() -> void:
	draw_rect(SCREEN, Palette.OVERLAY)
	_text("HOCKEY", Vector2(640.0, 220.0), 150, Color.WHITE)
	for i in menu_buttons.size():
		var rect := menu_buttons[i]
		_draw_button(rect)
		var stars := i + 1
		var spacing := 78.0
		var first_x := rect.get_center().x - spacing * (stars - 1) / 2.0
		for s in stars:
			var c := Vector2(first_x + spacing * s, rect.get_center().y)
			draw_colored_polygon(_star_points(c, 36.0), Palette.BUTTON_ICON)


func _draw_goal() -> void:
	draw_rect(SCREEN, Color(0.0, 0.0, 0.0, 0.2))
	var color := Palette.PLAYER if last_scorer_is_player else Palette.CPU
	_text("GOAL!", Vector2(640.0, 360.0), 170, color.lightened(0.15))


func _draw_extra() -> void:
	draw_rect(SCREEN, Color(0.0, 0.0, 0.0, 0.25))
	_text("EXTRA!", Vector2(640.0, 360.0), 170, Palette.WIN)


func _draw_over() -> void:
	draw_rect(SCREEN, Palette.OVERLAY)
	match result:
		"win":
			_text("WIN!", Vector2(640.0, 270.0), 190, Palette.WIN)
		"lose":
			_text("LOSE", Vector2(640.0, 270.0), 190, Palette.LOSE)
		_:
			_text("DRAW", Vector2(640.0, 270.0), 190, Color.WHITE)
	if over_buttons.size() < 2:
		return

	# もういちど(再生マーク)
	var again := over_buttons[0]
	_draw_button(again)
	var a := again.get_center()
	draw_colored_polygon(
		PackedVector2Array([a + Vector2(-26.0, -40.0), a + Vector2(-26.0, 40.0), a + Vector2(40.0, 0.0)]),
		Palette.BUTTON_ICON
	)

	# メニューへ(おうちマーク)
	var home := over_buttons[1]
	_draw_button(home)
	var h := home.get_center()
	draw_colored_polygon(
		PackedVector2Array([h + Vector2(0.0, -44.0), h + Vector2(-50.0, -2.0), h + Vector2(50.0, -2.0)]),
		Palette.BUTTON_ICON
	)
	draw_rect(Rect2(h + Vector2(-34.0, -2.0), Vector2(68.0, 44.0)), Palette.BUTTON_ICON)


func _draw_button(rect: Rect2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.BUTTON
	box.set_corner_radius_all(32)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	box.shadow_size = 8
	box.shadow_offset = Vector2(0.0, 6.0)
	draw_style_box(box, rect)


func _star_points(center: Vector2, outer_radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 10:
		var r := outer_radius if i % 2 == 0 else outer_radius * 0.45
		var angle := -PI / 2.0 + i * PI / 5.0
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


func _text(text: String, center: Vector2, size: int, color: Color) -> void:
	var width := 900.0
	draw_string(
		ThemeDB.fallback_font,
		Vector2(center.x - width / 2.0, center.y + size * 0.35),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		width,
		size,
		color
	)
