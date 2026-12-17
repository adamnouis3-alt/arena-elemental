extends RefCounted
## High-detail scanned boulders live here, independent of decorative scree and of
## the den. MultiMesh remains the same; its AABB now belongs to a single slope.
const ANCHORS:Array[Vector2]=[
	Vector2(-166,-557),Vector2(-320,-425),Vector2(152,-327),
	Vector2(368,-246),Vector2(-182,207),Vector2(93,200),
]
const FLAG:="--rocas-laderas-base"

static func add(valley:Node3D,mesh:Mesh,poses:Array[Transform3D],regions:PackedInt32Array,material:Material,kind:int) -> void:
	assert(poses.size()==regions.size())
	var piles:Array=[]
	if OS.get_cmdline_user_args().has(FLAG):
		piles.append(poses)
	else:
		piles.resize(ANCHORS.size())
		for j in ANCHORS.size(): piles[j]=[]
		for j in poses.size(): piles[regions[j]].append(poses[j])
	var triangles:=mesh.get_faces().size()/3
	for j in piles.size():
		if piles[j].is_empty(): continue
		var placement:Array[Transform3D]=[]
		placement.assign(piles[j])
		var draw:MultiMeshInstance3D=valley.multimesh(mesh,placement,material,false)
		var pose:=placement[0]
		pose.origin-=draw.position
		var bounds:AABB=pose*mesh.get_aabb()
		for i in range(1,placement.size()):
			pose=placement[i]
			pose.origin-=draw.position
			bounds=bounds.merge(pose*mesh.get_aabb())
		draw.multimesh.custom_aabb=bounds.grow(.012)
		if OS.get_cmdline_user_args().has("--bench-rocas-laderas"):
			draw.set_meta("slope_scan_originals",placement)
		draw.name="RocaEscaneadaLadera_%02d_%02d"%[kind,j]
		draw.set_meta("slope_scan_variant",kind)
		draw.set_meta("slope_scan_region",-1 if piles.size()==1 else j)
		draw.set_meta("slope_scan_triangles",triangles)
		draw.set_meta("no_toon",true)
