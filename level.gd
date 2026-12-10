extends Node2D
## A generic level. Each level scene (level_1.tscn, level_2.tscn, ...) just sets the
## exported properties below. Swim to the right-hand end to move on to the next body part.

const CELL_SCENE := preload("res://cell.tscn")
const WBC_SCENE := preload("res://white_blood_cell.tscn")
const STAMINA_BAR_W := 220.0

@export var level_name := "The Bloodstream"
## Scene to load when the player leaves through the exit. Empty = this is the last level.
@export_file("*.tscn") var next_level := ""
@export var level_length := 4500.0
@export var cell_count := 12
## How many cells must be infected before the exit opens (0 = always open).
@export var required_infections := 8
@export var wbc_count := 3
@export_group("Difficulty")
@export var wbc_speed := 270.0  ## chase speed. You walk at 320, so below that you can outwalk them; above it you need dashes and obstacles
@export var wbc_detect_range := 380.0  ## how close you can get before they notice you
@export var wbc_alert_time := 0.45  ## the warning pause (the "!") before they start chasing
@export var wbc_lose_range := 640.0  ## how far you have to get before they give up
@export var cell_drift_mult := 1.0  ## how fast the cells you're hunting drift away
@export var starting_lives := 3  ## lives you begin the game with (lives carry over between levels, so only the first level's value matters)
@export var stamina_regen := 22.0  ## stamina per second (lower = fewer dashes)
@export_group("Obstacles")
@export var plaque_count := 5  ## things on the walls (plaque / air sacs / stomach folds / heart valves)
@export var clot_count := 4  ## static knots (blood clots / mucus / food)
@export var drifter_count := 4  ## red blood cell clumps drifting with the flow
@export_group("Look")
@export_enum("Bloodstream", "Lung", "Stomach", "Heart") var style := 0
@export var breathing := false  ## walls swell in and out (breathing lungs, churning stomach, beating heart)
@export var breath_period := 4.5
@export var flow_speed := 90.0
@export var seed_value := 1337
@export var plasma_color := Color(0.99, 0.76, 0.68)
@export var plasma_edge_darken := 0.16  ## how much darker the fluid is next to the walls
@export var plasma_center_lighten := 0.12  ## how much lighter it is down the middle
@export var wall_color := Color(0.94, 0.47, 0.42)
@export var wall_edge_color := Color(0.5, 0.12, 0.15)  ## wall outline
@export var cell_color := Color(0.66, 0.55, 0.92)  ## healthy cells you infect
@export var vignette_color := Color(0.35, 0.05, 0.08, 0.4)  ## screen-edge darkening

var world := Rect2()  # inside of the vessel
var infected_count := 0
var exit_open := false
var exiting := false
var time := 0.0
var hint_timer := 10.0
var rng := RandomNumberGenerator.new()
var taken: Array[Vector3] = []  # x, y, radius of everything already placed

var counter_label: Label
var hint_label: Label
var banner_label: Label
var fade_rect: ColorRect
var banner_tween: Tween
var stamina_fill: ColorRect
var lives_display: Control
var can_restart := false  # R only works after game over (or the final level)
var bonus_life_given := false  # one extra life per stage for infecting every cell
var game_over := false  # out of lives: R sends you back to level 1

@onready var player: VirusPlayer = $Player


func _ready() -> void:
	rng.seed = seed_value
	world = Rect2(0, -450, level_length, 900)
	required_infections = mini(required_infections, cell_count)
	exit_open = required_infections <= 0

	if GameState.lives < 0:  # a new game: set the lives. Otherwise keep the ones carried over from the last level
		GameState.lives = starting_lives
	player.bounds = world
	player.regen_rate = stamina_regen
	player.set_camera_limits(world.grow(40.0))
	player.died.connect(_on_player_died)

	_build_background()
	_spawn_obstacles()
	_spawn_cells()
	_spawn_wbcs()
	_build_hud()

	# Fade in and show the level name
	fade_rect.color.a = 1.0
	create_tween().tween_property(fade_rect, "color:a", 0.0, 0.8)
	_show_banner(level_name, 2.0)

	SFX.play_ambient("ambient_lung" if style == 1 else "ambient_artery")
	SFX.play("level_start", -4.0)


# --- Background -----------------------------------------------------------------

