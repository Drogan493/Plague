class_name LumenBackground
extends Node2D
## The blood plasma behind everything: darker near the walls, lighter down the middle of the vessel,
## which gives the tube a rounded, 3D feel.

var world := Rect2()
var plasma_color := Color(0.30, 0.03, 0.07)


func _draw() -> void:
	var x0 := world.position.x - 1500.0
	var x1 := world.end.x + 1500.0
	var top := world.position.y - 200.0
	var bottom := world.end.y + 200.0
	var mid := (world.position.y + world.end.y) * 0.5
	var edge_c := plasma_color.darkened(0.5)
	var mid_c := plasma_color.lightened(0.2)

	draw_polygon(
		PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, mid), Vector2(x0, mid)]),
		PackedColorArray([edge_c, edge_c, mid_c, mid_c])
	)
	draw_polygon(
		PackedVector2Array([Vector2(x0, mid), Vector2(x1, mid), Vector2(x1, bottom), Vector2(x0, bottom)]),
		PackedColorArray([mid_c, mid_c, edge_c, edge_c])
	)
