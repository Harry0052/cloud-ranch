class_name Ranch
extends RefCounted
## The rules of Cloud Ranch: plain data in, plain data out. No nodes, no
## autoloads and no clock of its own - whoever owns a Ranch tells it what time
## it is (advance) and what the player did (feed, collect, grow, mix ...).
##
## `s` is the saved ranch (Save.data["ranch"]) and is changed in place, so the
## save file is always what the rules say. Every action returns a Dictionary
## with at least {"ok": bool}; a refused action changes nothing and carries
## "why" (a short code) and "text" (what to tell the player).
##
## Blueprint subsystems: CreatureCatalog = db.clouds, BreedRecipeTable =
## recipe()/mix(), RanchGrid = pads/move(), WeatherResource = advance()/
## collect(), HatchQueue = the egg, IslandUnlocks = quest/milestones/zones.

const ELEMENTS: PackedStringArray = ["rain", "sun", "snow"]
const RESOURCES: PackedStringArray = ["berry", "rain", "sun", "snow"]
const RESOURCE_NAMES := {"berry": "berries", "rain": "rain", "sun": "sunshine", "snow": "snow"}

var db: Dictionary
var s: Dictionary
## Things that just happened, for whoever draws and plays sounds. Drain it every frame.
var events: Array[Dictionary] = []
## advance() calls so far (watchdogs).
var tick: int = 0

var _types: Dictionary = {}
var _pads: Dictionary = {}
var _plots: Dictionary = {}
var _zones: Dictionary = {}
var _decos: Dictionary = {}
var _milestones: Dictionary = {}
var _codex_ids: PackedStringArray = []
var _zone_ids: PackedStringArray = []
var _pad_ids: PackedStringArray = []
var _plot_ids: PackedStringArray = []


func _init(p_db: Dictionary, state: Dictionary) -> void:
	db = p_db
	s = state
	for def in db["clouds"]:
		_types[str(def["id"])] = def
	for zone_def in db["zones"]:
		var zid := str(zone_def["id"])
		_zones[zid] = zone_def
		_zone_ids.append(zid)
		for pad_def in zone_def["pads"]:
			var p: Dictionary = (pad_def as Dictionary).duplicate()
			p["zone"] = zid
			_pads[str(p["id"])] = p
			_pad_ids.append(str(p["id"]))
		for plot_def in zone_def["plots"]:
			var q: Dictionary = (plot_def as Dictionary).duplicate()
			q["zone"] = zid
			_plots[str(q["id"])] = q
			_plot_ids.append(str(q["id"]))
	for deco_def in db["decos"]:
		_decos[str(deco_def["id"])] = deco_def
	for entry in db["codex"]:
		_codex_ids.append(str(entry["id"]))
	for m in db["milestones"]:
		_milestones[str(m["id"])] = m
	repair()
	events.clear()


# ---- content lookups --------------------------------------------------------------
func tuning() -> Dictionary:
	return db["tuning"]


func type_def(type: String) -> Dictionary:
	return _types.get(type, {})


func type_name(type: String) -> String:
	return str(type_def(type).get("name", type))


func pad(pad_id: String) -> Dictionary:
	return _pads.get(pad_id, {})


func plot(plot_id: String) -> Dictionary:
	return _plots.get(plot_id, {})


func zone(zone_id: String) -> Dictionary:
	return _zones.get(zone_id, {})


func zone_ids() -> PackedStringArray:
	return _zone_ids


func pads_in(zone_id: String) -> Array:
	return zone(zone_id).get("pads", [])


func plots_in(zone_id: String) -> Array:
	return zone(zone_id).get("plots", [])


func codex_ids() -> PackedStringArray:
	return _codex_ids


func element_word(element: String) -> String:
	return "star" if element == "star" else str(RESOURCE_NAMES.get(element, element))


# ---- state lookups ----------------------------------------------------------------
func amount(resource: String) -> int:
	return int((s["res"] as Dictionary).get(resource, 0))


func clouds() -> Array:
	return s["clouds"]


func cloud(id: int) -> Dictionary:
	for c in clouds():
		if int(c["id"]) == id:
			return c
	return {}


func cloud_at(pad_id: String) -> Dictionary:
	if pad_id.is_empty():
		return {}
	for c in clouds():
		if str(c["pad"]) == pad_id:
			return c
	return {}


func clouds_in(zone_id: String) -> Array:
	var out: Array = []
	for c in clouds():
		if str(pad(str(c["pad"])).get("zone", "")) == zone_id:
			out.append(c)
	return out


func count_of(type: String) -> int:
	var n := 0
	for c in clouds():
		if str(c["type"]) == type:
			n += 1
	return n


## A cloud that is on no pad roams above the home island. It is never lost, but it makes
## nothing and cannot be fed until it is put on a pad that suits it.
func is_roaming(id: int) -> bool:
	var c := cloud(id)
	return not c.is_empty() and str(c["pad"]).is_empty()


func roaming() -> Array:
	return clouds().filter(func(c: Dictionary) -> bool: return str(c["pad"]).is_empty())


## How many clouds of a kind the ranch holds at most (0 = no limit for this kind).
func kind_limit(type: String) -> int:
	return int(type_def(type).get("max", 0))