func _build_background() -> void:
	var bg := LumenBackground.new()
	bg.world = world
	bg.plasma_color = plasma_color
	bg.edge_darken = plasma_edge_darken
	bg.center_lighten = plasma_center_lighten
	bg.z_index = -30
	add_child(bg)

	# Far to near. Anything with a z of 20 is drawn in front of the action.
	var white := Color(1, 1, 1)
	if style == 1:
		# Lungs: peach bokeh, blurry bunches of air sacs in the distance, floating oxygen
		_add_layer(BgLayer.Kind.BLUR, 0.3, -29, 110.0, 50.0, 110.0, Color(1.0, 0.82, 0.72, 0.28), flow_speed * 0.2)
		_add_layer(BgLayer.Kind.CLUSTER, 0.4, -28, 260.0, 60.0, 100.0, Color(1, 1, 1, 0.35), flow_speed * 0.3)
		_add_layer(BgLayer.Kind.CLUSTER, 0.65, -26, 340.0, 45.0, 75.0, Color(1, 1, 1, 0.6), flow_speed * 0.5)
		_add_layer(BgLayer.Kind.STREAK, 1.0, -24, 80.0, 70.0, 200.0, Color(1.0, 0.9, 0.85, 0.1), flow_speed * 2.5)
		_add_layer(BgLayer.Kind.OXYGEN, 1.0, -21, 140.0, 4.0, 6.0, Color(0.7, 0.92, 1.0, 0.8), flow_speed * 0.7)
		_add_layer(BgLayer.Kind.CLUSTER, 1.5, 20, 900.0, 110.0, 170.0, Color(1, 1, 1, 0.22), flow_speed * 0.8, 400.0)
	elif style == 2:
		# Stomach: acid bubbles and bits of half-digested food in yellow juice
		_add_layer(BgLayer.Kind.BUBBLE, 0.45, -28, 120.0, 14.0, 30.0, Color(1, 1, 1, 0.35), flow_speed * 0.4)
		_add_layer(BgLayer.Kind.FOOD, 0.65, -26, 160.0, 8.0, 14.0, Color(1, 1, 1, 0.4), flow_speed * 0.6)
		_add_layer(BgLayer.Kind.FOOD, 1.0, -22, 120.0, 10.0, 20.0, Color(1, 1, 1, 1), flow_speed)
		_add_layer(BgLayer.Kind.BUBBLE, 1.0, -21, 70.0, 6.0, 16.0, Color(1, 1, 1, 0.8), flow_speed * 0.7)
		_add_layer(BgLayer.Kind.BUBBLE, 1.5, 20, 700.0, 40.0, 70.0, Color(1, 1, 1, 0.25), flow_speed * 0.9, 400.0)
	elif style == 3:
		# Heart: dense, fast-flowing blood full of cells, over deep red bokeh
		_add_layer(BgLayer.Kind.BLUR, 0.3, -29, 120.0, 50.0, 110.0, Color(0.55, 0.08, 0.14, 0.25), flow_speed * 0.2)
		_add_layer(BgLayer.Kind.CARTOON, 0.5, -28, 60.0, 8.0, 14.0, Color(1, 1, 1, 0.35), flow_speed * 0.5)
		_add_layer(BgLayer.Kind.STREAK, 1.0, -24, 60.0, 70.0, 200.0, Color(1.0, 0.8, 0.8, 0.14), flow_speed * 2.5)
		_add_layer(BgLayer.Kind.CARTOON, 1.0, -22, 45.0, 10.0, 22.0, Color(1, 1, 1, 1), flow_speed)
		_add_layer(BgLayer.Kind.SPECK, 1.0, -20, 35.0, 1.5, 3.5, Color(1.0, 0.9, 0.7, 0.9), flow_speed * 0.9)
		_add_layer(BgLayer.Kind.CARTOON, 1.35, 20, 700.0, 24.0, 36.0, Color(1, 1, 1, 0.25), flow_speed * 1.2)
	else:
		_add_layer(BgLayer.Kind.BLUR, 0.35, -28, 130.0, 45.0, 90.0, Color(1.0, 0.95, 0.9, 0.18), flow_speed * 0.3)
		_add_layer(BgLayer.Kind.CARTOON, 0.65, -26, 110.0, 10.0, 18.0, Color(white, 0.5), flow_speed * 0.6)
		_add_layer(BgLayer.Kind.STREAK, 1.0, -24, 60.0, 70.0, 200.0, Color(1.0, 1.0, 1.0, 0.12), flow_speed * 2.5)
		_add_layer(BgLayer.Kind.CARTOON, 1.0, -22, 130.0, 14.0, 26.0, Color(white, 0.9), flow_speed)
		_add_layer(BgLayer.Kind.SPECK, 1.0, -20, 40.0, 1.5, 3.5, Color(1.0, 1.0, 1.0, 0.6), flow_speed * 0.9)
		_add_layer(BgLayer.Kind.BLUR, 1.6, 20, 600.0, 90.0, 160.0, Color(1.0, 0.7, 0.65, 0.10), flow_speed * 1.5)

	var walls := VesselWalls.new()
	walls.world = world
	walls.wall_color = wall_color
	walls.edge_color = wall_edge_color
	walls.seed_value = seed_value
	walls.style = style
	walls.breathing = breathing
	walls.breath_period = breath_period
	walls.z_index = -5
	add_child(walls)


