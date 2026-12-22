extends RefCounted

## M73 — Retro SFX Synthesizer.
## 100% clean-room procedural 16-bit PCM synthesis (AudioStreamWAV,
## 22050 Hz, mono) for classic SMW-style gameplay sound effects.
## Zero external/ROM audio files: every waveform (square, pulse with duty,
## triangle, pseudo-random noise, frequency sweeps, arpeggios and ADSR
## envelopes) is generated sample-by-sample at runtime and cached.

const SAMPLE_RATE := 22050

enum Wave { SQUARE, PULSE, TRIANGLE, NOISE }

const SFX_IDS: Array[String] = [
	"jump", "spin_jump", "coin", "dragon_coin", "stomp", "kick",
	"powerup", "powerdown", "fireball", "cape_whoosh", "yoshi_tongue",
	"switch_press", "pipe_warp", "goal_fanfare",
]

static var _cache: Dictionary = {}

## Returns the full list of supported SFX ids (defensive copy).
static func get_supported_sfx() -> Array[String]:
	var out: Array[String] = []
	for id in SFX_IDS:
		out.append(id)
	return out

## Synthesizes (and caches) a clean-room AudioStreamWAV for sfx_id.
## Returns null for unknown ids.
static func synthesize(sfx_id: String) -> AudioStreamWAV:
	if _cache.has(sfx_id):
		return _cache[sfx_id] as AudioStreamWAV
	if not SFX_IDS.has(sfx_id):
		return null
	var wav := _build_sfx(sfx_id)
	_cache[sfx_id] = wav
	return wav

# ---------------------------------------------------------------------------
# Sound design tables: each entry is a list of [duration, f0, f1, wave, duty]
# segments rendered back-to-back (arpeggios = note sequences, sweeps have
# f0 != f1). Amplitudes/ADSR are tuned per SFX below.
# ---------------------------------------------------------------------------

static func _build_sfx(sfx_id: String) -> AudioStreamWAV:
	var parts: Array[PackedFloat32Array] = []
	match sfx_id:
		"jump": # short upward "wuo" pulse blip
			parts = [_seg(0.14, 520.0, 900.0, Wave.PULSE, 0.5, 0.005, 0.03, 0.7, 0.05)]
		"spin_jump": # two rising pulse notes
			parts = [
				_seg(0.06, 440.0, 440.0, Wave.PULSE, 0.25, 0.002, 0.01, 0.8, 0.02),
				_seg(0.09, 700.0, 1100.0, Wave.PULSE, 0.5, 0.003, 0.02, 0.7, 0.04),
			]
		"coin": # classic B5 -> E6 two-step sparkle
			parts = [
				_seg(0.05, 987.8, 987.8, Wave.SQUARE, 0.5, 0.001, 0.01, 0.9, 0.02),
				_seg(0.32, 1318.5, 1318.5, Wave.SQUARE, 0.5, 0.001, 0.06, 0.6, 0.12),
			]
		"dragon_coin": # dragon coin: higher, longer, gentle vibrato-free arpeggio
			parts = [
				_seg(0.07, 1174.7, 1174.7, Wave.SQUARE, 0.5, 0.001, 0.02, 0.8, 0.02),
				_seg(0.07, 1568.0, 1568.0, Wave.SQUARE, 0.5, 0.001, 0.02, 0.8, 0.02),
				_seg(0.35, 2093.0, 2093.0, Wave.SQUARE, 0.5, 0.001, 0.08, 0.5, 0.15),
			]
		"stomp": # thump: low square sweep down + noise burst
			parts = [
				_seg(0.04, 900.0, 1200.0, Wave.NOISE, 0.5, 0.001, 0.01, 0.8, 0.02),
				_seg(0.10, 320.0, 90.0, Wave.SQUARE, 0.5, 0.001, 0.03, 0.6, 0.05),
			]
		"kick": # shell kick: quick square descending blip
			parts = [_seg(0.08, 620.0, 180.0, Wave.SQUARE, 0.5, 0.001, 0.02, 0.7, 0.04)]
		"powerup": # rising square arpeggio (C5 E5 G5 C6)
			parts = _arp([523.3, 659.3, 784.0, 1046.5], 0.09, Wave.SQUARE, 0.5, 0.35)
		"powerdown": # falling square arpeggio (C6 G5 E5 C5)
			parts = _arp([1046.5, 784.0, 659.3, 523.3], 0.10, Wave.SQUARE, 0.5, 0.4)
		"fireball": # flick: pulse sweep down + short noise puff
			parts = [
				_seg(0.05, 1400.0, 500.0, Wave.PULSE, 0.25, 0.001, 0.01, 0.6, 0.03),
				_seg(0.07, 700.0, 200.0, Wave.NOISE, 0.5, 0.001, 0.02, 0.5, 0.04),
			]
		"cape_whoosh": # amplitude-swelled noise sweep
			parts = [
				_seg(0.12, 300.0, 900.0, Wave.NOISE, 0.5, 0.08, 0.03, 0.9, 0.04),
				_seg(0.16, 900.0, 250.0, Wave.NOISE, 0.5, 0.01, 0.05, 0.5, 0.08),
			]
		"yoshi_tongue": # short wet "blorp": low pulse sweep down
			parts = [_seg(0.12, 400.0, 120.0, Wave.PULSE, 0.25, 0.002, 0.03, 0.8, 0.05)]
		"switch_press": # two-tone mechanical click (high then higher square)
			parts = [
				_seg(0.05, 1046.5, 1046.5, Wave.SQUARE, 0.5, 0.001, 0.01, 0.7, 0.02),
				_seg(0.09, 1568.0, 1568.0, Wave.SQUARE, 0.5, 0.001, 0.02, 0.7, 0.04),
			]
		"pipe_warp": # descending triangle sweep (classic warp dive)
			parts = [
				_seg(0.30, 900.0, 180.0, Wave.TRIANGLE, 0.5, 0.005, 0.05, 0.8, 0.08),
				_seg(0.25, 180.0, 60.0, Wave.NOISE, 0.5, 0.01, 0.05, 0.6, 0.10),
			]
		"goal_fanfare": # celebratory fanfare: rising run + held chord notes
			parts = _fanfare_parts()
		_:
			parts = [_seg(0.05, 440.0, 440.0, Wave.TRIANGLE, 0.5, 0.001, 0.01, 0.8, 0.02)]
	return _to_wav(_concat(parts))

