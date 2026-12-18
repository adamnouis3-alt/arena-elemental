extends Node3D
const Land := preload("res://landscape/valley_data.gd")
const Site := preload("res://landscape/loma_layout.gd")
const HOUSE := "res://loma_v13/Casa-amueblada.tscn"
## Tamaño de la casa: todo lo de abajo está en metros del modelo; el nodo se escala (colisiones, escalera y cama siguen
## por to_global/to_local) para que quepa una elfa de 1,8 m con holgura.
const SCALE := 1.35
const FLOOR := .281
const LOFT := 3.313
const ENTRY := Vector3(-.69,.035,7.16)
const LADDER := [Vector3(-.79,FLOOR,-1.34),Vector3(-.79,.94,-1.92),Vector3(-.79,LOFT,-2.36),Vector3(-.79,LOFT,-1.19)]
const LADDER_D := [0.,.877,3.291,4.461]
const BENCH := Vector3(-3.44,.37,1.03)
const BENCH_EXIT := Vector3(-2.59,FLOOR,1.03)
const BED := Vector3(1.39,4.043,-.86)
const BED_EXIT := Vector3(.51,LOFT,-1.80)

var world
var room: Node3D
var solid: Array[Dictionary] = []
var ladder_progress := 0.0
var ladder_dir := 1.0
var ladder_moved := false

func install(w) -> bool:
	world=w
	var pack := load(HOUSE) as PackedScene
	if pack == null: return false
	position=Vector3(Site.SITE.x,Site.BASE,Site.SITE.y)
	rotation.y=Site.TURN
	scale=Vector3.ONE*SCALE
	room=pack.instantiate()
	room.colisiones_sala=false # PlayerSim uses its own swept geometry
	room.noche=.40
	process_priority=10 # después de room (luz_loma.gd ajustar)
	add_child(room)
	for g in room.find_children("*","GeometryInstance3D",true,false): g.set_meta("no_toon",true)
	for node in room.find_children("Hunyuan3D*","MeshInstance3D",true,false):
		var g:=node as MeshInstance3D
		for i in g.mesh.get_surface_count():
			var data:=g.mesh.surface_get_arrays(i)
			if not data[Mesh.ARRAY_COLOR] is PackedColorArray or data[Mesh.ARRAY_COLOR].is_empty(): continue
			var orig:=g.mesh.surface_get_material(i) as StandardMaterial3D
			if orig==null: continue
			var mat:=orig.duplicate() as StandardMaterial3D
			mat.vertex_color_use_as_albedo=true
			mat.vertex_color_is_srgb=false
			g.set_surface_override_material(i,mat)
			print("LOMA_VERTEX_COLOR ",g.name," verts=",data[Mesh.ARRAY_COLOR].size())

	_register()
	w.set_meta("loma_nav",self)
	w.set_meta("loma_spawn",to_global(ENTRY))
	w.P.pos=to_global(ENTRY)
	w.P.yaw=PI*.5;w.P.face=w.P.yaw;w.P.vis_rot=w.P.yaw
	print("LOMA_PLANTA1_READY root=",global_position," spawn=",w.P.pos," boxes=",solid.size())
	return true

## Luces de la casa (rendimiento): en Compatibility cada luz que toca una malla la vuelve a dibujar, y la casa tiene
## ~400 mallas. Las lámparas siguen la noche de verdad (antes noche=.40 fijo: encendidas a mediodía), se apagan lejos
## (LIGHT_FAR) y las sombras de luces puntuales solo se calculan con el jugador dentro. Corre tras luz_loma.gd.
const LIGHT_FAR := 55.0
func _process(_dt: float) -> void:
	if room == null or world == null: return
	var p: Vector3 = world.P.pos
	var inn := inside(p)
	var n: float = load("res://landscape/valley_night.gd").night_k(world)
	room.noche = maxf(n, .40 if inn else 0.0) # dentro, algo de luz cálida también de día
	var near := p.distance_to(global_position) < LIGHT_FAR
	for o in room.lamps:
		if not near: o.visible = false
		if o is OmniLight3D: o.shadow_enabled = inn
	if room.get("lumbre") != null:
		room.lumbre.shadow_enabled = inn
		if not near: room.lumbre.visible = false

func _box(p:Vector3,d:Vector3)->void:
	var lo:=to_global(p-d*.5);var hi:=to_global(p+d*.5)
	var b: Dictionary={"x0":minf(lo.x,hi.x),"x1":maxf(lo.x,hi.x),"z0":minf(lo.z,hi.z),"z1":maxf(lo.z,hi.z),"y0":lo.y,"y1":hi.y}
	solid.append(b)
	world.cols.add_city_box(b)

