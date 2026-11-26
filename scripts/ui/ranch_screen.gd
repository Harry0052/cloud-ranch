extends Screen
## The ranch: Cloud Ranch's game screen. It tells the rules what time it is,
## turns touches into actions (tap a cloud to look at it, tap its bubble to
## collect, drag it to a pad, tap a plot, the nest or a signpost), shows what
## happened, and keeps the save current. All the rules live in Ranch.

const DRAG_START := 14.0
const TAP_SLOP := 24.0

## The rules (also reachable as `sim`, which the shared soak bot looks for).
var ranch: Ranch
var sim: Ranch
var view: RanchView
var hud: RanchHud
var sheet: RanchSheet
## The reference rancher plays (play-test bot, store screenshots).
var autoplay: bool = false
var pilot: RanchPilot
var zone_id: String = "meadow"
## 0: tap the cloud, 1: feed it, 2: collect - then the tutorial is over.
var tutorial_step: int = 0
var tutorial_cloud: int = 0

var _coach: Coach
var _burst: Burst
var _note: PanelContainer
var _note_label: Label
var _note_left: float = 0.0
var _reveal: Control
var _sheet_kind: String = ""
var _sheet_id: Variant = null
var _live: Array[Callable] = []
var _status: Label
var _status_left: float = 0.0
var _status_text: String = ""
var _mix_pick: Array[int] = []
var _press: Dictionary = {}
var _pilot_wait: float = 0.0
var _save_wait: float = 0.0
var _pending_away: Dictionary = {}
var _leaving: bool = false


func _enter() -> void:
	ranch = Progress.ranch(Save.data)
	sim = ranch
	pilot = RanchPilot.new(ranch)
	zone_id = str(screen_args.get("zone", ranch.zone_ids()[0]))
	if not ranch.zone_ids().has(zone_id):
		zone_id = ranch.zone_ids()[0]

	add_child(SkyBackdrop.new())
	view = RanchView.new()
	view.name = "RanchView"
	view.ranch = ranch
	view.zone_id = zone_id
	add_child(view)
	_burst = Burst.new()
	add_child(_burst)
	hud = RanchHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: App.pause())
	hud.goal_pressed.connect(_open_quests)
	hud.nav_pressed.connect(_on_nav)
	hud.zone_step.connect(_step_zone)
	sheet = RanchSheet.new()
	sheet.name = "SheetLayer"
	add_child(sheet)
	sheet.closed.connect(_on_sheet_closed)
	_build_note()
	_coach = Coach.new()
	_coach.max_width = 250.0
	_coach.font_size = 17.0
	add_child(_coach)

	var in_tutorial := not bool(Save.data["tutorial_complete"])
	App.set_state("TUTORIAL" if in_tutorial else "PLAYING")
	if in_tutorial:
		for c in ranch.clouds():
			if str(c["type"]) == "drizzle" and not str(c["pad"]).is_empty():
				tutorial_cloud = int(c["id"])
		if tutorial_cloud == 0:  # a damaged save with no Drizzle on a pad: nothing to teach with
			_finish_tutorial(false)
		else:
			zone_id = str(ranch.pad(str(ranch.cloud(tutorial_cloud)["pad"]))["zone"])
			view.zone_id = zone_id
	Audio.play_music("theme")
	# the time since the ranch was last looked at (the app may have been closed for hours)
	var away := ranch.advance(App.clock.now())
	ranch.events.clear()
	_layout()
	view.snap()
	hud.refresh.call_deferred(ranch, zone_id)
	if float(away["counted"]) >= float(ranch.tuning()["away"]["notice_seconds"]) and not in_tutorial:
		_pending_away = away
	Save.commit()


