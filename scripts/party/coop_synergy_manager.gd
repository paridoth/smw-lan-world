extends Node
class_name CoopSynergyManager

## M77 — Beyond-SMW Co-op Synergies for chaotic 4+ player LAN parties.
## Host-authoritative, deterministic synergy hub:
##   - 3-Player Totem Stack (base -> middle -> top)
##   - Mid-Air Partner Throw Boost (launch a stacked rider)
##   - Dual-Stomp Shockwave (simultaneous ground pounds stun nearby enemies)

# --- Totem Stack constants --------------------------------------------
const MAX_STACK_HEIGHT: int = 3          # base + middle + top
const STACK_OFFSET_Y: float = -26.0      # vertical gap between stacked players

# --- Mid-Air Partner Throw Boost constants -----------------------------
const THROW_BOOST_VELOCITY: Vector2 = Vector2(280.0, -390.0)
const THROW_BOOST_TAG_SEC: float = 0.5   # brief "throw_boosted" tag duration

# --- Dual-Stomp Shockwave constants ------------------------------------
const DUAL_STOMP_WINDOW_SEC: float = 0.25
const DUAL_STOMP_MAX_DIST: float = 140.0
const SHOCKWAVE_RADIUS: float = 180.0
const GROUND_POUND_MEMORY_SEC: float = 1.0  # prune stale pound records

signal totem_stack_changed(base_id: int, stack_ids: Array)
signal partner_thrown(thrower_id: int, rider_id: int, launch_vel: Vector2)
signal dual_stomp_shockwave(center: Vector2, radius: float, peer_ids: Array, hit_count: int)

## rider_id -> carrier_id (each player supports at most one rider).
var _carrier_of: Dictionary = {}
## carrier_id -> Array[int] of riders currently riding on that carrier.
var _riders_of: Dictionary = {}
## Recent ground-pound records: [{ peer_id, pos, time }, ...].
var _pound_log: Array = []


# ==========================================================================
# Totem Stack
# ==========================================================================

## Total players in the stack measured from the base up to `player_id`
## (1 when `player_id` stands on their own).
func _stack_depth_up_to(player_id: int) -> int:
	var depth: int = 1
	var cur: int = player_id
	while _carrier_of.has(cur):
		cur = int(_carrier_of[cur])
		depth += 1
	return depth


## Rider `rider_id` climbs onto `carrier_id`'s shoulders. Validates no cycles,
## that the carrier is not already carrying someone, and total stack height
## stays within MAX_STACK_HEIGHT (base -> middle -> top).
func try_stack_player(rider_id: int, carrier_id: int) -> bool:
	if rider_id == carrier_id:
		return false
	# Carrier must be free to carry (each player supports at most one rider).
	var riders: Array = _riders_of.get(carrier_id, [])
	if not riders.is_empty():
		return false
	# No cycles: walk the carrier's chain up; if we reach the rider, the
	# stack would loop back onto itself.
	var cur: int = carrier_id
	while _carrier_of.has(cur):
		cur = int(_carrier_of[cur])
		if cur == rider_id:
			return false
	# Height check: rider adds one more player on top of the carrier's chain.
	if _stack_depth_up_to(carrier_id) + 1 > MAX_STACK_HEIGHT:
		return false

	_carrier_of[rider_id] = carrier_id
	if not _riders_of.has(carrier_id):
		_riders_of[carrier_id] = []
	(_riders_of[carrier_id] as Array).append(rider_id)

	var stack_ids: Array[int] = _build_stack_from_rider(rider_id)
	totem_stack_changed.emit(int(stack_ids[0]), stack_ids)
	return true


## Ordered [base, ..., top] chain of riders rooted at `base_id` (empty when
## the base carries nobody).
func get_stack_from_base(base_id: int) -> Array[int]:
	var stack: Array[int] = []
	if not _riders_of.has(base_id):
		return stack
	stack.append(base_id)
	var frontier: Array = (_riders_of[base_id] as Array).duplicate()
	while not frontier.is_empty():
		var rider: int = int(frontier.pop_back())
		stack.append(rider)
		if _riders_of.has(rider):
			for sub in (_riders_of[rider] as Array):
				frontier.append(sub)
	return stack


## Carrier of `rider_id`, or -1 when the rider stands free.
func get_carrier_of(rider_id: int) -> int:
	return int(_carrier_of.get(rider_id, -1))


## Detach a rider from their carrier, cleanly cascading to every rider above
## them (each cascade level is detached in turn). True if anyone detached.
func detach_rider(rider_id: int) -> bool:
	if not _carrier_of.has(rider_id):
		return false
	var carrier: int = int(_carrier_of[rider_id])
	# Detach everyone riding on this rider first (they cascade down).
	if _riders_of.has(rider_id):
		for sub in (_riders_of[rider_id] as Array).duplicate():
			detach_rider(int(sub))
	_carrier_of.erase(rider_id)
	var riders: Array = _riders_of.get(carrier, [])
	riders.erase(rider_id)
	if riders.is_empty():
		_riders_of.erase(carrier)
	return true


