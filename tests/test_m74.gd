extends SceneTree

## M74 — Adaptive Area Music & Special Themes. Verifies:
##   - RetroMusicSynth synthesizes all 14 themes into valid looping
##     AudioStreamWAVs (LOOP_FORWARD, 22050 Hz, FORMAT_16_BITS, non-empty PCM)
##   - AudioManager adaptive state machine: base area BGM, starman/p_switch
##     priority overrides + restore, Yoshi bongo stem toggle, hurry-mode
##     pitch_scale 1.25/1.0, and music_changed emissions on transitions

const SYNTH_PATH := "res://scripts/audio/retro_music_synth.gd"
const AM_PATH := "res://autoload/audio_manager.gd"
const EXPECTED_THEMES: Array[String] = [
	"overworld", "meadow", "cave", "sky", "forest", "castle",
	"ghost", "water", "star", "special", "boss",
	"starman", "p_switch", "yoshi_bongo",
]

var _ran: bool = false
var _frames: int = 0
## Frames of in-flight playback to allow before audio teardown (mirrors m73).
var _settle_frames: int = 25
var _release_pending: bool = false
## Frames to let AudioServer release playback refs after stop/null.
var _post_release_frames: int = 10
var _am: Node = null
var _synth: GDScript = null
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads/players settle before exercising music.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _settle_frames > 0: # let in-flight music/bongo playback flush first
			_settle_frames -= 1
			return false
		if _release_pending:
			_release_pending = false
			_release_audio()
			return false
		if _post_release_frames > 0: # give AudioServer a frame to drop refs
			_post_release_frames -= 1
			return false
		if _ok:
			print("PASS: M74")
			quit(0)
		else:
			_finish_fail()
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var Synth := load(SYNTH_PATH)
	_check(Synth != null, "retro_music_synth.gd loads")

	var supported: Array = Synth.get_supported_themes()
	for id in EXPECTED_THEMES:
		_check(supported.has(id), "get_supported_themes includes '%s'" % id)

	# --- synthesizer produces valid looping 16-bit / 22050 Hz PCM ----------
	for id in EXPECTED_THEMES:
		var wav: AudioStreamWAV = Synth.synthesize_theme(id)
		var tag := "theme:%s" % id
		_check(wav != null, "%s: synthesized stream exists" % tag)
		if wav == null:
			continue
		_check(wav.format == AudioStreamWAV.FORMAT_16_BITS, "%s: FORMAT_16_BITS" % tag)
		_check(wav.mix_rate == 22050, "%s: mix_rate == 22050" % tag)
		_check(not wav.stereo, "%s: mono stream" % tag)
		_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s: LOOP_FORWARD" % tag)
		_check(wav.data.size() > 0, "%s: non-empty PCM data" % tag)
		# cached instance is returned on second call
		_check(Synth.synthesize_theme(id) == wav, "%s: result is cached" % tag)

	# unknown themes return null
	_check(Synth.synthesize_theme("definitely_not_a_theme") == null, "unknown theme returns null")

	# --- AudioManager adaptive music state machine --------------------------
	var am: Node = root.get_node_or_null("AudioManager") as Node
	if am == null:
		var AMScript := load(AM_PATH)
		_check(AMScript != null, "audio_manager.gd loads")
		if AMScript == null:
			_finish_fail()
			return false
		am = AMScript.new()
		root.add_child(am)
	_check(am != null, "AudioManager node available")
	if am == null:
		_finish_fail()
		return false

	var changes: Array[String] = []
	var cb := func(theme: String, hurry: bool, bongo: bool) -> void:
		changes.append("%s|hurry=%d|bongo=%d" % [theme, int(hurry), int(bongo)])
	am.connect("music_changed", cb)

	# players exist in _ready()
	_check(am.music_player != null and am.music_player is AudioStreamPlayer, "music player created")
	_check(am.bongo_player != null and am.bongo_player is AudioStreamPlayer, "bongo player created")

	# base area BGM
	changes.clear()
	_check(bool(am.play_area_music("meadow")), "play_area_music('meadow') returns true")
	_check(am.get_effective_theme() == "meadow", "effective theme == 'meadow' after play_area_music")
	_check(changes == ["meadow|hurry=0|bongo=0"], "music_changed emitted for base theme start")
	var mp: AudioStreamPlayer = am.music_player
	_check(mp.stream != null, "music player holds the meadow stream")

	# starman override takes priority
	changes.clear()
	_check(bool(am.push_music_override("starman")), "push_music_override('starman') returns true")
	_check(am.get_effective_theme() == "starman", "override wins: effective theme == 'starman'")
	_check(changes == ["starman|hurry=0|bongo=0"], "music_changed emitted on override push")

	# p_switch override also allowed
	_check(bool(am.push_music_override("p_switch")), "push_music_override('p_switch') returns true")
	_check(am.get_effective_theme() == "p_switch", "override switch: effective theme == 'p_switch'")

	# unknown / non-override theme rejected
	_check(not bool(am.push_music_override("castle")), "push_music_override rejects area theme 'castle'")

	# clear restores base theme
	changes.clear()
	am.clear_music_override()
	_check(am.get_effective_theme() == "meadow", "clear_music_override restores 'meadow'")
	_check(changes == ["meadow|hurry=0|bongo=0"], "music_changed emitted on override restore")

	# unknown base theme rejected without state change
	_check(not bool(am.play_area_music("nope_theme")), "play_area_music rejects unknown theme")
	_check(am.get_effective_theme() == "meadow", "base theme unchanged after rejected play_area_music")

	# Yoshi bongo layer toggle
	changes.clear()
	am.set_yoshi_bongo(true)
	_check(am.yoshi_bongo_active, "bongo layer active after set_yoshi_bongo(true)")
	var bp: AudioStreamPlayer = am.bongo_player
	_check(bp.stream != null, "bongo player holds yoshi_bongo stream")
	_check(changes == ["meadow|hurry=0|bongo=1"], "music_changed emitted with bongo=true")
	am.set_yoshi_bongo(false)
	_check(not am.yoshi_bongo_active, "bongo layer inactive after set_yoshi_bongo(false)")
	_check(changes.size() == 2 and changes[1] == "meadow|hurry=0|bongo=0", "music_changed emitted with bongo=false")

	# Hurry-Up pitch scaling
	changes.clear()
	am.set_hurry_mode(true)
	_check(am.hurry_active, "hurry_active after set_hurry_mode(true)")
	_check(absf(mp.pitch_scale - 1.25) < 0.001, "music pitch_scale == 1.25 in hurry mode")
	_check(changes.size() == 1 and changes[0] == "meadow|hurry=1|bongo=0", "music_changed emitted with hurry=true")
	am.set_hurry_mode(false)
	_check(not am.hurry_active, "hurry_active cleared after set_hurry_mode(false)")
	_check(absf(mp.pitch_scale - 1.0) < 0.001, "music pitch_scale restored to 1.0")

	# hurry + override interplay: pitch applies to the effective stream
	am.set_hurry_mode(true)
	am.push_music_override("starman")
	_check(absf(mp.pitch_scale - 1.25) < 0.001, "override under hurry keeps pitch at 1.25")
	_check(am.get_effective_theme() == "starman", "override still effective during hurry")

	if not _ok:
		_finish_fail()
		return false
	_synth = Synth
	_am = am
	_release_pending = true # release audio, then quit on the next frame
	return false

func _finish_fail() -> void:
	_release_audio()
	push_error("M74 FAILED")
	quit(1)

## Stops all AudioStreamPlayer children of AudioManager and releases cached
## synthesized streams so nothing lingers in the ObjectDB at exit.
func _release_audio() -> void:
	if _am != null:
		for child in _am.get_children():
			if child is AudioStreamPlayer:
				(child as AudioStreamPlayer).stop()
				(child as AudioStreamPlayer).stream = null
	if _synth != null:
		_synth._cache.clear()

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("  [M74] " + msg)
	_ok = _ok and cond