extends Node2D
## Level 5: The Brain. A boss fight in a single arena.
##
## The brain sits in the middle behind a blood-brain barrier. The fight loops through three phases:
##   1. BARRIER UP:   infect the neurons floating around the arena to break the barrier.
##                    Meanwhile the brain fights back (antibodies, lightning, white blood cells).
##   2. BARRIER DOWN: for a short time the brain is exposed. DASH into it to damage it.
##   3. Once a phase's worth of damage is done (or time runs out) the barrier regrows.
## Three phases (12 hits in all), each nastier than the last. Lives carry over from the earlier levels.

enum State { INTRO, SHIELDED, VULNERABLE, DEFEATED }

const CELL_SCENE := preload("res://cell.tscn")
const WBC_SCENE := preload("res://white_blood_cell.tscn")

const WORLD := Rect2(0, -450, 1600, 900)
const CENTER := Vector2(800, 0)
const BRAIN_R := 148.0
const SHIELD_R := 200.0
const MAX_HP := 12  # three phases of four hits
const STAMINA_BAR_W := 220.0
const CHARGE_TIME := 0.6  # the brain glows this long before a shot
const BOLT_WARN := 1.1
const BOLT_STRIKE := 0.3
const HIT_COOLDOWN := 0.55

# Per phase (index 0 is unused so you can index by phase 1..3)
const NEURONS_NEEDED := [0, 3, 4, 5]
const WINDOW_TIME := [0.0, 11.0, 10.0, 9.0]  # how long the barrier stays down
const WBC_CAP := [0, 0, 2, 3]
const ATTACK_GAP := [0.0, 2.3, 1.9, 1.6]
const PATTERNS := [
	[],
	["ring", "aimed"],
	["ring", "aimed", "lightning", "aimed"],
	["spiral", "aimed", "lightning", "ring"],
]

@export var level_name := "Level 5: The Brain"
@export var starting_lives := 3  ## only used if you start the game from this level

class Shot:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO

class Bolt:
	var x := 0.0
	var t := 0.0
	var struck := false

var state := State.INTRO
var stage := 1
var hp := MAX_HP
var hp_shown := float(MAX_HP)
var shield_up := true
var shield_alpha := 1.0
var barrier_progress := 0
var barrier_need := 3
var window_timer := 0.0
var intro_timer := 3.2
var hit_cd := 0.0
var bump_cd := 0.0
var hit_flash := 0.0
var shake := 0.0
var time := 0.0
var defeat_t := 0.0
var defeat_burst_t := 0.0
var brain_alpha := 1.0
var victory_shown := false
var can_restart := false
var game_over := false

var attack_timer := 2.0
var attack_i := 0
var pending := ""
var charge := 0.0
var spiral_time := 0.0
var spiral_tick := 0.0
var spiral_angle := 0.0

var shots: Array[Shot] = []
var bolts: Array[Bolt] = []
var neurons: Array[Node] = []
var folds_left: Array[PackedVector2Array] = []
var folds_right: Array[PackedVector2Array] = []
var rng := RandomNumberGenerator.new()

var bg: BrainBackground
var counter_label: Label
var hint_label: Label
var banner_label: Label
var boss_label: Label
var fade_rect: ColorRect
var banner_tween: Tween
var stamina_fill: ColorRect
var lives_display: Control
var boss_bar: Control
var hint_timer := 8.0

@onready var player: VirusPlayer = $Player


func _ready() -> void:
	rng.randomize()
	if GameState.lives < 0:  # a new game started from this level
		GameState.lives = starting_lives
	player.bounds = WORLD
	player.regen_rate = 24.0
	player.set_camera_limits(WORLD.grow(40.0))
	player.camera.zoom = Vector2(0.8, 0.8)  # zoom out so the whole arena fits on screen
	player.died.connect(_on_player_died)

	_build_scenery()
	_build_folds()
	_build_hud()

	fade_rect.color.a = 1.0
	create_tween().tween_property(fade_rect, "color:a", 0.0, 0.8)
	_show_banner(level_name, 2.2)

	SFX.play_ambient("ambient_artery")
	SFX.play("level_start", -4.0)


# --- Scenery --------------------------------------------------------------------