func _surface(x0:float,x1:float,z0:float,z1:float,y0:float,y1:float)->void:
	var lo:=to_global(Vector3(x0,y0,z0));var hi:=to_global(Vector3(x1,y1,z1))
	var height:=func(x:float,_z:float)->float:
		return lerpf(lo.y,hi.y,clampf(inverse_lerp(lo.x,hi.x,x),0.,1.))
	world.cols.add_city_surf({"x0":minf(lo.x,hi.x),"x1":maxf(lo.x,hi.x),"z0":minf(lo.z,hi.z),"z1":maxf(lo.z,hi.z),"h":height})

func _register() -> void:
	_surface(-4.21,4.21,-3.68,3.68,FLOOR,FLOOR)
	_surface(-4.39,2.38,3.68,6.38,.006,.006)
	_surface(-1.36,-.03,3.64,4.74,FLOOR,.006)
	_surface(-1.59,.18,6.37,7.25,.006,-.024)
	_box(Vector3(-2.81,1.66,3.63),Vector3(2.90,3.32,.37))
	_box(Vector3(2.12,1.66,3.63),Vector3(4.28,3.32,.37))
	_box(Vector3(-.69,2.95,3.62),Vector3(1.34,.83,.37))
	_box(Vector3(0,1.66,-3.63),Vector3(8.52,3.32,.37))
	_box(Vector3(4.11,1.66,0),Vector3(.36,3.32,7.30))
	_box(Vector3(-4.11,1.66,0),Vector3(.36,3.32,7.30))
	_box(Vector3(-2.77,.74,-1.0),Vector3(2.23,1.45,1.70))
	_box(Vector3(1.43,.67,.56),Vector3(1.23,.77,1.79))
	_box(Vector3(.66,.5,1.80),Vector3(.38,.47,.38))
	_box(Vector3(2.40,.5,.18),Vector3(.38,.47,.38))
	_box(Vector3(1.37,.78,-3.03),Vector3(2.14,1.05,.72))
	_box(Vector3(-3.48,.77,1.03),Vector3(.77,.94,1.87))
	# Closed chest footprint; lid does not change player obstruction.
	_box(Vector3(3.20,.558,-1.60),Vector3(.48,.554,.85))
	for x in [-4.12,-1.98,1.84]: _box(Vector3(x,1.25,5.85),Vector3(.32,2.50,.32))
	_surface(-2.34,2.50,-1.62,-.18,LOFT,LOFT)
	_surface(-2.34,-1.36,-3.395,-1.62,LOFT,LOFT)
	_surface(-.15,2.50,-3.395,-1.62,LOFT,LOFT)
	_box(Vector3(.10,3.76,-.105),Vector3(4.88,.94,.13))
	_box(Vector3(-2.34,3.78,-1.64),Vector3(.13,.96,2.95))
	_box(Vector3(2.52,3.78,-1.64),Vector3(.13,.96,2.95))
	_box(Vector3(1.56,3.63,-1.77),Vector3(1.19,.67,2.16))
	_box(Vector3(-1.88,3.59,-.55),Vector3(1.02,.52,.62))
	_box(Vector3(2.30,3.58,-2.25),Vector3(.49,.53,.45))
	_box(Vector3(.08,4.14,-3.63),Vector3(4.84,1.65,.42))

func camera_blocked(p:Vector3) -> bool:
	for b in solid:
		if p.x>b.x0-.13 and p.x<b.x1+.13 and p.z>b.z0-.13 and p.z<b.z1+.13 and p.y>b.y0-.08 and p.y<b.y1+.09: return true
	var q:=to_local(p)
	return q.y > 3.16 and q.y < 3.41 and _loft_solid(q.x,q.z)

func inside(p:Vector3) -> bool:
	var q:=to_local(p)
	return absf(q.x)<4.03 and absf(q.z)<3.47 and q.y>=-.2 and q.y<5.7

func _loft_solid(x:float,z:float) -> bool:
	return x > -2.35 and x < 2.51 and z > -3.4 and z < -.18 and (z > -1.62 or x < -1.36 or x > -.15)

func ceiling_y(prior:Vector3,pos:Vector3,body_h:float) -> float:
	var a:=to_local(prior);var q:=to_local(pos)
	if q.y <= a.y or not inside(pos): return INF
	var bl:=body_h/SCALE # el cuerpo en metros del modelo
	if a.y+bl<=3.215 and q.y+bl>3.215 and _loft_solid(q.x,q.z):
		return global_position.y+(3.213-bl)*SCALE
	var roof:=maxf(3.04,7.13-.90*absf(q.x))
	if a.y+bl<roof and q.y+bl>roof:
		return global_position.y+(roof-bl-.015)*SCALE
	return INF

func ladder_active() -> bool:
	return world!=null and bool(world.P.get_meta("loma_ladder",false))

func _ladder_end() -> int:
	if world == null: return -1
	var p:Vector3=to_local(world.P.pos)
	if p.distance_to(LADDER[0])<.63: return 0
	if p.distance_to(LADDER.back())<.59: return 1
	return -1

func rest_mode() -> String:
	return String(world.P.get_meta("loma_rest","")) if world != null else ""

