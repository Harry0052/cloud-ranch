extends SceneTree
## Balance report: the reference rancher plays the whole game in several
## styles, and the report says how long each takes and whether anything ever
## got stuck. Written to docs/ranch_report.txt; exit status is non-zero if a
## style does not finish or a ranch is ever unsound.
##   godot --headless --path . --script res://tools/ranch_report.gd

const T0 := 1900000000.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	GameData.load_all()
	var t0 := Time.get_ticks_msec()
	var problems: PackedStringArray = []
	var lines: PackedStringArray = []
	lines.append("Cloud Ranch balance report. The reference rancher (scripts/game/ranch_pilot.gd) plays a new ranch to the")
	lines.append("end using only the actions a player has. 'Play time' is time with the app open; times are game time.")
	lines.append("")

	# 1. playing straight through, at three speeds of attention
	for style in [["flawless (acts every second)", 1], ["attentive (acts every 5 s)", 5], ["relaxed (acts every 20 s)", 20]]:
		var r := Ranch.new(GameData.db(), (Progress.DEFAULTS["ranch"] as Dictionary).duplicate(true))
		var pilot := RanchPilot.new(r)
		var now := T0
		r.advance(now)
		var seconds := 0
		var marks := {}
		var every := int(style[1])
		while seconds < 6 * 3600 and not r.complete():
			seconds += 1
			now += 1.0
			r.advance(now)
			if seconds % every == 0:
				pilot.act()
			_mark(marks, r, seconds)
			if seconds % 60 == 0 and not _sound(r).is_empty():
				problems.append("%s: %s after %d s" % [str(style[0]), _sound(r), seconds])
				break
		if not r.complete():
			problems.append("%s: not finished after %d minutes" % [str(style[0]), seconds / 60])
		lines.append("STRAIGHT THROUGH, %s: finished in %s. First plot %s, first hatch %s, bridge %s, Frost Peak %s, Aurora %s. %d meals, %d puffs collected, %d berries picked, %d eggs hatched."
			% [str(style[0]), _mmss(seconds), _mmss(int(marks.get("plot", 0))), _mmss(int(marks.get("hatch", 0))), _mmss(int(marks.get("bridge", 0))), _mmss(int(marks.get("peak", 0))), _mmss(int(marks.get("aurora", 0))),
				int(r.s["counts"]["fed"]), int(r.s["counts"]["collected"]), int(r.s["counts"]["picked"]), int(r.s["counts"]["hatched"])])

	# 2. short visits with long breaks (time away is capped at four hours)
	for visit in [[60, 3 * 3600, "one minute every three hours"], [120, 8 * 3600, "two minutes every eight hours"], [30, 30 * 60, "thirty seconds every half hour"]]:
		var r := Ranch.new(GameData.db(), (Progress.DEFAULTS["ranch"] as Dictionary).duplicate(true))
		var pilot := RanchPilot.new(r)
		var now := T0
		var visits := 0
		var played := 0
		while visits < 400 and not r.complete():
			visits += 1
			r.advance(now)
			for i in int(visit[0]):
				now += 1.0
				played += 1
				r.advance(now)
				pilot.act()
				if r.complete():
					break
			now += float(int(visit[1]))
		if not r.complete():
			problems.append("visits of %s: not finished after %d visits" % [str(visit[2]), visits])
		if not _sound(r).is_empty():
			problems.append("visits of %s: %s" % [str(visit[2]), _sound(r)])
		lines.append("SHORT VISITS, %s: finished on visit %d, after %s of play spread over %.1f days."
			% [str(visit[2]), visits, _mmss(played), float(visits - 1) * (float(int(visit[1])) + float(int(visit[0]))) / 86400.0])

	# 3. the worst start: no berries at all
	var poor := Ranch.new(GameData.db(), (Progress.DEFAULTS["ranch"] as Dictionary).duplicate(true))
	poor.s["res"]["berry"] = 0
	var poor_pilot := RanchPilot.new(poor)
	var poor_now := T0
	poor.advance(poor_now)
	var waited := 0
	while waited < 3600 and not poor.is_grown("meadow:clover"):
		waited += 1
		poor_now += 1.0
		poor.advance(poor_now)
		poor_pilot.act()
	if not poor.is_grown("meadow:clover"):
		problems.append("no berries: the first plot was not grown within an hour")
	lines.append("NO BERRIES: starting with none (every berry wasted), the first plot is grown after %s thanks to the wild berry bush." % _mmss(waited))

	# 4. what everything costs
	var need := {"rain": 0, "sun": 0, "snow": 0}
	for zone in GameData.db()["zones"]:
		for plot in zone["plots"]:
			for res in plot["cost"]:
				need[str(res)] = int(need[str(res)]) + int(plot["cost"][res])
	for res in GameData.db()["quest"]["pay"]:
		need[str(res)] = int(need[str(res)]) + int(GameData.db()["quest"]["pay"][res])
	lines.append("WEATHER NEEDED IN ALL: %d rain, %d sunshine, %d snow (plots and the bridge). One meal gives 13 puffs; a hungry cloud makes 6 an hour."
		% [int(need["rain"]), int(need["sun"]), int(need["snow"])])
	lines.append("")
	lines.append("RESULT: %s" % ("every style finished and every ranch stayed sound" if problems.is_empty() else "PROBLEMS: " + "; ".join(problems)))
	lines.append("report took %d s" % int((Time.get_ticks_msec() - t0) / 1000.0))
	for l in lines:
		print(l)
	var f := FileAccess.open("res://docs/ranch_report.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	quit(1 if not problems.is_empty() else 0)


## Notes the second at which each milestone of the game was first true.
func _mark(marks: Dictionary, r: Ranch, seconds: int) -> void:
	if not marks.has("plot") and r.is_grown("meadow:clover"):
		marks["plot"] = seconds
	if not marks.has("hatch") and int(r.s["counts"]["hatched"]) > 0:
		marks["hatch"] = seconds
	if not marks.has("bridge") and r.zone_unlocked("sunset"):
		marks["bridge"] = seconds
	if not marks.has("peak") and r.zone_unlocked("peak"):
		marks["peak"] = seconds
	if not marks.has("aurora") and r.count_of("aurora") > 0:
		marks["aurora"] = seconds


## "" if the ranch is sound, else the first thing wrong with it.
func _sound(r: Ranch) -> String:
	for res in Ranch.RESOURCES:
		if int(r.s["res"][res]) < 0:
			return "%s below zero" % res
	var pads := {}
	for c in r.clouds():
		var pid := str(c["pad"])
		if pid.is_empty():
			continue
		if pads.has(pid) or not r.fits(str(c["type"]), pid):
			return "pad %s is wrong" % pid
		pads[pid] = true
	var codex: Array = r.s["codex"]
	for i in codex.size():
		if codex.find(codex[i]) != i:
			return "codex entry %s twice" % str(codex[i])
	return ""


func _mmss(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]
