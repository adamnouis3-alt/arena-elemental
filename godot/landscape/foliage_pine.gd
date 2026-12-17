extends RefCounted

const Land := preload("res://landscape/valley_data.gd")
const Ground := preload("res://landscape/foliage_ground.gd")
const MeshLod := preload("res://landscape/valley_mesh_lod.gd")
const NEAR := preload("res://landscape/assets/mature-pine-near.glb")
const MID := preload("res://landscape/assets/mature-pine-mid.glb")
const BARK_COLOR := preload("res://landscape/assets/mature-pine-near_bark-color.jpg")
const ROOT_STEPS := 18
const ROOT_SIDES := 12
const WOOD_SINK := .13
enum Form { ORIGINAL, VIEJO, JOVEN }

var close_wood: Array[Dictionary]
var mid_wood: Array[Dictionary]
var close_crown: Mesh
var mid_crown: Mesh
var bark := ShaderMaterial.new()
var needles := ShaderMaterial.new()
var root_bark: StandardMaterial3D
var litter_material := StandardMaterial3D.new()
var forms: Dictionary = {}

func _init() -> void:
	bark.shader = preload("res://landscape/pine_branch_bark.gdshader")
	bark.set_shader_parameter("bark_color", BARK_COLOR)
	bark.set_shader_parameter("bark_rough", preload("res://landscape/assets/mature-pine-near_bark-rough.png"))
	needles.shader = preload("res://landscape/pine_needles.gdshader")
	needles.set_shader_parameter("natural_finish", 1. if Ground.natural_finish() else 0.)
	litter_material.vertex_color_use_as_albedo = true
	litter_material.vertex_color_is_srgb = true
	litter_material.roughness = 1.
	close_wood = wood_parts(NEAR)
	mid_wood = wood_parts(MID)
	# El GLB intermedio tiene caras de más de 1 m² que cruzan ramas separadas.
	# La madera escaneada intermedia se conserva, pero no se dibujan esas caras falsas.
	for i in range(mid_wood.size()):
		if mid_wood[i].trunk: continue
		for source in close_wood:
			if not source.trunk:
				mid_wood[i] = source
				break
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string("res://landscape/assets/pine-crown-anchored.json"))
	close_crown = crown(points,false)
	mid_crown = crown(points,true)


func form_meshes(form: Form) -> Dictionary:
	if forms.has(form): return forms[form]
	if form==Form.ORIGINAL:
		forms[form] = {"near_wood":close_wood,"mid_wood":mid_wood,"near_crown":close_crown,"mid_crown":mid_crown}
	else:
		forms[form] = {
			"near_wood": shaped_wood(close_wood,form), "mid_wood": shaped_wood(mid_wood,form),
			"near_crown": shaped_mesh(close_crown,Transform3D.IDENTITY,form),
			"mid_crown": shaped_mesh(mid_crown,Transform3D.IDENTITY,form),
		}
	return forms[form]


func shaped_wood(parts: Array[Dictionary], form: Form) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for part in parts:
		var variant := part.duplicate()
		var pose: Transform3D = part.transform
		pose.origin.y -= WOOD_SINK
		variant.mesh = shaped_mesh(part.mesh,pose,form)
		result.append(variant)
	return result


# Se deforma la madera junto a los anclajes de las agujas y se conserva el cuello.
static func shape_point(p: Vector3, form: Form) -> Vector3:
	var crown_weight := smoothstep(.8,5.6,p.y)
	var upper := maxf(p.y-5.6,0.)
	if form==Form.VIEJO:
		return p + crown_weight*Vector3(.52*p.x+.27*p.z+.20*upper,-.29*upper+.21*p.x,.28*p.z)
	return p + crown_weight*Vector3(-.36*p.x+.25*upper,.12*upper,-.33*p.z-.17*upper)


