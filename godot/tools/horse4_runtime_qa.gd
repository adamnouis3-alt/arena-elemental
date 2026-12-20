extends SceneTree

const Horse4 := preload("res://scripts/game/horse4_runtime.gd")
const Mob := preload("res://scripts/game/mob_models.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("HORSE4_QA_FAIL " + reason)
	quit(12)

func run() -> void:
	var model := Mob.build("caballo", {"coat":"chestnut", "valley_natural_fauna":true})
	root.add_child(model)
	await process_frame
	var gait = model.get_meta("extra").get("horse")
	if gait == null:
		fail("native gait missing")
		return
	Horse4.selection["horse4_test"] = 0
	var o := {"id":"horse4_test","air":false,"mounted_visual":true,"tame":true}
	for i in 180:
		gait.horse4.step(gait.root,gait.body,gait.tack,0.,.016,"stand",o,0.,false)
		if gait.horse4.actor != null and gait.horse4._coat == "Castano":
			break
		await process_frame
	var h = gait.horse4
	if h.actor == null or gait.body.visible:
		fail("detailed Horse4 never became visible")
		return
	print("HORSE4_QA_MODEL ",h.player.get_animation_list()," ",h.skin.get_bone_count())
	var counts := {}
	for v in [["walk",1.3,&"walk"],["trot",4.4,&"trot"],["gallop",7.1,&"canter"],["gallop",13.5,&"gallop"]]:
		for settle in 24:
			h.step(gait.root,gait.body,gait.tack,float(v[1]),.033,String(v[0]),o,.03,false)
			await process_frame
		counts[v[2]]=h._active
		if h._active != v[2]:
			fail("gait mismatch %s" % counts)
			return
	var seen := {}
	var sizes := {}
	for i in 8:
		var label: String = Horse4.next_for("horse4_test")
		h.step(gait.root,gait.body,gait.tack,1.3,.033,"walk",o,0.,false)
		await process_frame
		seen[h._coat]=label
		var mane := h.actor.find_child("Mane",true,false) as MeshInstance3D
		var tail := h.actor.find_child("Tail",true,false) as MeshInstance3D
		var lock := mane.get_active_material(0) as ShaderMaterial
		var free_tail := tail.get_active_material(0) as ShaderMaterial
		if lock==null or lock.get_shader_parameter("albedo_tex")==null or lock.shader!=preload("res://elf_preview/hair.gdshader") or free_tail==null or free_tail.get_shader_parameter("albedo_tex")==null or free_tail.shader!=lock.shader:
			fail("Mane texture lost or applied to the tail for "+h._coat)
			return
		sizes[h._coat]=Horse4.BUILDS[h._coat].y
		for mi: MeshInstance3D in h.actor.find_children("*","MeshInstance3D",true,false):
			if not mi.has_meta("no_toon"):
				fail("PBR exclusion missing "+mi.name)
				return
	if seen.size()!=8:
		fail("not all eight coats available %s" % seen)
		return
	h.step(gait.root,gait.body,gait.tack,6.1,.033,"trot",o,0.,true)
	if h._active != &"rear":
		fail("rear")
		return
	o.air=true
	for i in 19:
		h.step(gait.root,gait.body,gait.tack,10.,.033,"gallop",o,0.,false)
	var air_time: float = h.player.current_animation_position
	if h._active != &"jump" or not air_time>1.75:
		fail("air timeline %s" % air_time)
		return
	o.air=false
	for i in 13:
		h.step(gait.root,gait.body,gait.tack,4.0,.030,"trot",o,0.,false)
		await process_frame
	if h._active != &"trot" or h._recover>=0:
		fail("failed to recover locomotion")
		return
	# Real game asset request, compressed textures and all three PBR channels.
	var good := false
	for i in 200:
		h.step(gait.root,gait.body,gait.tack,0.0,.029,"stand",o,0.,false)
		var m:= (h._photo_body as MeshInstance3D).get_active_material(0) as StandardMaterial3D
		if m!=null and m.albedo_texture!=null and m.normal_texture!=null:
			if m.albedo_texture.get_width()==3072 and m.normal_texture.get_width()==3072 and m.roughness_texture!=null:
				good=true
				break
		await create_timer(.02).timeout
	if not good:
		fail("HQ coat did not load at 3K")
		return
	print("HORSE4_FINAL_HQ_PASS")
	print("HORSE4_QA_PASS clips=",counts," coats=",seen," size_profile=",sizes," midair_time=",air_time," appearance_cache=",Horse4._recent.size())
	quit()
