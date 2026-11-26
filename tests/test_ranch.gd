extends TestCase
## The ranch rules: the six blueprint tests (T01-T06) and the everyday rules
## around them - feeding, collecting, pads, growing, the nest, rewards.

const T0 := RanchFixtures.T0
const TYPES: PackedStringArray = ["drizzle", "sunny", "flurry", "rainbow", "slush", "aurora"]


# ---- the first day ------------------------------------------------------------------
func test_a_new_ranch_starts_with_three_starters_and_five_berries() -> void:
	var r := RanchFixtures.fresh()
	eq(r.clouds().size(), 3, "three starter clouds")
	for starter in ["drizzle", "sunny", "flurry"]:
		eq(r.count_of(starter), 1, "one %s" % starter)
		var c := r.cloud(RanchFixtures.of(r, starter))
		ok(r.fits(starter, str(c["pad"])), "%s starts on a pad that suits it (%s)" % [starter, str(c["pad"])])
		eq(str(r.pad(str(c["pad"]))["zone"]), "meadow", "%s starts on the home island" % starter)
	eq(r.amount("berry"), int(GameData.tuning()["start"]["berry"]), "starting berries come from the tuning file")
	eq(r.amount("rain") + r.amount("sun") + r.amount("snow"), 0, "no weather yet")
	eq(r.s["zones"], ["meadow"], "only the home island is open")
	eq(r.codex_count(), 3, "the three starters are in the codex")
	no(r.has_egg(), "the nest is empty")
	eq(RanchFixtures.broken(r), "", "a new ranch is sound")
	eq(str(r.goal()["id"]), "feed", "the first goal is to feed a cloud")


func test_the_content_matches_the_blueprint_counts() -> void:
	var db := GameData.db()
	eq((db["clouds"] as Array).size(), 6, "six cloud types")
	eq((db["recipes"] as Array).size(), 2, "two breed recipes")
	eq((db["decos"] as Array).size(), 3, "three decorations")
	eq((db["zones"] as Array).size(), 3, "three island zones")
	eq((db["codex"] as Array).size(), 12, "a 12-entry codex")
	eq(float(db["tuning"]["away"]["cap_hours"]), 4.0, "time away is capped at four hours")
	var starters := 0
	for def in db["clouds"]:
		if bool(def.get("starter", false)):
			starters += 1
		ok(float(def.get("hatch_seconds", 0.0)) <= 4.0 * 3600.0, "%s hatches within the time-away cap" % str(def["id"]))
	eq(starters, 3, "three starters")
	var quest_zones := 0
	for z in db["zones"]:
		if str(z["unlock"]).begins_with("quest:"):
			quest_zones += 1
	eq(quest_zones, 1, "exactly one island is opened by a quest")
	# every codex entry points at real content
	for entry in db["codex"]:
		var info := GameData.codex_entry(str(entry["id"]))
		ok(not str(info["name"]).is_empty() and not str(info["blurb"]).is_empty() and not str(info["hint"]).is_empty(), "codex entry %s has a name, text and a hint" % str(entry["id"]))


# ---- feeding and collecting ----------------------------------------------------------
func test_feeding_makes_weather_and_collecting_banks_it() -> void:
	var r := RanchFixtures.fresh()
	var id := RanchFixtures.of(r, "drizzle")
	r.advance(T0)
	var fed := r.feed(id)
	ok(bool(fed["ok"]), "feeding works")
	eq(r.amount("berry"), 4, "one berry is used")
	eq(r.puffs_ready(id), 1, "a fed cloud gives one puff at once")
	ok(r.is_fed(id), "and is fed")
	r.advance(T0 + 10.0)
	eq(r.puffs_ready(id), 5, "0.4 puffs a second while fed: 1 + 4 after ten seconds")
	r.advance(T0 + 30.0)
	eq(r.puffs_ready(id), 13, "1 + 12 puffs from one berry")
	no(r.is_fed(id), "the meal lasts thirty seconds")
	var got := r.collect(id)
	ok(bool(got["ok"]), "collecting works")
	eq(got["gained"], {"rain": 13}, "Drizzle's puffs are rain")
	eq(r.amount("rain"), 13, "the rain is banked")
	eq(r.puffs_ready(id), 0, "and the cloud is empty")
	no(bool(r.collect(id)["ok"]), "an empty cloud has nothing to collect")
	eq(r.amount("rain"), 13, "collecting nothing changes nothing")
	ok(r.codex_has("weather:rain"), "the first rain goes into the codex")


func test_a_hungry_cloud_still_makes_a_little() -> void:
	var r := RanchFixtures.fresh()
	var id := RanchFixtures.of(r, "sunny")
	r.advance(T0)
	r.advance(T0 + 600.0)
	eq(r.puffs_ready(id), 1, "six puffs an hour unfed: one after ten minutes")
	r.advance(T0 + 3600.0)
	eq(r.puffs_ready(id), 6, "six after an hour")


func test_hybrids_give_one_of_each_weather_per_puff() -> void:
	var r := RanchFixtures.full_house()
	r.advance(T0)
	for pair in [["rainbow", {"rain": 13, "sun": 13}], ["slush", {"rain": 13, "snow": 13}], ["aurora", {"rain": 13, "sun": 13, "snow": 13}]]:
		var id := RanchFixtures.of(r, str(pair[0]))
		ok(bool(r.feed(id)["ok"]), "fed %s" % str(pair[0]))
	r.advance(T0 + 30.0)
	for pair in [["rainbow", {"rain": 13, "sun": 13}], ["slush", {"rain": 13, "snow": 13}], ["aurora", {"rain": 13, "sun": 13, "snow": 13}]]:
		var got := r.collect(RanchFixtures.of(r, str(pair[0])))
		eq(got["gained"], pair[1], "%s gives one of each of its weathers per puff" % str(pair[0]))