# ---- every frame --------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _leaving:
		return
	var passed := ranch.advance(App.clock.now())
	if float(passed["counted"]) >= float(ranch.tuning()["away"]["notice_seconds"]) and App.state == "PLAYING":
		_pending_away = passed  # the app was in the background, or the game sat paused
	if not _pending_away.is_empty() and App.state == "PLAYING" and App.modal_count() == 0:
		var away := _pending_away
		_pending_away = {}
		_welcome_back(away)
	if autoplay and App.state == "PLAYING":
		_pilot_wait -= delta
		if _pilot_wait <= 0.0:
			_pilot_wait = 0.25
			pilot.act(2)
	for e in ranch.events:
		_on_event(e)
	ranch.events.clear()
	_layout()
	hud.refresh(ranch, zone_id)
	for fn in _live:
		fn.call()
	_update_status(delta)
	_update_note(delta)
	_update_tutorial()
	# production moves the save all the time: write it out every few seconds
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = 15.0
		Save.commit()


func _layout() -> void:
	var vp := App.viewport_size()
	var in_tutorial := App.state == "TUTORIAL" or (App.state == "PAUSED" and not bool(Save.data["tutorial_complete"]))
	hud.set_bottom_visible(not sheet.showing and not in_tutorial)
	var top := hud.top_reserved()
	var bottom := minf(hud.bottom_reserved(), sheet.top_y() - 6.0)
	view.area = Rect2(0.0, top, vp.x, maxf(120.0, bottom - top))
	view.selected_cloud = int(_sheet_id) if _sheet_kind == "cloud" else 0
	view.selected_plot = str(_sheet_id) if _sheet_kind == "plot" else ""
	view.selected_nest = _sheet_kind == "nest"
	view.selected_deco = _sheet_kind == "deco"


# ---- touches ------------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if _leaving or autoplay or App.state == "PAUSED":
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _press.is_empty():
				_press = {"index": touch.index, "from": touch.position, "at": touch.position, "hit": view.pick(touch.position), "dragging": false}
		elif not _press.is_empty() and touch.index == int(_press["index"]):
			var press := _press
			_press = {}
			if bool(press["dragging"]):
				_drop(int(press["hit"]["id"]), touch.position)
			elif touch.position.distance_to(press["from"]) <= TAP_SLOP:
				_tap(press["hit"])
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _press.is_empty() or drag.index != int(_press["index"]):
			return
		_press["at"] = drag.position
		var hit: Dictionary = _press["hit"]
		if not bool(_press["dragging"]) and str(hit["kind"]) == "cloud" and App.state == "PLAYING" \
				and drag.position.distance_to(_press["from"]) > DRAG_START:
			_press["dragging"] = true
			view.drag_id = int(hit["id"])
			view.squish(int(hit["id"]), 0.2)
			Audio.play("pop")
			App.haptic(10)
		if bool(_press["dragging"]):
			view.drag_pos = drag.position


## A finger left the screen in a way the game never saw (pause, a dialog): forget it.
func _cancel_touch() -> void:
	_press = {}
	view.drag_id = 0


func _tap(hit: Dictionary) -> void:
	var kind := str(hit["kind"])
	if App.state == "TUTORIAL":
		# the first three touches are guided: only the cloud being taught reacts
		if kind == "cloud" and int(hit["id"]) == tutorial_cloud:
			_open_cloud(tutorial_cloud)
		elif kind == "bubble" and int(hit["id"]) == tutorial_cloud and tutorial_step >= 2:
			_collect(tutorial_cloud)
		return
	match kind:
		"bubble":
			_collect(int(hit["id"]))
		"cloud":
			_open_cloud(int(hit["id"]))
		"egg":
			_hatch()
		"nest":
			_open_nest()
		"plot":
			var plot_id := str(hit["id"])
			if ranch.is_grown(plot_id) and ranch.berries_on(plot_id) >= 1:
				_pick(plot_id)
			else:
				_open_plot(plot_id)
		"deco":
			if (ranch.s["decos"] as Array).is_empty():
				say("Decorations are rewards for filling the codex. Look in Quests.", false)
			else:
				_open_deco()
		_:
			if sheet.showing:
				sheet.close_sheet()


func _drop(id: int, at: Vector2) -> void:
	var c := ranch.cloud(id)
	view.drag_id = 0
	if c.is_empty():
		return
	var target := view.drop_target(at, str(c["type"]))
	match str(target["kind"]):
		"pad":
			var res := ranch.move(id, str(target["pad"]))
			if not bool(res["ok"]):
				say(str(res["text"]))
			_after_action()
		"lane":
			ranch.move(id, "")
			_after_action()
		_:
			pass  # let go over nothing: it glides back to where it was
	view.squish(id, -0.2)


