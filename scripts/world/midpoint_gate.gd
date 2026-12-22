class_name MidpointGate
extends Area2D

## M31 midpoint tape gate — the classic SMW vertical twin-post checkpoint with
## a white tape bar. Per-player: each peer sets their OWN respawn point on
## first contact, and small Mario is bumped to super (tape-grab upgrade).

signal checkpoint_activated(peer_id: int, respawn_pos: Vector2)

@export var stage_id: String = ""

## peer_id -> true (personal checkpoints: every peer activates independently).
var _activated_by_peers: Dictionary = {}

func _ready() -> void:
	collision_layer = 16 # Interactable
	collision_mask = 4   # Player
	monitoring = true
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(24.0, 48.0)
	shape.shape = rect
	add_child(shape)
	_build_visuals()

func _build_visuals() -> void:
	# Retro twin vertical posts (white/cream poles) flanking the tape.
	var post_mat := Color(0.96, 0.94, 0.88)
	var left_post := ColorRect.new()
	left_post.color = post_mat
	left_post.size = Vector2(4.0, 48.0)
	left_post.position = Vector2(-12.0, -48.0)
	add_child(left_post)
	var right_post := ColorRect.new()
	right_post.color = post_mat
	right_post.size = Vector2(4.0, 48.0)
	right_post.position = Vector2(8.0, -48.0)
	add_child(right_post)
	# White tape bar strung across the top between the posts.
	var tape := ColorRect.new()
	tape.color = Color.WHITE
	tape.size = Vector2(24.0, 6.0)
	tape.position = Vector2(-12.0, -48.0)
	add_child(tape)

## Per-player checkpoint: sets respawn_pos and upgrades small -> super
## (classic SMW midpoint tape). Returns false for null/duplicate players.
func activate_for_player(player: Node) -> bool:
	if player == null:
		return false
	var pid: int = int(player.get("peer_id"))
	if _activated_by_peers.has(pid):
		return false
	_activated_by_peers[pid] = true
	player.set("respawn_pos", global_position)
	# Classic SMW: midpoint tape upgrades small Mario to super.
	if str(player.get("power_state")) == "small" and player.has_method("set_power_state"):
		player.call("set_power_state", "super")
	checkpoint_activated.emit(pid, global_position)
	return true