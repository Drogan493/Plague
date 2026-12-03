class_name VesselWalls
extends Node2D
## The top and bottom walls of the vessel, drawn as layers like a real artery:
## a lining of endothelial cells, a bright elastic lamina, a muscle layer with fibres and
## nuclei, then a dark outer layer. Only the part near the camera is drawn.

var world := Rect2()
var wall_color := Color(0.62, 0.16, 0.2)
var edge_color := Color(0.85, 0.35, 0.38)
var seed_value := 1
var time := 0.0
var cam_x := 0.0
var style := 0  # 0 = artery, 1 = lung (alveoli)
var breathing := false
var breath_period := 4.5
var breath_off := 0.0
var alveoli := {}  # top (bool) -> Array[Vector4]: x, depth, radius, phase
var lining := {}  # top (bool) -> Array[Vector4]: x center, width, height, tint
var nuclei := {}  # top (bool) -> Array[Vector4]: x, depth, rx, ry


func _ready() -> void:
	process_priority = 100
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7 + 3
	for top in [true, false]:
		var cells: Array[Vector4] = []
		var x := world.position.x - 300.0
		while x < world.end.x + 300.0:
			var w := rng.randf_range(60.0, 120.0)
			cells.append(Vector4(x + w * 0.5, w, rng.randf_range(18.0, 26.0), rng.randf_range(-0.08, 0.08)))
			x += w - 6.0
		lining[top] = cells

		var nuc: Array[Vector4] = []
		x = world.position.x - 300.0
		while x < world.end.x + 300.0:
			nuc.append(Vector4(x, rng.randf_range(40.0, 120.0), rng.randf_range(10.0, 20.0), rng.randf_range(3.0, 5.0)))
			x += rng.randf_range(45.0, 90.0)
		nuclei[top] = nuc

	if style == 1:
		for top in [true, false]:
			var alv: Array[Vector4] = []
			for row in range(3, -1, -1):  # deepest row first so nearer ones overlap it
				var x := world.position.x - 300.0 + row * 29.0
				while x < world.end.x + 300.0:
					var r := rng.randf_range(36.0, 58.0)
					var depth := maxf(75.0 + row * 85.0 + rng.randf_range(-10.0, 10.0), r + 14.0)
					alv.append(Vector4(x, depth, r, rng.randf() * TAU))
					x += r * 1.7
			alveoli[top] = alv


func _process(delta: float) -> void:
	time += delta
	var camera := get_viewport().get_camera_2d()
	if camera:
		cam_x = camera.get_screen_center_position().x
	queue_redraw()


func _breath() -> float:
	return 0.5 + 0.5 * sin(time * TAU / breath_period)  # 0 = exhaled, 1 = inhaled


func _wob(x: float) -> float:
	return sin(x * 0.012 + time * 0.8) * 10.0 + sin(x * 0.031) * 6.0 + breath_off