func test_a_cloud_holds_thirty_puffs_and_two_minutes_of_food() -> void:
	var r := RanchFixtures.rich()
	var id := RanchFixtures.of(r, "flurry")
	r.advance(T0)
	var meals := 0
	for i in 10:
		if bool(r.feed(id)["ok"]):
			meals += 1
	eq(meals, 4, "four meals (two minutes) can be banked")
	var refused := r.feed(id)
	eq(str(refused["why"]), "full", "then the cloud is full")
	ok(not str(refused["text"]).is_empty(), "and says so")
	eq(r.amount("berry"), 496, "a refused meal costs nothing")
	r.advance(T0 + 3600.0)
	eq(r.puffs_ready(id), 30, "a cloud never holds more than thirty puffs")
	var stuffed := r.feed(id)
	eq(str(stuffed["why"]), "storage_full", "a cloud holding all it can is not fed")
	eq(r.amount("berry"), 496, "and that costs nothing either")


func test_the_goal_line_leads_a_new_player_step_by_step() -> void:
	var r := RanchFixtures.fresh()
	var drizzle := RanchFixtures.of(r, "drizzle")
	r.advance(T0)
	eq(str(r.goal()["id"]), "feed", "first: feed a cloud")
	r.feed(drizzle)
	eq(str(r.goal()["id"]), "collect", "then: collect what it made")
	r.advance(T0 + 30.0)
	r.collect(drizzle)
	eq(str(r.goal()["id"]), "grow", "then: grow the first plot")
	ok(str(r.goal()["text"]).contains("Clover Patch") and str(r.goal()["text"]).contains("8 rain"), "and the line says which plot and what it costs: %s" % str(r.goal()["text"]))
	r.grow("meadow:clover")
	eq(str(r.goal()["id"]), "mix", "then: mix two clouds")
	r.mix(drizzle, RanchFixtures.of(r, "sunny"))
	eq(str(r.goal()["id"]), "wait_egg", "while the first egg warms: something to do meanwhile")
	r.advance(T0 + 60.0)
	eq(str(r.goal()["id"]), "hatch", "then: the egg is ready")
	r.hatch()
	eq(str(r.goal()["id"]), "restore:meadow", "then: restore the home island")
	for res in ["rain", "sun", "snow"]:
		r.s["res"][res] = 400
	r.discover("weather:sun")
	r.discover("weather:snow")
	eq(str(r.goal()["id"]), "claim", "a reward that is waiting comes first")
	r.claim("m6")
	r.grow("meadow:sunflower")
	r.grow("meadow:snowbell")
	eq(str(r.goal()["id"]), "bridge", "then: build the bridge")
	ok(str(r.goal()["text"]).contains("Rainbow Bridge"), "by name: %s" % str(r.goal()["text"]))
	r.build_bridge()
	eq(str(r.goal()["id"]), "restore:sunset", "then: restore the new island")
	r.s["res"]["rain"] = 2000
	r.s["res"]["sun"] = 2000
	r.s["res"]["snow"] = 2000
	r.grow("sunset:peach")
	r.grow("sunset:poppy")
	eq(str(r.goal()["id"]), "decorate", "then: place the decoration that was won")
	r.place_deco("meadow", "pinwheel")
	eq(str(r.goal()["id"]), "claim", "which earns the next reward")
	r.claim("m8")
	r.place_deco("sunset", "lantern")
	eq(str(r.goal()["id"]), "discover", "then: the mix that has not been tried")
	ok(str(r.goal()["text"]).contains("Rain + Snow"), "with a hint: %s" % str(r.goal()["text"]))
	ok(not str(r.goal()["text"]).is_empty(), "the goal line is never empty")


# ---- T03 ------------------------------------------------------------------------------
func test_t03_feeding_never_takes_berries_below_zero() -> void:
	var r := RanchFixtures.fresh()
	r.advance(T0)
	r.s["res"]["berry"] = 0
	var id := RanchFixtures.of(r, "drizzle")
	var before := RanchFixtures.snap(r)
	var refused := r.feed(id)
	no(bool(refused["ok"]), "no berries: the meal is refused")
	eq(str(refused["why"]), "no_berries", "with the reason")
	ok(str(refused["text"]).contains("berries"), "and words the player can act on")
	eq(RanchFixtures.snap(r), before, "a refused meal changes nothing at all")
	r.s["res"]["berry"] = 1
	ok(bool(r.feed(id)["ok"]), "the last berry can be fed")
	eq(r.amount("berry"), 0, "leaving exactly zero")
	no(bool(r.feed(RanchFixtures.of(r, "sunny"))["ok"]), "and the next meal is refused")
	eq(r.amount("berry"), 0, "still zero, never negative")
	# hammer it: random clouds, random times, far more meals than berries
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var now := T0
	for i in 4000:
		now += rng.randf_range(0.0, 40.0)
		r.advance(now)
		if rng.randf() < 0.05:
			r.s["res"]["berry"] = rng.randi_range(0, 3)
		var c: Dictionary = r.clouds()[rng.randi() % r.clouds().size()]
		var had := r.amount("berry")
		var res := r.feed(int(c["id"]))
		if bool(res["ok"]):
			eq(r.amount("berry"), had - 1, "a meal costs exactly one berry")
		else:
			eq(r.amount("berry"), had, "a refused meal costs nothing")
		if r.amount("berry") < 0:
			fail("berries went below zero at step %d" % i)
			return
		if rng.randf() < 0.3:
			r.collect(int(c["id"]))
	eq(RanchFixtures.broken(r), "", "the ranch is sound after 4000 random meals")


# ---- pads -----------------------------------------------------------------------------
func test_a_pad_takes_the_clouds_that_make_its_weather() -> void:
	var r := RanchFixtures.full_house()
	var want := {
		"drizzle": ["rain"], "sunny": ["sun"], "flurry": ["snow"],
		"rainbow": ["rain", "sun"], "slush": ["rain", "snow"], "aurora": ["rain", "sun", "snow", "star"],
	}
	for type in TYPES:
		for zid in r.zone_ids():
			for p in r.pads_in(zid):
				var element := str(p["element"])
				eq(r.fits(type, str(p["id"])), (want[type] as Array).has(element), "%s on a %s pad" % [type, element])


