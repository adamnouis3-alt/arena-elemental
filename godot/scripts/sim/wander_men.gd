## Hombres sin hogar (petición del usuario: sin Salón de la Colina, los hombres vagan libres): hasta BANDS
## cuadrillas, un caballero con cuatro soldados, que aparecen cerca del jugador, caminan de un sitio a otro y
## pelean con las razas enemigas que se crucen. Usa las compañías de la hueste (human_army.gd): o.army las pone
## contra las cinco razas. Solo el anfitrión y solo con w.armies. No se guardan.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const HA := preload("res://scripts/sim/human_army.gd")
const Coop := preload("res://scripts/net/coop.gd")

const BANDS := 2
const KINDS := ["caballero_colina", "soldado_colina", "soldado_colina", "soldado_colina", "arquero_colina"]
const WAIT := 12.0 # s entre una cuadrilla y la siguiente
const LEG := 70.0 # m de cada tramo del paseo


static func st(w) -> Dictionary:
	if not w.has_meta("wander_men"):
		w.set_meta("wander_men", {"cd": 5.0, "n": 0, "ids": []})
	return w.get_meta("wander_men")


static func tick(w, dt: float) -> void:
	if not Coop.auth(w) or w.P.adm.noai:
		return
	var s := st(w)
	var rw = HA._rw()
	var groups: Dictionary = rw.st(w).get_or_add("army", {})
	for id in (s.ids as Array).duplicate():
		var mine: Array = rw.members(w, String(id))
		if mine.is_empty() or not rw.near_player(w, mine[0].pos.x, mine[0].pos.z, HA.GONE_R):
			for o in mine:
				HA._mobs().remove_ent(w, o)
			groups.erase(String(id))
			s.ids.erase(id)
			continue
		var g: Dictionary = groups.get(String(id), {})
		if g.is_empty():
			continue
		var p: Vector3 = mine[0].pos
		var wp: Vector2 = g.pts[0]
		g.t = float(g.get("t", 0.0)) + dt
		if int(g.wi) > 0 or JS.hypot(wp.x - p.x, wp.y - p.z) < 6.0 or float(g.t) > 60.0: # llegó (o no puede): otro rumbo
			_head(g, p, int(s.n) + int(g.t * 7.0))
			s.n = int(s.n) + 1
	s.cd = float(s.cd) - dt
	if (s.ids as Array).size() >= BANDS or float(s.cd) > 0 or not w.spawning:
		return
	s.cd = WAIT
	s.n = int(s.n) + 1
	var at = HA.find_site(w, int(s.n) + 3)
	if at == null:
		return
	var id := "vaga%d" % int(s.n)
	var g := HA._group(w, id, "hueste", at.x, at.y, at.z)
	var lvl: int = int(w.P.adm.ml) if w.P.adm.ml else HA._mobs().zone_lvl(w, at.x, at.y)
	HA._line(w, g, KINDS, at.x, at.y, lvl)
	_head(g, Vector3(at.x, 0, at.y), int(s.n))
	s.ids.append(id)


## Siguiente tramo: un rumbo repartido por el número de turno, sin salirse del mapa ni cruzar la plaza.
static func _head(g: Dictionary, from: Vector3, n: int) -> void:
	var half: float = HA.Terrain.HALF - 60.0
	var a := float((n * 131) % 360) * PI / 180.0
	var to := Vector2(clampf(from.x + sin(a) * LEG, -half, half), clampf(from.z + cos(a) * LEG, -half, half))
	if to.length() < HA.Terrain.PLAZA + 20.0:
		to = Vector2(from.x - sin(a) * LEG, from.z - cos(a) * LEG)
	g.pts = [to]
	g.wi = 0
	g.t = 0.0
