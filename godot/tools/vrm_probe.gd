## Inspección del héroe VRM: posiciones y ejes de los huesos en reposo (no es un test).
extends SceneTree


func _initialize() -> void:
	var ps: PackedScene = load("res://assets/heroe/heroe.vrm")
	var r: Node3D = ps.instantiate()
	root.add_child(r)
	print("root xf ", r.transform)
	var s: Skeleton3D = r.find_child("GeneralSkeleton", true, false)
	print("skel xf ", s.transform, " motion_scale ", s.motion_scale)
	for b in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftEye", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
			"RightUpperArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg"]:
		var i := s.find_bone(b)
		var gr := s.get_bone_global_rest(i)
		print(b, " parent=", s.get_bone_name(s.get_bone_parent(i)) if s.get_bone_parent(i) >= 0 else "-", " pos=", gr.origin, " basis=", gr.basis.get_euler(), " localrest=", s.get_bone_rest(i).basis.get_euler())
	for n in r.find_children("*", "", true, false):
		if n.get_class() not in ["MeshInstance3D", "Skeleton3D", "BoneAttachment3D", "Node3D", "AnimationPlayer"]:
			print("NODE ", n.name, " ", n.get_class(), " ", n.get_script())
	var sec := r.get_node_or_null("secondary")
	if sec:
		print("secondary script ", sec.get_script(), " children ", sec.get_child_count())
	quit()
