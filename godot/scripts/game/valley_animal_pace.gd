extends RefCounted
## Model-space speeds; hysteresis avoids restarting clips at a gait boundary.
static func wolf(previous:String,speed:float) -> int:
	if speed < (.095 if previous in ["walk","trot","run"] else .16): return -1
	if speed >= (3.72 if previous=="run" else 4.11): return 2
	if speed >= (1.34 if previous=="trot" or previous=="run" else 1.65): return 1
	return 0

static func bear(previous:String,speed:float) -> int:
	if speed < (.085 if previous in ["walk","run"] else .145): return -1
	return 1 if speed >= (1.18 if previous=="run" else 1.47) else 0

static func blend(previous:String,next:String,body_mass:float) -> float:
	if next==previous: return 0.
	if next=="idle": return lerpf(.20,.29,body_mass)
	if previous=="idle": return lerpf(.13,.21,body_mass)
	if previous in ["walk","trot","run"]: return lerpf(.16,.24,body_mass)
	return .17
