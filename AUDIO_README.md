# Sound effects for plague_game

Copy everything in this folder into your project root (overwrite player.gd, cell.gd,
white_blood_cell.gd, level.gd, project.godot). Open the project once so Godot imports audio/*.wav.

| Sound | Plays when | Hooked in |
|---|---|---|
| dash | Space pressed (pitch varies +-5%) | player.gd |
| dash_ready | dash cooldown ring finishes (quiet, delete line if it's too chatty) | player.gd |
| infect_1..3 | virus touches a cell; pitch climbs if you chain infections within 2.5 s | cell.gd -> SFX.play_infect() |
| wbc_alert | white blood cell spots you (louder when closer) | white_blood_cell.gd |
| chase_loop | while any WBC is chasing; louder and higher the closer it is | sfx.gd (reads wbc.is_chasing()) |
| die | virus destroyed; ambience ducks | player.gd |
| exit_open | required infections reached | level.gd |
| exit_sealed | you reach the sealed membrane | level.gd |
| level_start | level loads | level.gd |
| level_complete | you swim through the exit | level.gd |
| ambient_artery | level style 0: slow heartbeat + blood rush (6 beats, 5 s loop) | level.gd |
| ambient_lung | level style 1: breath swell that matches breath_period = 4.5 s (loop is exactly one breath) | level.gd |

If you change `breath_period` on a lung level, regenerate or change the loop length to match (make_sounds.py, ambient_lung).
Volumes: AMBIENT_DB, CHASE_DB etc. are constants at the top of sfx.gd.
make_sounds.py regenerates every file: `python3 make_sounds.py audio/` (needs numpy and scipy).
