extends Bot
## Play-test bot: starts the real game and plays it with real touch events -
## the three-touch tutorial, feeding and collecting, growing, dragging clouds
## between pads, mixing at the nest, hatching, the quest tray, decorations,
## time away, pause and resume - checking the rules against what is on screen
## and auditing the layout of every still screen.
##   tools/run_bot.sh bot_smoke.gd <shots dir> 390x844


func _game() -> Control:
	return App.current


func _ranch() -> Ranch:
	return _game().get("ranch")


func _view() -> RanchView:
	return _game().get("view")


func _hud() -> RanchHud:
	return _game().get("hud")


func _of(type: String) -> int:
	for c in _ranch().clouds():
		if str(c["type"]) == type:
			return int(c["id"])
	return 0


func _text(node_name: String) -> String:
	var n := find(node_name)
	if n is Label:
		return (n as Label).text
	if n is Button:
		return (n as Button).text
	return ""


func _sheet_open() -> bool:
	return bool(_game().get("sheet").get("showing"))


## Drags a cloud with a real finger: down on it, across, up.
func _drag_cloud(id: int, to: Vector2) -> void:
	var from := _view().cloud_pos(id)
	touch_down(from, 0)
	await wait_frames(2)
	for k in 10:
		touch_move(from.lerp(to, float(k + 1) / 10.0), 0)
		await wait_frames(1)
	await wait_frames(2)
	touch_up(to, 0)
	await wait_frames(3)


func _over(pad_id: String) -> Vector2:
	return _view().pad_pos(pad_id) + Vector2(0, -22.0 * _view().unit())


func _colour_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.store.path, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


## G1/G2 evidence: what is drawn is where the rules say it is. Every cloud on this
## island is drawn in its own colours at its pad, and every free pad shows its symbol.
func _check_drawing_matches_rules(label: String) -> void:
	var view := _view()
	var ranch := _ranch()
	view.set_process(false)
	_game().set_process(false)
	await wait_frames(70)  # let pop-ups and sparkles fade
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform()
	var wrong: PackedStringArray = []
	var clouds := 0
	var pads := 0
	for c in ranch.clouds():
		if not view.shows(c):
			continue
		clouds += 1
		var id := int(c["id"])
		var w := view.cloud_width(c)
		var body: Color = SkyArt.BODY[str(c["type"])][0]
		# the left and right puffs of the body, clear of the face
		var hits := 0
		for off in [Vector2(-0.25, -0.04), Vector2(0.27, -0.05), Vector2(0.02, -0.26)]:
			var px := img.get_pixelv(Vector2i(xf * (view.cloud_pos(id) + (off as Vector2) * w)))
			if _colour_distance(px, body) < 0.09:
				hits += 1
		if hits < 2:
			wrong.append("%s (cloud %d)" % [str(c["type"]), id])
	for p in ranch.pads_in(view.zone_id):
		var pid := str(p["id"])
		if not ranch.cloud_at(pid).is_empty():
			continue
		pads += 1
		var element := str(p["element"])
		var at := view.pad_pos(pid) + Vector2(0, -1.0 * view.unit())
		var want := Pal.weather(element)
		var found := false
		for dx in 9:
			for dy in 9:
				if _colour_distance(img.get_pixelv(Vector2i(xf * (at + Vector2(float(dx) - 4.0, float(dy) - 3.0) * view.unit()))), want) < 0.16:
					found = true
		if not found:
			wrong.append("free %s pad %s" % [element, pid])
	view.set_process(true)
	_game().set_process(true)
	expect(clouds >= 1 and wrong.is_empty(), "%s: every cloud is drawn at its pad in its own colours and every free pad shows its weather symbol (%d clouds, %d free pads%s)" % [label, clouds, pads, "" if wrong.is_empty() else "; wrong: " + ", ".join(wrong)])


