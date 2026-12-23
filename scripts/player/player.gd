extends CharacterBody2D
class_name Player

const PlayerSpriteBuilder := preload("res://scripts/art/player_sprite_builder.gd")

## M06/M07 — Faithful SMW core player physics, area-clamped camera,
## 30Hz multiplayer state sync with smooth interpolation, and party-rule interactions.
## Node origin sits at the player's FEET (collision shape offset by half height),
## which keeps warp spawns, ground snapping, and camera math in tile coordinates.

# --- SMW Central documented physics constants (60Hz, 16x16 px scale) ---
const WALK_MAX_SPEED: float = 75.0
const RUN_MAX_SPEED: float = 135.0
const PSPEED_MAX_SPEED: float = 180.0
const ACCEL_GROUND: float = 337.5
const ACCEL_AIR: float = 337.5
const DECEL_GROUND: float = 225.0
const SKID_DECEL: float = 1125.0
const PMETER_CHARGE_RATE: float = 0.54   # ~1.85s to full P-Meter at run speed
const PMETER_DECAY_RATE: float = 0.35
const GRAVITY_HOLD: float = 675.0        # while holding jump & rising (velocity.y < 0)
const GRAVITY_NORMAL: float = 1350.0     # falling or jump released early
const MAX_FALL_SPEED: float = 270.0
const JUMP_VEL_BASE: float = -270.0      # scales up to -315.0 with horizontal speed / P-Meter
const JUMP_VEL_PSPEED: float = -315.0
const SPIN_JUMP_VEL_BASE: float = -255.0
const SPIN_JUMP_VEL_PSPEED: float = -290.0
const COYOTE_TIME: float = 0.10
const JUMP_BUFFER_TIME: float = 0.12

# --- M11: slope slide & uphill movement constants ---
const SLIDE_ACCEL: float = 420.0
const SLIDE_MAX_SPEED: float = 210.0
const SLIDE_FRICTION: float = 240.0
const UPHILL_SPEED_MULT: float = 0.85
const SLOPE_MIN_ANGLE_RAD: float = deg_to_rad(10.0)

# --- M13: water / swim physics constants (SMW swimming feel) ---
const SWIM_GRAVITY: float = 180.0        # gentle sinking acceleration
const SWIM_MAX_FALL: float = 90.0        # terminal sink speed underwater
const SWIM_STROKE_VEL: float = -135.0    # jump/spin kick while submerged
const SWIM_MAX_SPEED_X: float = 65.0     # horizontal swim cap (free)
const SWIM_CARRY_SPEED_X: float = 110.0  # horizontal cap while carrying a peer overhead
const WATER_SURFACE_JUMP_VEL: float = -245.0  # leap out of the water (up + jump at surface)

# --- M14: climbable vine / wire-fence constants ---
const CLIMB_SPEED: float = 72.0

# --- M09: fast respawn, no game over ---
const RESPAWN_DELAY: float = 1.5
const RESPAWN_INVULN: float = 1.5
var is_dead: bool = false
var respawn_timer: float = 0.0
var invuln_timer: float = 0.0
var respawn_pos: Vector2 = Vector2.ZERO
var _area_bounds: Rect2 = Rect2()

signal player_defeated(peer_id: int)
signal player_respawned(peer_id: int, pos: Vector2)

# --- Player state (network-syncable in M07) ---
var peer_id: int = 1
var player_name: String = "Player"
var player_color: Color = Color("#e73b2f")
var current_area_id: String = "hub_meadow"
var is_local_player: bool = true
var facing: int = 1                     # 1 right, -1 left
var p_meter: float = 0.0                # 0.0 .. 1.0
var is_spinning: bool = false
var is_skidding: bool = false
var is_crouching: bool = false
var is_sliding: bool = false
var anim_state: String = "idle"         # idle, walk, run, skid, jump, fall, spin, crouch, slide, swim

# --- M13: water state (driven by WaterVolume body signals) ---
var is_in_water: bool = false
var _water_surface_y: float = 0.0
var _water_count: int = 0

# --- M14: climbable state (driven by ClimbableZone body signals) ---
var is_climbing: bool = false
var climb_zone_type: String = ""
var fence_side: int = 1
var _climb_overlap_count: int = 0

# --- M07: multiplayer sync + party-rule state ---
const SYNC_INTERVAL: float = 1.0 / 30.0
var _sync_accum: float = 0.0
var _remote_target_pos: Vector2 = Vector2.ZERO
var _has_remote_target: bool = false
var carried_peer_id: int = 0            # peer currently held overhead (0 = none)
var carried_by_peer_id: int = 0         # peer holding this player overhead (0 = free)

# --- M15: unified carry system for portable items ---
var carried_item: Node = null           # Carryable node currently held (null = hands empty)

# --- M17: surface modifier zones (ice / conveyor / wind) ---
var _modifier_zones: Array = []

signal head_bounced(target_peer_id: int)
signal grabbed_player(target_peer_id: int)
signal threw_player(target_peer_id: int, throw_velocity: Vector2)

# --- M18: co-op bubble respawn & partner assist ---
const BUBBLE_FLOAT_SPEED: float = 110.0
const BUBBLE_POP_RADIUS: float = 24.0
const BUBBLE_MAX_DURATION: float = 8.0   # auto-pops if partner is too far / times out

var is_in_bubble: bool = false
var _bubble_timer: float = 0.0
var _bubble_visual: ColorRect = null

signal entered_bubble(peer_id: int)
signal popped_bubble(peer_id: int, popped_by_peer_id: int)

# --- M19: power-up state machine & hitbox scaling ---
const POWER_SMALL: String = "small"
const POWER_SUPER: String = "super"
const POWER_FIRE: String = "fire"
const POWER_CAPE: String = "cape"
const HITBOX_SMALL: Vector2 = Vector2(12.0, 14.0)
const HITBOX_TALL: Vector2 = Vector2(12.0, 26.0)
const HITBOX_CROUCH: Vector2 = Vector2(12.0, 14.0)
const DAMAGE_INVULN: float = 1.6

var power_state: String = POWER_SMALL
signal power_state_changed(peer_id: int, old_state: String, new_state: String)

# --- M20: reserve item box (classic SMW held-item inventory) ---
var reserve_item: String = ""  # '', 'mushroom', 'fire_flower', 'cape_feather'
signal reserve_item_changed(peer_id: int, item_id: String)
signal reserve_item_dropped(peer_id: int, item_id: String, drop_pos: Vector2)

# --- M21: Starman invincibility & fireball barrage ---
const STARMAN_DURATION: float = 10.0
const STARMAN_SPEED_MULT: float = 1.25
const MAX_ACTIVE_FIREBALLS: int = 2