func _build_scenery() -> void:
	var lumen := LumenBackground.new()
	lumen.world = WORLD
	lumen.plasma_color = Color(0.24, 0.18, 0.44)
	lumen.edge_darken = 0.35
	lumen.center_lighten = 0.18
	lumen.z_index = -30
	add_child(lumen)

	bg = BrainBackground.new()
	bg.world = WORLD
	bg.z_index = -25
	add_child(bg)

	var walls := VesselWalls.new()
	walls.world = WORLD
	walls.wall_color = Color(0.58, 0.46, 0.76)
	walls.edge_color = Color(0.17, 0.08, 0.32)
	walls.seed_value = 5151
	walls.style = 0
	walls.z_index = -5
	add_child(walls)


## The wrinkles on the brain: wobbly arcs on concentric ellipses, one set per hemisphere.
func _build_folds() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for side in [-1.0, 1.0]:
		var list: Array[PackedVector2Array] = folds_left if side < 0.0 else folds_right
		for k in 4:
			var s := 0.84 - 0.2 * k
			var arcs := 2 if k < 2 else 1
			for j in arcs:
				var a0 := r.randf_range(0.0, TAU)
				var span := r.randf_range(1.6, 3.4)
				var ph := r.randf() * TAU
				var pts := PackedVector2Array()
				var a := a0
				while a < a0 + span:
					var rr := s * (1.0 + 0.1 * sin(a * 6.0 + ph))
					pts.append(Vector2(side * 60.0 + cos(a) * 88.0 * rr, sin(a) * 134.0 * rr))
					a += 0.1
				list.append(pts)


# --- HUD ------------------------------------------------------------------------

func _build_hud() -> void:
	var vig_layer := CanvasLayer.new()
	add_child(vig_layer)
	var vignette_color := Color(0.06, 0.0, 0.16, 0.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.55, 1.0])
	g.colors = PackedColorArray([Color(vignette_color, 0.0), vignette_color])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var vig := TextureRect.new()
	vig.texture = tex
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig_layer.add_child(vig)

	var hud := CanvasLayer.new()
	add_child(hud)
	counter_label = _make_label(hud, 24)
	counter_label.position = Vector2(24, 16)

	# Stamina bar (a tick marks how much one dash costs)
	var bar := ColorRect.new()
	bar.color = Color(0, 0, 0, 0.45)
	bar.size = Vector2(STAMINA_BAR_W, 16)
	bar.position = Vector2(24, 66)
	hud.add_child(bar)
	stamina_fill = ColorRect.new()
	stamina_fill.position = Vector2(2, 2)
	stamina_fill.size = Vector2(STAMINA_BAR_W - 4.0, 12)
	bar.add_child(stamina_fill)
	var tick := ColorRect.new()
	tick.color = Color(1, 1, 1, 0.8)
	tick.size = Vector2(2, 16)
	tick.position = Vector2(STAMINA_BAR_W * VirusPlayer.DASH_COST / VirusPlayer.MAX_STAMINA, 0)
	bar.add_child(tick)
	var dash_label := _make_label(hud, 16)
	dash_label.text = "DASH"
	dash_label.position = Vector2(STAMINA_BAR_W + 34.0, 64)

	# Lives: one little virus per life
	lives_display = Control.new()
	lives_display.position = Vector2(24, 94)
	lives_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lives_display.draw.connect(_draw_lives)
	hud.add_child(lives_display)

	# Boss health bar along the top
	boss_bar = Control.new()
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boss_bar.draw.connect(_draw_boss_bar)
	hud.add_child(boss_bar)
	boss_label = _make_label(hud, 22)
	boss_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.offset_top = 10
	boss_label.text = "THE BRAIN"

	hint_label = _make_label(hud, 20)
	_fill_rect(hint_label)
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint_label.offset_bottom = -24
	hint_label.text = "Infect the neurons to break the blood-brain barrier  -  then DASH into the brain!"

	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 5
	add_child(fade_layer)
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_layer.add_child(fade_rect)

	var top := CanvasLayer.new()
	top.layer = 10
	add_child(top)
	banner_label = _make_label(top, 44)
	_fill_rect(banner_label)
	banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_label.modulate.a = 0.0


