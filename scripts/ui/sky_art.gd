class_name SkyArt
extends RefCounted
## Everything Cloud Ranch draws, as plain functions on a CanvasItem: the sky,
## the floating islands, the clouds and their weather, plants, the nest, pads,
## decorations and the symbols for rain, sunshine, snow and berries. Weather
## is never told apart by colour alone - each kind has its own symbol.

const BODY := {
	"drizzle": [Color("DCEBFA"), Color("9FC3EA")],
	"sunny": [Color("FFF1C2"), Color("F2C55A")],
	"flurry": [Color("F6FBFF"), Color("B4DAF0")],
	"rainbow": [Color("FFFFFF"), Color("CBB2E8")],
	"slush": [Color("D9F2F2"), Color("86C9CC")],
	"aurora": [Color("E9DEFB"), Color("9B7BD0")],
}
const ROCK := {
	"meadow": [Color("8ED6B4"), Color("6BBF99"), Color("B8A4D6"), Color("9C86C2")],
	"sunset": [Color("CFE2A0"), Color("AFC97E"), Color("E3AEBB"), Color("C98FA1")],
	"peak": [Color("EDF8FC"), Color("C4E3F0"), Color("A9C4E0"), Color("8AA9CC")],
}


# ---- symbols -----------------------------------------------------------------------
## The symbol of a weather or resource: "rain" drop, "sun", "snow" flake, "berry", "star".
static func symbol(ci: CanvasItem, c: Vector2, r: float, kind: String, color: Variant = null) -> void:
	var col: Color = color if color != null else Pal.weather(kind)
	match kind:
		"rain":
			var pts := PackedVector2Array()
			pts.append(c + Vector2(0, -r))
			for i in 13:
				var a := -PI * 0.12 + (PI * 1.24) * float(i) / 12.0
				pts.append(c + Vector2(0, r * 0.28) + Vector2(cos(a), sin(a)) * r * 0.72)
			ci.draw_colored_polygon(pts, col)
			ci.draw_circle(c + Vector2(-r * 0.22, r * 0.2), r * 0.16, Draw.alpha(Color.WHITE, 0.7))
		"sun":
			for i in 8:
				var a := TAU * float(i) / 8.0
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c + d * r * 0.72, c + d * r, col, maxf(1.6, r * 0.2), true)
			ci.draw_circle(c, r * 0.54, col)
			ci.draw_circle(c + Vector2(-r * 0.16, -r * 0.16), r * 0.14, Draw.alpha(Color.WHITE, 0.6))
		"snow":
			for i in 3:
				var a := PI * float(i) / 3.0 + PI / 6.0
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c - d * r, c + d * r, col, maxf(1.6, r * 0.2), true)
				for side in [-1.0, 1.0]:
					var tip: Vector2 = c + d * r * 0.62 * float(side)
					var n := Vector2(-d.y, d.x)
					ci.draw_line(tip, tip + (d * float(side) * 0.26 + n * 0.26) * r, col, maxf(1.2, r * 0.14), true)
					ci.draw_line(tip, tip + (d * float(side) * 0.26 - n * 0.26) * r, col, maxf(1.2, r * 0.14), true)
			ci.draw_circle(c, r * 0.16, col)
		"berry":
			ci.draw_circle(c + Vector2(0, r * 0.12), r * 0.8, col)
			ci.draw_circle(c + Vector2(-r * 0.26, -r * 0.1), r * 0.2, Draw.alpha(Color.WHITE, 0.55))
			Draw.ellipse(ci, c + Vector2(r * 0.3, -r * 0.72), Vector2(r * 0.42, r * 0.2), Pal.MINT_DEEP, 12)
		"star":
			Draw.star(ci, c, r, col)
		_:
			ci.draw_circle(c, r * 0.6, col)


# ---- sky -----------------------------------------------------------------------------
static func sky(ci: CanvasItem, rect: Rect2, t: float, calm: bool) -> void:
	Draw.v_gradient(ci, rect, [Pal.SKY_DEEP, Pal.SKY, Pal.SKY_HIGH, Pal.CREAM])
	# far clouds drifting slowly (they stand still with "Reduce motion")
	var drift := 0.0 if calm else t
	for i in 6:
		var w := 90.0 + 38.0 * float(i % 3)
		var speed := 5.0 + 2.5 * float(i % 4)
		var x := fposmod(float(i) * 173.0 + drift * speed, rect.size.x + w * 2.0) - w
		var y := rect.position.y + rect.size.y * (0.08 + 0.14 * float(i))
		puff(ci, Vector2(rect.position.x + x, y), w, Draw.alpha(Color.WHITE, 0.5 - 0.05 * float(i % 3)))


