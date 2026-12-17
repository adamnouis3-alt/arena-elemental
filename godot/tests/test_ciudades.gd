## Ciudades de la planta 2 (plantas/ciudades.gd, game/ciudad_visual.gd): casas con interior sacadas de Blender.
## El jugador anda de verdad (player_sim.gd): entra por la puerta, no atraviesa los muros, sube la escalera al
## piso de arriba y no se cae por la ventana. También la rejilla de ciudad de collision.gd y el glTF.
## Deja siempre Terrain.planta = 1.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Plantas := preload("res://scripts/world/plantas.gd")
const Ciudades := preload("res://scripts/world/plantas/ciudades.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")

const DT := 1.0 / 60.0


func run(h) -> void:
	Terrain.planta = 2
	_giros(h)
	for k in 4: # la misma casa con los cuatro giros
		_casa(h, k)
	_variantes(h)
	_visual(h)
	_ciudades(h)
	Terrain.planta = 1
	h.finished = true


func _giros(h) -> void:
	for k in 4:
		var p := Ciudades.rot(k, 1.5, -2.0)
		var q := Ciudades.unrot(k, p.x, p.y)
		h.near(q.x, 1.5, 1e-6, "giro %d: ida y vuelta (x)" % k)
		h.near(q.y, -2.0, 1e-6, "giro %d: ida y vuelta (z)" % k)
	h.eq(Ciudades.rot(1, 0, 1), Vector2(1, 0), "giro 1: el frente (+Z) mira a +X, como rotation.y = 90°")


func _mundo(k: int) -> Array:
	var w = World.new(Plantas.seed_of(2), false)
	w.spawning = false
	w.playing = true
	w.day_t = 0.3
	PlayerSim._last_space = -1e9
	# en la plaza llana del centro (sin el gólem: aquí no se llama a Plantas.place)
	var c := {"v": "tienda_a", "clan": "norte", "x": 0.0, "z": 12.0, "y": Terrain.ground(0.0, 12.0), "rot": k}
	return [w, c]


## Anda hacia `to` (solo en horizontal) hasta llegar o hasta `secs`. Devuelve la distancia que queda.
func _walk(w, to: Vector3, secs: float) -> float:
	var P = w.P
	for i in int(secs * 5.0 / DT): # a pie se anda despacio (1,15 m/s): cinco veces más tiempo
		var d := Vector2(to.x - P.pos.x, to.z - P.pos.z)
		if d.length() < 0.35:
			break
		P.yaw = atan2(d.x, d.y)
		w.input.fw = 1.0
		w.sim(DT)
	w.input.fw = 0.0
	for i in 20:
		w.sim(DT)
	return Vector2(to.x - P.pos.x, to.z - P.pos.z).length()


