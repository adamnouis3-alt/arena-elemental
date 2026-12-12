## Arctic Blood Wolf look + Lobo Alfa model (headless: checks the built meshes, ids and parameters,
## not how they look on screen).
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const WolfLook := preload("res://scripts/game/wolf_look.gd")


func _ids_in(cv, part: String) -> Dictionary:
	var count := {}
	for mi in cv.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "FurShell" or not String(mi.get_parent().name).ends_with(part):
			continue
		var cols: PackedColorArray = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		for c in cols:
			var id := int(round(c.a * 8.0))
			count[id] = count.get(id, 0) + 1
	return count


func run(h) -> void:
	load("res://scripts/game/wolf_rig.gd").off = true # el lobo de piezas de antes (el juego usa wolf_rig.gd)
	var cv = CreatureVisual.new()
	cv.setup("lobo", 3.0)
	h.ok(cv.wild and cv.wolf, "lobo: GLB wolf bound")
	h.eq(cv.fur.size(), 2, "lobo: skin + shell materials")
	# en estilo anime (Converter activo por otra prueba anterior) el pelaje usa la variante toon del mismo shader
	h.ok(cv.fur.size() == 2 and cv.fur[0].shader in [WolfLook.SKIN, WolfLook.toon_shader(WolfLook.SKIN)] and cv.fur[1].shader in [WolfLook.SHELL, WolfLook.toon_shader(WolfLook.SHELL)], "lobo: wolf fur shaders")
	h.eq(cv.mats.size(), 2, "lobo: hit flash drives the two fur materials")
	var skins := 0
	var shells: Array = []
	for mi in cv.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "FurShell":
			shells.append(mi)
		else:
			skins += 1
			h.ok(mi.material_override == cv.fur[0], "skin material on " + String(mi.name))
	h.eq(skins, 8, "lobo: 8 GLB parts reskinned")
	h.eq(shells.size(), 8, "lobo: one fur shell per part")
	# ids
	var head := _ids_in(cv, "loboHead")
	var jaw := _ids_in(cv, "HeadJaw")
	h.ok(head.get(WolfLook.ID_EYE, 0) > 50 and head.get(WolfLook.ID_EYE, 0) < 400, "head: eyes found (%d verts)" % head.get(WolfLook.ID_EYE, 0))
	h.ok(head.get(WolfLook.ID_TEETH, 0) > 500, "head: upper fangs found")
	h.ok(head.get(WolfLook.ID_DARK, 0) > 100, "head: nose/lips found")
	h.ok(jaw.get(WolfLook.ID_TONGUE, 0) > 50, "jaw: tongue found")
	h.ok(jaw.get(WolfLook.ID_EYE, 0) == 0, "jaw: no eyes")
	var leg := _ids_in(cv, "LegFrontL")
	h.eq(leg.keys(), [WolfLook.ID_FUR], "legs are all fur")
	# wolf-space UVs: torso spans the body, paws at y≈0, muzzle forward
	for mi in shells:
		var a: Array = mi.mesh.surface_get_arrays(0)
		var u2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var hmax := 0.0
		for v in u2:
			hmax = maxf(hmax, v.y)
		h.near(hmax, 1.0, 1e-6, "shell layers reach 1 on " + String(mi.get_parent().name))
		h.eq(a[Mesh.ARRAY_VERTEX].size() % WolfLook.SHELLS, 0, "shell = SHELLS layers on " + String(mi.get_parent().name))
		h.ok(mi.visibility_range_end > 0.0, "shell fades with distance")
	var ymin := 9.0
	var zmax := -9.0
	for mi in cv.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "FurShell":
			continue
		var a: Array = mi.mesh.surface_get_arrays(0)
		for v in a[Mesh.ARRAY_TEX_UV]:
			ymin = minf(ymin, v.y)
		for v in a[Mesh.ARRAY_TEX_UV2]:
			zmax = maxf(zmax, v.x)
	h.ok(ymin > -0.05 and ymin < 0.08, "wolf space: paws at y≈0 (%.3f)" % ymin)
	h.ok(zmax > 1.0 and zmax < 1.4, "wolf space: snout forward (%.3f)" % zmax)
	# shells are longer on the tail than on the paws
	h.ok(WolfLook.fur_factor(Vector3(0, 0.8, -0.9), "Tail") > 2.0 * WolfLook.fur_factor(Vector3(0, 0.05, 0.4), "LegFrontL"), "tail fur longer than paw fur")
	# wounds + flash
	cv.anim({"wob": 0.0, "pose": 0, "hp": 55.0, "max": 55.0}, 0.0, 0.0, 1 / 60.0)
	h.near(float(cv.fur[0].get_shader_parameter("wounds")), 0.0, 1e-6, "unhurt wolf: no fresh wounds")
	cv.anim({"wob": 0.0, "pose": 0, "hp": 11.0, "max": 55.0}, 0.0, 0.1, 1 / 60.0)
	h.near(float(cv.fur[1].get_shader_parameter("wounds")), 0.8, 1e-6, "hurt wolf bleeds (wounds = 1 - hp/max)")
	cv.set_flash(0.5, "#ff0000")
	var fl = cv.fur[0].get_shader_parameter("flash")
	h.ok(fl is Color and fl.r > 1.9, "hit flash reaches the fur shader")
	cv.set_flash(0.0, "#ff0000")
	h.ok(cv.fur[0].get_shader_parameter("flash") == Color.BLACK, "flash cleared")
	# meshes are cached and shared, materials are not
	var cv2 = CreatureVisual.new()
	cv2.setup("lobo", 9.0)
	var m1: Mesh = cv.find_children("FurShell", "MeshInstance3D", true, false)[0].mesh
	var m2: Mesh = cv2.find_children("FurShell", "MeshInstance3D", true, false)[0].mesh
	h.ok(m1 == m2, "built shell meshes are shared between wolves")
	h.ok(cv.fur[0] != cv2.fur[0], "each wolf has its own materials")
	h.ok(cv2.fur[0].get_shader_parameter("seed") == 9.0, "noise seed per wolf")
	cv2.free()
	cv.free()

	# Lobo Alfa
	var a = CreatureVisual.new()
	a.setup("alfa", 1.0)
	h.ok(a.wild and a.wolf, "alfa: GLB wolf (not the placeholder)")
	h.ok(a.body != null and a.body.scale.is_equal_approx(Vector3.ONE * 2.6), "alfa: 2.6x body group")
	h.eq(a.spines.size(), 5, "alfa: five ice spines")
	h.ok(a.find_child("AlfaGlow", true, false) != null, "alfa: glow halo")
	h.ok(float(a.fur[0].get_shader_parameter("eye_glow")) > 0.0, "alfa: glowing eyes")
	h.ok(float(a.fur[0].get_shader_parameter("blood")) < 0.3, "alfa: mostly clean fur")
	h.eq(String(a.legs[0].name), "loboLegRearL", "alfa: leg order")
	var o := {"wob": 0.0, "pose": 1, "hp": 1100.0, "max": 1100.0}
	for i in 30:
		a.anim(o, 6.0, i / 60.0, 1 / 60.0)
	h.ok(a.body.rotation.x > 0.2, "alfa: body tilts on attack (pose -> .22)")
	h.ok(a.jaw.rotation.x > 0.5, "alfa: jaw opens")
	h.ok(absf(a.legs[0].rotation.x) > 0.0, "alfa: legs swing")
	a.free()
	load("res://scripts/game/wolf_rig.gd").off = false
	h.finished = true
