extends Node
class_name AiFrontierManager
## M89 — Live AI Frontier: Endless Star Road streaming generated areas to LAN clients.
## Host curates frontier stages on demand (IntentProvider -> SpineCompiler ->
## StageRealizer -> StageValidator.curate_best_stage), caches them by
## frontier_index with deterministic SHA-256 checksums, packs compact JSON
## wire packets for joining/entering peers, and verifies client-side
## checksum match before instantiating the exact identical area.

const ValidatorScript := preload("res://scripts/gen/stage_validator.gd")
const ProviderScript := preload("res://scripts/gen/intent_provider.gd")
const LoaderScript := preload("res://scripts/world/stage_loader.gd")

signal frontier_stage_generated(frontier_index: int, stage_id: String, score: float, checksum: String)
signal frontier_stage_received(frontier_index: int, stage_id: String, checksum: String)
signal frontier_stage_cleared(frontier_index: int, stage_id: String, cleared_by_peer: int)

@export var world_seed: int = 2026
@export var absurdity_level: float = 0.65
@export var candidate_count: int = 4

## frontier_index -> { stage_data: Dictionary, checksum: String, score: float, cleared: bool }
var stage_cache: Dictionary = {}


## Deterministic SHA-256 (hex) of a UTF-8 string via HashingContext.
static func sha256_text(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	var digest := ctx.finish()
	var hex := ""
	for b in digest:
		hex += ("%02x" % int(b))
	return hex


## Host-side: return the cached frontier stage record, or curate a new one.
## Pipeline: IntentProvider.generate_brief_deterministic ->
## StageValidator.curate_best_stage (Sample-N-Keep-Best).
func host_get_or_generate_stage(frontier_index: int, biome_hint: String = "") -> Dictionary:
	if stage_cache.has(frontier_index):
		return stage_cache[frontier_index] as Dictionary

	var provider := ProviderScript.new()
	var brief := provider.generate_brief_deterministic(
		world_seed + frontier_index * 97, biome_hint, absurdity_level)
	var report := ValidatorScript.curate_best_stage(brief, candidate_count, world_seed + frontier_index * 1009)

	var stage_data: Dictionary = {}
	var score := 0.0
	if (report["ok"] as bool):
		stage_data = report["best_stage"] as Dictionary
		score = float(report["best_score"])
	stage_data["id"] = "frontier_%d" % frontier_index

	var json_payload := JSON.stringify(stage_data)
	var checksum := sha256_text(json_payload)
	var record := {
		"stage_data": stage_data,
		"checksum": checksum,
		"score": score,
		"cleared": false,
	}
	stage_cache[frontier_index] = record
	frontier_stage_generated.emit(frontier_index, String(stage_data["id"]), score, checksum)
	return record


## Compact wire packet for LAN streaming.
func pack_stage_for_lan(frontier_index: int) -> Dictionary:
	var record := stage_cache[frontier_index] as Dictionary
	if record.is_empty():
		record = host_get_or_generate_stage(frontier_index)
	var stage_data := record["stage_data"] as Dictionary
	return {
		"frontier_index": frontier_index,
		"stage_id": String(stage_data["id"]),
		"checksum": String(record["checksum"]),
		"score": float(record["score"]),
		"json_payload": JSON.stringify(stage_data),
	}


## Client-side: verify SHA-256 of the wire payload, validate the stage schema,
## and cache it so instantiate_frontier_stage() can build the identical area.
func client_receive_stage_packet(packet: Dictionary) -> Dictionary:
	var json_payload := String(packet.get("json_payload", ""))
	var checksum := String(packet.get("checksum", ""))
	if sha256_text(json_payload) != checksum or checksum.is_empty():
		return { "ok": false, "stage_data": {}, "error": "checksum mismatch" }

	var parsed: Variant = JSON.parse_string(json_payload)
	if not (parsed is Dictionary):
		return { "ok": false, "stage_data": {}, "error": "payload parse failed" }
	var stage_data := parsed as Dictionary

	var errors := LoaderScript.validate_stage_data(stage_data)
	if not errors.is_empty():
		return { "ok": false, "stage_data": {}, "error": String(errors[0]) }

	var frontier_index := int(packet.get("frontier_index", -1))
	stage_cache[frontier_index] = {
		"stage_data": stage_data,
		"checksum": checksum,
		"score": float(packet.get("score", 0.0)),
		"cleared": false,
	}
	frontier_stage_received.emit(frontier_index, String(stage_data["id"]), checksum)
	return { "ok": true, "stage_data": stage_data, "error": "" }


## Mark a frontier stage cleared and return the highest unlocked frontier index.
func mark_frontier_cleared(frontier_index: int, peer_id: int) -> int:
	var record := stage_cache[frontier_index] as Dictionary
	if not record.is_empty():
		record["cleared"] = true
		frontier_stage_cleared.emit(frontier_index, String((record["stage_data"] as Dictionary).get("id", "")), peer_id)
	return frontier_index + 1


## Build the cached frontier area as a Node2D tree.
func instantiate_frontier_stage(frontier_index: int) -> Node2D:
	var record := stage_cache[frontier_index] as Dictionary
	if record.is_empty():
		return null
	return LoaderScript.instantiate_stage(record["stage_data"] as Dictionary)