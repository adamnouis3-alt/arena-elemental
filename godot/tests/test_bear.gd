## Oso on assets/oso-bear.glb (creature_visual.gd). Headless: checks the GLB binds with the reference
## pivot order, that its baked fur textures loaded, that every surface gets its own material (hit flash
## stays per bear), that it animates, bites, flashes and takes the mount air pose. It cannot judge looks.
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")


func run(h) -> void:
	var BearRig = load("res://scripts/game/bear_rig.gd")
	BearRig.off = true # estas pruebas son del oso de pivotes (assets/oso-bear.glb); el nuevo es bear_rig.gd
	var cv = CreatureVisual.new()
	cv.setup("oso")
	h.ok(cv.wild and cv.bear, "oso: bear GLB bound (not the procedural placeholder)")
	h.ok(not cv.wolf, "oso: not treated as a wolf")
	h.eq(cv.legs.size(), 4, "oso: 4 leg pivots")
	if cv.legs.size() == 4:
		h.eq(String(cv.legs[0].name), "osoLegRearL", "oso: leg 0 RearL")
		h.eq(String(cv.legs[1].name), "osoLegFrontL", "oso: leg 1 FrontL")
		h.eq(String(cv.legs[3].name), "osoLegFrontR", "oso: leg 3 FrontR")
	h.ok(cv.head != null and cv.torso != null and cv.tail != null, "oso: head/torso/tail pivots")
	h.ok(cv.jaw != null and cv.jaw.get_parent() == cv.head, "oso: jaw is a child of head")

	# baked fur surface + vertex-colour detail surface, each with its own duplicated material
	var fur_tex := 0
	var detail_vcol := 0
	for mi in cv.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		for s in inst.mesh.get_surface_count():
			var m := (inst.material_override if inst.material_override else inst.get_surface_override_material(s)) as StandardMaterial3D
			if m == null:
				continue
			if m.albedo_texture != null and m.normal_enabled and m.normal_texture != null:
				fur_tex += 1
			if m.vertex_color_use_as_albedo:
				detail_vcol += 1
	h.ok(fur_tex >= 8, "oso: every body part has the baked fur albedo + normal map (%d)" % fur_tex)
	h.ok(detail_vcol >= 5, "oso: eyes/teeth/claws keep their vertex colours (%d)" % detail_vcol)
	h.ok(cv.mats.size() == fur_tex + detail_vcol, "oso: flash list holds one material per surface")

	var other = CreatureVisual.new()
	other.setup("oso")
	h.ok(other.mats.size() > 0 and other.mats[0] != cv.mats[0], "oso: materials are per bear")
	cv.set_flash(1.0, "#ff0000")
	h.ok((cv.mats[0] as StandardMaterial3D).emission_enabled, "oso: hit flash lights the bear")
	h.ok(not (other.mats[0] as StandardMaterial3D).emission_enabled, "oso: flash does not leak to other bears")
	cv.set_flash(0.0, "#ff0000")
	other.free()

	# walk, then bite
	var o := {"wob": 0.3, "pose": 0}
	for i in 30:
		cv.anim(o, 6.0, i / 60.0, 1 / 60.0)
	h.ok(absf(cv.legs[0].rotation.x) > 0.0, "oso: legs swing when moving")
	h.ok(cv.jaw.rotation.x > 0.1, "oso: jaw rests in a snarl")
	var snarl: float = cv.jaw.rotation.x
	o.pose = 1
	for i in 30:
		cv.anim(o, 6.0, 0.5 + i / 60.0, 1 / 60.0)
	h.ok(cv.jaw.rotation.x > snarl + 0.2, "oso: bite opens the jaw wider")

	# mount use with the reduced dict main.gd passes
	cv.anim({"wob": 0.0, "pose": 0}, 6.0, 1.0, 1.0 / 60)
	cv.air_pose()
	h.near(cv.legs[0].rotation.x, 0.6, 1e-6, "oso: mount air pose")
	cv.free()

	# rider fit: only the bear's visual seat changes; other mounts keep the reference MOUNT values
	var Ref := load("res://scripts/data/ref_data.gd")
	var fit: Dictionary = CreatureVisual.mount_fit("oso")
	h.near(float(fit.seat), 2.0, 1e-9, "oso: rider seated on the (bigger) GLB bear's back")
	h.near(float(fit.back), 0.3, 1e-9, "oso: rider sits behind the hump")
	h.near(float(fit.spd), float(Ref.mount("oso").spd), 1e-9, "oso: mount speed unchanged")
	for k in ["lobo", "jabali", "ciervo"]:
		h.near(float(CreatureVisual.mount_fit(k).seat), float(Ref.mount(k).seat), 1e-9, k + ": reference seat untouched")
	var hm = load("res://scripts/game/hero_model.gd").new()
	var hg: Node3D = hm.build("#a01828")
	hm.anim({"hs": 0.0, "ground": true, "ride": "oso"}, 0.0)
	h.near(hm.leg_r.rotation.z, 1.0, 1e-6, "oso: hero legs straddle the wide bear")
	hg.free()
	BearRig.off = false
	h.finished = true
