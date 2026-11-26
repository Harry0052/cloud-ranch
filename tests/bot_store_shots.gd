extends Bot
## Captures the store-listing screenshots at full device resolution.
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## (430x932 has the same aspect ratio as the 1290x2796 output.)
## The ranch is played by the reference rancher; to get through the waiting it
## is given weather and the clock is moved on in small steps.

const SIZE := Vector2i(1290, 2796)


func _game() -> Control:
	return App.current


func _ranch() -> Ranch:
	return _game().get("ranch")


func _view() -> RanchView:
	return _game().get("view")


func _of(type: String) -> int:
	for c in _ranch().clouds():
		if str(c["type"]) == type:
			return int(c["id"])
	return 0


func _stock(berry: int, rain: int, sun: int, snow: int) -> void:
	_ranch().s["res"] = {"berry": berry, "rain": rain, "sun": sun, "snow": snow}


## Closes whatever is in the way of a clean picture.
func _tidy() -> void:
	for i in 3:
		if find("RevealButton") != null:
			await tap_node("RevealButton")
			await wait(0.3)
	if bool(_game().get("sheet").get("showing")):
		await tap_node("SheetCloseButton")
		await wait(0.4)
	await wait(3.4)  # notes and pop-ups fade


## Feeds every cloud on the island being looked at, so the picture shows them at work.
func _feed_shown() -> void:
	var ranch := _ranch()
	ranch.s["res"]["berry"] = int(ranch.s["res"]["berry"]) + 12
	for c in ranch.clouds():
		if _view().shows(c) and not str(c["pad"]).is_empty():
			c["puffs"] = minf(float(c["puffs"]), 6.0)
			ranch.feed(int(c["id"]))
	ranch.events.clear()


func run() -> void:
	await wait_state("HOME")
	await wait(1.5)
	await shot_hires("01_home", SIZE)

	await tap_node("PlayButton")
	await wait_screen("ranch")
	await wait(0.8)
	var ranch := _ranch()
	var view := _view()
	var drizzle := _of("drizzle")
	var sunny := _of("sunny")
	await tap(view.cloud_pos(drizzle))
	await wait(0.5)
	await tap_node("FeedButton")
	await wait(2.4)
	await shot_hires("02_first_cloud", SIZE)
	await tap_node("CollectButton")
	await wait(0.5)
	await tap_node("SheetCloseButton")
	await wait(0.4)
	expect(App.state == "PLAYING", "tutorial finished")

	_stock(4, 12, 6, 3)
	ranch.grow("meadow:clover")
	await wait(0.6)
	await tap_node("NestButton")
	await wait(0.5)
	await tap_node("MixCloud%d" % drizzle)
	await tap_node("MixCloud%d" % sunny)
	await wait(3.6)
	await shot_hires("03_the_nest", SIZE)
	await tap_node("MixButton")
	await wait(0.5)
	await tap_node("SheetCloseButton")
	await wait(0.4)
	App.clock.travel(25.0)
	await wait(0.4)
	await tap(view.nest_pos() + Vector2(0, -12.0 * view.unit()))
	await wait(1.6)
	expect(find("RevealButton") != null and ranch.count_of("rainbow") == 1, "a Rainbow hatched")
	await shot_hires("04_new_cloud", SIZE)
	await tap_node("RevealButton")
	await wait(0.4)

	# the home island restored: the reference rancher does the buying
	_stock(30, 260, 260, 120)
	_game().set("autoplay", true)
	await wait_until(func() -> bool: return ranch.zone_restored("meadow") and ranch.zone_unlocked("sunset") and not ranch.deco_at("meadow").is_empty(), 90.0)
	_game().set("autoplay", false)
	expect(ranch.zone_restored("meadow"), "the meadow is restored")
	await _tidy()
	_stock(9, 34, 27, 19)
	_feed_shown()
	await wait(1.6)
	await shot_hires("05_in_bloom", SIZE)

	# on to the other islands: weather is supplied, eggs still take their time
	_game().set("autoplay", true)
	var guard := 0
	while not ranch.complete() and guard < 60:
		guard += 1
		for res in ["rain", "sun", "snow"]:
			ranch.s["res"][res] = maxi(int(ranch.s["res"][res]), 400)
		ranch.s["res"]["berry"] = maxi(int(ranch.s["res"]["berry"]), 20)
		App.clock.travel(50.0)
		await wait(1.2)
		if find("RevealButton") != null:
			await tap_node("RevealButton")
	# and until every hybrid the ranch has room for is hatched and on a pad
	guard = 0
	while (ranch.count_of("rainbow") < 3 or ranch.count_of("slush") < 3 or ranch.has_egg()) and guard < 40:
		guard += 1
		App.clock.travel(50.0)
		await wait(1.2)
		if find("RevealButton") != null:
			await tap_node("RevealButton")
	await wait(2.0)
	_game().set("autoplay", false)
	expect(ranch.complete(), "the game was finished for the later screenshots")

	_game().call("show_zone", "sunset")
	await _tidy()
	_stock(14, 86, 143, 52)
	_feed_shown()
	await wait(1.6)
	await shot_hires("06_sunset_isle", SIZE)

	_game().call("show_zone", "peak")
	await _tidy()
	_feed_shown()
	await wait(1.6)
	await shot_hires("07_frost_peak", SIZE)

	await tap_node("CodexButton")
	await wait_screen("codex")
	await wait(1.2)
	await shot_hires("08_codex", SIZE)