func _make_label(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(l)
	return l


func _fill_rect(l: Label) -> void:
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _draw_lives() -> void:
	for i in maxi(starting_lives, GameState.lives):
		var c := Vector2(14 + i * 34, 14)
		var a := 1.0 if i < GameState.lives else 0.25  # lost lives fade out
		for k in 8:
			var d := Vector2.from_angle(k * TAU / 8.0)
			lives_display.draw_line(c + d * 8.0, c + d * 15.0, Color(0.1, 0.3, 0.18, a), 5.0)
			lives_display.draw_line(c + d * 8.0, c + d * 15.0, Color(0.3, 0.85, 0.45, a), 3.0)
		lives_display.draw_circle(c, 11.0, Color(0.1, 0.3, 0.18, a))
		lives_display.draw_circle(c, 9.0, Color(0.25, 0.75, 0.4, a))
		lives_display.draw_circle(c, 5.0, Color(0.55, 1.0, 0.6, a))


## Twelve segments in three groups of four: one group per phase of the fight.
func _draw_boss_bar() -> void:
	var w := clampf(boss_bar.size.x - 640.0, 300.0, 560.0)
	var x0 := (boss_bar.size.x - w) * 0.5
	var y0 := 46.0
	var h := 18.0
	var gaps := 2.0 * 12.0 + 9.0 * 4.0
	var seg_w := (w - gaps) / float(MAX_HP)
	boss_bar.draw_rect(Rect2(x0 - 5.0, y0 - 5.0, w + 10.0, h + 10.0), Color(0, 0, 0, 0.55))
	var x := x0
	for i in MAX_HP:
		boss_bar.draw_rect(Rect2(x, y0, seg_w, h), Color(1, 1, 1, 0.12))
		var fill := clampf(hp_shown - i, 0.0, 1.0)
		if fill > 0.0:
			var col := Color(1.0, 0.55, 0.7).lerp(Color(1.0, 0.2, 0.25), (_stage_for_index(i) - 1) * 0.5)
			boss_bar.draw_rect(Rect2(x, y0, seg_w * fill, h), col)
		x += seg_w + (12.0 if (i + 1) % 4 == 0 else 4.0)


## Which phase the hit-point segment `i` belongs to (segments 0-3 are cleared in the last phase).
func _stage_for_index(i: int) -> int:
	return 3 - floori(i / 4.0)


func _update_stamina_bar() -> void:
	stamina_fill.size.x = (STAMINA_BAR_W - 4.0) * player.stamina / VirusPlayer.MAX_STAMINA
	var col := Color(0.45, 1.0, 0.6) if player.stamina >= VirusPlayer.DASH_COST else Color(1.0, 0.6, 0.25)
	if player.low_flash > 0.0:  # tried to dash while exhausted
		col = Color(1.0, 0.2, 0.2) if int(player.low_flash * 20.0) % 2 == 0 else Color.WHITE
	stamina_fill.color = col


func _update_counter() -> void:
	match state:
		State.SHIELDED:
			counter_label.text = "Barrier: %d / %d neurons" % [barrier_progress, barrier_need]
		State.VULNERABLE:
			counter_label.text = "BARRIER DOWN!  %ds" % ceili(window_timer)
		_:
			counter_label.text = ""
	boss_label.text = "THE BRAIN" if state == State.INTRO or state == State.DEFEATED else "THE BRAIN  -  Phase %d" % stage


func _show_hint(text: String, seconds: float) -> void:
	hint_label.text = text
	hint_timer = seconds


func _show_banner(text: String, fade_after: float = 0.0) -> void:
	if banner_tween:
		banner_tween.kill()
	banner_label.text = text
	banner_label.modulate.a = 1.0
	if fade_after > 0.0:
		banner_tween = create_tween()
		banner_tween.tween_interval(fade_after)
		banner_tween.tween_property(banner_label, "modulate:a", 0.0, 1.0)


# --- Fight flow -----------------------------------------------------------------

func _stage_for(h: int) -> int:
	if h > 8:
		return 1
	if h > 4:
		return 2
	return 3


## The barrier goes up and a new set of neurons appears.
func _begin_shielded(first: bool) -> void:
	state = State.SHIELDED
	stage = _stage_for(hp)
	shield_up = true
	barrier_progress = 0
	var need: int = NEURONS_NEEDED[stage]
	_spawn_neurons(need + 1)
	barrier_need = mini(need, neurons.size())
	_spawn_wbcs()
	attack_timer = 1.5
	charge = 0.0
	pending = ""
	spiral_time = 0.0
	if not first:
		shots.clear()
	_show_hint("Infect the neurons to break the blood-brain barrier!", 6.0)


func _spawn_neurons(count: int) -> void:
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < count and tries < 600:
		tries += 1
		var pos := Vector2(rng.randf_range(130.0, 1470.0), rng.randf_range(-290.0, 330.0))  # keeps clear of the boss bar
		if pos.distance_to(CENTER) < SHIELD_R + 90.0 or pos.distance_to(player.position) < 160.0:
			continue
		var ok := true
		for q in placed:
			if q.distance_to(pos) < 190.0:
				ok = false
				break
		if ok:
			placed.append(pos)
	for pos in placed:
		var cell = CELL_SCENE.instantiate()
		cell.position = pos
		cell.world_rect = WORLD
		cell.body_color = Color(0.98, 0.8, 0.35)  # golden neurons
		cell.drift_mult = 0.0  # they hover in place
		cell.infected.connect(_on_neuron_infected)
		add_child(cell)
		neurons.append(cell)


func _spawn_wbcs() -> void:
	var cap: int = WBC_CAP[stage]
	var have := get_tree().get_nodes_in_group("wbcs").size()
	for i in maxi(cap - have, 0):
		var wbc = WBC_SCENE.instantiate()
		# Come in from the far side of the arena so they don't land right on top of you
		var far_x := 110.0 if player.position.x > CENTER.x else 1490.0
		wbc.position = Vector2(far_x, rng.randf_range(-300.0, 300.0))
		wbc.world_rect = WORLD
		wbc.flow = 0.0
		wbc.chase_speed = 235.0 + 20.0 * stage
		wbc.detect_range = 420.0
		wbc.alert_time = 0.4
		wbc.lose_range = 700.0
		add_child(wbc)


func _on_neuron_infected() -> void:
	if state != State.SHIELDED:
		return
	barrier_progress += 1
	shake = maxf(shake, 0.25)
	if barrier_progress >= barrier_need:
		_break_barrier()
	else:
		_show_hint("The barrier is weakening...  %d more!" % (barrier_need - barrier_progress), 3.0)


func _break_barrier() -> void:
	state = State.VULNERABLE
	shield_up = false
	window_timer = WINDOW_TIME[stage]
	hit_cd = 0.3
	shake = 0.8
	charge = 0.0
	pending = ""
	attack_timer = maxf(attack_timer, 1.2)
	SFX.play("exit_open")
	_burst(CENTER, Color(0.6, 0.9, 1.0), 60, 420.0)
	for n in neurons:
		if is_instance_valid(n):
			get_tree().create_timer(0.6).timeout.connect(n.queue_free)
	neurons.clear()
	_show_banner("BARRIER DOWN!\nDASH INTO THE BRAIN!", 1.0)
	_show_hint("Dash (Space) into the exposed brain to hurt it!", 6.0)


## The exposed window is over: either the brain took this phase's damage, or time ran out.
func _end_window(by_damage: bool) -> void:
	if hp <= 0:
		_defeat()
		return
	if by_damage:
		SFX.play("level_start", -2.0)
		_show_banner("PHASE %d" % _stage_for(hp), 1.6)
	else:
		SFX.play("exit_sealed", -2.0)
		_show_banner("The barrier regrows!", 1.4)
	_begin_shielded(false)


func _hit_brain(dir: Vector2) -> void:
	hp -= 1
	hit_cd = HIT_COOLDOWN
	hit_flash = 1.0
	shake = 1.0
	SFX.play("die", -7.0, 1.4)
	_burst(CENTER + dir * BRAIN_R, Color(1.0, 0.8, 0.9), 36, 300.0)
	player.dash_timer = 0.0
	player.velocity = dir * 650.0
	if hp <= 0 or hp == 8 or hp == 4:
		_end_window(true)


func _defeat() -> void:
	state = State.DEFEATED
	shield_up = false
	shots.clear()
	bolts.clear()
	player.invulnerable = true
	for w in get_tree().get_nodes_in_group("wbcs"):
		w.queue_free()
	for n in neurons:
		if is_instance_valid(n):
			n.queue_free()
	neurons.clear()
	SFX.play("die")
	SFX.fade_out_ambient(3.0)
	_show_banner("")
	_show_hint("", 0.0)


func _update_defeat(delta: float) -> void:
	defeat_t += delta
	shake = maxf(shake, 0.5)
	defeat_burst_t -= delta
	if defeat_burst_t <= 0.0 and defeat_t < 3.0:
		defeat_burst_t = 0.14
		var p := CENTER + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 130.0)
		var col := Color(1.0, 0.7, 0.85) if rng.randf() < 0.5 else Color(0.7, 0.95, 1.0)
		_burst(p, col, 24, 280.0)
	brain_alpha = 1.0 - clampf((defeat_t - 1.8) / 1.4, 0.0, 1.0)
	if defeat_t >= 3.4 and not victory_shown:
		victory_shown = true
		can_restart = true
		SFX.play("level_complete")
		_show_banner("THE BRAIN IS INFECTED\nYou win!\n\n(press R to play again)")


