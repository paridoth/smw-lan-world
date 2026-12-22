extends Node

## M73 — AudioManager autoload.
## Area-filtered LAN SFX playback: pooled AudioStreamPlayer channels play
## clean-room synthesized retro SFX (scripts/audio/retro_sfx_synth.gd).
## Players only hear SFX whose area_id matches their current_area_id;
## area_id == '' means global (UI/world-event) SFX that always pass.

const SynthScript := preload("res://scripts/audio/retro_sfx_synth.gd")
const MusicSynthScript := preload("res://scripts/audio/retro_music_synth.gd")
const POOL_SIZE := 8

signal sfx_played(sfx_id: String, area_id: String)
signal music_changed(effective_theme: String, hurry: bool, bongo: bool)

## The area this local player currently occupies ('' = anywhere/global).
var current_area_id: String = ''
var sfx_volume_db: float = -6.0
var muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _next_index: int = 0

# --- M74: adaptive area music state ---------------------------------------

## Music players created in _ready().
var music_player: AudioStreamPlayer
var bongo_player: AudioStreamPlayer

## Currently loaded base area BGM id ('' = none).
var base_theme: String = ''
## Active priority override id ('starman'/'p_switch', '' = none). Overrides
## take priority over base_theme for the effective playback theme.
var active_override: String = ''
## Whether Yoshi's bongo percussion stem is layered over the music.
var yoshi_bongo_active: bool = false
## Hurry-Up mode: raises music playback pitch_scale to 1.25 while true.
var hurry_active: bool = false
var music_volume_db: float = -10.0

func _ready() -> void:
	_ensure_pool()
	_ensure_music_players()

## Creates the music + bongo overlay AudioStreamPlayers (idempotent).
func _ensure_music_players() -> void:
	if music_player == null:
		music_player = AudioStreamPlayer.new()
		music_player.name = "Music"
		add_child(music_player)
	if bongo_player == null:
		bongo_player = AudioStreamPlayer.new()
		bongo_player.name = "BongoOverlay"
		bongo_player.volume_db = music_volume_db - 4.0
		add_child(bongo_player)

## Lazily create the pooled AudioStreamPlayer channels (idempotent).
func _ensure_pool() -> void:
	for i in range(_players.size(), POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFX_%d" % i
		add_child(p)
		_players.append(p)

func set_current_area(area_id: String) -> void:
	current_area_id = area_id

## Returns the cached synthesized stream for sfx_id, or null if unknown.
func get_sfx_stream(sfx_id: String) -> AudioStreamWAV:
	return SynthScript.synthesize(sfx_id)

## Plays sfx_id through the next pooled channel.
## area_id '' = global SFX (always audible). Non-matching areas are filtered
## out (returns false). Returns true when playback actually started.
func play_sfx(sfx_id: String, area_id: String = '') -> bool:
	if muted:
		return false
	if not SynthScript.get_supported_sfx().has(sfx_id):
		return false
	if area_id != '' and area_id != current_area_id:
		return false
	_ensure_pool()
	if _players.is_empty():
		return false
	var player := _players[_next_index]
	_next_index = (_next_index + 1) % _players.size()
	player.stream = SynthScript.synthesize(sfx_id)
	player.volume_db = sfx_volume_db
	player.play()
	sfx_played.emit(sfx_id, area_id)
	return true

# --- M74: adaptive music API -------------------------------------------------

## Returns the cached synthesized looping stream for theme_id (null if unknown).
func get_music_stream(theme_id: String) -> AudioStreamWAV:
	return MusicSynthScript.synthesize_theme(theme_id)

## Starts looped playback of theme_id as the base area BGM. Returns false
## (no state change) when the theme id is unknown.
func play_area_music(theme_id: String) -> bool:
	if not MusicSynthScript.get_supported_themes().has(theme_id):
		return false
	base_theme = theme_id
	_restart_music()
	_emit_music_changed()
	return true

## Pushes a priority override ('starman'/'p_switch') over the base area BGM.
## Takes precedence until clear_music_override() restores base_theme.
func push_music_override(theme_id: String) -> bool:
	if not MusicSynthScript.OVERRIDE_IDS.has(theme_id):
		return false
	active_override = theme_id
	_restart_music()
	_emit_music_changed()
	return true

## Drops the active override so base_theme resumes.
func clear_music_override() -> void:
	if active_override == '':
		return
	active_override = ''
	_restart_music()
	_emit_music_changed()

## Toggles the Yoshi bongo percussion stem layer over the music.
func set_yoshi_bongo(enabled: bool) -> void:
	_ensure_music_players()
	yoshi_bongo_active = enabled
	if enabled and bongo_player != null:
		bongo_player.stream = MusicSynthScript.synthesize_theme("yoshi_bongo")
		bongo_player.pitch_scale = 1.25 if hurry_active else 1.0
		bongo_player.play()
	elif bongo_player != null:
		bongo_player.stop()
	_emit_music_changed()

## Hurry-Up: raises music pitch to 1.25x while active, restoring 1.0 after.
func set_hurry_mode(enabled: bool) -> void:
	_ensure_music_players()
	hurry_active = enabled
	if music_player != null:
		music_player.pitch_scale = 1.25 if enabled else 1.0
	if bongo_player != null:
		bongo_player.pitch_scale = 1.25 if enabled else 1.0
	_emit_music_changed()

## The theme actually being played: active_override wins when non-empty.
func get_effective_theme() -> String:
	return active_override if active_override != '' else base_theme

func _restart_music() -> void:
	_ensure_music_players()
	var theme := get_effective_theme()
	if theme == '' or music_player == null:
		return
	music_player.stream = MusicSynthScript.synthesize_theme(theme)
	music_player.volume_db = music_volume_db
	music_player.pitch_scale = 1.25 if hurry_active else 1.0
	music_player.play()

func _emit_music_changed() -> void:
	music_changed.emit(get_effective_theme(), hurry_active, yoshi_bongo_active)