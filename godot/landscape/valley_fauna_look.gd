extends RefCounted
## Acabado de fauna en Planta 1, sin tocar las definiciones de criaturas ni el estilo del juego original.
const NATIVE := ["lobo", "oso", "caballo", "ciervo"]
const BOAR_LOOK := "res://scripts/game/valley_boar_look.gd"

static func setup(visual: Node3D, kind: String, is_valley: bool) -> void:
	var natural := is_valley and kind in NATIVE and not OS.get_cmdline_user_args().has("--fauna-estilo-base")
	if natural:
		visual.set_meta("valley_natural_fauna", true)
	visual.setup(kind)
	if is_valley and kind == "jabali" and not OS.get_cmdline_user_args().has("--jabali-acabado-base") and not OS.get_cmdline_user_args().has("--fauna-estilo-base"):
		# Si falta el acabado opcional, se conserva el modelo de producción.
		if ResourceLoader.exists(BOAR_LOOK):
			var look := load(BOAR_LOOK) as GDScript
			if look != null and look.can_instantiate(): natural = look.apply(visual)
	if natural and kind=="ciervo":
		deer_hide(visual,not OS.get_cmdline_user_args().has("--pelaje-ciervo-base"))
	if natural:
		# La cola de conversión se procesa después de add_child en main.gd.
		for mesh in visual.find_children("*", "GeometryInstance3D", true, false):
			mesh.set_meta("no_toon", true)

static func deer_hide(visual:Node3D,enabled:bool) -> void:
	var all:Variant=visual.get("mats")
	if not all is Array: return
	for entry in all:
		var mat:=entry as StandardMaterial3D
		if mat==null or mat.albedo_texture==null: continue
		# The rig already gives each animal its own material for hit flashes.
		# Keep that same object (including its baked fur normal), no new draw.
		if not mat.has_meta("deer_original_hide"):
			mat.set_meta("deer_original_hide",[mat.albedo_color,mat.roughness,mat.metallic_specular])
		var base:Array=mat.get_meta("deer_original_hide")
		mat.albedo_color=(base[0] as Color)*Color(.76,.84,.89,1.) if enabled else base[0]
		mat.roughness=maxf(.91,float(base[1])) if enabled else float(base[1])
		mat.metallic_specular=minf(.25,float(base[2])) if enabled else float(base[2])
