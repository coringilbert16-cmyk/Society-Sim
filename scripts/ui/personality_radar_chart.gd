extends Control

const TRAIT_IDS := [
	"sociability",
	"agreeableness",
	"assertiveness",
	"aggressiveness",
	"risk_tolerance",
	"patience",
	"persistence",
	"generosity",
	"selfishness"
]
const TRAIT_LABELS := [
	"Sociability",
	"Agreeableness",
	"Assertiveness",
	"Aggressiveness",
	"Risk Tolerance",
	"Patience",
	"Persistence",
	"Generosity",
	"Selfishness"
]
const GRID_COLOR := Color(0.48, 0.55, 0.62, 0.42)
const AXIS_COLOR := Color(0.55, 0.62, 0.68, 0.48)
const PROFILE_COLOR := Color(0.25, 0.78, 0.88, 0.24)
const PROFILE_LINE_COLOR := Color(0.34, 0.86, 0.96, 0.98)
const TEXT_COLOR := Color(0.88, 0.91, 0.94, 0.96)

var trait_values: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(310.0, 225.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_traits(values: Dictionary) -> void:
	trait_values = values.duplicate()
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var font_size := 10
	var center := Vector2(size.x * 0.5, 103.0)
	var radius := minf(66.0, (size.x - 116.0) * 0.5)
	if radius < 45.0:
		radius = 45.0
	var count := TRAIT_IDS.size()
	for ring in range(1, 5):
		var ring_radius := radius * float(ring) / 4.0
		var ring_points := PackedVector2Array()
		for index in range(count):
			ring_points.append(_axis_point(center, ring_radius, index))
		ring_points.append(ring_points[0])
		draw_polyline(ring_points, GRID_COLOR, 1.0, true)
	for index in range(count):
		var end_point := _axis_point(center, radius, index)
		draw_line(center, end_point, AXIS_COLOR, 1.0, true)
	var profile_points := PackedVector2Array()
	for index in range(count):
		var value := clampf(float(trait_values.get(TRAIT_IDS[index], 50.0)), 0.0, 100.0)
		profile_points.append(_axis_point(center, radius * value / 100.0, index))
	draw_colored_polygon(profile_points, PROFILE_COLOR)
	var closed_points := profile_points.duplicate()
	closed_points.append(profile_points[0])
	draw_polyline(closed_points, PROFILE_LINE_COLOR, 2.4, true)
	for index in range(count):
		var point := profile_points[index]
		draw_circle(point, 3.0, PROFILE_LINE_COLOR)
		var label_point := _axis_point(center, radius + 23.0, index)
		var label: String = TRAIT_LABELS[index]
		var label_width := 100.0
		var label_position := label_point - Vector2(label_width * 0.5, -2.0)
		if index == 0:
			label_position.y += 1.0
		draw_string(font, label_position, label, HORIZONTAL_ALIGNMENT_CENTER, label_width, font_size, TEXT_COLOR)
		var value_text := "%d" % roundi(float(trait_values.get(TRAIT_IDS[index], 50.0)))
		draw_string(font, label_position + Vector2(0.0, 12.0), value_text, HORIZONTAL_ALIGNMENT_CENTER, label_width, 10, PROFILE_LINE_COLOR)
	draw_string(font, Vector2(center.x - 64.0, center.y + radius + 39.0), "PERSONALITY  •  0–100", HORIZONTAL_ALIGNMENT_CENTER, 128.0, 9, Color(0.65, 0.7, 0.76, 0.8))


func _axis_point(center: Vector2, distance: float, index: int) -> Vector2:
	var angle := -PI * 0.5 + TAU * float(index) / float(TRAIT_IDS.size())
	return center + Vector2(cos(angle), sin(angle)) * distance
