class_name RanchView
extends Control
## Draws one island of the ranch - its pads in the sky, the clouds on them,
## its plots, the nest and the decoration spot - and knows where each of them
## is, so the screen can turn touches into actions and the play-test bot can
## touch exactly what a player would.
##
## The view never changes the ranch. It reads it every frame and keeps only
## what is needed to animate (where each cloud is drawn, how squished it is).

const BASE := Vector2(366.0, 470.0)   ## the size an island view is designed at
const CLOUD_W := 76.0

var ranch: Ranch
var zone_id: String = "meadow"
## Where the island goes, in this control's coordinates. The view scales itself to fit.
var area: Rect2 = Rect2(0, 0, 366, 470)
## False for the copy behind the home menu: nothing to collect, nothing highlighted.
var interactive: bool = true
## The cloud being dragged (0 = none) and where the finger is.
var drag_id: int = 0
var drag_pos: Vector2 = Vector2.ZERO
## Highlighted because its sheet is open.
var selected_cloud: int = 0
var selected_plot: String = ""
var selected_nest: bool = false
var selected_deco: bool = false

var _t: float = 0.0
var _looks: Dictionary = {}       # cloud id -> {"pos": Vector2, "squash": float, "vel": float, "pop": float}
var _area_now: Rect2 = Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_t += delta
	if _area_now.size.x <= 0.0:
		_area_now = area
	# the island glides to its new place when a sheet opens or closes
	var k := 1.0 if App.reduced_motion() else clampf(delta * 12.0, 0.0, 1.0)
	_area_now = Rect2(_area_now.position.lerp(area.position, k), _area_now.size.lerp(area.size, k))
	if ranch != null:
		_update_looks(delta)
	queue_redraw()


## Puts everything where it belongs at once (no gliding): after a layout change or a zone switch.
func snap() -> void:
	_area_now = area
	if ranch == null:
		return
	for c in ranch.clouds():
		var id := int(c["id"])
		_look(id)["pos"] = _target(c)


# ---- geometry ------------------------------------------------------------------------
func unit() -> float:
	var a := _area_now if _area_now.size.x > 0.0 else area
	return clampf(minf(a.size.x / BASE.x, a.size.y / BASE.y), 0.45, 1.25)


func _origin() -> Vector2:
	var a := _area_now if _area_now.size.x > 0.0 else area
	return a.position + (a.size - BASE * unit()) * 0.5


func island_centre() -> Vector2:
	return _origin() + Vector2(183.0, 338.0) * unit()


func island_radii() -> Vector2:
	return Vector2(172.0, 62.0) * unit()


## Where a pad is drawn (the middle of its perch).
func pad_pos(pad_id: String) -> Vector2:
	var p := ranch.pad(pad_id)
	if p.is_empty():
		return Vector2.ZERO
	var u := unit()
	return _origin() + Vector2(BASE.x * float(p["x"]), lerpf(118.0, 252.0, float(p["y"]))) * u


## The middle of the lane at the top of the sky where clouds without a pad rest.
func lane_pos(index: int, count: int) -> Vector2:
	var u := unit()
	var span := minf(84.0, 320.0 / float(maxi(count, 1)))
	return _origin() + Vector2(BASE.x * 0.5 + (float(index) - float(count - 1) * 0.5) * span, 40.0) * u


func lane_rect() -> Rect2:
	var u := unit()
	return Rect2(_origin() + Vector2(8.0, 4.0) * u, Vector2(BASE.x - 16.0, 70.0) * u)


func _surface(x: float, y: float) -> Vector2:
	var r := island_radii()
	return island_centre() + Vector2((x - 0.5) * 2.0 * r.x * 0.84, (y - 0.5) * 2.0 * r.y * 0.78)


func plot_pos(plot_id: String) -> Vector2:
	var p := ranch.plot(plot_id)
	return _surface(float(p.get("x", 0.5)), float(p.get("y", 0.5))) if not p.is_empty() else Vector2.ZERO


func has_nest() -> bool:
	return ranch.zone(zone_id).has("nest")


func nest_pos() -> Vector2:
	var n: Dictionary = ranch.zone(zone_id).get("nest", {"x": 0.5, "y": 0.3})
	return _surface(float(n["x"]), float(n["y"]))


func deco_pos() -> Vector2:
	var d: Dictionary = ranch.zone(zone_id).get("deco", {"x": 0.5, "y": 0.3})
	return _surface(float(d["x"]), float(d["y"]))