func test_moving_swapping_and_refusing() -> void:
	var r := RanchFixtures.fresh()
	var drizzle := RanchFixtures.of(r, "drizzle")
	var sunny := RanchFixtures.of(r, "sunny")
	eq(str(r.cloud(drizzle)["pad"]), "meadow:a", "Drizzle starts on the first rain pad")
	var moved := r.move(drizzle, "meadow:d")
	ok(bool(moved["ok"]) and bool(moved["moved"]), "Drizzle moves to the other rain pad")
	eq(str(r.cloud(drizzle)["pad"]), "meadow:d", "and is there")
	ok(r.cloud_at("meadow:a").is_empty(), "leaving the old pad free")
	var before := RanchFixtures.snap(r)
	var wrong := r.move(drizzle, "meadow:b")
	no(bool(wrong["ok"]), "a rain cloud cannot take the sun pad")
	eq(str(wrong["why"]), "wrong_pad", "wrong pad")
	ok(str(wrong["text"]).contains("Drizzle") and str(wrong["text"]).contains("rain"), "the refusal names the cloud and the pad it needs: %s" % str(wrong["text"]))
	eq(RanchFixtures.snap(r), before, "a refused move changes nothing")
	var same := r.move(drizzle, "meadow:d")
	ok(bool(same["ok"]) and not bool(same["moved"]), "dropping a cloud on its own pad is fine and does nothing")
	no(bool(r.move(drizzle, "sunset:b")["ok"]), "a pad on a locked island cannot be used")
	no(bool(r.move(drizzle, "nowhere")["ok"]), "nor a pad that does not exist")
	no(bool(r.move(999, "meadow:a")["ok"]), "nor a cloud that does not exist")
	no(bool(r.move(sunny, "meadow:d")["ok"]), "Sunny cannot sit on a rain pad, whoever is on it")
	eq(RanchFixtures.snap(r), before, "and all of those refusals changed nothing")
	# two clouds that both fit each other's pad swap
	var h := RanchFixtures.full_house()
	var rainbow := RanchFixtures.of(h, "rainbow")
	var swapped := h.move(rainbow, "meadow:b")
	ok(bool(swapped["ok"]) and int(swapped["displaced"]) == RanchFixtures.of(h, "sunny"), "Rainbow takes Sunny's sun pad")
	eq(str(h.cloud(RanchFixtures.of(h, "sunny"))["pad"]), "sunset:a", "and Sunny takes Rainbow's old sun pad: a swap")
	# if the other cloud does not fit the old pad it roams: nothing is lost and nothing is refused
	var bumped := h.move(rainbow, "meadow:a")
	ok(bool(bumped["ok"]), "Rainbow takes Drizzle's rain pad from a sun pad")
	eq(str(bumped["displaced_to"]), "", "Drizzle cannot sit on the sun pad Rainbow left")
	ok(h.is_roaming(RanchFixtures.of(h, "drizzle")), "so Drizzle roams")
	eq(h.count_of("drizzle"), 1, "and is still on the ranch")
	ok(bool(h.move(RanchFixtures.of(h, "drizzle"), "meadow:d")["ok"]), "until it is put on a free rain pad")
	no(h.is_roaming(RanchFixtures.of(h, "drizzle")), "then it is home again")
	# a cloud can be taken off its pad on purpose
	var off := h.move(RanchFixtures.of(h, "flurry"), "")
	ok(bool(off["ok"]) and bool(off["moved"]) and h.is_roaming(RanchFixtures.of(h, "flurry")), "dropping a cloud in the open sky lets it roam")
	ok(h.cloud_at("meadow:c").is_empty(), "and frees its pad")
	ok(bool(h.move(RanchFixtures.of(h, "flurry"), "")["ok"]), "letting a roaming cloud roam is fine")
	var perch := h.move(RanchFixtures.of(h, "flurry"), "peak:star")
	eq(str(perch["why"]), "wrong_pad", "only Aurora can use the star perch")
	ok(str(perch["text"]).contains("Aurora"), "and the refusal says so")
	eq(RanchFixtures.broken(h), "", "still sound")


func test_a_roaming_cloud_rests_until_it_has_a_pad() -> void:
	var r := RanchFixtures.rich()
	var id := RanchFixtures.of(r, "sunny")
	r.advance(T0)
	r.feed(id)
	r.advance(T0 + 10.0)
	eq(r.puffs_ready(id), 5, "five puffs after ten seconds on its pad")
	r.move(id, "")
	r.advance(T0 + 3600.0)
	eq(r.puffs_ready(id), 5, "a roaming cloud makes nothing, fed or not")
	near(float(r.cloud(id)["fed"]), 20.0, 0.001, "its meal waits for it")
	var refused := r.feed(id)
	eq(str(refused["why"]), "roaming", "and it cannot be fed up there")
	ok(str(refused["text"]).contains("pad"), "the refusal says what to do: %s" % str(refused["text"]))
	eq(int(r.collect(id)["gained"]["sun"]), 5, "what it was holding can still be collected")
	r.move(id, "meadow:b")
	r.advance(T0 + 3600.0 + 20.0)
	eq(r.puffs_ready(id), 8, "back on a pad it finishes its meal: 0.4 a second for the twenty seconds left")


# ---- growing --------------------------------------------------------------------------
func test_growing_a_plot_pays_its_weather_once() -> void:
	var r := RanchFixtures.fresh()
	r.advance(T0)
	var short := r.grow("meadow:clover")
	no(bool(short["ok"]), "no rain yet: the plot cannot be grown")
	eq(short["missing"], {"rain": 8}, "the refusal says what is missing")
	ok(str(short["text"]).contains("8 rain"), "in words too: %s" % str(short["text"]))
	r.s["res"]["rain"] = 10
	ok(bool(r.grow("meadow:clover")["ok"]), "with enough rain it grows")
	eq(r.amount("rain"), 2, "eight rain is paid")
	ok(r.is_grown("meadow:clover"), "and the plot is grown")
	eq(r.berries_on("meadow:clover"), 1, "a first berry is there at once")
	var again := r.grow("meadow:clover")
	eq(str(again["why"]), "grown", "a grown plot cannot be grown again")
	eq(r.amount("rain"), 2, "and is not paid for twice")
	no(bool(r.grow("sunset:peach")["ok"]), "a plot on a locked island cannot be grown")
	no(bool(r.grow("meadow:nothing")["ok"]), "nor one that does not exist")
	r.advance(T0 + 20.0)
	eq(r.berries_on("meadow:clover"), 2, "a grown plot gives a berry every twenty seconds")
	r.advance(T0 + 3600.0)
	eq(r.berries_on("meadow:clover"), 5, "and holds five at most")
	var picked := r.pick("meadow:clover")
	eq(int(picked["berries"]), 5, "picking takes them all")
	eq(r.amount("berry"), 10, "five starting berries plus five picked")
	no(bool(r.pick("meadow:clover")["ok"]), "nothing left to pick")
	no(bool(r.pick("meadow:sunflower")["ok"]), "an ungrown plot has no berries")