## Whole puffs ready to collect from a cloud.
func puffs_ready(id: int) -> int:
	var c := cloud(id)
	return int(floor(float(c.get("puffs", 0.0)) + 0.0001)) if not c.is_empty() else 0


func is_fed(id: int) -> bool:
	return float(cloud(id).get("fed", 0.0)) > 0.0


func zone_unlocked(zone_id: String) -> bool:
	return (s["zones"] as Array).has(zone_id)


func is_grown(plot_id: String) -> bool:
	return (s["grown"] as Array).has(plot_id)


func zone_restored(zone_id: String) -> bool:
	var plots := buyable_plots_in(zone_id)
	if plots.is_empty():
		return false
	for p in plots:
		if not is_grown(str(p["id"])):
			return false
	return true


func zones_restored() -> int:
	var n := 0
	for zid in _zone_ids:
		if zone_unlocked(zid) and zone_restored(zid):
			n += 1
	return n


## A wild plot is grown from the first day and cannot be bought (the home island's berry bush).
func is_wild(plot_id: String) -> bool:
	return bool(plot(plot_id).get("wild", false))


## The plots of an island that the player grows with weather.
func buyable_plots_in(zone_id: String) -> Array:
	return plots_in(zone_id).filter(func(p: Dictionary) -> bool: return not bool(p.get("wild", false)))


func berry_cap(plot_id: String) -> float:
	return float(plot(plot_id).get("cap", tuning()["berries"]["cap"]))


func berry_rate(plot_id: String) -> float:
	return float(plot(plot_id).get("per_minute", tuning()["berries"]["per_minute"])) / 60.0


## Whole berries ready to pick on a grown plot.
func berries_on(plot_id: String) -> int:
	return int(floor(float((s["berries"] as Dictionary).get(plot_id, 0.0)) + 0.0001))


func egg() -> Dictionary:
	return s["egg"]


func has_egg() -> bool:
	return not (s["egg"] as Dictionary).is_empty()


func egg_ready() -> bool:
	return has_egg() and float(s["egg"]["left"]) <= 0.0


func codex_has(entry_id: String) -> bool:
	return (s["codex"] as Array).has(entry_id)


func codex_count() -> int:
	return (s["codex"] as Array).size()


func deco_unlocked(deco_id: String) -> bool:
	return (s["decos"] as Array).has(deco_id)


func deco_at(zone_id: String) -> String:
	return str((s["placed"] as Dictionary).get(zone_id, ""))


func claimed(id: String) -> bool:
	return (s["claimed"] as Array).has(id)


## Can a cloud of this type sit on this pad? A pad takes the clouds that make its
## weather; the star perch takes only clouds marked "star" (Aurora).
func fits(type: String, pad_id: String) -> bool:
	var def := type_def(type)
	var p := pad(pad_id)
	if def.is_empty() or p.is_empty():
		return false
	var element := str(p["element"])
	if element == "star":
		return bool(def.get("star", false))
	return (def["elements"] as Array).has(element)