func _on_player_died() -> void:
	GameState.lives -= 1
	lives_display.queue_redraw()
	if GameState.lives > 0:
		var left := "%d %s left" % [GameState.lives, "life" if GameState.lives == 1 else "lives"]
		_show_banner("DESTROYED BY THE IMMUNE SYSTEM\n%s" % left, 1.2)
		get_tree().create_timer(1.4).timeout.connect(_respawn_player)
	else:
		can_restart = true
		game_over = true
		_show_banner("GAME OVER\nYou ran out of lives\n\n(press R to go back to Level 1)")


func _respawn_player() -> void:
	shots.clear()  # a clean slate so you don't respawn into a wall of antibodies
	bolts.clear()
	player.respawn(player.position)
	SFX.play_ambient("ambient_artery")


func _unhandled_input(event: InputEvent) -> void:
	if can_restart and event is InputEventKey and event.pressed and event.keycode == KEY_R:
		GameState.lives = -1  # fresh lives for the new run
		get_tree().change_scene_to_file(GameState.FIRST_LEVEL)


# --- Attacks --------------------------------------------------------------------

func _update_attacks(delta: float) -> void:
	if player.dead or game_over:
		return

	# The spiral is a stream of shots that keeps going on its own
	if spiral_time > 0.0:
		spiral_time -= delta
		spiral_tick -= delta
		if spiral_tick <= 0.0:
			spiral_tick = 0.15
			spiral_angle += 0.38
			for arm in 2:
				var dir := Vector2.from_angle(spiral_angle + arm * PI)
				_shoot(CENTER + dir * BRAIN_R, dir * 230.0)

	if charge > 0.0:  # the brain glows, then fires
		charge -= delta
		if charge <= 0.0:
			_fire(pending)
		return

	attack_timer -= delta
	if attack_timer <= 0.0:
		var seq: Array = PATTERNS[stage]
		var next: String = seq[attack_i % seq.size()]
		attack_i += 1
		if state == State.VULNERABLE and next == "spiral":
			next = "ring"
		pending = next
		if next == "lightning":
			_fire(next)  # bolts have their own warning
		else:
			charge = CHARGE_TIME


