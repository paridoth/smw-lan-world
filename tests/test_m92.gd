extends SceneTree
## M92 — 16-player headless bot stress test & delta-compression tuning.
##
## Simulates 16 LAN players across 4 areas (4 bots per area) for 120 ticks
## (4s at 30Hz), comparing naive full-snapshot broadcast against
## quantized delta + per-area interest-filtered delivery:
##   - >= 60% bandwidth reduction required.
##   - Decoded client states match authoritative state within <= 0.5px and
##     exact area/form/anim/facing.
##   - Whole simulation runs in < 1000ms wall-clock.

const CODEC_PATH := "res://scripts/net/delta_snapshot_codec.gd"

const AREA_IDS: Array[String] = ["w1_1_meadow", "w1_2_hills", "w2_1_plains", "special_1_gnarly"]
const BOT_COUNT := 16
const PER_AREA := 4
const TICKS := 120

var _ran: bool = false


func _initialize() -> void:
	pass


func _physics_process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_test()
	return true


# ------------------------------------------------------------------ helpers

func _make_state(peer_id: int, area_id: String) -> Dictionary:
	return {
		"peer_id": peer_id,
		"area_id": area_id,
		"x": 128.0 + float(peer_id % PER_AREA) * 32.0,
		"y": 240.0,
		"vx": 0.0,
		"vy": 0.0,
		"form": "small",
		"anim": "stand",
		"facing": 1,
	}


# ------------------------------------------------------------------ test body

func _run_test() -> void:
	var ok := true
	var CodecScript: Script = load(CODEC_PATH)
	if CodecScript == null:
		print("FAIL: could not load delta snapshot codec")
		_finish(false)
		return

	# --- authoritative server state for 16 bots across 4 areas ---
	var server_states: Dictionary = {}
	for i in range(BOT_COUNT):
		var area_idx := i / PER_AREA
		server_states[1 + i] = _make_state(1 + i, AREA_IDS[area_idx])

	# --- client-side mirrors (one per area client) ---
	var clients: Dictionary = {}
	for area_id in AREA_IDS:
		clients[area_id] = {}

	# --- byte accounting ---
	var naive_bytes := 0
	var delta_bytes := 0
	var max_pos_err := 0.0
	var state_mismatch := false
	var start_ms := Time.get_ticks_msec()

	for tick in range(TICKS):
		# Advance authoritative simulation for all 16 bots.
		for key in server_states.keys():
			var st: Dictionary = server_states[key]
			var peer_id := int(st["peer_id"])
			if peer_id % 2 == 1:
				# Continuous walker: oscillates horizontally, flips facing.
				st["x"] = float(st["x"]) + sin(float(tick) * 0.25) * 2.0
				st["vx"] = cos(float(tick) * 0.25) * 90.0
				st["facing"] = 1 if st["vx"] >= 0.0 else -1
				st["anim"] = "run"
			else:
				# Idle/pausing bot: stands still, occasionally emotes/moves 2px.
				st["vy"] = 0.0
				if tick % 30 == 14:
					st["y"] = float(st["y"]) - 24.0 # little hop
					st["anim"] = "jump"
				elif tick % 30 == 20:
					st["y"] = float(st["y"]) + 24.0 # lands
					st["anim"] = "stand"

		# --- naive scheme: full snapshot broadcast of every peer, every tick ---
		for key in server_states.keys():
			var full: Dictionary = CodecScript.encode_full(server_states[key])
			naive_bytes += int(CodecScript.estimate_packet_bytes(full))

		# --- delta + area-filtered scheme: each area client only gets its peers ---
		for area_id in AREA_IDS:
			var client: Dictionary = clients[area_id]
			var batch: Array[Dictionary] = CodecScript.build_area_filtered_batch(
				client, server_states, area_id
			)
			for packet in batch:
				delta_bytes += int(CodecScript.estimate_packet_bytes(packet))
				var peer_key: Variant = packet["peer_id"]
				var base: Dictionary = client.get(peer_key, _make_state(0, area_id))
				if not client.has(peer_key):
					# First sighting: full snapshot installs the peer.
					client[peer_key] = CodecScript.apply_delta(base, packet)
					continue
				var decoded: Dictionary = CodecScript.apply_delta(base, packet)
				client[peer_key] = decoded

				# --- correctness checks vs authoritative state ---
				var truth: Dictionary = server_states[peer_key]
				var err_x: float = abs(float(decoded["x"]) - float(truth["x"]))
				var err_y: float = abs(float(decoded["y"]) - float(truth["y"]))
				max_pos_err = maxf(max_pos_err, maxf(err_x, err_y))
				if String(decoded["area_id"]) != String(truth["area_id"]) \
						or String(decoded["form"]) != String(truth["form"]) \
						or String(decoded["anim"]) != String(truth["anim"]) \
						or int(decoded["facing"]) != int(truth["facing"]):
					state_mismatch = true

	var elapsed_ms := Time.get_ticks_msec() - start_ms
	var savings_pct := 0.0
	if naive_bytes > 0:
		savings_pct = (1.0 - float(delta_bytes) / float(naive_bytes)) * 100.0

	print("M92 stress: %d bots x %d ticks, savings=%.1f%%, max_err=%.2fpx, sim=%dms" \
		% [BOT_COUNT, TICKS, savings_pct, max_pos_err, elapsed_ms])

	if savings_pct < 60.0:
		print("FAIL: delta+area filtering only saved %.1f%% (need >= 60%%)" % savings_pct)
		ok = false
	if max_pos_err > 0.5:
		print("FAIL: position error %.2fpx exceeds 0.5px" % max_pos_err)
		ok = false
	if state_mismatch:
		print("FAIL: decoded area/form/anim/facing mismatch")
		ok = false
	if elapsed_ms >= 1000:
		print("FAIL: simulation took %dms (>= 1000ms)" % elapsed_ms)
		ok = false

	_finish(ok)


func _finish(success: bool) -> void:
	if success:
		print("PASS: M92")
		quit(0)
	else:
		print("FAIL: M92")
		quit(1)