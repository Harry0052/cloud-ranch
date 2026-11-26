extends Screen
## Home: the title, one big PLAY / CONTINUE button, how far the collection
## has come, and the ways to the codex and the settings. The player's own
## home island floats behind it.

var _view: RanchView
var _ranch: Ranch


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	_ranch = Progress.ranch(Save.data)
	add_child(SkyBackdrop.new())
	_view = RanchView.new()
	_view.name = "HomeIsland"
	_view.ranch = _ranch
	_view.zone_id = _ranch.zone_ids()[0]
	_view.interactive = false
	add_child(_view)

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	var col := UI.vbox(8)
	safe.add_child(col)

	var top := UI.hbox(8)
	col.add_child(top)
	var badge := UI.card(0.0, Draw.alpha(Pal.CREAM, 0.94), false)
	badge.name = "CodexBadge"
	var bsb := badge.get_theme_stylebox("panel") as StyleBoxFlat
	bsb.set_corner_radius_all(26)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 16
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	var brow := UI.hbox(6)
	brow.add_child(KitIcon.new("book", Pal.LAVENDER_DEEP, 22))
	var count := UI.label("Codex %d of %d" % [Progress.codex_count(Save.data), Progress.codex_total()], 16, Pal.INK, true)
	count.name = "CodexCount"
	brow.add_child(count)
	badge.add_child(brow)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(badge)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 52.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)

	col.add_child(UI.spacer(false, Vector2(0, 6)))
	# the logo keeps its size with "Larger text" (it is big already) and shrinks to fit a narrow screen
	var logo := UI.vbox(0)
	logo.name = "Logo"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(logo)
	var t1 := UI.fit(UI.title("CLOUD", 64.0 / UI.text_scale, Pal.WHITE))
	_outlined(t1, Pal.LAVENDER_DEEP, 12)
	logo.add_child(UI.snug(t1, 0.74))
	var t2 := UI.fit(UI.title("RANCH", 64.0 / UI.text_scale, Pal.MINT_PALE))
	_outlined(t2, Pal.MINT_DEEP, 12)
	logo.add_child(UI.snug(t2, 0.74))
	var tag := UI.label("Raise little clouds. Make the islands bloom.", 16, Pal.INK, true)
	tag.name = "Tagline"
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tag)
	col.add_child(UI.spacer(true))

	# what there is to do next, read from the save
	var next := UI.card(10.0, Draw.alpha(Pal.CREAM, 0.94), false)
	next.name = "NextCard"
	var nrow := UI.hbox(8)
	nrow.add_child(KitIcon.new("flag", Pal.LAVENDER_DEEP, 22))
	var goal := UI.label(_progress_line(), 15, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	goal.name = "ProgressLine"
	goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nrow.add_child(goal)
	next.add_child(nrow)
	col.add_child(next)

	var play := UI.button("CONTINUE" if Progress.has_played(Save.data) else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 68
	play.pressed.connect(func() -> void: App.go("ranch", {}))
	col.add_child(play)
	var codex := UI.button("Weather codex", "secondary", "book")
	codex.name = "CodexButton"
	codex.pressed.connect(func() -> void: App.go("codex", {"from": "home"}))
	col.add_child(codex)

	Fx.rise_in(play, 0.05)
	Fx.rise_in(codex, 0.12)


func _progress_line() -> String:
	var title := str(_ranch.s.get("title", ""))
	var islands := "%d of %d islands restored" % [_ranch.zones_restored(), _ranch.zone_ids().size()]
	if _ranch.complete():
		return "%s: every island is in bloom." % (title if not title.is_empty() else "All done")
	if not Progress.has_played(Save.data):
		return "Three little clouds are waiting for you."
	return "%s. Next: %s." % [islands, str(_ranch.goal()["text"])]


func _process(_delta: float) -> void:
	# the island floats in the gap between the title and the buttons
	var vp := App.viewport_size()
	var tag := find_child("Tagline", true, false) as Control
	var next := find_child("NextCard", true, false) as Control
	if tag == null or next == null:
		return
	var top := tag.get_global_rect().end.y + 4.0
	var bottom := next.get_global_rect().position.y - 4.0
	_view.area = Rect2(0.0, top, vp.x, maxf(100.0, bottom - top))


static func _outlined(l: Label, color: Color, width: int) -> void:
	l.add_theme_color_override("font_outline_color", color)
	l.add_theme_constant_override("outline_size", width)


func on_back() -> bool:
	return false