func test_restoring_an_island_pays_its_bonus_exactly_once() -> void:
	var r := RanchFixtures.rich()
	r.advance(T0)
	var berries := r.amount("berry")
	r.grow("meadow:clover")
	r.grow("meadow:sunflower")
	no(r.zone_restored("meadow"), "two of three plots: not restored yet")
	eq(r.amount("berry"), berries, "no bonus yet")
	r.events.clear()
	r.grow("meadow:snowbell")
	ok(r.zone_restored("meadow"), "all three: Dew Meadow is restored")
	eq(r.amount("berry"), berries + int(GameData.tuning()["restore_bonus_berries"]), "the bonus is paid")
	var restored_events := r.events.filter(func(e: Dictionary) -> bool: return str(e["type"]) == "restored")
	eq(restored_events.size(), 1, "one 'restored' event")
	r.settle()
	r.settle()
	Ranch.new(r.db, r.s)  # loading the save again
	eq(r.amount("berry"), berries + int(GameData.tuning()["restore_bonus_berries"]), "settling again and reloading never pays it twice")


# ---- T01 ------------------------------------------------------------------------------
func test_t01_the_order_of_the_parents_never_matters() -> void:
	var r := RanchFixtures.full_house()
	var recipes := 0
	for a in TYPES:
		for b in TYPES:
			eq(r.recipe(a, b), r.recipe(b, a), "%s + %s makes the same as %s + %s" % [a, b, b, a])
			if not r.recipe(a, b).is_empty() and a < b:
				recipes += 1
			if r.recipe(a, b).is_empty():
				eq(r.why_no_recipe(a, b), r.why_no_recipe(b, a), "%s + %s is refused the same way either way round" % [a, b])
	eq(recipes, 2, "exactly two pairs are recipes")
	# with real clouds on a real ranch: the same egg, or the same refusal, both ways round
	for a in TYPES:
		for b in TYPES:
			if a >= b:
				continue
			var one := RanchFixtures.full_house()
			var two := RanchFixtures.full_house()
			one.move(RanchFixtures.of(one, "rainbow"), "meadow:d")  # frees a sun pad and a snow pad for hatchlings
			two.move(RanchFixtures.of(two, "rainbow"), "meadow:d")
			var first := one.mix(RanchFixtures.of(one, a), RanchFixtures.of(one, b))
			var second := two.mix(RanchFixtures.of(two, b), RanchFixtures.of(two, a))
			eq(first, second, "mixing %s with %s gives the same answer in either order" % [a, b])
			eq(one.egg(), two.egg(), "and leaves the same egg (or none)")


func test_t01_the_recipe_table_is_the_documented_one() -> void:
	var r := RanchFixtures.full_house()
	eq(r.recipe("drizzle", "sunny"), "rainbow", "Drizzle + Sunny = Rainbow")
	eq(r.recipe("drizzle", "flurry"), "slush", "Drizzle + Flurry = Slushy")
	# every other pair is refused, for a stated reason
	var want := {
		"drizzle+drizzle": "same_kind", "sunny+sunny": "same_kind", "flurry+flurry": "same_kind",
		"flurry+sunny": "clash",
		"drizzle+rainbow": "hybrid", "rainbow+sunny": "hybrid", "flurry+rainbow": "hybrid", "rainbow+rainbow": "hybrid",
		"drizzle+slush": "hybrid", "slush+sunny": "hybrid", "flurry+slush": "hybrid", "slush+slush": "hybrid", "rainbow+slush": "hybrid",
		"aurora+drizzle": "unique", "aurora+sunny": "unique", "aurora+flurry": "unique", "aurora+rainbow": "unique", "aurora+slush": "unique", "aurora+aurora": "unique",
	}
	var seen := 0
	for a in TYPES:
		for b in TYPES:
			if a > b or not r.recipe(a, b).is_empty():
				continue
			var key := "%s+%s" % [a, b]
			var why := r.why_no_recipe(a, b)
			eq(str(why["why"]), str(want.get(key, "?")), "%s is refused as '%s'" % [key, str(want.get(key, "?"))])
			ok(str(why["text"]).length() > 12 and not str(why["text"]).contains("%"), "%s has a real explanation: %s" % [key, str(why["text"])])
			seen += 1
	eq(seen, want.size(), "every pair that is not a recipe is covered")
	eq(str(r.why_no_recipe("sunny", "flurry")["text"]), "Sunny's warmth melts Flurry's snow before an egg can form.", "the sun and snow clash has its own explanation")
	# the README and the in-game recipe book document the same rule
	var readme := FileAccess.get_file_as_string("res://README.md")
	ok(readme.contains("Drizzle + Sunny = Rainbow"), "README lists Drizzle + Sunny = Rainbow")
	ok(readme.contains("Drizzle + Flurry = Slushy"), "README lists Drizzle + Flurry = Slushy")
	ok(readme.to_lower().contains("order never matters"), "README says the order never matters")
	for recipe in GameData.db()["recipes"]:
		var line := "%s + %s = %s" % [r.type_name(str(recipe["parents"][0])), r.type_name(str(recipe["parents"][1])), r.type_name(str(recipe["makes"]))]
		ok(readme.contains(line), "README documents the recipe in the data file: %s" % line)