## Snap every stacked rider directly above their carrier in STACK_OFFSET_Y
## increments. Processed base-first so cascading positions settle in one pass.
func sync_stack_positions(players_by_id: Dictionary) -> void:
	var riders: Array = _carrier_of.keys()
	# Sort by depth so carriers are positioned before their riders.
	riders.sort_custom(func(a, b): return _stack_depth_up_to(int(a)) < _stack_depth_up_to(int(b)))
	for rider_key in riders:
		var rider_id: int = int(rider_key)
		if not _carrier_of.has(rider_id):
			continue
		var carrier_node: Node2D = players_by_id.get(int(_carrier_of[rider_id]), null)
		var rider_node: Node2D = players_by_id.get(rider_id, null)
		if carrier_node == null or rider_node == null:
			continue
		rider_node.global_position = carrier_node.global_position + Vector2(0.0, STACK_OFFSET_Y)


# ==========================================================================
# Mid-Air Partner Throw Boost
# ==========================================================================

## Detach `rider_id` (typically the totem's top player) and launch them with
## THROW_BOOST_VELOCITY mirrored by `facing_dir`. Returns the applied launch
## velocity.
func perform_partner_throw(thrower_id: int, rider_id: int, facing_dir: float, players_by_id: Dictionary) -> Vector2:
	var dir_sign: float = 1.0 if facing_dir >= 0.0 else -1.0
	var launch_vel: Vector2 = Vector2(dir_sign * abs(THROW_BOOST_VELOCITY.x), THROW_BOOST_VELOCITY.y)

	detach_rider(rider_id)

	var rider_node: CharacterBody2D = players_by_id.get(rider_id, null) as CharacterBody2D
	if rider_node != null:
		rider_node.velocity.x = launch_vel.x
		rider_node.velocity.y = min(rider_node.velocity.y, launch_vel.y)
		rider_node.set_meta("throw_boosted", true)
		rider_node.set_meta("throw_boost_until_sec", Time.get_ticks_msec() / 1000.0 + THROW_BOOST_TAG_SEC)

	partner_thrown.emit(thrower_id, rider_id, launch_vel)
	return launch_vel


# ==========================================================================
# Dual-Stomp Shockwave
# ==========================================================================

## Records a ground pound; when a DIFFERENT peer pounds within
## DUAL_STOMP_WINDOW_SEC and DUAL_STOMP_MAX_DIST, a shockwave erupts at the
## midpoint, stunning enemies inside SHOCKWAVE_RADIUS.
func register_ground_pound(peer_id: int, world_pos: Vector2, timestamp_sec: float, enemies: Array = []) -> Dictionary:
	# Prune stale records first so late stomps never chain onto old ones.
	_pound_log = _pound_log.filter(func(entry): return abs(timestamp_sec - float(entry.time)) <= GROUND_POUND_MEMORY_SEC)

	var partner: Dictionary = {}
	for entry in _pound_log:
		if int(entry.peer_id) == peer_id:
			continue
		if abs(timestamp_sec - float(entry.time)) > DUAL_STOMP_WINDOW_SEC:
			continue
		if Vector2(float(entry.pos.x), float(entry.pos.y)).distance_to(world_pos) > DUAL_STOMP_MAX_DIST:
			continue
		partner = entry
		break

	_pound_log.append({"peer_id": peer_id, "pos": world_pos, "time": timestamp_sec})

	if partner.is_empty():
		return {"triggered": false}

	var partner_id: int = int(partner.peer_id)
	var partner_pos: Vector2 = Vector2(float(partner.pos.x), float(partner.pos.y))
	var center: Vector2 = world_pos.lerp(partner_pos, 0.5)
	_pound_log.clear()  # one shockwave per simultaneous pair

	var hit_count: int = 0
	for enemy in enemies:
		var node := enemy as Node2D
		if node == null:
			continue
		if node.global_position.distance_to(center) > SHOCKWAVE_RADIUS:
			continue
		if node.has_method("take_stomp"):
			node.call("take_stomp")
		else:
			node.set_meta("shockwave_stunned", true)
		hit_count += 1

	var peer_ids: Array[int] = [peer_id, partner_id]
	dual_stomp_shockwave.emit(center, SHOCKWAVE_RADIUS, peer_ids, hit_count)
	return {"triggered": true, "center": center, "hit_count": hit_count, "peer_ids": peer_ids}


# ==========================================================================
# Helpers / lifecycle
# ==========================================================================

func _build_stack_from_rider(rider_id: int) -> Array[int]:
	var stack: Array[int] = []
	var cur: int = rider_id
	while true:
		stack.push_front(cur)
		if not _carrier_of.has(cur):
			break
		cur = int(_carrier_of[cur])
	return stack


func reset_synergies() -> void:
	_carrier_of.clear()
	_riders_of.clear()
	_pound_log.clear()