func run() -> void:
	# ---- cold start --------------------------------------------------------------------
	step("cold start: home screen")
	await wait_state("HOME")
	await wait(0.6)
	audit_layout()
	await shot("home")
	expect(_text("PlayButton") == "PLAY", "a new player is offered PLAY")
	expect(_text("CodexCount") == "Codex 3 of 12", "the progress badge shows the codex: %s" % _text("CodexCount"))

	step("settings from home")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.4)
	audit_layout()
	await shot("settings")
	await tap_node("ReducedMotionToggle")
	expect(bool(Save.setting("reduced_motion")), "reduce-motion toggle switches on")
	await tap_node("ReducedMotionToggle")
	expect(not bool(Save.setting("reduced_motion")), "and off again")
	var slider := await wait_for("SfxSlider")
	if slider != null:
		var r := slider.get_global_rect()
		await drag(Vector2(r.position.x + r.size.x * 0.9, r.get_center().y), Vector2(r.position.x + r.size.x * 0.3, r.get_center().y), 0.2)
		expect(float(Save.setting("sfx")) < 0.6, "dragging the SFX slider lowers the volume (now %.2f)" % float(Save.setting("sfx")))
	await tap_node("DoneButton")
	await wait(0.3)
	expect(App.modal_count() == 0, "settings closed")

	step("the codex from home: three found, nine still to find")
	await tap_node("CodexButton")
	await wait_screen("codex")
	await wait(0.5)
	audit_layout()
	await shot("codex_start")
	expect(_text("CodexCount") == "3/12", "the codex counts three of twelve: %s" % _text("CodexCount"))
	await tap_node("EntryRainbow")
	await wait_for("EntryModal")
	await wait(0.3)
	audit_layout()
	expect(App.modal_count() == 1, "an entry that is not found yet opens with a hint instead of a name")
	await tap_node("CloseButton")
	await wait(0.3)
	await tap_node("BackButton")
	await wait_screen("home")

	# ---- the tutorial: three touches ---------------------------------------------------------
	step("first visit: the tutorial is three touches (real touches)")
	await tap_node("PlayButton")
	await wait_screen("ranch")
	await wait(0.6)
	expect(App.state == "TUTORIAL", "a first visit starts in TUTORIAL state")
	var ranch := _ranch()
	var view := _view()
	var hud := _hud()
	var drizzle := _of("drizzle")
	var sunny := _of("sunny")
	var flurry := _of("flurry")
	expect(ranch.clouds().size() == 3 and drizzle > 0 and sunny > 0 and flurry > 0, "three starter clouds are waiting")
	expect(not hud.bottom_visible(), "the bottom bar is hidden: one thing at a time")
	await shot("tutorial_start")
	await tap(view.cloud_pos(sunny))
	await wait_frames(4)
	expect(not _sheet_open(), "another cloud does not react yet")
	await tap(view.cloud_pos(drizzle))
	await wait(0.4)
	expect(_sheet_open() and find("FeedButton") != null, "touch 1: tapping Drizzle opens its sheet")
	audit_layout()
	await shot("tutorial_sheet")
	await tap_node("FeedButton")
	await wait(0.4)
	expect(int(ranch.s["counts"]["fed"]) == 1 and ranch.amount("berry") == 4, "touch 2: Feed costs one berry (%d left)" % ranch.amount("berry"))
	expect(ranch.puffs_ready(drizzle) >= 1, "and the cloud has rain to collect at once")
	await shot("tutorial_fed")
	await tap_node("CollectButton")
	await wait(0.4)
	expect(App.state == "PLAYING", "touch 3: Collect - the tutorial is over")
	expect(ranch.amount("rain") >= 1, "the rain is in the counter at the top (%d)" % ranch.amount("rain"))
	expect(bool(_disk()["tutorial_complete"]), "tutorial completion is saved")
	expect(ranch.codex_has("weather:rain") and ranch.codex_count() == 4, "the first rain is a codex entry (4 of 12)")
	await shot("tutorial_done")
	await tap_node("SheetCloseButton")
	await wait(0.5)
	expect(not _sheet_open() and hud.bottom_visible(), "the sheet closes and the bottom bar is back")
	audit_layout()
	await _check_drawing_matches_rules("home island")

	# ---- collect, grow, pick --------------------------------------------------------------------
	step("collect by the bubble, twice quickly (real touches)")
	App.clock.travel(31.0)
	await wait_frames(4)
	var ready := ranch.puffs_ready(drizzle)
	var rain := ranch.amount("rain")
	var codex := ranch.codex_count()
	expect(ready >= 11, "after its meal the cloud holds a dozen puffs (%d)" % ready)
	var bubble := view.bubble_pos(drizzle)
	await tap(bubble, 0.03)
	await tap(bubble, 0.03)
	await wait_frames(4)
	expect(ranch.amount("rain") == rain + ready, "a double tap on the bubble collects the rain once (%d + %d = %d)" % [rain, ready, ranch.amount("rain")])
	expect(ranch.codex_count() == codex, "collecting rain again adds no second codex entry (T06)")

	step("grow the first plot; pick its berries (real touches)")
	await tap(view.plot_pos("meadow:clover") + Vector2(0, -8))
	await wait(0.4)
	expect(_sheet_open() and find("GrowButton") != null, "tapping a plot opens its sheet")
	audit_layout()
	await shot("plot_sheet")
	rain = ranch.amount("rain")
	await tap_node("GrowButton")
	await wait(0.5)
	expect(ranch.is_grown("meadow:clover") and ranch.amount("rain") == rain - 8, "Grow pays 8 rain and the Clover Patch is in bloom")
	await shot("plot_grown")
	await tap_node("SheetCloseButton")
	await wait(0.3)
	var berries := ranch.amount("berry")
	var on_plot := ranch.berries_on("meadow:clover")
	await tap(view.plot_pos("meadow:clover") + Vector2(0, -8))
	await wait_frames(6)
	expect(on_plot >= 1 and ranch.amount("berry") == berries + on_plot and not _sheet_open(), "tapping a plot with berries picks them (%d + %d)" % [berries, on_plot])

	# ---- things that are refused ----------------------------------------------------------------
	step("refusals say why and cost nothing")
	await tap(view.plot_pos("meadow:sunflower") + Vector2(0, -8))
	await wait(0.4)
	var before := JSON.stringify(ranch.s["res"])
	await tap_node("GrowButton")
	await wait(0.3)
	expect(not ranch.is_grown("meadow:sunflower") and JSON.stringify(ranch.s["res"]) == before, "a plot that cannot be afforded is not grown and nothing is paid")
	expect(_text("SheetStatus").contains("sunshine"), "and the sheet says what is missing: %s" % _text("SheetStatus"))
	await shot("refused_grow")
	await tap_node("SheetCloseButton")
	await wait(0.3)
	# feeding with no berries left (T03): feed until the ranch says no
	var meals := 0
	for round_no in 14:
		var target: int = [sunny, flurry, drizzle][round_no % 3]
		if ranch.amount("berry") <= 0:
			break
		await tap(view.cloud_pos(target))
		await wait(0.3)
		if await tap_node("FeedButton", 1.0):
			meals += 1
		await wait_frames(3)
	expect(ranch.amount("berry") == 0, "every berry was fed (%d meals)" % meals)
	if not _sheet_open():
		await tap(view.cloud_pos(sunny))
		await wait(0.3)
	var fed_before := int(ranch.s["counts"]["fed"])
	await tap_node("FeedButton")
	await wait(0.3)
	expect(ranch.amount("berry") == 0 and int(ranch.s["counts"]["fed"]) == fed_before, "with no berries left a meal is refused and the count stays at zero (T03)")
	expect(_text("SheetStatus").to_lower().contains("no berries"), "and the sheet says so: %s" % _text("SheetStatus"))
	await shot("refused_feed")
	await tap_node("SheetCloseButton")
	await wait(0.3)

	# ---- dragging ---------------------------------------------------------------------------------
	step("drag a cloud: a pad that suits it, one that does not, the resting lane, off the screen (real touches)")
	var from := view.cloud_pos(sunny)
	touch_down(from, 0)
	await wait_frames(2)
	for k in 10:
		touch_move(from.lerp(_over("meadow:a"), float(k + 1) / 10.0), 0)
		await wait_frames(2)
	await wait_frames(4)
	expect(view.drag_id == sunny, "a finger dragged from a cloud picks it up")
	await shot("dragging")
	touch_up(_over("meadow:a"), 0)
	await wait(0.4)
	expect(str(ranch.cloud(sunny)["pad"]) == "meadow:b", "Sunny dropped on a rain pad goes back to its sun pad")
	expect(_text("NoteLabel").contains("sunshine pad"), "and a note says why: %s" % _text("NoteLabel"))
	await shot("drag_refused")
	await _drag_cloud(drizzle, _over("meadow:d"))
	expect(str(ranch.cloud(drizzle)["pad"]) == "meadow:d", "Drizzle dragged to the free rain pad moves there")
	await wait(0.5)
	await _drag_cloud(drizzle, view.lane_rect().get_center())
	expect(ranch.is_roaming(drizzle), "dropped in the resting lane, a cloud roams")
	await wait(0.6)
	await shot("roaming")
	await _drag_cloud(drizzle, Vector2(-60.0, view.cloud_pos(drizzle).y + 200.0))
	expect(ranch.is_roaming(drizzle) and ranch.count_of("drizzle") == 1, "dragged off the edge of the screen it is still on the ranch, where it was")
	await wait(0.5)
	await _drag_cloud(drizzle, _over("meadow:a"))
	expect(str(ranch.cloud(drizzle)["pad"]) == "meadow:a", "and it can be put back on its pad")
	await wait(0.5)

	# ---- the nest ---------------------------------------------------------------------------------
	step("the nest: what does not mix, the order of the parents, an egg (real touches)")
	await tap_node("NestButton")
	await wait(0.4)
	expect(_sheet_open() and find("MixButton") != null, "the Nest button opens the nest")
	audit_layout()
	await shot("nest_sheet")
	await tap_node("MixCloud%d" % sunny)
	await tap_node("MixCloud%d" % flurry)
	await wait_frames(4)
	var clouds_before := JSON.stringify(ranch.s["clouds"])
	await tap_node("MixButton")
	await wait(0.3)
	expect(not ranch.has_egg() and ranch.clouds().size() == 3, "Sunny and Flurry do not mix: no egg, and both parents are still there (T02)")
	expect(_text("SheetStatus").contains("melts"), "the nest says why: %s" % _text("SheetStatus"))
	await shot("nest_refused")
	await tap_node("MixCloud%d" % sunny)
	await tap_node("MixCloud%d" % flurry)
	await wait(3.2)  # the refusal clears
	await tap_node("MixCloud%d" % drizzle)
	await tap_node("MixCloud%d" % sunny)
	await wait_frames(6)
	var forward := _text("SheetStatus")
	await tap_node("MixCloud%d" % drizzle)
	await tap_node("MixCloud%d" % sunny)
	await tap_node("MixCloud%d" % sunny)
	await tap_node("MixCloud%d" % drizzle)
	await wait_frames(6)
	expect(forward.contains("new kind of cloud") and _text("SheetStatus") == forward, "Drizzle then Sunny, or Sunny then Drizzle: the nest promises the same (T01): %s" % forward)
	await shot("nest_picked")
	await tap_node("MixButton")
	await wait(0.6)
	expect(ranch.has_egg() and str(ranch.egg()["type"]) == "rainbow", "they lay an egg")
	expect(ranch.clouds().size() == 3, "and both parents stay on the ranch")
	expect(find("HatchButton") != null and find("MixButton") == null, "the nest now shows the egg: a second egg cannot be started")
	audit_layout()
	await shot("nest_egg")
	var hatch_button := find("HatchButton") as BaseButton
	expect(hatch_button != null and hatch_button.disabled and hatch_button.text.begins_with("Warming"), "an egg that is still warming cannot be hatched: the button says how long it needs")
	await tap_node("SheetCloseButton")
	await wait(0.4)
	expect(_text("NestButton").begins_with("Egg "), "the Nest button counts down: %s" % _text("NestButton"))

	step("the egg keeps warming while the ranch is not on screen, and hatches once (T04)")
	App.handle_back()
	await wait_state("PAUSED")
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.4)
	expect(_text("PlayButton") == "CONTINUE", "home now offers CONTINUE")
	expect(_disk()["ranch"]["egg"].has("type"), "the egg is in the save file")
	App.clock.travel(25.0)
	await tap_node("PlayButton")
	await wait_screen("ranch")
	await wait(0.5)
	ranch = _ranch()
	view = _view()
	hud = _hud()
	expect(App.state == "PLAYING", "the tutorial is not repeated")
	expect(ranch.egg_ready(), "the egg finished while the ranch was closed")
	expect(_text("NestButton") == "Hatch!", "the Nest button says so: %s" % _text("NestButton"))
	await shot("egg_ready")
	var egg_at := view.nest_pos() + Vector2(0, -12.0 * view.unit())
	await tap(egg_at, 0.03)
	await tap(egg_at, 0.03)
	await wait(0.8)
	expect(ranch.count_of("rainbow") == 1 and not ranch.has_egg(), "a double tap on the egg hatches exactly one Rainbow")
	expect(ranch.codex_has("cloud:rainbow"), "it is in the codex")
	expect(find("RevealButton") != null, "the new cloud is introduced with its weather show")
	await wait(0.6)
	audit_layout()
	await shot("reveal")
	await tap_node("RevealButton")
	await wait(0.4)
	if _sheet_open():
		await tap_node("SheetCloseButton")
		await wait(0.4)
	var rainbow := _of("rainbow")
	expect(str(ranch.cloud(rainbow)["pad"]) == "meadow:d", "and it settled on the free rain pad")
	await _check_drawing_matches_rules("home island with its hybrid")

	# ---- pause, back, background ----------------------------------------------------------------
	step("pause freezes the ranch; resume continues; the back button")
	await tap_node("PauseButton")
	await wait_state("PAUSED")
	await wait(0.3)
	audit_layout()
	await shot("paused")
	var frozen := ranch.tick
	await wait(0.5)
	expect(ranch.tick == frozen and get_tree().paused, "nothing moves while paused")
	await tap_node("ResumeButton")
	await wait_state("PLAYING")
	await wait_frames(5)
	expect(ranch.tick > frozen, "resume continues")
	await tap(view.cloud_pos(rainbow))
	await wait(0.3)
	expect(_sheet_open(), "a sheet is open")
	App.handle_back()
	await wait_frames(4)
	expect(not _sheet_open() and App.state == "PLAYING", "the back button closes the sheet first")
	App.handle_back()
	await wait_state("PAUSED")
	App.handle_back()
	await wait_state("PLAYING")
	expect(App.state == "PLAYING", "then it pauses, and from the pause menu it resumes")

	step("app sent to the background: paused and saved")
	var hatched := int(ranch.s["counts"]["hatched"])
	App.notification(NOTIFICATION_APPLICATION_PAUSED)
	Save.notification(NOTIFICATION_APPLICATION_PAUSED)
	await wait_frames(4)
	expect(App.state == "PAUSED", "backgrounding the app pauses the ranch")
	expect(int(_disk()["ranch"]["counts"]["hatched"]) == hatched, "save is flushed on background")

	step("back after three hours, then after ten: time away counts for four (T05)")
	App.clock.travel(3.0 * 3600.0)
	await tap_node("ResumeButton")
	await wait_state("PLAYING")
	expect(await wait_for("AwayModal") != null, "a welcome-back note says what the ranch made meanwhile")
	await wait(0.3)
	audit_layout()
	await shot("welcome_back")
	expect(find("AwayCapNote") == null, "three hours counted in full")
	expect(ranch.puffs_ready(flurry) >= 18, "an unfed cloud made its three hours' worth (%d puffs)" % ranch.puffs_ready(flurry))
	await tap_node("OkButton")
	await wait(0.4)
	for id in [drizzle, sunny, flurry, rainbow]:
		await tap(view.bubble_pos(int(id)))
		await wait_frames(4)
	expect(ranch.amount("sun") >= 18 and ranch.amount("snow") >= 18, "and it is there to collect (%d sunshine, %d snow)" % [ranch.amount("sun"), ranch.amount("snow")])
	expect(ranch.codex_count() == 7, "sunshine and snow are new codex entries (7 of 12)")
	App.clock.travel(10.0 * 3600.0)
	expect(await wait_for("AwayModal") != null, "another note after ten hours away")
	await wait(0.3)
	expect(find("AwayCapNote") != null, "this one says that time away counts for up to four hours")
	await shot("welcome_back_capped")
	expect(ranch.puffs_ready(flurry) == 24, "ten hours away made four hours' worth: 24 puffs, not 60 (%d)" % ranch.puffs_ready(flurry))
	await tap_node("OkButton")
	await wait(0.4)
	for id in [drizzle, sunny, flurry, rainbow]:
		await tap(view.bubble_pos(int(id)))
		await wait_frames(4)

	# ---- rewards ------------------------------------------------------------------------------------
	step("quests: a milestone reward is claimed once; a decoration is placed (real touches)")
	expect(_text("QuestsButton") == "Quests (1)", "the Quests button shows that a reward is waiting: %s" % _text("QuestsButton"))
	await tap_node("QuestsButton")
	await wait_for("QuestModal")
	await wait(0.4)
	audit_layout()
	await shot("quests")
	await tap_node("BridgeButton")
	await wait(0.3)
	expect(not ranch.zone_unlocked("sunset") and _text("BridgeStatus").contains("Restore"), "the bridge cannot be built yet, and says what it needs first: %s" % _text("BridgeStatus"))
	await tap_node("ClaimM6Button")
	await wait(0.3)
	expect(ranch.deco_unlocked("pinwheel") and ranch.claimed("m6"), "claiming the first milestone unlocks the Pinwheel")
	expect(find("ClaimM6Button") == null, "and it cannot be claimed again")
	await tap_node("CloseButton")
	await wait(0.4)
	await tap(view.deco_pos() + Vector2(0, -16.0 * view.unit()))
	await wait(0.4)
	expect(_sheet_open() and find("PlacePinwheelButton") != null, "tapping the signpost offers the decoration")
	audit_layout()
	await shot("deco_sheet")
	codex = ranch.codex_count()
	await tap_node("PlacePinwheelButton")
	await wait(0.4)
	expect(ranch.deco_at("meadow") == "pinwheel" and ranch.codex_count() == codex + 1, "the Pinwheel stands on the island and fills a codex entry")
	await tap_node("TakeAwayButton")
	await wait(0.3)
	await tap_node("PlacePinwheelButton")
	await wait(0.3)
	expect(ranch.codex_count() == codex + 1, "taking it away and placing it again adds no second entry (T06)")
	await tap_node("SheetCloseButton")
	await wait(0.3)
	await shot("decorated")

	step("a locked island says how it opens, and nothing on it reacts")
	await tap_node("NextIslandButton")
	await wait(0.6)
	expect(str(_game().get("zone_id")) == "sunset" and not ranch.zone_unlocked("sunset"), "the arrow shows the next island, still locked")
	expect(_text("NoteLabel").contains("Rainbow Bridge"), "a note says how to open it: %s" % _text("NoteLabel"))
	audit_layout()
	await shot("locked_island")
	await tap(view.plot_pos("sunset:peach") + Vector2(0, -8))
	await wait_frames(6)
	expect(not _sheet_open(), "nothing on a locked island reacts to touches")
	await tap_node("PrevIslandButton")
	await wait(0.5)
	expect(str(_game().get("zone_id")) == "meadow", "and back")

	# ---- the long game -------------------------------------------------------------------------------
	step("the auto-rancher plays on: the meadow is restored and the bridge built")
	_game().set("autoplay", true)
	expect(await wait_until(func() -> bool: return ranch.zone_restored("meadow"), 240.0), "the home island is restored")
	await wait(1.0)
	await shot("meadow_restored")
	expect(await wait_until(func() -> bool: return ranch.zone_unlocked("sunset"), 300.0), "the Rainbow Bridge is built and Sunset Isle opens")
	expect(ranch.claimed("quest:bridge") and (ranch.s["zones"] as Array).count("sunset") == 1, "once")
	_game().set("autoplay", false)
	await wait(0.6)
	if find("RevealButton") != null:
		await tap_node("RevealButton")
		await wait(0.3)

	step("another island, and carrying a cloud across by hand (real touches)")
	await tap_node("NextIslandButton")
	await wait(0.6)
	expect(str(_game().get("zone_id")) == "sunset" and _text("IslandName") == "Sunset Isle", "the arrow shows the next island: %s" % _text("IslandName"))
	audit_layout()
	await shot("sunset_isle")
	# a roaming cloud is shown over every island: carry one across by hand
	await tap_node("PrevIslandButton")
	await wait(0.5)
	var mover := _of("rainbow")
	await _drag_cloud(mover, view.lane_rect().get_center())
	expect(ranch.is_roaming(mover), "a Rainbow is lifted off its pad on the home island")
	await tap_node("NextIslandButton")
	await wait(0.8)
	await _drag_cloud(mover, _over("sunset:a"))
	expect(str(ranch.cloud(mover)["pad"]) == "sunset:a", "and set down on a sun pad on Sunset Isle: clouds move between islands by resting")
	await wait(0.6)
	await _check_drawing_matches_rules("Sunset Isle")
	await shot("moved_between_islands")

	step("the auto-rancher finishes the game")
	_game().set("autoplay", true)
	var guard := 0
	while not ranch.complete() and guard < 80:
		guard += 1
		await wait(10.0)
		if find("RevealButton") != null:
			await tap_node("RevealButton")
		if guard == 12:
			await shot("gameplay_later")
	expect(ranch.complete(), "every island restored, every reward claimed, the codex full (after %d s more)" % (guard * 10))
	expect(ranch.count_of("aurora") == 1, "Aurora is awake, once")
	expect(ranch.codex_count() == 12, "12 of 12 codex entries")
	expect(_hud().goal_text().contains("Enjoy"), "the goal line says there is nothing left to do: %s" % _hud().goal_text())
	_game().set("autoplay", false)
	await wait(0.6)
	if find("RevealButton") != null:
		await tap_node("RevealButton")
		await wait(0.3)
	_game().call("show_zone", "peak")
	await wait(1.0)
	audit_layout()
	await shot("frost_peak_complete")

	step("the codex and home show what was really done")
	await tap_node("CodexButton")
	await wait_screen("codex")
	await wait(0.5)
	audit_layout()
	expect(_text("CodexCount") == "12/12", "the codex is full: %s" % _text("CodexCount"))
	await shot("codex_full")
	await tap_node("EntryAurora")
	await wait_for("EntryModal")
	await wait(0.4)
	audit_layout()
	await shot("codex_entry")
	await tap_node("CloseButton")
	await wait(0.3)
	await tap_node("BackButton")
	await wait_screen("ranch")
	await wait(0.4)
	App.handle_back()
	await wait_state("PAUSED")
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.6)
	audit_layout()
	expect(_text("CodexCount") == "Codex 12 of 12", "home shows the full codex: %s" % _text("CodexCount"))
	expect(_text("ProgressLine").contains("Sky Keeper"), "and the title that was earned: %s" % _text("ProgressLine"))
	var saved := _disk()
	expect((saved["ranch"]["codex"] as Array).size() == 12 and (saved["ranch"]["restored"] as Array).size() == 3, "all of it is in the save file")
	await shot("home_end")
