extends RefCounted
## Shared world-space to chunk-space conversions.
## Chunks are addressed on the X/Z plane and use signed integer coordinates.

const DEFAULT_CHUNK_SIZE_METRES: float = 16.0


static func world_to_chunk(position: Vector3, chunk_size: float = DEFAULT_CHUNK_SIZE_METRES) -> Vector2i:
	if chunk_size <= 0.0:
		push_error("Chunk size must be greater than zero.")
		return Vector2i.ZERO
	return Vector2i(
		floori(position.x / chunk_size),
		floori(position.z / chunk_size)
	)


static func chunk_origin(chunk: Vector2i, chunk_size: float = DEFAULT_CHUNK_SIZE_METRES) -> Vector2:
	return Vector2(float(chunk.x) * chunk_size, float(chunk.y) * chunk_size)


static func chunk_center(chunk: Vector2i, chunk_size: float = DEFAULT_CHUNK_SIZE_METRES) -> Vector2:
	var origin := chunk_origin(chunk, chunk_size)
	return origin + Vector2.ONE * (chunk_size * 0.5)


## Returns chunks whose X/Z rectangles intersect a circle around a world position.
## This avoids loading the corners of a square neighborhood when they are outside
## a Meeple's actual interest radius.
static func chunks_intersecting_circle(
	center: Vector3,
	radius: float,
	chunk_size: float = DEFAULT_CHUNK_SIZE_METRES
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if chunk_size <= 0.0 or radius < 0.0:
		return result

	var minimum := world_to_chunk(
		Vector3(center.x - radius, 0.0, center.z - radius),
		chunk_size
	)
	var maximum := world_to_chunk(
		Vector3(center.x + radius, 0.0, center.z + radius),
		chunk_size
	)
	for chunk_z in range(minimum.y, maximum.y + 1):
		for chunk_x in range(minimum.x, maximum.x + 1):
			var chunk := Vector2i(chunk_x, chunk_z)
			var origin := chunk_origin(chunk, chunk_size)
			var closest := Vector2(
				clampf(center.x, origin.x, origin.x + chunk_size),
				clampf(center.z, origin.y, origin.y + chunk_size)
			)
			var center_xz := Vector2(center.x, center.z)
			if center_xz.distance_squared_to(closest) <= radius * radius:
				result.append(chunk)
	return result
