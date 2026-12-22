extends RefCounted
## Canonical flat-top hex grid used for world identity and discovery.
## Coordinates are axial (q, r), matching the terrain mesh's staggered layout.

const HEX_WIDTH_METRES: float = 1.0 / 3.0
const HEX_RADIUS_METRES: float = HEX_WIDTH_METRES / sqrt(3.0)
const HEX_X_STEP_METRES: float = HEX_RADIUS_METRES * 1.5
const HEX_Z_STEP_METRES: float = HEX_WIDTH_METRES

const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(1, -1),
	Vector2i(0, -1),
	Vector2i(-1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1)
]


static func cell_id(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(
		float(cell.x) * HEX_X_STEP_METRES,
		float(cell.y) * HEX_Z_STEP_METRES + float(cell.x) * HEX_Z_STEP_METRES * 0.5
	)


## Convert a world-space X/Z position to its nearest canonical axial cell.
## Cube-coordinate rounding gives deterministic results on shared boundaries.
static func world_to_hex(position: Vector3) -> Vector2i:
	var fractional_q := position.x / HEX_X_STEP_METRES
	var fractional_r := position.z / HEX_Z_STEP_METRES - fractional_q * 0.5
	var fractional_s := -fractional_q - fractional_r

	var rounded_q := roundi(fractional_q)
	var rounded_r := roundi(fractional_r)
	var rounded_s := roundi(fractional_s)

	var q_error := absf(float(rounded_q) - fractional_q)
	var r_error := absf(float(rounded_r) - fractional_r)
	var s_error := absf(float(rounded_s) - fractional_s)
	if q_error > r_error and q_error > s_error:
		rounded_q = -rounded_r - rounded_s
	elif r_error > s_error:
		rounded_r = -rounded_q - rounded_s

	return Vector2i(rounded_q, rounded_r)


static func hex_distance(a: Vector2i, b: Vector2i) -> int:
	var dq := a.x - b.x
	var dr := a.y - b.y
	return maxi(absi(dq), maxi(absi(dr), absi(dq + dr)))


static func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset in NEIGHBOR_OFFSETS:
		result.append(cell + offset)
	return result


## Returns every cell at or within the requested axial hex distance.
static func hex_footprint(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if radius < 0:
		return result
	for dq in range(-radius, radius + 1):
		var minimum_dr := maxi(-radius, -dq - radius)
		var maximum_dr := mini(radius, -dq + radius)
		for dr in range(minimum_dr, maximum_dr + 1):
			result.append(center + Vector2i(dq, dr))
	return result
