extends Node3D
## Attach to the root of an inherited scene made from berry_bush.glb
## (or to a parent node that instances it).

signal harvested(amount: int)
signal regrown

@export var regrow_seconds: float = 30.0  ## 0 = never regrow automatically

var _clusters: Array[Node3D] = []
var _regrow_timer: Timer

func _ready() -> void:
	for node in find_children("BerryCluster_*", "MeshInstance3D", true, false):
		_clusters.append(node as Node3D)
	_regrow_timer = Timer.new()
	_regrow_timer.one_shot = true
	_regrow_timer.timeout.connect(regrow)
	add_child(_regrow_timer)

func available_count() -> int:
	return _clusters.filter(func(c: Node3D) -> bool: return c.visible).size()

## Hides up to `count` clusters (-1 = all). Returns how many were picked.
func harvest(count: int = -1) -> int:
	var ripe: Array[Node3D] = _clusters.filter(func(c: Node3D) -> bool: return c.visible)
	ripe.shuffle()
	var picked := ripe.size() if count < 0 else mini(count, ripe.size())
	for i in picked:
		ripe[i].visible = false
	if picked > 0:
		harvested.emit(picked)
		if regrow_seconds > 0.0 and _regrow_timer.is_stopped():
			_regrow_timer.start(regrow_seconds)
	return picked

## Brings back all clusters, each scaling up from its stem.
func regrow() -> void:
	_regrow_timer.stop()
	for cluster in _clusters:
		if cluster.visible:
			continue
		cluster.scale = Vector3.ONE * 0.05
		cluster.visible = true
		create_tween().tween_property(cluster, "scale", Vector3.ONE, 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	regrown.emit()
