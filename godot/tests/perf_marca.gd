extends Node
## perf_valle.gd: un nodo al principio (process_priority muy bajo) y otro al final (muy alto) de cada fotograma; la
## diferencia es el tiempo de todos los _process de los scripts.
var first := true
var other: Node
var t := 0
var acc := 0.0
var n := 0
func _process(_dt: float) -> void:
	if first: t = Time.get_ticks_usec()
	else:
		acc += (Time.get_ticks_usec() - other.t) / 1000.0
		n += 1
func take() -> float:
	var r := acc / maxf(1.0, float(n))
	acc = 0.0; n = 0
	return r
