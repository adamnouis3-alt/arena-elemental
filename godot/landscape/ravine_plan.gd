extends RefCounted

# El hombro del barranco permite bajar por terreno firme hasta la repisa occidental.
const ROUTE := [
	Vector2(-117.2645, -405.4015), Vector2(-122, -390), Vector2(-130, -369),
	Vector2(-148, -336), Vector2(-153, -313), Vector2(-153, -308),
	Vector2(-152, -306), Vector2(-151, -304), Vector2(-127, -294),
	Vector2(-109, -294), Vector2(-91, -294), Vector2(-63, -306), Vector2(-47, -325),
]
const OVERLOOK := Vector2(-47, -325)

static func distance_to_tread(point: Vector2) -> float:
	var nearest := INF
	for i in range(1, ROUTE.size()):
		var on_tread := Geometry2D.get_closest_point_to_segment(point, ROUTE[i - 1], ROUTE[i])
		nearest = minf(nearest, point.distance_to(on_tread))
	return nearest
