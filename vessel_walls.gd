class_name VesselWalls
extends Node2D
## The top and bottom walls of the vessel. Only the part near the camera is drawn.
##  style 0 (bloodstream): flat, cartoony coral wall with dark outlines and little sparkles.
##  style 1 (lung): soft salmon tissue with gentle folds. Can "breathe" (swell outward).
##  style 3 (heart): dark red heart muscle with glowing conduction fibres that flash with every heartbeat.
##  style 2 (stomach): pink wall with rounded folds (rugae). Can churn (swell outward) like the lungs breathe.

var world := Rect2()
var wall_color := Color(0.94, 0.47, 0.42)
var edge_color := Color(0.5, 0.12, 0.15)  # outline color
var seed_value := 1
var style := 0
var breathing := false
var breath_period := 4.5
var time := 0.0
var cam_x := 0.0
var breath_off := 0.0
var half_view := 700.0  # how far either side of the camera to draw
var _line_cache := {}  # lines already built during this draw (several bands share the same edges)


func _ready() -> void:
	process_priority = 100


func _process(delta: float) -> void:
	time += delta
	var camera := get_viewport().get_camera_2d()
	if camera:
		cam_x = camera.get_screen_center_position().x
		half_view = get_viewport_rect().size.x * 0.5 / camera.zoom.x + 120.0
	queue_redraw()


func _breath() -> float:
	if style == 3:
		return Obstacle.beat_value(breath_period)  # heartbeat: lub-dub, then rest
	return 0.5 + 0.5 * sin(time * TAU / breath_period)  # 0 = exhaled, 1 = inhaled


func _wob(x: float) -> float:
	return sin(x * 0.012 + time * 0.8) * 10.0 + sin(x * 0.031) * 6.0 + breath_off


## `scallop` > 0 makes the line bumpy (rounded folds with sharp grooves, receding away from the blood).
func _line(x_lo: float, x_hi: float, edge_y: float, out: float, depth: float, wave: float = 0.0, scallop: float = 0.0) -> PackedVector2Array:
	var key := Vector4(depth, wave, scallop, out)
	if _line_cache.has(key):
		return _line_cache[key]
	var pts := PackedVector2Array()
	var step := 8.0 if scallop > 0.0 else 40.0
	var x := x_lo
	while x <= x_hi:
		var d := depth + sin(x * 0.02 + depth) * wave + scallop * (1.0 - absf(sin(x * 0.045)))
		pts.append(Vector2(x, edge_y + _wob(x) + out * d))
		x += step
	_line_cache[key] = pts
	return pts


func _band(x_lo: float, x_hi: float, edge_y: float, out: float, d0: float, d1: float, color: Color, s0: float = 0.0, s1: float = 0.0) -> void:
	var a := _line(x_lo, x_hi, edge_y, out, d0, 0.0, s0).duplicate()  # copies: we reverse and join them below
	var b := _line(x_lo, x_hi, edge_y, out, d1, 0.0, s1).duplicate()
	b.reverse()
	a.append_array(b)
	draw_colored_polygon(a, color)


func _draw() -> void:
	_draw_wall(true)
	_draw_wall(false)


func _draw_wall(top: bool) -> void:
	var out := -1.0 if top else 1.0  # direction pointing away from the blood, into the wall
	var edge_y := world.position.y if top else world.end.y
	var x_lo := snappedf(cam_x - half_view, 40.0)
	var x_hi := cam_x + half_view
	_line_cache.clear()

	# When the lungs inflate the walls swell outward (never into the player)
	breath_off = out * _breath() * 18.0 if breathing else 0.0

	if style == 1:
		_draw_lung_wall(out, edge_y, x_lo, x_hi)
	elif style == 2:
		_draw_stomach_wall(out, edge_y, x_lo, x_hi)
	elif style == 3:
		_draw_heart_wall(out, edge_y, x_lo, x_hi)
	else:
		_draw_blood_wall(out, edge_y, x_lo, x_hi)