var starman_timer: float = 0.0
var is_starman: bool = false
var _active_fireballs: Array = []

signal starman_changed(peer_id: int, active: bool)

# --- M22: Cape Feather spin attack & flight physics ---
const CAPE_SPIN_DURATION: float = 0.22
const CAPE_SPIN_COOLDOWN: float = 0.28
const CAPE_SPIN_RANGE_X: float = 28.0
const CAPE_FLOAT_MAX_FALL: float = 85.0
const CAPE_ASCEND_DURATION: float = 0.70
const CAPE_ASCEND_VEL_Y: float = -210.0
const CAPE_GLIDE_SPEED_X: float = 165.0
const CAPE_DIVE_GRAVITY: float = 780.0
const CAPE_GLIDE_GRAVITY: float = 260.0
const CAPE_PULLUP_VEL_Y: float = -215.0
const CAPE_QUAKE_LAND_SPEED: float = 200.0

var is_cape_flying: bool = false
var cape_phase: String = "none"       # 'none', 'ascend', 'glide', 'dive'
var cape_ascend_timer: float = 0.0
var cape_dive_energy: float = 0.0      # 0.0 .. 1.0 built during dive, spent on pull-up
var cape_spin_timer: float = 0.0
var _cape_spin_cooldown: float = 0.0

signal cape_spin_used(peer_id: int)
signal cape_dive_quake(peer_id: int, land_pos: Vector2)

# --- M23: Yoshi mount hook ---
var mounted_yoshi: Node = null # YoshiMount node currently being ridden (null = on foot)

# --- M26: power-up & mount network sync ---
var remote_yoshi_color: String = "" # Yoshi tint mirrored from this peer's mount (remote peers)

# --- Internal timers / visual handles ---
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _visual_root: Node2D = null
var _body_visual: ColorRect = null
var _cap_visual: ColorRect = null
var _fire_trim: ColorRect = null
var _cape_strip: ColorRect = null
var _eye_visual: ColorRect = null
var _nameplate: Label = null
# Playable Integration Pass: clean-room animated sprite rig (M71 builder).
var _sprite: AnimatedSprite2D = null
var _sprite_form: String = ""
var _sprite_palette: int = -1

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	_ensure_input_actions()

	collision_layer = 4   # Layer 3 (bit 2^2): Player
	collision_mask = 1 | 2  # World + OneWay
	floor_max_angle = deg_to_rad(50.0)  # walk up 45° slopes without sliding off
	floor_snap_length = 8.0             # hug downhill slope surfaces smoothly

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	shape.shape = RectangleShape2D.new()
	add_child(shape)
	_refresh_hitbox()  # origin at the feet: sized & offset per active power state

	_build_visuals()
	_refresh_visuals()
	_build_camera()
	_refresh_visual_state(1.0 / 60.0)

func _physics_process(delta: float) -> void:
	if is_local_player:
		_sync_accum += delta
		var peer := multiplayer.multiplayer_peer
		if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			if _sync_accum >= SYNC_INTERVAL:
				_sync_accum = 0.0
				_rpc_sync_state.rpc(global_position, velocity, facing, anim_state, is_spinning, current_area_id, p_meter)
	else:
		if _has_remote_target:
			global_position = global_position.lerp(_remote_target_pos, clampf(delta * 18.0, 0.0, 1.0))
			_refresh_visual_state(delta)
		return
	var input := {
		"move_x": Input.get_axis("move_left", "move_right"),
		"run": Input.is_action_pressed("run"),
		"jump_pressed": Input.is_action_just_pressed("jump"),
		"jump_held": Input.is_action_pressed("jump"),
		"spin_pressed": Input.is_action_just_pressed("spin_jump"),
		"up": Input.is_action_pressed("move_up"),
		"down": Input.is_action_pressed("move_down"),
		"interact_pressed": Input.is_action_just_pressed("interact")
	}
	# M20: manual reserve-item drop (classic SMW use-item key).
	if Input.is_action_just_pressed("reserve_drop"):
		drop_reserve_item()
	simulate_step(delta, input)

# ------------------------------------------------------------------ public API

## Applies party config for this player slot. Safe to call before or after tree entry.
func configure(p_peer_id: int, p_name: String, p_color: Color, p_local: bool, area_id: String = "hub_meadow") -> void:
	peer_id = p_peer_id
	player_name = p_name
	player_color = p_color
	is_local_player = p_local
	current_area_id = area_id

	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.enabled = is_local_player
		if is_local_player and camera.is_inside_tree():
			camera.make_current()  # viewport ALWAYS follows the local player
	_rebuild_player_sprite()
	if _nameplate != null:
		_nameplate.text = player_name
	if _body_visual != null:
		_body_visual.color = player_color

## M23: mount/dismount callback from YoshiMount (null = dismounted).
func set_mounted_yoshi(yoshi: Node) -> void:
	mounted_yoshi = yoshi

## Clamps this player's camera strictly to the destination area's world bounds.
func apply_area_camera_limits(area_bounds: Rect2) -> void:
	_area_bounds = area_bounds
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	camera.limit_left = int(area_bounds.position.x)
	camera.limit_top = int(area_bounds.position.y)
	camera.limit_right = int(area_bounds.end.x)
	camera.limit_bottom = int(area_bounds.end.y)

## Moves this player into another area slot (warp arrival): resets motion and re-clamps the camera.
func teleport_to_area(area_id: String, world_pos: Vector2, area_bounds: Rect2) -> void:
	current_area_id = area_id
	respawn_pos = world_pos
	velocity = Vector2.ZERO
	is_spinning = false
	is_skidding = false
	is_sliding = false
	_water_count = 0
	is_in_water = false
	_climb_overlap_count = 0
	is_climbing = false
	fence_side = 1
	_modifier_zones.clear()
	is_in_bubble = false
	is_cape_flying = false # M22: warps cancel any in-progress cape flight
	cape_phase = "none"
	cape_dive_energy = 0.0
	# NOTE: power_state intentionally survives warps (only defeat-respawn resets it).
	if _bubble_visual != null:
		_bubble_visual.visible = false
	release_carried_item(true) # gentle drop before warping
	global_position = world_pos
	apply_area_camera_limits(area_bounds)
	var camera := get_node_or_null("Camera2D") as Camera2D
	if is_local_player and camera != null:
		camera.enabled = true
		if camera.is_inside_tree():
			camera.make_current()

## Reference-counted water membership: entering sets swim state (and stashes the
## surface height for surface-escape jumps); leaving after the last volume clears.
# ------------------------------------------- M17 surface modifier zones

## Registers an active SurfaceModifierZone-like node (idempotent).
func add_modifier_zone(zone: Node) -> void:
	if zone != null and not _modifier_zones.has(zone):
		_modifier_zones.append(zone)