## Free pads (in unlocked zones, in island order) that a cloud of this type could move to.
func free_pads_for(type: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for pid in _pad_ids:
		if zone_unlocked(str(_pads[pid]["zone"])) and cloud_at(pid).is_empty() and fits(type, pid):
			out.append(pid)
	return out


## What `cost` asks for that the ranch does not have: {resource: missing amount}.
func missing(cost: Dictionary) -> Dictionary:
	var out := {}
	for r in cost:
		var short := int(cost[r]) - amount(str(r))
		if short > 0:
			out[str(r)] = short
	return out


func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r in RESOURCES:
		if cost.has(r):
			parts.append("%d %s" % [int(cost[r]), str(RESOURCE_NAMES[r])])
	return " and ".join(parts)


# ---- time ---------------------------------------------------------------------------
## Moves the ranch forward to `now` (seconds since the Unix epoch). Clouds make
## puffs, plants grow berries and the egg warms. However long it has been, at
## most `away.cap_hours` are counted. Returns what happened:
##   raw (seconds since the last visit), counted (seconds that counted), capped,
##   made {weather: whole units that became ready}, berries (whole berries that grew), egg_ready
func advance(now: float) -> Dictionary:
	tick += 1
	var out := {"raw": 0.0, "counted": 0.0, "capped": false, "made": {}, "berries": 0, "egg_ready": false}
	var last := float(s["clock"])
	if last <= 0.0 or now <= last:
		# the first visit, or the device clock was set back: just start counting from here
		s["clock"] = maxf(now, 0.0)
		return out
	var raw := now - last
	var cap := float(tuning()["away"]["cap_hours"]) * 3600.0
	var dt := minf(raw, cap)
	out["raw"] = raw
	out["counted"] = dt
	out["capped"] = raw > cap
	s["clock"] = now

	var p: Dictionary = tuning()["puffs"]
	var fed_rate := float(p["fed_per_second"])
	var idle_rate := float(p["idle_per_hour"]) / 3600.0
	var puff_cap := float(p["cap"])
	var made: Dictionary = out["made"]
	for c in clouds():
		if str(c["pad"]).is_empty():
			continue  # roaming: resting, not working
		var before := int(floor(float(c["puffs"]) + 0.0001))
		var fed := float(c["fed"])
		var fed_part := minf(dt, fed)
		c["fed"] = maxf(0.0, fed - fed_part)
		c["puffs"] = minf(puff_cap, float(c["puffs"]) + fed_part * fed_rate + (dt - fed_part) * idle_rate)
		var gained := int(floor(float(c["puffs"]) + 0.0001)) - before
		if gained > 0:
			for e in type_def(str(c["type"]))["elements"]:
				made[str(e)] = int(made.get(str(e), 0)) + gained
		if fed > 0.0 and float(c["fed"]) <= 0.0:
			events.append({"type": "hungry", "id": int(c["id"])})

	var berries: Dictionary = s["berries"]
	for plot_id in s["grown"]:
		var had := float(berries.get(plot_id, 0.0))
		var holds := minf(berry_cap(str(plot_id)), had + dt * berry_rate(str(plot_id)))
		berries[plot_id] = holds
		out["berries"] = int(out["berries"]) + int(floor(holds + 0.0001)) - int(floor(had + 0.0001))

	if has_egg() and float(s["egg"]["left"]) > 0.0:
		s["egg"]["left"] = maxf(0.0, float(s["egg"]["left"]) - dt)
		if float(s["egg"]["left"]) <= 0.0:
			out["egg_ready"] = true
			events.append({"type": "egg_ready", "egg": str(s["egg"]["type"])})
	return out


# ---- feeding and collecting -------------------------------------------------------------
## Feeds one berry to a cloud: it makes weather quickly for a while and gives one puff at once.
func feed(id: int) -> Dictionary:
	var c := cloud(id)
	if c.is_empty():
		return _no("no_cloud", "That cloud is not on the ranch.")
	var f: Dictionary = tuning()["feed"]
	var cost := int(f["cost"])
	var name := type_name(str(c["type"]))
	if str(c["pad"]).is_empty():
		return _no("roaming", "%s needs a pad before it can be fed. Drag it onto one that suits it." % name)
	if float(c["puffs"]) >= float(tuning()["puffs"]["cap"]):
		return _no("storage_full", "%s is holding all the weather it can. Collect it first." % name)
	if float(c["fed"]) + float(f["seconds"]) > float(f["max_seconds"]) + 0.001:
		return _no("full", "%s is full for now." % name)
	if amount("berry") < cost:
		return _no("no_berries", "No berries left. Pick some from the plants you have grown.")
	s["res"]["berry"] = amount("berry") - cost
	c["fed"] = float(c["fed"]) + float(f["seconds"])
	c["puffs"] = minf(float(tuning()["puffs"]["cap"]), float(c["puffs"]) + float(f["burst"]))
	s["counts"]["fed"] = int(s["counts"]["fed"]) + 1
	events.append({"type": "fed", "id": id})
	return {"ok": true, "id": id}


## Takes every whole puff a cloud is holding: one of each weather it makes per puff.
func collect(id: int) -> Dictionary:
	var c := cloud(id)
	if c.is_empty():
		return _no("no_cloud", "That cloud is not on the ranch.")
	var whole := int(floor(float(c["puffs"]) + 0.0001))
	if whole < 1:
		return _no("empty", "%s has nothing to collect yet." % type_name(str(c["type"])))
	c["puffs"] = maxf(0.0, float(c["puffs"]) - float(whole))
	var gained := {}
	for e in type_def(str(c["type"]))["elements"]:
		var element := str(e)
		s["res"][element] = amount(element) + whole
		gained[element] = whole
		discover("weather:" + element)
	s["counts"]["collected"] = int(s["counts"]["collected"]) + whole
	events.append({"type": "collected", "id": id, "gained": gained})
	return {"ok": true, "id": id, "gained": gained}


## Picks the berries that have grown on a plot.
func pick(plot_id: String) -> Dictionary:
	if not is_grown(plot_id):
		return _no("not_grown", "Nothing grows here yet.")
	var whole := berries_on(plot_id)
	if whole < 1:
		return _no("empty", "The berries are still growing.")
	s["berries"][plot_id] = maxf(0.0, float(s["berries"][plot_id]) - float(whole))
	s["res"]["berry"] = amount("berry") + whole
	s["counts"]["picked"] = int(s["counts"]["picked"]) + whole
	events.append({"type": "picked", "plot": plot_id, "berries": whole})
	return {"ok": true, "plot": plot_id, "berries": whole}


# ---- growing the islands ---------------------------------------------------------------
## Pays a plot's weather and grows it. A grown plot gives berries from then on.
func grow(plot_id: String) -> Dictionary:
	var p := plot(plot_id)
	if p.is_empty() or not zone_unlocked(str(p["zone"])):
		return _no("no_plot", "That plot cannot be reached yet.")
	if is_grown(plot_id):
		return _no("grown", "%s is already in bloom." % str(p["name"]))
	var cost: Dictionary = p["cost"]
	var short := missing(cost)
	if not short.is_empty():
		var out := _no("short", "Not enough weather yet: %s more." % cost_text(short))
		out["missing"] = short
		return out
	_pay(cost)
	(s["grown"] as Array).append(plot_id)
	s["berries"][plot_id] = float(tuning()["berries"]["first"])
	s["counts"]["grown"] = int(s["counts"]["grown"]) + 1
	events.append({"type": "grown", "plot": plot_id, "zone": str(p["zone"])})
	settle()
	return {"ok": true, "plot": plot_id}


## Grants what is owed for restored islands, exactly once each: the berry bonus,
## and the cloud that wakes there. Safe to call at any time.
func settle() -> void:
	for zid in _zone_ids:
		if not zone_unlocked(zid) or not zone_restored(zid) or (s["restored"] as Array).has(zid):
			continue
		(s["restored"] as Array).append(zid)
		var bonus := int(tuning()["restore_bonus_berries"])
		s["res"]["berry"] = amount("berry") + bonus
		var woke := 0
		var wakes := str(zone(zid).get("wakes", ""))
		if not wakes.is_empty() and count_of(wakes) == 0:
			var spots := free_pads_for(wakes)
			woke = _add_cloud(wakes, _home_pad(wakes, zid, spots) if not spots.is_empty() else "")
			discover("cloud:" + wakes)
		events.append({"type": "restored", "zone": zid, "berries": bonus, "woke": woke, "woke_type": wakes if woke > 0 else ""})


# ---- pads --------------------------------------------------------------------------------
## Moves a cloud. An empty `pad_id` takes it off its pad to roam. A pad must suit the cloud; a
## cloud already sitting there takes the mover's old pad if that suits it, and roams otherwise.
## So a move is only ever refused for the wrong kind of pad - never because the ranch is full.
func move(id: int, pad_id: String) -> Dictionary:
	var c := cloud(id)
	if c.is_empty():
		return _no("no_cloud", "That cloud is not on the ranch.")
	var from := str(c["pad"])
	if pad_id.is_empty():
		if not from.is_empty():
			c["pad"] = ""
			events.append({"type": "moved", "id": id, "pad": "", "from": from, "displaced": 0, "displaced_to": ""})
		return {"ok": true, "id": id, "pad": "", "moved": not from.is_empty(), "displaced": 0, "displaced_to": ""}
	var p := pad(pad_id)
	if p.is_empty() or not zone_unlocked(str(p["zone"])):
		return _no("no_pad", "That pad cannot be reached yet.")
	if from == pad_id:
		return {"ok": true, "id": id, "pad": pad_id, "moved": false, "displaced": 0, "displaced_to": ""}
	if not fits(str(c["type"]), pad_id):
		return _no("wrong_pad", _pad_refusal(str(c["type"]), pad_id))
	var other := cloud_at(pad_id)
	var displaced_to := ""
	if not other.is_empty():
		if not from.is_empty() and fits(str(other["type"]), from):
			displaced_to = from
		other["pad"] = displaced_to
	c["pad"] = pad_id
	events.append({"type": "moved", "id": id, "pad": pad_id, "from": from, "displaced": int(other.get("id", 0)), "displaced_to": displaced_to})
	return {"ok": true, "id": id, "pad": pad_id, "moved": true, "displaced": int(other.get("id", 0)), "displaced_to": displaced_to}


func _pad_refusal(type: String, pad_id: String) -> String:
	var element := str(pad(pad_id)["element"])
	if element == "star":
		return "Only Aurora can rest on the star perch."
	var wants: PackedStringArray = []
	for e in type_def(type)["elements"]:
		wants.append(element_word(str(e)))
	return "%s needs a %s pad. This one is for %s." % [type_name(type), " or ".join(wants), element_word(element)]


# ---- the nest: mixing and hatching ---------------------------------------------------------
## The cloud type two types make together, or "" if they are not a recipe.
## The order never matters: recipe(a, b) == recipe(b, a).
func recipe(type_a: String, type_b: String) -> String:
	for r in db["recipes"]:
		var parents: Array = r["parents"]
		if (str(parents[0]) == type_a and str(parents[1]) == type_b) or (str(parents[0]) == type_b and str(parents[1]) == type_a):
			return str(r["makes"])
	return ""


## Why two types are not a recipe: {"why": code, "text": what the nest says}. Same answer either way round.
func why_no_recipe(type_a: String, type_b: String) -> Dictionary:
	var refusals: Dictionary = db["refusals"]
	var a := type_def(type_a)
	var b := type_def(type_b)
	if a.is_empty() or b.is_empty():
		return {"why": "clash", "text": str(refusals["clash"])}
	for def in [a, b]:
		if bool((def as Dictionary).get("unique", false)):
			return {"why": "unique", "text": str(refusals["unique"]) % str(def["name"])}
	if type_a == type_b and (a["elements"] as Array).size() == 1:
		return {"why": "same_kind", "text": str(refusals["same_kind"]) % [str(a["name"]), str(a["name"])]}
	# of two hybrids, the one that comes first in the catalog is named, whichever was picked first
	var hybrid := {}
	for def in db["clouds"]:
		if (str(def["id"]) == type_a or str(def["id"]) == type_b) and (def["elements"] as Array).size() > 1 and hybrid.is_empty():
			hybrid = def
	if not hybrid.is_empty():
		return {"why": "hybrid", "text": str(refusals["hybrid"]) % str(hybrid["name"])}
	for clash in db["clashes"]:
		var parents: Array = clash["parents"]
		if (str(parents[0]) == type_a and str(parents[1]) == type_b) or (str(parents[0]) == type_b and str(parents[1]) == type_a):
			return {"why": "clash", "text": str(clash["text"])}
	return {"why": "clash", "text": str(refusals["clash"])}


## What mixing these two clouds would do, without doing it.
##   {"ok": true, "makes": type, "known": already in the codex, "seconds": hatch time}
##   or {"ok": false, "why", "text"}
func mix_preview(id_a: int, id_b: int) -> Dictionary:
	var refusals: Dictionary = db["refusals"]
	var a := cloud(id_a)
	var b := cloud(id_b)
	if a.is_empty() or b.is_empty():
		return _no("no_cloud", "Pick two clouds.")
	if id_a == id_b:
		return _no("same_cloud", str(refusals["same_cloud"]))
	var makes := recipe(str(a["type"]), str(b["type"]))
	if makes.is_empty():
		var why := why_no_recipe(str(a["type"]), str(b["type"]))
		return _no(str(why["why"]), str(why["text"]))
	if has_egg():
		return _no("nest_busy", str(refusals["nest_busy"]))
	var limit := kind_limit(makes)
	if limit > 0 and count_of(makes) >= limit:
		return _no("kind_full", str(refusals["kind_full"]) % [limit, type_name(makes)])
	return {"ok": true, "makes": makes, "known": codex_has("cloud:" + makes), "seconds": hatch_seconds(makes)}


func hatch_seconds(type: String) -> float:
	if int(s["counts"]["hatched"]) == 0 and int(s["counts"]["mixes"]) == 0:
		return float(tuning()["hatch"]["first_seconds"])
	return float(type_def(type).get("hatch_seconds", 60.0))


## Mixes two clouds at the nest. A recipe puts an egg in the hatch queue; anything
## else is refused with the reason. Either way both parents stay exactly as they were.
func mix(id_a: int, id_b: int) -> Dictionary:
	var preview := mix_preview(id_a, id_b)
	if not bool(preview["ok"]):
		s["counts"]["failed_mixes"] = int(s["counts"]["failed_mixes"]) + 1
		events.append({"type": "mix_refused", "a": id_a, "b": id_b, "why": str(preview["why"])})
		return preview
	var makes := str(preview["makes"])
	var seconds := float(preview["seconds"])
	s["egg"] = {"type": makes, "left": seconds, "total": seconds}
	s["counts"]["mixes"] = int(s["counts"]["mixes"]) + 1
	events.append({"type": "mixed", "a": id_a, "b": id_b, "makes": makes, "seconds": seconds})
	return {"ok": true, "makes": makes, "known": bool(preview["known"]), "seconds": seconds}


## Opens a ready egg. The new cloud takes the first free pad that suits it; if there is none it
## roams until the player makes room. Hatching is never refused for lack of space.
func hatch() -> Dictionary:
	if not has_egg():
		return _no("no_egg", "There is no egg in the nest.")
	if float(s["egg"]["left"]) > 0.0:
		return _no("not_ready", "The egg needs %s more." % time_text(float(s["egg"]["left"])))
	var type := str(s["egg"]["type"])
	var spots := free_pads_for(type)
	var pad_id := spots[0] if not spots.is_empty() else ""
	var id := _add_cloud(type, pad_id)
	s["egg"] = {}
	s["counts"]["hatched"] = int(s["counts"]["hatched"]) + 1
	var is_new := discover("cloud:" + type)
	events.append({"type": "hatched", "id": id, "cloud": type, "new": is_new, "pad": pad_id})
	return {"ok": true, "id": id, "cloud": type, "new": is_new, "pad": pad_id}


# ---- codex, milestones, quest, decorations ------------------------------------------------
## Adds an entry to the codex. True only the first time: a duplicate is never counted again.
func discover(entry_id: String) -> bool:
	if not _codex_ids.has(entry_id) or codex_has(entry_id):
		return false
	(s["codex"] as Array).append(entry_id)
	events.append({"type": "discovered", "entry": entry_id, "count": codex_count()})
	return true


func milestones() -> Array:
	return db["milestones"]


func milestone_reached(id: String) -> bool:
	return _milestones.has(id) and codex_count() >= int(_milestones[id]["entries"])


## Collection milestones that are reached and not yet claimed.
func milestones_ready() -> int:
	var n := 0
	for m in milestones():
		if milestone_reached(str(m["id"])) and not claimed(str(m["id"])):
			n += 1
	return n


## How many things are waiting in the quest tray (milestones to claim, the bridge ready to build).
func claimable() -> int:
	return milestones_ready() + (1 if bool(quest_status()["ready"]) else 0)


## Claims a collection milestone's reward. Each can be claimed once.
func claim(id: String) -> Dictionary:
	if not _milestones.has(id):
		return _no("no_milestone", "There is no such milestone.")
	if claimed(id):
		return _no("claimed", "Already claimed.")
	var m: Dictionary = _milestones[id]
	if codex_count() < int(m["entries"]):
		return _no("not_reached", "Discover %d codex entries first (%d so far)." % [int(m["entries"]), codex_count()])
	(s["claimed"] as Array).append(id)
	var reward: Dictionary = m["reward"]
	_grant(reward)
	events.append({"type": "claimed", "id": id, "reward": reward})
	return {"ok": true, "id": id, "reward": reward}


func _grant(reward: Dictionary) -> void:
	if reward.has("deco") and not deco_unlocked(str(reward["deco"])):
		(s["decos"] as Array).append(str(reward["deco"]))
		events.append({"type": "deco_unlocked", "deco": str(reward["deco"])})
	if reward.has("zone"):
		_unlock_zone(str(reward["zone"]))
	if reward.has("berry"):
		s["res"]["berry"] = amount("berry") + int(reward["berry"])
	if reward.has("title"):
		s["title"] = str(reward["title"])


func _unlock_zone(zone_id: String) -> void:
	if _zones.has(zone_id) and not zone_unlocked(zone_id):
		(s["zones"] as Array).append(zone_id)
		s["zones"] = _in_order(s["zones"], _zone_ids)
		events.append({"type": "zone_unlocked", "zone": zone_id})


## The island-unlock quest: {id, done, restored, cloud, paid (can pay now), ready (all three), missing}
func quest_status() -> Dictionary:
	var q: Dictionary = db["quest"]
	var done := claimed("quest:" + str(q["id"]))
	var restored := zone_restored(str(q["restore"]))
	var has_cloud := count_of(str(q["cloud"])) > 0
	var short := missing(q["pay"])
	return {"id": str(q["id"]), "done": done, "restored": restored, "cloud": has_cloud, "paid": short.is_empty(), "missing": short,
		"ready": not done and restored and has_cloud and short.is_empty()}


## Pays for the bridge and opens the island behind it. Once.
func build_bridge() -> Dictionary:
	var q: Dictionary = db["quest"]
	var st := quest_status()
	if bool(st["done"]):
		return _no("claimed", "The bridge is already built.")
	if not bool(st["restored"]):
		return _no("not_restored", "Restore %s first: grow every plot on it." % str(zone(str(q["restore"]))["name"]))
	if not bool(st["cloud"]):
		return _no("no_cloud", "The bridge needs a %s cloud. Mix one at the nest." % type_name(str(q["cloud"])))
	if not bool(st["paid"]):
		var out := _no("short", "Not enough weather yet: %s more." % cost_text(st["missing"]))
		out["missing"] = st["missing"]
		return out
	_pay(q["pay"])
	(s["claimed"] as Array).append("quest:" + str(q["id"]))
	_unlock_zone(str(q["unlocks"]))
	events.append({"type": "bridge_built", "zone": str(q["unlocks"])})
	return {"ok": true, "zone": str(q["unlocks"])}


## Puts an unlocked decoration on an island's spot ("" takes it away). A decoration exists once:
## placing it on another island moves it there.
func place_deco(zone_id: String, deco_id: String) -> Dictionary:
	if not zone_unlocked(zone_id):
		return _no("no_zone", "That island cannot be reached yet.")
	var placed: Dictionary = s["placed"]
	if deco_id.is_empty():
		placed.erase(zone_id)
		events.append({"type": "decorated", "zone": zone_id, "deco": ""})
		return {"ok": true, "zone": zone_id, "deco": "", "new": false}
	if not _decos.has(deco_id):
		return _no("no_deco", "There is no such decoration.")
	if not deco_unlocked(deco_id):
		return _no("locked", "%s is not unlocked yet." % str(_decos[deco_id]["name"]))
	for other in placed.keys():
		if str(placed[other]) == deco_id:
			placed.erase(other)
	placed[zone_id] = deco_id
	var is_new := discover("deco:" + deco_id)
	events.append({"type": "decorated", "zone": zone_id, "deco": deco_id, "new": is_new})
	return {"ok": true, "zone": zone_id, "deco": deco_id, "new": is_new}


# ---- the next goal (one glance) ----------------------------------------------------------
## The single most useful thing to do next: {"id", "text"}. Derived from the state, so it never lies.
func goal() -> Dictionary:
	var q: Dictionary = db["quest"]
	if int(s["counts"]["fed"]) == 0:
		return {"id": "feed", "text": "Tap a cloud and feed it"}
	if int(s["counts"]["collected"]) == 0:
		return {"id": "collect", "text": "Collect the weather your cloud made"}
	if int(s["counts"]["grown"]) == 0:
		var first: Dictionary = buyable_plots_in(_zone_ids[0])[0]
		return {"id": "grow", "text": "Grow the %s (%s)" % [str(first["name"]), cost_text(first["cost"])]}
	if egg_ready():
		return {"id": "hatch", "text": "Your egg is ready: tap it"}
	if milestones_ready() > 0:
		return {"id": "claim", "text": "A reward is waiting in Quests"}
	if int(s["counts"]["mixes"]) == 0:
		return {"id": "mix", "text": "Mix two clouds at the nest"}
	if has_egg() and int(s["counts"]["hatched"]) == 0:
		return {"id": "wait_egg", "text": "The egg is warming. Feed your clouds"}
	if not zone_restored(str(q["restore"])):
		return {"id": "restore:" + str(q["restore"]), "text": "Restore %s: grow every plot" % str(zone(str(q["restore"]))["name"])}
	if not claimed("quest:" + str(q["id"])):
		if count_of(str(q["cloud"])) == 0:
			return {"id": "bridge_cloud", "text": "Hatch a %s for the bridge" % type_name(str(q["cloud"]))}
		return {"id": "bridge", "text": "Build the %s (%s)" % [str(q["name"]), cost_text(q["pay"])]}
	for zid in _zone_ids:
		if zone_unlocked(zid) and not zone_restored(zid):
			return {"id": "restore:" + zid, "text": "Restore %s: grow every plot" % str(zone(zid)["name"])}
	for d in db["decos"]:
		if deco_unlocked(str(d["id"])) and not codex_has("deco:" + str(d["id"])):
			return {"id": "decorate", "text": "Place your %s on an island" % str(d["name"])}
	for r in db["recipes"]:
		if not codex_has("cloud:" + str(r["makes"])):
			return {"id": "discover", "text": "Try a new mix: %s" % str(r["hint"])}
	if codex_count() < _codex_ids.size():
		return {"id": "codex", "text": "Fill the codex: %d of %d" % [codex_count(), _codex_ids.size()]}
	return {"id": "done", "text": "Every island is in bloom. Enjoy your ranch!"}


## True when everything there is to do has been done.
func complete() -> bool:
	if codex_count() < _codex_ids.size():
		return false
	for zid in _zone_ids:
		if not zone_unlocked(zid) or not zone_restored(zid):
			return false
	for m in milestones():
		if not claimed(str(m["id"])):
			return false
	return true


# ---- repair ------------------------------------------------------------------------------
## Makes any dictionary a valid ranch: missing or wrong fields get defaults, impossible
## values are clamped, a cloud on a bad pad is moved to a good one, duplicates in the
## codex and the reward lists are dropped. A valid ranch is left exactly as it was.
func repair() -> void:
	var t := tuning()
	var res: Dictionary = s["res"] if typeof(s.get("res")) == TYPE_DICTIONARY else {}
	var fresh := not (typeof(s.get("started")) == TYPE_BOOL and bool(s["started"]))
	var clean_res := {}
	for r in RESOURCES:
		clean_res[r] = int(t["start"].get(r, 0)) if fresh else maxi(0, int(_num(res.get(r), 0.0)))
	s["res"] = clean_res
	s["started"] = true
	s["clock"] = maxf(0.0, _num(s.get("clock"), 0.0))
	s["title"] = str(s.get("title", "")) if typeof(s.get("title")) == TYPE_STRING else ""

	# islands: the starting ones are always open
	var zones: Array = []
	for zid in _zone_ids:
		if str(_zones[zid]["unlock"]) == "start" or (typeof(s.get("zones")) == TYPE_ARRAY and (s["zones"] as Array).has(zid)):
			zones.append(zid)
	s["zones"] = zones

	# rewards that were claimed stay claimed; what they opened stays open
	s["claimed"] = _clean_list(s.get("claimed"), _claim_ids())
	var decos := _clean_list(s.get("decos"), PackedStringArray(_decos.keys()))
	for m in milestones():
		if (s["claimed"] as Array).has(str(m["id"])):
			var reward: Dictionary = m["reward"]
			if reward.has("deco") and not decos.has(str(reward["deco"])):
				decos.append(str(reward["deco"]))
			if reward.has("zone") and _zones.has(str(reward["zone"])) and not zones.has(str(reward["zone"])):
				zones.append(str(reward["zone"]))
	var q: Dictionary = db["quest"]
	if (s["claimed"] as Array).has("quest:" + str(q["id"])) and not zones.has(str(q["unlocks"])):
		zones.append(str(q["unlocks"]))
	s["decos"] = decos
	s["zones"] = _in_order(zones, _zone_ids)

	# clouds: known types, unique ids, at most one to a pad that suits it (any other roams: pad "")
	var puff_cap := float(t["puffs"]["cap"])
	var fed_max := float(t["feed"]["max_seconds"])
	var kept: Array = []
	var used_ids := {}
	var taken := {}
	var raw_clouds: Array = s["clouds"] if typeof(s.get("clouds")) == TYPE_ARRAY else []
	for raw in raw_clouds:
		if typeof(raw) != TYPE_DICTIONARY or not _types.has(str(raw.get("type", ""))):
			continue
		var type := str(raw["type"])
		if bool(_types[type].get("unique", false)) and _has_type(kept, type):
			continue
		var id := int(_num(raw.get("id"), 0.0))
		if id <= 0 or used_ids.has(id):
			id = 0
		else:
			used_ids[id] = true
		# cleaned in place: the save repairs itself on every write, and a cloud stays the same object
		var c: Dictionary = raw
		var pid := str(c.get("pad", ""))
		var fed_was := clampf(_num(c.get("fed"), 0.0), 0.0, fed_max)
		var puffs_was := clampf(_num(c.get("puffs"), 0.0), 0.0, puff_cap)
		if pid.is_empty() or not _pads.has(pid) or not zones.has(str(_pads[pid]["zone"])) or not fits(type, pid) or taken.has(pid):
			pid = ""
		else:
			taken[pid] = true
		c.clear()
		c["id"] = id
		c["type"] = type
		c["pad"] = pid
		c["fed"] = fed_was
		c["puffs"] = puffs_was
		kept.append(c)
	s["clouds"] = kept
	# the three starters are always on the ranch
	for def in db["clouds"]:
		if bool(def.get("starter", false)) and not _has_type(kept, str(def["id"])):
			var spots := free_pads_for(str(def["id"]))
			kept.append({"id": 0, "type": str(def["id"]), "pad": spots[0] if not spots.is_empty() else "", "fed": 0.0, "puffs": 0.0})
	var next_id := maxi(1, int(_num(s.get("next_id"), 1.0)))
	for c in kept:
		next_id = maxi(next_id, int(c["id"]) + 1)
	for c in kept:
		if int(c["id"]) == 0:
			c["id"] = next_id
			next_id += 1
	s["next_id"] = next_id

	# plots and their berries
	var grown: Array = []
	for pid in _clean_list(s.get("grown"), _plot_ids):  # in the order they were grown
		if zones.has(str(_plots[pid]["zone"])):
			grown.append(pid)
	for pid in _plot_ids:  # wild plots are grown from the day their island opens
		if bool(_plots[pid].get("wild", false)) and zones.has(str(_plots[pid]["zone"])) and not grown.has(pid):
			grown.append(pid)
	s["grown"] = grown
	var berries := {}
	var raw_berries: Dictionary = s["berries"] if typeof(s.get("berries")) == TYPE_DICTIONARY else {}
	for pid in grown:
		berries[pid] = clampf(_num(raw_berries.get(pid), 0.0), 0.0, berry_cap(str(pid)))
	s["berries"] = berries

	# the egg
	var raw_egg: Variant = s.get("egg")
	var clean_egg := {}
	if typeof(raw_egg) == TYPE_DICTIONARY and _hatchable(str((raw_egg as Dictionary).get("type", ""))):
		var total := clampf(_num((raw_egg as Dictionary).get("total"), 60.0), 1.0, 86400.0)
		clean_egg = {"type": str(raw_egg["type"]), "total": total, "left": clampf(_num((raw_egg as Dictionary).get("left"), total), 0.0, total)}
	s["egg"] = clean_egg

	# decorations on their spots: an unlocked decoration, on an open island, in one place only
	var placed := {}
	var raw_placed: Dictionary = s["placed"] if typeof(s.get("placed")) == TYPE_DICTIONARY else {}
	for zid in s["zones"]:
		var deco_id := str(raw_placed.get(zid, ""))
		if decos.has(deco_id) and not placed.values().has(deco_id):
			placed[zid] = deco_id
	s["placed"] = placed

	# the codex: known entries, once each; what is owned is always in it
	var codex := _clean_list(s.get("codex"), _codex_ids)
	for c in kept:
		if not codex.has("cloud:" + str(c["type"])) and _codex_ids.has("cloud:" + str(c["type"])):
			codex.append("cloud:" + str(c["type"]))
	for zid in placed:
		if not codex.has("deco:" + str(placed[zid])):
			codex.append("deco:" + str(placed[zid]))
	s["codex"] = codex  # in the order things were discovered

	# an island counts as restored (and paid out) only if every plot on it is grown
	var restored: Array = []
	for zid in _clean_list(s.get("restored"), _zone_ids):
		if zones.has(zid) and zone_restored(str(zid)):
			restored.append(zid)
	s["restored"] = restored

	var counts := {}
	var raw_counts: Dictionary = s["counts"] if typeof(s.get("counts")) == TYPE_DICTIONARY else {}
	for key in ["fed", "collected", "picked", "grown", "mixes", "failed_mixes", "hatched"]:
		counts[key] = maxi(0, int(_num(raw_counts.get(key), 0.0)))
	s["counts"] = counts
	settle()


func _claim_ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for m in milestones():
		out.append(str(m["id"]))
	out.append("quest:" + str(db["quest"]["id"]))
	return out


func _hatchable(type: String) -> bool:
	for r in db["recipes"]:
		if str(r["makes"]) == type:
			return true
	return false


static func _has_type(list: Array, type: String) -> bool:
	for c in list:
		if str(c["type"]) == type:
			return true
	return false


## The entries of `raw` that are in `allowed`, once each, in their saved order.
static func _clean_list(raw: Variant, allowed: PackedStringArray) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for v in raw:
		if typeof(v) == TYPE_STRING and allowed.has(v) and not out.has(v):
			out.append(v)
	return out


static func _in_order(list: Array, order: PackedStringArray) -> Array:
	var out: Array = []
	for id in order:
		if list.has(id):
			out.append(id)
	return out


static func _num(v: Variant, fallback: float) -> float:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
		return float(v)
	return fallback


# ---- helpers -------------------------------------------------------------------------------
func _no(why: String, text: String) -> Dictionary:
	return {"ok": false, "why": why, "text": text}


func _pay(cost: Dictionary) -> void:
	for r in cost:
		s["res"][str(r)] = maxi(0, amount(str(r)) - int(cost[r]))


func _add_cloud(type: String, pad_id: String) -> int:
	var id := int(s["next_id"])
	s["next_id"] = id + 1
	(s["clouds"] as Array).append({"id": id, "type": type, "pad": pad_id, "fed": 0.0, "puffs": 0.0})
	return id


## Where a cloud that wakes on an island settles: its star perch, else a free pad on that island.
func _home_pad(type: String, zone_id: String, spots: PackedStringArray) -> String:
	if bool(type_def(type).get("star", false)):
		for pid in spots:
			if str(_pads[pid]["element"]) == "star":
				return pid
	for pid in spots:
		if str(_pads[pid]["zone"]) == zone_id:
			return pid
	return spots[0]


## "45 s", "2 min 05 s", "3 h 10 min"
static func time_text(seconds: float) -> String:
	var sec := int(ceil(maxf(0.0, seconds)))
	if sec < 60:
		return "%d s" % sec
	if sec < 3600:
		return "%d min %02d s" % [sec / 60, sec % 60]
	return "%d h %02d min" % [sec / 3600, (sec % 3600) / 60]
