extends "res://scripts/world/carryable.gd"
class_name KeyItem

## M32 — Golden SMW secret-exit key. A carryable 'key' item (never slides on
## kick, tumbles like the original) that unlocks KeyholeExit doors.

var key_id: String = "secret_key"

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	item_type = "key"
	slides_on_kick = false
	super()
	_build_key_visual()

# ------------------------------------------------------------------ visuals

## Clean-room golden SMW key: bow (ring) + shaft + teeth, drawn above the
## inherited Carryable body placeholder.
func _build_key_visual() -> void:
	if _visual_root == null:
		return
	var gold := Color("#ffd828")
	var bow := ColorRect.new()
	bow.name = "KeyBow"
	bow.position = Vector2(-6.0, -16.0)
	bow.size = Vector2(6.0, 6.0)
	bow.color = gold
	_visual_root.add_child(bow)

	var shaft := ColorRect.new()
	shaft.name = "KeyShaft"
	shaft.position = Vector2(-4.0, -10.0)
	shaft.size = Vector2(2.0, 8.0)
	shaft.color = gold
	_visual_root.add_child(shaft)

	for i in range(2):
		var tooth := ColorRect.new()
		tooth.name = "KeyTooth%d" % i
		tooth.position = Vector2(-2.0 + float(i) * 3.0, -5.0)
		tooth.size = Vector2(2.0, 3.0)
		tooth.color = gold
		_visual_root.add_child(tooth)