# ---- actions ---------------------------------------------------------------------------------
func _feed(id: int) -> void:
	var res := ranch.feed(id)
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	_after_action()


func _collect(id: int) -> void:
	var res := ranch.collect(id)
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	_after_action()


func _pick(plot_id: String) -> void:
	var res := ranch.pick(plot_id)
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	_after_action()


func _grow(plot_id: String) -> void:
	var res := ranch.grow(plot_id)
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	else:
		_open_plot.call_deferred(plot_id)  # the sheet now shows the grown plot
	_after_action()


func _hatch() -> void:
	var res := ranch.hatch()
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	elif sheet.showing:
		sheet.close_sheet()  # out of the way: the new cloud is the thing to look at
	_after_action()


func _mix() -> void:
	if _mix_pick.size() < 2:
		_refuse("Pick two clouds to mix.")
		return
	var res := ranch.mix(_mix_pick[0], _mix_pick[1])
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	else:
		_mix_pick.clear()
		_open_nest.call_deferred()
	_after_action()


func _place(deco_id: String) -> void:
	var res := ranch.place_deco(zone_id, deco_id)
	if not bool(res["ok"]):
		_refuse(str(res["text"]))
	else:
		_open_deco.call_deferred()
	_after_action()


func _after_action() -> void:
	_save_wait = minf(_save_wait, 0.4)


## A refusal: said in the open sheet if there is one, else in a note above the buttons.
func _refuse(text: String) -> void:
	Audio.play("nope")
	App.haptic(20)
	if sheet.showing and _status != null and is_instance_valid(_status):
		_status_text = text
		_status_left = 3.0
		_status.text = text
		_status.add_theme_color_override("font_color", Pal.DANGER)
		Fx.punch(_status, 0.06, 0.2)
	else:
		say(text, false)


## A short note above the bottom buttons that fades by itself.
func say(text: String, with_sound: bool = true) -> void:
	if with_sound:
		Audio.play("nope")
	_note_label.text = text
	_note_left = 3.2
	_note.visible = true
	_note.modulate.a = 1.0


# ---- what the rules report ---------------------------------------------------------------------
func _on_event(e: Dictionary) -> void:
	match str(e["type"]):
		"fed":
			Audio.play("feed")
			App.haptic(12)
			view.squish(int(e["id"]), 0.24)
			if _shown(int(e["id"])):
				_burst.sparkle(view.cloud_pos(int(e["id"])), Pal.BERRY, 8)
		"collected":
			Audio.play("collect")
			App.haptic(12)
			var id := int(e["id"])
			view.squish(id, -0.2)
			if _shown(id):  # weather collected on another island just counts up at the top
				var at := view.bubble_pos(id)
				var gained: Dictionary = e["gained"]
				for res in Ranch.ELEMENTS:
					if gained.has(res):
						hud.pop(at, "+%d %s" % [int(gained[res]), str(Ranch.RESOURCE_NAMES[res])], Pal.INK)
						_burst.sparkle(at, Pal.weather(res), 6)
		"picked":
			Audio.play("pick")
			App.haptic(10)
			if str(ranch.plot(str(e["plot"]))["zone"]) == zone_id:
				var plot_at := view.plot_pos(str(e["plot"])) + Vector2(0, -24.0)
				hud.pop(plot_at, "+%d %s" % [int(e["berries"]), "berry" if int(e["berries"]) == 1 else "berries"], Pal.INK)
		"grown":
			Audio.play("grow")
			App.haptic(25)
			if str(e["zone"]) == zone_id:
				_burst.confetti(view.plot_pos(str(e["plot"])) + Vector2(0, -20.0), [Pal.MINT, Pal.SUN, Pal.BLUSH, Pal.CREAM], 26)
			hud.banner("%s is in bloom!" % str(ranch.plot(str(e["plot"]))["name"]), Pal.MINT_DEEP)
		"restored":
			Audio.play("restore")
			App.haptic(40)
			_burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.42), [Pal.MINT, Pal.SUN, Pal.BLUSH, Pal.LAVENDER, Pal.CREAM], 60)
			hud.banner("%s is restored!" % str(ranch.zone(str(e["zone"]))["name"]), Pal.LAVENDER_DEEP)
			if int(e["woke"]) > 0:
				view.pop_in(int(e["woke"]))
				_show_reveal(str(e["woke_type"]), true, "woke")
			Save.flush()
		"moved":
			Audio.play("place")
			if int(e.get("displaced", 0)) > 0:
				view.squish(int(e["displaced"]), 0.2)
		"mixed":
			Audio.play("mix")
			App.haptic(25)
			hud.banner("An egg!", Pal.LAVENDER_DEEP)
			Save.flush()
		"egg_ready":
			Audio.play("egg_ready")
			hud.banner("The egg is ready!", Pal.LAVENDER_DEEP)
		"hatched":
			Audio.play("hatch")
			App.haptic(40)
			view.pop_in(int(e["id"]))
			_show_reveal(str(e["cloud"]), bool(e["new"]), "hatched")
			Save.flush()
		"discovered":
			var entry := GameData.codex_entry(str(e["entry"]))
			if str(entry["kind"]) != "cloud":
				Audio.play("discover")
				hud.banner("Codex: %s (%d of %d)" % [str(entry["name"]), int(e["count"]), Progress.codex_total()], Pal.LAVENDER_DEEP, 19.0)
		"claimed":
			Audio.play("unlock")
			App.haptic(30)
			Save.flush()
		"zone_unlocked":
			Audio.play("unlock")
			say("New island: %s. Use the arrows to visit it." % str(ranch.zone(str(e["zone"]))["name"]), false)
			Save.flush()
		"deco_unlocked":
			say("%s unlocked. Tap an island's signpost to place it." % str(GameData.deco(str(e["deco"]))["name"]), false)
		"decorated":
			Audio.play("place")
		"bridge_built":
			Audio.play("restore")
			hud.banner("The Rainbow Bridge is built!", Pal.LAVENDER_DEEP)


