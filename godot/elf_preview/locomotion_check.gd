extends SceneTree
# QA runs with an isolated XDG_DATA_HOME; position inputs are synthetic.
const STEP := 1.0 / 60.0
const ElfSkin := preload("res://scripts/game/elf_skin.gd")
const Player := preload("res://scripts/sim/player_state.gd")
const Avatar := preload("res://elf_preview/avatar.gd")
var avatar: Node3D
var hero: Node3D
var p
func _initialize() -> void:
	call_deferred("_run")
func need(ok: bool, why: String) -> void:
	if not ok:
		push_error(why)
		quit(1)
		assert(ok, why)
func sample(vel: Vector2, keys: Dictionary, time: float) -> void:
	for i in roundi(time / STEP):
		p.pos += Vector3(vel.x,0.,vel.y)*STEP
		hero.position=p.pos
		p.vel.x=vel.x
		p.vel.z=vel.y
		avatar.tick(hero,p,keys,STEP)
		avatar.ap.advance(STEP)
func current() -> String:
	return String(avatar.ap.current_animation)
func _run() -> void:
	ElfSkin.set_choice("elfa",false)
	avatar=Avatar.new()
	root.add_child(avatar)
	avatar.load_avatar()
	need(avatar.loaded,"elf rig loaded")
	avatar.build_menu()
	var buttons: Array=avatar.panel.find_children("*","OptionButton",true,false)
	need(buttons.size()==3, "wardrobe choices")
	for i in 3:
		buttons[0].item_selected.emit(i)
		need(avatar.look==i,"dress selection %d"%i)
	hero=Node3D.new()
	root.add_child(hero)
	p=Player.new()
	p.yaw=0.0 # test velocities point along +Z for W
	p.on_ground=true
	var walk := {"fw":1.0,"st":0.0,"run":false}
	var run := {"fw":1.0,"st":0.0,"run":true}
	sample(Vector2.ZERO,walk,.4)
	need(current()=="Idle_Vestido","blocked: keys held yet no foot stepping")
	sample(Vector2(0.,1.088),walk,.65)
	need(current()=="mujer_andar_fem" and not hero.visible,"feminine walk and only elf visible")
	var fullg: float=avatar.ap.speed_scale
	sample(Vector2(0.,.50),walk,.6)
	need(current()=="mujer_andar_fem" and avatar.ap.speed_scale < fullg*.65,"slower feet during actual slower displacement")
	buttons[1].item_selected.emit(1)
	sample(Vector2(0.,1.52),walk,.55)
	need(current()=="mujer_andar_normal","normal walk")
	need(absf(avatar.ground_pace(true)-3.70)<.001 and not avatar.run_fem,"normal run is default, independent of walk")
	sample(Vector2(0.,avatar.ground_pace(true)),run,.65)
	need(current()=="mujer_correr_normal" and avatar.ap.speed_scale > .99 and avatar.ap.speed_scale <= 1.0,"normal run at its native tempo")
	var fast:float=avatar.ap.speed_scale
	buttons[2].item_selected.emit(1)
	need(absf(avatar.ground_pace(true)-2.34)<.001 and avatar.run_fem and not avatar.fem,"feminine run independently selectable")
	sample(Vector2(0.,avatar.ground_pace(true)),run,.60)
	need(current()=="mujer_correr_fem" and avatar.ap.speed_scale > .99 and avatar.ap.speed_scale <= 1.0,"feminine run at its native tempo")
	var graceful:float=avatar.ap.speed_scale
	sample(Vector2(0.,5.2),run,.40)
	need(avatar.ap.speed_scale <= 1.0,"gait playback never accelerates beyond source even if displaced quickly")
	buttons[2].item_selected.emit(0)
	sample(Vector2(0.,avatar.ground_pace(true)),run,.55)
	p.fr_tired=true
	sample(Vector2(0.,1.52),run,.60)
	need(current()=="mujer_andar_normal","out of breath transitions to walk")
	p.fr_tired=false
	sample(Vector2.ZERO,run,.55)
	need(current()=="Idle_Vestido","held sprint against obstacle eventually idle")
	p.face_t=2.0
	sample(Vector2(-1.11,0.),{"st":1.0,"guard":true},.6)
	need(current()=="mujer_lado_der_andar","right directional clip")
	sample(Vector2(1.11,0.),{"st":-1.0,"guard":true},.6)
	need(current()=="mujer_lado_izq_andar","left directional clip")
	sample(Vector2(0.,-1.08),{"fw":-1.0,"guard":true},.6)
	need(current()=="esp1_atras","backward directional clip")
	p.face_t=0.0
	sample(Vector2(0.,-1.088),{"fw":-1.0},.8)
	need(absf(wrapf(avatar.global_rotation.y-PI,-PI,PI))<.25 and current()=="mujer_andar_normal","unlocked movement faces heading smoothly")
	p.sneak=true
	sample(Vector2(0.,-.81),walk,.45)
	need(current()=="Crouch_Fwd_Loop","moving crouch")
	p.sneak=false
	p.on_ground=false
	p.vel.y=4.0
	sample(Vector2(0.,-.55),walk,.05)
	need(current()=="Jump_Start","jump start")
	p.vel.y=-.4
	sample(Vector2(0.,-.55),walk,.20)
	need(current()=="Jump_Loop","jump airborne")
	p.on_ground=true
	p.land_t=.3
	sample(Vector2(0.,-.18),walk,.06)
	need(current()=="Jump_Land","jump landing")
	p.land_t=0.0
	sample(Vector2.ZERO,{},.6)
	need(current()=="Idle_Vestido","land does not repeat")
	avatar.cast()
	need(current()=="Poder_Naturaleza" and avatar.fx.power_on and avatar.ap.speed_scale==1.0,"nature cast at own rate")
	need(avatar.retrato.eyes[0][1].get_shader_parameter("emerald_power")==1.0,"emerald iris shader")
	print("PLANTA_ELF_LOCOMOTION_OK 3 wardrobe looks; both walks and runs; speeds walk %.3f, normal run %.3f, feminine run %.3f; blocked, tired, blocked sprint, strafe both sides, reverse, facing, crouch, jump stages, cast and aura."%[fullg,fast,graceful])
	quit()
