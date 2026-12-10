extends Node2D
## White blood cell. Wanders until it spots you, pauses for a moment ("!"), then hunts you down.
## You can outrun it with normal movement, and a dash easily leaves it behind.
## Get far enough away and it loses sight of you: it heads to the last place it saw you ("?"), then gives up.

enum State { WANDER, ALERT, CHASE, SEARCH }

const RADIUS := 38.0
const WANDER_SPEED := 50.0
const CHASE_SPEED := 270.0
const ACCEL := 700.0
const DETECT_RANGE := 380.0
const LOSE_RANGE := 640.0
const ALERT_TIME := 0.45
const SEARCH_TIME := 2.5  # how long it keeps looking after losing you
const SEARCH_SPEED_MULT := 0.55  # it hunts for you more slowly than it chases

var state := State.WANDER
var world_rect := Rect2()  # set by the level
var flow := 0.0  # set by the level, pushes it along with the blood
var velocity := Vector2.ZERO
var wander_dir := Vector2.RIGHT
var wander_timer := 0.0
var alert_timer := 0.0
var search_timer := 0.0
var last_seen := Vector2.ZERO  # where it last had you in sight
var time := 0.0
var phase := 0.0
var player: VirusPlayer
# Tuned per level by the level script (the consts above are the defaults)
var chase_speed := CHASE_SPEED
var detect_range := DETECT_RANGE
var lose_range := LOSE_RANGE
var alert_time := ALERT_TIME


func _ready() -> void:
	add_to_group("wbcs")
	phase = randf() * TAU
	wander_dir = Vector2.from_angle(randf() * TAU)
	wander_timer = randf_range(0.5, 2.0)
	player = get_tree().get_first_node_in_group("player") as VirusPlayer


## Used by the SFX autoload to swell the danger loop while something is hunting you.
func is_chasing() -> bool:
	return state == State.CHASE


func _physics_process(delta: float) -> void:
	time += delta

	var target_alive := player != null and not player.dead and not player.is_shielded()
	var dist := INF
	if target_alive:
		dist = global_position.distance_to(player.global_position)
	else:
		state = State.WANDER

	var desired := Vector2.ZERO
	match state:
		State.WANDER:
			wander_timer -= delta
			if wander_timer <= 0.0:
				wander_dir = Vector2.from_angle(randf() * TAU)
				wander_timer = randf_range(1.5, 3.0)
			desired = wander_dir * WANDER_SPEED + Vector2(flow, 0.0)
			if dist < detect_range:
				state = State.ALERT
				alert_timer = alert_time
				SFX.play_at("wbc_alert", global_position, 900.0, -2.0)
		State.ALERT:
			alert_timer -= delta
			if alert_timer <= 0.0:
				state = State.CHASE
		State.CHASE:
			last_seen = player.global_position
			desired = global_position.direction_to(last_seen) * chase_speed
			if dist > lose_range:  # too far away: it loses sight of you
				state = State.SEARCH
				search_timer = SEARCH_TIME
		State.SEARCH:
			search_timer -= delta
			var to_spot := last_seen - global_position
			if to_spot.length() > 20.0:
				desired = to_spot.normalized() * chase_speed * SEARCH_SPEED_MULT
			if dist < detect_range:  # spotted you again
				state = State.ALERT
				alert_timer = alert_time
				SFX.play_at("wbc_alert", global_position, 900.0, -2.0)
			elif search_timer <= 0.0:
				state = State.WANDER
				wander_timer = 0.0

	velocity = velocity.move_toward(desired, ACCEL * delta)

	# Don't stack on top of other white blood cells
	for o in get_tree().get_nodes_in_group("wbcs"):
		var other := o as Node2D
		if other == null or other == self:
			continue
		var d := global_position - other.global_position
		var l := d.length()
		if l > 0.01 and l < RADIUS * 2.0:
			velocity += d / l * 250.0 * delta

	position += velocity * delta
	position = Obstacle.push_out(get_tree(), position, RADIUS * 0.9)
	position = position.clamp(
		world_rect.position + Vector2(RADIUS, RADIUS),
		world_rect.end - Vector2(RADIUS, RADIUS)
	)

	# Touch the virus and it's over
	if target_alive and dist < RADIUS * 0.85 + VirusPlayer.RADIUS * 0.6:
		player.die()

	if Cull.near_camera(self, 200.0):
		queue_redraw()


func _draw() -> void:
	var chasing := state == State.CHASE
	var wobble := 0.10 if chasing else 0.06

	# Threat glow
	if chasing:
		draw_circle(Vector2.ZERO, RADIUS * 1.55, Color(1.0, 0.2, 0.2, 0.13))
	elif state == State.ALERT:
		draw_circle(Vector2.ZERO, RADIUS * 1.45, Color(1.0, 0.9, 0.2, 0.15))

	# Wobbly body
	var pts := PackedVector2Array()
	var n := 36
	for i in n:
		var a := TAU * i / n
		var r := RADIUS * (1.0 + wobble * sin(a * 4.0 + time * 3.0 + phase) + 0.05 * sin(a * 2.0 - time * 2.0))
		pts.append(Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, Color(0.93, 0.95, 1.0))
	var outline := pts.duplicate()
	outline.append(pts[0])
	var edge := Color(1.0, 0.3, 0.3) if chasing else Color(0.55, 0.65, 0.9)
	draw_polyline(outline, edge, 3.5)

	# Granules
	for i in 10:
		var a := i * 2.4 + phase
		var rr := RADIUS * (0.3 + 0.5 * fmod(i * 0.37, 1.0))
		draw_circle(Vector2(cos(a), sin(a)) * rr, 2.5, Color(0.75, 0.8, 0.95))

	# Three-lobed nucleus
	for i in 3:
		var a := time * 0.5 + phase + i * TAU / 3.0
		draw_circle(Vector2(cos(a), sin(a)) * RADIUS * 0.28, RADIUS * 0.26, Color(0.45, 0.4, 0.78))

	# "?" while it's looking for you
	if state == State.SEARCH:
		var col := Color(0.6, 0.85, 1.0)
		draw_arc(Vector2(0, -RADIUS - 28), 8.0, PI, TAU + PI * 0.5, 14, col, 5.0)
		draw_line(Vector2(0, -RADIUS - 20), Vector2(0, -RADIUS - 15), col, 5.0)
		draw_circle(Vector2(0, -RADIUS - 6), 3.5, col)

	# "!" when it has spotted you
	if state == State.ALERT:
		draw_line(Vector2(0, -RADIUS - 34), Vector2(0, -RADIUS - 16), Color(1.0, 0.85, 0.1), 5.0)
		draw_circle(Vector2(0, -RADIUS - 7), 3.5, Color(1.0, 0.85, 0.1))
