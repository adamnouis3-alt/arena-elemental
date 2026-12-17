extends Node3D

const Meshes := preload("res://landscape/scree_mesh.gd")
const Trail := preload("res://landscape/trail_plan.gd")
const Ravine := preload("res://landscape/ravine_plan.gd")
const Land := preload("res://landscape/valley_data.gd")

# Cabeceras del talud próximas a la bajada y a la repisa. Vector3(x, z, longitud).
const RAVINE_HEADS := [Vector3(-105,-300,7.), Vector3(-80,-300,8.4),
	Vector3(-62,-315,8.5), Vector3(-55,-326,9.2), Vector3(-50,-334,7.3),
	Vector3(-48,-342,6.7), Vector3(-25,-339,8.2), Vector3(-21,-328,6.8),
	Vector3(-55,-318,5.3), Vector3(-45,-310,5.7)]
# Afloramientos que se ven desde el sendero, en los dos hombros de sus curvas.
const WEST_HEADS := [Vector3(-121,169,6.7), Vector3(-134,164,6.1),
	Vector3(-145,164,5.4), Vector3(-133,144,5.2), Vector3(-149,136,6.3), Vector3(-161,135,5.7),
	Vector3(-198,154,6.25), Vector3(-207,156,5.4)]
const CASCADE_HEADS := [Vector3(-48,-390,5.8), Vector3(-34,-385,9.2),
	Vector3(-47,-380,7.9), Vector3(-50,-373,6.7), Vector3(-32,-373,7.2),
	Vector3(-46,-364,8.3), Vector3(-31,-360,8.1), Vector3(-44,-352,7.4),
	Vector3(-30,-348,5.8), Vector3(-44,-341,7.2), Vector3(-28,-343,6.2),
	Vector3(-45,-398,4.6), Vector3(-36,-395,5.4)]
const CELL := 48.
const ROUTE_CLEARANCE := 2.15
const FOOTPRINT_PAD := 1.24

var sample: Callable
var rng := RandomNumberGenerator.new()
var surfaces: Dictionary = {}
var origins: Dictionary = {}
var anchors := PackedVector2Array()
var rock_footprints := PackedVector3Array()
var pool_height := 0.
var max_base_gap := -INF
var reports := {"shelves":0,"blocks":0,"gravel":0,"batches":0,"triangles":0,"chute_slabs":0,
		"rounded":0,"angular":0,"span_min_m":INF,"span_max_m":0.}

func install(sampler: Callable) -> Dictionary:
	name = "Pedreras"
	sample = sampler
	rng.seed = 6521397
	var started := Time.get_ticks_usec()
	if Land.plunge_pool:
		var pool: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/poza.json"))
		pool_height = float(pool.water_level)
	for mark: Vector3 in RAVINE_HEADS:
		_deposit(Vector2(mark.x,mark.y),mark.z,true)
	for mark: Vector3 in CASCADE_HEADS:
		var before: int = reports.shelves
		_deposit(Vector2(mark.x,mark.y),mark.z,true)
		reports.chute_slabs += int(reports.shelves)-before
	for mark: Vector3 in WEST_HEADS:
		_deposit(Vector2(mark.x,mark.y),mark.z,false)
	for mark: Vector3 in Trail.SCREE:
		if mark.y < -325. and mark.x > -90.: continue
		var center := Vector2(mark.x,mark.y)
		for i in range(3):
			var head := center + Vector2.from_angle(float(i)*TAU/3. + .25)*mark.z*.48
			_deposit(head,rng.randf_range(2.8,4.9),false)
	# Afloramientos asimétricos, con sus abanicos de esquirlas, fuera de la senda.
	if not OS.get_cmdline_user_args().has("--cobertura-base"):
		for mark: Vector3 in [
			Vector3(55,329,6.8),Vector3(72,356,5.6),Vector3(-55,337,6.1),Vector3(-22,363,4.2),
			Vector3(-82,240,6.5),Vector3(-151,245,8.4),Vector3(107,242,5.6),Vector3(137,217,7.2),
			Vector3(-106,133,4.9),Vector3(-173,201,8.9),Vector3(-197,182,6.7),Vector3(-246,178,7.9),
			Vector3(-319,145,7.4),Vector3(-368,139,8.2),Vector3(-445,91,7.3),Vector3(-482,-63,8.4),
			Vector3(-469,-203,8.8),Vector3(-274,-343,8.2),Vector3(-185,-363,5.2),Vector3(-93,-297,6.5),
			Vector3(11,-300,7.9),Vector3(-185,-468,7.6),Vector3(287,-79,9.3),Vector3(209,449,7.0),
		]:
			_deposit(Vector2(mark.x,mark.y),mark.z,false)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://landscape/scree_stone.gdshader")
	mat.set_shader_parameter("cliff_color",preload("res://landscape/assets/cliff.jpg"))
	mat.set_shader_parameter("gravel_color",preload("res://landscape/assets/ground/bank-color.jpg"))
	mat.set_shader_parameter("plunge_wet",Land.plunge_pool)
	mat.set_shader_parameter("pool_y",pool_height-Land.WATER_LEVEL)
	for key: Vector3i in surfaces:
		var surface: SurfaceTool = surfaces[key]
		if key.y!=2: surface.index()
		var mesh := surface.commit()
		var node := MeshInstance3D.new()
		node.name = "Grava" if key.y==2 else "RocaEstratificada"
		node.position = origins[key]
		node.mesh = mesh
		node.material_override = mat
		node.visibility_range_end = 85. if key.y==2 else 270.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if key.y==2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(node)
		reports.batches += 1
		reports.triangles += maxi(mesh.surface_get_array_index_len(0),mesh.surface_get_array_len(0))/3
	reports["max_gap_m"] = max_base_gap
	reports["build_ms"] = float(Time.get_ticks_usec()-started)/1000.
	surfaces.clear()
	origins.clear()
	anchors.clear()
	rock_footprints.clear()
	print("ELEMENTAL_SCREE ",reports)
	return reports

func _deposit(head: Vector2, length: float, ravine: bool) -> void:
	var downhill := _downhill(head)
	var across := Vector2(downhill.y,-downhill.x)
	var strike := across.angle()+rng.randf_range(-.36,.36)
	var height := length * (rng.randf_range(.32,.44) if ravine else rng.randf_range(.23,.34))
	var depth := length*rng.randf_range(.57,.96)
	if not _rock(head,Vector3(length,height,depth),strike,0):
		# Desplaza el afloramiento ladera arriba si el borde invade la vereda o el agua.
		head-=downhill*length*.46
		if not _rock(head,Vector3(length*.70,height*.82,depth*.77),strike,0):
			return
	anchors.append(head)
	if ravine and length>6.:
		# Un estrato secundario sobresale de la misma masa hacia uno de los flancos.
		var split := head+across*length*rng.randf_range(.43,.58)-downhill*length*.13
		if not _rock(split,Vector3(length*.68,height*.68,depth*.72),strike+.11,0):
			split=head-across*length*.48-downhill*length*.13
			_rock(split,Vector3(length*.62,height*.58,depth*.64),strike-.15,0)
	var toe := head+downhill*length*.58
	var blocks := 5 if ravine else 4
	for i in range(blocks):
		var p := head + across*rng.randf_range(-.69,.69)*length + downhill*rng.randf_range(.26,1.15)*length
		var rounded:=rng.randf()<( .37 if ravine else .59)
		var w:=length*(rng.randf_range(.22,.43) if rounded else rng.randf_range(.17,.56))
		var rise:=rng.randf_range(.39,.70) if rounded else rng.randf_range(.38,.89)
		var width:=rng.randf_range(.78,1.21) if rounded else rng.randf_range(.51,1.06)
		_rock(p,Vector3(w,w*rise,w*width),strike+rng.randf_range(-1.2,1.2),1,rounded)
	# El abanico se ensancha hacia el pie y pierde espesor al salir de la pedrera.
	var rich := ravine or length>5.1
	var dense := 37 if rich else 17
	for i in range(dense+(47 if rich else 24)):
		var f := rng.randf()
		var core := i<dense
		var width := .44 if core else .54+f*.74
		var across_shift := (rng.randf()+rng.randf()-1.)*width*length
		var p := toe+downhill*(f-.25)*length*(.46 if core else 1.42)+across*across_shift
		var rounded:=rng.randf()<(.30 if core else .63)
		var scale:=lerpf(.18,minf(1.45,length*.23),pow(rng.randf(),1.75)) if core else lerpf(.095,.69,pow(rng.randf(),2.65))
		scale*=1.-f*.31
		var rise:=rng.randf_range(.37,.66) if rounded else rng.randf_range(.20,.52)
		var width_ratio:=rng.randf_range(.78,1.22) if rounded else rng.randf_range(.49,1.06)
		_rock(p,Vector3(scale,scale*rise,scale*width_ratio),strike+rng.randf_range(-1.5,1.5),2,rounded)

