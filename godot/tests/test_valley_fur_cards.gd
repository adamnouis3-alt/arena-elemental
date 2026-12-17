extends SceneTree
const CV:=preload("res://scripts/game/creature_visual.gd")
const Boss:=preload("res://landscape/primordial_bear.gd")
var bad:=0

func _initialize()->void:
	call_deferred("run")

func specimen(kind:String,natural:bool)->Node3D:
	var c:=CV.new()
	if natural: c.set_meta("valley_natural_fauna",true)
	c.setup(kind)
	root.add_child(c)
	return c

func run()->void:
	var old_wolf:=specimen("lobo",false)
	var wolf:=specimen("lobo",true)
	var wolf_other:=specimen("lobo",true)
	var original_wolf:=old_wolf.find_child("wolf_fur",true,false) as MeshInstance3D
	var native_wolf:=wolf.find_child("wolf_fur",true,false) as MeshInstance3D
	check(native_wolf.mesh==wolf_other.find_child("wolf_fur",true,false).mesh,"wolf shares one groom among creatures")
	check(native_wolf.visibility_range_end==original_wolf.visibility_range_end,"wolf distance cutoff unchanged")
	verify(original_wolf.mesh,native_wolf.mesh,0,"wolf")
	var old_bear:=specimen("oso",false)
	var boss:=specimen("oso",true)
	var wild:=specimen("oso",true)
	var original_bear:=old_bear.find_child("bear",true,false) as MeshInstance3D
	var bear:=boss.find_child("bear",true,false) as MeshInstance3D
	check(bear.mesh==wild.find_child("bear",true,false).mesh,"bear shares one groom among creatures")
	verify(original_bear.mesh,bear.mesh,4,"bear")
	var original_skin:=original_bear.mesh.surface_get_arrays(0)
	var new_skin:=bear.mesh.surface_get_arrays(0)
	var max_error:=0.
	for i in original_skin[Mesh.ARRAY_NORMAL].size():
		max_error=maxf(max_error,original_skin[Mesh.ARRAY_NORMAL][i].distance_to(new_skin[Mesh.ARRAY_NORMAL][i]))
	check(max_error<.00015,"bear skin normals preserved to native quantization tolerance")
	Boss.aging(boss)
	var boss_coat:=bear.get_active_material(4) as ShaderMaterial
	var wild_coat:=wild.find_child("bear",true,false).get_active_material(4) as ShaderMaterial
	check(boss_coat.get_shader_parameter("primordial")==true and wild_coat.get_shader_parameter("primordial")!=true,"Urkhan palette and frost stay isolated")
	quit(1 if bad>0 else 0)

func verify(original:ArrayMesh,native:ArrayMesh,s:int,label:String)->void:
	var prev:=original.surface_get_arrays(s)
	var next:=native.surface_get_arrays(s)
	check(prev[Mesh.ARRAY_NORMAL]!=next[Mesh.ARRAY_NORMAL],label+" projected body-referenced card normals")
	for i in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_INDEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
		check(prev[i]==next[i],label+" rig, positions, UV or indices unchanged: channel %d"%i)
	var from:=RenderingServer.mesh_get_surface(original.get_rid(),s)
	var to:=RenderingServer.mesh_get_surface(native.get_rid(),s)
	check(from.get("lods",[])==to.get("lods",[]),label+" exact imported LOD index buffers retained")

func check(ok:bool,label:String)->void:
	if not ok: bad+=1
	print(("PASS " if ok else "FAIL ")+label)
