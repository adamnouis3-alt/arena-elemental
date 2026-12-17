extends RefCounted
## Orlas leñosas puntuales, no un tapiz. Solo retazos fuera de agua y paso.
const Land:=preload("res://landscape/valley_data.gd")
const Meshes:=preload("res://landscape/valley_shrub_mesh.gd")
const Lake:=preload("res://landscape/valley_lake.gd")
const CAP:=152
const SECTOR:=58.
const ZONES:=[
	# centro, radios, ángulo, número de islas, hábito dominante.
	[Vector2(-325.,160.),Vector2(7.5,6.),.1,7,1],
	[Vector2(-344.,183.),Vector2(21.,10.),.26,7,1],
	[Vector2(-425.,159.),Vector2(24.,12.),-.40,8,1],
	[Vector2(-263.,190.),Vector2(25.,11.),.32,7,0],
	[Vector2(-254.,283.),Vector2(17.,8.),-.36,7,1],
	[Vector2(-38.,117.),Vector2(24.,7.),.34,6,2],
	[Vector2(32.,193.),Vector2(24.,11.),.09,7,2],
	[Vector2(-402.,-104.),Vector2(24.,11.),.27,8,0],
	[Vector2(188.,441.),Vector2(26.,15.),-.32,7,0],
	[Vector2(353.,300.),Vector2(26.,10.),.32,7,1],
]
static func enabled()->bool:
	return not OS.get_cmdline_user_args().has("--arbustos-labrados-base")

static func permitted(ecology,p:Vector2,s:float)->bool:
	if p.distance_to(Lake.CENTER)<121. or Land.raw(p.x,p.y)<Land.WATER_LEVEL+1.32: return false
	if not ecology.vegetation.plantable(p,.53,.58,.23,1.48+s*.78): return false
	for q:Vector2 in ecology.tree_map:
		if p.distance_squared_to(q)<pow(.68+s*.44,2.): return false
	return true

static func install(ecology,valley:Node3D)->Dictionary:
	if not enabled(): return {}
	var rng:=RandomNumberGenerator.new()
	rng.seed=619413
	var entries:Array[Dictionary]=[]
	var grouping:Dictionary={}
	var kinds:=PackedInt32Array([0,0,0])
	var sites:=PackedInt32Array()
	for zone:Array in ZONES:
		var tallied:=0
		var center:Vector2=zone[0]
		var radii:Vector2=zone[1]
		var dominant:int=zone[4]
		var initial:=float(entries.size())*.379
		for pocket:int in zone[3]:
			# Anillos descentrados acotan las islas sin imponer un patrón de rejilla.
			var phase:=initial+2.39996*float(pocket)+rng.randf_range(-.16,.16)
			var off:=(Vector2.from_angle(phase)*radii*rng.randf_range(.33,1.)).rotated(zone[2])
			var anchor:=center+off
			var habit:=dominant if pocket%4!=3 else (0 if dominant!=0 else 1)
			for i in (3 if pocket%3==0 else 2):
				var p:=anchor+Vector2.from_angle(phase+2.39996*float(i))*rng.randf_range(.48,2.1)*float(i)
				var size:=rng.randf_range(.75,1.49)
				if i>0: size*=rng.randf_range(.53,.86)
				var reject:=false
				for e:Dictionary in entries:
					if p.distance_squared_to(e.point)<pow(maxf(1.08,(float(e.scale)+size)*.67),2.):
						reject=true
						break
				if reject or entries.size()>=CAP or not permitted(ecology,p,size): continue
				var variant:=(pocket+i)%2
				var rand_scale:=Vector3(size*rng.randf_range(.87,1.17),size*rng.randf_range(.87,1.13),size)
				var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(rand_scale)
				var y:=Land.ground(p.x,p.y)+Land.WATER_LEVEL-.026
				var pose:=Transform3D(basis,Vector3(p.x,y,p.y))
				var key:=Vector3i(floori(p.x/SECTOR),floori(p.y/SECTOR),habit*2+variant)
				if not grouping.has(key):
					var rows:Array[Transform3D]=[]
					grouping[key]=rows
				grouping[key].append(pose)
				entries.append({"point":p,"scale":size,"habit":habit,"pose":pose})
				kinds[habit]+=1
				tallied+=1
		sites.append(tallied)
	var meshes:Dictionary={}
	var wind:ShaderMaterial=ecology.vegetation.wind.material(.235)
	var layers:=0
	var near_tri:=0
	var far_tri:=0
	for key:Vector3i in grouping:
		var poses:Array[Transform3D]=grouping[key]
		var prototype:=key.z
		if not meshes.has(prototype):
			# Repetir la semilla al cambiar LOD conserva la base de cada ejemplar.
			meshes[prototype]=[Meshes.build(prototype/2,12519+prototype*465,true),Meshes.build(prototype/2,12519+prototype*465,false)]
		var pair:Array=meshes[prototype]
		for i in 2:
			var batch:MultiMeshInstance3D=ecology.layer(valley,pair[i],poses,wind,false,0. if i==0 else 49.,49. if i==0 else 121.,true)
			batch.set_meta("arbusto_labrado",i)
			batch.visibility_range_begin_margin=7. if i>0 else 0.
			batch.visibility_range_end_margin=7.
			batch.multimesh.custom_aabb=batch.multimesh.get_aabb().grow(.32)
			layers+=1
		near_tri+=int(pair[0].surface_get_array_len(0)/3)*poses.size()
		far_tri+=int(pair[1].surface_get_array_len(0)/3)*poses.size()
	print("VALLE_ARBUSTOS_LABRADOS plantas=",entries.size()," hábitos=",kinds," zonas=",sites," lotes=",layers," triángulos=",near_tri,"/",far_tri)
	return {"entries":entries,"habits":kinds,"sites":sites,"layers":layers,"near_triangles":near_tri,"far_triangles":far_tri}