## A plain background cloud shape.
static func puff(ci: CanvasItem, c: Vector2, w: float, color: Color) -> void:
	Draw.ellipse(ci, c + Vector2(0, w * 0.1), Vector2(w * 0.5, w * 0.14), color, 20)
	ci.draw_circle(c + Vector2(-w * 0.2, 0), w * 0.16, color)
	ci.draw_circle(c + Vector2(w * 0.04, -w * 0.07), w * 0.2, color)
	ci.draw_circle(c + Vector2(w * 0.26, 0.02 * w), w * 0.14, color)


# ---- islands ----------------------------------------------------------------------
## A floating island: `top` is the ellipse of its upper surface (centre and radii).
static func island(ci: CanvasItem, centre: Vector2, radii: Vector2, zone_id: String, bloom: bool, locked: bool = false) -> void:
	var cols: Array = ROCK.get(zone_id, ROCK["meadow"])
	var grass: Color = cols[0]
	var grass_edge: Color = cols[1]
	var rock: Color = cols[2]
	var rock_dark: Color = cols[3]
	if locked:
		grass = grass.lerp(Pal.SKY_HIGH, 0.6)
		grass_edge = grass_edge.lerp(Pal.SKY_HIGH, 0.6)
		rock = rock.lerp(Pal.SKY_HIGH, 0.6)
		rock_dark = rock_dark.lerp(Pal.SKY_HIGH, 0.6)
	var depth := radii.x * 0.62
	# the rock underneath: a rounded cone with three lobes
	var under := PackedVector2Array()
	under.append(centre + Vector2(-radii.x, 0))
	for i in 25:
		var k := float(i) / 24.0
		var x := lerpf(-radii.x, radii.x, k)
		var lobe := 0.72 + 0.28 * absf(sin(k * PI * 3.0))
		var y := sin(k * PI) * depth * lobe + 6.0
		under.append(centre + Vector2(x, y))
	under.append(centre + Vector2(radii.x, 0))
	ci.draw_colored_polygon(under, rock)
	# a darker band of strata
	var strata := PackedVector2Array()
	for i in 25:
		var k := float(i) / 24.0
		var x := lerpf(-radii.x * 0.86, radii.x * 0.86, k)
		var lobe := 0.72 + 0.28 * absf(sin(k * PI * 3.0))
		strata.append(centre + Vector2(x, sin(k * PI) * depth * lobe * 0.62 + radii.y * 0.5))
	for i in 25:
		var k := 1.0 - float(i) / 24.0
		var x := lerpf(-radii.x * 0.86, radii.x * 0.86, k)
		var lobe := 0.72 + 0.28 * absf(sin(k * PI * 3.0))
		strata.append(centre + Vector2(x, sin(k * PI) * depth * lobe * 0.46 + radii.y * 0.5))
	ci.draw_colored_polygon(strata, Draw.alpha(rock_dark, 0.55))
	# the turf: a lip, then the top
	Draw.ellipse(ci, centre + Vector2(0, radii.y * 0.16), radii * Vector2(1.0, 1.0), grass_edge, 40)
	Draw.ellipse(ci, centre, radii * Vector2(0.985, 0.94), grass, 40)
	Draw.ellipse(ci, centre + Vector2(-radii.x * 0.2, -radii.y * 0.2), radii * Vector2(0.55, 0.45), Draw.alpha(Color.WHITE, 0.12), 30)
	if bloom and not locked:
		# little flowers all over a restored island
		for i in 16:
			var a := float(i) * 2.399963
			var rr := 0.25 + 0.68 * fposmod(float(i) * 0.618034, 1.0)
			var p := centre + Vector2(cos(a) * radii.x * rr * 0.92, sin(a) * radii.y * rr * 0.8)
			var petal: Color = [Pal.BLUSH, Pal.CREAM, Pal.LAVENDER, Pal.SUN][i % 4]
			for j in 5:
				var b := TAU * float(j) / 5.0
				ci.draw_circle(p + Vector2(cos(b), sin(b) * 0.7) * 2.6, 1.9, petal)
			ci.draw_circle(p, 1.5, Pal.GOLD)


## The glass dome that makes an island a floating terrarium: a faint arc with a highlight.
static func dome(ci: CanvasItem, centre: Vector2, radii: Vector2, height: float) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := PI + PI * float(i) / 40.0
		pts.append(centre + Vector2(cos(a) * radii.x * 1.02, sin(a) * height))
	ci.draw_polyline(pts, Draw.alpha(Color.WHITE, 0.42), 2.0, true)
	var shine := PackedVector2Array()
	for i in 9:
		var a := PI * 1.18 + PI * 0.16 * float(i) / 8.0
		shine.append(centre + Vector2(cos(a) * radii.x * 0.94, sin(a) * height * 0.93))
	ci.draw_polyline(shine, Draw.alpha(Color.WHITE, 0.7), 3.0, true)