## Is this cloud shown on the island being looked at? (Roaming clouds are shown over every island.)
func shows(c: Dictionary) -> bool:
	var pid := str(c["pad"])
	return pid.is_empty() or str(ranch.pad(pid).get("zone", "")) == zone_id


## Where a cloud rests when nobody is dragging it.
func _target(c: Dictionary) -> Vector2:
	var pid := str(c["pad"])
	if pid.is_empty():
		var lane := ranch.roaming()
		var index := 0
		for i in lane.size():
			if int(lane[i]["id"]) == int(c["id"]):
				index = i
		return lane_pos(index, lane.size())
	return pad_pos(pid) + Vector2(0, -27.0 * unit())


## Where a cloud is drawn right now (it bobs, and glides after a move).
func cloud_pos(id: int) -> Vector2:
	if id == drag_id:
		return drag_pos
	var look := _look(id)
	var bob := 0.0 if App.reduced_motion() else sin(_t * 1.7 + float(id) * 1.3) * 3.0 * unit()
	return (look["pos"] as Vector2) + Vector2(0, bob)


## Where the collect bubble of a cloud is.
func bubble_pos(id: int) -> Vector2:
	return cloud_pos(id) + Vector2(0, -50.0 * unit())


func cloud_width(c: Dictionary) -> float:
	return CLOUD_W * unit() * (0.8 if str(c["pad"]).is_empty() and int(c["id"]) != drag_id else 1.0)


# ---- what is under a finger ---------------------------------------------------------------
## {"kind": "bubble" | "cloud" | "egg" | "nest" | "plot" | "deco" | "none", ...}
func pick(at: Vector2) -> Dictionary:
	if ranch == null or not ranch.zone_unlocked(zone_id):
		return {"kind": "none"}
	var u := unit()
	var best := {"kind": "none"}
	var best_d := 1.0e9
	for c in ranch.clouds():
		if not shows(c):
			continue
		var id := int(c["id"])
		if ranch.puffs_ready(id) >= 1:
			var d := at.distance_to(bubble_pos(id))
			if d < maxf(26.0, 24.0 * u) and d < best_d:
				best = {"kind": "bubble", "id": id}
				best_d = d
	if str(best["kind"]) != "none":
		return best
	for c in ranch.clouds():
		if not shows(c):
			continue
		var id := int(c["id"])
		var w := cloud_width(c)
		var rel := (at - cloud_pos(id)) / Vector2(maxf(w * 0.56, 30.0), maxf(w * 0.42, 26.0))
		if rel.length() < 1.0 and rel.length() < best_d:
			best = {"kind": "cloud", "id": id}
			best_d = rel.length()
	if str(best["kind"]) != "none":
		return best
	if has_nest() and at.distance_to(nest_pos() + Vector2(0, -10.0 * u)) < maxf(34.0 * u, 28.0):
		return {"kind": "egg" if ranch.egg_ready() else "nest"}
	for p in ranch.plots_in(zone_id):
		var d := at.distance_to(plot_pos(str(p["id"])) + Vector2(0, -10.0 * u))
		if d < maxf(32.0 * u, 28.0) and d < best_d:
			best = {"kind": "plot", "id": str(p["id"])}
			best_d = d
	if str(best["kind"]) != "none":
		return best
	if at.distance_to(deco_pos() + Vector2(0, -16.0 * u)) < maxf(28.0 * u, 26.0):
		return {"kind": "deco"}
	return {"kind": "none"}


## Where a dragged cloud would land if it were let go at `at`:
##   {"kind": "pad", "pad": id, "fits": bool} | {"kind": "lane"} | {"kind": "none"}
func drop_target(at: Vector2, type: String) -> Dictionary:
	var u := unit()
	var best := ""
	var best_d := maxf(54.0 * u, 46.0)
	for p in ranch.pads_in(zone_id):
		var d := at.distance_to(pad_pos(str(p["id"])) + Vector2(0, -20.0 * u))
		if d < best_d:
			best_d = d
			best = str(p["id"])
	if not best.is_empty():
		return {"kind": "pad", "pad": best, "fits": ranch.fits(type, best)}
	if lane_rect().grow(6.0).has_point(at):
		return {"kind": "lane"}
	return {"kind": "none"}


