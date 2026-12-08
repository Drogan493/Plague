class_name GameState
extends RefCounted
## Things that have to survive changing levels. Static variables live as long as the game is running,
## so they are still there after change_scene_to_file().

## Where a new game starts, and where you go back to when you run out of lives.
const FIRST_LEVEL := "res://level_1.tscn"

## Lives left. -1 means "no game in progress yet": the next level to load fills it with its starting_lives.
static var lives := -1
