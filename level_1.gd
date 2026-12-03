extends Node2D
## Level 1: The Bloodstream. Infect every cell.

const CELL_SCENE := preload("res://cell.tscn")
const WORLD := Rect2(0, -450, 4500, 900)  # inside of the vessel
const CELL_COUNT := 12
const FLOW_SPEED := 90.0

var infected_count := 0
var level_complete := false
var time := 0.0
var rng := RandomNumberGenerator.new()
var rbcs: Array[Vector3] = []  # decorative red blood cells: x, y, size

var counter_label: Label
var hint_label: Label
var win_label: Label

@onready var player: VirusPlayer = $Player


func _ready() -> void:
	rng.seed = 1337  # same layout every run; remove for random levels
	player.bounds = WORLD
	player.set_camera_limits(WORLD.grow(40.0))
	_spawn_cells()
	_spawn_rbcs()
	_build_hud()


func _spawn_cells() -> void:
	var placed: Array[Vector2] = []
	var attempts := 0
	while placed.size() < CELL_COUNT and attempts < 1000:
		attempts += 1
		var pos := Vector2(rng.randf_range(600.0, 4200.0), rng.randf_range(-340.0, 340.0))
		var ok := true
		for q in placed:
			if q.distance_to(pos) < 240.0:
				ok = false
				break
		if ok:
			placed.append(pos)

	for pos in placed:
		var cell = CELL_SCENE.instantiate()
		cell.position = pos
		cell.world_rect = WORLD
		cell.infected.connect(_on_cell_infected)
		add_child(cell)


func _spawn_rbcs() -> void:
	for i in 60:
		rbcs.append(Vector3(
			rng.randf_range(WORLD.position.x, WORLD.end.x),
			rng.randf_range(WORLD.position.y, WORLD.end.y),
			rng.randf_range(14.0, 26.0)
		))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	counter_label = _make_label(layer, 28)
	counter_label.position = Vector2(24, 16)
	_update_counter()

	hint_label = _make_label(layer, 20)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint_label.offset_bottom = -24
	hint_label.text = "WASD / Arrows to move  -  Space to dash  -  Touch cells to infect them"

	win_label = _make_label(layer, 48)
	win_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	win_label.text = "ALL CELLS INFECTED\nLevel 1 complete!\n\n(press R to replay)"
	win_label.visible = false


func _make_label(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(l)
	return l


func _update_counter() -> void:
	counter_label.text = "Cells infected: %d / %d" % [infected_count, CELL_COUNT]


func _on_cell_infected() -> void:
	infected_count += 1
	_update_counter()
	if infected_count >= CELL_COUNT:
		level_complete = true
		win_label.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		get_tree().reload_current_scene()


func _process(delta: float) -> void:
	time += delta
	for i in rbcs.size():
		var r := rbcs[i]
		r.x += FLOW_SPEED * (r.z / 20.0) * delta  # bigger cells move a bit faster
		if r.x > WORLD.end.x + 50.0:
			r.x = WORLD.position.x - 50.0
		rbcs[i] = r
	hint_label.modulate.a = clampf(1.0 - (time - 8.0) / 2.0, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	# Background plasma
	draw_rect(
		Rect2(WORLD.position - Vector2(400, 400), WORLD.size + Vector2(800, 800)),
		Color(0.30, 0.03, 0.07)
	)
	# Drifting red blood cells (purely decorative)
	for r in rbcs:
		var p := Vector2(r.x, r.y)
		draw_circle(p, r.z, Color(0.6, 0.1, 0.14, 0.55))
		draw_circle(p, r.z * 0.5, Color(0.45, 0.06, 0.1, 0.55))
	# Vessel walls
	_draw_wall(true)
	_draw_wall(false)


func _draw_wall(top: bool) -> void:
	var edge_y := WORLD.position.y if top else WORLD.end.y
	var far_y := edge_y - 400.0 if top else edge_y + 400.0
	var edge := PackedVector2Array()
	var x := WORLD.position.x - 200.0
	while x <= WORLD.end.x + 200.0:
		var wob := sin(x * 0.012 + time * 0.8) * 10.0 + sin(x * 0.031) * 6.0
		edge.append(Vector2(x, edge_y + wob))
		x += 40.0

	var poly := edge.duplicate()
	poly.append(Vector2(edge[edge.size() - 1].x, far_y))
	poly.append(Vector2(edge[0].x, far_y))
	draw_colored_polygon(poly, Color(0.62, 0.16, 0.2))
	draw_polyline(edge, Color(0.85, 0.35, 0.38), 4.0)
