class_name GoalPost
extends Area2D

## M31 goal post — the SMW end-of-stage flagpole with its sliding white tape
## bar. Higher tape grabs award more Bonus Stars (top 10% = 50 stars!).

signal stage_cleared(peer_id: int, stage_id: String, bonus_stars: int, triggered_bonus_game: bool)

const BAR_HEIGHT: float = 128.0
const BAR_SPEED: float = 110.0
const BONUS_GAME_THRESHOLD: int = 100

@export var stage_id: String = "sunlit_plains"

## Current vertical offset of the tape bar (0.0 = bottom, -BAR_HEIGHT = top).
var bar_offset_y: float = 0.0
var _bar_dir: float = -1.0

## peer_id -> true (each peer clears the stage once).
var _cleared_by_peers: Dictionary = {}

var _tape_bar: Node2D = null

func _ready() -> void:
	collision_layer = 16 # Interactable
	collision_mask = 4   # Player
	monitoring = true
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(24.0, 140.0)
	shape.shape = rect
	add_child(shape)
	_build_visuals()

func _build_visuals() -> void:
	# Twin giant goal posts flanking the slide bar.
	var post_mat := Color(0.96, 0.94, 0.88)
	var left_post := ColorRect.new()
	left_post.color = post_mat
	left_post.size = Vector2(6.0, 140.0)
	left_post.position = Vector2(-16.0, -140.0)
	add_child(left_post)
	var right_post := ColorRect.new()
	right_post.color = post_mat
	right_post.size = Vector2(6.0, 140.0)
	right_post.position = Vector2(10.0, -140.0)
	add_child(right_post)
	# Moving white horizontal tape bar (slides up/down the posts).
	_tape_bar = Node2D.new()
	var tape := ColorRect.new()
	tape.color = Color.WHITE
	tape.size = Vector2(32.0, 6.0)
	tape.position = Vector2(-16.0, -3.0)
	_tape_bar.add_child(tape)
	_tape_bar.position = Vector2(0.0, bar_offset_y)
	add_child(_tape_bar)

func _physics_process(delta: float) -> void:
	step_bar(delta)

## Smoothly oscillates the tape bar between 0.0 (bottom) and -BAR_HEIGHT
## (top) at BAR_SPEED px/s, ping-ponging like the SMW slide bar.
func step_bar(delta: float) -> void:
	bar_offset_y += _bar_dir * BAR_SPEED * delta
	if bar_offset_y <= -BAR_HEIGHT:
		bar_offset_y = -BAR_HEIGHT
		_bar_dir = 1.0
	elif bar_offset_y >= 0.0:
		bar_offset_y = 0.0
		_bar_dir = -1.0
	if _tape_bar != null:
		_tape_bar.position.y = bar_offset_y

## Maps the player's grab height (0.0 bottom -> 1.0 top of BAR_HEIGHT) to
## 1..50 Bonus Stars — the top 10% awards the full 50!
func compute_bonus_stars(player_y: float) -> int:
	var ratio: float = clampf((global_position.y - player_y) / BAR_HEIGHT, 0.0, 1.0)
	if ratio >= 0.9:
		return 50 # SMW top-of-pole tape grab!
	return maxi(1, int(round(ratio * 45.0)))

## One-shot per peer: awards bonus stars, banks them into the player's meta
## 'bonus_stars' (triggering + deducting 100 on bonus-game overflow) and
## unlocks the stage's normal exit in world_state. Returns {} if invalid or
## already cleared; else {'stars': int, 'bonus_game': bool}.
func cross_goal(player: Node, world_state: Node = null) -> Dictionary:
	if player == null:
		return {}
	var pid: int = int(player.get("peer_id"))
	if _cleared_by_peers.has(pid):
		return {}
	_cleared_by_peers[pid] = true
	var stars: int = compute_bonus_stars(float((player as Node2D).global_position.y))
	var total: int = int(player.get_meta("bonus_stars", 0)) + stars
	var triggered_bonus_game: bool = false
	if total >= BONUS_GAME_THRESHOLD:
		total -= BONUS_GAME_THRESHOLD
		triggered_bonus_game = true
	player.set_meta("bonus_stars", total)
	if world_state != null and world_state.has_method("unlock_exit"):
		world_state.call("unlock_exit", stage_id, "normal", pid)
	stage_cleared.emit(pid, stage_id, stars, triggered_bonus_game)
	return {"stars": stars, "bonus_game": triggered_bonus_game}