## Unregisters a surface modifier zone (idempotent).
func remove_modifier_zone(zone: Node) -> void:
	_modifier_zones.erase(zone)

## Multiplier applied to ground accel / decel / skid while overlapping 'ice'
## zones (returns the smallest friction_scale, or 1.0 off-ice).
func get_surface_friction_scale() -> float:
	var best := 1.0
	for zone in _modifier_zones:
		if zone.get("modifier_type") == "ice":
			best = minf(best, float(zone.get("friction_scale")))
	return best

## Conveyor belt carry speed (px/s) while grounded; sums all active 'conveyor'
## zones. Returns 0.0 when airborne or off-belt.
func get_conveyor_velocity_x() -> float:
	if not is_on_floor():
		return 0.0
	var total := 0.0
	for zone in _modifier_zones:
		if zone.get("modifier_type") == "conveyor":
			total += float(zone.get("force_x"))
	return total

## Summed horizontal wind acceleration (px/s^2) from active 'wind' zones.
func get_wind_accel_x() -> float:
	var total := 0.0
	for zone in _modifier_zones:
		if zone.get("modifier_type") == "wind" and bool(zone.get("wind_active")):
			total += float(zone.get("force_x"))
	return total

## Reference-counted climbable membership (vines / fences). Entering arms the
## climb state; leaving after the last zone clears it.
func set_climbable_overlap(overlapping: bool, zone_type: String = "vine") -> void:
	if overlapping:
		_climb_overlap_count += 1
		climb_zone_type = zone_type
	else:
		_climb_overlap_count = maxi(0, _climb_overlap_count - 1)
		if _climb_overlap_count == 0:
			is_climbing = false
			climb_zone_type = ""

func set_in_water(in_water: bool, surface_y: float = 0.0) -> void:
	if in_water:
		_water_count += 1
		if not is_in_water:
			_water_surface_y = surface_y
		is_in_water = true
		is_spinning = false
		is_sliding = false
	else:
		_water_count = maxi(0, _water_count - 1)
		if _water_count == 0:
			is_in_water = false
			_water_surface_y = 0.0

