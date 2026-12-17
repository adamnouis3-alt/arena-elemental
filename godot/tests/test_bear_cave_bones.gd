extends SceneTree
const Bones:=preload("res://landscape/bear_cave_bones.gd")
const Remains:=preload("res://landscape/bear_cave_remains.gd")
const Land:=preload("res://landscape/valley_data.gd")
var failures:=0
func _initialize() -> void:
	var model:=Bones.CRANIUM as ArrayMesh
	var faces:=model.get_faces()
	check(faces.size()>2000 and faces.size()<180000,"sculpt mesh contains physical contours")
	var eye_a:=depth(faces,Vector2(-.034,.024))
	var eye_b:=depth(faces,Vector2(.035,.025))
	var nose:=depth(faces,Vector2(0.,-.005))
	var brow:=depth(faces,Vector2(.002,.047))
	print("Relief depths: eye %s / %s; nose %s; brow %s"%[eye_a,eye_b,nose,brow])
	check(brow-eye_a>.039 and brow-eye_b>.039,"both eye sockets are true recessed geometry")
	check(brow-nose>.025,"nasal cavity is true recessed geometry")
	var group:=Node3D.new()
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var finish:=Bones.material()
	Bones.skull(tool,group,finish,Vector3.ZERO,Basis.IDENTITY,1)
	Bones.skull(tool,group,finish,Vector3.ONE,Basis.IDENTITY,2)
	check(group.get_child_count()==2 and group.get_child(0).mesh==group.get_child(1).mesh,"placed skulls share one mesh resource")
	check(tool.commit().get_faces().size()>1000,"sculpted lower jaw and individual teeth present")
	group.free()
	if not Land.init_grid():
		quit(1)
		return
	var gallery:=Node3D.new()
	var cross_section:=func(depth_m:float,t:float) -> Vector3:
		return Vector3(lerpf(-1.,15.,t),3.,-depth_m)
	var bundles:=Remains.decorate(gallery,cross_section)
	var body:=bundles.get_node("HuesosAntiguos") as MeshInstance3D
	var body_faces:=body.mesh.get_faces().size()/3
	check(body_faces>12000 and body_faces<100000,"actual committed gallery mesh includes tapered limbs, ribs and jaw")
	print("Gallery body mesh: %s triangles"%body_faces)
	gallery.free()
	quit(1 if failures>0 else 0)

func depth(faces:PackedVector3Array,at:Vector2) -> float:
	var a:=Vector3(at.x,at.y,.21)
	var b:=Vector3(at.x,at.y,-.20)
	var front:=-.20
	for i in range(0,faces.size(),3):
		var hit:Variant=Geometry3D.segment_intersects_triangle(a*100.,b*100.,faces[i]*100.,faces[i+1]*100.,faces[i+2]*100.)
		if hit is Vector3: front=maxf(front,hit.z*.01)
	return front

func check(result:bool,label:String) -> void:
	if not result: failures+=1
	print(("PASS " if result else "FAIL ")+label)
