extends SceneTree

## M73 — Retro SFX Synthesizer & Area-Filtered AudioManager. Verifies:
##   - RetroSfxSynth synthesizes all 14 SMW gameplay SFX ids into valid
##     AudioStreamWAV instances (FORMAT_16_BITS, 22050 Hz, non-empty PCM)
##   - AudioManager area filtering: own-area SFX play + emit sfx_played,
##     foreign-area SFX are filtered out, global ('') SFX always pass,
##     and muting blocks playback

const SYNTH_PATH := "res://scripts/audio/retro_sfx_synth.gd"
const AM_PATH := "res://autoload/audio_manager.gd"
const EXPECTED_SFX: Array[String] = [
	"jump", "spin_jump", "coin", "dragon_coin", "stomp", "kick",
	"powerup", "powerdown", "fireball", "cape_whoosh", "yoshi_tongue",
	"switch_press", "pipe_warp", "goal_fanfare",
]

var _ran: bool = false
var _frames: int = 0
var _exit_delay: int = 25 # ~0.4s so played SFX flush naturally at exit
var _finished: bool = false
var _am: Node = null
var _synth: GDScript = null
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before exercising audio.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _exit_delay > 0: # let audio playback flush before teardown/quit
			_exit_delay -= 1
			return false
		if not _finished:
			_finished = true
			return _finish(_synth)
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var Synth := load(SYNTH_PATH)
	_check(Synth != null, "retro_sfx_synth.gd loads")

	var supported: Array = Synth.get_supported_sfx()
	for id in EXPECTED_SFX:
		_check(supported.has(id), "get_supported_sfx includes '%s'" % id)

	# --- synthesizer produces valid 16-bit / 22050 Hz PCM ------------------
	for id in EXPECTED_SFX:
		var wav: AudioStreamWAV = Synth.synthesize(id)
		var tag := "sfx:%s" % id
		_check(wav != null, "%s: synthesized stream exists" % tag)
		if wav == null:
			continue
		_check(wav.format == AudioStreamWAV.FORMAT_16_BITS, "%s: FORMAT_16_BITS" % tag)
		_check(wav.mix_rate == 22050, "%s: mix_rate == 22050" % tag)
		_check(not wav.stereo, "%s: mono stream" % tag)
		_check(wav.data.size() > 0, "%s: non-empty PCM data" % tag)
		# cached instance is returned on second call
		_check(Synth.synthesize(id) == wav, "%s: result is cached" % tag)

	# --- AudioManager: autoload if present, otherwise instantiate ----------
	var am: Node = root.get_node_or_null("AudioManager") as Node
	if am == null:
		var AMScript := load(AM_PATH)
		_check(AMScript != null, "audio_manager.gd loads")
		if AMScript == null:
			return _finish()
		am = AMScript.new()
		root.add_child(am)
	_check(am != null, "AudioManager node available")
	if am == null:
		return _finish()

	var played: Array[String] = []
	var cb := func(sfx_id: String, area_id: String) -> void:
		played.append("%s@%s" % [sfx_id, area_id])
	am.connect("sfx_played", cb)

	am.set_current_area("w1_1_meadow_1")
	_check(am.current_area_id == "w1_1_meadow_1", "set_current_area updates current_area_id")

	# own-area SFX plays and emits sfx_played
	played.clear()
	_check(bool(am.play_sfx("coin", "w1_1_meadow_1")), "own-area play_sfx('coin','w1_1_meadow_1') returns true")
	_check(played == ["coin@w1_1_meadow_1"], "sfx_played emitted for own-area SFX")

	# foreign-area SFX is filtered out
	played.clear()
	_check(not bool(am.play_sfx("coin", "w2_1_donut_1")), "foreign-area play_sfx('coin','w2_1_donut_1') returns false (filtered)")
	_check(played.is_empty(), "no sfx_played emitted for filtered foreign area")

	# global SFX (area_id == '') always passes
	played.clear()
	_check(bool(am.play_sfx("switch_press", "")), "global play_sfx('switch_press','') returns true")
	_check(played == ["switch_press@"], "sfx_played emitted for global SFX")

	# muting blocks playback
	am.muted = true
	_check(not bool(am.play_sfx("coin", "w1_1_meadow_1")), "muted play_sfx returns false")
	played.clear()
	_check(played.is_empty(), "no sfx_played while muted")
	am.muted = false

	# unknown sfx_id filtered out
	_check(not bool(am.play_sfx("definitely_not_an_sfx", "")), "unknown sfx_id returns false")

	# get_sfx_stream returns the synthesized wav
	var stream := am.get_sfx_stream("coin") as AudioStreamWAV
	_check(stream != null and stream.data.size() > 0, "get_sfx_stream('coin') returns valid WAV")

	# pooled channels exist
	_check(am.get_child_count() >= 1, "AudioManager has child channels")

	for child in am.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stream = null # releases playback refs
	_synth = Synth
	_am = am
	return false

func _finish(synth: GDScript = null) -> bool:
	if _am != null:
		for child in _am.get_children():
			if child is AudioStreamPlayer:
				(child as AudioStreamPlayer).stream = null # release playback refs
	if synth == null:
		synth = _synth
	if synth != null:
		synth._cache.clear() # release cached RefCounted streams before quit
	if _ok:
		print("PASS: M73")
		quit(0)
	else:
		push_error("M73 FAILED")
		quit(1)
	return true

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("  [M73] " + msg)
	_ok = _ok and cond