# ---- T02 ------------------------------------------------------------------------------
func test_t02_an_invalid_mix_returns_both_parents_untouched() -> void:
	var checked := 0
	for a in TYPES:
		for b in TYPES:
			var r := RanchFixtures.full_house()
			r.advance(T0)
			if not r.recipe(a, b).is_empty():
				continue
			var id_a := RanchFixtures.of(r, a)
			var id_b := RanchFixtures.of(r, b)
			r.feed(id_a)  # parents in the middle of something: fed, holding weather
			r.feed(id_b)
			r.advance(T0 + 7.0)
			var parent_a := JSON.stringify(r.cloud(id_a))
			var parent_b := JSON.stringify(r.cloud(id_b))
			var clouds_before := JSON.stringify(r.s["clouds"])
			var res_before := JSON.stringify(r.s["res"])
			var codex_before := JSON.stringify(r.s["codex"])
			var result := r.mix(id_a, id_b)
			no(bool(result["ok"]), "%s + %s is not a recipe" % [a, b])
			ok(not str(result["text"]).is_empty() and not str(result["why"]).is_empty(), "%s + %s: the nest explains why (%s)" % [a, b, str(result["text"])])
			eq(JSON.stringify(r.cloud(id_a)), parent_a, "%s + %s: the first parent is back on its pad exactly as it was" % [a, b])
			eq(JSON.stringify(r.cloud(id_b)), parent_b, "%s + %s: the second parent too" % [a, b])
			eq(JSON.stringify(r.s["clouds"]), clouds_before, "no cloud was added, removed or moved")
			eq(JSON.stringify(r.s["res"]), res_before, "nothing was paid")
			eq(JSON.stringify(r.s["codex"]), codex_before, "nothing was discovered")
			no(r.has_egg(), "and there is no egg")
			eq(RanchFixtures.broken(r), "", "the ranch is sound")
			checked += 1
	ge(checked, 30, "every ordered pair that is not a recipe was tried (%d)" % checked)
	# the same holds when a real recipe cannot go ahead
	var busy := RanchFixtures.full_house()
	busy.move(RanchFixtures.of(busy, "rainbow"), "meadow:d")
	ok(bool(busy.mix(RanchFixtures.of(busy, "drizzle"), RanchFixtures.of(busy, "sunny"))["ok"]), "a first egg is laid")
	var before := JSON.stringify(busy.s["clouds"])
	var egg_before := JSON.stringify(busy.s["egg"])
	var second := busy.mix(RanchFixtures.of(busy, "drizzle"), RanchFixtures.of(busy, "flurry"))
	eq(str(second["why"]), "nest_busy", "the nest holds one egg at a time")
	eq(JSON.stringify(busy.s["clouds"]), before, "the parents are untouched")
	eq(JSON.stringify(busy.s["egg"]), egg_before, "and the egg in the nest is untouched")
	var limit := RanchFixtures.full_house()
	limit.s["clouds"].append({"id": 30, "type": "rainbow", "pad": "", "fed": 0.0, "puffs": 0.0})
	limit.s["clouds"].append({"id": 31, "type": "rainbow", "pad": "", "fed": 0.0, "puffs": 0.0})
	var clouds_then := JSON.stringify(limit.s["clouds"])
	var no_more := limit.mix(RanchFixtures.of(limit, "drizzle"), RanchFixtures.of(limit, "sunny"))
	eq(str(no_more["why"]), "kind_full", "three Rainbows is the limit: the mix does not start")
	ok(str(no_more["text"]).contains("3 Rainbow"), "and the nest says so: %s" % str(no_more["text"]))
	eq(JSON.stringify(limit.s["clouds"]), clouds_then, "the parents are untouched")
	no(limit.has_egg(), "no egg")
	ok(bool(limit.mix(RanchFixtures.of(limit, "drizzle"), RanchFixtures.of(limit, "flurry"))["ok"]), "the other kind has its own limit and can still be mixed")
	var same := RanchFixtures.fresh()
	eq(str(same.mix(RanchFixtures.of(same, "sunny"), RanchFixtures.of(same, "sunny"))["why"]), "same_cloud", "a cloud cannot be mixed with itself")
	eq(str(same.mix(1234, RanchFixtures.of(same, "sunny"))["why"]), "no_cloud", "nor with a cloud that is not there")


func test_a_recipe_lays_an_egg_and_keeps_the_parents() -> void:
	var r := RanchFixtures.fresh()
	r.advance(T0)
	var drizzle := RanchFixtures.of(r, "drizzle")
	var sunny := RanchFixtures.of(r, "sunny")
	var preview := r.mix_preview(drizzle, sunny)
	ok(bool(preview["ok"]) and str(preview["makes"]) == "rainbow" and not bool(preview["known"]), "the nest says what the mix will make, and that it is new")
	eq(float(preview["seconds"]), float(GameData.tuning()["hatch"]["first_seconds"]), "the very first egg is a quick one")
	no(r.has_egg(), "a preview lays nothing")
	var clouds_before := JSON.stringify(r.s["clouds"])
	var mixed := r.mix(drizzle, sunny)
	ok(bool(mixed["ok"]) and str(mixed["makes"]) == "rainbow", "Drizzle and Sunny lay a Rainbow egg")
	eq(JSON.stringify(r.s["clouds"]), clouds_before, "both parents stay on their pads, unchanged")
	ok(r.has_egg() and not r.egg_ready(), "the egg is warming")
	var early := r.hatch()
	eq(str(early["why"]), "not_ready", "it cannot be opened early")
	ok(str(early["text"]).contains("20 s"), "and says how long is left: %s" % str(early["text"]))
	r.events.clear()
	r.advance(T0 + 19.0)
	no(r.egg_ready(), "not ready after 19 seconds")
	r.advance(T0 + 20.0)
	ok(r.egg_ready(), "ready after 20")
	eq(r.events.filter(func(e: Dictionary) -> bool: return str(e["type"]) == "egg_ready").size(), 1, "one 'egg ready' event")
	var hatched := r.hatch()
	ok(bool(hatched["ok"]) and str(hatched["cloud"]) == "rainbow" and bool(hatched["new"]), "a new Rainbow hatches")
	eq(str(hatched["pad"]), "meadow:d", "onto the free rain pad")
	eq(r.count_of("rainbow"), 1, "one Rainbow")
	eq(r.clouds().size(), 4, "four clouds now")
	ok(r.codex_has("cloud:rainbow"), "and it is in the codex")
	no(r.has_egg(), "the nest is empty again")
	# completion twice in one frame: the second hatch finds no egg
	var twice := r.hatch()
	eq(str(twice["why"]), "no_egg", "hatching again does nothing")
	eq(r.count_of("rainbow"), 1, "still one Rainbow")
	eq(float(r.mix_preview(drizzle, RanchFixtures.of(r, "flurry"))["seconds"]), float(GameData.cloud("slush")["hatch_seconds"]), "later eggs take their kind's full time")


