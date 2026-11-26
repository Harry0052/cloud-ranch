class_name Progress
extends RefCounted
## SaveV1: what Cloud Ranch keeps between sessions. The ranch itself (clouds,
## weather, plots, the egg, islands, codex, claimed rewards) is one dictionary
## owned by the rules in Ranch; this file gives it its defaults and repairs a
## loaded save before anything reads it.

const SAVE_VERSION := 1

const DEFAULTS := {
	"settings": {},
	"ranch": {
		"started": false,
		"clock": 0.0,
		"res": {"berry": 0, "rain": 0, "sun": 0, "snow": 0},
		"clouds": [],
		"next_id": 1,
		"grown": [],
		"berries": {},
		"egg": {},
		"zones": [],
		"decos": [],
		"placed": {},
		"codex": [],
		"claimed": [],
		"restored": [],
		"title": "",
		"counts": {"fed": 0, "collected": 0, "picked": 0, "grown": 0, "mixes": 0, "failed_mixes": 0, "hatched": 0},
	},
}


## Repairs a loaded save in place (see Ranch.repair). A fresh save gets its three
## starter clouds, its first berries and the home island here.
static func sanitize(d: Dictionary) -> void:
	if typeof(d.get("ranch")) != TYPE_DICTIONARY:
		d["ranch"] = (DEFAULTS["ranch"] as Dictionary).duplicate(true)
	Ranch.new(GameData.db(), d["ranch"])
	# the blueprint's generic lists always contain what the ranch has opened and restored
	if typeof(d.get("unlocked_content_ids")) == TYPE_ARRAY:
		for id in (d["ranch"]["zones"] as Array) + (d["ranch"]["decos"] as Array):
			if not (d["unlocked_content_ids"] as Array).has(id):
				(d["unlocked_content_ids"] as Array).append(id)
	if typeof(d.get("completed_level_ids")) == TYPE_ARRAY:
		for id in d["ranch"]["restored"]:
			if not (d["completed_level_ids"] as Array).has(id):
				(d["completed_level_ids"] as Array).append(id)


## The rules bound to this save.
static func ranch(d: Dictionary) -> Ranch:
	return Ranch.new(GameData.db(), d["ranch"])


static func codex_count(d: Dictionary) -> int:
	return (d["ranch"]["codex"] as Array).size()


static func codex_total() -> int:
	return (GameData.db()["codex"] as Array).size()


## True once the player has done anything at all (the home button says CONTINUE).
static func has_played(d: Dictionary) -> bool:
	return int(d["ranch"]["counts"]["fed"]) > 0 or bool(d.get("tutorial_complete", false))