func _shown(id: int) -> bool:
	var c := ranch.cloud(id)
	return not c.is_empty() and view.shows(c)


# ---- the tutorial: three touches -----------------------------------------------------------------
func _update_tutorial() -> void:
	if App.state != "TUTORIAL":
		if _coach.is_showing() and tutorial_step >= 0:
			_coach.hide_hint()
		return
	if int(ranch.s["counts"]["collected"]) > 0:
		_finish_tutorial(true)
		return
	tutorial_step = 0
	if int(ranch.s["counts"]["fed"]) > 0:
		tutorial_step = 2
	elif _sheet_kind == "cloud" and int(_sheet_id) == tutorial_cloud:
		tutorial_step = 1
	var who := ranch.type_name("drizzle")
	match tutorial_step:
		0:
			_coach.show_hint("Tap %s" % who, view.cloud_pos(tutorial_cloud), "tap", "below")
		1:
			var feed := _find("FeedButton")
			if feed != null:
				_coach.show_hint("Feed %s a berry" % who, feed.get_global_rect().get_center() + Vector2(0, 8.0), "tap", "above")
		2:
			var collect := _find("CollectButton")
			if collect != null and sheet.showing:
				_coach.show_hint("Now collect the rain", collect.get_global_rect().get_center() + Vector2(0, 8.0), "tap", "above")
			else:
				_coach.show_hint("Tap the bubble to collect the rain", view.bubble_pos(tutorial_cloud) + Vector2(0, 22.0), "tap", "below")


func _finish_tutorial(celebrate: bool) -> void:
	if bool(Save.data["tutorial_complete"]) and App.state != "TUTORIAL":
		return
	Save.data["tutorial_complete"] = true
	Save.flush()
	_coach.hide_hint()
	App.set_state("PLAYING")
	if celebrate:
		hud.banner("Your ranch is open!", Pal.MINT_DEEP)
		_burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.MINT, Pal.SUN, Pal.BLUSH, Pal.LAVENDER], 40)
		Audio.play("unlock")


func _find(node_name: String) -> Control:
	var n := sheet.find_child(node_name, true, false)
	return n as Control if n != null and (n as Control).is_visible_in_tree() else null


