class_name RanchPilot
extends RefCounted
## Reference rancher. It plays the whole game using only the actions a player
## has (feed, collect, pick, grow, mix, hatch, claim, build, decorate), so a
## pilot that finishes proves that every island, cloud and codex entry can be
## reached and that the ranch never gets stuck. Used by the tests, the balance
## report and the play-test bot (which turns its decisions into real touches).

var ranch: Ranch
## How many actions of each kind it has taken.
var tally: Dictionary = {}
## Feed even when nothing needs the weather (keeps a demo ranch lively).
var always_feed: bool = false


func _init(p_ranch: Ranch) -> void:
	ranch = p_ranch


## The most useful thing to do right now, or {} if there is nothing to do but wait.
##   {"do": "hatch"} {"do": "claim", "id"} {"do": "bridge"} {"do": "deco", "zone", "deco"}
##   {"do": "grow", "plot"} {"do": "mix", "a", "b"} {"do": "collect", "id"} {"do": "pick", "plot"} {"do": "feed", "id"}
##   {"do": "move", "id", "pad"}
func next_action() -> Dictionary:
	if ranch.egg_ready():
		return {"do": "hatch"}
	for c in ranch.roaming():
		var spots := ranch.free_pads_for(str(c["type"]))
		if not spots.is_empty():
			return {"do": "move", "id": int(c["id"]), "pad": spots[0]}
	for m in ranch.milestones():
		if ranch.milestone_reached(str(m["id"])) and not ranch.claimed(str(m["id"])):
			return {"do": "claim", "id": str(m["id"])}
	if bool(ranch.quest_status()["ready"]):
		return {"do": "bridge"}
	var deco := _deco_to_place()
	if not deco.is_empty():
		return deco
	for c in ranch.clouds():
		if ranch.puffs_ready(int(c["id"])) >= 1:
			return {"do": "collect", "id": int(c["id"])}
	for zid in ranch.zone_ids():
		if not ranch.zone_unlocked(zid):
			continue
		for p in ranch.plots_in(zid):
			var plot_id := str(p["id"])
			if ranch.is_grown(plot_id) and ranch.berries_on(plot_id) >= 1:
				return {"do": "pick", "plot": plot_id}
	for zid in ranch.zone_ids():
		if not ranch.zone_unlocked(zid):
			continue
		for p in ranch.plots_in(zid):
			var plot_id := str(p["id"])
			if not ranch.is_grown(plot_id) and ranch.missing(p["cost"]).is_empty():
				return {"do": "grow", "plot": plot_id}
	var pair := _mix_to_try()
	if not pair.is_empty():
		return pair
	return _feed_choice()


## Does `action` through the rules. Returns the rules' answer.
func perform(action: Dictionary) -> Dictionary:
	var kind := str(action.get("do", ""))
	var result := {"ok": false}
	match kind:
		"hatch":
			result = ranch.hatch()
		"claim":
			result = ranch.claim(str(action["id"]))
		"bridge":
			result = ranch.build_bridge()
		"deco":
			result = ranch.place_deco(str(action["zone"]), str(action["deco"]))
		"grow":
			result = ranch.grow(str(action["plot"]))
		"mix":
			result = ranch.mix(int(action["a"]), int(action["b"]))
		"collect":
			result = ranch.collect(int(action["id"]))
		"pick":
			result = ranch.pick(str(action["plot"]))
		"feed":
			result = ranch.feed(int(action["id"]))
		"move":
			result = ranch.move(int(action["id"]), str(action["pad"]))
	if bool(result.get("ok", false)):
		tally[kind] = int(tally.get(kind, 0)) + 1
	return result


## Everything worth doing this moment. Call about once a second, after ranch.advance(now).
func act(max_actions: int = 24) -> int:
	var done := 0
	while done < max_actions:
		var action := next_action()
		if action.is_empty() or not bool(perform(action).get("ok", false)):
			break
		done += 1
	return done


func _deco_to_place() -> Dictionary:
	for d in ranch.db["decos"]:
		var id := str(d["id"])
		if not ranch.deco_unlocked(id) or ranch.codex_has("deco:" + id):
			continue
		for zid in ranch.zone_ids():
			if ranch.zone_unlocked(zid) and ranch.deco_at(zid).is_empty():
				return {"do": "deco", "zone": zid, "deco": id}
		# every spot is taken: swap it in on the first island (the codex entry is what counts)
		return {"do": "deco", "zone": ranch.zone_ids()[0], "deco": id}
	return {}


## A recipe whose hatchling has somewhere to live, least-owned kind first.
func _mix_to_try() -> Dictionary:
	if ranch.has_egg():
		return {}
	var best := {}
	var best_owned := 1000000
	for r in ranch.db["recipes"]:
		var makes := str(r["makes"])
		var owned := ranch.count_of(makes)
		# a first one of each kind always; more only while a pad is waiting for them
		if owned >= best_owned or (owned > 0 and ranch.free_pads_for(makes).is_empty()):
			continue
		var a := _first_of(str(r["parents"][0]))
		var b := _first_of(str(r["parents"][1]))
		if a > 0 and b > 0 and bool(ranch.mix_preview(a, b)["ok"]):
			best = {"do": "mix", "a": a, "b": b}
			best_owned = owned
	return best


func _first_of(type: String) -> int:
	for c in ranch.clouds():
		if str(c["type"]) == type:
			return int(c["id"])
	return 0


## Weather still to be paid for everything that can be bought now: {element: amount short}.
func needs() -> Dictionary:
	var total := {}
	for zid in ranch.zone_ids():
		if not ranch.zone_unlocked(zid):
			continue
		for p in ranch.plots_in(zid):
			if not ranch.is_grown(str(p["id"])):
				_add(total, p["cost"])
	var q := ranch.quest_status()
	if not bool(q["done"]):
		_add(total, ranch.db["quest"]["pay"])
	return ranch.missing(total)


static func _add(total: Dictionary, cost: Dictionary) -> void:
	for r in cost:
		total[str(r)] = int(total.get(str(r), 0)) + int(cost[r])


## The hungry cloud whose weather is needed most.
func _feed_choice() -> Dictionary:
	if ranch.amount("berry") < int(ranch.tuning()["feed"]["cost"]):
		return {}
	var short := needs()
	var cap := float(ranch.tuning()["puffs"]["cap"])
	var best_id := 0
	var best_score := 0.0
	for c in ranch.clouds():
		if str(c["pad"]).is_empty() or float(c["fed"]) > 0.0 or float(c["puffs"]) > cap * 0.5:
			continue
		var score := 0.01 if always_feed else 0.0
		for e in ranch.type_def(str(c["type"]))["elements"]:
			score += float(int(short.get(str(e), 0)))
		if score > best_score:
			best_score = score
			best_id = int(c["id"])
	return {"do": "feed", "id": best_id} if best_id > 0 else {}
