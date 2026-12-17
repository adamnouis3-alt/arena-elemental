extends SceneTree
const Land:=preload("res://landscape/valley_data.gd")
const Slope:=preload("res://landscape/valley_slope_scans.gd")
var bad:=0

func _initialize()->void:
	call_deferred("run")

func visible(box:AABB,planes:Array[Plane])->bool:
	var center:=box.get_center()
	var half:=box.size*.50
	for plane in planes:
		if plane.distance_to(center)>half.dot(plane.normal.abs()): return false
	return true

func stamp(b:Basis,o:Vector3)->String:
	var fields:PackedStringArray=[]
	for axis in [b.x,b.y,b.z,o]:
		for component in [axis.x,axis.y,axis.z]:
			fields.append("%.3f"%component)
	return ",".join(fields)

func run()->void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.set_process(false)
	var valley:Node3D=game.valley_renderer
	var observed:Array[MultiMeshInstance3D]=[]
	var fingerprint:PackedStringArray=[]
	var meshes:Dictionary={}
	var labs:Dictionary={}
	var total:=0
	var max_bounds:=0.
	var largest_pose_error:=0.
	var baseline:=OS.get_cmdline_user_args().has(Slope.FLAG)
	var actual_gpu:=DisplayServer.get_name()!="headless"
	for child in valley.get_children():
		if not child is MultiMeshInstance3D or not child.has_meta("slope_scan_variant"): continue
		var node:=child as MultiMeshInstance3D
		observed.append(node)
		var parent_rid:=str(node.multimesh.mesh.get_rid())
		var kind:=int(node.get_meta("slope_scan_variant"))
		meshes[parent_rid]=true
		labs[kind]=true
		max_bounds=maxf(max_bounds,Vector2(node.multimesh.custom_aabb.size.x,node.multimesh.custom_aabb.size.z).length())
		check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and
			node.visibility_range_begin==0. and node.visibility_range_end==0.,"estado render equivalente")
		var sources:Array=node.get_meta("slope_scan_originals",[])
		check(sources.size()==node.multimesh.instance_count,"snapshot rig: usa --bench-rocas-laderas")
		if sources.is_empty(): continue
		for j in node.multimesh.instance_count:
			var original:Transform3D=sources[j]
			if actual_gpu:
				var local_pose:=node.multimesh.get_instance_transform(j)
				largest_pose_error=maxf(largest_pose_error,(node.position+local_pose.origin).distance_to(original.origin))
				check(local_pose.basis.is_equal_approx(original.basis),"base y escala original por instancia")
			# Server dummy does not return uploaded transforms. Still verify the
			# exact CPU vertices used to bound every authored position.
			var expected:=original
			expected.origin-=node.position
			var piece:AABB=expected*node.multimesh.mesh.get_aabb()
			check(node.multimesh.custom_aabb.encloses(piece),"la cota contiene la malla, no recorta la roca")
			fingerprint.append(str(kind)+":"+stamp(original.basis,original.origin))
			total+=1
	check(observed.size()>0 and meshes.size()==7 and labs.size()==7,"se reutilizan las mismas siete mallas")
	if actual_gpu: check(largest_pose_error<=.0002,"posiciones reconstruidas con error submilimétrico")
	check(total>=105 and total<=126,"instancias existentes, ningún reemplazo ni desaparición")
	if baseline:
		check(observed.size()==7 and max_bounds>650.,"control original: AABB de varias laderas")
	else:
		check(observed.size()>=30 and observed.size()<=42 and max_bounds<76.,"AABB acotada a una sola ladera")
	fingerprint.sort()
	print("SLOPE SCANS source=",total," nodes=",observed.size()," meshes=",meshes.size()," max_xz=",max_bounds," gpu_pose_readback=",actual_gpu," max_pose_error=",largest_pose_error," placement_sha=","\n".join(fingerprint).sha256_text())

	var view:=SubViewport.new()
	view.size=Vector2i(1920,1080)
	root.add_child(view)
	var eye:=Camera3D.new()
	view.add_child(eye)
	eye.far=1500.
	eye.fov=65.
	for j in Slope.ANCHORS.size():
		var a:=Slope.ANCHORS[j]
		var at:=Vector2(a.x+1.6,a.y+32.)
		var target:=Vector3(a.x,Land.ground(a.x,a.y)+.65,a.y)
		eye.look_at_from_position(Vector3(at.x,Land.ground(at.x,at.y)+1.62,at.y),target)
		var planes:=eye.get_frustum()
		var surface:=0
		var count:=0
		var nodes:=0
		for n in observed:
			if not visible(n.global_transform*n.multimesh.custom_aabb,planes): continue
			var number:=n.multimesh.instance_count
			surface+=number*int(n.get_meta("slope_scan_triangles"))
			count+=number
			nodes+=1
		print("SLOPE SCAN VIEW sector=",j," live_draw_bounds=",nodes," submitted_instances_upper=",count," submitted_lod0_tris_upper=",surface)
	view.queue_free()
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if bad>0 else 0)

func check(ok:bool,label:String)->void:
	if ok: return
	bad+=1
	print("SLOPE SCAN FALLO ",label)
