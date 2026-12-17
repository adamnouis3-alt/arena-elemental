extends RefCounted
# Movimiento secundario del vestido: cadenas de huesos de muelle en la falda (sk00_0…sk15_5) y en los paneles de las mangas (mgL0_0…mgR4_4),
# con cápsulas de colisión en piernas, torso y brazos para que la tela no las atraviese.
const NC := 16
var P := {"falda": {"rig": 0.85, "drag": 0.35, "grav": 0.68, "rad": 0.018}, "manga": {"rig": 0.40, "drag": 0.25, "grav": 2.0, "rad": 0.015}}

func montar(raiz: Node) -> SpringBoneSimulator3D:
	var sk: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]
	var sim := SpringBoneSimulator3D.new(); sim.name = "Ropa"; sk.add_child(sim)
	var cadenas: Array = []
	# Skirt stays a continuous drape. Runtime leg clearance handles motion without independent spring chains pulling the front into ridges.
	for s in ["L", "R"]:
		for k in 5: cadenas.append(["manga", "mg%s%d_0" % [s, k], "mg%s%d_4" % [s, k], 0.08])
	var ok := []
	for ch in cadenas:
		if sk.find_bone(ch[1]) >= 0 and sk.find_bone(ch[2]) >= 0: ok.append(ch)
	sim.setting_count = ok.size()
	for i in ok.size():
		var ch = ok[i]; var p = P[ch[0]]
		sim.set_root_bone_name(i, ch[1]); sim.set_end_bone_name(i, ch[2])
		sim.set_extend_end_bone(i, true); sim.set_end_bone_length(i, ch[3]); sim.set_end_bone_direction(i, SpringBoneSimulator3D.BONE_DIRECTION_FROM_PARENT)
		sim.set_radius(i, p.rad); sim.set_stiffness(i, float(OS.get_environment("ROPA_RIG")) if (OS.get_environment("ROPA_RIG") != "" and ch[0] == "falda") else p.rig); sim.set_drag(i, p.drag); sim.set_gravity(i, p.grav); sim.set_gravity_direction(i, Vector3(0, -1, 0))
		sim.set_enable_all_child_collisions(i, true)
	# cápsulas: hueso, radio, ¿desplazadas al centro del hueso? (el eje de la cápsula es el Y local del hueso)
	for d in [["Thigh.L", 0.085], ["Thigh.R", 0.085], ["Shin.L", 0.055], ["Shin.R", 0.055], ["Foot.L", 0.079], ["Foot.R", 0.079], ["Hips", 0.15], ["Spine", 0.14], ["UpperArm.L", 0.05], ["UpperArm.R", 0.05], ["Forearm.L", 0.04], ["Forearm.R", 0.04]]:
		var bi := sk.find_bone(d[0]); if bi < 0: continue
		var len := 0.0
		for ch in sk.get_bone_children(bi): len = maxf(len, sk.get_bone_rest(ch).origin.length())
		if len < 0.05: len = 0.2
		var cap := SpringBoneCollisionCapsule3D.new(); sim.add_child(cap)
		cap.bone_name = d[0]; cap.radius = d[1] * (float(OS.get_environment("ROPA_CAP")) if OS.get_environment("ROPA_CAP") != "" else 1.0); cap.height = len + d[1] * 2.0
		cap.position_offset = Vector3(0, len * 0.5, 0)
	print("ROPA cadenas ", ok.size(), " huesos ", sk.get_bone_count())
	return sim