# ---- animation -----------------------------------------------------------------------------
func _look(id: int) -> Dictionary:
	if not _looks.has(id):
		var c := ranch.cloud(id)
		_looks[id] = {"pos": _target(c) if not c.is_empty() else Vector2.ZERO, "squash": 0.0, "vel": 0.0, "pop": 0.0}
	return _looks[id]


## A squish: positive stretches the cloud tall first, negative flattens it.
func squish(id: int, amount: float = -0.22) -> void:
	if App.reduced_motion():
		return
	_look(id)["vel"] = amount * 14.0


## A new cloud pops in from nothing.
func pop_in(id: int) -> void:
	_look(id)["pop"] = 0.0 if App.reduced_motion() else 1.0


func _update_looks(delta: float) -> void:
	var alive := {}
	for c in ranch.clouds():
		var id := int(c["id"])
		alive[id] = true
		var look := _look(id)
		var goal := _target(c)
		var pos: Vector2 = look["pos"]
		look["pos"] = goal if (App.reduced_motion() or id == drag_id) else pos.lerp(goal, clampf(delta * 9.0, 0.0, 1.0))
		if id == drag_id:
			look["pos"] = drag_pos
		# a damped spring for the squish
		var squash := float(look["squash"])
		var vel := float(look["vel"])
		vel += (-squash * 180.0 - vel * 12.0) * delta
		squash += vel * delta
		look["squash"] = clampf(squash, -0.3, 0.3)
		look["vel"] = vel
		look["pop"] = maxf(0.0, float(look["pop"]) - delta * 2.5)
	for id in _looks.keys():
		if not alive.has(id):
			_looks.erase(id)


# ---- drawing --------------------------------------------------------------------------------
func _draw() -> void:
	if ranch == null:
		return
	var u := unit()
	var calm := App.reduced_motion()
	var open := ranch.zone_unlocked(zone_id)
	var centre := island_centre()
	var radii := island_radii()
	SkyArt.dome(self, centre, radii, 250.0 * u)
	SkyArt.island(self, centre, radii, zone_id, open and ranch.zone_restored(zone_id), not open)
	if not open:
		_draw_locked(centre, u)
		return

	# things on the ground, back to front
	var ground: Array = []
	for p in ranch.plots_in(zone_id):
		ground.append({"y": plot_pos(str(p["id"])).y, "kind": "plot", "def": p})
	if has_nest():
		ground.append({"y": nest_pos().y, "kind": "nest"})
	ground.append({"y": deco_pos().y, "kind": "deco"})
	ground.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for g in ground:
		match str(g["kind"]):
			"plot":
				var def: Dictionary = g["def"]
				var id := str(def["id"])
				var at := plot_pos(id)
				var grown := ranch.is_grown(id)
				if interactive and selected_plot == id:
					Draw.ring(self, at + Vector2(0, -4.0 * u), 34.0 * u, Pal.LAVENDER_DEEP, 3.0)
				SkyArt.plot(self, at, u, str(def["art"]), grown, _t, ranch.berries_on(id) if grown else 0,
					interactive and not grown and ranch.missing(def["cost"]).is_empty(), calm)
			"nest":
				var at := nest_pos()
				if interactive and selected_nest:
					Draw.ring(self, at + Vector2(0, -6.0 * u), 38.0 * u, Pal.LAVENDER_DEEP, 3.0)
				SkyArt.nest(self, at, u)
				if ranch.has_egg():
					var e := ranch.egg()
					var type := str(e["type"])
					SkyArt.egg(self, at, u, type, ranch.codex_has("cloud:" + type), 1.0 - float(e["left"]) / maxf(1.0, float(e["total"])), _t, calm)
			"deco":
				var placed := ranch.deco_at(zone_id)
				var any_unlocked := not (ranch.s["decos"] as Array).is_empty()
				if not placed.is_empty() or (interactive and any_unlocked):
					if interactive and selected_deco:
						Draw.ring(self, deco_pos() + Vector2(0, -14.0 * u), 30.0 * u, Pal.LAVENDER_DEEP, 3.0)
					SkyArt.deco(self, deco_pos(), u, placed, _t, calm)

	# the pads, and where a dragged cloud may go
	var drag_type := str(ranch.cloud(drag_id).get("type", "")) if drag_id > 0 else ""
	var hover := drop_target(drag_pos, drag_type) if drag_id > 0 else {"kind": "none"}
	if drag_id > 0:
		var lane := lane_rect()
		var on_lane := str(hover["kind"]) == "lane"
		Draw.rounded_rect(self, lane, Draw.alpha(Color.WHITE, 0.5 if on_lane else 0.22), 18.0 * u)
		Draw.rounded_outline(self, lane, Draw.alpha(Pal.LAVENDER_DEEP, 0.9 if on_lane else 0.5), 18.0 * u, 2.0)
		if UI.font_bold != null and ranch.roaming().size() <= 1:
			Draw.text(self, UI.font_bold, lane.get_center(), "Rest here", UI.fs(14), Draw.alpha(Pal.INK_SOFT, 0.9))
	for p in ranch.pads_in(zone_id):
		var pid := str(p["id"])
		var state := "taken" if not ranch.cloud_at(pid).is_empty() and int(ranch.cloud_at(pid)["id"]) != drag_id else "free"
		if drag_id > 0:
			state = "ok" if ranch.fits(drag_type, pid) else "no"
		SkyArt.pad(self, pad_pos(pid), u, str(p["element"]), state)
		if drag_id > 0 and str(hover["kind"]) == "pad" and str(hover["pad"]) == pid:
			Draw.ring(self, pad_pos(pid), 40.0 * u, Pal.MINT_DEEP if bool(hover["fits"]) else Pal.DANGER, 3.0)

	# the clouds, the dragged one last so it is on top
	var order: Array = ranch.clouds().filter(func(c: Dictionary) -> bool: return shows(c) and int(c["id"]) != drag_id)
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return cloud_pos(int(a["id"])).y < cloud_pos(int(b["id"])).y)
	if drag_id > 0 and not ranch.cloud(drag_id).is_empty():
		order.append(ranch.cloud(drag_id))
	for c in order:
		_draw_cloud(c, u, calm)


