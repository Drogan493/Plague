class_name AlveoliArt
extends RefCounted
## Drawing helpers for the lung level: raspberry-like bunches of air sacs (alveoli) wrapped in
## blue-purple capillary webs, hanging off stalks. Used by the background and by obstacles.
## `c` is the node currently being drawn (call these from inside its _draw()).


static func draw_stalk(c: CanvasItem, from: Vector2, to: Vector2, width: float, alpha: float) -> void:
	var dark := Color(0.62, 0.36, 0.3, alpha)
	var fill := Color(0.86, 0.58, 0.48, alpha)
	c.draw_line(from, to, dark, width + 5.0)
	c.draw_circle(from, width * 0.5 + 2.5, dark)
	c.draw_circle(to, width * 0.5 + 2.5, dark)
	c.draw_line(from, to, fill, width)
	c.draw_circle(from, width * 0.5, fill)
	c.draw_circle(to, width * 0.5, fill)


## `lite` skips the capillary web: used for the faded background clusters where you can't see it anyway.
static func draw_sac(c: CanvasItem, p: Vector2, r: float, ph: float, alpha: float, lite: bool = false) -> void:
	var tone := 0.05 * sin(ph * 3.0)
	var base := Color(0.93, 0.74, 0.62, alpha)
	base = base.lightened(tone) if tone >= 0.0 else base.darkened(-tone)
	var web := Color(0.38, 0.32, 0.74, alpha)
	var w := maxf(1.5, r * 0.07)

	c.draw_circle(p, r + 2.5, Color(0.45, 0.3, 0.62, alpha))  # dark rim
	c.draw_circle(p, r, base)
	c.draw_circle(p + Vector2(r * 0.15, r * 0.2), r * 0.7, Color(0.88, 0.62, 0.52, alpha * 0.6))  # shading
	c.draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.28, Color(1.0, 0.92, 0.82, alpha * 0.55))  # highlight
	if lite:
		return
	c.draw_arc(p, r, 0.0, TAU, 24, web, w * 1.4)

	# Capillary web: a loose ring of nodes joined to each other and to the rim
	var pts: Array[Vector2] = []
	for k in 5:
		var ang := ph * 1.7 + k * TAU / 5.0 + sin(ph + k) * 0.3
		pts.append(p + Vector2.from_angle(ang) * r * (0.78 if k % 2 == 0 else 0.5))
	for k in 5:
		c.draw_line(pts[k], pts[(k + 1) % 5], web, w)
		c.draw_line(pts[k], p + (pts[k] - p).normalized() * r, web, w)


static func draw_cluster(c: CanvasItem, center: Vector2, scale: float, ph: float, alpha: float, lite: bool = false) -> void:
	draw_sac(c, center, scale * 0.6, ph, alpha, lite)
	for i in 5 + int(ph * 10.0) % 4:
		var ang := ph * (i + 1.0) * 2.3 + i * 2.4
		var r := scale * (0.4 + 0.18 * fmod(i * 0.61 + ph, 1.0))
		draw_sac(c, center + Vector2.from_angle(ang) * (scale * 0.3 + r * 0.8), r, ph + i * 1.3, alpha, lite)
