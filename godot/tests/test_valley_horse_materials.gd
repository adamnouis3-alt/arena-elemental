extends SceneTree

const Horse:=preload("res://scripts/game/oath_horse.gd")
const MeshData:=preload("res://scripts/game/horse_mesh.gd")
const Mob:=preload("res://scripts/game/mob_models.gd")
const Visual:=preload("res://scripts/game/creature_visual.gd")
var bad:=0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var natural:=Mob.build("caballo",{"coat":"grey","valley_natural_fauna":true})
	var old:=Mob.build("caballo",{"coat":"grey"})
	root.add_child(natural)
	root.add_child(old)
	var g:Horse.Gait=natural.get_meta("extra").horse
	var original:Horse.Gait=old.get_meta("extra").horse
	var pbr:=g.body.mesh.surface_get_material(0) as ShaderMaterial
	check(pbr!=null and pbr.shader.resource_path.ends_with("horse_valley_hide.gdshader"),"pelaje PBR del valle")
	check(original.body.mesh.surface_get_material(0) is StandardMaterial3D and not original.valley_natural,"caballo de otro mapa intacto")
	check(g.body.mesh!=original.body.mesh and g.skel.get_bone_count()==original.skel.get_bone_count() and g.body.skin==original.body.skin,"perfiles independientes, misma armadura y esqueletos")
	var mapped:PackedVector2Array=g.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	check(mapped.size()>1000 and not pbr.get_shader_parameter("coats")==null,"pelaje con atlas y coordenadas locales para que no deslice")
	var hi:StandardMaterial3D=g.body.mesh.surface_get_material(2)
	var legacy_hi:StandardMaterial3D=original.body.mesh.surface_get_material(2)
	check(hi.shading_mode!=BaseMaterial3D.SHADING_MODE_UNSHADED and hi.albedo_color.r<.5 and legacy_hi.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED,"reflejo tenue y físico solo en el valle")
	var mane:=g.body.mesh.surface_get_material(3) as ShaderMaterial
	check(mane!=null and mane.shader.resource_path.ends_with("horse_valley_hair.gdshader") and "ALPHA_SCISSOR_THRESHOLD" in mane.shader.code and "TIME" in mane.shader.code,"crin alpha-scissor animada")
	# El morro del valle se sombrea en la piel, no con la pegatina visible del mapa viejo.
	var eye:StandardMaterial3D=g.body.mesh.surface_get_material(1)
	var old_eye:StandardMaterial3D=original.body.mesh.surface_get_material(1)
	check(eye.roughness>old_eye.roughness and eye.metallic_specular<old_eye.metallic_specular,
		"ojo más profundo con reflejo pequeño, no una esfera pulida")
	check("pit_core" in pbr.shader.code and "eyelid" in pbr.shader.code and "follicles" in pbr.shader.code and "float ear" in pbr.shader.code,
		"ollares, párpados, folículos y orejas dibujados en el cuero")
	var detail:=g.body.mesh.surface_get_arrays(g.body.mesh.get_surface_count()-1)
	var whiskers:PackedVector3Array=detail[Mesh.ARRAY_VERTEX]
	var detail_bones:PackedInt32Array=detail[Mesh.ARRAY_BONES]
	var anchored:=not whiskers.is_empty() and whiskers.size()<=24*18
	for i in whiskers.size():
		anchored=anchored and detail_bones[i*4]==Horse.HEAD and whiskers[i].z< -1.50
	check(whiskers.size()>=12*18 and anchored,"las vibrisas finas siguen la cabeza, sin calcomanía exterior")
	var count:=g.body.mesh.get_surface_count()
	var material:=g.body.get_surface_override_material(0)
	var shadow:=MeshData.coat_mesh("sombra",false,true)
	check(shadow.surface_get_material(0) is StandardMaterial3D and shadow.get_surface_count()==1,"corcel sombrío original")
	g.set_coat("chestnut")
	check(g.body.mesh.get_surface_count()==count and g.body.get_surface_override_material(0)==material and g.body.mesh==MeshData.coat_mesh("chestnut",true,true),"conserva variante PBR al cambiar a capa alazana")
	g.set_tack(true)
	var phase:=g.phase
	for i in 12:
		g.pose(8.0,1./60.,false)
	check(g.tack.visible and g.gait=="gallop" and g.phase!=phase,"silla y galope del rig original")
	var visual:=Visual.new()
	visual.set_meta("coat_id","valley_horse_qa")
	visual.set_meta("valley_natural_fauna",true)
	visual.setup("caballo")
	root.add_child(visual)
	var generated:Horse.Gait=visual.get_meta("mm_extra").horse
	check(generated.valley_natural,"CreatureVisual aplica el perfil de Planta 1 antes de la malla")
	visual.set_flash(.20,"#ffdddd")
	var flash:Color=(generated.body.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("flash")
	visual.set_flash(0.,"#ffdddd")
	check(flash.r>0. and (generated.body.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("flash")==Color.BLACK,"copia PBR conserva respuesta de impactos")
	quit(1 if bad>0 else 0)

func check(ok:bool,label:String) -> void:
	print("CABALLO_VALLE_QA ","OK " if ok else "FALLO ",label)
	if not ok: bad+=1