# ---- sheets -----------------------------------------------------------------------------------
func _start_sheet(kind: String, id: Variant, title: String, subtitle: String, icon: Control) -> VBoxContainer:
	_sheet_kind = kind
	_sheet_id = id
	_live.clear()
	_status = null
	_status_left = 0.0
	var body := sheet.begin(title, subtitle, icon)
	return body


func _on_sheet_closed() -> void:
	_sheet_kind = ""
	_sheet_id = null
	_live.clear()
	_status = null
	_mix_pick.clear()


func _add_status(body: VBoxContainer, text: String) -> Label:
	_status = UI.label(text, 15, Pal.INK_SOFT, false, HORIZONTAL_ALIGNMENT_LEFT)
	_status.name = "SheetStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = UI.fs(15) * 2.5
	body.add_child(_status)
	_status_text = text
	return _status


## Shows `text` in the sheet's status line unless a refusal is still being shown there.
func _set_status(text: String) -> void:
	if _status == null or not is_instance_valid(_status) or _status_left > 0.0:
		return
	if _status.text != text:
		_status.text = text
		_status.add_theme_color_override("font_color", Pal.INK_SOFT)


func _update_status(delta: float) -> void:
	if _status_left > 0.0:
		_status_left -= delta


func _open_cloud(id: int) -> void:
	var c := ranch.cloud(id)
	if c.is_empty():
		return
	var type := str(c["type"])
	var def := ranch.type_def(type)
	Audio.play("tap")
	view.squish(id, -0.16)
	var body := _start_sheet("cloud", id, str(def["name"]), str(def["kind"]), Glyph.new("cloud", 58.0, {"type": type, "alive": true}))
	_add_status(body, "")
	var holds := UI.hbox(8)
	body.add_child(holds)
	var icons := UI.hbox(2)
	for e in def["elements"]:
		icons.add_child(Glyph.new("symbol", 22.0, {"id": str(e)}))
	holds.add_child(icons)
	var cap := float(ranch.tuning()["puffs"]["cap"])
	var bar := KitBar.new(0.0, Pal.MINT_DEEP, 16.0)
	bar.name = "PuffBar"
	bar.track = Draw.alpha(Pal.INK, 0.1)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holds.add_child(bar)
	var count := UI.label("", 15, Pal.INK, true)
	count.name = "PuffCount"
	count.custom_minimum_size.x = UI.fs(15) * 4.2
	holds.add_child(count)
	var buttons := UI.hbox(8)
	body.add_child(buttons)
	var feed := UI.button("Feed", "primary")
	feed.name = "FeedButton"
	feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed.sound = ""
	feed.pressed.connect(func() -> void: _feed(id))
	buttons.add_child(feed)
	var collect := UI.button("Collect", "accent")
	collect.name = "CollectButton"
	collect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	collect.sound = ""
	collect.pressed.connect(func() -> void: _collect(id))
	buttons.add_child(collect)
	var cost := int(ranch.tuning()["feed"]["cost"])
	_live.append(func() -> void:
		var now := ranch.cloud(id)
		if now.is_empty():
			return
		var ready := ranch.puffs_ready(id)
		bar.value = float(now["puffs"]) / cap
		count.text = "%d of %d" % [ready, int(cap)]
		collect.text = "Collect %d" % ready if ready > 0 else "Collect"
		collect.disabled = ready < 1
		feed.text = "Feed (%d %s)" % [cost, "berry" if cost == 1 else "berries"]
		feed.disabled = App.state == "TUTORIAL" and int(ranch.s["counts"]["fed"]) > 0
		if str(now["pad"]).is_empty():
			_set_status("Resting. Drag %s onto a pad that suits it and it gets to work." % str(def["name"]))
		elif ready >= int(cap):
			_set_status("Holding all it can. Collect it!")
		elif float(now["fed"]) > 0.0:
			_set_status("Fed and busy: %s more of full speed." % Ranch.time_text(float(now["fed"])))
		else:
			_set_status("Hungry. It makes a little by itself; a berry makes it pour for %d s." % int(ranch.tuning()["feed"]["seconds"])))


