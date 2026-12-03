extends Node
## Global sound manager. Registered as the autoload "SFX" (see project.godot), so any script
## can call e.g. SFX.play("dash"). It survives scene changes, which lets the ambience fade
## out smoothly between levels.
##
## Sound files live in res://audio/ (WAV, 44.1 kHz mono).

const DIR := "res://audio/"
const ONE_SHOTS: Array[String] = [
	"dash", "dash_ready", "infect_1", "infect_2", "infect_3", "die", "wbc_alert",
	"exit_open", "exit_sealed", "level_complete", "level_start",
]
const LOOPS: Array[String] = ["ambient_artery", "ambient_lung", "chase_loop"]

const POOL_SIZE := 12
const AMBIENT_DB := -14.0
const AMBIENT_DUCKED_DB := -26.0
const CHASE_DB := -9.0
const CHASE_NEAR := 120.0  # a chasing white blood cell this close (px) = full volume
const CHASE_FAR := 820.0  # ...and silent this far away
const COMBO_WINDOW := 2.5  # seconds between infections that keep the pitch climbing

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _ambient: AudioStreamPlayer
var _ambient_name := ""
var _ambient_tween: Tween
var _chase: AudioStreamPlayer
var _chase_level := 0.0
var _combo := 0
var _last_infect := -100.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in ONE_SHOTS:
		_load(n, false)
	for n in LOOPS:
		_load(n, true)

	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)

	_ambient = AudioStreamPlayer.new()
	_ambient.volume_db = -60.0
	add_child(_ambient)

	_chase = AudioStreamPlayer.new()
	_chase.stream = _streams.get("chase_loop")
	add_child(_chase)


func _load(sound: String, looped: bool) -> void:
	var path := DIR + sound + ".wav"
	if not ResourceLoader.exists(path):
		push_warning("SFX: missing sound file " + path)
		return
	var s := load(path) as AudioStreamWAV
	if looped and s != null:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		# Use the real length: the importer compresses WAVs (QOA), so data.size() is not the frame count.
		s.loop_end = int(round(s.get_length() * s.mix_rate))
	_streams[sound] = s


# --- One-shots ------------------------------------------------------------------

func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	var stream: AudioStream = _streams.get(sound)
	if stream == null:
		return
	var player: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			player = p
			break
	if player == null:
		player = _pool[0]  # all busy: steal the oldest slot
		_pool.push_back(_pool.pop_front())
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


## Plays a sound that gets quieter the further `world_pos` is from the virus.
func play_at(sound: String, world_pos: Vector2, hear_range := 900.0, volume_db := 0.0) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var gain := 1.0
	if player != null:
		gain = 1.0 - world_pos.distance_to(player.global_position) / hear_range
	if gain <= 0.03:
		return
	play(sound, volume_db + linear_to_db(gain))


## Infection pop. Infecting cells in quick succession raises the pitch (a little combo).
func play_infect() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_combo = _combo + 1 if now - _last_infect < COMBO_WINDOW else 0
	_last_infect = now
	var variant := randi_range(1, 3)
	play("infect_%d" % variant, -2.0, 1.0 + 0.055 * mini(_combo, 7))


# --- Ambience -------------------------------------------------------------------

func play_ambient(sound: String, volume_db := AMBIENT_DB) -> void:
	var stream: AudioStream = _streams.get(sound)
	if stream == null:
		return
	if _ambient_name == sound and _ambient.playing:
		_fade_ambient(volume_db, 0.6)  # e.g. coming back from a ducked state after a retry
		return
	_ambient_name = sound
	_ambient.stream = stream
	_ambient.volume_db = -50.0
	_ambient.play()
	_fade_ambient(volume_db, 1.5)


func duck_ambient() -> void:
	_fade_ambient(AMBIENT_DUCKED_DB, 0.35)


func fade_out_ambient(seconds := 1.0) -> void:
	_fade_ambient(-60.0, seconds)


func _fade_ambient(to_db: float, seconds: float) -> void:
	if _ambient_tween:
		_ambient_tween.kill()
	_ambient_tween = create_tween()
	_ambient_tween.tween_property(_ambient, "volume_db", to_db, seconds)


# --- Danger loop: swells while a white blood cell is hunting the virus -----------

func _process(delta: float) -> void:
	var target := 0.0
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null and not player.get("dead"):
		for w in get_tree().get_nodes_in_group("wbcs"):
			if w.has_method("is_chasing") and w.is_chasing():
				var d := (w as Node2D).global_position.distance_to(player.global_position)
				var closeness := clampf(1.0 - (d - CHASE_NEAR) / (CHASE_FAR - CHASE_NEAR), 0.0, 1.0)
				target = maxf(target, lerpf(0.3, 1.0, closeness))

	var rate := 3.0 if target > _chase_level else 1.5
	_chase_level = move_toward(_chase_level, target, rate * delta)

	if _chase_level > 0.01:
		if not _chase.playing and _chase.stream != null:
			_chase.play()
		_chase.volume_db = CHASE_DB + linear_to_db(_chase_level)
		_chase.pitch_scale = 0.92 + 0.2 * _chase_level
	elif _chase.playing:
		_chase.stop()
