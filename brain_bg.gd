class_name BrainBackground
extends Node2D
## Backdrop for the brain boss arena: a dim web of neurons with electrical signals racing along them.
## `energy` (0..1, set by the boss) makes the signals faster and brighter when the brain is angry.

var world := Rect2()
var energy := 0.0
var time := 0.0

var _branches: Array[PackedVector2Array] = []
var _somas: Array[Vector3] = []  # x, y, radius
var _speeds: Array[float] = []
var _offsets: Array[float] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5555
	for i in 34:
		var soma := Vector2(
			rng.randf_range(world.position.x - 100.0, world.end.x + 100.0),
			rng.randf_range(world.position.y - 60.0, world.end.y + 60.0)
		)
		_somas.append(Vector3(soma.x, soma.y, rng.randf_range(9.0, 16.0)))
		for b in rng.randi_range(2, 4):
			var pts := PackedVector2Array([soma])
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var p := soma
			for s in rng.randi_range(4, 7):
				dir = dir.rotated(rng.randf_range(-0.7, 0.7))
				p += dir * rng.randf_range(40.0, 90.0)
				pts.append(p)
			_branches.append(pts)
			_speeds.append(rng.randf_range(0.18, 0.4))
			_offsets.append(rng.randf())


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _point_on(pts: PackedVector2Array, f: float) -> Vector2:
	var seg := f * (pts.size() - 1)
	var i := mini(int(seg), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], seg - i)


func _draw() -> void:
	var web := Color(0.55, 0.5, 0.95, 0.16 + 0.1 * energy)
	for pts in _branches:
		draw_polyline(pts, web, 3.0)
	for s in _somas:
		draw_circle(Vector2(s.x, s.y), s.z * 1.8, Color(0.55, 0.5, 0.95, 0.06))
		draw_circle(Vector2(s.x, s.y), s.z, Color(0.62, 0.56, 1.0, 0.22))

	# Signals running along the branches
	var spark := Color(0.8, 0.95, 1.0).lerp(Color(1.0, 0.75, 0.55), energy)
	for i in _branches.size():
		var f := fmod(time * _speeds[i] * (1.0 + energy) + _offsets[i], 1.0)
		var pos := _point_on(_branches[i], f)
		draw_circle(pos, 9.0, Color(spark, 0.12 + 0.1 * energy))
		draw_circle(pos, 3.5, Color(spark, 0.85))