## Deterministic fixed-step simulation. `input` keys: move_x, run, jump_pressed,
## jump_held, spin_pressed, up, down, interact_pressed. Used by _physics_process,
## tests, and (in M07) remote-peer replay.
func simulate_step(delta: float, input: Dictionary) -> void:
	step_respawn(delta)
	# M21: Starman invincibility timer.
	if is_starman:
		starman_timer -= delta
		if starman_timer <= 0.0:
			is_starman = false
			starman_changed.emit(peer_id, false)
	if is_dead:
		return

	var move_x := clampf(float(input.get("move_x", 0.0)), -1.0, 1.0)
	var run_held := bool(input.get("run", false))
	var jump_pressed := bool(input.get("jump_pressed", false))
	var jump_held := bool(input.get("jump_held", false))
	var spin_pressed := bool(input.get("spin_pressed", false))
	var down_held := bool(input.get("down", false))

	# --- M22: cape spin attack timers ---
	cape_spin_timer = maxf(0.0, cape_spin_timer - delta)
	_cape_spin_cooldown = maxf(0.0, _cape_spin_cooldown - delta)

	# --- M22: cape flight pass (airborne; bypasses land physics entirely) ---
	if is_cape_flying and not is_on_floor():
		velocity.x = float(facing) * CAPE_GLIDE_SPEED_X
		if cape_phase == "ascend":
			if jump_held and cape_ascend_timer > 0.0:
				velocity.y = CAPE_ASCEND_VEL_Y
				cape_ascend_timer -= delta
			else:
				cape_phase = "glide"
		elif cape_phase == "dive" or cape_phase == "glide":
			if move_x != 0.0 and signf(move_x) == float(facing):
				# Forward input pitches into a dive-bomb, banking pull-up energy.
				cape_phase = "dive"
				velocity.y = minf(velocity.y + CAPE_DIVE_GRAVITY * delta, MAX_FALL_SPEED)
				cape_dive_energy = minf(1.0, cape_dive_energy + delta * 1.4)
			elif move_x != 0.0 and signf(move_x) == -float(facing) and cape_dive_energy >= 0.25:
				# Backward input spends dive energy in an upward pull-up arc.
				cape_phase = "glide"
				velocity.y = CAPE_PULLUP_VEL_Y * clampf(cape_dive_energy, 0.5, 1.0)
				cape_dive_energy = 0.0
			else:
				# Neutral glide: soft gravity + slow-fall cap.
				cape_phase = "glide"
				velocity.y = minf(velocity.y + CAPE_GLIDE_GRAVITY * delta, CAPE_FLOAT_MAX_FALL)
		var pre_land_vy := velocity.y
		move_and_slide()
		if is_on_floor():
			if pre_land_vy >= CAPE_QUAKE_LAND_SPEED:
				cape_dive_quake.emit(peer_id, global_position)
			is_cape_flying = false
			cape_phase = "none"
			cape_dive_energy = 0.0
		anim_state = "cape_fly" if is_cape_flying else "idle"
		_refresh_visual_state(delta)
		if _area_bounds.size.y > 0.0 and global_position.y > _area_bounds.end.y + 48.0:
			trigger_defeat()
		return

	is_crouching = false
	var on_floor := is_on_floor()
	var floor_normal := get_floor_normal() if on_floor else Vector2.UP
	var slope_angle := absf(floor_normal.angle_to(Vector2.UP)) if on_floor else 0.0
	if on_floor and down_held and slope_angle >= SLOPE_MIN_ANGLE_RAD:
		is_sliding = true
	else:
		is_crouching = down_held and on_floor
	_refresh_hitbox()  # M19: crouch/slide stance changes the active hitbox

	# --- Timers: coyote grace + jump buffering ---
	if is_on_floor():
		_coyote_timer = COYOTE_TIME
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	if jump_pressed or spin_pressed:
		_jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	if move_x != 0.0:
		facing = 1 if move_x > 0.0 else -1

	# --- M14: climbable vine / wire-fence traversal (skips the land pass) ---
	if _climb_overlap_count > 0 and not is_climbing and bool(input.get("up", false)):
		is_climbing = true
		velocity = Vector2.ZERO
		is_spinning = false
		is_sliding = false
	if is_climbing:
		if jump_pressed or spin_pressed:
			# Hop off the vine/fence with a jump or spin jump.
			_play_jump_sfx(spin_pressed)
			is_climbing = false
			velocity.y = SPIN_JUMP_VEL_BASE if spin_pressed else JUMP_VEL_BASE
			is_spinning = spin_pressed
			move_and_slide()
			anim_state = "spin" if is_spinning else "jump"
			_refresh_visual_state(delta)
			return
		var up_held := bool(input.get("up", false))
		var climb_vy: float = (1.0 if down_held else 0.0) - (1.0 if up_held else 0.0)
		var climb_vx: float = move_x if climb_zone_type == "fence" else 0.0
		velocity = Vector2(climb_vx * CLIMB_SPEED, climb_vy * CLIMB_SPEED)
		move_and_slide()
		anim_state = "climb"
		_refresh_visual_state(delta)
		return

	# --- M13: underwater physics (swim strokes + gentle sink), skips land pass ---
	if is_in_water:
		var max_swim_x := SWIM_CARRY_SPEED_X if (carried_peer_id != 0 or carried_item != null) else SWIM_MAX_SPEED_X
		if move_x != 0.0:
			velocity.x = move_toward(velocity.x, move_x * max_swim_x, ACCEL_AIR * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, ACCEL_AIR * 0.5 * delta)
		velocity.y = minf(velocity.y + SWIM_GRAVITY * delta, SWIM_MAX_FALL)
		if jump_pressed or spin_pressed:
			if bool(input.get("up", false)) and global_position.y <= _water_surface_y + 24.0:
				velocity.y = WATER_SURFACE_JUMP_VEL
			else:
				velocity.y = SWIM_STROKE_VEL
		move_and_slide()
		anim_state = "swim"
		_refresh_visual_state(delta)
		if _area_bounds.size.y > 0.0 and global_position.y > _area_bounds.end.y + 48.0:
			trigger_defeat()
		return

	# --- P-Meter: charges while running fast, decays otherwise ---
	var running_fast := run_held and absf(move_x) > 0.1 and absf(velocity.x) >= RUN_MAX_SPEED * 0.85
	if running_fast:
		p_meter = minf(1.0, p_meter + PMETER_CHARGE_RATE * delta)
	else:
		p_meter = maxf(0.0, p_meter - PMETER_DECAY_RATE * delta)

	# --- Horizontal movement (accel / skid / decel) ---
	# --- M11: slope slide state machine (down + sloped floor) ---
	if is_sliding and on_floor:
		if jump_pressed or spin_pressed:
			is_sliding = false  # jump/spin out of the slide
		elif slope_angle >= SLOPE_MIN_ANGLE_RAD:
			var slide_dir := signf(floor_normal.x)
			velocity.x = move_toward(velocity.x, slide_dir * SLIDE_MAX_SPEED, SLIDE_ACCEL * delta)
		else:
			# Slid onto flat ground: friction bleed-out.
			velocity.x = move_toward(velocity.x, 0.0, SLIDE_FRICTION * delta)
			if absf(velocity.x) < 12.0 or (not down_held and move_x != 0.0):
				is_sliding = false
	elif is_sliding:
		# Walked off the slope edge mid-slide: keep momentum, drop the slide.
		is_sliding = false

	var max_speed := WALK_MAX_SPEED
	if run_held and absf(move_x) > 0.1:
		max_speed = RUN_MAX_SPEED + p_meter * (PSPEED_MAX_SPEED - RUN_MAX_SPEED)
		# Running uphill: cap effective speed by UPHILL_SPEED_MULT.
		if not is_sliding and slope_angle >= SLOPE_MIN_ANGLE_RAD \
				and move_x != 0.0 and signf(move_x) == -signf(floor_normal.x):
			max_speed *= UPHILL_SPEED_MULT

	is_skidding = is_on_floor() and move_x != 0.0 and velocity.x != 0.0 \
		and signi(velocity.x) != signi(move_x) and absf(velocity.x) > 15.0

	# M17: ice lowers effective ground traction (accel / skid / decel).
	var surf_scale := get_surface_friction_scale() if is_on_floor() else 1.0
	var wind_ax := get_wind_accel_x()

	if is_sliding:
		pass  # slide acceleration already applied above
	elif move_x != 0.0:
		# M21: Starman grants a horizontal speed bonus.
		var star_mult := STARMAN_SPEED_MULT if is_starman else 1.0
		var target := move_x * max_speed * star_mult
		var h_accel := ACCEL_GROUND * surf_scale if is_on_floor() else ACCEL_AIR
		if is_skidding:
			velocity.x = move_toward(velocity.x, target, SKID_DECEL * surf_scale * delta)
		else:
			velocity.x = move_toward(velocity.x, target, h_accel * delta)
	else:
		# Idle friction never fights an active wind push (so gusts accumulate).
		if wind_ax == 0.0 or velocity.x * wind_ax < 0.0:
			var friction := (DECEL_GROUND * surf_scale) if is_on_floor() else ACCEL_AIR * 0.5
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	# --- Jump & spin jump (variable height, speed/P-Meter boosted) ---
	if _jump_buffer_timer > 0.0 and (is_on_floor() or _coyote_timer > 0.0):
		var power := clampf(maxf(absf(velocity.x) / RUN_MAX_SPEED, p_meter), 0.0, 1.0)
		if spin_pressed:
			is_spinning = true
			velocity.y = lerpf(SPIN_JUMP_VEL_BASE, SPIN_JUMP_VEL_PSPEED, power)
		else:
			velocity.y = lerpf(JUMP_VEL_BASE, JUMP_VEL_PSPEED, power)
		if power_state == POWER_CAPE and p_meter >= 1.0:
			# M22: full P-Meter cape takeoff enters the flight state machine.
			is_cape_flying = true
			cape_phase = "ascend"
			cape_ascend_timer = CAPE_ASCEND_DURATION
			cape_dive_energy = 0.0
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_play_jump_sfx(spin_pressed)
	elif not jump_held and velocity.y < 0.0:
		pass  # early release handled by GRAVITY_NORMAL in the gravity pass below

	# --- Gravity (hold-to-hop) + terminal velocity ---
	var gravity := GRAVITY_HOLD if (velocity.y < 0.0 and jump_held) else GRAVITY_NORMAL
	velocity.y += gravity * delta
	if velocity.y > MAX_FALL_SPEED:
		velocity.y = MAX_FALL_SPEED

	# --- M22: cape slow-float flutter (hold jump while falling) ---
	if not is_cape_flying and not is_on_floor() and velocity.y > 0.0 \
			and power_state == POWER_CAPE and jump_held:
		velocity.y = minf(velocity.y, CAPE_FLOAT_MAX_FALL)

	# --- M17: wind zones accelerate horizontally (soft-capped) ---
	if wind_ax != 0.0:
		velocity.x = clampf(velocity.x + wind_ax * delta, -320.0, 320.0)

	# --- M17: conveyor belts carry a grounded player before the move pass ---
	var conveyor_vx := get_conveyor_velocity_x()
	if conveyor_vx != 0.0 and is_on_floor():
		global_position.x += conveyor_vx * delta

	move_and_slide()

	if is_on_floor():
		is_spinning = false

	# --- Pit fall: falling past the area floor triggers fast-respawn defeat ---
	if _area_bounds.size.y > 0.0 and global_position.y > _area_bounds.end.y + 48.0:
		trigger_defeat()

	# --- Warp portal interaction (Down / Interact) ---
	if down_held or bool(input.get("interact_pressed", false)):
		_try_warp(bool(down_held), bool(input.get("interact_pressed", false)))

	_refresh_hitbox()  # M19: slide exits / mid-frame stance changes re-scale safely
	_update_anim_state()
	_refresh_visual_state(delta)

