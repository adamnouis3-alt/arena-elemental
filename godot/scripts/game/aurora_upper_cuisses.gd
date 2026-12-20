extends RefCounted
## Two real overlapping upper cuisses. Their lower ends follow each thigh;
## the concealed top stays against the pelvis under the skirt plates.
const OUTLINE := [
	Vector2(.072,-.791), Vector2(.151,-.771), Vector2(.211,-.820),
	Vector2(.210,-.910), Vector2(.188,-.973), Vector2(.108,-.995),
	Vector2(.066,-.935), Vector2(.053,-.855),
]
const CENTER := Vector2(.135,-.874)

static func add_pair(armor: Skeleton3D) -> void:
	var hips := armor.find_bone("Hips")
	if hips < 0: return
	var colors := StandardMaterial3D.new()
	colors.resource_name = "Aurora · overlapping blue steel cuisses"
	colors.albedo_color = Color("#334d78")
	colors.vertex_color_use_as_albedo = true
	colors.metallic = .76
	colors.roughness = .52
	colors.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fine := preload("res://scripts/game/aurora_sapphire_finish.gd").maps("res://assets/aurora_horse_playtest/cc0_steel/source/Metal032_1K-JPG_NormalGL.jpg",true)
	colors.normal_enabled = fine != null
	colors.normal_texture = fine
	colors.normal_scale = .10
	colors.uv1_scale = Vector3(3.,3.,1.)
	for side in [".L",".R"]:
		var thigh := armor.find_bone("Thigh"+side)
		if thigh < 0: continue
		var sign_x := signf(armor.get_bone_global_rest(thigh).origin.x)
		if absf(sign_x)<.5: continue
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in OUTLINE.size():
			var a: Vector2 = OUTLINE[i]
			var b: Vector2 = OUTLINE[(i+1)%OUTLINE.size()]
			var ia := CENTER.lerp(a,.91)
			var ib := CENTER.lerp(b,.91)
			tri(mesh, CENTER, ia, ib, sign_x, 1,1,1)
			tri(mesh, ia, a, b, sign_x, 1,0,0)
			tri(mesh, ia, b, ib, sign_x, 1,0,1)
			tri(mesh, a, a, b, sign_x, 0,-1,-1)
			tri(mesh, a, b, b, sign_x, 0,-1,0)
			tri(mesh, CENTER, b, a, sign_x, -1,-1,-1)
		mesh.set_material(colors)
		mesh.generate_tangents()
		var shell := MeshInstance3D.new()
		shell.name = "UpperCuisse" + side
		shell.mesh = mesh.commit()
		var binding := Skin.new()
		binding.add_named_bind("Hips",armor.get_bone_global_rest(hips).affine_inverse())
		binding.add_named_bind("Thigh"+side,armor.get_bone_global_rest(thigh).affine_inverse())
		shell.skin = binding
		shell.skeleton = NodePath("..")
		shell.set_meta("no_toon",true)
		shell.set_meta("no_outline",true)
		# Keep these separate from PlateMounts' imported per-bone plates.
		armor.add_child(shell)
	print("AURORA_UPPER_CUISSES_READY")

static func tri(mesh:SurfaceTool,a:Vector2,b:Vector2,c:Vector2,s:float,ia:int,ib:int,ic:int)->void:
	vertex(mesh,a,s,ia)
	# Mirroring coordinates reverses polygon winding. Reverse indices on
	# that side so both fronts receive the same-sided lighting.
	if s<0.:
		vertex(mesh,c,s,ic)
		vertex(mesh,b,s,ib)
	else:
		vertex(mesh,b,s,ib)
		vertex(mesh,c,s,ic)

static func vertex(mesh:SurfaceTool,p:Vector2,s:float,layer:int)->void:
	var top := smoothstep(-.98,-.79,p.y)
	var x := p.x*s
	# Convex front to sit outside the backing, with the top tucked behind
	# the center skirt plate. Closed 4 mm rolled rim.
	var z := .149-.027*top - .024*pow(absf(p.x-.134)/.085,1.35)
	z += .003 if layer==1 else (-.004 if layer<0 else 0.)
	var thigh_weight := lerpf(.96,.24,smoothstep(-.948,-.788,p.y))
	mesh.set_bones(PackedInt32Array([0,1,0,0]))
	mesh.set_weights(PackedFloat32Array([1.-thigh_weight,thigh_weight,0.,0.]))
	mesh.set_uv(Vector2(p.x*7.,(p.y+.99)*7.))
	var l := .93 if layer==1 else (.76 if layer<0 else 1.)
	mesh.set_color(Color(l,l,l))
	mesh.set_normal(Vector3((p.x-.134)*3.2*s,.10,1.).normalized()*(1. if layer>=0 else -1.))
	mesh.add_vertex(Vector3(x,p.y,z))