# ---- pads ------------------------------------------------------------------------------
## A pad in the sky: a soft perch with the symbol of the weather it suits.
##   state: "free", "taken", "ok" (a dragged cloud may land here), "no" (it may not)
static func pad(ci: CanvasItem, c: Vector2, s: float, element: String, state: String) -> void:
	var col := Pal.weather(element)
	var rx := 34.0 * s
	var ry := 9.0 * s
	Draw.ellipse(ci, c + Vector2(0, 3.0 * s), Vector2(rx, ry), Draw.alpha(Pal.SHADOW, 0.1), 24)
	var fill := Draw.alpha(Color.WHITE, 0.72)
	if state == "ok":
		fill = Draw.alpha(Pal.MINT_PALE, 0.98)
	elif state == "no":
		fill = Draw.alpha(Color.WHITE, 0.3)
	Draw.ellipse(ci, c, Vector2(rx, ry), fill, 24)
	var rim := PackedVector2Array()
	for i in 33:
		var a := TAU * float(i) / 32.0
		rim.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_polyline(rim, Draw.alpha(Pal.MINT_DEEP if state == "ok" else col, 0.35 if state == "no" else 0.95), 3.0 * s if state == "ok" else 2.0 * s, true)
	if state != "taken":
		symbol(ci, c + Vector2(0, -1.0 * s), 7.5 * s, element, Draw.alpha(col, 0.35) if state == "no" else col)
	else:
		symbol(ci, c + Vector2(rx * 0.66, 1.0 * s), 5.0 * s, element, col)


