extends RefCounted

## M74 — Retro Music Synthesizer.
## 100% clean-room procedural 16-bit chiptune loop generator: every area BGM,
## special override theme (starman / p_switch) and the Yoshi bongo percussion
## stem is synthesized sample-by-sample at runtime into a looping
## AudioStreamWAV (LOOP_FORWARD, 22050 Hz, 16-bit mono). Zero ROM/external
## audio: melody (square/pulse) + bass (triangle) voices are composed from
## original note tables and rendered with per-note ADSR envelopes.
## Loops are kept concise (~1.6-2.4 s) so headless synthesis stays fast.

const SAMPLE_RATE := 22050

enum Wave { SQUARE, PULSE, TRIANGLE }

const THEME_IDS: Array[String] = [
	"overworld", "meadow", "cave", "sky", "forest", "castle",
	"ghost", "water", "star", "special", "boss",
	"starman", "p_switch", "yoshi_bongo",
]

## Themes that may override the base area BGM via push_music_override().
const OVERRIDE_IDS: Array[String] = ["starman", "p_switch"]

static var _cache: Dictionary = {}

## Returns the full list of supported theme ids (defensive copy).
static func get_supported_themes() -> Array[String]:
	var out: Array[String] = []
	for id in THEME_IDS:
		out.append(id)
	return out

## Synthesizes (and caches) a clean-room looping AudioStreamWAV for theme_id.
## Returns null for unknown ids.
static func synthesize_theme(theme_id: String) -> AudioStreamWAV:
	if _cache.has(theme_id):
		return _cache[theme_id] as AudioStreamWAV
	if not THEME_IDS.has(theme_id):
		return null
	var wav := _build_theme(theme_id)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = wav.data.size() # byte offset of end-of-data == full-sample loop
	_cache[theme_id] = wav
	return wav

# ---------------------------------------------------------------------------
# Chiptune arrangement tables. Each theme is a Dictionary with:
#   melody/bass : Array of [freq_hz, dur_seconds] notes (freq 0.0 == rest)
#   mel_wave/mel_duty/bass_wave : timbre shaping
# Loops are deliberately short (1.6-2.4 s) so synthesis stays <50ms.
# ---------------------------------------------------------------------------

