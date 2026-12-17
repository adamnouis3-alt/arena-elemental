extends RefCounted
## Manchas forestales diseñadas, con claros deliberados. Radios X/Z en metros.
const WOODS := [
	{"name":"Pinar de la Ribera", "at":Vector2(-164.,200.), "radius":Vector2(71.,46.), "angle":.12, "seed":57023, "count":114, "wet":true},
	{"name":"Bosque del Alto Oeste", "at":Vector2(-275.,150.), "radius":Vector2(81.,50.), "angle":.26, "seed":63801, "count":122, "wet":true},
	{"name":"Encinar de la Ladera", "at":Vector2(-419.,121.), "radius":Vector2(73.,47.), "angle":-.38, "seed":34297, "count":103, "wet":false},
	{"name":"Pinar del Barranco", "at":Vector2(-216.,-386.), "radius":Vector2(76.,57.), "angle":.32, "seed":78731, "count":104, "wet":false},
]
const GLADE := Vector2(-380.,76.)

static func enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	return not args.has("--bosque-base") and not args.has("--cobertura-base") and not args.has("--flora-base")

static func zone_cover(point: Vector2, wood: Dictionary) -> float:
	var delta: Vector2 = point-wood.at
	if absf(delta.x)>108. or absf(delta.y)>100.: return 0.
	var radii: Vector2 = wood.radius
	var v := delta.rotated(float(wood.angle))/radii
	var edge := v.length()
	# Pequeñas entrantes rompen las elipses sin una cuadrícula ni discontinuidades.
	var shape := edge+.067*sin(point.x*.13+point.y*.096)+.038*sin(point.x*.242-point.y*.101)
	return (1.-smoothstep(.69,1.08,shape))*smoothstep(27.,43.,point.distance_to(GLADE))

static func cover(point: Vector2) -> float:
	if point.x>-75. or point.x<-520. or (point.y<52. and point.y>-298.) or point.y>280. or point.y<-480.:
		return 0.
	var density := 0.
	for wood: Dictionary in WOODS:
		density = maxf(density,zone_cover(point,wood))
	return density
