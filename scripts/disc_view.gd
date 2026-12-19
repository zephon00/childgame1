class_name DiscView
extends Node2D
## 円盤(パック・マレット)の見た目だけを担当する。
## 画像に差し替えるときは、このスクリプトの _draw() を Sprite2D などに置き換える。

var radius := 30.0
var body_color := Color.WHITE
var rim_color := Color.BLACK


func setup(new_radius: float, body: Color, rim: Color) -> void:
	radius = new_radius
	body_color = body
	rim_color = rim
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, rim_color)
	draw_circle(Vector2.ZERO, radius * 0.82, body_color)
	draw_circle(Vector2.ZERO, radius * 0.38, rim_color)
	draw_circle(Vector2.ZERO, radius * 0.26, body_color.lightened(0.25))