func _draw_cloud(c: Dictionary, u: float, calm: bool) -> void:
	var id := int(c["id"])
	var type := str(c["type"])
	var at := cloud_pos(id)
	var w := cloud_width(c)
	var look := _look(id)
	var roaming := str(c["pad"]).is_empty()
	var fed := float(c["fed"]) > 0.0 and not roaming
	var full := float(c["puffs"]) >= float(ranch.tuning()["puffs"]["cap"]) - 0.01
	var pop := float(look["pop"])
	if pop > 0.0:
		w *= 1.0 - pop * 0.6
	if id != drag_id and not roaming:
		Draw.ellipse(self, Vector2(at.x, pad_pos(str(c["pad"])).y + 1.0), Vector2(w * 0.36, w * 0.08), Draw.alpha(Pal.SHADOW, 0.16), 20)
	if interactive and selected_cloud == id:
		Draw.ring(self, at, w * 0.66, Pal.LAVENDER_DEEP, 3.0)
	if fed and id != drag_id:
		SkyArt.weather(self, at, w, type, _t + float(id), 1.0, calm)
	var mood := "idle"
	if id == drag_id:
		mood = "wow"
	elif roaming:
		mood = "sleepy"
	elif full:
		mood = "full"
	elif fed:
		mood = "happy"
	elif interactive and ranch.puffs_ready(id) == 0:
		mood = "hungry"
	SkyArt.cloud(self, at, w, type, {"mood": mood, "squash": float(look["squash"]), "t": _t + float(id) * 0.7})
	if interactive and id != drag_id and ranch.puffs_ready(id) >= 1:
		var pulse := 0.0 if calm else 0.5 + 0.5 * sin(_t * 4.0 + float(id))
		SkyArt.bubble(self, bubble_pos(id), 20.0 * u, type, ranch.puffs_ready(id), pulse)


func _draw_locked(centre: Vector2, u: float) -> void:
	var at := centre + Vector2(0, -150.0 * u)
	self.draw_circle(at, 34.0 * u, Draw.alpha(Pal.CREAM, 0.95))
	Draw.ring(self, at, 34.0 * u, Pal.LAVENDER_DEEP, 3.0)
	# a padlock: readable without colour
	Draw.arc(self, at + Vector2(0, -6.0 * u), 9.0 * u, PI, TAU, Pal.INK, 4.0 * u)
	Draw.rounded_rect(self, Rect2(at.x - 13.0 * u, at.y - 6.0 * u, 26.0 * u, 21.0 * u), Pal.INK, 5.0 * u)
	self.draw_circle(at + Vector2(0, 3.0 * u), 3.0 * u, Pal.CREAM)
