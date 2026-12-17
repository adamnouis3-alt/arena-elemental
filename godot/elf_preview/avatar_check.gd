extends SceneTree
# Headless check; no simulation or player input injected into the live game.
func _initialize() -> void:
	call_deferred("_run")

func require0(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		quit(1)
		assert(ok, message)

func _run() -> void:
	var avatar := preload("res://elf_preview/avatar.gd").new()
	root.add_child(avatar)
	avatar.load_avatar()
	require0(avatar.loaded,"elf rig loaded")
	avatar.build_menu()
	var buttons := avatar.panel.find_children("*","OptionButton",true,false)
	require0(buttons.size()==2,"wardrobe choices")
	require0(buttons[0].item_count==3,"three dress styles")
	for i in 3:
		buttons[0].item_selected.emit(i)
		require0(avatar.look==i,"dress selection %d" % i)
	var hero := Node3D.new()
	root.add_child(hero)
	var p := preload("res://scripts/sim/player_state.gd").new()
	var walk := {"fw":1.0,"st":0.0,"run":false}
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="mujer_andar_fem" and not hero.visible,"feminine walk and only elf visible")
	buttons[1].item_selected.emit(1)
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="mujer_andar_normal","normal walk")
	walk.run=true
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="mujer_correr_fem","feminine run")
	p.sneak=true
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="Crouch_Fwd_Loop","moving crouch")
	p.sneak=false
	p.on_ground=false
	p.vel.y=4.0
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="Jump_Start","jump start")
	p.vel.y=-.4
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="Jump_Loop","jump airborne")
	p.on_ground=true
	p.land_t=.3
	avatar.tick(hero,p,walk,.016)
	require0(avatar.ap.current_animation=="Jump_Land","jump landing")
	p.land_t=0.
	avatar.cast()
	require0(avatar.ap.current_animation=="Poder_Naturaleza" and avatar.fx.power_on,"nature cast and aura")
	require0(avatar.retrato.eyes[0][1].get_shader_parameter("emerald_power")==1.0,"emerald iris shader")
	print("PLANTA_ELF_QA_OK: 3 wardrobe looks; both walks; run; crouch; jump start, air, land; nature cast + aura + emerald iris")
	quit()
