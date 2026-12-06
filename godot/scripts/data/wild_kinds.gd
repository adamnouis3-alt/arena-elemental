## Ajustes de la fauna (petición del usuario, no están en la referencia), instalados por ref_data.gd sobre la
## tabla MOB ya cargada (no se toca el JSON generado):
##   - oso: mucho más grande (sc 1.6: radio 1.92, centro 1.6) y con más vida/daño acordes; montado conserva
##     su tamaño (mount_sc 1, main.gd mountVis);
##   - wyvern: más ligero (sc 0.85); su vuelo más rápido y ágil vive en scripts/sim/flyers.gd;
##   - dragon_negro: mucho más grande (sc 1.8: radio 5.0, centro 3.2) y más duro; aliento de fuego en
##     scripts/sim/dragon_fire.gd.
## Sin preloads: ref_data.gd lo carga dentro de tables().
extends RefCounted

const PATCH := {
	"oso": {"sc": 1.6, "hp": 340, "dmg": 24, "xp": 110, "mount_sc": 1.0},
	"wyvern": {"sc": 0.85},
	"dragon_negro": {"sc": 1.8, "hp": 3400},
}


static func install(t: Dictionary) -> void:
	for k in PATCH:
		if t.MOB.has(k):
			t.MOB[k].merge(PATCH[k], true)