func test_a_hatchling_with_no_free_pad_roams_and_nothing_gets_stuck() -> void:
	# the order a new player might well choose: Slushy first. It takes the last meadow pad.
	var r := RanchFixtures.rich(5000)
	r.advance(T0)
	var drizzle := RanchFixtures.of(r, "drizzle")
	ok(bool(r.mix(drizzle, RanchFixtures.of(r, "flurry"))["ok"]), "a Slushy egg first")
	r.advance(T0 + 30.0)
	eq(str(r.hatch()["pad"]), "meadow:d", "Slushy takes the free rain pad")
	eq(r.free_pads_for("rainbow").size(), 0, "now no rain or sun pad is free")
	var preview := r.mix_preview(drizzle, RanchFixtures.of(r, "sunny"))
	ok(bool(preview["ok"]), "the Rainbow can still be mixed: a full island never blocks a new kind")
	r.mix(drizzle, RanchFixtures.of(r, "sunny"))
	r.advance(T0 + 600.0)
	var hatched := r.hatch()
	ok(bool(hatched["ok"]) and str(hatched["pad"]).is_empty(), "with no pad free the Rainbow hatches and roams")
	ok(r.is_roaming(int(hatched["id"])), "it is on the ranch, resting")
	ok(r.codex_has("cloud:rainbow"), "and counts as discovered")
	for plot_id in ["meadow:clover", "meadow:sunflower", "meadow:snowbell"]:
		r.grow(plot_id)
	ok(bool(r.build_bridge()["ok"]), "so the bridge can be built: the game cannot be locked by the order of the mixes")
	ok(bool(r.move(int(hatched["id"]), "sunset:a")["ok"]), "and the Rainbow finds a pad on the new island")
	# each kind has its own limit of three
	var now := T0 + 600.0
	for i in 6:
		for pair in [["drizzle", "sunny"], ["drizzle", "flurry"]]:
			if bool(r.mix(RanchFixtures.of(r, str(pair[0])), RanchFixtures.of(r, str(pair[1])))["ok"]):
				now += 600.0
				r.advance(now)
				ok(bool(r.hatch()["ok"]), "hatched")
	eq(r.count_of("rainbow"), 3, "three Rainbows at most")
	eq(r.count_of("slush"), 3, "three Slushies at most")
	eq(str(r.mix(drizzle, RanchFixtures.of(r, "sunny"))["why"]), "kind_full", "a fourth Rainbow is refused")
	eq(RanchFixtures.broken(r), "", "sound")


