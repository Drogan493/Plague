class_name Obstacle
extends Node2D
## Solid things in the vessel you have to swim around.
##  CLOT:    a static knot of stuff (bloodstream: blood clot, lungs: green mucus, stomach: lump of food).
##  PLAQUE:  something growing out of the wall (bloodstream: fatty plaque, lungs: air sacs on a stalk, stomach: a pink fold).
##  DRIFTER: a clump drifting with the flow (red blood cells, frothy acid bubbles in the stomach, dark clots in the heart).
##  VALVE:   (heart) a flap on the wall that swings open and shut with the heartbeat. Time your crossing!
## Collision is simple circle push-out: see push_out(), used by the player, white blood cells and cells.

enum Kind { CLOT, PLAQUE, DRIFTER, VALVE }

var kind := Kind.CLOT
var style := 0  # 0 = bloodstream, 1 = lung, 2 = stomach
var circles: Array[Vector3] = []  # local x, y, radius
var blocks_cells := true  # drifters pass over (not through) the cells you're trying to infect
var world_rect := Rect2()
var flow := 0.0
var inward := 1.0  # wall things: +1 = the blood is below the wall (top wall), -1 = above (bottom wall)
var base_y := 0.0
var phase := 0.0
var time := 0.0
var strands: Array[Vector4] = []  # clot strands: x1, y1, x2, y2
var specks: Array[Vector3] = []  # platelets / crystals / bubbles: local x, y, size
var sacs: Array[Vector4] = []  # lung cluster: x, y, radius, phase
var stalk_to := Vector2.ZERO
var beat_period := 1.1  # set by the level (seconds per heartbeat)
var beat_offset := 0.0  # so the valves don't all open at once
var valve_flip := 1.0  # which way the flap points along the wall
var valve_dir := Vector2.RIGHT
var bound_r := 0.0  # how far any of its circles reaches from the node (lets push_out skip far-away obstacles)

static var _cache_frame := -1
static var _cache: Array[Obstacle] = []  # every obstacle, rebuilt once per frame instead of once per caller


func setup(k: Kind, pos: Vector2, rng: RandomNumberGenerator, world: Rect2, flow_speed: float, on_top: bool = true, art_style: int = 0) -> void:
	kind = k
	style = art_style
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
			if style == 1:
				_setup_cluster(rng)
			else:
				var r := rng.randf_range(90.0, 140.0)
				circles.append(Vector3(0, inward * r * 0.15, r))
				for s in [-1.0, 1.0]:
					circles.append(Vector3(s * r * 0.95, inward * r * 0.05, r * rng.randf_range(0.55, 0.7)))
				for i in 12:  # cholesterol crystals
					var p := Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.1, 0.8)
					specks.append(Vector3(p.x, inward * r * 0.15 + p.y, rng.randf_range(4.0, 9.0)))

		Kind.VALVE:
			inward = 1.0 if on_top else -1.0
			position.y = world.position.y if on_top else world.end.y
			valve_flip = 1.0 if rng.randf() < 0.5 else -1.0
			beat_offset = rng.randf() * 0.35
			for i in 5:
				circles.append(Vector3(0, 0, 26.0 - i * 3.0))
			_update_valve()

		Kind.DRIFTER:
			blocks_cells = false
			base_y = pos.y
			circles.append(Vector3(0, 0, rng.randf_range(30.0, 38.0)))
			for i in rng.randi_range(1, 2):
				var a := rng.randf() * TAU
				var d := rng.randf_range(34.0, 46.0)
				circles.append(Vector3(cos(a) * d, sin(a) * d, rng.randf_range(24.0, 32.0)))


## A bunch of air sacs on a stalk reaching out from the wall.
func _setup_cluster(rng: RandomNumberGenerator) -> void:
	var reach := rng.randf_range(90.0, 150.0)
	var cx := rng.randf_range(-30.0, 30.0)
	stalk_to = Vector2(cx, inward * reach)
	for f in [0.3, 0.6]:
		circles.append(Vector3(cx * f, inward * reach * f, 15.0))
	var main_r := rng.randf_range(38.0, 48.0)
	_add_sac(stalk_to, main_r, rng)
	for i in rng.randi_range(4, 6):
		var r := rng.randf_range(24.0, 36.0)
		_add_sac(stalk_to + Vector2.from_angle(rng.randf() * TAU) * (main_r * 0.5 + r * 0.8), r, rng)