static func _arrangement(theme_id: String) -> Dictionary:
	match theme_id:
		"overworld": # bright C-major march, bouncy eighths (~2.0s loop)
			return _theme(148.0, Wave.SQUARE, 0.5, [
				[659.25, 0.13], [783.99, 0.13], [1046.5, 0.13], [783.99, 0.13],
				[659.25, 0.13], [783.99, 0.13], [1046.5, 0.26], [0.0, 0.13],
				[587.33, 0.13], [659.25, 0.13], [523.25, 0.13], [587.33, 0.13],
				[659.25, 0.26], [783.99, 0.13], [659.25, 0.39], [0.0, 0.13],
			], [
				[130.81, 0.26], [130.81, 0.26], [98.0, 0.26], [98.0, 0.26],
				[174.61, 0.26], [130.81, 0.26], [98.0, 0.52], [130.81, 0.26],
			])
		"meadow": # gentle F-major stroll (~2.1s loop)
			return _theme(132.0, Wave.PULSE, 0.25, [
				[698.46, 0.17], [587.33, 0.17], [523.25, 0.17], [440.0, 0.17],
				[523.25, 0.34], [440.0, 0.17], [349.23, 0.17], [440.0, 0.17],
				[523.25, 0.17], [698.46, 0.17], [659.25, 0.51], [0.0, 0.17],
			], [
				[87.31, 0.34], [130.81, 0.34], [110.0, 0.34], [87.31, 0.34],
				[174.61, 0.34], [130.81, 0.34], [87.31, 0.51], [0.0, 0.17],
			])
		"cave": # sparse low minor descent, moody (~2.0s loop)
			return _theme(110.0, Wave.SQUARE, 0.25, [
				[220.0, 0.3], [0.0, 0.15], [261.63, 0.3], [0.0, 0.15],
				[207.65, 0.3], [0.0, 0.45], [196.0, 0.3], [0.0, 0.3],
			], [
				[65.41, 0.45], [58.27, 0.45], [65.41, 0.3], [49.0, 0.3],
				[61.74, 0.45], [65.41, 0.6],
			])
		"sky": # airy high arpeggio float (~2.0s loop)
			return _theme(160.0, Wave.PULSE, 0.25, [
				[1046.5, 0.11], [1318.5, 0.11], [1568.0, 0.11], [2093.0, 0.11],
				[1568.0, 0.11], [1318.5, 0.11], [1046.5, 0.22], [784.0, 0.11],
				[1046.5, 0.11], [1318.5, 0.22], [1568.0, 0.44], [0.0, 0.11],
			], [
				[261.63, 0.55], [196.0, 0.55], [220.0, 0.44], [174.61, 0.44],
			])
		"forest": # mid-range wandering melody in G (~2.1s loop)
			return _theme(138.0, Wave.SQUARE, 0.5, [
				[392.0, 0.16], [493.88, 0.16], [587.33, 0.16], [493.88, 0.16],
				[392.0, 0.32], [329.63, 0.16], [392.0, 0.16], [493.88, 0.32],
				[587.33, 0.16], [659.25, 0.16], [587.33, 0.32], [0.0, 0.16],
			], [
				[98.0, 0.32], [123.47, 0.32], [73.42, 0.32], [98.0, 0.32],
				[146.83, 0.32], [98.0, 0.48], [123.47, 0.16],
			])
		"castle": # driving dark A-minor ostinato (~2.0s loop)
			return _theme(152.0, Wave.SQUARE, 0.5, [
				[440.0, 0.12], [523.25, 0.12], [440.0, 0.12], [587.33, 0.12],
				[440.0, 0.12], [659.25, 0.12], [587.33, 0.12], [523.25, 0.12],
				[440.0, 0.24], [0.0, 0.12], [659.25, 0.12], [698.46, 0.36],
			], [
				[110.0, 0.12], [110.0, 0.12], [110.0, 0.12], [110.0, 0.12],
				[103.83, 0.12], [103.83, 0.12], [110.0, 0.24], [87.31, 0.12],
				[110.0, 0.12], [98.0, 0.12], [110.0, 0.36],
			])
		"ghost": # eerie slow tremolo minor, floating (~2.4s loop)
			return _theme(96.0, Wave.PULSE, 0.25, [
				[587.33, 0.4], [554.37, 0.4], [587.33, 0.4], [466.16, 0.4],
				[440.0, 0.4], [0.0, 0.4],
			], [
				[146.83, 0.8], [138.59, 0.8], [146.83, 0.8],
			])
		"water": # swaying submerged waltz feel (~2.2s loop)
			return _theme(126.0, Wave.TRIANGLE, 0.5, [
				[523.25, 0.24], [622.25, 0.24], [783.99, 0.24], [622.25, 0.24],
				[523.25, 0.24], [466.16, 0.24], [440.0, 0.48], [0.0, 0.24],
			], [
				[174.61, 0.24], [130.81, 0.24], [174.61, 0.24],
				[155.56, 0.24], [116.54, 0.24], [155.56, 0.24],
				[174.61, 0.48],
			])
		"star": # jubilant fast C-major run (~1.9s loop)
			return _theme(176.0, Wave.SQUARE, 0.5, [
				[523.25, 0.105], [659.25, 0.105], [783.99, 0.105], [1046.5, 0.105],
				[987.77, 0.105], [1046.5, 0.105], [1318.5, 0.21], [1046.5, 0.105],
				[880.0, 0.105], [783.99, 0.105], [880.0, 0.21], [1046.5, 0.21],
			], [
				[130.81, 0.21], [130.81, 0.21], [98.0, 0.21], [130.81, 0.21],
				[164.81, 0.21], [130.81, 0.21], [196.0, 0.21], [130.81, 0.21],
			])
		"special": # triumphant fanfare-ish sparkle (~2.0s loop)
			return _theme(150.0, Wave.PULSE, 0.25, [
				[784.0, 0.12], [987.77, 0.12], [1174.7, 0.12], [1318.5, 0.24],
				[1174.7, 0.12], [1318.5, 0.12], [1568.0, 0.36], [0.0, 0.12],
				[1318.5, 0.12], [1174.7, 0.12], [1046.5, 0.36],
			], [
				[196.0, 0.24], [246.94, 0.24], [293.66, 0.24], [196.0, 0.24],
				[261.63, 0.24], [293.66, 0.24], [392.0, 0.48],
			])
		"boss": # ominous chromatic minor stomp (~2.0s loop)
			return _theme(144.0, Wave.SQUARE, 0.5, [
				[233.08, 0.14], [0.0, 0.14], [233.08, 0.14], [220.0, 0.14],
				[0.0, 0.14], [233.08, 0.14], [311.13, 0.14], [293.66, 0.14],
				[233.08, 0.28], [0.0, 0.14],
			], [
				[58.27, 0.14], [58.27, 0.14], [69.3, 0.14], [58.27, 0.14],
				[51.91, 0.14], [58.27, 0.14], [58.27, 0.42], [73.42, 0.14],
				[58.27, 0.14],
			])
		"starman": # urgent fast chase riff (override theme) (~1.7s loop)
			return _theme(200.0, Wave.PULSE, 0.5, [
				[1046.5, 0.09], [1244.5, 0.09], [1396.9, 0.09], [1568.0, 0.09],
				[1396.9, 0.09], [1244.5, 0.09], [1046.5, 0.09], [1244.5, 0.09],
				[1396.9, 0.18], [1568.0, 0.09], [1760.0, 0.27], [1396.9, 0.09],
			], [
				[261.63, 0.09], [261.63, 0.09], [196.0, 0.09], [196.0, 0.09],
				[174.61, 0.09], [174.61, 0.09], [196.0, 0.18], [261.63, 0.09],
				[196.0, 0.09], [261.63, 0.27],
			])
		"p_switch": # quirky staccato time-limited riff (override) (~1.8s loop)
			return _theme(168.0, Wave.SQUARE, 0.25, [
				[440.0, 0.1], [0.0, 0.1], [554.37, 0.1], [0.0, 0.1],
				[659.25, 0.1], [0.0, 0.1], [880.0, 0.2], [659.25, 0.1],
				[554.37, 0.1], [659.25, 0.1], [440.0, 0.3], [0.0, 0.1],
			], [
				[110.0, 0.2], [110.0, 0.2], [146.83, 0.2], [110.0, 0.2],
				[164.81, 0.2], [110.0, 0.2], [220.0, 0.2], [110.0, 0.4],
			])
		"yoshi_bongo": # pure percussion stem: bongo slaps + shake (~1.6s loop)
			return {
				"bpm": 150.0,
				"melody": [], "mel_wave": Wave.SQUARE, "mel_duty": 0.5,
				"bass": [], "bass_wave": Wave.TRIANGLE,
				"bongo_hits": [
					# [start_seconds, kind] -- kind: 0 high slap, 1 low slap, 2 shake
					[0.0, 0], [0.2, 1], [0.3, 0], [0.5, 0], [0.6, 2],
					[0.8, 1], [0.9, 0], [1.1, 0], [1.2, 1], [1.35, 0],
					[1.4, 2], [1.5, 1],
				],
				"loop_seconds": 1.6,
			}
		_:
			return _theme(140.0, Wave.SQUARE, 0.5, [[440.0, 0.2]], [[110.0, 0.4]])