func _draw_blood_wall(out: float, edge_y: float, x_lo: float, x_hi: float) -> void:
	# Tissue beyond the vessel, with big soft swirls
	_band(x_lo, x_hi, edge_y, out, 30.0, 450.0, wall_color.darkened(0.4))
	for k in 3:
		draw_polyline(_line(x_lo, x_hi, edge_y, out, 110.0 + k * 100.0, 40.0), Color(wall_color.darkened(0.6), 0.3), 36.0)

	# The wall itself, with a shine stripe
	_band(x_lo, x_hi, edge_y, out, 0.0, 30.0, wall_color)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 11.0), Color(1, 1, 1, 0.25), 5.0)

	# Twinkling sparkles on the wall
	var i0 := int(floor(x_lo / 90.0))
	for i in range(i0, i0 + 22):
		var sx := i * 90.0 + fmod(absf(i * 37.0), 40.0)
		var sy := edge_y + _wob(sx) + out * 11.0
		var al := 0.35 + 0.35 * sin(time * 2.0 + i)
		draw_line(Vector2(sx - 5.0, sy), Vector2(sx + 5.0, sy), Color(1, 1, 1, al), 2.0)
		draw_line(Vector2(sx, sy - 5.0), Vector2(sx, sy + 5.0), Color(1, 1, 1, al), 2.0)

	# Thick cartoon outlines
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 30.0), edge_color, 4.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), edge_color, 5.0)


func _draw_lung_wall(out: float, edge_y: float, x_lo: float, x_hi: float) -> void:
	# Soft salmon tissue with broad folds
	_band(x_lo, x_hi, edge_y, out, -4.0, 450.0, wall_color.darkened(0.25))
	for k in 4:
		draw_polyline(_line(x_lo, x_hi, edge_y, out, 40.0 + k * 60.0, 25.0), Color(wall_color.lightened(0.15), 0.28), 34.0)
	_band(x_lo, x_hi, edge_y, out, -4.0, 22.0, wall_color.lightened(0.05))
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), Color(1.0, 0.85, 0.8, 0.18), 14.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), edge_color, 3.0)


func _draw_stomach_wall(out: float, edge_y: float, x_lo: float, x_hi: float) -> void:
	# Deep tissue with big soft swirls
	_band(x_lo, x_hi, edge_y, out, 34.0, 450.0, wall_color.darkened(0.4))
	for k in 3:
		draw_polyline(_line(x_lo, x_hi, edge_y, out, 110.0 + k * 100.0, 40.0), Color(wall_color.darkened(0.6), 0.3), 36.0)

	# The muscular wall: its inner surface is a row of rounded folds with dark grooves between them
	_band(x_lo, x_hi, edge_y, out, 0.0, 34.0, wall_color, 12.0, 0.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 9.0, 0.0, 12.0), Color(1, 1, 1, 0.28), 5.0)  # shine on the folds

	# Thick cartoon outlines
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 34.0), edge_color, 4.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0, 0.0, 12.0), edge_color, 5.0)


func _draw_heart_wall(out: float, edge_y: float, x_lo: float, x_hi: float) -> void:
	var beat := _breath()

	# Deep muscle with big soft swirls
	_band(x_lo, x_hi, edge_y, out, 34.0, 450.0, wall_color.darkened(0.45))
	for k in 3:
		draw_polyline(_line(x_lo, x_hi, edge_y, out, 110.0 + k * 100.0, 40.0), Color(wall_color.darkened(0.6), 0.3), 36.0)

	# The heart wall, with muscle fibres running along it
	_band(x_lo, x_hi, edge_y, out, 0.0, 34.0, wall_color)
	for k in 3:
		draw_polyline(_line(x_lo, x_hi, edge_y, out, 8.0 + k * 9.0, 3.0), Color(wall_color.lightened(0.2), 0.4), 2.0)

	# The heart's wiring (Purkinje fibres), brightening on every beat
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 16.0, 4.0), Color(1.0, 0.9, 0.5, 0.55 + 0.4 * beat), 3.0)
	var i0 := int(floor(x_lo / 120.0))
	for i in range(i0, i0 + 16):
		var nx := i * 120.0 + fmod(absf(i * 53.0), 50.0)
		var ny := edge_y + _wob(nx) + out * (16.0 + sin(nx * 0.02 + 16.0) * 4.0)
		draw_circle(Vector2(nx, ny), 5.0 + 3.0 * beat, Color(1.0, 0.95, 0.65))

	# Outlines, plus a flash along the inner surface on each beat
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 34.0), edge_color, 4.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), Color(1.0, 0.6, 0.6, 0.12 + 0.3 * beat), 14.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), edge_color, 5.0)