func _add_sac(pos: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	sacs.append(Vector4(pos.x, pos.y, r, rng.randf() * TAU))
	circles.append(Vector3(pos.x, pos.y, r))


## 0..1 heartbeat curve: a strong "lub", a weaker "dub", then rest. Shared by the walls and valves so they stay in sync.
static func beat_value(period: float, offset: float = 0.0) -> float:
	var ph := fmod(Time.get_ticks_msec() / 1000.0 / period + offset, 1.0)
	var lub := sin(PI * clampf(ph / 0.2, 0.0, 1.0))
	var dub := 0.7 * sin(PI * clampf((ph - 0.3) / 0.15, 0.0, 1.0))
	return maxf(lub, dub)


## The flap lies along the wall at rest and swings out into the blood on each beat.
func _update_valve() -> void:
	var open := beat_value(beat_period, beat_offset)
	var ang := inward * lerpf(0.25, 1.3, open)
	valve_dir = Vector2(cos(ang) * valve_flip, sin(ang))
	for i in circles.size():
		var d := 34.0 + i * 38.0
		circles[i] = Vector3(valve_dir.x * d, valve_dir.y * d, 26.0 - i * 3.0)
	_compute_bound()


func _compute_bound() -> void:
	bound_r = 0.0
	for c in circles:
		bound_r = maxf(bound_r, Vector2(c.x, c.y).length() + c.z)


func _ready() -> void:
	add_to_group("obstacles")
	_compute_bound()


func _process(delta: float) -> void:
	if kind == Kind.VALVE:
		_update_valve()
		if Cull.near_camera(self, 400.0):
			queue_redraw()
		return
	if kind != Kind.DRIFTER:
		return
	time += delta
	position.x += flow * 0.8 * delta
	position.y = base_y + sin(time * 0.7 + phase) * 20.0
	if position.x > world_rect.end.x + 100.0:
		position.x = world_rect.position.x - 100.0


## Returns pos pushed out of every obstacle circle. for_cell = true skips drifters.
static func push_out(tree: SceneTree, pos: Vector2, radius: float, for_cell: bool = false) -> Vector2:
	var frame := Engine.get_process_frames()
	if frame != _cache_frame:
		_cache_frame = frame
		_cache.clear()
		for n in tree.get_nodes_in_group("obstacles"):
			var o := n as Obstacle
			if o != null:
				_cache.append(o)
	for _pass in 2:
		for ob in _cache:
			if for_cell and not ob.blocks_cells:
				continue
			var d := pos - ob.global_position
			var lim := ob.bound_r + radius
			if d.length_squared() > lim * lim:
				continue  # too far away to touch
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
			if style == 1:
				_draw_cluster()
			else:
				_draw_plaque()
		Kind.VALVE:
			_draw_valve()
		Kind.DRIFTER:
			_draw_drifter()


func _draw_clot() -> void:
	var strand := Color(0.95, 0.85, 0.85, 0.5)
	var rim := Color(0.95, 0.6, 0.6)
	var fill := Color(0.5, 0.05, 0.09)
	var inner := Color(0.62, 0.1, 0.13)
	var spec := Color(0.98, 0.9, 0.6)
	if style == 1:  # sticky green mucus full of bubbles
		strand = Color(0.9, 1.0, 0.6, 0.5)
		rim = Color(0.45, 0.6, 0.15)
		fill = Color(0.72, 0.88, 0.34)
		inner = Color(0.88, 0.97, 0.55)
		spec = Color(1.0, 1.0, 0.8, 0.85)
	elif style == 2:  # a lump of chewed food with stringy melted cheese
		strand = Color(1.0, 0.95, 0.6, 0.7)
		rim = Color(0.35, 0.2, 0.1)
		fill = Color(0.62, 0.42, 0.22)
		inner = Color(0.78, 0.58, 0.34)
		spec = Color(0.3, 0.17, 0.08)
	elif style == 3:  # a glob of yellow fat, easy to spot against the red
		strand = Color(1.0, 0.95, 0.6, 0.6)
		rim = Color(0.75, 0.5, 0.1)
		fill = Color(0.98, 0.85, 0.45)
		inner = Color(1.0, 0.93, 0.65)
		spec = Color(0.85, 0.6, 0.2)
	for s in strands:
		draw_line(Vector2(s.x, s.y), Vector2(s.z, s.w), strand, 1.5)
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 3.0, rim)  # rim so it reads clearly
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, fill)
		draw_circle(p + Vector2(-c.z, -c.z) * 0.15, c.z * 0.55, inner)
	for k in specks:
		if style == 1:
			draw_arc(Vector2(k.x, k.y), k.z * 1.4, 0.0, TAU, 10, spec, 1.5)
		else:
			draw_circle(Vector2(k.x, k.y), k.z, spec)


