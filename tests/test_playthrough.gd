extends TestCase
## Whole-game checks: the reference rancher finishes everything, time behaves
## the same at any frame rate, a save survives being closed anywhere, random
## input never breaks the ranch, and broken save data is repaired.

const T0 := RanchFixtures.T0


func test_the_reference_rancher_finishes_the_whole_game() -> void:
	var r := RanchFixtures.fresh()
	var pilot := RanchPilot.new(r)
	var goals: PackedStringArray = []
	var now := T0
	r.advance(now)
	var seconds := 0
	while seconds < 90 * 60 and not r.complete():
		seconds += 1
		now += 1.0
		r.advance(now)
		for k in 24:  # one decision round, noting what the goal line says before each action
			var goal := str(r.goal()["id"])
			if not goals.has(goal):
				goals.append(goal)
			var action := pilot.next_action()
			if action.is_empty() or not bool(pilot.perform(action).get("ok", false)):
				break
		if seconds % 30 == 0:
			var problem := RanchFixtures.broken(r)
			if not problem.is_empty():
				fail("after %d s of play: %s" % [seconds, problem])
				return
	ok(r.complete(), "everything is done after %.1f minutes of play (goals: %s)" % [float(seconds) / 60.0, ", ".join(goals)])
	eq(r.codex_count(), 12, "the codex is full")
	eq(r.zones_restored(), 3, "all three islands are restored")
	eq(r.count_of("aurora"), 1, "Aurora is awake")
	ok(r.count_of("rainbow") >= 1 and r.count_of("slush") >= 1, "both hybrids were hatched")
	eq((r.s["claimed"] as Array).size(), 6, "five milestones and the bridge were claimed, once each")
	eq(str(r.s["title"]), "Sky Keeper", "the last milestone gives its title")
	eq(str(r.goal()["id"]), "done", "the goal line says there is nothing left to do")
	gt(float(seconds), 8.0 * 60.0, "even played flawlessly it is more than a few minutes (%.1f min)" % (float(seconds) / 60.0))
	lt(float(seconds), 30.0 * 60.0, "and never a grind (%.1f min)" % (float(seconds) / 60.0))
	for must in ["feed", "collect", "grow", "hatch", "bridge", "decorate", "done"]:
		ok(goals.has(must), "the goal line showed '%s' on the way" % must)
	for kind in ["feed", "collect", "pick", "grow", "mix", "hatch", "claim", "bridge", "deco"]:
		gt(float(int(pilot.tally.get(kind, 0))), 0.0, "the rancher used '%s' (%d times)" % [kind, int(pilot.tally.get(kind, 0))])
	eq(RanchFixtures.broken(r), "", "the finished ranch is sound")


func test_the_same_play_gives_the_same_ranch() -> void:
	var a := RanchFixtures.fresh()
	var b := RanchFixtures.fresh()
	var end_a := RanchFixtures.play(a, RanchPilot.new(a), T0, 15 * 60)
	var end_b := RanchFixtures.play(b, RanchPilot.new(b), T0, 15 * 60)
	eq(end_a, end_b, "two identical play-throughs take the same time")
	eq(RanchFixtures.snap(a), RanchFixtures.snap(b), "and end in exactly the same ranch: nothing is left to chance")


func test_a_relaxed_player_finishes_too() -> void:
	var r := RanchFixtures.fresh()
	var end := RanchFixtures.play(r, RanchPilot.new(r), T0, 3 * 3600, 20)
	ok(r.complete(), "looking in only every twenty seconds still finishes the game (%.0f minutes)" % ((end - T0) / 60.0))
	eq(RanchFixtures.broken(r), "", "sound")


func test_the_ranch_is_never_stuck_without_berries() -> void:
	var r := RanchFixtures.fresh()
	r.advance(T0)
	# the worst start: every berry wasted on clouds whose weather the first plot does not need
	r.s["res"]["berry"] = 0
	ok(r.is_grown("meadow:bush"), "the wild berry bush is there from the first day")
	eq(str(r.grow("meadow:bush")["why"]), "grown", "it cannot be bought")
	eq(r.berries_on("meadow:bush"), 0, "it starts bare")
	r.advance(T0 + 60.0)
	eq(r.berries_on("meadow:bush"), 1, "and grows a berry a minute")
	r.advance(T0 + 3600.0)
	eq(r.berries_on("meadow:bush"), 3, "three at most")
	var again := RanchFixtures.fresh()
	again.s["res"]["berry"] = 0
	var pilot := RanchPilot.new(again)
	var end := RanchFixtures.play(again, pilot, T0, 4 * 60)
	ok(again.is_grown("meadow:clover"), "with no berries at all the first plot is grown within four minutes (%.0f s)" % (end - T0))
	var done := RanchFixtures.play(again, pilot, end, 2 * 3600)
	ok(again.complete(), "and the game can still be finished (%.0f minutes)" % ((done - T0) / 60.0))


