extends RefCounted
class_name IntentProvider
## M85 — Tier 1: Pluggable IntentProvider backend.
## Produces validated Intent Briefs either deterministically (seeded RNG,
## offline-safe) or via an OpenAI-compatible chat/completions HTTP endpoint.

const IntentBriefScript := preload("res://scripts/gen/intent_brief_schema.gd")

const MODE_DETERMINISTIC := "deterministic"
const MODE_OPENAI_HTTP := "openai_http"

var mode: String = MODE_DETERMINISTIC
var endpoint_url: String = "http://100.83.48.106:8080/v1/chat/completions"
var model_name: String = "qwen4-35b-a3b"
var api_key: String = ""

const ABSURD_TWISTS: Array[String] = [
	"All Koopas believe they are royalty guarding a giant cheese wheel.",
	"A rogue Toad has unionized the lava bubbles, demanding hazard-free Sundays.",
	"The castle's throne room is haunted by a ghost that only haunts at half-speed.",
	"Yoshi insists every platform he swallows must be eaten alphabetically.",
	"A warp whistle blows itself whenever anyone stands still for five seconds.",
	"The boss is a shy Bowser impersonator who apologizes mid-fight.",
	"Every checkpoint is staffed by extremely enthusiastic fake princesses.",
	"The coins are on strike: they levitate one tile higher than usual in protest."
]

const SET_PIECES: Dictionary = {
	"meadow": ["A downhill sprint past bouncy mushroom trees", "A treehouse village strung with rope bridges", "Rolling hills with hidden underground pipe warps"],
	"cave": ["A vertical crystal shaft with staggered rock ledges", "A lava-fall grotto crossed on falling blocks", "A narrow minecart-adjacent tunnel of one-way ledges"],
	"sky": ["A cloud-hop gauntlet with rotating Skewer Rings", "A sky-garden garden tower tended by hovering Lakitu friends", "Storm-lit floating islands linked by springboards"],
	"forest": ["A giant-tree climb through hollow log loops", "A foggy thicket of vine-swing checkpoints", "A treetop boardwalk chased by Beedle flights"],
	"castle": ["A lava-moat throne hall with flame bars on timers", "A descending stairwell gauntlet of Bullet Bills", "A mirror-floored ball-and-chain corridor"],
	"ghost": ["A candle-lit haunted mansion with phase-shifting doors", "A foggy graveyard where Boos freeze when lit", "A clock tower where the pendulum is a moving platform"],
	"water": ["A sunken galleon dive with current jets", "A coral maze with darting Bloopers", "A bubble-up, swim-through shipwreck shortcut"],
	"star": ["A meteor-field sprint across regenerating platforms", "A rainbow-road velocity trial", "A cosmic arena of bouncing Star Coins"],
	"special": ["A warped bonus room that recombines every biome", "An anniversary celebration stage of callbacks", "A mystery house whose walls swap on P-switches"]
}

const CALLBACKS: Array[String] = [
	"The twist beat reprises a platform layout from the introduce beat, but inverted.",
	"A P-switch block appears in the climax exactly where it first appeared at the start.",
	"The finale reuses the opening hill, now flooded, forcing a swim-through reroute.",
	"A familiar Goomba formation returns as the climax's only enemy pattern.",
	"The secret room mirrors the first checkpoint room with mirrored slopes."
]

const SECRET_HOOKS: Array[String] = [
	"A fake block above the first hill hides a 1-up vine.",
	"A hidden exit door opens only after collecting 3 coins in the twist beat.",
	"A cracked wall behind a waterfall reveals a Star Road-adjacent bonus room.",
	"A Keyhole guarded by a red-paratroopa guard in the climax.",
	"An invisible switch block midway restarts players at the secret exit path."
]


