extends RefCounted
## Escondite en la maleza del valle. berry_bushes.gd deja en el mundo la rejilla `bush_grid`
## ({cell, cells: Vector2i -> índices de w.bushes}); aquí solo se consulta. Sin rejilla (mundo
## original) no hay escondite y todo sigue como antes.
const SNEAK_MUL := 0.4 # agachado dentro de una mata: los animales te notan a esta fracción del alcance
const STAND_MUL := 0.75 # de pie dentro de la mata
const VIS_MUL := 0.5 # trasgos y razas (goblin_ai.vis_of)


static func inside(w, pos: Vector3) -> bool:
	if w == null or not w.has_meta("bush_grid"):
		return false
	var g: Dictionary = w.get_meta("bush_grid")
	var ids = g.cells.get(Vector2i(floori(pos.x / float(g.cell)), floori(pos.z / float(g.cell))))
	if ids == null:
		return false
	for i: int in ids:
		var b: Dictionary = w.bushes[i]
		var r := float(b.s) * 1.12 * 0.92 * 0.85 # el borde ralo no esconde
		if Vector2(float(b.x) - pos.x, float(b.z) - pos.z).length_squared() < r * r and absf(pos.y - float(b.h)) < 1.6:
			return true
	return false


## Multiplicador del alcance con que un animal nota al objetivo q (1 = sin efecto).
static func sense_mul(w, q, sneaking: bool) -> float:
	if q == null or not inside(w, q.pos):
		return 1.0
	return SNEAK_MUL if sneaking else STAND_MUL