# ---- clouds ------------------------------------------------------------------------
## A living cloud. `w` is its width; `look`:
##   mood: "idle" | "happy" (fed) | "hungry" | "full" | "wow" (being dragged) | "sleepy" (roaming)
##   squash: -0.25..0.25 (squished flat .. stretched tall), t: seconds for blinking, ghost: bool
static func cloud(ci: CanvasItem, c: Vector2, w: float, type: String, look: Dictionary) -> void:
	var cols: Array = BODY.get(type, BODY["drizzle"])
	var body: Color = cols[0]
	var rim: Color = cols[1]
	var alpha := 0.45 if bool(look.get("ghost", false)) else 1.0
	body.a = alpha
	rim.a = alpha
	var squash := clampf(float(look.get("squash", 0.0)), -0.3, 0.3)
	var sx := w * (1.0 - squash * 0.6)
	var sy := w * (1.0 + squash)
	var t := float(look.get("t", 0.0))
	var mood := str(look.get("mood", "idle"))

	# what stands behind the body
	if type == "sunny":
		for i in 9:
			var a := PI + PI * float(i) / 8.0
			var d := Vector2(cos(a), sin(a))
			ci.draw_line(c + Vector2(0, -sy * 0.08) + d * sx * 0.36, c + Vector2(0, -sy * 0.08) + d * sx * 0.5, Draw.alpha(Pal.SUN, alpha), w * 0.05, true)
	elif type == "rainbow":
		for band in 3:
			var col: Color = [Pal.BLUSH, Pal.SUN, Pal.MINT][band]
			Draw.arc(ci, c + Vector2(0, sy * 0.1), sx * (0.56 - 0.05 * float(band)), PI * 1.06, PI * 1.94, Draw.alpha(col, alpha), w * 0.045)
	elif type == "aurora":
		for band in 2:
			var col: Color = [Pal.MINT, Pal.LAVENDER_DEEP][band]
			var pts := PackedVector2Array()
			for i in 13:
				var k := float(i) / 12.0
				pts.append(c + Vector2(lerpf(-sx * 0.6, sx * 0.6, k), -sy * (0.3 + 0.07 * float(band)) + sin(k * TAU + t * 1.6 + float(band)) * sy * 0.05))
			ci.draw_polyline(pts, Draw.alpha(col, 0.75 * alpha), w * 0.05, true)

	# the body: a soft rim, then the puffs
	for pass_no in 2:
		var col: Color = rim if pass_no == 0 else body
		var grow := w * 0.035 if pass_no == 0 else 0.0
		Draw.rounded_rect(ci, Rect2(c.x - sx * 0.46 - grow, c.y - sy * 0.02 - grow, sx * 0.92 + grow * 2.0, sy * 0.3 + grow * 2.0), col, sy * 0.15 + grow)
		ci.draw_circle(c + Vector2(-sx * 0.25, -sy * 0.02), sx * 0.2 + grow, col)
		ci.draw_circle(c + Vector2(sx * 0.02, -sy * 0.13), sx * 0.26 + grow, col)
		ci.draw_circle(c + Vector2(sx * 0.27, -sy * 0.03), sx * 0.19 + grow, col)
	ci.draw_circle(c + Vector2(-sx * 0.1, -sy * 0.24), sx * 0.07, Draw.alpha(Color.WHITE, 0.75 * alpha))
	if type == "slush":
		symbol(ci, c + Vector2(-sx * 0.34, -sy * 0.2), w * 0.05, "snow", Draw.alpha(Pal.SNOW, alpha))
	elif type == "flurry":
		symbol(ci, c + Vector2(sx * 0.3, -sy * 0.24), w * 0.06, "snow", Draw.alpha(Pal.SNOW, alpha))
	elif type == "aurora":
		Draw.star(ci, c + Vector2(sx * 0.33, -sy * 0.26), w * 0.06, Draw.alpha(Pal.GOLD, alpha))
		Draw.star(ci, c + Vector2(-sx * 0.38, -sy * 0.12), w * 0.04, Draw.alpha(Pal.GOLD, alpha))

	# the face
	var ink := Draw.alpha(Pal.INK, alpha)
	var eye_y := c.y + sy * 0.06
	var ex := sx * 0.13
	var blink := fposmod(t * 0.37 + float(type.length()) * 0.31, 1.0) > 0.955
	var blush := Draw.alpha(Pal.BLUSH, 0.62 * alpha)
	ci.draw_circle(Vector2(c.x - sx * 0.25, c.y + sy * 0.13), w * (0.07 if mood == "full" else 0.052), blush)
	ci.draw_circle(Vector2(c.x + sx * 0.25, c.y + sy * 0.13), w * (0.07 if mood == "full" else 0.052), blush)
	if mood == "happy" or mood == "full":
		for side in [-1.0, 1.0]:
			Draw.arc(ci, Vector2(c.x + ex * float(side), eye_y + w * 0.02), w * 0.04, PI * 1.1, PI * 1.9, ink, w * 0.028)
	elif mood == "sleepy" or blink:
		for side in [-1.0, 1.0]:
			ci.draw_line(Vector2(c.x + ex * float(side) - w * 0.035, eye_y), Vector2(c.x + ex * float(side) + w * 0.035, eye_y), ink, w * 0.026, true)
	else:
		var r := w * (0.05 if mood == "wow" else 0.04)
		for side in [-1.0, 1.0]:
			ci.draw_circle(Vector2(c.x + ex * float(side), eye_y), r, ink)
			ci.draw_circle(Vector2(c.x + ex * float(side) - r * 0.3, eye_y - r * 0.35), r * 0.35, Draw.alpha(Color.WHITE, alpha))
	var mouth := Vector2(c.x, c.y + sy * 0.15)
	match mood:
		"wow":
			ci.draw_circle(mouth, w * 0.035, ink)
		"hungry":
			ci.draw_circle(mouth + Vector2(0, w * 0.005), w * 0.022, ink)  # a small "o": peckish, not sad
		"sleepy":
			ci.draw_line(mouth + Vector2(-w * 0.02, 0), mouth + Vector2(w * 0.02, 0), ink, w * 0.024, true)
		"happy", "full":
			Draw.arc(ci, mouth - Vector2(0, w * 0.03), w * 0.055, PI * 0.12, PI * 0.88, ink, w * 0.028)
		_:
			Draw.arc(ci, mouth - Vector2(0, w * 0.02), w * 0.04, PI * 0.15, PI * 0.85, ink, w * 0.024)
	if mood == "sleepy":
		Draw.text(ci, UI.font_bold, c + Vector2(sx * 0.42, -sy * 0.36), "z", int(w * 0.2), Draw.alpha(Pal.INK_SOFT, 0.8 * alpha))


