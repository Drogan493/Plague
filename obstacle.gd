class_name Obstacle
extends Node2D
## Solid things in the vessel you have to swim around.
##  CLOT:    a static knot of blood cells, platelets and fibrin strands.
##  PLAQUE:  a fatty lump growing out of the vessel wall (narrows the passage).
##  DRIFTER: a clump of red blood cells carried along by the flow.
## Collision is simple circle push-out: see push_out(), used by the player, white blood cells and cells.

enum Kind { CLOT, PLAQUE, DRIFTER }

var kind := Kind.CLOT
var lung := false  # lung look: mucus instead of plaque, soot instead of clots
var circles: Array[Vector3] = []  # local x, y, radius
var blocks_cells := true  # drifters pass over (not through) the cells you're trying to infect
var world_rect := Rect2()
var flow := 0.0
var inward := 1.0  # plaque: +1 = lumen is below the wall (top wall), -1 = above (bottom wall)
var base_y := 0.0
var phase := 0.0
var time := 0.0
var strands: Array[Vector4] = []  # clot fibrin: x1, y1, x2, y2
var specks: Array[Vector3] = []  # platelets / crystals: local x, y, size


func setup(k: Kind, pos: Vector2, rng: RandomNumberGenerator, world: Rect2, flow_speed: float, on_top: bool = true, is_lung: bool = false) -> void:
	kind = k
	lung = is_lung
	world_rect = world
	flow = flow_speed
	position = pos
	z_index = -10
	phase = rng.randf() * TAU

	match kind:
		Kind.CLOT:
			circles.append(Vector3(0, 0, rng.randf_range(34.0, 44.0)))
			for i in rng.randi_range(4, 6):
				var a := rng.randf() * TAU
				var d := rng.randf_range(32.0, 62.0)
				circles.append(Vector3(cos(a) * d, sin(a) * d, rng.randf_range(20.0, 32.0)))
			for i in 14:
				var c := circles[rng.randi_range(0, circles.size() - 1)]
				var a := rng.randf() * TAU
				var p1 := Vector2(c.x, c.y) + Vector2.from_angle(a) * c.z * 0.6
				var p2 := p1 + Vector2.from_angle(a + rng.randf_range(-0.5, 0.5)) * rng.randf_range(25.0, 70.0)
				strands.append(Vector4(p1.x, p1.y, p2.x, p2.y))
			for c in circles:
				for i in 3:
					var p := Vector2.from_angle(rng.randf() * TAU) * c.z * rng.randf_range(0.0, 0.8)
					specks.append(Vector3(c.x + p.x, c.y + p.y, rng.randf_range(2.5, 4.5)))

		Kind.PLAQUE:
			inward = 1.0 if on_top else -1.0
			position.y = world.position.y if on_top else world.end.y
			var r := rng.randf_range(90.0, 140.0)
			circles.append(Vector3(0, inward * r * 0.15, r))
			for s in [-1.0, 1.0]:
				circles.append(Vector3(s * r * 0.95, inward * r * 0.05, r * rng.randf_range(0.55, 0.7)))
			for i in 12:  # cholesterol crystals
				var p := Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.1, 0.8)
				specks.append(Vector3(p.x, inward * r * 0.15 + p.y, rng.randf_range(4.0, 9.0)))

		Kind.DRIFTER:
			blocks_cells = false
			base_y = pos.y
			circles.append(Vector3(0, 0, rng.randf_range(30.0, 38.0)))
			for i in rng.randi_range(1, 2):
				var a := rng.randf() * TAU
				var d := rng.randf_range(34.0, 46.0)
				circles.append(Vector3(cos(a) * d, sin(a) * d, rng.randf_range(24.0, 32.0)))


func _ready() -> void:
	add_to_group("obstacles")


func _process(delta: float) -> void:
	if kind != Kind.DRIFTER:
		return
	time += delta
	position.x += flow * 0.8 * delta
	position.y = base_y + sin(time * 0.7 + phase) * 20.0
	if position.x > world_rect.end.x + 100.0:
		position.x = world_rect.position.x - 100.0


