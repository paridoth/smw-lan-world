extends RefCounted
class_name IntentBriefSchema
## M85 — Tier 1: Intent Layer Brief Schema.
## The structured design brief that every generated stage MUST start from.
## Validity lives HERE; absurdity is expressed ONLY via `absurdity_twist`,
## so weird briefs stay playable by construction downstream (Tier 2/3).

const VALID_BIOMES: Array[String] = ["meadow", "cave", "sky", "forest", "castle", "ghost", "water", "star", "special"]
const VALID_MECHANICS: Array[String] = [
	"springboard", "donut_lift", "p_switch", "on_off_switch", "cape_glide",
	"lakitu_cloud", "slope_slide", "turn_block", "moving_platform", "water_swim"
]
const BEAT_ROLES: Array[String] = ["introduce", "develop", "twist", "climax"]

const REQUIRED_STRING_KEYS: Array[String] = [
	"stage_id", "display_name", "signature_set_piece", "callback", "secret_hook"
]


## Validate a full Intent Brief. Returns { ok: bool, errors: Array[String] }.
static func validate_brief(brief: Dictionary) -> Dictionary:
	var errors: Array[String] = []

	# --- Required non-empty string keys (stage_id, display_name, set piece, callback, secret hook) ---
	for key in REQUIRED_STRING_KEYS:
		if not brief.has(key):
			errors.append("missing required key '%s'" % key)
		elif typeof(brief[key]) != TYPE_STRING or String(brief[key]).is_empty():
			errors.append("'%s' must be a non-empty String" % key)

	# --- absurdity_twist: any String, may be empty ---
	if not brief.has("absurdity_twist"):
		errors.append("missing required key 'absurdity_twist'")
	elif typeof(brief["absurdity_twist"]) != TYPE_STRING:
		errors.append("'absurdity_twist' must be a String (may be empty)")

	# --- biome ---
	if not brief.has("biome"):
		errors.append("missing required key 'biome'")
	else:
		var biome_val = brief["biome"]
		if typeof(biome_val) != TYPE_STRING or not VALID_BIOMES.has(String(biome_val)):
			errors.append("'biome' must be one of %s" % str(VALID_BIOMES))

	# --- mechanic_to_teach ---
	if not brief.has("mechanic_to_teach"):
		errors.append("missing required key 'mechanic_to_teach'")
	else:
		var mech_val = brief["mechanic_to_teach"]
		if typeof(mech_val) != TYPE_STRING or not VALID_MECHANICS.has(String(mech_val)):
			errors.append("'mechanic_to_teach' must be one of %s" % str(VALID_MECHANICS))

	# --- difficulty_arc: Array of 4 floats in 0.1..1.0, non-decreasing ---
	if not brief.has("difficulty_arc"):
		errors.append("missing required key 'difficulty_arc'")
	else:
		var arc = brief["difficulty_arc"]
		if typeof(arc) != TYPE_ARRAY or (arc as Array).size() != 4:
			errors.append("'difficulty_arc' must be an Array of exactly 4 floats")
		else:
			var prev := -1.0
			for i in 4:
				var v = (arc as Array)[i]
				if not (v is float or v is int):
					errors.append("difficulty_arc[%d] must be a float" % i)
					prev = 99.0  # force subsequent order failures to stay quiet-ish; still reported
					continue
				var f := float(v)
				if f < 0.1 or f > 1.0:
					errors.append("difficulty_arc[%d]=%f out of range 0.1..1.0" % [i, f])
				if f < prev:
					errors.append("difficulty_arc must be non-decreasing (index %d)" % i)
				prev = f

	# --- beat_sheet: exactly 4 Dictionaries with role/summary/target_length_tiles ---
	if not brief.has("beat_sheet"):
		errors.append("missing required key 'beat_sheet'")
	else:
		var beats = brief["beat_sheet"]
		if typeof(beats) != TYPE_ARRAY or (beats as Array).size() != 4:
			errors.append("'beat_sheet' must be an Array of exactly 4 Dictionaries")
		else:
			for i in 4:
				var beat = (beats as Array)[i]
				if typeof(beat) != TYPE_DICTIONARY:
					errors.append("beat_sheet[%d] must be a Dictionary" % i)
					continue
				var role = beat.get("role")
				if typeof(role) != TYPE_STRING or String(role) != BEAT_ROLES[i]:
					errors.append("beat_sheet[%d].role must be '%s'" % [i, BEAT_ROLES[i]])
				var summary = beat.get("summary")
				if typeof(summary) != TYPE_STRING or String(summary).is_empty():
					errors.append("beat_sheet[%d].summary must be a non-empty String" % i)
				var tlt = beat.get("target_length_tiles")
				if not (tlt is int or tlt is float):
					errors.append("beat_sheet[%d].target_length_tiles must be an int >= 12" % i)
				elif int(tlt) < 12:
					errors.append("beat_sheet[%d].target_length_tiles=%s < 12" % [i, str(tlt)])

	return { "ok": errors.is_empty(), "errors": errors }