func _draw_plaque() -> void:
	# Fatty plaque (bloodstream) or a pink fold of stomach lining dotted with gastric pits
	var stomach := style == 2
	var out_c := Color(0.7, 0.48, 0.14)
	var fill := Color(0.95, 0.8, 0.4)
	var inner := Color(0.98, 0.88, 0.55)
	var cap := Color(0.9, 0.5, 0.45, 0.85)
	if stomach:
		out_c = Color(0.55, 0.18, 0.25)
		fill = Color(0.95, 0.6, 0.62)
		inner = Color(1.0, 0.78, 0.78)
		cap = Color(1.0, 0.95, 0.6, 0.8)  # glossy mucus
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 4.0, out_c)
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, fill)
		draw_circle(p + Vector2(0, inward * c.z * 0.2), c.z * 0.62, inner)
	for k in specks:
		var p := Vector2(k.x, k.y)
		var s := k.z
		if stomach:
			draw_circle(p, s * 0.8, Color(0.62, 0.22, 0.3, 0.8))
			draw_circle(p + Vector2(-1.0, -1.0), s * 0.3, Color(1.0, 0.85, 0.85, 0.8))
		else:
			draw_colored_polygon(
				PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.6, 0), p + Vector2(0, s), p + Vector2(-s * 0.6, 0)]),
				Color(1.0, 0.96, 0.78, 0.9)
			)
	# Cap on the side facing the blood
	var main := circles[0]
	var a0 := 0.0 if inward > 0.0 else PI
	draw_arc(Vector2(main.x, main.y), main.z - 3.0, a0 + 0.2, a0 + PI - 0.2, 32, cap, 3.0)


func _draw_cluster() -> void:
	AlveoliArt.draw_stalk(self, Vector2(0.0, -inward * 30.0), stalk_to, 20.0, 1.0)
	for s in sacs:
		AlveoliArt.draw_sac(self, Vector2(s.x, s.y), s.z, s.w, 1.0)


func _draw_drifter() -> void:
	if style == 2:  # frothy acid bubbles
		for c in circles:
			draw_circle(Vector2(c.x, c.y), c.z + 3.0, Color(0.3, 0.6, 0.15))
		for c in circles:
			var p := Vector2(c.x, c.y)
			draw_circle(p, c.z, Color(0.75, 0.97, 0.45))
			draw_circle(p, c.z * 0.7, Color(0.88, 1.0, 0.65, 0.7))
			draw_arc(p, c.z * 0.6, PI * 1.1, PI * 1.75, 12, Color(1, 1, 1, 0.85), 3.0)
		return
	if style == 3:  # dark blood clots
		for c in circles:
			draw_circle(Vector2(c.x, c.y), c.z + 3.0, Color(1.0, 0.7, 0.75))
		for c in circles:
			var p := Vector2(c.x, c.y)
			draw_circle(p, c.z, Color(0.36, 0.07, 0.22))
			draw_circle(p, c.z * 0.6, Color(0.52, 0.14, 0.34))
			draw_arc(p, c.z * 0.8, PI * 1.1, PI * 1.75, 12, Color(1.0, 0.8, 0.85, 0.7), 2.5)
		return
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 3.0, Color(1.0, 0.55, 0.55))
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, Color(0.78, 0.12, 0.16))
		draw_circle(p, c.z * 0.55, Color(0.58, 0.07, 0.11))
		draw_arc(p, c.z * 0.8, PI * 1.1, PI * 1.75, 12, Color(1.0, 0.7, 0.7, 0.6), 2.5)


func _draw_valve() -> void:
	# Strings (chordae tendineae) tying the flap to the wall
	for i in [1, 3]:
		var c := circles[i]
		for off in [-50.0, 30.0]:
			draw_line(Vector2(c.x, c.y), Vector2(off * valve_flip, -inward * 12.0), Color(1, 1, 1, 0.7), 2.0)
	# The flap itself: a chain of shrinking circles in pale valve tissue
	for c in circles:
		draw_circle(Vector2(c.x, c.y), c.z + 3.0, Color(0.3, 0.05, 0.12))
	for c in circles:
		var p := Vector2(c.x, c.y)
		draw_circle(p, c.z, Color(0.98, 0.85, 0.85))
		draw_circle(p, c.z * 0.55, Color(0.95, 0.7, 0.72))
