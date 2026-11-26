class_name Glyph
extends Control
## A small drawing for use inside menus and sheets: a weather symbol, a cloud,
## a decoration, a plant or the padlock of something not found yet.
##   Glyph.new("symbol", 22.0, {"id": "rain"})      Glyph.new("cloud", 64.0, {"type": "rainbow"})
##   Glyph.new("deco", 56.0, {"id": "lantern"})     Glyph.new("unknown", 56.0)

var kind: String = "symbol"
var args: Dictionary = {}
var _t: float = 0.0


func _init(p_kind: String = "symbol", p_size: float = 24.0, p_args: Dictionary = {}) -> void:
	kind = p_kind
	args = p_args
	custom_minimum_size = Vector2(p_size, p_size)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if bool(args.get("alive", false)) and not App.reduced_motion():
		_t += delta
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var s := minf(size.x, size.y)
	match kind:
		"symbol":
			SkyArt.symbol(self, c, s * 0.42, str(args.get("id", "rain")), args.get("color"))
		"cloud":
			var type := str(args.get("type", "drizzle"))
			if bool(args.get("show", false)):
				SkyArt.weather(self, c + Vector2(0, -s * 0.12), s * 0.8, type, _t, 1.0, App.reduced_motion())
			SkyArt.cloud(self, c + Vector2(0, -s * 0.02 if not bool(args.get("show", false)) else -s * 0.14), s * 0.86, type,
				{"mood": str(args.get("mood", "idle")), "t": _t, "squash": 0.0})
		"deco":
			SkyArt.deco(self, c + Vector2(0, s * 0.36), s / 52.0, str(args.get("id", "")), _t, App.reduced_motion())
		"plot":
			SkyArt.plot(self, c + Vector2(0, s * 0.3), s / 62.0, str(args.get("art", "clover")), bool(args.get("grown", true)), _t, 0, false, true)
		"unknown":
			draw_circle(c, s * 0.42, Draw.alpha(Pal.INK, 0.08))
			Draw.ring(self, c, s * 0.42, Draw.alpha(Pal.INK_SOFT, 0.5), 2.0)
			if UI.font_bold != null:
				Draw.text(self, UI.font_bold, c + Vector2(0, s * 0.02), "?", int(s * 0.5), Pal.INK_SOFT)
		"check":
			var on := bool(args.get("on", false))
			draw_circle(c, s * 0.42, Pal.MINT if on else Draw.alpha(Pal.INK, 0.08))
			if on:
				draw_polyline(PackedVector2Array([c + Vector2(-s * 0.2, 0), c + Vector2(-s * 0.05, s * 0.16), c + Vector2(s * 0.22, -s * 0.16)]), Pal.INK, maxf(2.0, s * 0.11), true)
			else:
				Draw.ring(self, c, s * 0.42, Draw.alpha(Pal.INK_SOFT, 0.6), 2.0)