func _casa(h, k: int) -> void:
	var r := _mundo(k)
	var w = r[0]
	var c: Dictionary = r[1]
	h.ok(Ciudades.place_house(w, c), "giro %d: la casa se coloca" % k)
	h.ok(not w.cols.cboxes.is_empty() and w.cols.boxes.is_empty(), "giro %d: sus muros van a la rejilla de ciudad, no a las construcciones" % k)
	var puerta: Vector3 = Ciudades.point(c, "puerta")
	var fondo: Vector3 = Ciudades.point(c, "fondo")
	var esc: Vector3 = Ciudades.point(c, "escalera")
	var arriba: Vector3 = Ciudades.point(c, "arriba")
	var P = w.P
	# fuera, en la calle (el terreno queda por debajo: de pie en el suelo de la casa no, en la calle sí)
	P.pos = Vector3(puerta.x, w.ground_at(puerta.x, puerta.z, 100.0), puerta.z)
	P.on_ground = true
	# 1. entra por la puerta y llega al fondo del pasillo de tierra, sobre el zócalo
	var left := _walk(w, fondo, 6.0)
	h.ok(left < 0.6, "giro %d: entra por la puerta y llega al fondo (le faltan %.2f m)" % [k, left])
	h.near(P.pos.y, c.y + 0.3, 0.08, "giro %d: anda sobre el suelo de la casa (y %.2f)" % [k, P.pos.y])
	# 2. los muros: andar hacia un lado y hacia atrás no saca de la casa
	var D: Dictionary = Ciudades.data()[c.v]
	var half := Vector2(float(D.w) / 2.0, float(D.d) / 2.0)
	for dir in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]:
		P.pos = fondo
		P.vel = Vector3.ZERO
		var dw := Ciudades.rot(k, dir.x * 20.0, dir.y * 20.0)
		_walk(w, fondo + Vector3(dw.x, 0, dw.y), 2.5)
		var l := Ciudades.unrot(k, P.pos.x - c.x, P.pos.z - c.z)
		h.ok(absf(l.x) < half.x - 0.1 and absf(l.y) < half.y - 0.1, "giro %d: el muro %s para al jugador (%.2f, %.2f)" % [k, str(dir), l.x, l.y])
	# 3. de lado, contra el muro, sin atravesarlo desde fuera
	P.pos = Vector3(puerta.x, w.ground_at(puerta.x, puerta.z, 100.0), puerta.z)
	var lado := Ciudades.rot(k, -half.x - 1.0, 0.0)
	var lejos := Ciudades.rot(k, half.x + 1.0, 0.0)
	P.pos = Vector3(c.x + lado.x, w.ground_at(c.x + lado.x, c.z + lado.y, 100.0), c.z + lado.y)
	_walk(w, Vector3(c.x + lejos.x, 0, c.z + lejos.y), 3.0)
	var lw := Ciudades.unrot(k, P.pos.x - c.x, P.pos.z - c.z)
	h.ok(lw.x < -half.x + 0.05, "giro %d: desde fuera el muro lateral no se atraviesa (x %.2f)" % [k, lw.x])
	# 4. escalera: del pie al piso de arriba
	P.pos = esc
	P.vel = Vector3.ZERO
	P.on_ground = true
	var up_left := _walk(w, arriba, 6.0)
	h.ok(up_left < 0.6, "giro %d: sube la escalera (le faltan %.2f m)" % [k, up_left])
	h.near(P.pos.y, arriba.y, 0.08, "giro %d: está en el piso de arriba (y %.2f)" % [k, P.pos.y])
	# 5. arriba, la fachada no deja caer a la calle
	var fuera := Ciudades.rot(k, 0.0, half.y + 5.0)
	_walk(w, Vector3(c.x + fuera.x, 0, c.z + fuera.y), 3.0)
	h.ok(P.pos.y > arriba.y - 0.1, "giro %d: el muro de arriba no deja caer a la calle (y %.2f)" % [k, P.pos.y])
	# 5b. y vuelve a bajar (informe del jugador: «se puede subir pero no bajar»)
	P.pos = arriba
	P.vel = Vector3.ZERO
	P.on_ground = true
	var down_left := _walk(w, esc, 6.0)
	h.ok(down_left < 0.6, "giro %d: baja la escalera (le faltan %.2f m)" % [k, down_left])
	h.near(P.pos.y, esc.y, 0.08, "giro %d: ha vuelto abajo (y %.2f)" % [k, P.pos.y])
	# 7. voltereta (C) contra los muros, también a 30 fps: no los atraviesa
	for fps in [60.0, 30.0, 20.0]:
		for dir in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]:
			P.pos = fondo
			P.vel = Vector3.ZERO
			P.on_ground = true
			P.dash_cd = 0.0
			P.st = 100.0
			var dw := Ciudades.rot(k, dir.x, dir.y)
			P.yaw = atan2(dw.x, dw.y)
			w.input.fw = 1.0
			for i in int(fps * 1.2):
				if i % int(fps * 0.4) == 0: # tres volteretas seguidas contra el muro
					P.dash_cd = 0.0
					P.st = 100.0
					PlayerSim.dash(w)
				w.sim(1.0 / fps)
			w.input.fw = 0.0
			var l := Ciudades.unrot(k, P.pos.x - c.x, P.pos.z - c.z)
			h.ok(absf(l.x) < half.x - 0.1 and absf(l.y) < half.y - 0.1, "giro %d, %d fps: la voltereta hacia %s no atraviesa el muro (%.2f, %.2f)" % [k, int(fps), str(dir), l.x, l.y])
	# 8. los postes de la fachada son sólidos: de fuera, andar contra uno no lo atraviesa
	var poste = Ciudades.point(c, "poste")
	if poste != null:
		var ante := Ciudades.rot(k, 0.0, 1.5)
		P.pos = Vector3(poste.x + ante.x, w.ground_at(poste.x + ante.x, poste.z + ante.y, 100.0), poste.z + ante.y)
		P.vel = Vector3.ZERO
		var tras := Ciudades.rot(k, 0.0, -1.5)
		_walk(w, Vector3(poste.x + tras.x, 0, poste.z + tras.y), 2.0)
		var lp := Ciudades.unrot(k, P.pos.x - poste.x, P.pos.z - poste.z)
		h.ok(lp.y > 0.2, "giro %d: el poste de la fachada no se atraviesa (%.2f)" % [k, lp.y])
	else:
		h.ok(false, "giro %d: la tienda tiene el punto «poste»" % k)
	# 6. el mercader tiene su sitio dentro, tras el mostrador
	var m = Ciudades.point(c, "mercader")
	h.ok(m != null and Ciudades.unrot(k, m.x - c.x, m.z - c.z).length() < half.length(), "giro %d: sitio del mercader dentro de la tienda" % k)


