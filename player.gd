class_name VirusPlayer
extends Node2D
## The virus. Move with WASD / arrow keys, dash with Space.

signal died

const SPEED := 320.0
const ACCEL := 2200.0
const FRICTION := 1800.0
const DASH_SPEED := 1000.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 0.35  # short: stamina is what limits dashing now
const RADIUS := 18.0
const DASH_INFECT_BONUS := 16.0  # touch range grows while dashing
const MAX_STAMINA := 100.0
const RESPAWN_SHIELD := 3.0  # seconds of protection after losing a life
const DASH_COST := 35.0  # roughly two dashes from full, then you have to wait
const STAMINA_REGEN := 22.0  # per second
const REGEN_DELAY := 0.8  # seconds after a dash before stamina starts coming back

var velocity := Vector2.ZERO
var facing := Vector2.RIGHT
var dash_timer := 0.0
var cooldown_timer := 0.0
var bounds := Rect2(-1000, -1000, 2000, 2000)  # set by the level
var spin := 0.0
var trail: Array[Vector3] = []  # x, y (world position), z = remaining life
var camera: Camera2D
var dead := false
var controls_enabled := true
var invulnerable := false  # used while leaving the level
var shield_timer := 0.0  # > 0 while protected after a respawn
var stamina := MAX_STAMINA
var regen_delay_timer := 0.0
var regen_rate := STAMINA_REGEN  # set by the level: later levels recover slower
var low_flash := 0.0  # > 0 right after you try to dash without enough stamina


func _ready() -> void:
	add_to_group("player")
	z_index = 10
	_ensure_input_actions()
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)


func set_camera_limits(rect: Rect2) -> void:
	camera.limit_left = int(rect.position.x)
	camera.limit_top = int(rect.position.y)
	camera.limit_right = int(rect.end.x)
	camera.limit_bottom = int(rect.end.y)


func is_dashing() -> bool:
	return dash_timer > 0.0


## How far from the player's centre a cell can be touched.
func infect_radius() -> float:
	return RADIUS + (DASH_INFECT_BONUS if is_dashing() else 0.0)


func _physics_process(delta: float) -> void:
	if dead:
		return

	# Respawn shield: blink while it lasts
	if shield_timer > 0.0:
		shield_timer -= delta
	modulate.a = 0.4 if shield_timer > 0.0 and int(shield_timer * 8.0) % 2 == 0 else 1.0

	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input != Vector2.ZERO:
		facing = input.normalized()

	cooldown_timer = maxf(cooldown_timer - delta, 0.0)
	low_flash = maxf(low_flash - delta, 0.0)
	regen_delay_timer = maxf(regen_delay_timer - delta, 0.0)
	var could_dash := stamina >= DASH_COST
	if regen_delay_timer <= 0.0 and dash_timer <= 0.0:
		stamina = minf(stamina + regen_rate * delta, MAX_STAMINA)
	if not could_dash and stamina >= DASH_COST:
		SFX.play("dash_ready", -6.0)  # recovered enough for another dash

	if controls_enabled and Input.is_action_just_pressed("dash") and cooldown_timer <= 0.0 and dash_timer <= 0.0:
		if stamina >= DASH_COST:
			dash_timer = DASH_TIME
			cooldown_timer = DASH_COOLDOWN
			stamina -= DASH_COST
			regen_delay_timer = REGEN_DELAY
			SFX.play("dash", -3.0, randf_range(0.95, 1.05))
		else:
			low_flash = 0.4  # too tired: the HUD bar flashes

	if dash_timer > 0.0:
		dash_timer -= delta
		velocity = facing * DASH_SPEED
		trail.append(Vector3(global_position.x, global_position.y, 1.0))
	elif input != Vector2.ZERO:
		velocity = velocity.move_toward(input * SPEED, ACCEL * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)

	position += velocity * delta
	position = Obstacle.push_out(get_tree(), position, RADIUS * 0.85)
	position = position.clamp(
		bounds.position + Vector2(RADIUS, RADIUS),
		bounds.end - Vector2(RADIUS, RADIUS)
	)

	for i in range(trail.size() - 1, -1, -1):
		var t := trail[i]
		t.z -= delta * 4.0
		if t.z <= 0.0:
			trail.remove_at(i)
		else:
			trail[i] = t

	spin += delta * (1.5 + velocity.length() / 150.0)
	queue_redraw()


func is_shielded() -> bool:
	return shield_timer > 0.0


## Come back to life where you died, protected for a few seconds.
func respawn(pos: Vector2) -> void:
	dead = false
	position = pos
	velocity = Vector2.ZERO
	dash_timer = 0.0
	cooldown_timer = 0.0
	stamina = MAX_STAMINA
	trail.clear()
	shield_timer = RESPAWN_SHIELD
	queue_redraw()


func die() -> void:
	if dead or invulnerable or shield_timer > 0.0:
		return
	dead = true
	SFX.play("die")
	SFX.duck_ambient()
	velocity = Vector2.ZERO
	trail.clear()
	_burst()
	queue_redraw()
	died.emit()


func _burst() -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 40
	p.lifetime = 1.0
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 100.0
	p.initial_velocity_max = 320.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 8.0
	var g := Gradient.new()
	g.set_color(0, Color(0.4, 1.0, 0.55, 1.0))
	g.set_color(1, Color(0.4, 1.0, 0.55, 0.0))
	p.color_ramp = g
	add_child(p)
	p.emitting = true


func _draw() -> void:
	if dead:
		return

	# Dash afterimages
	for t in trail:
		draw_circle(to_local(Vector2(t.x, t.y)), RADIUS * t.z, Color(0.4, 1.0, 0.6, 0.35 * t.z))

	# Spikes
	var spikes := 12
	for i in spikes:
		var a := spin + i * TAU / spikes
		var dir := Vector2(cos(a), sin(a))
		draw_line(dir * RADIUS * 0.7, dir * (RADIUS + 9.0), Color(0.1, 0.3, 0.18), 6.0)
		draw_circle(dir * (RADIUS + 9.0), 5.0, Color(0.1, 0.3, 0.18))
		draw_line(dir * RADIUS * 0.7, dir * (RADIUS + 9.0), Color(0.3, 0.85, 0.45), 3.0)
		draw_circle(dir * (RADIUS + 9.0), 3.5, Color(0.75, 1.0, 0.55))

	# Body
	draw_circle(Vector2.ZERO, RADIUS + 3.0, Color(0.1, 0.3, 0.18))
	draw_circle(Vector2.ZERO, RADIUS, Color(0.25, 0.75, 0.4))
	draw_circle(Vector2.ZERO, RADIUS * 0.55, Color(0.55, 1.0, 0.6))

	if shield_timer > 0.0:
		draw_arc(Vector2.ZERO, RADIUS + 26.0, 0.0, TAU, 32, Color(0.6, 0.9, 1.0, 0.7), 3.0)

	# Stamina ring around the virus while it's recovering
	if stamina < MAX_STAMINA:
		var col := Color(0.5, 1.0, 0.7, 0.6) if stamina >= DASH_COST else Color(1.0, 0.5, 0.3, 0.75)
		draw_arc(Vector2.ZERO, RADIUS + 18.0, -PI / 2.0, -PI / 2.0 + TAU * stamina / MAX_STAMINA, 32, col, 3.0)


static func _ensure_input_actions() -> void:
	var map := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"dash": [KEY_SPACE],
	}
	for action in map.keys():
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var keys: Array = map[action]
		for k in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