# ------------------------------------------------------------------ M09 fast respawn

## Enters the dead state with a short defeat hop. Returns false if already dead
## or currently invulnerable.
func trigger_defeat() -> bool:
	if is_dead or invuln_timer > 0.0:
		return false
	release_carried_item(true) # gently drop any held item on defeat
	is_dead = true
	respawn_timer = RESPAWN_DELAY
	velocity = Vector2(0.0, -180.0)
	is_spinning = false
	is_sliding = false
	_water_count = 0
	is_in_water = false
	_climb_overlap_count = 0
	is_climbing = false
	fence_side = 1
	_modifier_zones.clear()
	is_cape_flying = false # M22: defeat cancels cape flight
	cape_phase = "none"
	cape_dive_energy = 0.0
	anim_state = "dead"
	player_defeated.emit(peer_id)
	return true

# ------------------------------------------------------------------ M18 co-op bubble respawn

## Defeat handler with partner assist. Returns "none" (defeat refused), "bubble"
## (a nearby living teammate is rescuing via co-op bubble), or "respawn"
## (normal timed checkpoint/entrance respawn).
func trigger_defeat_with_coop(other_players: Array, rules: Dictionary) -> String:
	if not trigger_defeat():
		return "none"
	if bool(rules.get("coop_assist_respawn", true)):
		for other in other_players:
			var o := other as Player
			if o == null or o == self or o.current_area_id != current_area_id \
					or o.is_dead or o.is_in_bubble:
				continue
			enter_bubble(respawn_pos)
			return "bubble"
	return "respawn"

## Wraps the rescued player in a co-op bubble at start_pos: revives them and
## holds them aloft until a teammate pops the bubble (or the timer expires).
func enter_bubble(start_pos: Vector2) -> void:
	is_dead = false
	respawn_timer = 0.0
	is_in_bubble = true
	_bubble_timer = BUBBLE_MAX_DURATION
	global_position = start_pos
	velocity = Vector2.ZERO
	anim_state = "bubble"
	if _bubble_visual != null:
		_bubble_visual.visible = true
	entered_bubble.emit(peer_id)

## Per-frame bubble logic: floats toward the nearest living, non-bubbled
## teammate in the same area. Returns the rescuer's peer id on rescue-pop,
## -1 on self-pop (timeout / no teammates), or 0 while still floating.
func step_bubble(delta: float, teammates: Array) -> int:
	if not is_in_bubble:
		return 0
	_bubble_timer -= delta
	var nearest: Player = null
	var best_dist := INF
	for other in teammates:
		var o := other as Player
		if o == null or o == self or o.current_area_id != current_area_id \
				or o.is_dead or o.is_in_bubble:
			continue
		var dist := global_position.distance_to(o.global_position)
		if dist < best_dist:
			best_dist = dist
			nearest = o
	if nearest != null:
		var rescue_point := nearest.global_position + Vector2(0.0, -16.0)
		global_position = global_position.move_toward(rescue_point, BUBBLE_FLOAT_SPEED * delta)
		if global_position.distance_to(nearest.global_position) <= BUBBLE_POP_RADIUS:
			var rescuer := nearest.peer_id
			pop_bubble(rescuer)
			return rescuer
	else:
		pop_bubble(0)
		return -1
	if _bubble_timer <= 0.0:
		pop_bubble(0)
		return -1
	return 0

## Bursts the bubble: revives with an upward pop-hop and respawn invulnerability.
func pop_bubble(popped_by_peer_id: int = 0) -> void:
	if not is_in_bubble:
		return
	is_in_bubble = false
	invuln_timer = RESPAWN_INVULN
	velocity = Vector2(0.0, -140.0)
	anim_state = "jump"
	if _bubble_visual != null:
		_bubble_visual.visible = false
	popped_bubble.emit(peer_id, popped_by_peer_id)

## Advances defeat/invulnerability timers and performs the fast respawn.
func step_respawn(delta: float) -> void:
	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - delta)
	if is_dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			is_dead = false
			invuln_timer = RESPAWN_INVULN
			if power_state != POWER_SMALL:
				set_power_state(POWER_SMALL) # M19: defeat-respawn shrinks back to small
			global_position = respawn_pos
			velocity = Vector2.ZERO
			is_spinning = false
			anim_state = "idle"
			player_respawned.emit(peer_id, respawn_pos)

## M26: snapshots the local power/mount state for network replication.
func get_sync_loadout() -> Dictionary:
	return {
		"power_state": power_state,
		"is_starman": is_starman,
		"is_cape_flying": is_cape_flying,
		"yoshi_color": str(mounted_yoshi.get("yoshi_color")) if mounted_yoshi != null else ""
	}

## M26: applies a remote player's replicated loadout (power form, starman,
## cape flight, Yoshi tint) and refreshes visuals & hitbox.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_sync_loadout(p_power: String, p_starman: bool, p_cape_flying: bool, p_yoshi_color: String) -> void:
	if p_power != POWER_SMALL and p_power != POWER_SUPER \
			and p_power != POWER_FIRE and p_power != POWER_CAPE:
		p_power = POWER_SMALL
	set_power_state(p_power)
	is_starman = p_starman
	is_cape_flying = p_cape_flying
	remote_yoshi_color = p_yoshi_color
	_refresh_visuals()

# ------------------------------------------------------------ network sync (M07)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_state(pos: Vector2, vel: Vector2, p_facing: int, p_anim: String, p_spinning: bool, p_area_id: String, p_p_meter: float) -> void:
	velocity = vel
	facing = p_facing
	anim_state = p_anim
	is_spinning = p_spinning
	current_area_id = p_area_id
	p_meter = p_p_meter
	if not _has_remote_target or global_position.distance_to(pos) > 256.0:
		global_position = pos  # warp / first snapshot: snap cleanly to the new area offset
	_remote_target_pos = pos
	_has_remote_target = true
	_refresh_visual_state(1.0 / 60.0)

# ------------------------------------------------------------ M15 carry system

