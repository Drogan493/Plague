class_name BgLayer
extends Node2D
## One parallax layer of decoration drifting with the flow.
## factor < 1 = far away (scrolls slower than the camera), factor > 1 = in front (scrolls faster).
##  BLUR     soft bokeh blobs
##  SPECK    tiny twinkling sparkles
##  STREAK   thin flow lines
##  OXYGEN   O2 molecules (lungs)
##  CARTOON  a mix of flat, outlined cells: red cells, platelets, sparks, purple cells, germs, antibodies
##  CLUSTER  bunches of air sacs on a stalk (lungs)
##  BUBBLE   frothy acid bubbles (stomach)
##  FOOD     bits of half-digested food (stomach)

enum Kind { BLUR, SPECK, STREAK, OXYGEN, CARTOON, CLUSTER, BUBBLE, FOOD }

var kind := Kind.CARTOON
var factor := 1.0
var speed := 60.0  # drift speed in px/s
var level_length := 4500.0
var spacing := 90.0  # roughly one item per this many pixels
var size_min := 14.0
var size_max := 26.0
var color := Color(1, 1, 1, 1)  # mainly supplies the alpha for CARTOON / CLUSTER
var y_extent := 440.0
var seed_value := 1

var items: Array[Vector4] = []  # x, y, size, phase
var lo := -900.0
var hi := 0.0
var time := 0.0
var cam := Vector2.ZERO


func _ready() -> void:
	process_priority = 100  # run after the camera so the parallax doesn't lag a frame
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	hi = factor * level_length + 900.0
	for i in int((hi - lo) / spacing):
		items.append(Vector4(
			rng.randf_range(lo, hi),
			rng.randf_range(-y_extent, y_extent),
			rng.randf_range(size_min, size_max),
			rng.randf() * TAU
		))


func _process(delta: float) -> void:
	time += delta
	var camera := get_viewport().get_camera_2d()
	if camera:
		cam = camera.get_screen_center_position()
		position = cam * (1.0 - factor)

	queue_redraw()


func _draw() -> void:
	var half_w := get_viewport_rect().size.x * 0.5 + 150.0
	var span := hi - lo
	var center_x := factor * cam.x
	for base in items:
		# Drift along with the flow, wrapping round at the far end
		var x := lo + fposmod(base.x - lo + speed * time * (base.z / size_max), span)
		if absf(x - center_x) > half_w + base.z * 2.5:
			continue  # off screen
		var it := Vector4(x, base.y, base.z, base.w)
		var p := Vector2(it.x, it.y)
		match kind:
			Kind.BLUR:
				draw_circle(p, it.z, Color(color, color.a * 0.4))
				draw_circle(p, it.z * 0.7, Color(color, color.a * 0.5))
				draw_circle(p, it.z * 0.4, Color(color, color.a * 0.6))
			Kind.SPECK:
				draw_circle(p, it.z, Color(color, color.a * (0.6 + 0.4 * sin(time * 2.0 + it.w))))
			Kind.STREAK:
				draw_line(p - Vector2(it.z, 0.0), p, color, 2.0)
			Kind.OXYGEN:
				# An O2 molecule: two atoms side by side with a soft glow, bobbing as it drifts
				var q := p + Vector2(0.0, sin(time * 0.9 + it.w) * 18.0)
				draw_circle(q, it.z * 2.6, Color(color, color.a * 0.15))
				draw_circle(q + Vector2(-it.z * 0.6, 0.0), it.z, color)
				draw_circle(q + Vector2(it.z * 0.6, 0.0), it.z, color)
				draw_circle(q + Vector2(-it.z * 0.9, -it.z * 0.3), it.z * 0.3, Color(1, 1, 1, color.a * 0.8))
			Kind.CARTOON:
				_draw_cartoon(p, it.z, it.w)
			Kind.BUBBLE:
				var q := p + Vector2(0.0, sin(time * 0.8 + it.w) * 14.0)
				draw_circle(q, it.z, Color(0.8, 1.0, 0.5, color.a * 0.3))
				draw_arc(q, it.z, 0.0, TAU, 20, Color(0.35, 0.6, 0.15, color.a), 2.5)
				draw_arc(q, it.z * 0.65, PI * 1.15, PI * 1.6, 8, Color(1, 1, 1, color.a * 0.9), 2.5)
			Kind.FOOD:
				_draw_food(p, it.z, it.w)
			Kind.CLUSTER:
				var a := color.a
				AlveoliArt.draw_stalk(self, p, p + Vector2.from_angle(it.w * 3.0) * it.z * 1.8, it.z * 0.2, a)
				draw_circle(p, it.z * 1.5, Color(0.9, 0.55, 0.5, a * 0.18))  # soft halo
				AlveoliArt.draw_cluster(self, p, it.z, it.w, a, true)  # lite: these are faded and far away


