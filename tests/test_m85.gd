extends SceneTree
## M85 — Tier 1: Intent Layer Brief Schema & Pluggable IntentProvider. Verifies:
##   - generate_brief_deterministic across 10 seeds (varied biomes, absurdity 0.0/0.9)
##     passes validate_brief with zero errors and is reproducible per seed
##   - validate_brief rejects malformed briefs (wrong beat count, bad biome, missing callback)
##   - parse_llm_json_response handles markdown-fenced JSON; parse_or_fallback falls back on garbage
##   - build_http_request_payload yields a valid OpenAI messages array with model & temperature

const SchemaScript := preload("res://scripts/gen/intent_brief_schema.gd")
const ProviderScript := preload("res://scripts/gen/intent_provider.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M85 check failed: " + label)

# Frame-2 runner so autoloads settle before exercising the generator.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M85")
			quit(0)
		else:
			push_error("M85 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var provider: RefCounted = ProviderScript.new()

	# --- Deterministic briefs across 10 seeds pass validation & are reproducible ---
	var hints: Array[String] = ["", "cave", "sky", "", "castle", "ghost", "water", "", "special", "forest"]
	for seed_i in 10:
		var seed_val := 1000 + seed_i
		var absurdity := 0.5
		if seed_i == 2:
			absurdity = 0.0
		elif seed_i == 7:
			absurdity = 0.9
		var brief: Dictionary = provider.generate_brief_deterministic(seed_val, hints[seed_i], absurdity)
		var result := SchemaScript.validate_brief(brief)
		_check(result["ok"] as bool, "seed %d valid brief" % seed_val)
		if not (result["ok"] as bool):
			print("  errors: ", result["errors"])
		var beats = brief.get("beat_sheet")
		_check(beats is Array and (beats as Array).size() == 4, "seed %d has 4 beats" % seed_val)
		if hints[seed_i] != "":
			_check(String(brief.get("biome")) == hints[seed_i], "seed %d honors biome hint %s" % [seed_val, hints[seed_i]])
		var brief2: Dictionary = provider.generate_brief_deterministic(seed_val, hints[seed_i], absurdity)
		_check(brief == brief2, "seed %d reproducible" % seed_val)

	# --- Malformed briefs rejected ---
	var good: Dictionary = provider.generate_brief_deterministic(42, "", 0.5)

	var bad_beats: Dictionary = good.duplicate(true)
	bad_beats["beat_sheet"] = [good["beat_sheet"][0]]
	_check(not (SchemaScript.validate_brief(bad_beats)["ok"] as bool), "rejects wrong beat count")

	var bad_biome: Dictionary = good.duplicate(true)
	bad_biome["biome"] = "volcano"
	_check(not (SchemaScript.validate_brief(bad_biome)["ok"] as bool), "rejects invalid biome")

	var no_callback: Dictionary = good.duplicate(true)
	no_callback.erase("callback")
	_check(not (SchemaScript.validate_brief(no_callback)["ok"] as bool), "rejects missing callback")

	# --- parse_llm_json_response strips markdown fences cleanly ---
	var fenced := "```json\n" + JSON.stringify(good) + "\n```"
	var parsed := SchemaScript.parse_llm_json_response(fenced)
	_check(parsed["ok"] as bool, "parses fenced JSON")
	if parsed["ok"] as bool:
		var rt: Dictionary = parsed["brief"]
		_check(String(rt.get("stage_id")) == String(good.get("stage_id")), "fenced brief round-trips (stage_id)")
		_check(SchemaScript.validate_brief(rt)["ok"] as bool, "round-tripped brief re-validates")

	# --- parse_or_fallback gracefully falls back on garbage text ---
	var fallback: Dictionary = provider.parse_or_fallback("not json at all {{{", 99, "")
	_check(fallback.get("fallback_used") == true, "garbage triggers fallback_used tag")
	_check(SchemaScript.validate_brief(fallback)["ok"] as bool, "fallback brief is valid")

	# --- LLM envelope path also works ---
	var envelope := JSON.stringify({
		"choices": [ { "message": { "content": "```json\n" + JSON.stringify(good) + "\n```" } } ]
	})
	var from_envelope: Dictionary = provider.parse_or_fallback(envelope, 99, "")
	_check(from_envelope.get("fallback_used", false) != true, "valid envelope not treated as fallback")
	_check(SchemaScript.validate_brief(from_envelope)["ok"] as bool, "envelope brief valid")

	# --- HTTP payload shape ---
	var payload: Dictionary = provider.build_http_request_payload(7, "castle", 0.3)
	_check(payload.get("model") == provider.model_name, "payload has model")
	_check(payload.get("temperature") is float or payload.get("temperature") is int, "payload has temperature")
	var messages = payload.get("messages")
	_check(messages is Array and (messages as Array).size() == 2, "payload has 2-message array")
	if messages is Array and (messages as Array).size() == 2:
		var sys = (messages as Array)[0]
		var usr = (messages as Array)[1]
		_check(sys is Dictionary and String(sys.get("role")) == "system" and not String(sys.get("content")).is_empty(), "system message present")
		_check(usr is Dictionary and String(usr.get("role")) == "user" and not String(usr.get("content")).is_empty(), "user message present")

	return false