func test_a_visit_now_and_then_is_enough() -> void:
	# an idle player: one minute of play, then away for three hours, over and over
	var r := RanchFixtures.fresh()
	var pilot := RanchPilot.new(r)
	var now := T0
	var visits := 0
	while visits < 60 and not r.complete():
		visits += 1
		now = RanchFixtures.play(r, pilot, now, 60)
		now += 3.0 * 3600.0
	ok(r.complete(), "one-minute visits every three hours finish the game (%d visits)" % visits)
	eq(RanchFixtures.broken(r), "", "sound")


func test_time_counts_the_same_at_any_frame_rate() -> void:
	var results: Array[String] = []
	for step in [1.0 / 60.0, 1.0 / 30.0, 0.25, 1.0, 90.0]:
		var r := RanchFixtures.rich()
		r.advance(T0)
		r.s["counts"]["mixes"] = 1
		r.grow("meadow:clover")
		r.feed(RanchFixtures.of(r, "drizzle"))
		r.feed(RanchFixtures.of(r, "sunny"))
		r.feed(RanchFixtures.of(r, "sunny"))
		r.mix(RanchFixtures.of(r, "drizzle"), RanchFixtures.of(r, "sunny"))
		var now := T0
		var ready_at := -1.0
		var egg_time := float(GameData.cloud("rainbow")["hatch_seconds"])
		while now < T0 + 90.0 - 0.0000001:
			now = minf(now + float(step), T0 + 90.0)
			r.advance(now)
			if ready_at < 0.0 and r.egg_ready():
				ready_at = now - T0
		var drizzle := r.cloud(RanchFixtures.of(r, "drizzle"))
		var sunny := r.cloud(RanchFixtures.of(r, "sunny"))
		near(float(drizzle["puffs"]), 1.0 + 12.0 + 60.0 * 6.0 / 3600.0, 0.001, "step %.4f s: one meal then a minute hungry" % float(step))
		near(float(sunny["puffs"]), 2.0 + 24.0 + 30.0 * 6.0 / 3600.0, 0.001, "step %.4f s: two meals then half a minute hungry" % float(step))
		near(float(r.s["berries"]["meadow:clover"]), minf(5.0, 1.0 + 90.0 * 3.0 / 60.0), 0.001, "step %.4f s: the plot's berries (it holds five)" % float(step))
		near(float(r.s["berries"]["meadow:bush"]), 1.5, 0.001, "step %.4f s: the wild bush's berries" % float(step))
		ok(r.egg_ready(), "step %.4f s: the %d second egg is ready after ninety seconds" % [float(step), int(egg_time)])
		if float(step) <= 1.0:
			near(ready_at, egg_time, float(step) + 0.001, "step %.4f s: it became ready on time" % float(step))
		results.append("%d|%d|%d" % [r.puffs_ready(RanchFixtures.of(r, "drizzle")), r.puffs_ready(RanchFixtures.of(r, "sunny")), r.berries_on("meadow:clover")])
	for k in results.size():
		eq(results[k], results[0], "30 fps, 60 fps and one long step all give the same whole numbers")


func test_a_save_closed_at_any_moment_reopens_the_same_ranch() -> void:
	var r := RanchFixtures.fresh()
	var pilot := RanchPilot.new(r)
	var now := T0
	var checks := 0
	for minute in 14:
		now = RanchFixtures.play(r, pilot, now, 60)
		# write it out as the save file would be, read it back and repair it
		var text := JSON.stringify(r.s)
		var parsed: Dictionary = JSON.parse_string(text)
		var reopened := Ranch.new(r.db, parsed)
		eq(RanchFixtures.snap(reopened), RanchFixtures.snap(Ranch.new(r.db, JSON.parse_string(text))), "minute %d: loading is repeatable" % (minute + 1))
		ok(RanchFixtures.alike(JSON.parse_string(RanchFixtures.snap(reopened)), JSON.parse_string(RanchFixtures.snap(r))), "minute %d: the reopened ranch is the ranch that was saved" % (minute + 1))
		eq(RanchFixtures.broken(reopened), "", "minute %d: and it is sound" % (minute + 1))
		r = reopened  # carry on playing from the reloaded save, as a player would
		pilot = RanchPilot.new(r)
		checks += 1
	eq(checks, 14, "fourteen save and reload cycles in the middle of a game")
	gt(float(r.codex_count()), 6.0, "and the game moved on in between (codex %d)" % r.codex_count())


