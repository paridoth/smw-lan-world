extends SceneTree

## M25 headless test: Baby Yoshi growth via feeding (Carryable pickup),
## berry rewards (red x10 -> mushroom, pink x2 -> coin cloud, green -> time
## bonus), and the Yoshi Wings berry turning a green Yoshi blue + warping
## the host to Coin Heaven ('sky_bridges') through NetworkManager.

var _frame_count: int = 0
var _ran: bool = false
var _ok: bool = true
var _grew_events: Array = [] # [Node, String] pairs from grew_to_adult

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M25 — ", message)
	_ok = false

func _on_grew_to_adult(adult_yoshi: Node, yoshi_color: String) -> void:
	_grew_events.append([adult_yoshi, yoshi_color])

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript
	var baby_script := load("res://scripts/world/baby_yoshi.gd") as GDScript
	var yoshi_script := load("res://scripts/world/yoshi_mount.gd") as GDScript
	var berry_script := load("res://scripts/world/yoshi_berry.gd") as GDScript
	var stub_script := load("res://tests/stub_network_manager.gd") as GDScript
	if player_script == null or baby_script == null or yoshi_script == null \
			or berry_script == null or stub_script == null:
		_fail("could not load player/baby_yoshi/yoshi_mount/yoshi_berry/stub scripts")
		quit(1)
		return

	var berries: Array = [] # track every spawned berry for cleanup

	# ---------------------------------------------------------------- Baby Yoshi

	var _player := player_script.new() as CharacterBody2D
	root.add_child(_player)
	_player.configure(7, "Tester", Color("#e73b2f"), true)

	var baby := baby_script.new() as CharacterBody2D
	baby.set("yoshi_color", "red")
	baby.grew_to_adult.connect(_on_grew_to_adult)
	root.add_child(baby)

	# Inherits Carryable: the player can pick it up.
	if not bool(baby.call("pick_up", _player, 7)):
		_fail("BabyYoshi should be pickable by the Player (Carryable.pick_up)")
	if String(baby.get("state")) != "carried":
		_fail("Baby Yoshi state should be 'carried' after pickup")

	# Four feeds: still growing (null), counters tick up.
	for i in range(4):
		var r: Variant = baby.call("feed")
		if r != null:
			_fail("feed #%d should return null while still growing" % (i + 1))
	if int(baby.get("eaten_count")) != 4:
		_fail("eaten_count should be 4 after four feeds, got %d" % [int(baby.get("eaten_count"))])

	# Fifth feed grows into an adult YoshiMount with matching color.
	var adult_r: Variant = baby.call("feed")
	if not (adult_r is CharacterBody2D):
		_fail("5th feed should return the adult YoshiMount node, got null")
	else:
		var adult := adult_r as CharacterBody2D
		if String(adult.get("yoshi_color")) != "red":
			_fail("adult Yoshi should inherit yoshi_color 'red', got '" \
					+ String(adult.get("yoshi_color")) + "'")
		if bool(baby.get("is_grown")) != true:
			_fail("baby should be marked grown after the 5th feed")
		if _grew_events.size() != 1 or _grew_events[0][0] != adult \
				or String(_grew_events[0][1]) != "red":
			_fail("grew_to_adult(adult, 'red') should have been emitted once")

	# ---------------------------------------------------------------- Berries

	var yoshi := yoshi_script.new() as CharacterBody2D
	root.add_child(yoshi) # starts 'green'

	# Red berries: the 10th grants the mushroom bonus.
	var red_rewards: Array = []
	for i in range(10):
		var b := berry_script.new() as Area2D
		b.set("berry_type", "red")
		root.add_child(b)
		berries.append(b)
		red_rewards.append(String(b.call("consume_by_yoshi", yoshi)))
	if red_rewards[9] != "mushroom_bonus":
		_fail("10th red berry should grant 'mushroom_bonus', got '" + red_rewards[9] + "'")
	elif red_rewards[0] != "berry_red":
		_fail("1st red berry should grant 'berry_red'")

	# Pink berries: the 2nd grants a coin cloud.
	var pink_first := String(berry_call(berry_script, "pink", yoshi))
	var pink_second := String(berry_call(berry_script, "pink", yoshi))
	if pink_first != "berry_pink" or pink_second != "coin_cloud":
		_fail("2nd pink berry should grant 'coin_cloud', got '" + pink_second + "'")

	# Green berry: time bonus.
	if String(berry_call(berry_script, "green", yoshi)) != "time_bonus_20":
		_fail("green berry should grant 'time_bonus_20'")

	# Yoshi Wings: green Yoshi turns blue and warps the host to Coin Heaven.
	var stub := stub_script.new() as Node
	root.add_child(stub)
	var wings := berry_script.new() as Area2D
	wings.set("berry_type", "yoshi_wings")
	root.add_child(wings)
	berries.append(wings)
	var wing_reward := String(wings.call("consume_by_yoshi", yoshi, stub))
	if wing_reward != "coin_heaven_warp":
		_fail("wings berry should return 'coin_heaven_warp', got '" + wing_reward + "'")
	if String(yoshi.get("yoshi_color")) != "blue":
		_fail("wings berry should turn the Yoshi blue, got '" \
				+ String(yoshi.get("yoshi_color")) + "'")
	var warps: Array = stub.get("warps")
	if warps.size() != 1:
		_fail("NetworkManager.request_area_warp should fire exactly once for Coin Heaven")
	else:
		var warp: Array = warps[0]
		if String(warp[0]) != "sky_bridges" or String(warp[1]) != "default":
			_fail("warp target should be ('sky_bridges', 'default'), got " + str(warp))

	# ---------------------------------------------------------------- Cleanup

	root.remove_child(_player)
	_player.free()
	root.remove_child(baby)
	baby.free()
	root.remove_child(yoshi)
	yoshi.free()
	root.remove_child(stub)
	stub.free()
	for node in berries:
		if is_instance_valid(node):
			root.remove_child(node)
			node.free()

	if _ok:
		print("PASS: M25")
	else:
		print("FAIL: M25 assertions failed")
	quit(0 if _ok else 1)

func berry_call(berry_script: GDScript, type: String, yoshi: Node) -> Variant:
	var b := berry_script.new() as Area2D
	b.set("berry_type", type)
	root.add_child(b)
	return b.call("consume_by_yoshi", yoshi)