## Todas las variantes: se entra hasta el fondo, y las de dos pisos se suben y se bajan.
func _variantes(h) -> void:
	h.ok(Ciudades.data().size() >= 8, "casas.json tiene las variantes (%d)" % Ciudades.data().size())
	for v in Ciudades.data():
		if not "_" in String(v): # las piezas (muralla, castillo…) van en _ciudades
			continue
		var r := _mundo(0)
		var w = r[0]
		var c: Dictionary = r[1]
		c.v = v
		Ciudades.place_house(w, c)
		var P = w.P
		var puerta: Vector3 = Ciudades.point(c, "puerta")
		var fondo: Vector3 = Ciudades.point(c, "fondo")
		P.pos = Vector3(puerta.x, w.ground_at(puerta.x, puerta.z, 100.0), puerta.z)
		var left := _walk(w, fondo, 6.0)
		h.ok(left < 0.6, "%s: se entra hasta el fondo (le faltan %.2f m)" % [v, left])
		var esc = Ciudades.point(c, "escalera")
		if esc == null:
			continue
		var arriba: Vector3 = Ciudades.point(c, "arriba")
		P.pos = esc
		P.vel = Vector3.ZERO
		_walk(w, arriba, 6.0)
		h.near(P.pos.y, arriba.y, 0.08, "%s: se sube al piso de arriba (y %.2f)" % [v, P.pos.y])
		_walk(w, esc, 6.0)
		h.near(P.pos.y, esc.y, 0.08, "%s: y se vuelve a bajar (y %.2f)" % [v, P.pos.y])


