class_name HatchReveal
extends Control
## The card that introduces a new cloud: it shows off its weather, with its
## name and what it makes. The ranch keeps running underneath, and only the
## card itself takes touches.

var _card: PanelContainer
var _left: float = 12.0
var _age: float = 0.0


func _init(type: String, is_new: bool, how: String, codex_count: int, codex_total: int) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var def := GameData.cloud(type)
	_card = UI.card(16.0, Pal.CREAM)
	_card.name = "RevealCard"
	add_child(_card)
	var col := UI.vbox(4)
	_card.add_child(col)
	var headline := "A NEW CLOUD!" if is_new else "HATCHED!"
	if how == "woke":
		headline = "%s WAKES!" % str(def.get("name", "")).to_upper()
	var head := UI.fit(UI.title(headline, 24, Pal.LAVENDER_DEEP))
	head.name = "RevealHeadline"
	col.add_child(head)
	var portrait := Glyph.new("cloud", 120.0, {"type": type, "alive": true, "show": true, "mood": "happy"})
	portrait.name = "RevealCloud"
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(portrait)
	var title := UI.fit(UI.label(str(def.get("name", type)), 22, Pal.INK, true))
	title.name = "RevealName"
	col.add_child(title)
	var makes: PackedStringArray = []
	for e in def.get("elements", []):
		makes.append(str(Ranch.RESOURCE_NAMES.get(str(e), str(e))))
	var line := UI.label("%s. Makes %s." % [str(def.get("kind", "Cloud")), " and ".join(makes)], 15, Pal.INK_SOFT)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(line)
	if is_new:
		var codex := UI.center(UI.badge("Codex %d of %d" % [codex_count, codex_total], Pal.LAVENDER, Pal.INK, 14))
		codex.name = "RevealCodex"
		col.add_child(codex)
	var ok := UI.button("Hooray!", "primary")
	ok.name = "RevealButton"
	# a quick second tap on the egg must not close the reveal before it has been seen
	ok.pressed.connect(func() -> void:
		if _age >= 0.45:
			queue_free())
	col.add_child(ok)


func _ready() -> void:
	_layout()
	_layout.call_deferred()
	if not App.reduced_motion():
		_card.pivot_offset = _card.size * 0.5
		_card.scale = Vector2(0.9, 0.9)
		var t := _card.create_tween()
		t.tween_property(_card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_age += delta
	_layout()
	_left -= delta
	if _left <= 0.0:
		queue_free()


func _layout() -> void:
	var vp := App.viewport_size()
	var m := App.safe_margins()
	var w := minf(vp.x - 40.0 - float(m["left"]) - float(m["right"]), 320.0)
	_card.custom_minimum_size.x = w
	_card.size = Vector2(w, 0.0)
	_card.reset_size()
	_card.position = Vector2((vp.x - _card.size.x) * 0.5, maxf(float(m["top"]) + 112.0, (vp.y - _card.size.y) * 0.3))
	_card.pivot_offset = _card.size * 0.5
