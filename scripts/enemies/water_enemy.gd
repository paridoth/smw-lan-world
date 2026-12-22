extends "res://scripts/enemies/enemy_base.gd"
class_name WaterEnemy

## M41 — Underwater enemies: Cheep-Cheep, Blooper, Urchin, Rip Van Fish, Torpedo Ted.

signal woken_up()  # for Rip Van Fish!

var variant: String = "cheep"  # 'cheep', 'blooper', 'urchin', 'rip_van_fish', 'torpedo_ted'
var patrol_speed: float = 48.0
var wake_radius: float = 96.0
var is_awake: bool = false
var _phase_timer: float = 0.0
var _blooper_darting: bool = false
var _dart_timer: float = 0.0

func _ready() -> void:
	enemy_type = "water_" + variant
	if variant == "urchin":
		can_stomp = false
		can_spin_stomp = false
		fire_immune = true
		yoshi_edible = false
	elif variant == "torpedo_ted":
		can_stomp = false
		fire_immune = true
		yoshi_edible = false
	super()
	match variant:
		"cheep":
			var body := ColorRect.new()
			body.color = Color("#e23b2e")  # red cheep
			body.custom_minimum_size = Vector2(14.0, 12.0)
			body.size = Vector2(14.0, 12.0)
			body.position = Vector2(-7.0, -12.0)
			add_child(body)
			var fin := ColorRect.new()
			fin.color = Color("#f7d94c")
			fin.custom_minimum_size = Vector2(4.0, 8.0)
			fin.size = Vector2(4.0, 8.0)
			fin.position = Vector2(5.0, -10.0)
			add_child(fin)
		"blooper":
			var mantle := ColorRect.new()
			mantle.color = Color("#f2f2f2")  # white blooper
			mantle.custom_minimum_size = Vector2(14.0, 12.0)
			mantle.size = Vector2(14.0, 12.0)
			mantle.position = Vector2(-7.0, -16.0)
			add_child(mantle)
			var tentacle := ColorRect.new()
			tentacle.color = Color("#d9c2c9")
			tentacle.custom_minimum_size = Vector2(8.0, 6.0)
			tentacle.size = Vector2(8.0, 6.0)
			tentacle.position = Vector2(-4.0, -4.0)
			add_child(tentacle)
		"urchin":
			var spike_h := ColorRect.new()
			spike_h.color = Color("#8a3fbf")  # purple spiky urchin
			spike_h.custom_minimum_size = Vector2(16.0, 4.0)
			spike_h.size = Vector2(16.0, 4.0)
			spike_h.position = Vector2(-8.0, -10.0)
			add_child(spike_h)
			var spike_v := ColorRect.new()
			spike_v.color = Color("#8a3fbf")
			spike_v.custom_minimum_size = Vector2(4.0, 16.0)
			spike_v.size = Vector2(4.0, 16.0)
			spike_v.position = Vector2(-2.0, -16.0)
			add_child(spike_v)
			var core := ColorRect.new()
			core.color = Color("#5e2a85")
			core.custom_minimum_size = Vector2(10.0, 10.0)
			core.size = Vector2(10.0, 10.0)
			core.position = Vector2(-5.0, -13.0)
			add_child(core)
		"rip_van_fish":
			var body := ColorRect.new()
			body.color = Color("#2e6be2")  # blue sleeping fish
			body.custom_minimum_size = Vector2(16.0, 12.0)
			body.size = Vector2(16.0, 12.0)
			body.position = Vector2(-8.0, -12.0)
			add_child(body)
			var glasses := ColorRect.new()
			glasses.color = Color("#f7d94c")
			glasses.custom_minimum_size = Vector2(6.0, 4.0)
			glasses.size = Vector2(6.0, 4.0)
			glasses.position = Vector2(1.0, -11.0)
			add_child(glasses)
		"torpedo_ted":
			var body := ColorRect.new()
			body.color = Color("#232b4a")  # dark torpedo
			body.custom_minimum_size = Vector2(18.0, 8.0)
			body.size = Vector2(18.0, 8.0)
			body.position = Vector2(-9.0, -8.0)
			add_child(body)
			var nose := ColorRect.new()
			nose.color = Color("#e23b2e")
			nose.custom_minimum_size = Vector2(4.0, 6.0)
			nose.size = Vector2(4.0, 6.0)
			nose.position = Vector2(7.0, -7.0)
			add_child(nose)
		_:
			pass

func _nearest_living_player(players: Array) -> Node2D:
	var best: Node2D = null
	var best_dist: float = INF
	for p in players:
		if p == null or not (p is Node):
			continue
		var dead_flag: Variant = (p as Node).get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pv: Variant = (p as Node).get("global_position")
		if typeof(pv) != TYPE_VECTOR2:
			continue
		var pp := pv as Vector2
		var d: float = global_position.distance_to(pp)
		if best == null or d < best_dist:
			best = p as Node2D
			best_dist = d
	return best

func step_water_enemy(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	_phase_timer += delta
	match variant:
		"cheep":
			global_position.x += patrol_speed * float(facing) * delta
			global_position.y = spawn_origin.y + sin(_phase_timer * 3.0) * 4.0
		"blooper":
			_dart_timer += delta
			if _dart_timer >= 0.6:
				_dart_timer = 0.0
				_blooper_darting = not _blooper_darting
			if _blooper_darting:
				var target: Node2D = _nearest_living_player(players)
				if target != null:
					var dir: Vector2 = (target.global_position - global_position).normalized()
					global_position += dir * 90.0 * delta
			else:
				global_position.y += 18.0 * delta
		"urchin":
			global_position.x = spawn_origin.x + sin(_phase_timer * 1.5) * 32.0
		"rip_van_fish":
			if not is_awake:
				var target: Node2D = _nearest_living_player(players)
				if target != null and global_position.distance_to(target.global_position) <= wake_radius:
					is_awake = true
					woken_up.emit()
			else:
				var target: Node2D = _nearest_living_player(players)
				if target != null:
					facing = 1 if target.global_position.x >= global_position.x else -1
					global_position += (target.global_position - global_position).normalized() * 72.0 * delta
		"torpedo_ted":
			const TORPEDO_ACCEL: float = 300.0
			const TORPEDO_MAX: float = 155.0
			velocity.x += TORPEDO_ACCEL * float(facing) * delta
			if absf(velocity.x) > TORPEDO_MAX:
				velocity.x = TORPEDO_MAX * float(facing)
			global_position += velocity * Vector2(delta, 0.0)
		_:
			pass