# ---------------------------------------------------------------------------
# Rendering primitives
# ---------------------------------------------------------------------------

## Renders one tone segment: duration seconds, frequency sweep f0->f1,
## waveform type, pulse duty (for Wave.PULSE), and ADSR times/level.
static func _seg(duration: float, f0: float, f1: float, wave: int, duty: float,
		a: float, d: float, s: float, r: float) -> PackedFloat32Array:
	var n := int(duration * SAMPLE_RATE)
	if n <= 0:
		return PackedFloat32Array()
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var noise_state: int = 0x1F123455
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(f0, f1, float(t) / maxf(duration, 0.0001))
		var sample := 0.0
		match wave:
			Wave.SQUARE:
				sample = 1.0 if _wrap(phase) < 0.5 else -1.0
			Wave.PULSE:
				sample = 1.0 if _wrap(phase) < duty else -1.0
			Wave.TRIANGLE:
				var p := _wrap(phase)
				sample = 4.0 * absf(p - 0.5) - 1.0
			Wave.NOISE:
				# Deterministic 31-bit LCG -> pseudo-random white noise.
				noise_state = (noise_state * 1103515245 + 12345) & 0x7FFFFFFF
				sample = float(noise_state) / float(0x7FFFFFFF) * 2.0 - 1.0
		if wave != Wave.NOISE:
			phase += freq / float(SAMPLE_RATE)
		out[i] = sample * _adsr(float(i), n, a, d, s, r) * 0.5
	return out

## ADSR envelope over a segment given in seconds (attack/decay/release) and
## sustain level 0..1. Sample index-based for precision.
static func _adsr(idx: int, total: int, a: float, d: float, s: float, r: float) -> float:
	var t := float(idx) / float(SAMPLE_RATE)
	var dur := float(total) / float(SAMPLE_RATE)
	if t < a:
		return t / maxf(a, 0.0001)
	if t < a + d:
		return lerpf(1.0, s, (t - a) / maxf(d, 0.0001))
	if t < dur - r:
		return s
	var rel := (dur - t) / maxf(r, 0.0001)
	return clampf(s * rel, 0.0, 1.0)

static func _fanfare_parts() -> Array[PackedFloat32Array]:
	var run: Array[PackedFloat32Array] = _arp([392.0, 523.3, 659.3, 784.0], 0.11, Wave.PULSE, 0.25, 0.5)
	var held: Array[PackedFloat32Array] = [
		_seg(0.22, 1046.5, 1046.5, Wave.SQUARE, 0.5, 0.003, 0.05, 0.75, 0.10),
		_seg(0.45, 1318.5, 1318.5, Wave.SQUARE, 0.5, 0.003, 0.08, 0.6, 0.20),
	]
	return run + held

## Builds an arpeggio: each note is a short pulse/square tone.
static func _arp(notes: Array[float], note_len: float, wave: int, duty: float, tail: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for f in notes:
		out.append(_seg(note_len, f, f, wave, duty, 0.002, 0.015, 0.8, note_len * 0.4))
	return out

static func _wrap(phase: float) -> float:
	var p := phase - floorf(phase)
	return p if p >= 0.0 and p < 1.0 else fmod(phase, 1.0)

static func _concat(parts: Array[PackedFloat32Array]) -> PackedFloat32Array:
	var all := PackedFloat32Array()
	for part in parts:
		all.append_array(part)
	return all

## Converts float samples [-1, 1] to little-endian 16-bit PCM AudioStreamWAV.
static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav