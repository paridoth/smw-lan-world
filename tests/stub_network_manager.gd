extends Node

## M25 headless-test stub: records request_area_warp calls in place of the
## NetworkManager autoload (which needs a live ENet peer).

var warps: Array = []

func request_area_warp(target_area_id: String, spawn_name: String = "default") -> void:
	warps.append([target_area_id, spawn_name])