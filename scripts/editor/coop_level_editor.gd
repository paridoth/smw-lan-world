extends Node
class_name CoopLevelEditor

## M90 — Collaborative LAN Level Editor core.
## Each peer runs a local CoopLevelEditor holding the shared StageData template.
## Edit ops ({ op_type, payload, seq, peer_id }) are produced locally and
## replicated to every other peer; each peer applies them with apply_op() so
## all clients converge on an identical deterministic stage_data.

signal edit_op_applied(op: Dictionary)
signal stage_exported(stage_id: String, path: String)

const StageLoaderScript := preload("res://scripts/world/stage_loader.gd")

var stage_data: Dictionary = {}
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
var op_seq: int = 0


func _ready() -> void:
	if stage_data.is_empty():
		stage_data = new_stage("custom_default", "Custom Stage")


## Returns a fresh, valid blank editable StageData template AND installs it
## as this editor's current stage.
func new_stage(stage_id: String, display_name: String, biome: String = "meadow") -> Dictionary:
	stage_data = {
		"id": stage_id,
		"display_name": display_name,
		"world": 11,
		"biome": biome,
		"size_tiles": [60, 16],
		"spawns": {"default": [2, 12]},
		"solids": [],
		"blocks": [],
		"coins": [],
		"dragon_coins": [],
		"enemies": [],
		"midpoint": [],
		"goal_post": [],
	}
	undo_stack.clear()
	redo_stack.clear()
	op_seq = 0
	return stage_data


## Applies one edit op (local or replicated) to stage_data.
## Stamps a monotonic seq + peer_id, records the pre-state snapshot for undo,
## mutates stage_data, and emits edit_op_applied(op). Returns { ok, op }.
func apply_op(peer_id: int, op_type: String, payload: Dictionary) -> Dictionary:
	op_seq += 1
	var op := {
		"op_type": op_type,
		"payload": payload.duplicate(true),
		"seq": op_seq,
		"peer_id": peer_id,
	}
	var snapshot := stage_data.duplicate(true)
	var applied := _apply_payload(op)

	# Push the pre-state snapshot onto the undo stack (only on success).
	if applied:
		undo_stack.append(snapshot)
		redo_stack.clear()
		emit_signal("edit_op_applied", op)
	return {"ok": applied, "op": op}


func _apply_payload(op: Dictionary) -> bool:
	var op_type := str(op.get("op_type", ""))
	var payload: Dictionary = op.get("payload", {})
	if stage_data.is_empty():
		return false

	match op_type:
		"add_solid":
			if not _has_xy(payload):
				return false
			stage_data["solids"].append([int(payload["x"]), int(payload["y"]),
					maxi(int(payload.get("w", 1)), 1), maxi(int(payload.get("h", 1)), 1)])
		"remove_solid":
			if not _has_xy(payload):
				return false
			var solids: Array = stage_data["solids"]
			for i in range(solids.size() - 1, -1, -1):
				var s: Array = solids[i]
				if int(s[0]) == int(payload["x"]) and int(s[1]) == int(payload["y"]):
					solids.remove_at(i)
					break
		"add_block":
			if not _has_xy(payload) or not StageLoaderScript.BLOCK_TYPES.has(str(payload.get("type", ""))):
				return false
			stage_data["blocks"].append({"type": str(payload["type"]), "tx": int(payload["x"]), "ty": int(payload["y"]), "meta": {}})
		"add_enemy":
			if not _has_xy(payload) or not StageLoaderScript.ENEMY_SCRIPTS.has(str(payload.get("type", ""))):
				return false
			stage_data["enemies"].append({"type": str(payload["type"]), "tx": int(payload["x"]), "ty": int(payload["y"]), "variant": str(payload.get("variant", ""))})
		"add_coin":
			if not _has_xy(payload):
				return false
			stage_data["coins"].append([int(payload["x"]), int(payload["y"])])
		"add_dragon_coin":
			if not _has_xy(payload) or (stage_data["dragon_coins"] as Array).size() >= 5:
				return false
			stage_data["dragon_coins"].append([int(payload["x"]), int(payload["y"])])
		"set_midpoint":
			if not _has_xy(payload):
				return false
			stage_data["midpoint"] = [int(payload["x"]), int(payload["y"])]
		"set_goal":
			if not _has_xy(payload):
				return false
			stage_data["goal_post"] = [int(payload["x"]), int(payload["y"])]
		_:
			return false
	return true


func _has_xy(payload: Dictionary) -> bool:
	return payload.has("x") and payload.has("y")


## Restores the most recent pre-state snapshot. Returns false when empty.
func undo() -> bool:
	if undo_stack.is_empty():
		return false
	redo_stack.append(stage_data.duplicate(true))
	stage_data = undo_stack.pop_back()
	return true


## Re-applies the most recently undone snapshot. Returns false when empty.
func redo() -> bool:
	if redo_stack.is_empty():
		return false
	undo_stack.append(stage_data.duplicate(true))
	stage_data = redo_stack.pop_back()
	return true


## Runs StageLoader.validate_stage_data() on the live stage.
func validate_current_stage() -> Dictionary:
	var errors := StageLoaderScript.validate_stage_data(stage_data)
	return {"ok": errors.is_empty(), "errors": errors}


## Writes the current stage to `path` as JSON and emits stage_exported.
func export_to_json(path: String) -> bool:
	if StageLoaderScript.save_stage_json(path, stage_data) != OK:
		return false
	emit_signal("stage_exported", str(stage_data.get("id", "")), path)
	return true