func _rest_target() -> String:
	if world == null:return ""
	var q:Vector3=to_local(world.P.pos)
	if q.distance_to(BENCH_EXIT)<.61: return "bench"
	if q.distance_to(BED_EXIT)<.55: return "bed"
	return ""

func interact_rest() -> bool:
	if not world.playing or world.ui_open or ladder_active() or not world.P.on_ground or world.P.mount!=null or world.P.fly or world.P.dead>0: return false
	var p=world.P
	if not rest_mode().is_empty():
		p.pos=p.get_meta("loma_rest_exit")
		p.remove_meta("loma_rest")
		p.remove_meta("loma_rest_exit")
		p.vel=Vector3.ZERO
		p.on_ground=true
		return true
	var mode:=_rest_target()
	if mode.is_empty(): return false
	p.set_meta("loma_rest",mode)
	p.set_meta("loma_rest_exit",to_global(BENCH_EXIT if mode=="bench" else BED_EXIT))
	p.pos=to_global(BENCH if mode=="bench" else BED)
	p.yaw=0. if mode=="bench" else -PI*.5
	p.face=p.yaw;p.vis_rot=p.yaw
	p.vel=Vector3.ZERO;p.atk=null;p.mantle=null;p.roll_t=0.;p.adash_t=0.;p.dash_t=0.;p.hs=0.
	return true

func rest_tick() -> bool:
	if rest_mode().is_empty():return false
	var p=world.P
	if p.dead>0 or p.cap!="" or p.fly or p.mount!=null:
		p.remove_meta("loma_rest");p.remove_meta("loma_rest_exit")
		return false
	p.vel=Vector3.ZERO;p.hs=0.;p.on_ground=true
	return true

func prompt() -> String:
	if ladder_active(): return "W · Avanzar por la escalera   S · Retroceder"
	if not rest_mode().is_empty(): return "[E] Levantarse"
	var end := _ladder_end()
	if end<0:
		var rest:=_rest_target()
		if rest=="bench": return "[E] Sentarse junto al fuego"
		if rest=="bed": return "[E] Tumbarse en la cama"
	return "E · Subir al desván" if end==0 else ("E · Bajar de la escalera" if end==1 else "")

func begin_ladder() -> bool:
	if not world.playing or world.ui_open or ladder_active() or not world.P.on_ground or world.P.mount!=null or world.P.fly or world.P.dead>0: return false
	var end:=_ladder_end()
	if end < 0: return false
	ladder_dir=1. if end==0 else -1.
	ladder_moved=false
	ladder_progress=0. if end==0 else float(LADDER_D.back())
	var p=world.P
	p.set_meta("loma_ladder",true)
	p.vel=Vector3.ZERO
	p.mantle=null;p.roll_t=0.;p.adash_t=0.;p.dash_t=0.;p.atk=null
	return true

## Agarre automático: andar hacia el pie o el borde de la escalera la coge sin pulsar E. Hay que soltar W antes de
## volver a agarrarla (si no, al bajar se volvería a subir).
var _auto_ready := true
func ladder_tick(dt:float)->bool:
	if not ladder_active():
		var fw0:float=float(world.input.fw) if world.playing and not world.ui_open else 0.
		var p0=world.P
		if fw0 <= 0.05 or _ladder_end() < 0: _auto_ready = true
		elif _auto_ready and p0.on_ground and not p0.swim and p0.dead <= 0 and begin_ladder(): _auto_ready = false
		if not ladder_active(): return false
	var p=world.P
	if p.dead>0 or p.fly or p.mount!=null or p.cap!="":
		p.remove_meta("loma_ladder")
		return false
	var fw:float=float(world.input.fw) if world.playing and not world.ui_open else 0.
	var old:=ladder_progress
	var pace:=1.00
	ladder_progress=clampf(ladder_progress+fw*ladder_dir*dt*pace,0.,float(LADDER_D.back()))
	var idx:=0
	while idx<2 and ladder_progress>float(LADDER_D[idx+1]):idx+=1
	var target:Vector3 = LADDER[idx].lerp(LADDER[idx+1],inverse_lerp(float(LADDER_D[idx]),float(LADDER_D[idx+1]),ladder_progress))
	var prev:Vector3=p.pos
	p.pos=p.pos.move_toward(to_global(target),dt*1.35*SCALE)
	p.vel=Vector3.ZERO
	p.hs=Vector2(p.pos.x-prev.x,p.pos.z-prev.z).length()/maxf(dt,.001)
	p.face=PI*.5;p.vis_rot=PI*.5
	p.on_ground=false;p.climb=true
	if absf(old-ladder_progress)>.00001: ladder_moved=true
	var at_end:=ladder_progress<.001 or ladder_progress>float(LADDER_D.back())-.001
	if at_end and p.pos.distance_to(to_global(target))<.035 and ladder_moved:
		p.pos=to_global(target);p.on_ground=true;p.climb=false;p.jumps=0
		p.remove_meta("loma_ladder")
	return true
