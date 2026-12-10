class_name Cull
extends RefCounted
## Tiny helper so things that are far off screen don't bother redrawing themselves every frame.


## True if `node` is within the camera's view (plus `margin` pixels).
static func near_camera(node: Node2D, margin: float = 200.0) -> bool:
	var vp := node.get_viewport()
	var cam := vp.get_camera_2d()
	if cam == null:
		return true
	var half := vp.get_visible_rect().size * 0.5 / cam.zoom + Vector2(margin, margin)
	var d := node.global_position - cam.get_screen_center_position()
	return absf(d.x) < half.x and absf(d.y) < half.y
