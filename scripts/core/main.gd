extends Node
## Boot: load content and the save file, configure the UI kit, start the flow.

const HOW_TO_PLAY := "Tap a cloud to look at it, and feed it a berry: it makes weather. Tap the bubble over a cloud to collect what it made.\n\nTap a plot to grow it with weather. Grown plots give berries.\n\nDrag a cloud onto a pad that suits it (the pad shows its weather). A cloud with no pad rests at the top of the sky.\n\nAt the nest, pick two clouds to mix. The order never matters, and a mix that does not work costs nothing.\n\nYour ranch keeps going while you are away, for up to four hours."


func _ready() -> void:
	GameData.load_all()
	Save.setup(Progress.DEFAULTS, Progress.SAVE_VERSION, Callable(), Progress.sanitize)
	var font: FontFile = load("res://assets/fonts/Fredoka-Variable.ttf")
	UI.configure(Pal.ui(), UI.weight(font, 500), UI.weight(font, 600), UI.weight(font, 700), 20.0)
	UI.text_scale = 1.15 if bool(Save.setting("large_text", false)) else 1.0

	App.start(self, {
		"screens": {
			"home": load("res://scenes/home.tscn"),
			"ranch": load("res://scenes/ranch.tscn"),
			"codex": load("res://scenes/codex.tscn"),
		},
		"first": "home",
		"bg": Pal.SKY,
		"pause_modal": _pause_modal,
		"how_to_play": _how_to_play,
		"version": "Cloud Ranch %s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0")),
		"credits": "Cloud Ranch\nGame design, code, art and sound are original to this project.\n\nFont: Fredoka, used under the SIL Open Font License 1.1.",
	})


func _how_to_play() -> void:
	App.push_modal(Panels.text_modal("How to play", HOW_TO_PLAY))


## Pause menu. Nothing is lost by leaving: the ranch is saved as it is and goes on by itself.
func _pause_modal() -> KitModal:
	var m := KitModal.new("Paused", true, 340.0)
	m.add_button("Resume", "primary", "resume", Callable(), "play")
	m.add_action("Settings", "secondary", func() -> void: Panels.open_settings(), "gear")
	m.add_action("Save & go home", "ghost", func() -> void:
		if App.current != null and App.current.has_method("leave_to_home"):
			App.current.call("leave_to_home"), "home", "PauseHome")
	return m
