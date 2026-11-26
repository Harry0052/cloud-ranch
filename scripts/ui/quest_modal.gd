class_name QuestModal
extends RefCounted
## The quest tray: the one island-unlock quest (the Rainbow Bridge) with its
## three conditions, and the collection milestones with their rewards. Rewards
## are claimed here; the rules make sure each is given once.


## Keeps the tray's numbers current while it is open (the ranch runs on behind it).
class Live extends Node:
	var tick: Callable

	func _process(_delta: float) -> void:
		if tick.is_valid():
			tick.call()


static func build(ranch: Ranch) -> KitModal:
	var m := KitModal.new("Quests", true, 400.0)
	m.name = "QuestModal"
	var q: Dictionary = ranch.db["quest"]
	var pay: Dictionary = q["pay"]

	# ---- the bridge
	var card := UI.card(14.0, Pal.LAVENDER_PALE, false)
	card.name = "BridgeCard"
	var col := UI.vbox(6)
	card.add_child(col)
	col.add_child(UI.label(str(q["name"]), 19, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT))
	var blurb := UI.label(str(q["blurb"]), 14, Pal.INK_SOFT, false, HORIZONTAL_ALIGNMENT_LEFT)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(blurb)
	var marks: Array[Glyph] = []
	var texts: Array[Label] = []
	for i in 3:
		var row := UI.hbox(8)
		var mark := Glyph.new("check", 22.0, {"on": false})
		row.add_child(mark)
		var l := UI.label("", 15, Pal.INK, false, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		col.add_child(row)
		marks.append(mark)
		texts.append(l)
	var said := UI.label("", 14, Pal.DANGER, true)
	said.name = "BridgeStatus"
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.visible = false
	col.add_child(said)
	var build_button := UI.button("Build the bridge", "primary", "flag")
	build_button.name = "BridgeButton"
	build_button.sound = ""
	col.add_child(build_button)
	build_button.pressed.connect(func() -> void:
		var res := ranch.build_bridge()
		if bool(res["ok"]):
			said.visible = false
		else:
			Audio.play("nope")
			said.text = str(res["text"])
			said.visible = true)
	m.add(card)

	# ---- the milestones
	var head := UI.label("Collection milestones", 16, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	m.add(head)
	var rows: Array = []
	for ms in ranch.milestones():
		var id := str(ms["id"])
		var row := UI.hbox(8)
		row.name = "Milestone%s" % id.to_upper()
		var mark := Glyph.new("check", 22.0, {"on": false})
		row.add_child(mark)
		var l := UI.label("%d codex entries: %s" % [int(ms["entries"]), str(ms["text"])], 15, Pal.INK, false, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		var progress := UI.label("", 14, Pal.INK_SOFT, true)
		progress.custom_minimum_size.x = UI.fs(14) * 4.0
		row.add_child(progress)
		var claim := UI.button("Claim", "accent")
		claim.name = "Claim%sButton" % id.to_upper()
		claim.sound = ""
		claim.pressed.connect(func() -> void:
			if not bool(ranch.claim(id)["ok"]):
				Audio.play("nope"))
		row.add_child(claim)
		m.add(row)
		rows.append([id, mark, progress, claim, int(ms["entries"])])
	m.add_button("Close", "secondary", "close")

	var live := Live.new()
	live.name = "Live"
	live.process_mode = Node.PROCESS_MODE_ALWAYS
	live.tick = func() -> void:
		var st := ranch.quest_status()
		var done := bool(st["done"])
		var zone_name := str(ranch.zone(str(q["restore"]))["name"])
		var plots := ranch.buyable_plots_in(str(q["restore"]))
		var grown := plots.filter(func(p: Dictionary) -> bool: return ranch.is_grown(str(p["id"]))).size()
		var flags := [done or bool(st["restored"]), done or bool(st["cloud"]), done or bool(st["paid"])]
		texts[0].text = "Restore %s (%d of %d plots)" % [zone_name, grown, plots.size()]
		texts[1].text = "Have a %s cloud" % ranch.type_name(str(q["cloud"]))
		texts[2].text = "%s (you have %d and %d)" % [ranch.cost_text(pay), mini(ranch.amount("rain"), int(pay.get("rain", 0))), mini(ranch.amount("sun"), int(pay.get("sun", 0)))]
		for i in 3:
			if bool(marks[i].args.get("on", false)) != bool(flags[i]):
				marks[i].args["on"] = bool(flags[i])
				marks[i].queue_redraw()
		build_button.visible = not done
		build_button.set_kind("primary" if bool(st["ready"]) else "secondary")
		if done:
			said.text = "Built! %s is open." % str(ranch.zone(str(q["unlocks"]))["name"])
			said.add_theme_color_override("font_color", Pal.MINT_DEEP)
			said.visible = true
		for row in rows:
			var id := str(row[0])
			var claimed := ranch.claimed(id)
			var reached := ranch.milestone_reached(id)
			var mark := row[1] as Glyph
			if bool(mark.args.get("on", false)) != claimed:
				mark.args["on"] = claimed
				mark.queue_redraw()
			(row[3] as KitButton).visible = reached and not claimed
			(row[2] as Label).visible = not (reached and not claimed)
			(row[2] as Label).text = "Claimed" if claimed else "%d of %d" % [mini(ranch.codex_count(), int(row[4])), int(row[4])]
	m.add_child(live)
	live.tick.call()
	return m
