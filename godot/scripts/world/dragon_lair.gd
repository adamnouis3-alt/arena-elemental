## Guarida del Dragón Negro (petición del usuario, no está en la referencia). Segundo jefe volador,
## kind "dragon_negro" (ref_data.gd). place(w) se llama UNA vez tras worldgen, civs_gen y Landmarks.place.
## Búsqueda determinista sin tiradas de w.rnd (solo las de Mobs.mk_mob): anfitrión e invitados eligen
## el mismo sitio. Queda lejos de la guarida del wyvern y de pueblos, campamentos, ruinas y monumentos.
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Worldgen := preload("res://scripts/world/worldgen.gd")

const KIND := "dragon_negro"
const FAR_FROM_WYVERN := 220.0


static func find_site(w) -> Dictionary:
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
