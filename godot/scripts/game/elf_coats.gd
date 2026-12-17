## Ropa de la elfa (hechicera, assets/elf_sorc): "" = la túnica oscura de siempre; "elfica" = verde bosque con ribetes
## dorados y runas de luz cálida (texturas de tools/sorc_coat_elfica.py en assets/elf_sorc/coats/).
extends RefCounted

const DIR := "res://assets/elf_sorc/coats/"
const COATS := {"elfica": {"Sorc_Robe_v2": "elfica_robe", "Sorc_Drape": "elfica_drape"}}
const GLOW := 0.9 # las runas brillan menos que el violeta


static func available(coat: String) -> bool:
	return COATS.has(coat) and ResourceLoader.exists(DIR + "elfica_robe_albedo.jpg")


## Cambia las texturas de la túnica y el manto del modelo `m` (la raíz del GLB). Devuelve false si no hay tal ropa.
static func apply(m: Node, coat: String) -> bool:
	if not available(coat):
		return false
	var map: Dictionary = COATS[coat]
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var base := (mi as MeshInstance3D).mesh.surface_get_material(i) as BaseMaterial3D
			if base == null or not map.has(base.resource_name):
				continue
			var own := base.duplicate() as BaseMaterial3D # el material del GLB se comparte: cada elfa lleva el suyo
			var pre: String = map[base.resource_name]
			own.albedo_texture = load(DIR + pre + "_albedo.jpg")
			if own.emission_enabled:
				own.emission_texture = load(DIR + pre + "_emit.jpg")
				own.emission_energy_multiplier *= GLOW
			(mi as MeshInstance3D).set_surface_override_material(i, own)
	return true