func shaped_mesh(source: Mesh, pose: Transform3D, form: Form) -> Mesh:
	var result := ArrayMesh.new()
	var built := []
	var inv_pose := pose.affine_inverse()
	# Las derivadas horizontales son constantes a una altura dada.
	for surface in range(source.get_surface_count()):
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array
		if arrays[Mesh.ARRAY_TANGENT]!=null: tangents = arrays[Mesh.ARRAY_TANGENT]
		for i in range(vertices.size()):
			var p := pose*vertices[i]
			if p.y<=.8: continue
			var q := shape_point(p,form)
			var dx := shape_point(p+Vector3.RIGHT,form)-q
			var dy := (shape_point(p+Vector3.UP*.01,form)-shape_point(p-Vector3.UP*.01,form))*50.
			var dz := shape_point(p+Vector3.BACK,form)-q
			var jacobian := inv_pose.basis*Basis(dx,dy,dz)*pose.basis
			vertices[i] = inv_pose*q
			normals[i] = (jacobian.inverse().transposed()*normals[i]).normalized()
			if not tangents.is_empty():
				var k := i*4
				var tangent := (jacobian*Vector3(tangents[k],tangents[k+1],tangents[k+2])).normalized()
				tangents[k] = tangent.x
				tangents[k+1] = tangent.y
				tangents[k+2] = tangent.z
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty(): arrays[Mesh.ARRAY_TANGENT] = tangents
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		result.surface_set_material(surface,source.surface_get_material(surface))
		built.append(arrays)
	MeshLod.remember(result,built)
	return result


func wood_parts(asset: PackedScene) -> Array[Dictionary]:
	var source := asset.instantiate()
	var parts: Array[Dictionary] = []
	# Solo la madera esculpida. Las tarjetas y las raíces rígidas del GLB se descartan.
	for node in source.find_children("*","MeshInstance3D",true,false):
		var geo := node as MeshInstance3D
		var mat := geo.mesh.surface_get_material(0)
		var label := mat.resource_name.to_lower()
		# La malla de ramas secas del original incluye láminas triangulares.
		# Se conservan el tronco escaneado, las ramas macizas y las ramillas de la copa.
		if "twig" in label or "dead_branches" in label or String(geo.name).begins_with("Visible"): continue
		var overlay: Material = bark if "pine_tree_01_bark" in label else null
		var trunk := "scanned_pine_bark" in label
		if trunk and root_bark==null:
			root_bark = mat.duplicate()
			root_bark.vertex_color_use_as_albedo = true
			root_bark.vertex_color_is_srgb = true
			root_bark.cull_mode = BaseMaterial3D.CULL_BACK
		parts.append({"mesh":geo.mesh,"material":overlay,"transform":geo.transform,"trunk":trunk})
	source.free()
	return parts


func add_wood(parent: Node3D, parts: Array[Dictionary], shadows: bool, pose: Transform3D) -> void:
	for part in parts:
		var transform: Transform3D = part.transform
		transform.origin.y -= WOOD_SINK
		var mesh: Mesh = part.mesh
		if part.trunk: mesh = fit_trunk_base(mesh,pose*transform)
		var geo := mesh_part(parent,mesh,part.material,shadows)
		geo.transform = transform


# El faldón inferior conserva la silueta escaneada y sigue el suelo en la ladera.
func fit_trunk_base(source: Mesh, pose: Transform3D) -> Mesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var datum := Land.raw(pose.origin.x,pose.origin.z)
	var y_scale := pose.basis.y.length()
	for i in range(vertices.size()):
		var p := vertices[i]
		if p.y>=.62: continue
		var sample := pose*p
		var grade := Land.raw(sample.x,sample.z)-datum
		var foot := (grade-.09)*(1.-smoothstep(.04,.62,p.y))
		vertices[i].y += foot/y_scale
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,source.surface_get_material(0))
	MeshLod.remember(mesh,[arrays])
	return mesh


func mesh_part(parent: Node3D, mesh: Mesh, material: Material, shadows: bool = false) -> MeshInstance3D:
	var geo := MeshInstance3D.new()
	geo.mesh = mesh
	geo.material_override = material
	if not shadows: geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(geo)
	return geo


func crown_shadow(parent: Node3D, mesh: Mesh = null) -> MeshInstance3D:
	var geo := mesh_part(parent,mid_crown if mesh==null else mesh,needles)
	geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	geo.visibility_range_end = 62.
	return geo


func add_ground_contact(parent: Node3D, pose: Transform3D) -> Node3D:
	var contact := Node3D.new()
	contact.name = "PieDelPino"
	parent.add_child(contact)
	contact.position = pose.origin
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pose.origin.x*73856093)^int(pose.origin.z*19349663)
	var roots := mesh_part(contact,grounded_roots(pose,rng),root_bark,true)
	roots.name = "Raices_encajadas"
	roots.visibility_range_end = 62.
	var litter := mesh_part(contact,ground_litter(pose,rng),litter_material)
	litter.name = "Hojarasca"
	litter.visibility_range_end = 34.
	litter.visibility_range_end_margin = 5.
	litter.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return contact


