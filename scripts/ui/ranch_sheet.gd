class_name RanchSheet
extends Control
## The panel that comes up from the bottom for whatever was tapped (a cloud, a
## plot, the nest, a decoration spot). The island stays in view above it.

signal closed

var card: PanelContainer
var body: VBoxContainer
var showing: bool = false

var _title: Label
var _subtitle: Label
var _icon_slot: Control


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	card = UI.card(16.0, Pal.CREAM)
	card.name = "Sheet"
	add_child(card)
	var col := UI.vbox(10)
	card.add_child(col)
	var head := UI.hbox(10)
	col.add_child(head)
	_icon_slot = Control.new()
	_icon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_slot.custom_minimum_size = Vector2(0, 0)
	head.add_child(_icon_slot)
	var names := UI.vbox(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	_title = UI.fit(UI.label("", 22, Pal.INK, true, HORIZONTAL_ALIGNMENT_LEFT))
	_title.name = "SheetTitle"
	names.add_child(_title)
	_subtitle = UI.label("", 14, Pal.INK_SOFT, false, HORIZONTAL_ALIGNMENT_LEFT)
	_subtitle.name = "SheetSubtitle"
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(_subtitle)
	var close := UI.icon_button("close", 48.0, "secondary")
	close.name = "SheetCloseButton"
	close.sound = "back"
	close.pressed.connect(close_sheet)
	head.add_child(close)
	body = UI.vbox(8)
	col.add_child(body)


## Empties the sheet and shows it with a new heading. Fill `body` afterwards.
func begin(title_text: String, subtitle: String = "", icon: Control = null) -> VBoxContainer:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	for child in _icon_slot.get_children():
		_icon_slot.remove_child(child)
		child.queue_free()
	_title.text = title_text
	UI.refit(_title)
	_subtitle.text = subtitle
	_subtitle.visible = not subtitle.is_empty()
	_icon_slot.custom_minimum_size = Vector2.ZERO
	if icon != null:
		_icon_slot.custom_minimum_size = icon.custom_minimum_size
		_icon_slot.add_child(icon)
	showing = true
	visible = true
	_layout()
	_layout.call_deferred()
	return body


func set_subtitle(text: String) -> void:
	if _subtitle.text != text:
		_subtitle.text = text
		_subtitle.visible = not text.is_empty()


func close_sheet() -> void:
	if not showing:
		return
	showing = false
	visible = false
	closed.emit()


## The y of the sheet's top edge (the bottom of the screen when it is closed).
func top_y() -> float:
	if showing and card != null:
		return card.position.y
	return App.viewport_size().y


func _process(_delta: float) -> void:
	if showing:
		_layout()


func _layout() -> void:
	if card == null:
		return
	var vp := App.viewport_size()
	var m := App.safe_margins()
	var w := minf(vp.x - 16.0 - float(m["left"]) - float(m["right"]), 520.0)
	card.custom_minimum_size.x = w
	card.size = Vector2(w, 0.0)
	card.reset_size()
	card.position = Vector2(float(m["left"]) + (vp.x - float(m["left"]) - float(m["right"]) - card.size.x) * 0.5, vp.y - float(m["bottom"]) - 8.0 - card.size.y)