func _fire(kind: String) -> void:
	var gap: float = ATTACK_GAP[stage]
	if state == State.VULNERABLE:
		gap *= 1.5  # ease off a little while it's exposed so you can focus on dashing
	attack_timer = gap
	match kind:
		"ring":
			var n := 10 + 2 * stage
			var speed := 170.0 + 20.0 * stage
			var off := rng.randf() * TAU
			for i in n:
				var dir := Vector2.from_angle(off + i * TAU / n)
				_shoot(CENTER + dir * BRAIN_R, dir * speed)
		"aimed":
			var count := 3 if stage < 3 else 5
			var base := (player.position - CENTER).angle()
			for i in count:
				var dir := Vector2.from_angle(base + (i - (count - 1) * 0.5) * 0.22)
				_shoot(CENTER + dir * BRAIN_R, dir * (280.0 + 30.0 * stage))
		"spiral":
			spiral_time = 3.0
			spiral_tick = 0.0
			attack_timer = 3.0 + gap
		"lightning":
			_fire_lightning()
	if kind != "lightning":
		SFX.play("dash", -4.0, 0.6)


func _fire_lightning() -> void:
	var xs: Array[float] = [clampf(player.position.x + rng.randf_range(-30.0, 30.0), 80.0, 1520.0)]
	var tries := 0
	while xs.size() < 1 + stage and tries < 60:
		tries += 1
		var x := rng.randf_range(80.0, 1520.0)
		var ok := true
		for e in xs:
			if absf(x - e) < 170.0:
				ok = false
				break
		if ok:
			xs.append(x)
	for x in xs:
		var b := Bolt.new()
		b.x = x
		bolts.append(b)
	SFX.play("wbc_alert", -3.0, 1.3)