## Returns pos pushed out of every obstacle circle. for_cell = true skips drifters.
static func push_out(tree: SceneTree, pos: Vector2, radius: float, for_cell: bool = false) -> Vector2:
	var obstacles := tree.get_nodes_in_group("obstacles")
	for _pass in 2:
		for o in obstacles:
			var ob := o as Obstacle
			if ob == null or (for_cell and not ob.blocks_cells):
				continue
			pos = ob.resolve(pos, radius)
	return pos


func resolve(pos: Vector2, radius: float) -> Vector2:
	for c in circles:
		var center := global_position + Vector2(c.x, c.y)
		var d := pos - center
		var min_d := c.z + radius
		var l2 := d.length_squared()
		if l2 < min_d * min_d:
			if l2 < 0.0001:
				d = Vector2.UP
			pos = center + d.normalized() * min_d
	return pos


func _draw() -> void:
	match kind:
		Kind.CLOT:
			_draw_clot()
		Kind.PLAQUE:
			_draw_plaque()
		Kind.DRIFTER:
			_draw_drifter()


func _draw_clot() -> void:
	# Blood clot normally; in the lungs it's a clump of dark soot
	var strand := Color(0.95, 0.85, 0.85, 0.5)
	var rim := Color(0.95, 0.6, 0.6)
	var fill := Color(0.5, 0.05, 0.09)
	var inner := Color(0.62, 0.1, 0.13)
	var spec := Color(0.98, 0.9, 0.6)
	if lung:
		strand = Color(0.75, 0.75, 0.82, 0.45)
		rim = Color(0.7, 0.7, 0.78)
		fill = Color(0.16, 0.16, 0.2)
		inner = Color(0.3, 0.3, 0.36)
		spec = Color(0.8, 0.8, 0.86)
	for s in strands:
		draw_line(Vector2(s.x, s.y), Vector2(s.z, s.w), strand, 1.5)
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 3.0, rim)  # light rim so it reads clearly
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, fill)
		draw_circle(p + Vector2(-c.z, -c.z) * 0.15, c.z * 0.55, inner)
	for k in specks:
		draw_circle(Vector2(k.x, k.y), k.z, spec)


func _draw_plaque() -> void:
	# Fatty plaque normally; in the lungs it's a sticky green mucus plug full of bubbles
	var out_c := Color(0.7, 0.48, 0.14)
	var fill := Color(0.95, 0.8, 0.4)
	var inner := Color(0.98, 0.88, 0.55)
	var cap := Color(0.9, 0.5, 0.45, 0.85)
	if lung:
		out_c = Color(0.4, 0.55, 0.12)
		fill = Color(0.72, 0.88, 0.34)
		inner = Color(0.88, 0.97, 0.55)
		cap = Color(0.95, 1.0, 0.7, 0.8)
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 4.0, out_c)
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, fill)
		draw_circle(p + Vector2(0, inward * c.z * 0.2), c.z * 0.62, inner)
	for k in specks:
		var p := Vector2(k.x, k.y)
		var s := k.z
		if lung:
			draw_arc(p, s, 0.0, TAU, 12, Color(1.0, 1.0, 0.8, 0.8), 1.5)
			draw_circle(p + Vector2(-s, -s) * 0.35, s * 0.25, Color(1, 1, 1, 0.8))
		else:
			draw_colored_polygon(
				PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.6, 0), p + Vector2(0, s), p + Vector2(-s * 0.6, 0)]),
				Color(1.0, 0.96, 0.78, 0.9)
			)
	# Pinkish fibrous cap on the side facing the blood
	var main := circles[0]
	var a0 := 0.0 if inward > 0.0 else PI
	draw_arc(Vector2(main.x, main.y), main.z - 3.0, a0 + 0.2, a0 + PI - 0.2, 32, cap, 3.0)


func _draw_drifter() -> void:
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 3.0, Color(1.0, 0.55, 0.55))
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, Color(0.78, 0.12, 0.16))
		draw_circle(p, c.z * 0.55, Color(0.58, 0.07, 0.11))
		draw_arc(p, c.z * 0.8, PI * 1.1, PI * 1.75, 12, Color(1.0, 0.7, 0.7, 0.6), 2.5)