func grounded_roots(pose: Transform3D, rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var origin := pose.origin
	var spread := pose.basis.x.length()
	var rise := pose.basis.y.length()
	# Tres contrafuertes desiguales salen del cuello; el más largo se bifurca.
	var angles: Array[float] = [rng.randf_range(.03,.35),rng.randf_range(1.64,2.28),rng.randf_range(3.66,4.64)]
	var lengths: Array[float] = [rng.randf_range(1.16,1.43),rng.randf_range(.69,.91),rng.randf_range(.82,1.12)]
	var widths: Array[float] = [.188,.123,.153]
	var crowns: Array[float] = [.55,.40,.47]
	var ribbon := 0
	for j in range(angles.size()):
		var dir := pose.basis*Vector3(cos(angles[j]),0.,sin(angles[j]))/spread
		var side := Vector3(-dir.z,0.,dir.x)
		var start := dir*.065*spread
		var bend := dir*lengths[j]*.45*spread
		var curve := rng.randf_range(-.22,.22)*spread
		var end := dir*lengths[j]*spread+side*curve
		var width := widths[j]*spread
		var crest := crowns[j]*rise
		root_ribbon(st,origin,start,bend,end,width,crest,rng.randf(),ribbon)
		ribbon+=1
		if j==0:
			var join := .39
			var fork := root_path(start,bend,end,join)
			var turn := side*(1. if curve>=0. else -1.)
			var fork_bend := fork+(dir*.17+turn*.12)*spread
			var fork_end := fork+(dir*.39+turn*.53)*spread
			root_ribbon(st,origin,fork,fork_bend,fork_end,width*.43,root_crest(crest,join)*.73,rng.randf(),ribbon)
			ribbon+=1
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func root_path(start: Vector3, bend: Vector3, end: Vector3, t: float) -> Vector3:
	return start.lerp(bend,t).lerp(bend.lerp(end,t),t)


func root_crest(height: float, t: float) -> float:
	return height*pow(1.-t,2.75)-.12*smoothstep(.50,.93,t)


func root_ribbon(st: SurfaceTool, origin: Vector3, start: Vector3, bend: Vector3, end: Vector3, width: float, height: float, phase: float, ribbon: int) -> void:
	var first := ribbon*(ROOT_STEPS+1)*(ROOT_SIDES+1)
	for i in range(ROOT_STEPS+1):
		var t := float(i)/ROOT_STEPS
		var center := root_path(start,bend,end,t)
		var forward := (bend-start).lerp(end-bend,t).normalized()
		var side := Vector3(-forward.z,0.,forward.x)
		var girth := .010+width*pow(1.-t,1.23)*(1.+.16*sin(t*11.+phase*TAU))
		var crest := root_crest(height,t)
		for j in range(ROOT_SIDES+1):
			var u := float(j)/ROOT_SIDES
			var lateral := cos(u*PI)
			var p := origin+center+side*girth*lateral*(1.+.12*lateral*sin(t*5.+phase*TAU))
			var rise := pow(sin(u*PI),1.45)
			var clearance := lerpf(-.115,crest,rise)
			p.y = Land.raw(p.x,p.z)+clearance
			st.set_uv(Vector2(phase+u*.41,phase+t*start.distance_to(end)*1.45))
			st.set_color(Color("#a49785").lerp(Color.WHITE,smoothstep(-.02,.14,clearance)))
			st.add_vertex(p-origin)
	for i in range(ROOT_STEPS):
		for j in range(ROOT_SIDES):
			var a := first+i*(ROOT_SIDES+1)+j
			var b := a+ROOT_SIDES+1
			for vertex in [a,a+1,b,a+1,b+1,b]: st.add_index(vertex)


# Acículas y escamas de mantillo en bolsas entre las raíces, sobre las caras reales.
func ground_litter(pose: Transform3D, rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spread := pose.basis.x.length()
	for patch in range(5):
		var direction := Vector2.from_angle(float(patch)*1.63+rng.randf_range(-.35,.35))
		var center := direction*rng.randf_range(.32,.94)*spread
		for i in range(42):
			var p := center+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*.42*spread
			if Land.raw(pose.origin.x+p.x,pose.origin.z+p.y,1)>.025: continue
			var axis := Vector2.from_angle(rng.randf()*TAU)
			var reach := rng.randf_range(.034,.094)
			var width := rng.randf_range(.009,.023) if i%4==0 else rng.randf_range(.002,.006)
			var across := Vector2(-axis.y,axis.x)*width
			var tint := Color("#4a3d2c").lerp(Color("#8b7450"),rng.randf())
			for corner in [p-axis*reach,p+axis*reach,p+across,p-axis*reach,p-across,p+axis*reach]:
				var sample := Vector3(pose.origin.x+corner.x,0.,pose.origin.z+corner.y)
				sample.y = Land.raw(sample.x,sample.z)+(.019 if corner==p+across else .009)
				st.set_color(tint if corner!=p+across else tint.lightened(.09))
				st.add_vertex(sample-pose.origin)
	st.generate_normals()
	return st.commit()


func pine_needle_vertex(st: SurfaceTool, pos: Vector3, uv: Vector2, c: Color) -> void:
	st.set_uv(uv)
	st.set_color(c)
	st.add_vertex(pos)


func needle_frustum(st: SurfaceTool, start: Vector3, bend: Vector3, tip: Vector3, radius: float, color: Color) -> void:
	var axis := (tip-start).normalized()
	var along := axis.cross(Vector3.UP).normalized()
	if along.length_squared()<.2: along = axis.cross(Vector3.RIGHT).normalized()
	var outward := axis.cross(along).normalized()
	var r0: Array[Vector3] = []
	var r1: Array[Vector3] = []
	for k in range(3):
		var theta := float(k)*TAU/3.
		var r := along*cos(theta)+outward*sin(theta)
		r0.append(start+r*radius)
		r1.append(bend+r*radius*.68)
	var root_uv := Vector2(0,0)
	var mid_uv := Vector2(0,.52)
	var tip_uv := Vector2(0,1)
	for k in range(3):
		var next := (k+1)%3
		pine_needle_vertex(st,r0[k],root_uv,color)
		pine_needle_vertex(st,r1[k],mid_uv,color)
		pine_needle_vertex(st,r0[next],root_uv,color)
		pine_needle_vertex(st,r0[next],root_uv,color)
		pine_needle_vertex(st,r1[k],mid_uv,color)
		pine_needle_vertex(st,r1[next],mid_uv,color)
		pine_needle_vertex(st,r1[k],mid_uv,color)
		pine_needle_vertex(st,tip,tip_uv,color)
		pine_needle_vertex(st,r1[next],mid_uv,color)
	for k in range(3): pine_needle_vertex(st,r0[2-k],root_uv,color)


# La copa ligera conserva los anclajes y el perfil de la copa grande.
# En cada anclaje quedan dos ramillas con acículas más anchas de sección triangular.
func crown(points: Array, reduced: bool, stride: int = 1) -> Mesh:
	var rr := RandomNumberGenerator.new()
	rr.seed = 493957
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for index in range(0,points.size(),stride):
		var row: Array = points[index]
		var center_pt := Vector3(row[0],row[1],row[2])
		var branch_start := Vector3(row[3],row[4],row[5])
		var out := Vector3(center_pt.x,0,center_pt.z).normalized()
		var lateral := Vector3(-out.z,0,out.x)
		for j in range(1 if stride>1 else (2 if reduced else 7)):
			var root := center_pt+out*rr.randf_range(-.19,.23)+lateral*rr.randf_range(-.13,.14)+Vector3.UP*rr.randf_range(-.12,.13)
			var shoot_end := root+out*rr.randf_range(.15,.26)+Vector3.UP*rr.randf_range(.033,.13)
			var shoot_axis := (shoot_end-root).normalized()
			var twig_knee := branch_start.lerp(root,.72)-Vector3.UP*.018
			needle_frustum(st,branch_start,twig_knee,shoot_end,.006,Color("#6b5940"))
			for k in range(4 if reduced else 7):
				var t := float(k)/(3. if reduced else 6.)
				var direction := -1. if k%2==0 else 1.
				var attach := root.lerp(shoot_end,t*.92)
				var d := (shoot_axis*.57+lateral*(direction*rr.randf_range(.48,.83))+Vector3.UP*rr.randf_range(.12,.77)).normalized()
				# Acículas agrupadas en ramillas volumétricas: la misma silueta se lee a 20–50 m.
				var lng := rr.randf_range(.08,.188)*(5.1 if stride>1 else (4.1 if reduced else 2.45))
				var tint := Color("#304722").lerp(Color("#617545"),rr.randf())
				needle_frustum(st,attach,attach+d*lng*.53,attach+d*lng+Vector3.UP*lng*.17,rr.randf_range(.0020,.0044)*(26. if stride>1 else (17. if reduced else 4.6)),tint)
	st.index()
	st.generate_normals()
	return MeshLod.commit(st)