func _shoot(pos: Vector2, vel: Vector2) -> void:
	var s := Shot.new()
	s.pos = pos
	s.vel = vel
	shots.append(s)


func _update_shots(delta: float) -> void:
	var bounds := WORLD.grow(80.0)
	for i in range(shots.size() - 1, -1, -1):
		var s := shots[i]
		s.pos += s.vel * delta
		if not bounds.has_point(s.pos):
			shots.remove_at(i)
		elif not player.dead and s.pos.distance_to(player.position) < 11.0 + VirusPlayer.RADIUS * 0.6:
			if not player.is_shielded():
				shots.remove_at(i)
				player.die()


func _update_bolts(delta: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var b := bolts[i]
		b.t += delta
		if not b.struck and b.t >= BOLT_WARN:
			b.struck = true
			shake = maxf(shake, 0.35)
			SFX.play("dash", 0.0, 1.8)
		if b.struck and b.t < BOLT_WARN + BOLT_STRIKE and not player.dead and absf(player.position.x - b.x) < 24.0:
			player.die()
		if b.t > BOLT_WARN + BOLT_STRIKE + 0.15:
			bolts.remove_at(i)


## The brain (and its barrier) are solid. Dashing into the exposed brain hurts it.
func _collide_bodies() -> void:
	var solid := SHIELD_R if shield_up else BRAIN_R
	for w in get_tree().get_nodes_in_group("wbcs"):
		var wn := w as Node2D
		var wd := wn.position - CENTER
		var wmin := solid + 38.0
		if wd.length() < wmin:
			wn.position = CENTER + wd.normalized() * wmin

	if player.dead:
		return
	var d := player.position - CENTER
	var l := d.length()
	var dir := d / maxf(l, 0.001)
	if state == State.VULNERABLE and hit_cd <= 0.0 and player.is_dashing() and l < BRAIN_R + VirusPlayer.RADIUS + 14.0:
		_hit_brain(dir)
		return
	var min_d := solid + VirusPlayer.RADIUS
	if l < min_d:
		player.position = CENTER + dir * min_d
		if shield_up:
			player.velocity = dir * 420.0  # the barrier shoves you back
			if bump_cd <= 0.0:
				bump_cd = 0.5
				SFX.play("exit_sealed", -6.0)
				_burst(CENTER + dir * SHIELD_R, Color(0.6, 0.9, 1.0), 12, 200.0)
		elif state == State.VULNERABLE and hit_cd <= 0.0 and bump_cd <= 0.0:
			bump_cd = 2.0
			_show_hint("You have to DASH into it (Space)!", 2.5)


func _burst(pos: Vector2, col: Color, amount: int, speed: float) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 5
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.scale_amount_min = 3.0
	p.scale_amount_max = 8.0
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col, 0.0))
	p.color_ramp = g
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


# --- Per-frame ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	time += delta
	hit_cd = maxf(hit_cd - delta, 0.0)
	bump_cd = maxf(bump_cd - delta, 0.0)
	hit_flash = maxf(hit_flash - delta * 3.0, 0.0)
	shake = maxf(shake - delta * 2.0, 0.0)
	player.camera.offset = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake * 14.0
	shield_alpha = move_toward(shield_alpha, 1.0 if shield_up else 0.0, delta * 2.0)
	hp_shown = move_toward(hp_shown, float(hp), delta * 6.0)
	bg.energy = move_toward(bg.energy, (stage - 1) * 0.5 + (0.3 if charge > 0.0 else 0.0), delta)

	match state:
		State.INTRO:
			intro_timer -= delta
			if intro_timer <= 0.0:
				_begin_shielded(true)
		State.SHIELDED:
			_update_attacks(delta)
		State.VULNERABLE:
			window_timer -= delta
			_update_attacks(delta)
			if window_timer <= 0.0:
				_end_window(false)
		State.DEFEATED:
			_update_defeat(delta)

	_update_shots(delta)
	_update_bolts(delta)
	_collide_bodies()


