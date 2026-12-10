extends Node2D
## A healthy cell drifting in the bloodstream. Touch it with the virus to infect it.

signal infected

var radius := 40.0
var world_rect := Rect2()  # set by the level, used for wrapping
var base_y := 0.0
var drift := 20.0
var is_infected := false
var infect_anim := 0.0  # 0 = healthy, 1 = fully infected look
var pop := 0.0  # brief size pulse on infection
var time := 0.0
var phase := 0.0
var player: VirusPlayer
var slide_dir := 1.0  # which way this cell slides when it bumps into something
var drift_mult := 1.0  # set by the level: later levels drift faster
var body_color := Color(0.66, 0.55, 0.92)  # healthy colour, set by the level (cell_color)


func _ready() -> void:
	add_to_group("cells")
	base_y = position.y
	phase = randf() * TAU
	time = randf() * 10.0
	slide_dir = 1.0 if sin(phase) >= 0.0 else -1.0
	radius = randf_range(34.0, 50.0)
	drift = randf_range(14.0, 28.0)
	player = get_tree().get_first_node_in_group("player") as VirusPlayer


func _process(delta: float) -> void:
	time += delta

	# Drift with the blood flow and bob gently. Infected cells slow down.
	position.x += drift * drift_mult * delta * (0.35 if is_infected else 1.0)
	if world_rect.size.x > 0.0 and position.x > world_rect.end.x - radius:
		position.x = world_rect.position.x + radius
	var bob := sin(time * 0.9 + phase) * 16.0
	position.y = base_y + bob

	# Slide around clots and plaque instead of drifting through them
	var pushed := Obstacle.push_out(get_tree(), position, radius, true)
	if pushed != position:
		position = pushed
		base_y = pushed.y - bob + slide_dir * 40.0 * delta
		if world_rect.size.y > 0.0:
			base_y = clampf(base_y, world_rect.position.y + radius + 20.0, world_rect.end.y - radius - 20.0)

	if not is_infected and player != null and not player.dead:
		if global_position.distance_to(player.global_position) < radius * 0.9 + player.infect_radius():
			_infect()

	if is_infected:
		infect_anim = minf(infect_anim + delta * 2.0, 1.0)
		pop = maxf(pop - delta * 3.0, 0.0)

	if Cull.near_camera(self, radius + 100.0):
		queue_redraw()


func _infect() -> void:
	is_infected = true
	SFX.play_infect()
	pop = 1.0
	_burst()
	infected.emit()


func _burst() -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 28
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 240.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 1.0, 0.5, 1.0))
	g.set_color(1, Color(0.55, 1.0, 0.5, 0.0))
	p.color_ramp = g
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _draw() -> void:
	var s := 1.0 + pop * 0.25
	var body := body_color.lerp(Color(0.45, 0.78, 0.32), infect_anim)

	# Glow when infected
	if infect_anim > 0.0:
		draw_circle(Vector2.ZERO, radius * 1.4 * s, Color(0.5, 1.0, 0.4, 0.12 * infect_anim))

	# Wobbly membrane
	var pts := PackedVector2Array()
	var n := 40
	for i in n:
		var a := TAU * i / n
		var r := radius * s * (1.0 + 0.05 * sin(a * 3.0 + time * 2.0 + phase) + 0.03 * sin(a * 5.0 - time * 1.5))
		pts.append(Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, body)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, body.darkened(0.35), 3.0)

	# Nucleus
	var nuc := body_color.darkened(0.45).lerp(Color(0.2, 0.35, 0.15), infect_anim)
	var nuc_pos := Vector2(sin(time * 0.7 + phase), cos(time * 0.6 + phase)) * radius * 0.15
	draw_circle(nuc_pos, radius * 0.38, nuc)

	# New viruses orbiting inside an infected cell
	if infect_anim > 0.0:
		for i in 6:
			var a := time * 1.2 + i * TAU / 6.0
			draw_circle(Vector2(cos(a), sin(a)) * radius * 0.62, 4.5 * infect_anim, Color(0.75, 1.0, 0.55))