## Synthesize an intentional, fully-valid 4-beat brief from a seed.
func generate_brief_deterministic(seed_val: int, biome_hint: String = "", absurdity_level: float = 0.5) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Biome: honor hint when valid, else roll from the pool.
	var biome: String = ""
	if IntentBriefScript.VALID_BIOMES.has(biome_hint):
		biome = biome_hint
	else:
		biome = IntentBriefScript.VALID_BIOMES[rng.randi_range(0, IntentBriefScript.VALID_BIOMES.size() - 1)]

	# Mechanic: pick one (biome-flavored picks kept simple — always valid).
	var mechanic: String = IntentBriefScript.VALID_MECHANICS[rng.randi_range(0, IntentBriefScript.VALID_MECHANICS.size() - 1)]

	# Escalating difficulty arc within 0.1..1.0 (guaranteed non-decreasing).
	var start := rng.randf_range(0.1, 0.3)
	var step := rng.randf_range(0.12, 0.25)
	var arc: Array = [start]
	for i in 3:
		arc.append(minf(arc[arc.size() - 1] + step, 1.0))

	# Beat sheet: introduce/develop/twist/climax, each >= 12 tiles.
	var beat_summaries := [
		"Safe approach that shows off the %s mechanic in low stakes." % mechanic,
		"Layered challenges combining slopes and enemies around %s." % mechanic,
		"A surprise recontextualization of %s with a fresh spatial twist." % mechanic,
		"A timed mastery gauntlet proving full control of %s under pressure." % mechanic
	]
	var beat_lengths: Array[int] = [
		rng.randi_range(24, 40), rng.randi_range(32, 56), rng.randi_range(24, 48), rng.randi_range(40, 72)
	]
	var beats: Array = []
	for i in 4:
		beats.append({
			"role": IntentBriefScript.BEAT_ROLES[i],
			"summary": beat_summaries[i],
			"target_length_tiles": beat_lengths[i]
		})

	var pieces: Array = SET_PIECES[biome]
	var twist := ""
	if absurdity_level > 0.0 and rng.randf() <= absurdity_level:
		twist = ABSURD_TWISTS[rng.randi_range(0, ABSURD_TWISTS.size() - 1)]

	return {
		"stage_id": "gen_%d" % seed_val,
		"display_name": "%s %s Stage" % [biome.capitalize(), mechanic.replace("_", " ").capitalize()],
		"biome": biome,
		"mechanic_to_teach": mechanic,
		"difficulty_arc": arc,
		"beat_sheet": beats,
		"signature_set_piece": pieces[rng.randi_range(0, pieces.size() - 1)],
		"callback": CALLBACKS[rng.randi_range(0, CALLBACKS.size() - 1)],
		"secret_hook": SECRET_HOOKS[rng.randi_range(0, SECRET_HOOKS.size() - 1)],
		"absurdity_twist": twist
	}


## Build the exact OpenAI chat/completions JSON body ready for HTTPRequest.
func build_http_request_payload(seed_val: int, biome_hint: String = "", absurdity_level: float = 0.5) -> Dictionary:
	var prompt := IntentBriefScript.build_llm_prompt(seed_val, biome_hint, absurdity_level)
	return {
		"model": model_name,
		"temperature": 0.7,
		"max_tokens": 1024,
		"messages": [
			{ "role": "system", "content": "You are a level-design director. Reply with strict JSON only." },
			{ "role": "user", "content": prompt }
		]
	}


## Parse an LLM chat/completions raw body (JSON) or its direct JSON brief;
## on any failure, fall back to the deterministic generator tagged fallback_used.
func parse_or_fallback(raw_llm_response: String, seed_val: int, biome_hint: String = "") -> Dictionary:
	# If the response is a full chat/completions envelope, extract choices[0].message.content.
	var text := raw_llm_response.strip_edges()
	if text.begins_with("{"):
		var envelope = JSON.parse_string(text)
		if typeof(envelope) == TYPE_DICTIONARY:
			var env := envelope as Dictionary
			var choices = env.get("choices")
			if choices is Array and not (choices as Array).is_empty():
				var first = (choices as Array)[0]
				if first is Dictionary and (first as Dictionary).has("message"):
					var msg = (first as Dictionary)["message"]
					if msg is Dictionary and (msg as Dictionary).has("content") and typeof((msg as Dictionary)["content"]) == TYPE_STRING:
						text = String((msg as Dictionary)["content"])

	var parsed := IntentBriefScript.parse_llm_json_response(text)
	if parsed["ok"] as bool:
		return parsed["brief"] as Dictionary

	var fallback := generate_brief_deterministic(seed_val, biome_hint, 0.5)
	fallback["fallback_used"] = true
	return fallback