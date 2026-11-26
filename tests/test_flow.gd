extends TestCase
## Boots the real main scene headless and walks the whole flow:
## BOOT -> HOME -> TUTORIAL (three real touches) -> PLAYING -> PAUSED -> PLAYING
## -> app closed and reopened (twice) -> HOME -> reset. On the way it checks,
## through the real screens and the real save file, that an egg hatches across
## an app restart (blueprint T04), that time away is capped (T05), that a pause
## loses nothing, and that nothing can be done twice in one frame.

var _main: Node


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


## A real touch (down and up in the same place) delivered to the game screen.
func _tap(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.position = pos
		ev.pressed = pressed
		App.current.call("_unhandled_input", ev)
	await tree.process_frame


func _drag(from: Vector2, to: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = from
	down.pressed = true
	App.current.call("_unhandled_input", down)
	for k in 8:
		var move := InputEventScreenDrag.new()
		move.index = 0
		move.position = from.lerp(to, float(k + 1) / 8.0)
		App.current.call("_unhandled_input", move)
		await tree.process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = to
	up.pressed = false
	App.current.call("_unhandled_input", up)
	await tree.process_frame


func _button(node_name: String) -> BaseButton:
	for n in tree.root.find_children(node_name, "BaseButton", true, false):
		if (n as BaseButton).is_visible_in_tree():
			return n
	return null


## Presses a visible button by name (what a tap on it does). False if there is no such button.
func _press(node_name: String) -> bool:
	var b := _button(node_name)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await tree.process_frame
	return true


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


func _boot() -> void:
	App.reset_for_tests()
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	add(_main)


## Closes the app the way the system does: save, then everything is gone.
func _close_app() -> void:
	Save.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_main.queue_free()
	await tree.process_frame
	await tree.process_frame
	App.reset_for_tests()


func _ranch() -> Ranch:
	return App.current.get("ranch")


func _view() -> RanchView:
	return App.current.get("view")


func _of(type: String) -> int:
	return RanchFixtures.of(_ranch(), type)


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.clock.synthetic = true
	App.clock.reset()
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	eq(App.screen_name, "home", "home screen is showing")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")
	eq((_button("PlayButton") as Button).text, "PLAY", "a new player is offered PLAY")

	# settings persist
	Save.set_setting("reduced_motion", true)
	Save.set_setting("sfx", 0.25)
	ok(Save.flush(), "settings flushed to disk")
	var reread := _disk()
	eq(bool(reread["settings"]["reduced_motion"]), true, "reduced-motion setting survives a reload")
	near(float(reread["settings"]["sfx"]), 0.25, 0.001, "volume setting survives a reload")
	Save.set_setting("reduced_motion", false)

	# ---- the first visit: a tutorial of three touches
	var navs := App.nav_count
	App.go("ranch", {})
	App.go("ranch", {})
	App.go("codex", {})
	ok(await _wait(func() -> bool: return App.screen_name == "ranch" and not App.transitioning), "ranch screen loaded")
	eq(App.nav_count, navs + 1, "repeated go() calls during a transition are ignored")
	eq(App.state, "TUTORIAL", "a first visit starts in TUTORIAL")
	var ranch := _ranch()
	var view := _view()
	await tree.process_frame
	eq(ranch.clouds().size(), 3, "three starter clouds are on the ranch")
	no(App.current.get("hud").call("bottom_visible"), "the tutorial hides the bottom bar: one thing at a time")
	var drizzle := _of("drizzle")
	var sunny := _of("sunny")
	await _tap(view.cloud_pos(sunny))
	no(App.current.get("sheet").get("showing"), "touch 0: another cloud does not react during the tutorial")
	await _tap(view.plot_pos("meadow:clover"))
	no(App.current.get("sheet").get("showing"), "nor does a plot")
	await _tap(view.cloud_pos(drizzle))
	ok(App.current.get("sheet").get("showing"), "touch 1: tapping Drizzle opens its sheet")
	ok(_button("FeedButton") != null and _button("CollectButton").disabled, "with Feed ready and nothing to collect yet")
	ok(await _press("FeedButton"), "touch 2: Feed")
	eq(int(ranch.s["counts"]["fed"]), 1, "Drizzle is fed")
	eq(ranch.amount("berry"), 4, "for one berry")
	ok(_button("FeedButton").disabled, "a second meal is not offered until the rain is collected")
	eq(ranch.puffs_ready(drizzle), 1, "a puff of rain is ready at once")
	ok(await _press("CollectButton"), "touch 3: Collect")
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 30), "three touches finish the tutorial")
	eq(ranch.amount("rain"), 1, "the rain is banked")
	ok(bool(_disk()["tutorial_complete"]), "tutorial completion is on disk")
	ok(App.state_log.has("TUTORIAL>PLAYING"), "TUTORIAL>PLAYING recorded")
	no(await _press("CollectButton"), "collecting again straight away is not offered (nothing to collect)")
	eq(ranch.amount("rain"), 1, "and gives nothing")

	# ---- free play: touches reach the rules
	await _press("SheetCloseButton")
	no(App.current.get("sheet").get("showing"), "the sheet closes")
	await tree.process_frame
	ok(App.current.get("hud").call("bottom_visible"), "the bottom bar is back")
	App.clock.travel(31.0)
	await tree.process_frame
	await _tap(view.bubble_pos(drizzle))
	eq(ranch.amount("rain"), 13, "tapping the bubble over a cloud collects its weather (12 more puffs after its meal)")
	await _tap(view.plot_pos("meadow:clover") + Vector2(0, -8))
	ok(App.current.get("sheet").get("showing"), "tapping a plot opens its sheet")
	ok(await _press("GrowButton"), "Grow")
	ok(ranch.is_grown("meadow:clover"), "the Clover Patch is grown")
	eq(ranch.amount("rain"), 5, "for 8 rain")
	await tree.process_frame
	await tree.process_frame
	await _press("GrowButton")
	eq(ranch.amount("rain"), 5, "a grown plot offers nothing more to buy")
	await _press("SheetCloseButton")
	# a cloud dragged to a pad that does not suit it stays where it was; to one that does, it moves
	await _drag(view.cloud_pos(sunny), view.pad_pos("meadow:a") + Vector2(0, -20))
	eq(str(ranch.cloud(sunny)["pad"]), "meadow:b", "Sunny dropped on a rain pad goes back to its own")
	await _drag(view.cloud_pos(drizzle), view.pad_pos("meadow:d") + Vector2(0, -20))
	eq(str(ranch.cloud(drizzle)["pad"]), "meadow:d", "Drizzle dragged to the free rain pad moves there")
	await _drag(view.cloud_pos(drizzle), view.lane_rect().get_center())
	ok(ranch.is_roaming(drizzle), "dropped in the resting lane, it roams")
	await _wait(func() -> bool: return view.cloud_pos(drizzle).distance_to(view.lane_pos(0, 1)) < 12.0, 120)
	await _drag(view.cloud_pos(drizzle), view.pad_pos("meadow:a") + Vector2(0, -20))
	eq(str(ranch.cloud(drizzle)["pad"]), "meadow:a", "and back on a pad it is at work again")

	# ---- the nest: an egg, then a pause that loses nothing
	App.current.call("_on_nav", "nest")
	await tree.process_frame
	ok(await _press("MixCloud%d" % sunny), "pick Sunny")
	ok(await _press("MixCloud%d" % _of("flurry")), "pick Flurry")
	await _press("MixButton")
	no(ranch.has_egg(), "Sunny and Flurry do not mix: no egg")
	eq(ranch.clouds().size(), 3, "and both are still on the ranch")
	ok(await _press("MixCloud%d" % _of("flurry")), "swap Flurry...")
	ok(await _press("MixCloud%d" % drizzle), "...for Drizzle")
	await _press("MixButton")
	ok(ranch.has_egg() and str(ranch.egg()["type"]) == "rainbow", "Sunny and Drizzle lay a Rainbow egg")
	await tree.process_frame
	await tree.process_frame
	no(await _press("MixButton"), "the nest now shows the egg: there is no second Mix to press")
	ok(_disk()["ranch"]["egg"].has("type"), "the egg is on disk")
	var left := float(ranch.egg()["left"])
	App.pause()
	App.pause()
	eq(App.state, "PAUSED", "pause enters PAUSED")
	ok(tree.paused, "and the scene tree is paused")
	var clock_before := float(ranch.s["clock"])
	App.clock.travel(8.0)
	for i in 20:
		await tree.process_frame
	eq(float(ranch.s["clock"]), clock_before, "nothing moves on the ranch while it is paused")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 120), "back button resumes from the pause menu")
	await tree.process_frame
	lt(float(ranch.egg()["left"]), left - 7.9, "and the time that passed behind the pause menu counts: nothing is lost by pausing")
	eq(App.state_log.count("PLAYING>PAUSED"), 1, "one pause recorded")

	# ---- the app is closed with the egg still warming, and opened again an hour later (T04)
	await _close_app()
	App.clock.travel(3600.0)
	_boot()
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "second launch reaches HOME")
	eq((_button("PlayButton") as Button).text, "CONTINUE", "a returning player is offered CONTINUE")
	App.go("ranch", {})
	ok(await _wait(func() -> bool: return App.screen_name == "ranch" and not App.transitioning), "ranch again")
	eq(App.state, "PLAYING", "the tutorial is not repeated")
	ranch = _ranch()
	view = _view()
	ok(ranch.egg_ready(), "the egg finished while the app was closed")
	ok(await _wait(func() -> bool: return _button("OkButton") != null, 60), "a welcome-back note says what happened meanwhile")
	await _press("OkButton")
	await _wait(func() -> bool: return App.modal_count() == 0, 60)
	App.current.call("_hatch")
	App.current.call("_hatch")
	await tree.process_frame
	eq(ranch.count_of("rainbow"), 1, "hatching twice in one frame makes one Rainbow")
	ok(ranch.codex_has("cloud:rainbow"), "it is in the codex")
	ok(_button("RevealButton") != null, "and the reveal card introduces it")
	await _press("RevealButton")
	var on_disk := _disk()
	eq((on_disk["ranch"]["clouds"] as Array).filter(func(c: Dictionary) -> bool: return str(c["type"]) == "rainbow").size(), 1, "the Rainbow is on disk")
	no((on_disk["ranch"]["egg"] as Dictionary).has("type"), "and the egg is gone from it")

	# ---- closed again for ten hours: time away counts for four (T05)
	await _close_app()
	App.clock.travel(10.0 * 3600.0)
	_boot()
	await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning)
	App.go("ranch", {})
	await _wait(func() -> bool: return App.screen_name == "ranch" and not App.transitioning)
	ranch = _ranch()
	eq(ranch.count_of("rainbow"), 1, "after another restart there is still exactly one Rainbow")
	ok(await _wait(func() -> bool: return tree.root.find_child("AwayCapNote", true, false) != null, 60), "the welcome-back note says that time away counts for up to four hours")
	var cap := float(GameData.tuning()["puffs"]["cap"])
	for c in ranch.clouds():
		le(float(c["puffs"]), cap, "no cloud holds more than it can after ten hours away")
	ge(float(ranch.puffs_ready(_of("flurry"))), 24.0, "an unfed cloud made its four hours' worth: 24 puffs")
	le(float(ranch.puffs_ready(_of("flurry"))), 30.0, "and not ten hours' worth (that would be 60)")
	await _press("OkButton")
	await _wait(func() -> bool: return App.modal_count() == 0, 60)

	# ---- back button, quests, codex, home
	await _tap(_view().cloud_pos(_of("flurry")))
	ok(App.current.get("sheet").get("showing"), "a sheet is open")
	App.handle_back()
	await tree.process_frame
	no(App.current.get("sheet").get("showing"), "the back button closes an open sheet first")
	eq(App.state, "PLAYING", "without pausing")
	App.current.call("_open_quests")
	await tree.process_frame
	ok(_button("BridgeButton") != null, "the quest tray shows the bridge quest")
	await _press("BridgeButton")
	no(_ranch().zone_unlocked("sunset"), "the bridge cannot be built before its conditions are met")
	App.handle_back()
	await _wait(func() -> bool: return App.modal_count() == 0, 60)
	App.current.call("_on_nav", "codex")
	ok(await _wait(func() -> bool: return App.screen_name == "codex" and not App.transitioning), "the codex opens")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.screen_name == "ranch" and not App.transitioning), "and the back button returns to the ranch")
	App.handle_back()
	eq(App.state, "PAUSED", "with nothing open, the back button pauses")
	ok(await _press("PauseHomeButton"), "Save & go home")
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "home again")
	no(tree.paused, "leaving un-pauses the scene tree")
	eq(int(_disk()["ranch"]["counts"]["hatched"]), 1, "everything done is on disk")

	# ---- reset: a fresh ranch
	Save.reset_progress()
	App.go("ranch", {})
	ok(await _wait(func() -> bool: return App.screen_name == "ranch" and not App.transitioning), "ranch after a reset")
	eq(App.state, "TUTORIAL", "the tutorial is offered again")
	eq(_ranch().clouds().size(), 3, "with the three starters")
	eq(_ranch().codex_count(), 3, "and an empty codex")
	eq(_ranch().amount("berry"), int(GameData.tuning()["start"]["berry"]), "and the starting berries")

	App.reset_for_tests()
	App.clock.synthetic = false
	App.clock.reset()
	Save.path_override = ""
