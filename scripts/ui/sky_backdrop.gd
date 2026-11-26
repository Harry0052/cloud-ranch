class_name SkyBackdrop
extends Control
## The sky behind every screen: a soft gradient with slow far-away clouds.

var _t: float = 0.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not App.reduced_motion():
		_t += delta
		queue_redraw()


func _draw() -> void:
	SkyArt.sky(self, Rect2(Vector2.ZERO, size), _t, App.reduced_motion())
