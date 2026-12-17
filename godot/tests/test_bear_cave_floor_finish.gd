extends SceneTree

const Cave:=preload("res://landscape/bear_cave.gd")
const Finish:=preload("res://landscape/bear_cave_floor_finish.gd")
const BASE_TRIANGLES:=39410
const BASE_FRAGMENTS:=1245
var failures:=0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if not Cave.Land.init_grid():
		quit(1)
		return
	var cave:=Node3D.new()
	var original:=Cave.floor_mesh()
	var floor_part:=MeshInstance3D.new()
	floor_part.name="SueloNatural"
	floor_part.mesh=original
	cave.add_child(floor_part)
	Finish.install(cave)
	var gravel:=cave.get_node_or_null(NodePath(Finish.GRAVEL_NAME)) as MeshInstance3D
	check(gravel!=null and gravel.mesh!=null,"la grava se genera antes de añadir la cueva a la escena")
	check(floor_part.mesh==original and floor_part.has_meta("no_toon"),"la malla original conserva no_toon")
	var material:=floor_part.material_override as ShaderMaterial
	check(material!=null and material.shader==Finish.SHADER,"material de acabado en SueloNatural")
	if gravel!=null and gravel.mesh!=null:
		check(gravel.has_meta("no_toon") and gravel.get_child_count()==0 and gravel.mesh.get_surface_count()==1,
			"un lote visual, sin colisionadores")
		check(gravel.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and
			gravel.material_override.get_shader_parameter("gravel"),"material de grava activo y emisión de sombras desactivada")
		check_support(original,gravel.mesh)
	Finish.install(cave)
	check(cave.get_child_count()==2 and floor_part.material_override==material,"instalación idempotente")
	cave.free()
	quit(1 if failures else 0)

func check_support(floor_mesh:Mesh,gravel_mesh:Mesh) -> void:
	var floor_faces:=floor_mesh.get_faces()
	var cells:=Finish._index_floor(floor_faces)
	var chip_faces:=gravel_mesh.get_faces()
	var colors:PackedColorArray=gravel_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var buried:=true
	var valid_triangles:=true
	var max_middle:=0.
	var starts:=PackedInt32Array([0])
	var vertices:Dictionary[Vector3,bool]={}
	# Cada pieza se emite entera y cada cara continúa desde un vértice ya emitido.
	for i in range(0,chip_faces.size(),3):
		var a:=chip_faces[i]
		var b:=chip_faces[i+1]
		var c:=chip_faces[i+2]
		if i>0 and not (vertices.has(a) or vertices.has(b) or vertices.has(c)):
			starts.append(i)
			vertices.clear()
		vertices[a]=true
		vertices[b]=true
		vertices[c]=true
		valid_triangles=valid_triangles and (b-a).cross(c-a).length_squared()>0.
	starts.append(chip_faces.size())
	var detailed:=0
	var detail_in_bands:=true
	var exposed_pieces:=true
	for piece in starts.size()-1:
		var layered:=starts[piece+1]-starts[piece]>105
		if layered: detailed+=1
		var top:=-INF
		var span:=AABB(chip_faces[starts[piece]],Vector3.ZERO)
		for i in range(starts[piece],starts[piece+1]):
			var p:=chip_faces[i]
			var depth:=-p.z
			var across:=absf(p.x-Cave.Plan.section(depth,1))/Cave.Plan.section(depth,2)
			var ground:=Finish._support(floor_faces,cells,Vector2(p.x,p.z))
			var exposed:=p.y-ground
			top=maxf(top,exposed)
			if colors[i].a>.99: buried=buried and is_finite(ground) and exposed<0.
			if across<.48: max_middle=maxf(max_middle,exposed)
			if layered:
				detail_in_bands=detail_in_bands and across>=.50 and depth>=29.
				span=span.expand(p)
		if layered:
			for i in range(starts[piece],starts[piece+1],3):
				for edge in 3:
					var a:=i+edge
					var b:=i+(edge+1)%3
					if colors[a].a<.99 or colors[b].a<.99: continue
					for t:float in [.125,.375,.625,.875]:
						var p:=chip_faces[a].lerp(chip_faces[b],t)
						var ground:=Finish._support(floor_faces,cells,Vector2(p.x,p.z))
						buried=buried and is_finite(ground) and p.y<ground
		exposed_pieces=exposed_pieces and top>0.
		if layered: detail_in_bands=detail_in_bands and maxf(span.size.x,span.size.z)>.13
	var triangles:=int(chip_faces.size()/3.)
	check(starts.size()-1==BASE_FRAGMENTS,"se conservan los 1245 fragmentos")
	check(valid_triangles and buried and exposed_pieces,"caras válidas, bases enterradas y remates expuestos")
	check(triangles>BASE_TRIANGLES and triangles<=BASE_TRIANGLES+15000 and detailed>0 and detail_in_bands,
		"hasta 15000 triángulos adicionales, solo en lajas grandes junto a las paredes de la cámara")
	check(max_middle>0. and max_middle<.032,"el centro conserva grava de menos de 3,2 cm")
	print("SUELO_CUEVA caras=%d (+%d) piezas=%d lajas_talladas=%d altura_centro_max=%.4f m"%
		[triangles,triangles-BASE_TRIANGLES,starts.size()-1,detailed,max_middle])

func check(ok:bool,label:String) -> void:
	print("SUELO_CUEVA ","OK " if ok else "FALLO ",label)
	if not ok: failures+=1