func _downhill(p: Vector2) -> Vector2:
	var delta := Vector2(_level(p-Vector2(1.8,0))-_level(p+Vector2(1.8,0)),
		_level(p-Vector2(0,1.8))-_level(p+Vector2(0,1.8)))
	return delta.normalized() if delta.length_squared()>.006 else Vector2(.45,.89).normalized()

func _rock(p: Vector2, size: Vector3, angle: float, kind: int, rounded:=false) -> bool:
	var rim := Meshes.outline(rng,p,size,angle,kind,rounded)
	var radius := 0.
	for v: Vector2 in rim: radius = maxf(radius,p.distance_to(v)*FOOTPRINT_PAD)
	if kind==0:
		for other: Vector2 in anchors:
			if other.distance_to(p)<radius*.77: return false
	# No se apilan bloques grandes en la misma huella: deben leerse las fisuras.
	if kind==1:
		for placed: Vector3 in rock_footprints:
			if Vector2(placed.x,placed.y).distance_to(p)<(placed.z+radius)*.58: return false
	if not _clear(p,rim,radius): return false
	if kind==1: rock_footprints.append(Vector3(p.x,p.y,radius))
	var key := Vector3i(floori(p.x/CELL),2 if kind==2 else 0,floori(p.y/CELL))
	if not surfaces.has(key):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[key]=batch
		var center := Vector2((float(key.x)+.5)*CELL,(float(key.z)+.5)*CELL)
		origins[key]=Vector3(center.x,_level(center),center.y)
	var gap := Meshes.write(surfaces[key],origins[key],p,rim,size.y,kind,rounded,sample,rng)
	max_base_gap = maxf(max_base_gap,gap)
	var counter: String = ["shelves","blocks","gravel"][kind]
	reports[counter] += 1
	reports["rounded" if rounded else "angular"] += 1
	reports.span_min_m=minf(reports.span_min_m,maxf(size.x,size.z))
	reports.span_max_m=maxf(reports.span_max_m,maxf(size.x,size.z))
	return true

func _clear(p: Vector2, rim: PackedVector2Array, radius: float) -> bool:
	if p.x > -163. and p.x < -39. and p.y > -413. and p.y < -284.:
		if Ravine.distance_to_tread(p) < ROUTE_CLEARANCE+radius: return false
	if absf(p.x+39.)<19. and p.y>-405. and p.y<-322.:
		var travel := 0.
		for i in range(1,Trail.CASCADE_LINE.size()):
			var a: Vector2 = Trail.CASCADE_LINE[i-1]
			var b: Vector2 = Trail.CASCADE_LINE[i]
			var on_water := Geometry2D.get_closest_point_to_segment(p,a,b)
			var distance := travel+a.distance_to(on_water)
			var width := lerpf(2.45,5.78,smoothstep(5.,27.,distance))*(.91+.13*sin(distance*.41))*(1.-.39*smoothstep(48.,65.,distance))
			if p.distance_to(on_water)<width*.5+radius+.32: return false
			travel+=a.distance_to(b)
	if Land.plunge_pool and p.y > -320. and p.y < -286.:
		var outlet := Geometry2D.get_closest_point_to_segment(p,Vector2(-31.4,-316.2),Vector2(-24.,-289.))
		if p.distance_to(outlet)<1.85+radius: return false
	if not _dry_ground(p): return false
	for edge in range(rim.size()):
		var a := p+(rim[edge]-p)*FOOTPRINT_PAD
		var b := p+(rim[(edge+1)%rim.size()]-p)*FOOTPRINT_PAD
		var steps := maxi(1,ceili(a.distance_to(b)/.62))
		for i in range(steps):
			var q := a.lerp(b,float(i)/steps)
			if not _dry_ground(q) or not _dry_ground(q.lerp(p,.5)): return false
	return true

func _dry_ground(p: Vector2) -> bool:
	if float(sample.call(p,1))>.040 or float(sample.call(p,2))>.23: return false
	var y := _level(p)
	if Land.plunge_pool and p.distance_to(Vector2(-34.,-324.))<17. and y<pool_height+.13: return false
	return y > Land.WATER_LEVEL+.24

func _level(p: Vector2) -> float:
	return float(sample.call(p,0))

