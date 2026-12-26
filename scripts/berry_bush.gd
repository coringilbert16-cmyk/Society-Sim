extends Node3D
## Harvestable berry clusters on the Blender-authored bush model.
## The world-state store persists this controller's harvest state on cell eviction.

signal harvested(amount: int)
signal regrown

@export var regrow_seconds: float = 30.0

var _clusters: Array[Node3D] = []
var _regrow_timer: Timer
var _regrow_at_unix: int = 0


func _ready() -> void:
	_clusters.clear()
	for node in find_children("BerryCluster_*", "MeshInstance3D", true, false):
		_clusters.append(node as Node3D)
	_regrow_timer = Timer.new()
	_regrow_timer.one_shot = true
	_regrow_timer.timeout.connect(regrow)
	add_child(_regrow_timer)


func available_count() -> int:
	var count := 0
	for cluster in _clusters:
		if is_instance_valid(cluster) and cluster.visible:
			count += 1
	return count


func harvest(count: int = -1) -> int:
	var ripe: Array[Node3D] = []
	for cluster in _clusters:
		if is_instance_valid(cluster) and cluster.visible:
			ripe.append(cluster)
	ripe.shuffle()
	var picked := ripe.size() if count < 0 else mini(count, ripe.size())
	for index in range(picked):
		ripe[index].visible = false
	if picked > 0:
		_start_regrow_timer()
		harvested.emit(picked)
	return picked


func harvest_cluster(cluster: Node3D) -> bool:
	if cluster == null or not is_instance_valid(cluster):
		return false
	if not _clusters.has(cluster) or not cluster.visible:
		return false
	cluster.visible = false
	_start_regrow_timer()
	harvested.emit(1)
	return true


func _start_regrow_timer() -> void:
	if regrow_seconds <= 0.0 or not _regrow_timer.is_stopped():
		return
	_regrow_at_unix = int(Time.get_unix_time_from_system() + regrow_seconds)
	_regrow_timer.start(regrow_seconds)


func get_harvest_state() -> Dictionary:
	var hidden_clusters: Array[String] = []
	for cluster in _clusters:
		if is_instance_valid(cluster) and not cluster.visible:
			hidden_clusters.append(str(cluster.name))
	return {
		"hidden_clusters": hidden_clusters,
		"regrow_at_unix": _regrow_at_unix
	}


func restore_harvest_state(state: Dictionary) -> void:
	if _regrow_timer == null:
		return
	var hidden_lookup: Dictionary = {}
	for cluster_name in state.get("hidden_clusters", []):
		hidden_lookup[str(cluster_name)] = true
	for cluster in _clusters:
		if is_instance_valid(cluster):
			cluster.visible = not hidden_lookup.has(str(cluster.name))
	_regrow_at_unix = int(state.get("regrow_at_unix", 0))
	_regrow_timer.stop()
	if available_count() == _clusters.size():
		_regrow_at_unix = 0
		return
	if regrow_seconds <= 0.0 or _regrow_at_unix <= 0:
		return
	var remaining := float(_regrow_at_unix) - Time.get_unix_time_from_system()
	if remaining <= 0.0:
		regrow()
	else:
		_regrow_timer.start(remaining)


func regrow() -> void:
	if _regrow_timer != null:
		_regrow_timer.stop()
	_regrow_at_unix = 0
	for cluster in _clusters:
		if not is_instance_valid(cluster) or cluster.visible:
			continue
		cluster.scale = Vector3.ONE * 0.05
		cluster.visible = true
		create_tween().tween_property(cluster, "scale", Vector3.ONE, 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	regrown.emit()