func _open_plot(plot_id: String) -> void:
	var p := ranch.plot(plot_id)
	if p.is_empty():
		return
	Audio.play("tap")
	var grown := ranch.is_grown(plot_id)
	var body := _start_sheet("plot", plot_id, str(p["name"]), "In bloom" if grown else "Waiting for weather", Glyph.new("plot", 58.0, {"art": str(p["art"]), "grown": true}))
	if grown:
		_add_status(body, "")
		var pick := UI.button("Pick", "primary")
		pick.name = "PickButton"
		pick.sound = ""
		pick.pressed.connect(func() -> void: _pick(plot_id))
		body.add_child(pick)
		_live.append(func() -> void:
			var n := ranch.berries_on(plot_id)
			pick.text = "Pick %d %s" % [n, "berry" if n == 1 else "berries"] if n > 0 else "No berries yet"
			pick.disabled = n < 1
			var per := 60.0 / maxf(0.0001, ranch.berry_rate(plot_id) * 60.0)
			_set_status("Grows a berry every %d s and holds %d. Clouds eat berries." % [int(round(per)), int(ranch.berry_cap(plot_id))]))
		return
	var cost: Dictionary = p["cost"]
	_add_status(body, "")
	var needs := UI.hbox(8)
	needs.name = "CostRow"
	body.add_child(needs)
	var rows: Array = []
	for res in Ranch.ELEMENTS:
		if not cost.has(res):
			continue
		var chip := UI.hbox(4)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.alignment = BoxContainer.ALIGNMENT_CENTER
		var mark := Glyph.new("check", 20.0, {"on": false})
		chip.add_child(mark)
		chip.add_child(Glyph.new("symbol", 22.0, {"id": res}))
		var l := UI.label("", 16, Pal.INK, true)
		chip.add_child(l)
		needs.add_child(chip)
		rows.append([res, mark, l])
	var grow := UI.button("Grow", "primary")
	grow.name = "GrowButton"
	grow.sound = ""
	grow.pressed.connect(func() -> void: _grow(plot_id))
	body.add_child(grow)
	_live.append(func() -> void:
		var short := ranch.missing(cost)
		for row in rows:
			var res := str(row[0])
			var has := ranch.amount(res)
			(row[2] as Label).text = "%d/%d" % [mini(has, int(cost[res])), int(cost[res])]
			var mark := row[1] as Glyph
			var on := not short.has(res)
			if bool(mark.args.get("on", false)) != on:
				mark.args["on"] = on
				mark.queue_redraw()
		grow.set_kind("primary" if short.is_empty() else "secondary")
		_set_status("Ready to grow. It will give berries from then on." if short.is_empty() else "Still needs %s." % ranch.cost_text(short)))