static func _theme(bpm: float, mel_wave: int, mel_duty: float,
		melody: Array, bass: Array) -> Dictionary:
	return {
		"bpm": bpm, "melody": melody, "mel_wave": mel_wave, "mel_duty": mel_duty,
		"bass": bass, "bass_wave": Wave.TRIANGLE, "bongo_hits": [],
	}

# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------

static func _build_theme(theme_id: String) -> AudioStreamWAV:
	var arr := _arrangement(theme_id)
	var hits: Array = arr.get("bongo_hits", []) as Array
	if not hits.is_empty():
		return _to_wav(_render_bongo(hits, float(arr.get("loop_seconds", 1.6))))
	var melody: Array = arr["melody"]
	var bass: Array = arr["bass"]
	var mel_len := _total_duration(melody)
	var bass_len := _total_duration(bass)
	var loop_seconds: float = maxf(maxf(mel_len, bass_len), 1.6)
	var loop_len := int(loop_seconds * SAMPLE_RATE)
	var mixed := PackedFloat32Array()
	mixed.resize(loop_len)
	_render_track_into(melody, 0.0, mixed, arr["mel_wave"] as int, arr["mel_duty"] as float, 0.34)
	_render_track_into(bass, 0.0, mixed, arr["bass_wave"] as int, 0.5, 0.30)
	for i in range(loop_len):
		mixed[i] = clampf(mixed[i], -1.0, 1.0)
	return _to_wav(mixed)

