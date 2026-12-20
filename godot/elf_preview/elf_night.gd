extends Node
## A small, neutral bounce belongs only to the playable avatar. Color/sky/fog on the world are untouched.
const LAYER := 1 << 19
const SURF_SHADERS := ["eye.gdshader","tela_suelo.gdshader","aplique_suelo.gdshader","bosque_exterior.gdshader","velo_savia.gdshader","aguamarina.gdshader","sien_seda.gdshader","hair_scalp.gdshader"]
var shaders: Array[ShaderMaterial] = []
var standard: Array[StandardMaterial3D] = []
var standard_energy: PackedFloat32Array = []
var fill: OmniLight3D
var last := -1.0

func install(elf: Node3D) -> void:
	var seen: Dictionary = {}
	for node in elf.find_children("*","MeshInstance3D",true,false):
		var g := node as MeshInstance3D
		if g.mesh == null: continue
		g.layers |= LAYER
		for i in g.mesh.get_surface_count():
			var m := g.get_active_material(i)
			if m == null or seen.has(m.get_instance_id()): continue
			seen[m.get_instance_id()] = true
			if m is ShaderMaterial and m.shader != null and m.shader.resource_path.get_file() in SURF_SHADERS:
				shaders.append(m)
			elif m is StandardMaterial3D and m.emission_enabled:
				standard.append(m)
				standard_energy.append(m.emission_energy_multiplier)
	fill=OmniLight3D.new()
	fill.name="NeutralNightBounce"
	fill.light_cull_mask=LAYER
	fill.light_color=Color(1.0,.90,.81)
	fill.omni_range=3.0
	fill.omni_attenuation=1.33
	fill.shadow_enabled=false
	fill.light_specular=.19
	fill.light_energy=0.
	elf.add_child(fill)
	print("ELF_NIGHT_READY shaders=",shaders.size()," standard=",standard.size()," mask=",LAYER)

func update(elf:Node3D, cam:Camera3D, n:float) -> void:
	if fill==null:return
	fill.visible=elf.visible and n>.025
	if fill.visible:
		# Off-axis bounce, not a headlamp. Its cull mask excludes the ground and other actors.
		var dir:=Vector3(0.,0.,1.)
		if cam!=null:
			dir=cam.global_position-elf.global_position;dir.y=0.
			dir=dir.normalized() if dir.length_squared()>.03 else Vector3(0.,0.,1.)
		var side:=Vector3(-dir.z,0.,dir.x)
		fill.global_position=elf.global_position+Vector3.UP*1.61+dir*1.04+side*.77
		fill.light_energy=.24*n
	if absf(last-n)<.005:return
	last=n
	for m in shaders:m.set_shader_parameter("character_night",n)
	for i in standard.size():
		standard[i].emission_energy_multiplier=standard_energy[i]*lerpf(1.,.08,n)