## The weather a cloud makes, falling under it. `power` 0..1 scales how much there is.
static func weather(ci: CanvasItem, c: Vector2, w: float, type: String, t: float, power: float = 1.0, calm: bool = false) -> void:
	var elements: Array = GameData.cloud(type).get("elements", [])
	var n := elements.size()
	if n == 0 or power <= 0.0:
		return
	var time := 0.35 if calm else t
	var count := int(round(lerpf(3.0, 7.0, clampf(power, 0.0, 1.0))))
	for i in count:
		var element := str(elements[i % n])
		var x := c.x + w * (-0.36 + 0.72 * (float(i) + 0.5) / float(count))
		var phase := fposmod(time * (0.9 + 0.13 * float(i % 3)) + float(i) * 0.37, 1.0)
		var y := c.y + w * 0.3 + phase * w * 0.62
		var a := sin(phase * PI)
		match element:
			"rain":
				ci.draw_line(Vector2(x, y), Vector2(x - w * 0.02, y + w * 0.09), Draw.alpha(Pal.RAIN, 0.9 * a), maxf(1.6, w * 0.035), true)
			"sun":
				var ray_len := w * 0.16
				ci.draw_line(Vector2(x, c.y + w * 0.32 + phase * w * 0.3), Vector2(x, c.y + w * 0.32 + phase * w * 0.3 + ray_len), Draw.alpha(Pal.SUN, 0.85 * a), maxf(2.0, w * 0.05), true)
			"snow":
				symbol(ci, Vector2(x + sin(phase * TAU + float(i)) * w * 0.04, y), w * 0.05, "snow", Draw.alpha(Color.WHITE, a))
				symbol(ci, Vector2(x + sin(phase * TAU + float(i)) * w * 0.04, y), w * 0.04, "snow", Draw.alpha(Pal.SNOW, a))


## The bubble over a cloud that has weather to collect: its symbols and how many puffs.
static func bubble(ci: CanvasItem, c: Vector2, r: float, type: String, count: int, pulse: float) -> void:
	var elements: Array = GameData.cloud(type).get("elements", [])
	var rr := r * (1.0 + 0.06 * pulse)
	ci.draw_circle(c + Vector2(0, 2), rr, Draw.alpha(Pal.SHADOW, 0.16))
	ci.draw_circle(c, rr, Pal.CREAM)
	Draw.ring(ci, c, rr, Pal.MINT_DEEP, 2.5)
	Draw.triangle(ci, c + Vector2(-5, rr - 2), c + Vector2(5, rr - 2), c + Vector2(0, rr + 6), Pal.CREAM)
	var n := elements.size()
	for i in n:
		var x := c.x + (float(i) - float(n - 1) * 0.5) * rr * (0.62 if n == 3 else 0.7)
		symbol(ci, Vector2(x, c.y - rr * 0.2), rr * (0.3 if n >= 3 else (0.36 if n == 2 else 0.42)), str(elements[i]))
	if UI.font_bold != null:
		Draw.text(ci, UI.font_bold, c + Vector2(0, rr * 0.5), str(count), int(rr * 0.62), Pal.INK)


