extends RefCounted

# The trail is the old western route; all waypoint coordinates use the actual map.
const SCOUT:=Vector2(-128.0,126.0)
const PACK:=Vector2(-367.0,45.0)
const BEAR:=Vector2(245.0,-91.0)
const TRAIL_PINES:=[Vector2(-78.,148.),Vector2(-119.,174.),Vector2(-138.,165.),Vector2(-169.,132.),Vector2(-211.,150.),Vector2(-245.,118.),Vector2(-275.,76.),Vector2(-332.,70.),Vector2(-375.,105.),Vector2(-414.,43.),Vector2(-219.,-377.),Vector2(-190.,-387.)]
const OVERLOOK:=Vector2(-71.0,-405.0)
const CASCADE:=Vector2(-40.0,-370.0)
const CASCADE_LINE:=[Vector2(-43,-395),Vector2(-41.5,-388),Vector2(-40,-380),
	Vector2(-39,-375),Vector2(-38.5,-369.5),Vector2(-40,-363),Vector2(-39.3,-355),
	Vector2(-37.1,-347),Vector2(-36.0,-337),Vector2(-34.5,-329)]

# x,z, footprint radius; hand-shaped soil associations, never on a traversable tread.
const SCREE:=[Vector3(-19,179,13),Vector3(-68,142,12),Vector3(-107,174,11),Vector3(-154,131,19),
	Vector3(-203,144,14),Vector3(-228,100,14),Vector3(-288,115,19),Vector3(-331,73,18),
	Vector3(-386,106,16),Vector3(-409,54,23),Vector3(-521,17,26),Vector3(-548,-53,18),
	Vector3(-590,-119,23),Vector3(-562,-226,17),Vector3(-487,-248,18),Vector3(-412,-360,17),
	Vector3(-228,-389,16),Vector3(-207,-380,15),Vector3(-76,-399,15),Vector3(-165,-382,19),Vector3(-37,-365,26)]
const DEADWOOD:=[Vector2(-26,217),Vector2(-47,163),Vector2(-94,157),Vector2(-124,168),
	Vector2(-190,143),Vector2(-239,91),Vector2(-270,110),Vector2(-312,71),
	Vector2(-366,95),Vector2(-479,21),Vector2(-514,-67),Vector2(-584,-130),
	Vector2(-508,-283),Vector2(-202,-380),Vector2(-80,-394)]

static func zone(p:Vector2) -> String:
	if p.distance_to(OVERLOOK)<22.: return "Mirador del Pinar · Planta 1"
	if p.distance_to(Vector2(-34.,-324.))<17.: return "Poza del Barranco · Planta 1"
	if p.distance_to(CASCADE)<32.: return "Barranco del Agua · Planta 1"
	if p.distance_to(BEAR)<34.: return "Ladera del oso · Planta 1"
	if p.distance_to(PACK)<43.: return "Claro de la manada · Planta 1"
	return ""
