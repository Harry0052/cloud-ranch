class_name GameData
extends RefCounted
## Loads the authored JSON content: tuning, the cloud catalog, the recipe
## table, the island zones and the codex / milestones / quest.

static var _db: Dictionary = {}


static func load_all() -> void:
	var clouds := read_json("res://data/clouds.json")
	var recipes := read_json("res://data/recipes.json")
	var zones := read_json("res://data/zones.json")
	var progress := read_json("res://data/progress.json")
	_db = {
		"tuning": read_json("res://data/tuning.json"),
		"elements": clouds.get("elements", []),
		"clouds": clouds.get("clouds", []),
		"recipes": recipes.get("recipes", []),
		"clashes": recipes.get("clashes", []),
		"refusals": recipes.get("refusals", {}),
		"zones": zones.get("zones", []),
		"codex": progress.get("codex", []),
		"decos": progress.get("decos", []),
		"milestones": progress.get("milestones", []),
		"quest": progress.get("quest", {}),
	}


## Everything the rules need, as one dictionary (see Ranch).
static func db() -> Dictionary:
	if _db.is_empty():
		load_all()
	return _db


static func tuning() -> Dictionary:
	return db()["tuning"]


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: %s is missing or not a JSON object" % path)
		return {}
	return parsed


static func find(list_name: String, id: String) -> Dictionary:
	for entry in db().get(list_name, []):
		if str(entry["id"]) == id:
			return entry
	return {}


static func cloud(type: String) -> Dictionary:
	return find("clouds", type)


static func element(id: String) -> Dictionary:
	return find("elements", id)


static func zone(id: String) -> Dictionary:
	return find("zones", id)


static func deco(id: String) -> Dictionary:
	return find("decos", id)


## Name, kind and text for a codex entry id ("cloud:rainbow", "weather:rain", "deco:well").
static func codex_entry(entry_id: String) -> Dictionary:
	var parts := entry_id.split(":")
	var hint := str(find("codex", entry_id).get("hint", ""))
	if parts.size() != 2:
		return {"id": entry_id, "kind": "", "key": "", "name": entry_id, "blurb": "", "hint": hint, "label": ""}
	var kind := parts[0]
	var key := parts[1]
	var def := {}
	var label := ""
	match kind:
		"cloud":
			def = cloud(key)
			label = str(def.get("kind", "Cloud"))
		"weather":
			def = element(key)
			label = "Weather"
		"deco":
			def = deco(key)
			label = "Decoration"
	return {"id": entry_id, "kind": kind, "key": key, "name": str(def.get("name", key)), "blurb": str(def.get("blurb", "")), "hint": hint, "label": label}
