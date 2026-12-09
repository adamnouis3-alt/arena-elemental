## Guarida del Dragón Negro (petición del usuario, no está en la referencia). Segundo jefe volador,
## kind "dragon_negro" (ref_data.gd). place(w) se llama UNA vez tras worldgen, civs_gen y Landmarks.place.
## Búsqueda determinista sin tiradas de w.rnd (solo las de Mobs.mk_mob): anfitrión e invitados eligen
## el mismo sitio. Petición del usuario: el dragón duerme DETRÁS de la Torre Oscura (al lado opuesto de la plaza, dentro
## de las Tierras Sombrías); si ahí no cabe, se busca como antes lejos del wyvern y de pueblos, campamentos y ruinas.
## place_wyvern(w) lleva la guarida del wyvern a una repisa alta de la montaña más alta (la de la referencia queda en
## worldgen.gd por la prueba de paridad; aquí solo se mueve después, sin tiradas).
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Worldgen := preload("res://scripts/world/worldgen.gd")

const KIND := "dragon_negro"
const FAR_FROM_WYVERN := 220.0


static func find_site(w) -> Dictionary:
	var behind := _behind_tower(w)
	if not behind.is_empty():
		return behind
	return _find_far_site(w)


## Detrás de la torre: en la dirección plaza→torre, a 60-125 m de su centro, dentro de ±50º. Terreno llano a 16 m.
static func _behind_tower(w) -> Dictionary:
	var Tw: Dictionary = Landmarks.tower(w)
	if Tw.is_empty():
		return {}
	var tx := float(Tw.x)
	var tz := float(Tw.z)
	var base := atan2(tx, tz) # de la plaza (0, 0) a la torre
	var poi: Array = Landmarks.pois(w)
	for L in w.lairs:
		poi.append([float(L.x), float(L.z), 60.0, false])
	var lim := Terrain.S / 2 - 40
	var best := {}
	var bs := -1e9
	for ring in 14:
		var d := 62.0 + ring * 5.0
		for ai in 21:
			var a := base + deg_to_rad(-50.0 + ai * 5.0)
			var x := tx + sin(a) * d
			var z := tz + cos(a) * d
			if absf(x) > lim or absf(z) > lim:
				continue
			var h := Terrain.height(x, z)
			var sl := Terrain.slope_at(x, z)
			if h < 2 or h > 70 or sl > 0.35:
				continue
			var ok := true
			for k in 8:
				var hh := Terrain.height(x + sin(k * 0.785) * 16, z + cos(k * 0.785) * 16)
				if hh < 1 or absf(hh - h) > 8:
					ok = false
					break
			if not ok:
				continue
			var clear := 1e9
			for p in poi:
				clear = minf(clear, Vector2(x - p[0], z - p[1]).length() - float(p[2]))
			if clear < 30:
				continue
			# más detrás de la torre (en línea con el eje plaza→torre) y poco empinado
			var s := -absf(rad_to_deg(wrapf(a - base, -PI, PI))) * 0.012 - sl * 8.0 - d * 0.012
			if s > bs:
				bs = s
				best = {"k": KIND, "x": x, "z": z, "h": h}
	return best


static func _find_far_site(w) -> Dictionary:
	var poi: Array = Landmarks.pois(w)
	for L in Landmarks.list(w):
		poi.append([float(L.x), float(L.z), 95.0, true])
	var wy = null
	for L in w.lairs:
		poi.append([float(L.x), float(L.z), 95.0, false]) # las arenas de los jefes no se solapan
		if L.k == "wyvern":
			wy = L
	var best := {}
	var bs := -1e9
	var lim := Terrain.S / 2 - 60
	for ring in 18:
		var d := 120.0 + ring * 10.0
		for ai in 72:
			var a := ai / 72.0 * TAU
			var x := sin(a) * d
			var z := cos(a) * d
			if absf(x) > lim or absf(z) > lim:
				continue
			var h := Terrain.height(x, z)
			if h < 2 or h > 30 or Terrain.slope_at(x, z) > 0.3:
				continue
			var dw := 400.0 if wy == null else Vector2(x - wy.x, z - wy.z).length()
			if dw < FAR_FROM_WYVERN:
				continue
			var ok := true
			for k in 8:
				var hh := Terrain.height(x + sin(k * 0.785) * 16, z + cos(k * 0.785) * 16)
				if hh < 1 or absf(hh - h) > 7:
					ok = false
					break
			if not ok:
				continue
			var clear := 1e9
			for p in poi:
				clear = minf(clear, Vector2(x - p[0], z - p[1]).length() - float(p[2]))
			if clear < 45:
				continue
			var s := minf(dw, 420.0) / 420.0 + minf(clear, 120.0) / 240.0 - Terrain.slope_at(x, z)
			if s > bs:
				bs = s
				best = {"k": KIND, "x": x, "z": z, "h": h}
	return best