func _add_layer(kind: BgLayer.Kind, factor: float, z: int, spacing: float, smin: float, smax: float, color: Color, speed: float, y_ext: float = 440.0) -> void:
	var l := BgLayer.new()
	l.kind = kind
	l.factor = factor
	l.z_index = z
	l.spacing = spacing
	l.size_min = smin
	l.size_max = smax
	l.color = color
	l.speed = speed
	l.y_extent = y_ext
	l.level_length = level_length
	l.seed_value = seed_value + z
	add_child(l)


# --- Spawning -------------------------------------------------------------------

## Pick positions that don't overlap anything in `taken`, and add them to it.
func _pick(count: int, x_min: float, x_max: float, y_min: float, y_max: float, my_radius: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var attempts := 0
	while out.size() < count and attempts < 3000:
		attempts += 1
		var pos := Vector2(rng.randf_range(x_min, x_max), rng.randf_range(y_min, y_max))
		var ok := true
		for t in taken:
			if Vector2(t.x, t.y).distance_to(pos) < t.z + my_radius:
				ok = false
				break
		if ok:
			out.append(pos)
			taken.append(Vector3(pos.x, pos.y, my_radius))
	return out


func _add_obstacle(kind: Obstacle.Kind, pos: Vector2, on_top: bool = true) -> void:
	var o := Obstacle.new()
	o.setup(kind, pos, rng, world, flow_speed, on_top, style)
	o.beat_period = breath_period  # valves beat in time with the walls
	add_child(o)


func _spawn_obstacles() -> void:
	var x_max := world.end.x - 450.0
	var plaque_radius := 150.0 if style == 1 else (170.0 if style == 3 else 120.0)  # air sacs and valves reach further out
	var wall_kind := Obstacle.Kind.VALVE if style == 3 else Obstacle.Kind.PLAQUE
	for i in plaque_count:
		var on_top := i % 2 == 0
		var y := -350.0 if on_top else 350.0
		for pos in _pick(1, 500.0, x_max, y, y, plaque_radius):
			_add_obstacle(wall_kind, pos, on_top)
	for pos in _pick(clot_count, 700.0, x_max, -300.0, 300.0, 80.0):
		_add_obstacle(Obstacle.Kind.CLOT, pos)
	for pos in _pick(drifter_count, 700.0, x_max, -300.0, 300.0, 70.0):
		_add_obstacle(Obstacle.Kind.DRIFTER, pos)


func _spawn_cells() -> void:
	for pos in _pick(cell_count, 600.0, world.end.x - 300.0, -340.0, 340.0, 95.0):
		var cell = CELL_SCENE.instantiate()
		cell.position = pos
		cell.world_rect = world
		cell.body_color = cell_color
		cell.drift_mult = cell_drift_mult
		cell.infected.connect(_on_cell_infected)
		add_child(cell)


func _spawn_wbcs() -> void:
	# Keep them away from the start so the player has room to get going
	for pos in _pick(wbc_count, 1000.0, world.end.x - 500.0, -320.0, 320.0, 180.0):
		var wbc = WBC_SCENE.instantiate()
		wbc.position = pos
		wbc.world_rect = world
		wbc.flow = flow_speed * 0.4
		wbc.chase_speed = wbc_speed
		wbc.detect_range = wbc_detect_range
		wbc.alert_time = wbc_alert_time
		wbc.lose_range = wbc_lose_range
		add_child(wbc)


# --- HUD ------------------------------------------------------------------------

func _build_hud() -> void:
	# Dark vignette around the screen edges
	var vig_layer := CanvasLayer.new()
	add_child(vig_layer)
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
	counter_label = _make_label(hud, 26)
	counter_label.position = Vector2(24, 16)

	# Stamina bar (a tick marks how much one dash costs)
	var bar := ColorRect.new()
	bar.color = Color(0, 0, 0, 0.45)
	bar.size = Vector2(STAMINA_BAR_W, 16)
	bar.position = Vector2(24, 96)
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
	dash_label.position = Vector2(STAMINA_BAR_W + 34.0, 94)

	# Lives: one little virus per life
	lives_display = Control.new()
	lives_display.position = Vector2(24, 124)
	lives_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lives_display.draw.connect(_draw_lives)
	hud.add_child(lives_display)

	hint_label = _make_label(hud, 20)
	_fill_rect(hint_label)
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint_label.offset_bottom = -24
	hint_label.text = "WASD / Arrows to move  -  Space to dash (uses stamina)  -  Touch cells to infect them  -  Avoid the white blood cells!"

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

	_update_counter()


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


func _update_counter() -> void:
	var exit_text := "OPEN  >>>" if exit_open else "sealed (infect %d more)" % (required_infections - infected_count)
	counter_label.text = "Cells infected: %d / %d\nExit: %s" % [infected_count, cell_count, exit_text]


func _update_stamina_bar() -> void:
	stamina_fill.size.x = (STAMINA_BAR_W - 4.0) * player.stamina / VirusPlayer.MAX_STAMINA
	var col := Color(0.45, 1.0, 0.6) if player.stamina >= VirusPlayer.DASH_COST else Color(1.0, 0.6, 0.25)
	if player.low_flash > 0.0:  # tried to dash while exhausted
		col = Color(1.0, 0.2, 0.2) if int(player.low_flash * 20.0) % 2 == 0 else Color.WHITE
	stamina_fill.color = col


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


# --- Game flow ------------------------------------------------------------------

func _on_cell_infected() -> void:
	infected_count += 1
	if not exit_open and infected_count >= required_infections:
		exit_open = true
		SFX.play("exit_open")
		_show_hint("The exit is open! Swim to the end of the vessel  >>>", 5.0)
	# Infected every single cell in the stage: bonus life
	if not bonus_life_given and infected_count >= get_tree().get_nodes_in_group("cells").size():
		bonus_life_given = true
		GameState.lives += 1
		lives_display.queue_redraw()
		SFX.play("level_start", -2.0)
		_show_banner("ALL CELLS INFECTED!\n+1 LIFE", 2.0)
	_update_counter()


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
	player.respawn(player.position)  # right where you died, protected for a few seconds
	SFX.play_ambient("ambient_lung" if style == 1 else "ambient_artery")  # bring the ambient back up


func _exit_level() -> void:
	exiting = true
	player.controls_enabled = false
	player.invulnerable = true
	SFX.play("level_complete")
	if next_level == "":
		can_restart = true
		_show_banner("LEVEL COMPLETE\nMore of the body coming soon...\n\n(press R to replay)")
		return
	_show_banner("Leaving %s..." % level_name)
	SFX.fade_out_ambient(1.2)
	var t := create_tween()
	t.tween_property(fade_rect, "color:a", 1.0, 1.2)
	t.tween_callback(func(): get_tree().change_scene_to_file(next_level))


func _unhandled_input(event: InputEvent) -> void:
	if can_restart and event is InputEventKey and event.pressed and event.keycode == KEY_R:
		GameState.lives = -1  # fresh lives for the new run
		if game_over:
			get_tree().change_scene_to_file(GameState.FIRST_LEVEL)  # out of lives: start over from the beginning
		else:
			get_tree().reload_current_scene()  # replaying after finishing the last level


func _process(delta: float) -> void:
	time += delta

	hint_timer -= delta
	hint_label.modulate.a = clampf(hint_timer, 0.0, 1.0)
	_update_stamina_bar()

	if not exiting and not player.dead:
		if exit_open and player.position.x >= world.end.x - 60.0:
			_exit_level()
		elif not exit_open and player.position.x >= world.end.x - 60.0 and hint_timer < 0.5:
			_show_hint("The exit is sealed - infect %d more cells to open it" % (required_infections - infected_count), 3.0)
			SFX.play("exit_sealed", -3.0)

	if player.position.x > world.end.x - 1100.0:  # the exit is the only thing drawn here, so only animate it up close
		queue_redraw()


# --- Exit drawing (the rest of the scenery lives in its own nodes) --------------

func _draw() -> void:
	var ex := world.end.x
	var pulse := 0.5 + 0.5 * sin(time * 3.0)
	if exit_open:
		# Glow that gets brighter toward the end, with animated arrows
		for i in 12:
			var a := 0.015 + 0.012 * i
			draw_rect(
				Rect2(ex - 360.0 + i * 30.0, world.position.y, 30.0, world.size.y),
				Color(0.7, 1.0, 0.75, a * (0.7 + 0.3 * pulse))
			)
		for i in 4:
			var cx := ex - 260.0 + i * 55.0
			var col := Color(0.8, 1.0, 0.8, 0.25 + 0.5 * (0.5 + 0.5 * sin(time * 5.0 - i * 0.9)))
			draw_polyline(PackedVector2Array([Vector2(cx - 16, -26), Vector2(cx, 0), Vector2(cx - 16, 26)]), col, 6.0)
	else:
		# Sealed membrane across the end of the vessel
		draw_rect(Rect2(ex - 14.0, world.position.y, 14.0, world.size.y), Color(0.85, 0.85, 0.95, 0.15 + 0.1 * pulse))
		draw_line(Vector2(ex - 4.0, world.position.y), Vector2(ex - 4.0, world.end.y), Color(0.85, 0.85, 0.95, 0.5), 6.0)