## Las tres ciudades de verdad (planta2.gd CITIES) en el mapa básico: cuántas casas, nada encima de nada,
## se entra por la puerta, la muralla no se atraviesa y se sube por la escalera del castillo.
func _ciudades(h) -> void:
	h.eq(Terrain.S, 640.0, "la planta 2 mide 640 m de lado")
	var P2 = Terrain.Planta2
	var w = World.new(Plantas.seed_of(2), true)
	P2.place(w)
	w.spawning = false
	w.playing = true
	w.day_t = 0.3
	var all: Array = Ciudades.list(w)
	for C in P2.CITIES:
		var mine := all.filter(func(it): return it.clan == C.clan)
		var n := {}
		for it in mine:
			var k := "casa" if "_" in String(it.v) else String(it.v)
			n[k] = n.get(k, 0) + 1
		h.ok(n.get("casa", 0) >= (50 if C.clan == "norte" else 70), "%s: casas (%d)" % [C.clan, n.get("casa", 0)])
		h.eq([n.get("puerta", 0), n.get("torre", 0), n.get("castillo", 0), n.get("muralla", 0)], [4, 4, 1, 40], "%s: 4 puertas, 4 torreones, castillo y 40 tramos de muralla" % C.clan)
		h.ok(n.get("puesto", 0) >= 4 and n.get("farol", 0) >= 20, "%s: mercado (%d puestos) y faroles (%d)" % [C.clan, n.get("puesto", 0), n.get("farol", 0)])
		# nada encima de nada (menos la muralla, que se toca con sus torreones y puertas)
		var rects: Array = []
		for it in mine:
			if String(it.v) in ["muralla", "puerta", "torre"]:
				continue
			var e := Ciudades.ext(String(it.v))
			rects.append([Ciudades.rect(it, e[0] + 0.05, e[1] - 0.05, e[2] + 0.05, e[3] - 0.05), String(it.v)])
		var over := 0
		var ej := ""
		for i in rects.size():
			for j in range(i + 1, rects.size()):
				var a: Array = rects[i][0]
				var b: Array = rects[j][0]
				if a[0] < b[1] and b[0] < a[1] and a[2] < b[3] and b[2] < a[3]:
					over += 1
					ej = "%s / %s" % [rects[i][1], rects[j][1]]
		h.eq(over, 0, "%s: ninguna casa o pieza se monta sobre otra %s" % [C.clan, ej])
		var trees := 0
		for t in w.trees:
			if not t.removed and P2.in_city(t.x, t.z, 0.0):
				trees += 1
		h.eq(trees, 0, "%s: sin árboles dentro de la muralla" % C.clan)
	# andar: en la ciudad del este (sin canal)
	var C: Dictionary = P2.CITIES[1]
	var Wl := float(C.A) + 2.0
	var P = w.P
	var at := func(u: float, v: float) -> Vector3:
		var p := Ciudades.city_xz(C, u, v)
		return Vector3(p.x, w.ground_at(p.x, p.y, 100.0), p.y)
	var local := func() -> Vector2: # (u, v) del jugador
		return Vector2(P.pos.x - C.x, P.pos.z - C.z) if int(C.eje) == 0 else Vector2(P.pos.z - C.z, P.pos.x - C.x)
	P.pos = at.call(Wl + 9.0, 0.0)
	P.vel = Vector3.ZERO
	var left := _walk(w, at.call(Wl - 12.0, 0.0), 12.0)
	h.ok(left < 0.6, "este: se entra por la puerta de la muralla (le faltan %.2f m)" % left)
	P.pos = at.call(Wl + 9.0, 40.0)
	P.vel = Vector3.ZERO
	_walk(w, at.call(Wl - 12.0, 40.0), 8.0)
	h.ok(local.call().x > Wl, "este: la muralla no se atraviesa (u %.2f)" % local.call().x)
	for fps in [60.0, 20.0]:
		P.pos = at.call(Wl + 9.0, 40.0)
		P.vel = Vector3.ZERO
		P.on_ground = true
		var d := Ciudades.city_dir(C, "u", -1)
		P.yaw = atan2(d.x, d.y)
		w.input.fw = 1.0
		for i in int(fps * 2.0):
			if i % int(fps * 0.4) == 0:
				P.dash_cd = 0.0
				P.st = 100.0
				PlayerSim.dash(w)
			w.sim(1.0 / fps)
		w.input.fw = 0.0
		h.ok(local.call().x > Wl, "este, %d fps: la voltereta no atraviesa la muralla (u %.2f)" % [int(fps), local.call().x])
	# castillo: de la entrada, escalera arriba hasta la explanada de piedra
	var cas: Dictionary = all.filter(func(it): return it.clan == C.clan and it.v == "castillo")[0]
	var ent: Vector3 = Ciudades.point(cas, "entrada")
	var top := Ciudades.rot(int(cas.rot), 0.0, 10.0)
	P.pos = Vector3(ent.x, w.ground_at(ent.x, ent.z, 100.0), ent.z)
	P.vel = Vector3.ZERO
	P.on_ground = true
	_walk(w, Vector3(cas.x + top.x, 0, cas.z + top.y), 12.0)
	h.near(P.pos.y, float(C.y) + 8.0, 0.15, "este: se sube la escalera del castillo hasta la explanada (y %.2f)" % (P.pos.y - float(C.y)))
	# y no se entra en la torre (maciza)
	_walk(w, Vector3(cas.x, 0, cas.z), 3.0)
	var lt := Ciudades.unrot(int(cas.rot), P.pos.x - cas.x, P.pos.z - cas.z)
	h.ok(lt.y > 8.9, "este: la torre del castillo para al jugador (%.2f)" % lt.y)


func _visual(h) -> void:
	h.ok(ResourceLoader.exists("res://assets/ciudades/norte_tienda_a.gltf"), "el glTF de la tienda del Norte está importado")
	var w = World.new(Plantas.seed_of(2), false)
	var c := {"v": "tienda_a", "clan": "norte", "x": 0.0, "z": 0.0, "y": 0.0, "rot": 1}
	Ciudades.place_house(w, c)
	var v = load("res://scripts/game/ciudad_visual.gd").build(w)
	h.eq(v.houses, 1, "una casa dibujada")
	var ext := 0
	var inn := 0
	for mi in v.find_children("*", "MeshInstance3D", true, false):
		if is_equal_approx(mi.visibility_range_end, 45.0):
			inn += 1
		else:
			ext += 1
	h.ok(ext >= 1 and inn >= 1, "exterior siempre a la vista e interior solo de cerca (%d / %d)" % [ext, inn])
	v.free()