## Attempts to pick up a nearby portable Carryable item. Returns true on success.
func try_pickup_item(item: Node) -> bool:
	if carried_item != null or carried_peer_id != 0 or item == null:
		return false
	if item.has_method("pick_up") and bool(item.call("pick_up", self, peer_id)):
		carried_item = item
		return true
	return false

## Releases the held carryable item. hold_down => gentle 'drop',
## hold_up => upward 'throw_up', otherwise a forward 'kick'. Returns the mode.
func release_carried_item(hold_down: bool = false, hold_up: bool = false) -> String:
	if carried_item == null:
		return ""
	var mode: String = "drop" if hold_down else ("throw_up" if hold_up else "kick")
	carried_item.call("release", mode, facing, velocity)
	carried_item = null
	return mode

# ---------------------------------------------------------- party-rule interactions (M07)

## Applies this player's share of the party ruleset (called from NetworkManager).
func apply_party_rules(rules: Dictionary) -> void:
	collision_mask = (1 | 2 | 4) if bool(rules.get("player_solid_collision", false)) else (1 | 2)

# ------------------------------------------------------------------ M22 cape spin attack

## Classic SMW cape spin: defeats nearby enemies in a short arc around this
## player. Returns the number of enemies hit (0 when refused or on cooldown).
func try_cape_spin(enemies: Array = []) -> int:
	if power_state != POWER_CAPE or is_dead or _cape_spin_cooldown > 0.0:
		return 0
	cape_spin_timer = CAPE_SPIN_DURATION
	_cape_spin_cooldown = CAPE_SPIN_COOLDOWN
	cape_spin_used.emit(peer_id)
	var hits := 0
	for e in enemies:
		var enemy := e as CharacterBody2D
		if enemy == null or bool(enemy.get("is_defeated")):
			continue
		var epos: Vector2 = enemy.global_position
		if absf(epos.x - global_position.x) <= CAPE_SPIN_RANGE_X \
				and absf(epos.y - global_position.y) <= 24.0:
			enemy.set("is_defeated", true)
			enemy.visible = false
			if enemy.has_signal("defeated"):
				enemy.defeated.emit(peer_id, false)
			hits += 1
	return hits

# ------------------------------------------------------------------ M19 power-up state machine

## Switches the active power-up form ('small' | 'super' | 'fire' | 'cape'),
## rescaling the hitbox, updating visuals, and notifying peers. Invalid states
## are ignored.
# ------------------------------------------------------------------ M20 reserve item box

## Classic SMW power-up pickup priority. Returns 'equipped', 'reserved',
## 'bonus_points' (already Super+ with a full box), or 'unknown'.
func collect_powerup(item_id: String) -> String:
	match item_id:
		"mushroom":
			if power_state == POWER_SMALL:
				set_power_state(POWER_SUPER)
				return "equipped"
			elif reserve_item == "":
				set_reserve_item("mushroom")
				return "reserved"
			else:
				return "bonus_points"  # already Super+ AND Reserve Box full
		"fire_flower", "cape_feather":
			var target_state: String = POWER_FIRE if item_id == "fire_flower" else POWER_CAPE
			if power_state == target_state:
				set_reserve_item(item_id)
				return "reserved"
			# Classic SMW downgrade bookkeeping when upgrading mid-form.
			if power_state == POWER_FIRE:
				set_reserve_item("fire_flower")
			elif power_state == POWER_CAPE:
				set_reserve_item("cape_feather")
			elif power_state == POWER_SUPER and reserve_item == "":
				set_reserve_item("mushroom")  # Super -> Fire/Cape banks a mushroom
			set_power_state(target_state)
			return "equipped"
		_:
			pass
	return "unknown"

## Stores the held reserve item and notifies peers.
func set_reserve_item(item_id: String) -> void:
	reserve_item = item_id
	reserve_item_changed.emit(peer_id, item_id)

# ------------------------------------------------------------------ M21 Starman & fireballs

## Grants brief invincible Starman running (STARMAN_DURATION seconds by default).
func activate_starman(duration: float = STARMAN_DURATION) -> void:
	starman_timer = duration
	is_starman = true
	starman_changed.emit(peer_id, true)

## Spawns a bouncing fireball ahead of this player. Only Fire-Form players can
## throw, capped at MAX_ACTIVE_FIREBALLS simultaneously. Returns the new
## Fireball node (added under `parent` or this player's parent), or null when
## the shot is refused.
func shoot_fireball(parent: Node = null) -> Node:
	if power_state != POWER_FIRE or is_dead:
		return null
	# Prune freed/expired fireballs from the active list.
	var alive: Array = []
	for entry in _active_fireballs:
		if is_instance_valid(entry) and bool(entry.get("is_active")):
			alive.append(entry)
	_active_fireballs = alive
	if _active_fireballs.size() >= MAX_ACTIVE_FIREBALLS:
		return null
	var fireball_script := load("res://scripts/world/fireball.gd") as GDScript
	if fireball_script == null:
		return null
	var fireball := fireball_script.new() as CharacterBody2D
	fireball.position = global_position + Vector2(float(facing) * 10.0, -14.0)
	fireball.set("owner_peer_id", peer_id)
	fireball.set("facing", facing)
	var host: Node = parent if parent != null else get_parent()
	if host == null:
		fireball.free()
		return null
	host.add_child(fireball)
	_active_fireballs.append(fireball)
	return fireball

## Drops the reserve item overhead (96px above the feet). Returns the dropped
## item id, or '' when the box is empty or this player is dead.
func drop_reserve_item() -> String:
	if reserve_item == "" or is_dead:
		return ""
	var dropped: String = reserve_item
	set_reserve_item("")
	var drop_pos := global_position + Vector2(0.0, -96.0)
	reserve_item_dropped.emit(peer_id, dropped, drop_pos)
	return dropped

func set_power_state(new_state: String) -> void:
	if new_state != POWER_SMALL and new_state != POWER_SUPER \
			and new_state != POWER_FIRE and new_state != POWER_CAPE:
		return
	var old_state := power_state
	power_state = new_state
	if old_state == POWER_CAPE and new_state != POWER_CAPE:
		is_cape_flying = false # M22: losing the cape cancels flight mid-air
		cape_phase = "none"
		cape_dive_energy = 0.0
	_refresh_hitbox()
	_refresh_visuals()
	power_state_changed.emit(peer_id, old_state, new_state)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.players.has(peer_id):
		nm.players[peer_id]["power_state"] = new_state

## Current collision-box dimensions for the active stance (crouch/slide/small
## share the compact box; tall forms use HITBOX_TALL).
func get_active_hitbox_size() -> Vector2:
	if is_crouching or is_sliding or power_state == POWER_SMALL:
		return HITBOX_CROUCH
	return HITBOX_TALL

## Super+ forms can smash brick blocks; small Mario cannot.
func can_break_bricks() -> bool:
	return power_state != POWER_SMALL