func _open_nest() -> void:
	Audio.play("tap")
	if ranch.has_egg():
		var type := str(ranch.egg()["type"])
		var known := ranch.codex_has("cloud:" + type)
		var body := _start_sheet("nest", "egg", "%s egg" % ranch.type_name(type) if known else "A mystery egg", "The nest holds one egg at a time", null)
		_add_status(body, "")
		var bar := KitBar.new(0.0, Pal.MINT_DEEP, 16.0)
		bar.name = "EggBar"
		bar.track = Draw.alpha(Pal.INK, 0.1)
		body.add_child(bar)
		var hatch := UI.button("Hatch", "primary", "star")
		hatch.name = "HatchButton"
		hatch.sound = ""
		hatch.pressed.connect(_hatch)
		body.add_child(hatch)
		_live.append(func() -> void:
			if not ranch.has_egg():
				return
			var e := ranch.egg()
			bar.value = 1.0 - float(e["left"]) / maxf(1.0, float(e["total"]))
			hatch.disabled = not ranch.egg_ready()
			hatch.text = "Hatch!" if ranch.egg_ready() else "Warming: %s" % Ranch.time_text(float(e["left"]))
			_set_status("Ready! Tap Hatch to meet your new cloud." if ranch.egg_ready() else "It will be ready soon. Feed your clouds while you wait."))
		return
	var body := _start_sheet("nest", "mix", "The nest", "Pick two clouds to mix. The order never matters.", null)
	_add_status(body, "")
	var picks := HFlowContainer.new()
	picks.name = "MixClouds"
	picks.add_theme_constant_override("h_separation", 6)
	picks.add_theme_constant_override("v_separation", 6)
	body.add_child(picks)
	var buttons: Dictionary = {}
	for c in ranch.clouds():
		var id := int(c["id"])
		var b := UI.button(ranch.type_name(str(c["type"])), "secondary")
		b.name = "MixCloud%d" % id
		b.custom_minimum_size = Vector2(96.0, 48.0)
		b.pressed.connect(func() -> void:
			if _mix_pick.has(id):
				_mix_pick.erase(id)
			elif _mix_pick.size() < 2:
				_mix_pick.append(id)
			else:
				_mix_pick[1] = id)
		picks.add_child(b)
		buttons[id] = b
	var mix := UI.button("Mix", "primary", "heart")
	mix.name = "MixButton"
	mix.sound = ""
	mix.pressed.connect(_mix)
	body.add_child(mix)
	var book := UI.label(_recipe_lines(), 14, Pal.INK_SOFT)
	book.name = "RecipeBook"
	book.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(book)
	_live.append(func() -> void:
		for id in buttons:
			var b: KitButton = buttons[id]
			var want := "accent" if _mix_pick.has(id) else "secondary"
			if b.kind != want:
				b.set_kind(want)
		if _mix_pick.size() < 2:
			mix.set_kind("secondary")
			_set_status("Pick two clouds." if _mix_pick.is_empty() else "Pick one more cloud.")
			return
		var preview := ranch.mix_preview(_mix_pick[0], _mix_pick[1])
		mix.set_kind("primary" if bool(preview["ok"]) else "secondary")
		if bool(preview["ok"]):
			var makes := ranch.type_name(str(preview["makes"])) if bool(preview["known"]) else "a new kind of cloud"
			_set_status("These two will make %s. The egg takes %s." % [makes, Ranch.time_text(float(preview["seconds"]))])
		else:
			_set_status(str(preview["text"])))


func _recipe_lines() -> String:
	var lines: PackedStringArray = []
	for r in GameData.db()["recipes"]:
		var makes := str(r["makes"])
		var known := ranch.codex_has("cloud:" + makes)
		lines.append("%s = %s" % [str(r["hint"]), ranch.type_name(makes) if known else "?"])
	return "Recipes: " + "   ".join(lines)


