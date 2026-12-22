extends RefCounted
## M92 — Delta-compression snapshot codec for the host-authoritative netcode.
##
## Quantizes player state into compact delta packets so the wire only carries
## changed fields:
##   - Position quantized to 0.5px integers (int(round(x * 2.0))), sent as int16s.
##   - Velocity quantized to 1px/s integers, sent as int16s.
##   - A bitmask (BIT_POS/BIT_VEL/BIT_STATE/BIT_AREA) flags which groups changed;
##     unchanged groups are simply omitted from the packet dictionary.

## Field-change bitmask flags.
const BIT_POS := 1
const BIT_VEL := 2
const BIT_STATE := 4
const BIT_AREA := 8
const MASK_ALL := BIT_POS | BIT_VEL | BIT_STATE | BIT_AREA


# ------------------------------------------------------------- quantization

static func _quantize_pos(v: float) -> int:
	return int(round(float(v) * 2.0))


static func _dequantize_pos(q: int) -> float:
	return float(q) / 2.0


static func _quantize_vel(v: float) -> int:
	return int(round(float(v)))


# ---------------------------------------------------------------- encoding

## Full snapshot packet: every field present, mask = MASK_ALL.
static func encode_full(state: Dictionary) -> Dictionary:
	return {
		"peer_id": int(state.get("peer_id", 0)),
		"mask": MASK_ALL,
		"x": _dequantize_pos(_quantize_pos(float(state.get("x", 0.0)))),
		"y": _dequantize_pos(_quantize_pos(float(state.get("y", 0.0)))),
		"vx": float(_quantize_vel(float(state.get("vx", 0.0)))),
		"vy": float(_quantize_vel(float(state.get("vy", 0.0)))),
		"form": String(state.get("form", "small")),
		"anim": String(state.get("anim", "stand")),
		"facing": int(state.get("facing", 1)),
		"area_id": String(state.get("area_id", "")),
	}


## Delta packet carrying ONLY the field groups that changed (compared on the
## quantized wire representation). Returns an empty {} when nothing changed
## beyond the quantization threshold.
static func encode_delta(prev_state: Dictionary, curr_state: Dictionary) -> Dictionary:
	var prev := _quantize_state(prev_state)
	var curr := _quantize_state(curr_state)
	var delta := {"peer_id": int(curr_state.get("peer_id", 0)), "mask": 0}

	# Position group.
	if int(prev["px"]) != int(curr["px"]) or int(prev["py"]) != int(curr["py"]):
		delta["mask"] |= BIT_POS
		delta["x"] = _dequantize_pos(int(curr["px"]))
		delta["y"] = _dequantize_pos(int(curr["py"]))

	# Velocity group.
	if int(prev["pvx"]) != int(curr["pvx"]) or int(prev["pvy"]) != int(curr["pvy"]):
		delta["mask"] |= BIT_VEL
		delta["vx"] = float(int(curr["pvx"]))
		delta["vy"] = float(int(curr["pvy"]))

	# Discrete state group (form / anim / facing).
	if String(prev["form"]) != String(curr["form"]) \
			or String(prev["anim"]) != String(curr["anim"]) \
			or int(prev["facing"]) != int(curr["facing"]):
		delta["mask"] |= BIT_STATE
		delta["form"] = String(curr["form"])
		delta["anim"] = String(curr["anim"])
		delta["facing"] = int(curr["facing"])

	# Area group (only sent when the player actually changed areas).
	if String(prev["area_id"]) != String(curr["area_id"]):
		delta["mask"] |= BIT_AREA
		delta["area_id"] = String(curr["area_id"])

	if int(delta["mask"]) == 0:
		return {}
	return delta


## Applies a delta packet onto a (client-side) base state, returning the new
## authoritative-matching state.
static func apply_delta(base_state: Dictionary, delta: Dictionary) -> Dictionary:
	var out := base_state.duplicate(true)
	var mask := int(delta.get("mask", 0))
	if mask & BIT_POS != 0:
		out["x"] = float(delta.get("x", out.get("x", 0.0)))
		out["y"] = float(delta.get("y", out.get("y", 0.0)))
	if mask & BIT_VEL != 0:
		out["vx"] = float(delta.get("vx", out.get("vx", 0.0)))
		out["vy"] = float(delta.get("vy", out.get("vy", 0.0)))
	if mask & BIT_STATE != 0:
		out["form"] = String(delta.get("form", out.get("form", "")))
		out["anim"] = String(delta.get("anim", out.get("anim", "")))
		out["facing"] = int(delta.get("facing", out.get("facing", 1)))
	if mask & BIT_AREA != 0:
		out["area_id"] = String(delta.get("area_id", out.get("area_id", "")))
	return out


## Interest-filtered batch for one target area's client: only peers currently
## in `target_area_id` whose state changed contribute packets. Peers unseen by
## this client (no prev state) get a full snapshot so they can be spawned.
static func build_area_filtered_batch(
		prev_states: Dictionary, curr_states: Dictionary, target_area_id: String
) -> Array[Dictionary]:
	var batch: Array[Dictionary] = []
	for peer_key in curr_states:
		var curr: Dictionary = curr_states[peer_key]
		if String(curr.get("area_id", "")) != target_area_id:
			continue
		var prev: Variant = prev_states.get(peer_key, null)
		if prev == null or not (prev is Dictionary):
			batch.append(encode_full(curr))
			continue
		var delta := encode_delta(prev as Dictionary, curr)
		if not delta.is_empty():
			batch.append(delta)
	return batch


## Realistic compact wire size: 2B header (peer id int16) + 1B mask + fields
## actually present on the wire (4B pos when changed, 4B vel, 3B state) +
## area_id length when the area group is sent.
static func estimate_packet_bytes(packet: Dictionary) -> int:
	var bytes := 2 + 1
	var mask := int(packet.get("mask", 0))
	if mask & BIT_POS != 0:
		bytes += 4
	if mask & BIT_VEL != 0:
		bytes += 4
	if mask & BIT_STATE != 0:
		bytes += 3
	if mask & BIT_AREA != 0:
		bytes += String(packet.get("area_id", "")).length()
	return bytes


# ------------------------------------------------------------- internals

static func _quantize_state(state: Dictionary) -> Dictionary:
	return {
		"px": _quantize_pos(float(state.get("x", 0.0))),
		"py": _quantize_pos(float(state.get("y", 0.0))),
		"pvx": _quantize_vel(float(state.get("vx", 0.0))),
		"pvy": _quantize_vel(float(state.get("vy", 0.0))),
		"form": String(state.get("form", "small")),
		"anim": String(state.get("anim", "stand")),
		"facing": int(state.get("facing", 1)),
		"area_id": String(state.get("area_id", "")),
	}