func _line(x_lo: float, x_hi: float, edge_y: float, out: float, depth: float, wave: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var x := x_lo
	while x <= x_hi:
		pts.append(Vector2(x, edge_y + _wob(x) + out * (depth + sin(x * 0.02 + depth) * wave)))
		x += 40.0
	return pts


func _band(x_lo: float, x_hi: float, edge_y: float, out: float, d0: float, d1: float, color: Color) -> void:
	var a := _line(x_lo, x_hi, edge_y, out, d0)
	var b := _line(x_lo, x_hi, edge_y, out, d1)
	b.reverse()
	a.append_array(b)
	draw_colored_polygon(a, color)


func _draw() -> void:
	_draw_wall(true)
	_draw_wall(false)


func _draw_wall(top: bool) -> void:
	var out := -1.0 if top else 1.0  # direction pointing away from the blood, into the wall
	var edge_y := world.position.y if top else world.end.y
	var x_lo := snappedf(cam_x - 900.0, 40.0)
	var x_hi := cam_x + 900.0

	# When the lungs inflate the walls swell outward (never into the player)
	breath_off = out * _breath() * 18.0 if breathing else 0.0
	if style == 1:
		_draw_lung_wall(top, out, edge_y, x_lo, x_hi)
		return

	# Layers, deepest first
	_band(x_lo, x_hi, edge_y, out, 150.0, 450.0, wall_color.darkened(0.5))
	_band(x_lo, x_hi, edge_y, out, 20.0, 150.0, wall_color.darkened(0.2))
	_band(x_lo, x_hi, edge_y, out, -4.0, 20.0, wall_color.lightened(0.1))

	# Muscle fibres running along the vessel
	for k in 4:
		draw_polyline(_line(x_lo, x_hi, edge_y, out, 45.0 + k * 24.0, 5.0), Color(wall_color.lightened(0.2), 0.35), 2.0)

	# Smooth muscle cell nuclei
	var nuc: Array = nuclei[top]
	for n in nuc:
		var nv: Vector4 = n
		if nv.x < x_lo - 50.0 or nv.x > x_hi + 50.0:
			continue
		var y := edge_y + _wob(nv.x) + out * nv.y
		draw_set_transform(Vector2(nv.x, y), sin(nv.x) * 0.3, Vector2(1.0, nv.w / nv.z))
		draw_circle(Vector2.ZERO, nv.z, Color(wall_color.darkened(0.55), 0.7))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Bright elastic lamina under the lining
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 22.0, 2.0), Color(edge_color, 0.7), 2.5)

	# Endothelial cells lining the inside, each with a nucleus
	var cells: Array = lining[top]
	for c in cells:
		var cv: Vector4 = c
		if cv.x < x_lo - 80.0 or cv.x > x_hi + 80.0:
			continue
		var y := edge_y + _wob(cv.x) + out * cv.z * 0.1
		var rx := cv.y * 0.5
		draw_set_transform(Vector2(cv.x, y), 0.0, Vector2(1.0, cv.z * 0.6 / rx))
		draw_circle(Vector2.ZERO, rx, wall_color.lightened(0.18 + cv.w))
		draw_arc(Vector2.ZERO, rx, 0.0, TAU, 24, wall_color.darkened(0.35), 1.5)
		draw_circle(Vector2.ZERO, rx * 0.34, wall_color.darkened(0.2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Soft glow and highlight along the surface
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), Color(1.0, 0.6, 0.6, 0.12), 14.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), Color(edge_color.lightened(0.3), 0.5), 2.5)


## Lung wall: a foam of air sacs (alveoli), each wrapped in a web of red capillaries,
## behind a thin membrane dotted with little bumps.
func _draw_lung_wall(top: bool, out: float, edge_y: float, x_lo: float, x_hi: float) -> void:
	var air := Color(0.84, 0.93, 1.0)
	var inflate := 1.0 + 0.07 * _breath()

	# Tissue between the sacs
	_band(x_lo, x_hi, edge_y, out, -4.0, 450.0, wall_color.darkened(0.3))

	var alv: Array = alveoli[top]
	for a in alv:
		var av: Vector4 = a
		if av.x < x_lo - 80.0 or av.x > x_hi + 80.0:
			continue
		var c := Vector2(av.x, edge_y + _wob(av.x) + out * av.y)
		var r := av.z * inflate
		draw_circle(c, r, wall_color.lightened(0.05))  # sac wall
		draw_circle(c, r * 0.88, air)  # the air inside
		draw_circle(c + Vector2(-r * 0.22, -r * 0.22), r * 0.5, Color(1, 1, 1, 0.35))
		draw_arc(c, r, 0.0, TAU, 28, wall_color.darkened(0.15), 2.0)
		for k in 3:  # capillaries hugging the sac
			var a0 := av.w + k * 2.1
			draw_arc(c, r * 0.96, a0, a0 + 1.0, 10, Color(0.88, 0.12, 0.18, 0.8), 3.0)

	# Thin membrane the blood sits against
	_band(x_lo, x_hi, edge_y, out, -4.0, 12.0, wall_color.lightened(0.15))

	# Little bumps (the cells that make surfactant)
	var cells: Array = lining[top]
	for c in cells:
		var cv: Vector4 = c
		if cv.w <= 0.0 or cv.x < x_lo - 80.0 or cv.x > x_hi + 80.0:
			continue
		var p := Vector2(cv.x, edge_y + _wob(cv.x) - out * 2.0)
		draw_circle(p, 9.0, wall_color.lightened(0.25))
		draw_arc(p, 9.0, 0.0, TAU, 14, wall_color.darkened(0.2), 1.5)

	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), Color(1.0, 0.7, 0.7, 0.12), 14.0)
	draw_polyline(_line(x_lo, x_hi, edge_y, out, 0.0), Color(edge_color.lightened(0.3), 0.55), 2.5)
