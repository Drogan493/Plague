class_name BgLayer
extends Node2D
## One parallax layer of decoration drifting with the blood flow.
## factor < 1 = far away (scrolls slower than the camera), factor > 1 = in front (scrolls faster).

enum Kind { RBC, BLUR, SPECK, STREAK, OXYGEN }

var kind := Kind.RBC
var factor := 1.0
var speed := 60.0  # drift speed in px/s
var level_length := 4500.0
var spacing := 90.0  # roughly one item per this many pixels
var size_min := 14.0
var size_max := 26.0
var color := Color(0.6, 0.1, 0.14, 0.5)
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

	for i in items.size():
		var it := items[i]
		it.x += speed * delta * (it.z / size_max)
		if it.x > hi:
			it.x = lo
		items[i] = it
	queue_redraw()


func _draw() -> void:
	var half_w := get_viewport_rect().size.x * 0.5 + 150.0
	for it in items:
		if absf(it.x - factor * cam.x) > half_w + it.z:
			continue  # off screen
		var p := Vector2(it.x, it.y)
		match kind:
			Kind.RBC:
				# Tumbling biconcave disc: squash it as it rotates
				var squash := 0.45 + 0.55 * absf(cos(it.w + time * 0.5))
				draw_set_transform(p, it.w * 0.5 + sin(time * 0.3 + it.w) * 0.5, Vector2(1.0, squash))
				draw_circle(Vector2.ZERO, it.z, color)
				draw_circle(Vector2.ZERO, it.z * 0.55, color.darkened(0.3))
				draw_arc(Vector2.ZERO, it.z * 0.85, PI * 1.1, PI * 1.7, 10, Color(1.0, 0.6, 0.6, color.a * 0.6), 2.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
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
