extends RefCounted
## Una sola mina de Planta 1, conectada por una derivación natural de la senda oeste.
const Land := preload("res://landscape/valley_data.gd")
const Dungeons := preload("res://scripts/world/dungeons.gd")
const MINE_ID := 101
const TURN := Vector2(-416.0,-254.2)
const SITES := [Vector2(-419.2,-245.1),Vector2(-421.8,-246.3),Vector2(-422.4,-248.7)]
const THEME := {
	"k":"mina","n":"Mina del Pinar","lvl":4,"ent":"roca_valle","rooms":6,
	"mobs":[["gob_gue",3],["gob_exp",2]],"boss":"orco_jefe","bn":"Capataz de la Mina",
	"brar":1,"boss_level":5,"boss_hp":480.,"drop":"hacha_capataz",
}

class Heights extends RefCounted:
	func at(x: float,z: float) -> float:
		return Land.raw(x,z)

static func place(w) -> Dictionary:
	for site:Vector2 in SITES:
		var into := (site - TURN).normalized()
		var result := Dungeons.install_anchored(w,1,MINE_ID,site,into,Heights.new(),THEME)
		if not result.is_empty():
			# No importamos el tablón, altares ni otros POI del mundo original.
			w.set_meta("dng_board",{})
			w.set_meta("dng_altars",[])
			print("VALLE_MINA_LISTA id=",MINE_ID," acceso=",site," salas=",result.rooms.size())
			return result
	push_warning("La Mina del Pinar no encontró un punto apto.")
	return {}