func test_repair_leaves_a_sound_ranch_alone() -> void:
	var r := RanchFixtures.fresh()
	RanchFixtures.play(r, RanchPilot.new(r), T0, 9 * 60)
	var before := RanchFixtures.snap(r)
	var drizzle := r.cloud(RanchFixtures.of(r, "drizzle"))
	r.events.clear()
	r.repair()
	r.repair()
	eq(RanchFixtures.snap(r), before, "repairing a sound ranch changes nothing, however often (the save does it on every write)")
	ok(is_same(drizzle, r.cloud(RanchFixtures.of(r, "drizzle"))), "and each cloud stays the very same object")
	eq(r.events.size(), 0, "and nothing 'happens' because of it")


func test_broken_save_data_is_repaired() -> void:
	var db := GameData.db()
	# nothing but rubbish
	for junk in [{}, {"res": "lots", "clouds": 7, "egg": [1, 2], "zones": "all", "codex": {"a": 1}, "counts": [], "clock": "now", "next_id": -5, "berries": [], "placed": 3, "claimed": null, "restored": 1.5, "decos": "x", "grown": {}, "started": "yes"}]:
		var r := Ranch.new(db, (junk as Dictionary).duplicate(true))
		eq(RanchFixtures.broken(r), "", "rubbish becomes a sound ranch")
		eq(r.clouds().size(), 3, "with its three starters")
		ok(r.zone_unlocked("meadow"), "and its home island")
	# a ranch with every kind of damage at once
	var state := {
		"started": true, "clock": -50.0,
		"res": {"berry": -4, "rain": 12.7, "sun": "many", "snow": 1e99, "gold": 5},
		"clouds": [
			{"id": 1, "type": "drizzle", "pad": "meadow:b", "fed": 9999.0, "puffs": -3.0},   # on a sun pad
			{"id": 1, "type": "sunny", "pad": "meadow:b", "fed": 5.0, "puffs": 4.0},        # the same id
			{"id": 3, "type": "dragon", "pad": "meadow:c"},                                  # not a cloud
			{"id": 4, "type": "rainbow", "pad": "sunset:a", "fed": 0.0, "puffs": 99.0},      # too many puffs
			{"id": 5, "type": "aurora", "pad": "meadow:a"}, {"id": 6, "type": "aurora", "pad": "meadow:d"},  # two of a unique cloud
			"cloud", 12,
		],
		"next_id": 2,
		"grown": ["meadow:clover", "meadow:clover", "sunset:peach", "nowhere"],
		"berries": {"meadow:clover": 400.0, "sunset:peach": 3.0, "meadow:sunflower": 2.0},
		"egg": {"type": "aurora", "left": 5.0, "total": 60.0},
		"zones": ["peak", "peak", "moon"],
		"decos": ["pinwheel", "pinwheel", "gnome"],
		"placed": {"meadow": "pinwheel", "peak": "pinwheel", "sunset": "lantern"},
		"codex": ["cloud:rainbow", "cloud:rainbow", "junk"],
		"claimed": ["m6", "m6", "m10", "quest:bridge", "quest:tunnel"],
		"restored": ["meadow", "peak"],
		"counts": {"fed": -1, "hatched": 2.0, "mixes": "three"},
	}
	var r := Ranch.new(db, state)
	eq(RanchFixtures.broken(r), "", "a badly damaged ranch is sound after repair")
	eq(r.amount("berry"), 0, "negative berries become zero")
	eq(r.amount("rain"), 12, "fractions are dropped")
	eq(r.amount("sun"), 0, "text is not a number")
	no((r.s["res"] as Dictionary).has("gold"), "unknown resources are dropped")
	eq(r.count_of("dragon"), 0, "an unknown cloud type is dropped")
	eq(r.count_of("aurora"), 1, "a unique cloud is kept once")
	ge(float(r.count_of("drizzle")), 1.0, "Drizzle is kept")
	eq(r.count_of("flurry"), 1, "the missing starter is back")
	eq(r.s["zones"], ["meadow", "sunset", "peak"], "claimed rewards keep what they opened; unknown islands are dropped")
	ok(r.is_roaming(RanchFixtures.of(r, "drizzle")), "a cloud on a pad that does not suit it roams instead (it is not lost)")
	eq(str(r.cloud(RanchFixtures.of(r, "sunny"))["pad"]), "meadow:b", "the cloud that does suit the pad keeps it")
	eq(str(r.cloud(RanchFixtures.of(r, "rainbow"))["pad"]), "sunset:a", "a cloud keeps its pad on an island that a claimed reward opened")
	eq((r.s["grown"] as Array).count("meadow:clover"), 1, "a plot is grown once")
	le(float(r.s["berries"]["meadow:clover"]), 5.0, "and holds no more berries than it can")
	no((r.s["berries"] as Dictionary).has("meadow:sunflower"), "a plot that is not grown has no berries")
	no(r.has_egg(), "an egg of a cloud that does not hatch from eggs is dropped")
	eq(r.s["decos"], ["pinwheel"], "decorations are unlocked once; unknown ones are dropped")
	eq(r.s["placed"], {"meadow": "pinwheel"}, "a decoration stands in one place; one that is not unlocked is taken away")
	eq((r.s["claimed"] as Array), ["m6", "m10", "quest:bridge"], "claims are kept once each; unknown ones are dropped")
	eq(r.s["restored"], [], "an island with plots still to grow is not 'restored'")
	ge(float(r.s["clock"]), 0.0, "the clock is not negative")
	gt(float(int(r.s["next_id"])), 6.0, "new clouds will get fresh ids")
	eq(int(r.s["counts"]["fed"]), 0, "counters are not negative")
	# and it can be played on from there
	RanchFixtures.play(r, RanchPilot.new(r), T0, 3 * 3600)
	ok(r.complete(), "the repaired ranch can be played to the end")


