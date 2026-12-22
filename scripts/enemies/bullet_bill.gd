extends "res://scripts/enemies/enemy_base.gd"
class_name BulletBill

## M44 — Bullet Bills & giant Banzai Bills.
## 'bullet': classic small Bill Cannon projectile (Yoshi can gulp it).
## 'banzai': giant Banzai Bill — way too huge for Yoshi!
## Bills fly perfectly straight through walls at constant speed (zero gravity),
## and Blasters refuse to fire while a living player hovers right next to them.

const BULLET_SPEED: float = 140.0
const BANZAI_SPEED: float = 115.0
const BLASTER_PROXIMITY_PAUSE: float = 28.0

var variant: String = "bullet"  # 'bullet' | 'banzai'
var travel_speed: float = BULLET_SPEED

func _ready() -> void:
	enemy_type = "bill_" + variant
	fire_immune = true
	yoshi_edible = (variant == "bullet")  # Banzai Bill is too huge for Yoshi!
	travel_speed = BANZAI_SPEED if variant == "banzai" else BULLET_SPEED
	super()
	var size: Vector2 = Vector2(64.0, 48.0) if variant == "banzai" else Vector2(16.0, 14.0)
	var body := ColorRect.new()
	body.color = Color("#1c1c22")  # dark metallic projectile
	body.custom_minimum_size = size
	body.size = size
	body.position = Vector2(-size.x * 0.5, -size.y * 0.5)
	add_child(body)

## Flies straight horizontally through walls at travel_speed (zero gravity).
func step_bill(delta: float) -> void:
	if is_defeated or not is_active:
		return
	global_position.x += travel_speed * float(facing) * delta

## Classic SMW Blaster behavior: refuses to fire while ANY living player
## stands within BLASTER_PROXIMITY_PAUSE pixels horizontally of the cannon.
static func should_blaster_fire(blaster_pos: Vector2, players: Array) -> bool:
	for p in players:
		if p == null:
			continue
		var dead_flag: Variant = p.get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pg: Variant = p.get("global_position")
		if typeof(pg) != TYPE_VECTOR2:
			continue
		var pos := pg as Vector2
		if absf(pos.x - blaster_pos.x) <= BLASTER_PROXIMITY_PAUSE:
			return false
	return true