## Build a crisp system+user prompt instructing an LLM to emit strict JSON
## matching the Intent Brief schema.
static func build_llm_prompt(seed_val: int, biome_hint: String = "", absurdity_level: float = 0.5) -> String:
	var biome_line := "Any of these biomes: %s." % ", ".join(VALID_BIOMES)
	if not biome_hint.is_empty():
		biome_line = "Prefer this biome if valid, else pick the closest one: '%s'. Valid biomes: %s." % [biome_hint, ", ".join(VALID_BIOMES)]
	return """You are a Super Mario World level-design director. Respond with STRICT JSON ONLY (no prose, no commentary).

Produce ONE 2D platformer stage "Intent Brief" describing an intentional, playable SMW-style stage design.

Rules:
- biome: one of [%s]
- mechanic_to_teach: exactly one of [%s] — the stage TEACHES this mechanic before testing it.
- difficulty_arc: Array of exactly 4 floats in 0.1..1.0, non-decreasing (introduce < ... <= climax).
- beat_sheet: Array of exactly 4 objects. Their "role" fields must be, in order: %s. Each object needs a non-empty "summary" (one design sentence) and integer "target_length_tiles" >= 12.
- seed for this request: %d
- %s
- absurdity_level: %.2f — at this level of whimsy, fill "absurdity_twist" with a playful/memorable twist if absurdity_level > 0.0, else "" (empty string).

Return EXACTLY this JSON shape:
{
  "stage_id": "string",
  "display_name": "string",
  "biome": "string",
  "mechanic_to_teach": "string",
  "difficulty_arc": [0.2, 0.4, 0.7, 1.0],
  "beat_sheet": [
    {"role": "introduce", "summary": "string", "target_length_tiles": 32},
    {"role": "develop", "summary": "string", "target_length_tiles": 40},
    {"role": "twist", "summary": "string", "target_length_tiles": 36},
    {"role": "climax", "summary": "string", "target_length_tiles": 48}
  ],
  "signature_set_piece": "string",
  "callback": "string",
  "secret_hook": "string",
  "absurdity_twist": "string"
}""" % [
	", ".join(VALID_BIOMES),
	", ".join(VALID_MECHANICS),
	str(BEAT_ROLES).replace("[", "").replace("]", "").replace("'", ""),
	seed_val,
	biome_line,
	absurdity_level
]


## Strip optional markdown code fences, parse JSON, validate via validate_brief.
## Returns { ok: bool, brief: Dictionary, errors: Array[String] }.
static func parse_llm_json_response(raw_text: String) -> Dictionary:
	var text := raw_text.strip_edges()
	# Strip ```json ... ``` or ``` ... ``` fences if present.
	if text.begins_with("```"):
		var lines := text.split("\n")
		var body: Array[String] = []
		var inside := false
		for line in lines:
			var trimmed := line.strip_edges()
			if trimmed.begins_with("```"):
				if inside:
					break
				inside = true
				continue
			if inside:
				body.append(line)
		if not body.is_empty():
			text = "\n".join(body).strip_edges()

	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return { "ok": false, "brief": {}, "errors": ["response is not a JSON object"] }

	var result := validate_brief(parsed as Dictionary)
	if (result["ok"] as bool):
		return { "ok": true, "brief": parsed as Dictionary, "errors": [] as Array[String] }
	return { "ok": false, "brief": {}, "errors": result["errors"] as Array[String] }