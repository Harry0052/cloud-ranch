class_name RanchHud
extends Control
## The ranch's fixed controls. Top: the goal line (one glance says what to do
## next) with the pause button, and the four counters - berries, rain,
## sunshine, snow - each with its own symbol. Bottom, under the thumbs: the
## island switcher and the three places to go (codex, quests, nest).

signal pause_pressed
signal goal_pressed
signal nav_pressed(what: String)
signal zone_step(dir: int)

const CHIPS: PackedStringArray = ["berry", "rain", "sun", "snow"]
const CHIP_NAMES := {"berry": "BerryChip", "rain": "RainChip", "sun": "SunChip", "snow": "SnowChip"}

var _top: Control
var _bottom: Control
var _goal: KitButton
var _pause: KitButton
var _chips: Dictionary = {}
var _amounts: Dictionary = {}
var _zone_name: Label
var _zone_dots: Control
var _prev: KitButton
var _next: KitButton
var _nav: Dictionary = {}
var _float_host: Control
var _zone_index: int = 0
var _zone_count: int = 1
var _zone_open: Array = []
var _recent: Array[Dictionary] = []
var _clock: float = 0.0
var _banner_at: float = -100.0
var _banner_slot: int = 0
var _goal_label: Label


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_float_host = Control.new()
	_float_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_host)

	var safe := UI.safe_area(10.0, 560.0)
	add_child(safe)
	var col := UI.vbox(6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)

	# ---- top
	_top = UI.vbox(6)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_top)
	var row := UI.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(row)
	_goal = UI.button(" ", "secondary", "flag")
	_goal.name = "GoalButton"
	_goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goal.custom_minimum_size.y = 52.0 + 8.0 * (UI.text_scale - 1.0) / 0.15
	_goal.pressed.connect(func() -> void: goal_pressed.emit())
	row.add_child(_goal)
	_goal_label = UI.label("", 15, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	_goal_label.name = "GoalLabel"
	_goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal_label.max_lines_visible = 2
	_goal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_goal_label.offset_left = 50
	_goal_label.offset_right = -12
	_goal_label.offset_top = 2
	_goal_label.offset_bottom = -6
	_goal.add_child(_goal_label)
	_pause = UI.icon_button("pause", 52.0, "secondary")
	_pause.name = "PauseButton"
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	row.add_child(_pause)
	var chips := UI.hbox(6)
	chips.name = "Counters"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(chips)
	for res in CHIPS:
		var chip := Control.new()
		chip.name = str(CHIP_NAMES[res])
		chip.custom_minimum_size = Vector2(60.0, 30.0 + 4.0 * UI.text_scale)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.draw.connect(_draw_chip.bind(chip, res))
		chips.add_child(chip)
		_chips[res] = chip
		_amounts[res] = -1

	col.add_child(UI.spacer(true))

	# ---- bottom
	_bottom = UI.vbox(8)
	_bottom.name = "BottomBar"
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_bottom)
	var zones := UI.hbox(8)
	zones.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(zones)
	_prev = UI.icon_button("back", 48.0, "secondary")
	_prev.name = "PrevIslandButton"
	_prev.pressed.connect(func() -> void: zone_step.emit(-1))
	zones.add_child(_prev)
	var mid := UI.vbox(0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zones.add_child(mid)
	_zone_name = UI.fit(UI.label("", 19, Pal.INK, true))
	_zone_name.name = "IslandName"
	mid.add_child(_zone_name)
	_zone_dots = Control.new()
	_zone_dots.name = "IslandDots"
	_zone_dots.custom_minimum_size = Vector2(60, 12)
	_zone_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_dots.draw.connect(_draw_dots)
	mid.add_child(_zone_dots)
	_next = UI.icon_button("forward", 48.0, "secondary")
	_next.name = "NextIslandButton"
	_next.pressed.connect(func() -> void: zone_step.emit(1))
	zones.add_child(_next)

	var nav := UI.hbox(8)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(nav)
	for entry in [["codex", "Codex"], ["quests", "Quests"], ["nest", "Nest"]]:
		var b := UI.button(str(entry[1]), "primary" if str(entry[0]) == "nest" else "secondary")
		b.name = "%sButton" % str(entry[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 56
		var what := str(entry[0])
		b.pressed.connect(func() -> void: nav_pressed.emit(what))
		nav.add_child(b)
		_nav[what] = b


func _process(delta: float) -> void:
	_clock += delta


# ---- what the screen needs to know ----------------------------------------------------
## The y under which the island may be drawn.
func top_reserved() -> float:
	return _top.get_global_rect().end.y + 6.0 if _top != null else 110.0


## The y above which the island may be drawn (the top of the bottom bar, or of the screen's sheet).
func bottom_reserved() -> float:
	if _bottom != null and _bottom.visible:
		return _bottom.get_global_rect().position.y - 6.0
	var m := App.safe_margins()
	return App.viewport_size().y - float(m["bottom"]) - 10.0


func goal_text() -> String:
	return _goal_label.text if _goal_label != null else ""


func set_bottom_visible(on: bool) -> void:
	if _bottom != null and _bottom.visible != on:
		_bottom.visible = on


func bottom_visible() -> bool:
	return _bottom != null and _bottom.visible


## The middle of a counter, in screen coordinates (where collected weather flies to).
func chip_pos(res: String) -> Vector2:
	var chip: Control = _chips.get(res)
	return chip.get_global_rect().get_center() if chip != null else Vector2.ZERO


# ---- refresh --------------------------------------------------------------------------------
func refresh(ranch: Ranch, zone_id: String) -> void:
	for res in CHIPS:
		var n := ranch.amount(res)
		if n != int(_amounts[res]):
			var first := int(_amounts[res]) < 0
			_amounts[res] = n
			var chip: Control = _chips[res]
			chip.queue_redraw()
			if not first:
				Fx.punch(chip, 0.14, 0.22)
	var goal := str(ranch.goal()["text"])
	if _goal_label.text != goal:
		_goal_label.text = goal
	var ids := ranch.zone_ids()
	_zone_count = ids.size()
	_zone_index = maxi(0, ids.find(zone_id))
	_zone_open.clear()
	for zid in ids:
		_zone_open.append(ranch.zone_unlocked(zid))
	var title := str(ranch.zone(zone_id).get("name", ""))
	if _zone_name.text != title:
		_zone_name.text = title
		UI.refit(_zone_name)
	_zone_dots.queue_redraw()
	_prev.disabled = _zone_index <= 0
	_next.disabled = _zone_index >= _zone_count - 1
	var waiting := ranch.claimable()
	var quests_text := "Quests (%d)" % waiting if waiting > 0 else "Quests"
	var quests: KitButton = _nav["quests"]
	if quests.text != quests_text:
		quests.text = quests_text
		quests.set_kind("accent" if waiting > 0 else "secondary")
	var nest_text := "Nest"
	if ranch.egg_ready():
		nest_text = "Hatch!"
	elif ranch.has_egg():
		nest_text = "Egg %s" % _short_time(float(ranch.egg()["left"]))
	var nest: KitButton = _nav["nest"]
	if nest.text != nest_text:
		nest.text = nest_text


static func _short_time(seconds: float) -> String:
	var sec := int(ceil(maxf(0.0, seconds)))
	return "%d:%02d" % [sec / 60, sec % 60]


# ---- feedback --------------------------------------------------------------------------------
## A small text that rises and fades ("+7 rain"); several at once stack instead of overlapping.
func pop(screen_pos: Vector2, text: String, color: Color, size_px: float = 20.0) -> void:
	var sz := App.viewport_size()
	var p := Vector2(clampf(screen_pos.x, 70.0, sz.x - 70.0), clampf(screen_pos.y, top_reserved() + 20.0, sz.y - 120.0))
	_recent = _recent.filter(func(r: Dictionary) -> bool: return _clock - float(r["at"]) < 0.7)
	var moved := true
	while moved:
		moved = false
		for r in _recent:
			var other: Vector2 = r["pos"]
			if absf(other.x - p.x) < 150.0 and absf(other.y - p.y) < 26.0:
				p.y = other.y - 26.0
				moved = true
	p.y = maxf(p.y, top_reserved() + 20.0)
	_recent.append({"pos": p, "at": _clock})
	Fx.float_text(_float_host, p, text, color, size_px, 46.0, Pal.CREAM)


func banner(text: String, color: Color, size_px: float = 26.0) -> void:
	var sz := App.viewport_size()
	# banners that arrive together stack instead of covering each other
	_banner_slot = (_banner_slot + 1) % 3 if _clock - _banner_at < 1.3 else 0
	_banner_at = _clock
	Fx.float_text(_float_host, Vector2(sz.x * 0.5, top_reserved() + 40.0 + 38.0 * float(_banner_slot)), text, color, size_px, 24.0, Pal.CREAM)


# ---- drawing --------------------------------------------------------------------------------
func _draw_chip(chip: Control, res: String) -> void:
	var h := chip.size.y
	Draw.rounded_rect(chip, Rect2(Vector2.ZERO, chip.size), Draw.alpha(Pal.CREAM, 0.94), h * 0.5)
	Draw.rounded_outline(chip, Rect2(Vector2.ZERO, chip.size), Draw.alpha(Pal.weather(res), 0.9), h * 0.5, 2.0)
	SkyArt.symbol(chip, Vector2(h * 0.5 + 2.0, h * 0.5), h * 0.3, res)
	if UI.font_bold != null:
		var text := str(maxi(0, int(_amounts[res])))
		var px := UI.fs(17)
		var room := chip.size.x - h - 8.0
		var need := UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if need > room and room > 8.0:
			px = maxi(11, int(floor(float(px) * room / need)))
		chip.draw_string(UI.font_bold, Vector2(h + 2.0, h * 0.5 + float(px) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Pal.INK)


## One dot per island: filled for the one on screen, a ring for open ones, a small lock shape for locked ones.
func _draw_dots() -> void:
	var c := _zone_dots
	var gap := 16.0
	var x0 := c.size.x * 0.5 - gap * float(_zone_count - 1) * 0.5
	for i in _zone_count:
		var at := Vector2(x0 + gap * float(i), c.size.y * 0.5)
		var open := i < _zone_open.size() and bool(_zone_open[i])
		if i == _zone_index:
			c.draw_circle(at, 5.0, Pal.LAVENDER_DEEP)
		elif open:
			Draw.ring(c, at, 4.0, Pal.LAVENDER_DEEP, 2.0)
		else:
			c.draw_rect(Rect2(at.x - 3.5, at.y - 2.0, 7.0, 6.0), Pal.INK_SOFT)
			Draw.arc(c, at + Vector2(0, -2.0), 2.6, PI, TAU, Pal.INK_SOFT, 1.6)