func _open_deco() -> void:
	Audio.play("tap")
	var body := _start_sheet("deco", zone_id, "Decorate %s" % str(ranch.zone(zone_id)["name"]), "A decoration stands on one island at a time", null)
	_add_status(body, "")
	var placed := ranch.deco_at(zone_id)
	for d in GameData.db()["decos"]:
		var id := str(d["id"])
		var row := UI.hbox(10)
		row.add_child(Glyph.new("deco" if ranch.deco_unlocked(id) else "unknown", 44.0, {"id": id}))
		var text := UI.label(str(d["name"]), 16, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(text)
		if not ranch.deco_unlocked(id):
			text.text = "%s: a codex reward" % str(d["name"])
			text.add_theme_color_override("font_color", Pal.INK_SOFT)
		elif placed == id:
			var take := UI.button("Take away", "secondary")
			take.name = "TakeAwayButton"
			take.pressed.connect(func() -> void: _place(""))
			row.add_child(take)
		else:
			var put := UI.button("Place", "primary")
			put.name = "Place%sButton" % id.to_pascal_case()
			put.pressed.connect(func() -> void: _place(id))
			row.add_child(put)
		body.add_child(row)
	_set_status("Decorations are for looks, and each one fills a codex entry the first time it is placed.")


# ---- places to go ------------------------------------------------------------------------------
func _on_nav(what: String) -> void:
	match what:
		"codex":
			leave_to("codex")
		"quests":
			_open_quests()
		"nest":
			if ranch.egg_ready():
				_hatch()
			else:
				_open_nest()


func _open_quests() -> void:
	if App.state != "PLAYING":
		return
	_cancel_touch()
	App.push_modal(QuestModal.build(ranch))


func _step_zone(dir: int) -> void:
	var ids := ranch.zone_ids()
	var i := clampi(ids.find(zone_id) + dir, 0, ids.size() - 1)
	show_zone(ids[i])


## Looks at another island (locked ones can be looked at too: they say how to open them).
func show_zone(id: String) -> void:
	if id == zone_id or not ranch.zone_ids().has(id):
		return
	zone_id = id
	view.zone_id = id
	if sheet.showing and _sheet_kind != "cloud" and _sheet_kind != "nest":
		sheet.close_sheet()
	_cancel_touch()
	view.snap.call_deferred()
	Audio.play("tap")
	if not ranch.zone_unlocked(id):
		say(str(ranch.zone(id)["locked_text"]), false)


# ---- reveal, welcome back -----------------------------------------------------------------------
## The moment a new cloud arrives: it shows off its weather. The ranch keeps running behind it.
func _show_reveal(type: String, is_new: bool, how: String) -> void:
	if _reveal != null and is_instance_valid(_reveal):
		_reveal.queue_free()
	_reveal = HatchReveal.new(type, is_new, how, ranch.codex_count(), Progress.codex_total())
	_reveal.name = "Reveal"
	add_child(_reveal)


func _welcome_back(away: Dictionary) -> void:
	if App.state != "PLAYING" or App.modal_count() > 0:
		return
	var made: Dictionary = away["made"]
	var parts: PackedStringArray = []
	for res in Ranch.ELEMENTS:
		if int(made.get(res, 0)) > 0:
			parts.append("%d %s" % [int(made[res]), str(Ranch.RESOURCE_NAMES[res])])
	if int(away["berries"]) > 0:
		parts.append("%d %s" % [int(away["berries"]), "berry" if int(away["berries"]) == 1 else "berries"])
	if parts.is_empty() and not bool(away["egg_ready"]):
		return
	_cancel_touch()
	var m := KitModal.new("Welcome back", true, 340.0)
	m.name = "AwayModal"
	var gone := Ranch.time_text(float(away["raw"]))
	var text := "You were away for %s." % gone
	if not parts.is_empty():
		text += " Your ranch made %s, waiting to be collected." % ", ".join(parts)
	if bool(away["egg_ready"]):
		text += " The egg is ready to hatch!"
	m.add_text(text)
	if bool(away["capped"]):
		var note := UI.label("Time away counts for up to %d hours." % int(ranch.tuning()["away"]["cap_hours"]), 14, Pal.INK_SOFT)
		note.name = "AwayCapNote"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.add(note)
	m.add_button("Lovely", "primary", "ok")
	App.push_modal(m)


# ---- the note above the buttons -----------------------------------------------------------------
func _build_note() -> void:
	_note = UI.card(12.0, Pal.CREAM)
	_note.name = "Note"
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.visible = false
	_note_label = UI.label("", 15, Pal.INK, true)
	_note_label.name = "NoteLabel"
	_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_child(_note_label)
	add_child(_note)


func _update_note(delta: float) -> void:
	if not _note.visible:
		return
	_note_left -= delta
	if _note_left <= 0.0:
		_note.visible = false
		return
	_note.modulate.a = clampf(_note_left / 0.4, 0.0, 1.0)
	var vp := App.viewport_size()
	var w := minf(vp.x - 40.0, 340.0)
	_note.custom_minimum_size.x = w
	_note.size = Vector2(w, 0.0)
	_note.reset_size()
	var floor_y := minf(hud.bottom_reserved(), sheet.top_y() - 6.0)
	_note.position = Vector2((vp.x - _note.size.x) * 0.5, floor_y - _note.size.y - 6.0)


# ---- leaving ---------------------------------------------------------------------------------------
func leave_to(screen: String) -> void:
	if _leaving:
		return
	_leaving = true
	_cancel_touch()
	Save.flush()
	App.go(screen, {"zone": zone_id})


func leave_to_home() -> void:
	leave_to("home")


func on_back() -> bool:
	if _reveal != null and is_instance_valid(_reveal):
		_reveal.queue_free()
		_reveal = null
		return true
	if sheet.showing:
		Audio.play("back")
		sheet.close_sheet()
		return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if view != null:
			_cancel_touch()