## Flat, outlined cartoon cells. Which one it is comes from the item's phase.
func _draw_cartoon(p: Vector2, r: float, ph: float) -> void:
	var a := color.a
	var ol := Color(0.42, 0.08, 0.12, a)
	var type := int(ph / TAU * 6.0) % 6
	draw_set_transform(p, ph + time * (0.4 if type % 2 == 0 else -0.4), Vector2.ONE)
	match type:
		0:  # red blood cell
			draw_circle(Vector2.ZERO, r + 2.0, ol)
			draw_circle(Vector2.ZERO, r, Color(0.78, 0.16, 0.22, a))
			draw_circle(Vector2.ZERO, r * 0.5, Color(0.6, 0.08, 0.15, a))
			draw_circle(Vector2(-r * 0.45, -r * 0.45), r * 0.15, Color(1, 1, 1, a * 0.7))
		1:  # platelet: a blue bone shape
			for s in [-1.0, 1.0]:
				draw_circle(Vector2(s * r * 0.7, 0.0), r * 0.5 + 2.0, ol)
			draw_rect(Rect2(-r * 0.7, -r * 0.25 - 2.0, r * 1.4, r * 0.5 + 4.0), ol)
			var blue := Color(0.45, 0.62, 0.88, a)
			for s in [-1.0, 1.0]:
				draw_circle(Vector2(s * r * 0.7, 0.0), r * 0.5, blue)
			draw_rect(Rect2(-r * 0.7, -r * 0.25, r * 1.4, r * 0.5), blue)
		2:  # yellow spark
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2.from_angle(i * TAU / 8.0) * (r if i % 2 == 0 else r * 0.4))
			draw_colored_polygon(pts, Color(0.99, 0.86, 0.3, a))
			pts.append(pts[0])
			draw_polyline(pts, ol, 2.0)
		3:  # purple cell with dots
			draw_circle(Vector2.ZERO, r + 2.0, ol)
			draw_circle(Vector2.ZERO, r, Color(0.62, 0.4, 0.78, a))
			for i in 3:
				draw_circle(Vector2.from_angle(i * 2.1) * r * 0.45, r * 0.18, Color(0.4, 0.22, 0.55, a))
		4:  # spiky germ
			for i in 10:
				var d := Vector2.from_angle(i * TAU / 10.0)
				draw_line(d * r * 0.7, d * r * 1.3, ol, 3.0)
				draw_circle(d * r * 1.3, 3.0, Color(0.9, 0.3, 0.35, a))
			draw_circle(Vector2.ZERO, r * 0.9, ol)
			draw_circle(Vector2.ZERO, r * 0.78, Color(0.85, 0.2, 0.3, a))
		5:  # blue Y-shaped antibody
			for ang in [-PI / 2.0 - 0.6, -PI / 2.0 + 0.6, PI / 2.0]:
				var tip := Vector2.from_angle(ang) * r
				draw_line(Vector2.ZERO, tip, ol, 6.0)
				draw_circle(tip, 4.0, ol)
			for ang in [-PI / 2.0 - 0.6, -PI / 2.0 + 0.6, PI / 2.0]:
				var tip := Vector2.from_angle(ang) * r
				draw_line(Vector2.ZERO, tip, Color(0.5, 0.7, 0.95, a), 3.5)
				draw_circle(tip, 2.5, Color(0.5, 0.7, 0.95, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Flat, outlined bits of food. Which one it is comes from the item's phase.
func _draw_food(p: Vector2, r: float, ph: float) -> void:
	var a := color.a
	var ol := Color(0.35, 0.2, 0.1, a)
	var type := int(ph / TAU * 5.0) % 5
	draw_set_transform(p, ph + time * 0.3, Vector2.ONE)
	match type:
		0, 1:  # crumbs of bread (tan) or something brown
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2.from_angle(i * TAU / 8.0) * r * (0.75 + 0.25 * sin(i * 2.7 + ph * 5.0)))
			draw_colored_polygon(pts, Color(0.8, 0.6, 0.35, a) if type == 0 else Color(0.55, 0.35, 0.2, a))
			pts.append(pts[0])
			draw_polyline(pts, ol, 2.5)
			draw_circle(Vector2(-r * 0.25, -r * 0.2), r * 0.12, ol)
			draw_circle(Vector2(r * 0.2, r * 0.25), r * 0.1, ol)
		2:  # a leaf
			var pts := PackedVector2Array()
			for i in 12:
				var t := i * TAU / 12.0
				pts.append(Vector2(cos(t) * r * 1.2, sin(t) * r * 0.65))
			draw_colored_polygon(pts, Color(0.4, 0.75, 0.3, a))
			pts.append(pts[0])
			draw_polyline(pts, Color(0.15, 0.4, 0.12, a), 2.5)
			draw_line(Vector2(-r * 1.1, 0.0), Vector2(r * 1.1, 0.0), Color(0.15, 0.4, 0.12, a), 2.0)
		3:  # a carrot slice
			draw_circle(Vector2.ZERO, r + 2.0, ol)
			draw_circle(Vector2.ZERO, r, Color(0.98, 0.6, 0.2, a))
			draw_arc(Vector2.ZERO, r * 0.55, 0.0, TAU, 14, Color(1.0, 0.85, 0.5, a), 2.5)
			draw_circle(Vector2.ZERO, r * 0.15, Color(1.0, 0.85, 0.5, a))
		4:  # a bit of meat
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2.from_angle(i * TAU / 8.0) * r * (0.8 + 0.2 * sin(i * 1.9 + ph * 3.0)))
			draw_colored_polygon(pts, Color(0.9, 0.45, 0.45, a))
			pts.append(pts[0])
			draw_polyline(pts, Color(0.5, 0.15, 0.2, a), 2.5)
			draw_line(Vector2(-r * 0.5, -r * 0.1), Vector2(r * 0.5, r * 0.2), Color(1.0, 0.8, 0.8, a), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