static func _total_duration(notes: Array) -> float:
	var total := 0.0
	for note in notes:
		total += float(note[1])
	return total

## Adds the [freq, dur_seconds] note sequence into the mix buffer starting at
## start_offset seconds. Rests (freq <= 0) advance time silently. Notes that
## would overrun the loop end are truncated for a clean LOOP_FORWARD wrap.
static func _render_track_into(notes: Array, start_offset: float, mix: PackedFloat32Array,
		wave_type: int, duty: float, amp: float) -> void:
	var cursor := start_offset
	for note in notes:
		var f := float(note[0])
		var dur := float(note[1])
		var start := int(cursor * SAMPLE_RATE)
		if start >= mix.size():
			break
		if f > 0.0:
			var end := minf(start + int(dur * SAMPLE_RATE), mix.size())
			var phase := 0.0
			for i in range(start, end):
				phase += f / float(SAMPLE_RATE)
				mix[i] += _osc(wave_type, duty, phase) * _note_env(i - start, end - start) * amp
		cursor += dur

## Chiptune note envelope: 4ms attack, short decay to sustain, quick release.
static func _note_env(idx: int, total: int) -> float:
	var t := float(idx) / float(SAMPLE_RATE)
	if t < 0.004:
		return t / 0.004
	var rel_start := maxf(float(total) / float(SAMPLE_RATE) - 0.02, 0.008)
	var dur := float(total) / float(SAMPLE_RATE)
	if t > rel_start:
		return clampf((dur - t) / maxf(dur - rel_start, 0.001), 0.0, 1.0)
	return 0.85

static func _osc(wave_type: int, duty: float, phase: float) -> float:
	var p := phase - floorf(phase)
	match wave_type:
		Wave.SQUARE:
			return 1.0 if p < 0.5 else -1.0
		Wave.PULSE:
			return 1.0 if p < duty else -1.0
		Wave.TRIANGLE:
			return 4.0 * absf(p - 0.5) - 1.0
		_:
			return 1.0 if p < 0.5 else -1.0

## Bongo percussion stem: pitched membrane slaps (fast downward sine pitch
## drop + exponential decay) plus a short noise "shake" for the open tones.
static func _render_bongo(hits: Array, loop_seconds: float) -> PackedFloat32Array:
	var loop_len := int(loop_seconds * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(loop_len)
	for hit in hits:
		var start := int(float(hit[0]) * SAMPLE_RATE)
		var kind := int(hit[1])
		if start >= loop_len:
			continue
		match kind:
			0: _bongo_slap(out, start, 420.0, 160.0, 0.07, 0.5) # high slap
			1: _bongo_slap(out, start, 220.0, 90.0, 0.09, 0.6) # low bass slap
			2: _bongo_shake(out, start, 0.05, 0.22) # noise shaker
	return out

static func _bongo_slap(buf: PackedFloat32Array, start: int, f0: float, f1: float,
		dur: float, amp: float) -> void:
	var n := int(dur * SAMPLE_RATE)
	for i in range(n):
		var idx := start + i
		if idx >= buf.size():
			break
		var t := float(i) / float(n)
		var freq := lerpf(f0, f1, t)
		var phase := float(i) * freq / float(SAMPLE_RATE)
		var env: float = exp(-t * 18.0) # exponential membrane decay
		buf[idx] += sin(TAU * phase) * env * amp

static func _bongo_shake(buf: PackedFloat32Array, start: int, dur: float, amp: float) -> void:
	var n := int(dur * SAMPLE_RATE)
	var state: int = 0x2F6EED27
	for i in range(n):
		var idx := start + i
		if idx >= buf.size():
			break
		state = (state * 1103515245 + 12345) & 0x7FFFFFFF
		var noise := float(state) / float(0x7FFFFFFF) * 2.0 - 1.0
		var t := float(i) / float(n)
		buf[idx] += noise * (1.0 - t) * amp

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