# ---- plants ----------------------------------------------------------------------------
## A plot. Not grown: a mound of earth with a seedling (and a sparkle when it can be afforded).
static func plot(ci: CanvasItem, p: Vector2, s: float, art: String, grown: bool, t: float, berries: int = 0, affordable: bool = false, calm: bool = false) -> void:
	Draw.ellipse(ci, p + Vector2(0, 4.0 * s), Vector2(27.0 * s, 8.0 * s), Draw.alpha(Pal.SHADOW, 0.14), 20)
	if not grown:
		Draw.ellipse(ci, p, Vector2(24.0 * s, 9.0 * s), Color("B99477"), 20)
		Draw.ellipse(ci, p + Vector2(0, -2.0 * s), Vector2(19.0 * s, 6.0 * s), Color("CFAE90"), 20)
		ci.draw_line(p + Vector2(0, -2.0 * s), p + Vector2(0, -12.0 * s), Pal.MINT_DEEP, 2.4 * s, true)
		Draw.ellipse(ci, p + Vector2(-4.5 * s, -13.0 * s), Vector2(5.0 * s, 2.6 * s), Pal.MINT_DEEP, 10)
		Draw.ellipse(ci, p + Vector2(4.5 * s, -14.5 * s), Vector2(5.0 * s, 2.6 * s), Pal.MINT, 10)
		if affordable:
			var k := 0.5 if calm else 0.5 + 0.5 * sin(t * 4.0)
			Draw.ring(ci, p + Vector2(0, -2.0 * s), (28.0 + 3.0 * k) * s, Draw.alpha(Pal.GOLD, 0.55 + 0.4 * k), 2.5 * s)
			Draw.star(ci, p + Vector2(20.0 * s, -22.0 * s), (5.0 + 1.5 * k) * s, Pal.GOLD)
		return
	var sway := 0.0 if calm else sin(t * 1.3 + p.x * 0.05) * 1.5 * s
	match art:
		"bush":
			for b in [[-11.0, -8.0, 12.0], [10.0, -9.0, 13.0], [0.0, -17.0, 14.0]]:
				ci.draw_circle(p + Vector2(float(b[0]) * s + sway * 0.3, float(b[1]) * s), float(b[2]) * s, Pal.MINT_DEEP)
			for b in [[-9.0, -11.0, 8.0], [8.0, -13.0, 9.0]]:
				ci.draw_circle(p + Vector2(float(b[0]) * s + sway * 0.3, float(b[1]) * s), float(b[2]) * s, Draw.lighten(Pal.MINT_DEEP, 0.12))
		"clover":
			for k in 5:
				var x := (float(k) - 2.0) * 9.0 * s
				var base := p + Vector2(x, -1.0 * s)
				var top := base + Vector2(sway, -(10.0 + 3.0 * float(k % 2)) * s)
				ci.draw_line(base, top, Pal.MINT_DEEP, 1.8 * s, true)
				for j in 3:
					var a := -PI / 2.0 + (float(j) - 1.0) * 1.15
					ci.draw_circle(top + Vector2(cos(a), sin(a)) * 3.6 * s, 3.6 * s, Pal.MINT if k % 2 == 0 else Draw.lighten(Pal.MINT_DEEP, 0.1))
		"sunflower":
			for k in 3:
				var x := (float(k) - 1.0) * 15.0 * s
				var base := p + Vector2(x, 0)
				var head := base + Vector2(sway, -(26.0 + 6.0 * float(k % 2)) * s)
				ci.draw_line(base, head, Pal.MINT_DEEP, 2.6 * s, true)
				Draw.ellipse(ci, base.lerp(head, 0.45) + Vector2(5.0 * s, 0), Vector2(5.5 * s, 2.6 * s), Pal.MINT_DEEP, 10)
				for j in 10:
					var a := TAU * float(j) / 10.0
					ci.draw_circle(head + Vector2(cos(a), sin(a)) * 7.0 * s, 3.4 * s, Pal.SUN)
				ci.draw_circle(head, 5.0 * s, Color("8A5A3C"))
		"snowbell":
			for b in [[-10.0, -9.0, 12.0], [10.0, -10.0, 12.0], [0.0, -18.0, 13.0]]:
				ci.draw_circle(p + Vector2(float(b[0]) * s, float(b[1]) * s), float(b[2]) * s, Color("7DBFA9"))
			for k in 6:
				var a := float(k) * 1.9
				var at := p + Vector2(cos(a) * 15.0 * s + sway * 0.4, -13.0 * s + sin(a) * 9.0 * s)
				Draw.triangle(ci, at + Vector2(-3.4 * s, 0), at + Vector2(3.4 * s, 0), at + Vector2(0, -5.5 * s), Color.WHITE)
				ci.draw_circle(at + Vector2(0, 1.0 * s), 3.4 * s, Color.WHITE)
				ci.draw_circle(at + Vector2(0, 3.2 * s), 1.2 * s, Pal.SNOW)
		"peach":
			ci.draw_line(p, p + Vector2(sway * 0.4, -26.0 * s), Color("9C6B4A"), 6.0 * s, true)
			for b in [[-13.0, -34.0, 15.0], [13.0, -35.0, 15.0], [0.0, -46.0, 17.0], [0.0, -30.0, 14.0]]:
				ci.draw_circle(p + Vector2(float(b[0]) * s + sway, float(b[1]) * s), float(b[2]) * s, Color("8BCB8F"))
			for k in 5:
				var a := float(k) * 2.4 + 0.4
				ci.draw_circle(p + Vector2(cos(a) * 15.0 * s + sway, -38.0 * s + sin(a) * 11.0 * s), 4.2 * s, Pal.PEACH)
		"poppy":
			for k in 6:
				var x := (float(k) - 2.5) * 9.0 * s
				var base := p + Vector2(x, 1.0 * s)
				var head := base + Vector2(sway, -(13.0 + 6.0 * float((k * 7) % 3)) * s)
				ci.draw_line(base, head, Pal.MINT_DEEP, 1.8 * s, true)
				for j in 4:
					var a := TAU * float(j) / 4.0 + 0.6
					ci.draw_circle(head + Vector2(cos(a), sin(a)) * 3.0 * s, 3.6 * s, Color("F2788F") if k % 2 == 0 else Pal.BLUSH)
				ci.draw_circle(head, 2.0 * s, Pal.INK)
		"pine":
			ci.draw_line(p, p + Vector2(0, -12.0 * s), Color("8A6549"), 5.0 * s, true)
			for k in 3:
				var y := -(10.0 + 14.0 * float(k)) * s
				var half := (20.0 - 5.0 * float(k)) * s
				Draw.triangle(ci, p + Vector2(-half + sway * 0.2, y), p + Vector2(half + sway * 0.2, y), p + Vector2(sway * 0.5, y - 20.0 * s), Color("5FA88C"))
				Draw.triangle(ci, p + Vector2(-half * 0.5 + sway * 0.3, y - 10.0 * s), p + Vector2(half * 0.5 + sway * 0.3, y - 10.0 * s), p + Vector2(sway * 0.5, y - 20.0 * s), Color.WHITE)
		"lily":
			Draw.ellipse(ci, p + Vector2(0, -2.0 * s), Vector2(25.0 * s, 9.0 * s), Color("9FD8F0"), 24)
			Draw.ellipse(ci, p + Vector2(-5.0 * s, -4.0 * s), Vector2(12.0 * s, 3.4 * s), Draw.alpha(Color.WHITE, 0.5), 16)
			for k in 3:
				var at := p + Vector2((float(k) - 1.0) * 13.0 * s, (-3.0 + 2.0 * float(k % 2)) * s)
				Draw.ellipse(ci, at + Vector2(0, 1.5 * s), Vector2(6.5 * s, 2.6 * s), Color("7DBFA9"), 12)
				for j in 5:
					var a := PI + PI * float(j) / 4.0
					Draw.ellipse(ci, at + Vector2(cos(a) * 3.0 * s, sin(a) * 3.4 * s - 1.0 * s), Vector2(2.2 * s, 3.6 * s), Color.WHITE, 8)
				ci.draw_circle(at + Vector2(0, -1.0 * s), 1.4 * s, Pal.SUN)
		_:
			ci.draw_circle(p + Vector2(0, -10.0 * s), 12.0 * s, Pal.MINT_DEEP)
	# berries that are ready to pick
	for k in berries:
		var a := PI * 1.15 + PI * 0.7 * (float(k) + 0.5) / float(maxi(berries, 1))
		var at := p + Vector2(cos(a) * 17.0 * s, -9.0 * s + sin(a) * 9.0 * s)
		symbol(ci, at, 5.6 * s, "berry")


