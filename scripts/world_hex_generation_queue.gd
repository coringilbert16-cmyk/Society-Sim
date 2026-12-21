extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var pending: Dictionary = {}


func request(cell: Vector2i, active: bool) -> void:
	pending[WorldHexGridScript.cell_id(cell)] = {
		"cell": cell,
		"active": active
	}


func has_request(cell: Vector2i) -> bool:
	return pending.has(WorldHexGridScript.cell_id(cell))


func get_pending_count() -> int:
	return pending.size()


## Return at most max_count nearest requests, providing a directly testable
## per-frame work-budget primitive for the world controller.
func pop_nearest_batch(meeple_centers: Array[Vector2i], max_count: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for _index in range(maxi(0, max_count)):
		var request_data := pop_nearest(meeple_centers)
		if request_data.is_empty():
			break
		result.append(request_data)
	return result


## Remove and return the nearest pending cell. Distances are recalculated
## against current Meeple positions on every call, so moving Meeples reprioritize
## work already waiting in the queue. Ties are stable across runs.
func pop_nearest(meeple_centers: Array[Vector2i]) -> Dictionary:
	if pending.is_empty():
		return {}

	var best_id := ""
	var best_cell := Vector2i.ZERO
	var best_distance := 2147483647
	for id_variant in pending.keys():
		var id := str(id_variant)
		var request_data: Dictionary = pending[id]
		var cell: Vector2i = request_data["cell"]
		var distance := 0
		if not meeple_centers.is_empty():
			distance = 2147483647
			for center in meeple_centers:
				distance = mini(distance, WorldHexGridScript.hex_distance(cell, center))
		if (
			best_id.is_empty()
			or distance < best_distance
			or (
				distance == best_distance
				and (cell.x < best_cell.x or (cell.x == best_cell.x and cell.y < best_cell.y))
			)
		):
			best_id = id
			best_cell = cell
			best_distance = distance

	var result: Dictionary = pending[best_id]
	pending.erase(best_id)
	return result
