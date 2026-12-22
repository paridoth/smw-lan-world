extends Node

## M73 — AudioManager autoload.
## Area-filtered LAN SFX playback: pooled AudioStreamPlayer channels play
## clean-room synthesized retro SFX (scripts/audio/retro_sfx_synth.gd).
## Players only hear SFX whose area_id matches their current_area_id;
## area_id == '' means global (UI/world-event) SFX that always pass.

const SynthScript := preload("res://scripts/audio/retro_sfx_synth.gd")
const POOL_SIZE := 8

signal sfx_played(sfx_id: String, area_id: String)

## The area this local player currently occupies ('' = anywhere/global).
var current_area_id: String = ''
var sfx_volume_db: float = -6.0
var muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _next_index: int = 0

func _ready() -> void:
	_ensure_pool()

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