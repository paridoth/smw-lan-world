extends RefCounted
class_name ModPackLoader

## M90 — Custom pack browser / mod loader.
## Scans user://mods (or any custom directory, including one level of pack
## subdirectories) for StageData JSON files, validates each with the shared
## StageLoader schema, and instantiates valid stages as playable Node2D nodes.

const DEFAULT_MODS_DIR: String = "user://mods"

const StageLoaderScript := preload("res://scripts/world/stage_loader.gd")


## Scans `mods_dir` (and one level of pack subdirectories) for *.json stage
## files. Returns one entry per valid stage:
## { id, display_name, biome, path, pack_name, stage_data }. Invalid or
## malformed JSON files are skipped gracefully (recorded on stderr).
static func discover_custom_stages(mods_dir: String = DEFAULT_MODS_DIR) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var dir := DirAccess.open(mods_dir)
	if dir == null:
		return found

	var candidates: Array[Dictionary] = []  # [{pack_name, path}]

	# Top-level JSON files (pack_name = "root").
	for file in dir.get_files():
		if file.ends_with(".json"):
			candidates.append({"pack_name": "root", "path": mods_dir.path_join(file)})

	# One level of pack subdirectories.
	for sub in dir.get_directories():
		var sub_path := mods_dir.path_join(sub)
		var sub_dir := DirAccess.open(sub_path)
		if sub_dir == null:
			continue
		for file in sub_dir.get_files():
			if file.ends_with(".json"):
				candidates.append({"pack_name": sub, "path": sub_path.path_join(file)})

	for entry in candidates:
		var json_path := str(entry["path"])
		var data := StageLoaderScript.load_stage_json(json_path)
		if data.is_empty():
			print("ModPackLoader: skipping malformed JSON ", json_path)
			continue
		var errors := StageLoaderScript.validate_stage_data(data)
		if not errors.is_empty():
			print("ModPackLoader: skipping invalid stage ", json_path, ": ", errors)
			continue
		found.append({
			"id": str(data.get("id", "")),
			"display_name": str(data.get("display_name", "")),
			"biome": str(data.get("biome", "meadow")),
			"path": json_path,
			"pack_name": str(entry["pack_name"]),
			"stage_data": data,
		})
	return found


## Loads a StageData JSON file and builds the playable stage node.
## Returns null when the file is missing/malformed or fails validation.
static func load_custom_stage_node(json_path: String) -> Node2D:
	var data := StageLoaderScript.load_stage_json(json_path)
	if data.is_empty():
		return null
	if not StageLoaderScript.validate_stage_data(data).is_empty():
		return null
	return StageLoaderScript.instantiate_stage(data)