# ---- the nest --------------------------------------------------------------------------
static func nest(ci: CanvasItem, p: Vector2, s: float) -> void:
	Draw.ellipse(ci, p + Vector2(0, 5.0 * s), Vector2(29.0 * s, 8.0 * s), Draw.alpha(Pal.SHADOW, 0.16), 20)
	Draw.ellipse(ci, p, Vector2(27.0 * s, 11.0 * s), Color("C39A62"), 24)
	Draw.ellipse(ci, p + Vector2(0, -3.0 * s), Vector2(21.0 * s, 7.0 * s), Color("9C7646"), 24)
	for k in 9:
		var a := PI * float(k) / 8.0
		var from := p + Vector2(cos(a) * 26.0 * s, sin(a) * 9.0 * s + 1.0 * s)
		ci.draw_line(from, from + Vector2(cos(a + 0.9) * 8.0 * s, -4.0 * s), Color("E2C48E"), 1.6 * s, true)


## An egg in the nest. `k` is how far it is along (0..1); a ready egg wobbles and glows.
static func egg(ci: CanvasItem, p: Vector2, s: float, type: String, known: bool, k: float, t: float, calm: bool = false) -> void:
	var ready := k >= 1.0
	var wobble := 0.0 if (calm or not ready) else sin(t * 9.0) * 0.12
	var c := p + Vector2(wobble * 20.0 * s, -15.0 * s)
	if ready:
		Draw.glow(ci, c, 34.0 * s, Draw.alpha(Pal.GOLD, 0.5))
	var cols: Array = BODY.get(type, BODY["drizzle"]) if known else [Pal.CREAM, Pal.LAVENDER]
	var shell: Color = cols[0]
	var spot: Color = cols[1]
	Draw.ellipse(ci, c, Vector2(13.0 * s, 17.0 * s), Draw.darken(spot, 0.1), 24)
	Draw.ellipse(ci, c, Vector2(11.5 * s, 15.5 * s), shell, 24)
	if known:
		for q in [[-4.0, -5.0, 3.2], [4.5, 1.0, 2.6], [-2.5, 6.5, 2.2]]:
			ci.draw_circle(c + Vector2(float(q[0]), float(q[1])) * s, float(q[2]) * s, spot)
	elif UI.font_bold != null:
		Draw.text(ci, UI.font_bold, c + Vector2(0, 1.0 * s), "?", int(17.0 * s), Pal.LAVENDER_DEEP)
	ci.draw_circle(c + Vector2(-4.5 * s, -8.5 * s), 2.4 * s, Draw.alpha(Color.WHITE, 0.8))
	# how far along it is: a ring that fills
	if not ready:
		Draw.ring(ci, c, 23.0 * s, Draw.alpha(Pal.INK, 0.12), 4.0 * s)
		Draw.arc(ci, c, 23.0 * s, -PI / 2.0, -PI / 2.0 + TAU * clampf(k, 0.02, 1.0), Pal.MINT_DEEP, 4.0 * s)