static func place(w) -> Dictionary:
	for L in w.lairs:
		if L.k == KIND:
			return L
	var L := find_site(w)
	if L.is_empty():
		push_warning("dragon_lair: no hay sitio para la guarida del Dragón Negro")
		return {}
	w.lairs.append(L)
	Worldgen._clear(w, L.x, L.z, 30, 30, 30)
	for i in 10:
		var a := i / 10.0 * 6.283
		w.cols.add_col_h(L.x + sin(a) * 27, L.z + cos(a) * 27, 1, 5.0) # lair stones (collision.gd heights)
	Mobs.mk_mob(w, KIND, L.x, L.z, KIND)
	return L


const WYV_MIN_H := 42.0 # la repisa queda por encima de esta altura (la cumbre llega a ~100 m)
const WYV_STEP := 6.0


## Lleva la guarida del wyvern a la repisa llana más alta del mapa (la montaña) y lo coloca allí. Sin tiradas de
## w.rnd; llamar justo tras worldgen generate(), antes de civs_gen y de los monumentos. Devuelve la guarida.
static func place_wyvern(w) -> Dictionary:
	var L = null
	for l in w.lairs:
		if l.k == "wyvern":
			L = l
	if L == null:
		return {}
	var best := {}
	var bs := -1e9
	var lim := Terrain.S / 2 - 50
	var gx := -lim
	while gx <= lim:
		var gz := -lim
		while gz <= lim:
			var h := Terrain.height(gx, gz)
			if h >= WYV_MIN_H and h <= 105.0 and Terrain.slope_at(gx, gz) <= 0.30:
				var lo := 1e9
				var hi := -1e9
				for k in 8:
					var hh := Terrain.height(gx + sin(k * 0.785) * 14, gz + cos(k * 0.785) * 14)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
				var ok: bool = hi - lo <= 12.0 and lo > 8.0
				for o in w.lairs:
					if o != L and Vector2(gx - float(o.x), gz - float(o.z)).length() < 130.0:
						ok = false
				for r in w.ruins:
					if Vector2(gx - float(r.x), gz - float(r.z)).length() < 60.0:
						ok = false
				if ok:
					var s: float = h - (hi - lo) * 1.5 - Terrain.slope_at(gx, gz) * 40.0
					if s > bs:
						bs = s
						best = {"x": gx, "z": gz, "h": h}
			gz += WYV_STEP
		gx += WYV_STEP
	if best.is_empty():
		push_warning("dragon_lair: no hay repisa de montaña para el wyvern; se queda en su guarida")
		return L
	for c in w.get_meta("lair_stones_wyvern", []): # los obeliscos viejos dejan de bloquear
		c.off = true
	Worldgen._clear(w, best.x, best.z, 30, 30, 30)
	var stones: Array = []
	for i in 10:
		var a := i / 10.0 * 6.283
		stones.append(w.cols.add_col_h(best.x + sin(a) * 27, best.z + cos(a) * 27, 1, 5.0))
	w.set_meta("lair_stones_wyvern", stones)
	L.x = best.x
	L.z = best.z
	L.h = best.h
	var e = w.find_ent("wyvern")
	if e != null:
		e.home = {"x": best.x, "z": best.z}
		e.pos = Vector3(best.x, Terrain.ground(best.x, best.z), best.z)
	return L