func test_random_play_never_breaks_the_ranch() -> void:
	var actions := 0
	for seed_value in [1, 2, 3, 4, 5, 6]:
		var r := RanchFixtures.fresh()
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var now := T0
		r.advance(now)
		var plots: Array = r._plots.keys()
		var pads: Array = r._pads.keys()
		var decos: Array = ["pinwheel", "lantern", "well", "", "gnome"]
		var zones: Array = ["meadow", "sunset", "peak", "moon"]
		for i in 6000:
			var roll := rng.randf()
			if roll < 0.25:
				now += rng.randf_range(0.0, 20.0)
			elif roll < 0.27:
				now += rng.randf_range(600.0, 20000.0)   # away for a while
			elif roll < 0.28:
				now -= rng.randf_range(0.0, 5000.0)      # someone set the clock back
			r.advance(now)
			var ids: Array = r.clouds().map(func(c: Dictionary) -> int: return int(c["id"]))
			ids.append(9999)
			var id: int = ids[rng.randi() % ids.size()]
			var other: int = ids[rng.randi() % ids.size()]
			var claimed_before := (r.s["claimed"] as Array).size()
			var cloud_count := r.clouds().size()
			match rng.randi() % 12:
				0, 1:
					r.feed(id)
				2, 3:
					r.collect(id)
				4:
					r.pick(str(plots[rng.randi() % plots.size()]))
				5:
					r.grow(str(plots[rng.randi() % plots.size()]))
				6:
					r.move(id, str(pads[rng.randi() % pads.size()]))
				7:
					r.mix(id, other)
				8:
					r.hatch()
					r.hatch()  # twice in one frame
				9:
					var ms: Array = r.milestones()
					r.claim(str(ms[rng.randi() % ms.size()]["id"]))
					r.claim(str(ms[rng.randi() % ms.size()]["id"]))
				10:
					r.build_bridge()
					r.build_bridge()
				11:
					r.place_deco(str(zones[rng.randi() % zones.size()]), str(decos[rng.randi() % decos.size()]))
			actions += 1
			ge(float(r.clouds().size()), float(cloud_count), "a cloud never disappears")
			le(float((r.s["claimed"] as Array).size()), float(claimed_before) + 2.0, "at most one claim per call")
			if i % 20 == 0 or i > 5990:
				var problem := RanchFixtures.broken(r)
				if not problem.is_empty():
					fail("seed %d, step %d: %s" % [seed_value, i, problem])
					return
			r.events.clear()
		# whatever happened, the ranch can still be finished
		RanchFixtures.play(r, RanchPilot.new(r), now, 4 * 3600)
		ok(r.complete(), "seed %d: after 6000 random actions the game can still be finished" % seed_value)
		le(float(r.count_of("aurora")), 1.0, "seed %d: there is one Aurora at most" % seed_value)
	eq(actions, 36000, "36,000 random actions in all")