func _process(delta: float) -> void:
	hint_timer -= delta
	hint_label.modulate.a = clampf(hint_timer, 0.0, 1.0)
	_update_stamina_bar()
	_update_counter()
	boss_bar.queue_redraw()
	queue_redraw()


# --- Drawing --------------------------------------------------------------------

func _jit(i: float, s: float) -> float:
	return fposmod(sin(i * 12.9898 + s * 78.233) * 43758.5453, 1.0) * 2.0 - 1.0


func _a(c: Color) -> Color:
	c.a *= brain_alpha
	return c


func _draw() -> void:
	_draw_arena_edges()
	_draw_bolts()
	_draw_brain()
	_draw_shield()
	_draw_shots()


func _draw_arena_edges() -> void:
	for i in 6:
		var al := 0.035 * (6 - i)
		draw_rect(Rect2(WORLD.position.x + i * 14.0, WORLD.position.y, 14.0, WORLD.size.y), Color(0.7, 0.6, 1.0, al))
		draw_rect(Rect2(WORLD.end.x - (i + 1) * 14.0, WORLD.position.y, 14.0, WORLD.size.y), Color(0.7, 0.6, 1.0, al))
	for x in [WORLD.position.x, WORLD.end.x]:
		draw_line(Vector2(x, WORLD.position.y), Vector2(x, WORLD.end.y), Color(0.75, 0.65, 1.0, 0.5), 4.0)


func _hemisphere(side: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 56
	for i in n:
		var a := TAU * i / n
		var bump := 1.0 + 0.035 * sin(a * 9.0 + side * 1.3 + time * 0.9) + 0.02 * sin(a * 5.0 - time * 0.7)
		pts.append(Vector2(side * 60.0 + cos(a) * 90.0 * bump, sin(a) * 136.0 * bump))
	return pts


func _draw_brain() -> void:
	if state == State.DEFEATED and brain_alpha <= 0.0:
		return
	var rage := (stage - 1) * 0.5
	var throb := 1.0 + 0.025 * sin(time * (2.5 + stage)) + (0.03 * sin(time * 40.0) if state == State.DEFEATED else 0.0)
	var charging := 1.0 - charge / CHARGE_TIME if charge > 0.0 else 0.0
	var exposed := state == State.VULNERABLE

	var body := Color(0.95, 0.64, 0.72).lerp(Color(0.96, 0.42, 0.46), rage).lerp(Color(1, 1, 1), charging * 0.25)
	var fold_col := Color(0.78, 0.38, 0.5).lerp(Color(0.62, 0.2, 0.3), rage)
	var outline := Color(0.38, 0.1, 0.25)
	if exposed:
		var glow := 0.5 + 0.5 * sin(time * 8.0)
		body = body.lerp(Color(1.0, 0.92, 0.85), 0.35)
		fold_col = Color(0.35, 0.95, 1.0).lerp(Color(1, 1, 1), glow * 0.4)

	# Glow behind the brain: charging up, or exposed
	if charging > 0.0:
		draw_circle(CENTER, BRAIN_R * (1.15 + 0.35 * charging), _a(Color(1.0, 0.4, 0.5, 0.12 + 0.18 * charging)))
		draw_arc(CENTER, BRAIN_R * (1.9 - 0.7 * charging), 0.0, TAU, 48, _a(Color(1.0, 0.8, 0.5, 0.6 * charging)), 4.0)
	if exposed:
		draw_circle(CENTER, BRAIN_R * 1.5, _a(Color(0.5, 0.95, 1.0, 0.12)))
		draw_circle(CENTER, BRAIN_R * 1.2, _a(Color(0.7, 1.0, 1.0, 0.14)))

	draw_set_transform_matrix(Transform2D(0.0, Vector2(throb, throb), 0.0, CENTER))
	for side in [-1.0, 1.0]:
		var pts := _hemisphere(side)
		draw_colored_polygon(pts, _a(body))
		var folds: Array[PackedVector2Array] = folds_left if side < 0.0 else folds_right
		for f in folds:
			if exposed:
				draw_polyline(f, _a(Color(fold_col, 0.3)), 11.0)
			draw_polyline(f, _a(fold_col), 4.5)
		if hit_flash > 0.0:
			draw_colored_polygon(pts, _a(Color(1, 1, 1, hit_flash * 0.75)))
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, _a(outline), 6.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)

	# Little arrows pointing at the exposed brain
	if exposed and not player.dead:
		for i in 6:
			var a := time * 0.8 + i * TAU / 6.0
			var from := CENTER + Vector2.from_angle(a) * (BRAIN_R + 62.0 + 8.0 * sin(time * 6.0))
			var to := CENTER + Vector2.from_angle(a) * (BRAIN_R + 30.0)
			draw_line(from, to, Color(0.7, 1.0, 1.0, 0.7), 4.0)


