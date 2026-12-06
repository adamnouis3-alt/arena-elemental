## Hides severed parts of a rigged glTF humanoid (dismember.gd): collapses the listed bones (and so their
## children: forearm, hand, the sword on its BoneAttachment3D) after the AnimationPlayer has posed them.
extends SkeletonModifier3D

var bones: PackedInt32Array = PackedInt32Array()


func _apply() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for b in bones:
		if b >= 0 and b < sk.get_bone_count():
			sk.set_bone_pose_scale(b, Vector3(0.001, 0.001, 0.001))


func _process_modification_with_delta(_delta: float) -> void:
	_apply()
