extends Screen
## The weather codex: twelve entries - six clouds, three weathers, three
## decorations. What has been found is shown with its name and a line about
## it; what has not is a "?" with a hint on how to find it.

var _from: String = "ranch"
var _zone: String = ""


func _enter() -> void:
	_from = str(screen_args.get("from", "ranch"))
	_zone = str(screen_args.get("zone", ""))
	var ranch := Progress.ranch(Save.data)
	add_child(SkyBackdrop.new())
	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(_leave)
	header.add_child(back)
	var title := UI.fit(UI.title("Weather codex", 28, Pal.INK))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var count := UI.badge("%d/%d" % [ranch.codex_count(), ranch.codex_ids().size()], Pal.LAVENDER, Pal.INK, 16)
	count.name = "CodexBadge"
	count.get_child(0).name = "CodexCount"
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(count)

	var next_text := "The codex is complete."
	for ms in ranch.milestones():
		if not ranch.claimed(str(ms["id"])):
			if ranch.milestone_reached(str(ms["id"])):
				next_text = "A reward is waiting in Quests: %s." % str(ms["text"])
			else:
				next_text = "Next reward at %d entries: %s." % [int(ms["entries"]), str(ms["text"])]
			break
	var next := UI.label(next_text, 15, Pal.INK, true)
	next.name = "NextReward"
	next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(next)

	var list := UI.vbox(8)
	list.name = "Entries"
	col.add_child(UI.scroll(list))
	var row: HBoxContainer = null
	var index := 0
	for entry_id in ranch.codex_ids():
		if index % 3 == 0:
			row = UI.hbox(8)
			list.add_child(row)
		index += 1
		row.add_child(_card(ranch, entry_id))
	Fx.rise_in(list, 0.03)


func _card(ranch: Ranch, entry_id: String) -> Control:
	var info := GameData.codex_entry(entry_id)
	var found := ranch.codex_has(entry_id)
	var b := Button.new()
	b.name = "Entry%s" % str(info["key"]).to_pascal_case()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(96.0, 118.0 + 10.0 * UI.text_scale)
	b.clip_text = true
	var sb := UI.box_style(Pal.CREAM if found else Draw.alpha(Pal.CREAM, 0.55), 18.0, 8.0, Draw.alpha(Pal.LAVENDER_DEEP, 0.5 if found else 0.2), 2, false)
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var col := UI.vbox(2)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 6
	col.offset_right = -6
	col.offset_top = 8
	col.offset_bottom = -6
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var art: Glyph
	if not found:
		art = Glyph.new("unknown", 56.0)
	elif str(info["kind"]) == "cloud":
		art = Glyph.new("cloud", 64.0, {"type": str(info["key"]), "alive": true})
	elif str(info["kind"]) == "weather":
		art = Glyph.new("symbol", 52.0, {"id": str(info["key"])})
	else:
		art = Glyph.new("deco", 56.0, {"id": str(info["key"])})
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(art)
	var name_label := UI.fit(UI.label(str(info["name"]) if found else "???", 15, Pal.INK if found else Pal.INK_SOFT, true), 10)
	col.add_child(name_label)
	var short_label := str(info["label"])
	if str(info["kind"]) == "cloud":
		var def := GameData.cloud(str(info["key"]))
		if bool(def.get("unique", false)):
			short_label = "Legendary"
		elif (def.get("elements", []) as Array).size() > 1:
			short_label = "Hybrid"
	var kind_label := UI.fit(UI.label(short_label if found else "Not found", 12, Pal.INK_SOFT), 9)
	col.add_child(kind_label)
	b.pressed.connect(func() -> void:
		Audio.play("tap")
		var m := KitModal.new(str(info["name"]) if found else "Not found yet", true, 340.0)
		m.name = "EntryModal"
		if found:
			var big: Glyph
			if str(info["kind"]) == "cloud":
				big = Glyph.new("cloud", 120.0, {"type": str(info["key"]), "alive": true, "show": true, "mood": "happy"})
			elif str(info["kind"]) == "weather":
				big = Glyph.new("symbol", 84.0, {"id": str(info["key"])})
			else:
				big = Glyph.new("deco", 96.0, {"id": str(info["key"]), "alive": true})
			big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			m.add(big)
			m.add(UI.label(str(info["label"]), 14, Pal.LAVENDER_DEEP, true))
			m.add_text(str(info["blurb"]), 16)
		else:
			var q := Glyph.new("unknown", 84.0)
			q.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			m.add(q)
			m.add_text("How to find it: %s" % str(info["hint"]), 16)
		m.add_button("Close", "secondary", "close")
		App.push_modal(m))
	return b


func _leave() -> void:
	if _from == "home":
		App.go("home")
	else:
		App.go("ranch", {"zone": _zone})


func on_back() -> bool:
	_leave()
	return true