func _draw_shield() -> void:
	if shield_alpha <= 0.01:
		return
	var a := shield_alpha
	draw_circle(CENTER, SHIELD_R, Color(0.5, 0.85, 1.0, 0.07 * a))
	draw_arc(CENTER, SHIELD_R - 8.0, 0.0, TAU, 64, Color(0.6, 0.9, 1.0, 0.14 * a), 12.0)
	var segs := 14
	var lit := segs
	if state == State.SHIELDED:  # the barrier cracks open as you infect neurons
		lit = ceili(segs * (1.0 - float(barrier_progress) / float(maxi(barrier_need, 1))))
	for i in lit:
		var a0 := time * 0.3 + i * TAU / segs
		draw_arc(CENTER, SHIELD_R, a0, a0 + TAU / segs * 0.8, 10, Color(0.65, 0.92, 1.0, 0.85 * a), 5.0)


func _draw_shots() -> void:
	for s in shots:
		var dir := s.vel.normalized()
		var perp := dir.orthogonal()
		var tip_l := s.pos + dir * 10.0 + perp * 9.0
		var tip_r := s.pos + dir * 10.0 - perp * 9.0
		var tail := s.pos - dir * 12.0
		draw_circle(s.pos, 16.0, Color(1.0, 0.45, 0.85, 0.16))
		# Antibody: a Y shape pointing the way it's flying
		for pass_i in 2:
			var col := Color(0.3, 0.05, 0.35) if pass_i == 0 else Color(1.0, 0.92, 1.0)
			var w := 7.0 if pass_i == 0 else 3.5
			draw_line(tail, s.pos, col, w)
			draw_line(s.pos, tip_l, col, w)
			draw_line(s.pos, tip_r, col, w)
			draw_circle(tip_l, w * 0.7, col)
			draw_circle(tip_r, w * 0.7, col)


func _draw_bolts() -> void:
	var y0 := WORLD.position.y
	var y1 := WORLD.end.y
	for b in bolts:
		if not b.struck:
			# Warning: a flashing strip that gets more urgent
			var urgency := b.t / BOLT_WARN
			var flash := 0.5 + 0.5 * sin(b.t * (10.0 + 20.0 * urgency))
			draw_rect(Rect2(b.x - 24.0, y0, 48.0, y1 - y0), Color(1.0, 0.9, 0.3, 0.05 + 0.13 * flash * urgency))
			draw_line(Vector2(b.x, y0), Vector2(b.x, y1), Color(1.0, 0.9, 0.3, 0.3 + 0.4 * flash), 3.0)
		elif b.t < BOLT_WARN + BOLT_STRIKE + 0.15:
			var fade := clampf(1.0 - (b.t - BOLT_WARN - BOLT_STRIKE) / 0.15, 0.0, 1.0)
			draw_rect(Rect2(b.x - 36.0, y0, 72.0, y1 - y0), Color(0.6, 0.9, 1.0, 0.22 * fade))
			var pts := PackedVector2Array()
			var seed_t := float(int(time * 30.0))
			var y := y0
			var i := 0
			while y <= y1:
				pts.append(Vector2(b.x + _jit(i, seed_t + b.x) * 22.0, y))
				y += 45.0
				i += 1
			draw_polyline(pts, Color(0.5, 0.85, 1.0, 0.55 * fade), 16.0)
			draw_polyline(pts, Color(1, 1, 1, fade), 6.0)