# ---- decorations ------------------------------------------------------------------------
static func deco(ci: CanvasItem, p: Vector2, s: float, id: String, t: float, calm: bool = false) -> void:
	Draw.ellipse(ci, p + Vector2(0, 3.0 * s), Vector2(15.0 * s, 5.0 * s), Draw.alpha(Pal.SHADOW, 0.14), 16)
	match id:
		"pinwheel":
			ci.draw_line(p, p + Vector2(0, -34.0 * s), Color("C9A26B"), 3.0 * s, true)
			var hub := p + Vector2(0, -34.0 * s)
			var spin := 0.4 if calm else t * 2.2
			for k in 4:
				var a := spin + TAU * float(k) / 4.0
				var col: Color = [Pal.BLUSH, Pal.SUN, Pal.MINT, Pal.LAVENDER][k]
				Draw.triangle(ci, hub, hub + Vector2(cos(a), sin(a)) * 15.0 * s, hub + Vector2(cos(a + 0.9), sin(a + 0.9)) * 9.0 * s, col)
			ci.draw_circle(hub, 2.6 * s, Pal.INK)
		"lantern":
			ci.draw_line(p, p + Vector2(0, -30.0 * s), Color("7A70A0"), 3.0 * s, true)
			var lamp := p + Vector2(0, -36.0 * s)
			var glow_k := 0.75 if calm else 0.75 + 0.25 * sin(t * 2.6)
			Draw.glow(ci, lamp, 22.0 * s, Draw.alpha(Pal.SUN, 0.5 * glow_k))
			Draw.rounded_rect(ci, Rect2(lamp.x - 7.0 * s, lamp.y - 8.0 * s, 14.0 * s, 16.0 * s), Color("FFE7A6"), 5.0 * s)
			Draw.rounded_outline(ci, Rect2(lamp.x - 7.0 * s, lamp.y - 8.0 * s, 14.0 * s, 16.0 * s), Pal.INK_SOFT, 5.0 * s, 1.6 * s)
			Draw.triangle(ci, lamp + Vector2(-9.0 * s, -8.0 * s), lamp + Vector2(9.0 * s, -8.0 * s), lamp + Vector2(0, -15.0 * s), Pal.INK_SOFT)
		"well":
			Draw.rounded_rect(ci, Rect2(p.x - 14.0 * s, p.y - 14.0 * s, 28.0 * s, 16.0 * s), Color("B9B3CC"), 5.0 * s)
			Draw.ellipse(ci, p + Vector2(0, -14.0 * s), Vector2(14.0 * s, 4.5 * s), Color("8FD0F5"), 16)
			for side in [-1.0, 1.0]:
				ci.draw_line(p + Vector2(12.0 * s * float(side), -14.0 * s), p + Vector2(12.0 * s * float(side), -32.0 * s), Color("9C7646"), 2.6 * s, true)
			Draw.triangle(ci, p + Vector2(-18.0 * s, -31.0 * s), p + Vector2(18.0 * s, -31.0 * s), p + Vector2(0, -44.0 * s), Pal.BLUSH)
		_:
			# an empty spot: a little signpost
			ci.draw_line(p, p + Vector2(0, -18.0 * s), Color("C9A26B"), 2.6 * s, true)
			Draw.rounded_rect(ci, Rect2(p.x - 11.0 * s, p.y - 28.0 * s, 22.0 * s, 13.0 * s), Pal.CREAM, 4.0 * s)
			Draw.rounded_outline(ci, Rect2(p.x - 11.0 * s, p.y - 28.0 * s, 22.0 * s, 13.0 * s), Color("C9A26B"), 4.0 * s, 1.6 * s)
			ci.draw_line(p + Vector2(-4.0 * s, -21.5 * s), p + Vector2(4.0 * s, -21.5 * s), Pal.INK_SOFT, 2.0 * s, true)
			ci.draw_line(p + Vector2(0, -25.5 * s), p + Vector2(0, -17.5 * s), Pal.INK_SOFT, 2.0 * s, true)
