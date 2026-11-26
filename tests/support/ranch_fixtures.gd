class_name RanchFixtures
extends RefCounted
## Shared set-ups for the ranch tests.

const T0 := 1900000000.0


## A ranch on its very first day.
static func fresh() -> Ranch:
	var state: Dictionary = (Progress.DEFAULTS["ranch"] as Dictionary).duplicate(true)
	return Ranch.new(GameData.db(), state)


## A first-day ranch with plenty of berries and weather.
static func rich(amount: int = 500) -> Ranch:
	var r := fresh()
	for res in Ranch.RESOURCES:
		r.s["res"][res] = amount
	return r


## Every island open and one cloud of each of the six types on a pad that suits it.
static func full_house() -> Ranch:
	var state: Dictionary = (Progress.DEFAULTS["ranch"] as Dictionary).duplicate(true)
	state["started"] = true
	state["zones"] = ["meadow", "sunset", "peak"]
	state["res"] = {"berry": 100, "rain": 100, "sun": 100, "snow": 100}
	state["clouds"] = [
		{"id": 1, "type": "drizzle", "pad": "meadow:a", "fed": 0.0, "puffs": 0.0},
		{"id": 2, "type": "sunny", "pad": "meadow:b", "fed": 0.0, "puffs": 0.0},
		{"id": 3, "type": "flurry", "pad": "meadow:c", "fed": 0.0, "puffs": 0.0},
		{"id": 4, "type": "rainbow", "pad": "sunset:a", "fed": 0.0, "puffs": 0.0},
		{"id": 5, "type": "slush", "pad": "peak:a", "fed": 0.0, "puffs": 0.0},
		{"id": 6, "type": "aurora", "pad": "peak:star", "fed": 0.0, "puffs": 0.0},
	]
	state["next_id"] = 7
	return Ranch.new(GameData.db(), state)


## A ranch built on a deep copy of another one's state.
static func clone(r: Ranch) -> Ranch:
	return Ranch.new(r.db, (r.s as Dictionary).duplicate(true))


## The id of the first cloud of a type (0 if there is none).
static func of(r: Ranch, type: String) -> int:
	for c in r.clouds():
		if str(c["type"]) == type:
			return int(c["id"])
	return 0


## The saved state as text, for "nothing changed" comparisons.
static func snap(r: Ranch) -> String:
	return JSON.stringify(r.s, "", true)


## Lets the reference rancher play for `seconds` from `from`, one decision round a second
## (or every `every` seconds). Stops early when the ranch is complete. Returns the time it ended.
static func play(r: Ranch, pilot: RanchPilot, from: float, seconds: int, every: int = 1) -> float:
	var now := from
	r.advance(now)
	for i in seconds:
		now += 1.0
		r.advance(now)
		if i % every == 0:
			pilot.act()
		if r.complete():
			break
	return now


## Are two saved values the same, allowing for the last digits a save file drops from fractions?
static func alike(a: Variant, b: Variant, eps: float = 0.000001) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return absf(float(a) - float(b)) <= eps * maxf(1.0, absf(float(a)))
	if typeof(a) != typeof(b):
		return false
	if typeof(a) == TYPE_DICTIONARY:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for key in a:
			if not (b as Dictionary).has(key) or not alike(a[key], b[key], eps):
				return false
		return true
	if typeof(a) == TYPE_ARRAY:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not alike(a[i], b[i], eps):
				return false
		return true
	return a == b


## What must be true of a ranch whatever was done to it. Returns the first problem, or "".
static func broken(r: Ranch) -> String:
	for res in Ranch.RESOURCES:
		if typeof(r.s["res"][res]) != TYPE_INT or int(r.s["res"][res]) < 0:
			return "resource %s is %s" % [res, str(r.s["res"][res])]
	var pads := {}
	var ids := {}
	var cap := float(r.tuning()["puffs"]["cap"])
	for c in r.clouds():
		var pid := str(c["pad"])
		if ids.has(int(c["id"])):
			return "two clouds with id %d" % int(c["id"])
		ids[int(c["id"])] = true
		if not pid.is_empty():  # a cloud with no pad is roaming, which is fine
			if pads.has(pid):
				return "two clouds on pad %s" % pid
			pads[pid] = true
			if not r.fits(str(c["type"]), pid):
				return "%s on pad %s, which does not suit it" % [str(c["type"]), pid]
			if not r.zone_unlocked(str(r.pad(pid)["zone"])):
				return "a cloud on a locked island (%s)" % pid
		if float(c["puffs"]) < 0.0 or float(c["puffs"]) > cap + 0.0001:
			return "cloud %d holds %.3f puffs" % [int(c["id"]), float(c["puffs"])]
		if float(c["fed"]) < 0.0 or float(c["fed"]) > float(r.tuning()["feed"]["max_seconds"]) + 0.0001:
			return "cloud %d is fed for %.3f s" % [int(c["id"]), float(c["fed"])]
	for starter in ["drizzle", "sunny", "flurry"]:
		if r.count_of(starter) < 1:
			return "the starter %s is gone" % starter
	var codex: Array = r.s["codex"]
	for i in codex.size():
		if codex.find(codex[i]) != i:
			return "codex entry %s is listed twice" % str(codex[i])
		if not r.codex_ids().has(str(codex[i])):
			return "unknown codex entry %s" % str(codex[i])
	for list_name in ["claimed", "restored", "zones", "decos", "grown"]:
		var list: Array = r.s[list_name]
		for i in list.size():
			if list.find(list[i]) != i:
				return "%s lists %s twice" % [list_name, str(list[i])]
	for plot_id in r.s["berries"]:
		var n := float(r.s["berries"][plot_id])
		if n < 0.0 or n > r.berry_cap(str(plot_id)) + 0.0001 or not r.is_grown(str(plot_id)):
			return "plot %s holds %.3f berries" % [str(plot_id), n]
	if r.has_egg():
		var e: Dictionary = r.egg()
		if float(e["left"]) < 0.0 or float(e["left"]) > float(e["total"]) + 0.0001:
			return "the egg has %.3f of %.3f s left" % [float(e["left"]), float(e["total"])]
	var seen_decos := {}
	for zid in r.s["placed"]:
		var deco := str(r.s["placed"][zid])
		if seen_decos.has(deco) or not r.deco_unlocked(deco):
			return "decoration %s is placed twice or is not unlocked" % deco
		seen_decos[deco] = true
	return ""