# ---- T04 ------------------------------------------------------------------------------
func test_t04_the_egg_hatches_across_an_app_restart() -> void:
	var path := temp_path("hatch")
	var store := SaveStore.new(path, Progress.DEFAULTS, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	eq(store.load_data(), "new", "a first launch")
	var r := Progress.ranch(store.data)
	r.advance(T0)
	r.s["counts"]["mixes"] = 1  # not the first egg: a full-length one
	ok(bool(r.mix(RanchFixtures.of(r, "drizzle"), RanchFixtures.of(r, "sunny"))["ok"]), "an egg is laid")
	var full := float(GameData.cloud("rainbow")["hatch_seconds"])
	eq(float(r.egg()["left"]), full, "a Rainbow egg takes its full time (%d s)" % int(full))
	r.advance(T0 + 10.0)
	near(float(r.egg()["left"]), full - 10.0, 0.001, "ten seconds in")
	ok(store.save_data(), "the app saves and is closed")

	# reopened 25 seconds later: still warming, and it remembers how far it got
	var store2 := SaveStore.new(path, Progress.DEFAULTS, Progress.SAVE_VERSION)
	store2.sanitize_fn = Progress.sanitize
	eq(store2.load_data(), "ok", "the save loads")
	var r2 := Progress.ranch(store2.data)
	ok(r2.has_egg() and str(r2.egg()["type"]) == "rainbow", "the egg is still in the nest after a restart")
	var summary := r2.advance(T0 + 35.0)
	near(float(r2.egg()["left"]), full - 35.0, 0.001, "the time the app was closed counted")
	no(bool(summary["egg_ready"]), "not ready yet")
	no(bool(r2.hatch()["ok"]), "and cannot be opened")
	ok(store2.save_data(), "closed again")

	# reopened the next morning: ready, and it hatches exactly once
	var store3 := SaveStore.new(path, Progress.DEFAULTS, Progress.SAVE_VERSION)
	store3.sanitize_fn = Progress.sanitize
	eq(store3.load_data(), "ok", "the save loads again")
	var r3 := Progress.ranch(store3.data)
	var morning := r3.advance(T0 + 12.0 * 3600.0)
	ok(bool(morning["egg_ready"]) and r3.egg_ready(), "the egg finished while the app was closed")
	var hatched := r3.hatch()
	ok(bool(hatched["ok"]) and str(hatched["cloud"]) == "rainbow", "it hatches")
	eq(r3.count_of("rainbow"), 1, "one Rainbow")
	ok(store3.save_data(), "saved")
	var store4 := SaveStore.new(path, Progress.DEFAULTS, Progress.SAVE_VERSION)
	store4.sanitize_fn = Progress.sanitize
	store4.load_data()
	var r4 := Progress.ranch(store4.data)
	eq(r4.count_of("rainbow"), 1, "after one more restart there is still exactly one Rainbow")
	no(r4.has_egg(), "and no egg")
	no(bool(r4.hatch()["ok"]), "nothing more to hatch")
	eq(RanchFixtures.broken(r4), "", "sound")
	store4.delete_files()


func test_a_clock_set_back_loses_nothing_and_gains_nothing() -> void:
	var r := RanchFixtures.rich()
	r.advance(T0)
	r.s["counts"]["mixes"] = 1
	r.mix(RanchFixtures.of(r, "drizzle"), RanchFixtures.of(r, "sunny"))
	r.feed(RanchFixtures.of(r, "flurry"))
	r.advance(T0 + 5.0)
	var before := RanchFixtures.snap(r)
	var back := r.advance(T0 - 86400.0)
	eq(float(back["counted"]), 0.0, "a clock set back a day counts as no time")
	var after: Dictionary = JSON.parse_string(RanchFixtures.snap(r))
	var was: Dictionary = JSON.parse_string(before)
	was.erase("clock")
	after.erase("clock")
	eq(after, was, "nothing but the clock changed")
	r.advance(T0 - 86400.0 + 5.0)
	near(float(r.egg()["left"]), float(GameData.cloud("rainbow")["hatch_seconds"]) - 10.0, 0.001, "and time counts again from there")
	var zero := RanchFixtures.fresh()
	var first := zero.advance(T0)
	eq(float(first["counted"]), 0.0, "the first visit only starts the clock")
	eq(float(zero.s["clock"]), T0, "at now")


# ---- T05 ------------------------------------------------------------------------------
func test_t05_time_away_counts_for_at_most_four_hours() -> void:
	var cap_s := float(GameData.tuning()["away"]["cap_hours"]) * 3600.0
	var base := RanchFixtures.rich()
	base.advance(T0)
	base.grow("meadow:clover")
	base.feed(RanchFixtures.of(base, "drizzle"))
	var two := RanchFixtures.clone(base)
	var four := RanchFixtures.clone(base)
	var ten := RanchFixtures.clone(base)
	var days := RanchFixtures.clone(base)
	var s2 := two.advance(T0 + 2.0 * 3600.0)
	var s4 := four.advance(T0 + cap_s)
	var s10 := ten.advance(T0 + 10.0 * 3600.0)
	var s72 := days.advance(T0 + 72.0 * 3600.0)
	no(bool(s2["capped"]), "two hours away: all of it counts")
	no(bool(s4["capped"]), "exactly four hours: all of it counts")
	ok(bool(s10["capped"]) and bool(s72["capped"]), "longer than that is capped")
	eq(float(s10["counted"]), cap_s, "ten hours away count as four")
	eq(float(s72["counted"]), cap_s, "three days away count as four hours")
	for other in [ten, days]:
		var a: Dictionary = (four.s as Dictionary).duplicate(true)
		var b: Dictionary = ((other as Ranch).s as Dictionary).duplicate(true)
		a.erase("clock")
		b.erase("clock")
		eq(b, a, "a ranch left for longer is exactly the ranch left for four hours")
	eq(s10["made"], s4["made"], "and the welcome-back summary is the four-hour one")
	# the cap really is four hours of production, not something smaller
	var sunny := RanchFixtures.of(base, "sunny")
	eq(two.puffs_ready(sunny), 12, "two hours unfed: 12 puffs")
	eq(four.puffs_ready(sunny), 24, "four hours unfed: 24 puffs")
	eq(ten.puffs_ready(sunny), 24, "ten hours unfed: still 24, not 60")
	eq(int(s10["made"].get("sun", 0)), 24, "the summary reports those 24")
	# and nothing ever holds more than it can
	var cloud_cap := float(GameData.tuning()["puffs"]["cap"])
	for c in days.clouds():
		le(float(c["puffs"]), cloud_cap, "a cloud holds at most %d puffs however long it was left" % int(cloud_cap))
	eq(days.berries_on("meadow:clover"), int(GameData.tuning()["berries"]["cap"]), "a plot holds at most five berries")
	eq(RanchFixtures.broken(days), "", "sound")
	# collecting after the break banks exactly what the summary promised
	var rain_before := ten.amount("rain")
	ten.collect(RanchFixtures.of(ten, "drizzle"))
	eq(ten.amount("rain") - rain_before, int(s10["made"]["rain"]) + 1, "Drizzle's rain made while away (plus the puff it had from its meal) is there to collect")


# ---- T06 ------------------------------------------------------------------------------
func test_t06_a_codex_entry_is_counted_once() -> void:
	var r := RanchFixtures.rich()
	r.advance(T0)
	eq(r.codex_count(), 3, "three entries to begin with")
	no(r.discover("cloud:drizzle"), "a starter is already there: not new")
	eq(r.codex_count(), 3, "and is not counted again")
	ok(r.discover("weather:rain"), "rain is new")
	no(r.discover("weather:rain"), "the second time it is not")
	no(r.discover("weather:fog"), "an entry that is not in the book is never added")
	eq(r.codex_count(), 4, "four entries")
	# through play: collecting rain over and over
	var drizzle := RanchFixtures.of(r, "drizzle")
	for i in 5:
		r.feed(drizzle)
		r.advance(T0 + 40.0 * float(i + 1))
		r.collect(drizzle)
	eq(r.codex_count(), 4, "five more collections of rain add nothing")
	# hatching a second Rainbow
	r.s["zones"] = ["meadow", "sunset"]
	for round_no in 2:
		ok(bool(r.mix(drizzle, RanchFixtures.of(r, "sunny"))["ok"]), "Rainbow egg %d" % (round_no + 1))
		r.advance(float(r.s["clock"]) + 120.0)
		var hatched := r.hatch()
		eq(bool(hatched["new"]), round_no == 0, "only the first Rainbow is a discovery")
	eq(r.count_of("rainbow"), 2, "two Rainbows on the ranch")
	eq(r.codex_count(), 5, "one codex entry for them")
	# a decoration placed, moved and placed again
	r.s["decos"] = ["pinwheel"]
	ok(bool(r.place_deco("meadow", "pinwheel")["new"]), "the first placing is a discovery")
	no(bool(r.place_deco("sunset", "pinwheel")["new"]), "moving it is not")
	no(bool(r.place_deco("meadow", "pinwheel")["new"]), "nor is moving it back")
	eq(r.codex_count(), 6, "one entry for the pinwheel")
	eq((r.s["codex"] as Array).count("deco:pinwheel"), 1, "listed once")
	# a save file with the same entry many times over is repaired on load
	var tampered: Dictionary = (r.s as Dictionary).duplicate(true)
	tampered["codex"] = ["cloud:rainbow", "cloud:rainbow", "weather:rain", "cloud:rainbow", "weather:rain", "not:real", 7, "cloud:drizzle"]
	var loaded := Ranch.new(r.db, tampered)
	eq(loaded.codex_count(), 6, "duplicates and unknown entries are dropped; what is owned is kept")
	eq(RanchFixtures.broken(loaded), "", "sound")
	for id in r.codex_ids():
		le((loaded.s["codex"] as Array).count(id), 1, "%s at most once" % id)
	le(loaded.codex_count(), 12, "never more than twelve")


# ---- rewards --------------------------------------------------------------------------
func test_milestones_are_claimed_once_and_give_what_they_say() -> void:
	var r := RanchFixtures.rich()
	var early := r.claim("m6")
	eq(str(early["why"]), "not_reached", "three entries: the first milestone is not reached")
	ok(str(early["text"]).contains("6"), "and says what it needs")
	for id in ["weather:rain", "weather:sun", "weather:snow"]:
		r.discover(id)
	eq(r.claimable(), 1, "six entries: one reward waiting")
	ok(bool(r.claim("m6")["ok"]), "claimed")
	ok(r.deco_unlocked("pinwheel"), "the Pinwheel is unlocked")
	eq(r.claimable(), 0, "nothing waiting")
	var again := r.claim("m6")
	eq(str(again["why"]), "claimed", "it cannot be claimed twice")
	eq((r.s["decos"] as Array).count("pinwheel"), 1, "one Pinwheel")
	no(bool(r.claim("m99")["ok"]), "an unknown milestone is refused")
	# the last one pays berries: exactly once
	for id in r.codex_ids():
		r.discover(id)
	var berries := r.amount("berry")
	ok(bool(r.claim("m12")["ok"]), "the full codex is rewarded")
	eq(r.amount("berry"), berries + 25, "25 berries")
	eq(str(r.s["title"]), "Sky Keeper", "and the title")
	no(bool(r.claim("m12")["ok"]), "once")
	eq(r.amount("berry"), berries + 25, "still 25")
	ok(bool(r.claim("m10")["ok"]) and r.zone_unlocked("peak"), "ten entries open Frost Peak")
	eq((r.s["zones"] as Array).count("peak"), 1, "once")


func test_the_bridge_quest_opens_sunset_isle_once() -> void:
	var r := RanchFixtures.rich()
	r.advance(T0)
	eq(str(r.build_bridge()["why"]), "not_restored", "first the meadow must be restored")
	for plot_id in ["meadow:clover", "meadow:sunflower", "meadow:snowbell"]:
		r.grow(plot_id)
	eq(str(r.build_bridge()["why"]), "no_cloud", "then it needs a Rainbow")
	r.mix(RanchFixtures.of(r, "drizzle"), RanchFixtures.of(r, "sunny"))
	r.advance(T0 + 30.0)
	r.hatch()
	var pay: Dictionary = GameData.db()["quest"]["pay"]
	r.s["res"]["rain"] = int(pay["rain"]) - 1
	var short := r.build_bridge()
	eq(str(short["why"]), "short", "then enough weather")
	eq(short["missing"], {"rain": 1}, "it says what is missing")
	no(r.zone_unlocked("sunset"), "not built yet")
	r.s["res"]["rain"] = 100
	r.s["res"]["sun"] = 100
	ok(bool(r.quest_status()["ready"]), "everything is ready")
	ok(bool(r.build_bridge()["ok"]), "the bridge is built")
	eq(r.amount("rain"), 100 - int(pay["rain"]), "the rain is paid")
	eq(r.amount("sun"), 100 - int(pay["sun"]), "the sunshine is paid")
	ok(r.zone_unlocked("sunset"), "Sunset Isle is open")
	var again := r.build_bridge()
	eq(str(again["why"]), "claimed", "it cannot be built twice")
	eq(r.amount("rain"), 100 - int(pay["rain"]), "and is not paid for twice")
	eq((r.s["zones"] as Array).count("sunset"), 1, "one Sunset Isle")
	r.s["res"]["rain"] = 500
	r.s["res"]["sun"] = 500
	ok(bool(r.grow("sunset:peach")["ok"]), "its plots can be grown now")
	ok(bool(r.move(RanchFixtures.of(r, "sunny"), "sunset:a")["ok"]), "and its pads used")


func test_restoring_frost_peak_wakes_aurora_once() -> void:
	var r := RanchFixtures.rich(2000)
	r.advance(T0)
	r.s["zones"] = ["meadow", "sunset", "peak"]
	eq(r.count_of("aurora"), 0, "Aurora is asleep")
	r.grow("peak:pine")
	eq(r.count_of("aurora"), 0, "one plot is not enough")
	r.events.clear()
	r.grow("peak:lily")
	eq(r.count_of("aurora"), 1, "Frost Peak restored: Aurora wakes")
	eq(str(r.cloud(RanchFixtures.of(r, "aurora"))["pad"]), "peak:star", "on the star perch")
	ok(r.codex_has("cloud:aurora"), "and is in the codex")
	var woke := r.events.filter(func(e: Dictionary) -> bool: return str(e["type"]) == "restored" and int(e["woke"]) > 0)
	eq(woke.size(), 1, "one waking event")
	r.settle()
	Ranch.new(r.db, r.s)
	eq(r.count_of("aurora"), 1, "settling again and reloading never wakes a second Aurora")
	ok(bool(r.move(RanchFixtures.of(r, "aurora"), "meadow:d")["ok"]), "Aurora can visit any pad")
	eq(RanchFixtures.broken(r), "", "sound")


func test_decorations_are_placed_moved_and_taken_away() -> void:
	var r := RanchFixtures.fresh()
	eq(str(r.place_deco("meadow", "pinwheel")["why"]), "locked", "a locked decoration cannot be placed")
	no(bool(r.place_deco("sunset", "pinwheel")["ok"]), "nor anything on a locked island")
	no(bool(r.place_deco("meadow", "gnome")["ok"]), "nor a decoration that does not exist")
	r.s["decos"] = ["pinwheel", "lantern"]
	r.s["zones"] = ["meadow", "sunset"]
	ok(bool(r.place_deco("meadow", "pinwheel")["ok"]), "placed")
	eq(r.deco_at("meadow"), "pinwheel", "it is there")
	ok(bool(r.place_deco("meadow", "lantern")["ok"]), "another one replaces it")
	eq(r.deco_at("meadow"), "lantern", "the lantern is there now")
	ok(bool(r.place_deco("sunset", "lantern")["ok"]), "a decoration exists once: placing it elsewhere moves it")
	eq(r.deco_at("meadow"), "", "the first spot is empty")
	eq(r.deco_at("sunset"), "lantern", "the second has it")
	ok(bool(r.place_deco("sunset", "")["ok"]), "and it can be taken away")
	eq(r.deco_at("sunset"), "", "gone")
	ok(r.codex_has("deco:pinwheel") and r.codex_has("deco:lantern"), "both stay in the codex")