## Enemy-contact damage entry point. Returns "ignored", "downgraded", or
## "defeated".
func take_damage() -> String:
	if is_dead or invuln_timer > 0.0 or is_in_bubble:
		return "ignored"
	if is_starman:  # M21: Starman negates all contact damage.
		return "ignored"
	# M23: classic SMW — Yoshi absorbs the hit and runs off!
	if mounted_yoshi != null and mounted_yoshi.has_method("trigger_damage_flee"):
		mounted_yoshi.call("trigger_damage_flee")
		invuln_timer = DAMAGE_INVULN
		return "yoshi_fled"
	if power_state == POWER_FIRE or power_state == POWER_CAPE:
		set_power_state(POWER_SUPER)
		invuln_timer = DAMAGE_INVULN
		if reserve_item != "":
			drop_reserve_item()  # M20: classic SMW loses the reserve on downgrade
		return "downgraded"
	if power_state == POWER_SUPER:
		set_power_state(POWER_SMALL)
		invuln_timer = DAMAGE_INVULN
		if reserve_item != "":
			drop_reserve_item()  # M20: classic SMW loses the reserve on downgrade
		return "downgraded"
	trigger_defeat()
	return "defeated"

## Re-applies the active hitbox size/offset to the CollisionShape2D (no-op when
## already matching).
func _refresh_hitbox() -> void:
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape == null:
		return
	var rect := shape.shape as RectangleShape2D
	if rect == null:
		return
	var new_size := get_active_hitbox_size()
	if rect.size != new_size:
		rect.size = new_size
		shape.position = Vector2(0.0, -new_size.y * 0.5)

## Checks whether this player's falling body lands on another player's head.
## Returns the bounced-on peer id, or 0 when no bounce occurred.
func check_head_bounce(other_players: Array, rules: Dictionary) -> int:
	if not bool(rules.get("player_head_bounce", true)):
		return 0
	if velocity.y <= 0.0:
		return 0
	for other in other_players:
		var o := other as Player
		if o == null or o == self or o.current_area_id != current_area_id or o.peer_id == carried_peer_id:
			continue
		if absf(global_position.x - o.global_position.x) <= 14.0 \
				and global_position.y >= o.global_position.y - 26.0 \
				and global_position.y <= o.global_position.y - 10.0:
			velocity.y = -320.0 if is_spinning else -280.0
			head_bounced.emit(o.peer_id)
			return o.peer_id
	return 0

## Attempts to pick up a nearby same-area player. Returns true on success.
func try_grab_player(other: Node, rules: Dictionary) -> bool:
	if not bool(rules.get("player_grab_throw", true)):
		return false
	var o := other as Player
	if o == null or o == self or o.current_area_id != current_area_id:
		return false
	if carried_peer_id != 0 or carried_by_peer_id != 0 or o.carried_by_peer_id != 0:
		return false
	if global_position.distance_to(o.global_position) > 26.0:
		return false
	carried_peer_id = o.peer_id
	o.carried_by_peer_id = peer_id
	o.global_position = global_position + Vector2(0.0, -24.0)
	grabbed_player.emit(o.peer_id)
	return true

## Drops the carried player; optionally throws them upward (default: forward toss).
func release_carried_player(other: Node, throw_up: bool = false) -> void:
	if other == null:
		return
	var o := other as Player
	if o == null or carried_peer_id != o.peer_id:
		return
	carried_peer_id = 0
	o.carried_by_peer_id = 0
	var throw_vel := Vector2(float(facing) * 40.0, -280.0) if throw_up else Vector2(float(facing) * 180.0, -160.0)
	o.velocity = throw_vel
	threw_player.emit(o.peer_id, throw_vel)

# ------------------------------------------------------------------ warps

func _try_warp(want_down: bool, want_interact: bool) -> void:
	var world := get_world_2d()
	if world == null:
		return
	var query := PhysicsShapeQueryParameters2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(12.0, 22.0)
	query.shape = rect
	query.transform = Transform2D(0.0, global_position + Vector2(0.0, -11.0))
	query.collide_with_areas = true
	query.collision_mask = 16  # Layer 5 (bit 16): Interactable
	var results := world.direct_space_state.intersect_shape(query, 8)
	for result in results:
		var portal := result.get("collider") as WarpPortal
		if portal == null or not portal.can_activate_for(peer_id):
			continue
		if portal.try_activate_for_player(self, want_down, want_interact):
			return
		# Standalone fallback (no NetworkManager): teleport this player directly.
		var registry := get_node_or_null("/root/AreaRegistry") as Node
		if registry != null and registry.has_area(portal.target_area):
			teleport_to_area(
				str(portal.target_area),
				registry.get_world_spawn(str(portal.target_area), str(portal.target_spawn)),
				registry.get_world_bounds(str(portal.target_area))
			)
			return

# ------------------------------------------------------------------ visuals

func _build_visuals() -> void:
	_visual_root = Node2D.new()
	_visual_root.name = "Visuals"
	add_child(_visual_root)

	_body_visual = ColorRect.new()
	_body_visual.name = "Body"
	_body_visual.position = Vector2(-5.0, -19.0)
	_body_visual.size = Vector2(10.0, 19.0)
	_body_visual.color = player_color
	_body_visual.pivot_offset = Vector2(5.0, 9.5)
	_visual_root.add_child(_body_visual)

	_cap_visual = ColorRect.new()
	_cap_visual.name = "Cap"
	_cap_visual.position = Vector2(-6.0, -22.0)
	_cap_visual.size = Vector2(12.0, 4.0)
	_cap_visual.color = player_color.darkened(0.35)
	_visual_root.add_child(_cap_visual)

	# M19: Fire accent (red trim band under the white cap) — hidden off-Fire.
	_fire_trim = ColorRect.new()
	_fire_trim.name = "FireTrim"
	_fire_trim.position = Vector2(-6.0, -18.0)
	_fire_trim.size = Vector2(12.0, 2.0)
	_fire_trim.color = Color("#e73b2f")
	_fire_trim.visible = false
	_visual_root.add_child(_fire_trim)

	# M19: Cape accent (yellow strip behind the torso) — hidden off-Cape.
	_cape_strip = ColorRect.new()
	_cape_strip.name = "CapeStrip"
	_cape_strip.position = Vector2(-8.0, -20.0)
	_cape_strip.size = Vector2(3.0, 16.0)
	_cape_strip.color = Color("#f7d51d")
	_cape_strip.visible = false
	_visual_root.add_child(_cape_strip)

	_eye_visual = ColorRect.new()
	_eye_visual.name = "Eye"
	_eye_visual.position = Vector2(2.0, -16.0)
	_eye_visual.size = Vector2(2.0, 3.0)
	_eye_visual.color = Color("#201818")
	_visual_root.add_child(_eye_visual)

	_nameplate = Label.new()
	_nameplate.name = "Nameplate"
	_nameplate.position = Vector2(-60.0, -44.0)
	_nameplate.size = Vector2(120.0, 14.0)
	_nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nameplate.text = player_name
	_nameplate.add_theme_font_size_override("font_size", 8)
	_nameplate.add_theme_color_override("font_outline_color", Color.BLACK)
	_nameplate.add_theme_constant_override("outline_size", 4)
	_visual_root.add_child(_nameplate)

	# M18: translucent cyan/white co-op bubble ring (hidden until bubbled).
	_bubble_visual = ColorRect.new()
	_bubble_visual.name = "BubbleVisual"
	_bubble_visual.position = Vector2(-13.0, -34.0)
	_bubble_visual.size = Vector2(26.0, 38.0)
	_bubble_visual.color = Color(0.75, 0.95, 1.0, 0.35)
	_bubble_visual.visible = false
	add_child(_bubble_visual)

	# Playable Integration Pass: hide the legacy ColorRect placeholder body
	# visually (nodes & .color stay intact for M19-style tests), then attach
	# the clean-room M71 animated sprite rig on top.
	for placeholder in [_body_visual, _cap_visual, _fire_trim, _cape_strip, _eye_visual]:
		(placeholder as ColorRect).self_modulate.a = 0.0
	_rebuild_player_sprite(true)

