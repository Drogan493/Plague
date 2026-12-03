class_name LumenBackground
extends Node2D
## The fluid behind everything: a little darker near the walls and lighter down the middle,
## which gives the tube a rounded, 3D feel.

var world := Rect2()
var plasma_color := Color(0.99, 0.76, 0.68)
var edge_darken := 0.16
var center_lighten := 0.12


func _draw() -> void:
	var x0 := world.position.x - 1500.0
	var x1 := world.end.x + 1500.0
	var top := world.position.y - 200.0
	var bottom := world.end.y + 200.0
	var mid := (world.position.y + world.end.y) * 0.5
	var edge_c := plasma_color.darkened(edge_darken)
	var mid_c := plasma_color.lightened(center_lighten)

	draw_polygon(
		PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, mid), Vector2(x0, mid)]),
		PackedColorArray([edge_c, edge_c, mid_c, mid_c])
	)
	draw_polygon(
		PackedVector2Array([Vector2(x0, mid), Vector2(x1, mid), Vector2(x1, bottom), Vector2(x0, bottom)]),
		PackedColorArray([mid_c, mid_c, edge_c, edge_c])
	)