## Builds/replaces the 'Sprite' AnimatedSprite2D child for the current power
## form & palette (no-op when already matching, unless force == true).
func _rebuild_player_sprite(force: bool = false) -> void:
	var form := power_state if PlayerSpriteBuilder.FORM_SIZES.has(power_state) else POWER_SMALL
	var palette := peer_id % 16
	if not force and _sprite != null and is_instance_valid(_sprite) \
			and _sprite_form == form and _sprite_palette == palette:
		return
	if _sprite != null and is_instance_valid(_sprite):
		_sprite.queue_free()
	var spr := PlayerSpriteBuilder.build_animated_player_sprite(form, palette) as AnimatedSprite2D
	if spr == null:
		return
	spr.name = "Sprite"
	spr.position = Vector2(0.0, -14.0 if form != POWER_SMALL else -10.0)
	add_child(spr)
	_sprite = spr
	_sprite_form = form
	_sprite_palette = palette
	_sync_sprite_playback()

## Maps a gameplay anim_state onto the sprite rig's animation vocabulary and
## keeps flip_h / playback in sync every frame.
func _sync_sprite_playback() -> void:
	if _sprite == null or not is_instance_valid(_sprite):
		return
	_sprite.flip_h = facing < 0
	var anim := anim_state
	if not PlayerSpriteBuilder.ANIMATIONS.has(anim):
		match anim:
			"slide":
				anim = "crouch"
			"cape_fly":
				anim = "jump"
			"bubble":
				anim = "idle"
			"dead":
				anim = "crouch"
			_:
				anim = "idle"
	var frames := _sprite.sprite_frames
	if frames != null and frames.has_animation(anim) and _sprite.animation != anim:
		_sprite.play(anim)

## Retro SFX for jump/spin-jump (no-op when AudioManager is absent).
func _play_jump_sfx(was_spin: bool) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", "spin_jump" if was_spin else "jump", current_area_id)

func _build_camera() -> void:
	var camera := Camera2D.new()
	camera.name = "Camera2D"
	camera.enabled = is_local_player
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 10.0
	add_child(camera)

func _update_anim_state() -> void:
	if is_sliding:
		anim_state = "slide"
		return
	if not is_on_floor():
		anim_state = "jump" if velocity.y < 0.0 else "fall"
	elif is_crouching:
		anim_state = "crouch"
	elif is_skidding:
		anim_state = "skid"
	elif absf(velocity.x) > WALK_MAX_SPEED + 1.0:
		anim_state = "run"
	elif absf(velocity.x) > 1.0:
		anim_state = "walk"
	else:
		anim_state = "idle"

## M19: restyles body height + Fire/Cape accents for the current power state.
func _refresh_visuals() -> void:
	if _body_visual == null:
		return
	var tall := power_state != POWER_SMALL
	if tall:
		_body_visual.position = Vector2(-5.0, -26.0)
		_body_visual.size = Vector2(10.0, 26.0)
		_body_visual.pivot_offset = Vector2(5.0, 13.0)
	else:
		_body_visual.position = Vector2(-5.0, -14.0)
		_body_visual.size = Vector2(10.0, 14.0)
		_body_visual.pivot_offset = Vector2(5.0, 7.0)
	_cap_visual.position.y = -30.0 if tall else -18.0
	if _fire_trim != null:
		_fire_trim.visible = power_state == POWER_FIRE
	if _cape_strip != null:
		_cape_strip.visible = power_state == POWER_CAPE
		_cape_strip.position.y = -24.0 if tall else -13.0
	if _cap_visual != null:
		_cap_visual.color = Color("#f8f8f8") if power_state == POWER_FIRE \
			else player_color.darkened(0.35)
	_rebuild_player_sprite()  # swap the SpriteFrames rig when the form changes

func _refresh_visual_state(delta: float) -> void:
	if _body_visual == null:
		return
	_body_visual.color = player_color
	_eye_visual.position.x = 2.0 if facing > 0 else -4.0
	if is_spinning and not is_on_floor():
		_visual_root.rotation += 10.0 * delta * float(facing)
		_body_visual.scale = Vector2(1.15, 0.85)
	elif is_sliding:
		_visual_root.rotation = 0.0
		_body_visual.scale = Vector2(1.25, 0.65)  # squash while sliding
	else:
		_visual_root.rotation = 0.0
		_body_visual.scale = Vector2.ONE
	_sync_sprite_playback()  # keep flip_h + animation locked to gameplay state

# ------------------------------------------------------------------ input bootstrap

## Mirrors InputConfig defaults so Player works even in headless --script runs
## where autoload singletons may not have been instantiated yet.
func _ensure_input_actions() -> void:
	var bindings := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"jump": [KEY_SPACE, KEY_Z, KEY_K],
		"spin_jump": [KEY_E, KEY_X, KEY_L],
		"run": [KEY_SHIFT, KEY_J],
		"interact": [KEY_F, KEY_E],
		"reserve_drop": [KEY_C]
	}
	for action_name in bindings:
		if InputMap.has_action(str(action_name)):
			continue
		InputMap.add_action(str(action_name))
		var codes: Array = bindings[action_name]
		for code in codes:
			var ev := InputEventKey.new()
			ev.physical_keycode = code as Key
			InputMap.action_add_event(str(action_name), ev)