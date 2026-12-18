extends "res://loma_v12/luz_loma.gd"
## Standard Godot Physics collision package. Independent of Planta 1's world.
@export var colisiones_sala := true
var fuego: Array[MeshInstance3D] = []
var lumbre: OmniLight3D
var suelo: StaticBody3D
var ceniza: MultiMeshInstance3D
var polvo: MultiMeshInstance3D
var audio_hogar: AudioStreamPlayer3D

func _ready() -> void:
 super._ready()
 if colisiones_sala: preparar_colisiones()
 crear_fuego()
 audio_hogar=AudioStreamPlayer3D.new()
 var loop := preload("res://loma_v12/brasas-suaves.wav").duplicate() as AudioStreamWAV
 loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
 loop.loop_begin=0
 loop.loop_end=192000
 audio_hogar.stream=loop
 audio_hogar.unit_size=1.6
 audio_hogar.max_distance=7.6
 audio_hogar.volume_db=-17.0
 add_child(audio_hogar)
 audio_hogar.position=Vector3(-2.77,.68,-1.07)
 if hogar_encendido: audio_hogar.play()
 ceniza=particulas("Chispas del hogar",28,Color("#ffb56a"),true)
 polvo=particulas("Polvo en la luz de la ventana",30,Color("#f2dfb6"),false)

func caja(n:String, p:Vector3, d:Vector3, curva := 0.0) -> void:
 var c := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size=d
 c.name=n
 c.shape=shape
 suelo.add_child(c)
 c.position=p
 c.rotation_degrees.x=curva

func preparar_colisiones() -> void:
 suelo=StaticBody3D.new()
 suelo.name="ColisionesCasa"
 add_child(suelo)
 caja("Piso de la sala",Vector3(0,.14,0),Vector3(8.42,.28,7.36))
 caja("Porche",Vector3(-1.0,-.045,5.04),Vector3(6.76,.10,2.67))
 caja("Rampa discreta del umbral",Vector3(-.69,.105,3.98),Vector3(1.28,.115,1.08),16.0)
 caja("Fachada izquierda",Vector3(-2.81,1.66,3.63),Vector3(2.90,3.32,.37))
 caja("Fachada derecha",Vector3(2.12,1.66,3.63),Vector3(4.28,3.32,.37))
 caja("Dintel",Vector3(-.69,2.95,3.62),Vector3(1.34,.83,.37))
 caja("Pared de fondo",Vector3(0,1.66,-3.63),Vector3(8.52,3.32,.37))
 caja("Pared este",Vector3(4.11,1.66,0),Vector3(.36,3.32,7.3))
 caja("Pared oeste",Vector3(-4.11,1.66,0),Vector3(.36,3.32,7.3))
 caja("Hogar",Vector3(-2.77,.74,-1.0),Vector3(2.23,1.45,1.7))
 caja("Mesa",Vector3(1.43,.67,.56),Vector3(1.23,.77,1.79))
 caja("Taburete izquierda",Vector3(.66,.5,1.8),Vector3(.38,.47,.38))
 caja("Taburete derecha",Vector3(2.4,.5,.18),Vector3(.38,.47,.38))
 caja("Banco",Vector3(1.37,.78,-3.03),Vector3(2.14,1.05,.72))
 caja("Escalera",Vector3(-.79,1.65,-2.36),Vector3(1.06,2.72,.24),13.1)
 caja("Poste izquierdo del porche",Vector3(-4.12,1.25,5.85),Vector3(.32,2.5,.32))
 caja("Poste centro del porche",Vector3(-1.98,1.25,5.85),Vector3(.32,2.5,.32))
 caja("Poste derecho del porche",Vector3(1.84,1.25,5.85),Vector3(.32,2.5,.32))
 caja("Banco de fuego",Vector3(-3.48,.77,1.03),Vector3(.77,.94,1.87))
 caja("Piso alto principal",Vector3(.08,3.257,-.90),Vector3(4.84,.104,1.44))
 caja("Piso alto a la izquierda de la trampilla",Vector3(-1.85,3.257,-2.51),Vector3(.97,.104,1.77))
 caja("Piso alto a la derecha de la trampilla",Vector3(1.17,3.257,-2.51),Vector3(2.64,.104,1.77))
 caja("Baranda alta delante",Vector3(.10,3.76,-.105),Vector3(4.88,.94,.13))
 caja("Baranda alta izquierda",Vector3(-2.34,3.78,-1.64),Vector3(.13,.96,2.95))
 caja("Baranda alta derecha",Vector3(2.52,3.78,-1.64),Vector3(.13,.96,2.95))
 caja("Cama del desván",Vector3(1.56,3.63,-1.77),Vector3(1.19,.67,2.16))
 caja("Arca del desván",Vector3(-1.88,3.59,-.55),Vector3(1.02,.52,.62))
 caja("Mesilla del desván",Vector3(2.30,3.58,-2.25),Vector3(.49,.53,.45))
 caja("Pared alta del fondo",Vector3(.08,4.14,-3.63),Vector3(4.84,1.65,.42))

func crear_fuego() -> void:
 for i in 2:
  var card := MeshInstance3D.new()
  var quad := QuadMesh.new()
  quad.size=Vector2(1.09 if i==0 else .90,.69)
  card.mesh=quad
  var mat := ShaderMaterial.new()
  mat.shader=preload("res://loma_v12/fuego_hogar.gdshader")
  mat.set_shader_parameter("fase",float(i)*7.3)
  mat.set_shader_parameter("intensidad",.76 if i==0 else .45)
  card.material_override=mat
  card.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  add_child(card)
  card.position=Vector3(-2.77,.879,-1.14)
  card.rotation.y=1.20*float(i)
  fuego.append(card)
 lumbre = OmniLight3D.new()
 lumbre.name="ReboteDelHogar"
 lumbre.light_color=Color("#ff9a42")
 lumbre.omni_range=4.0
 lumbre.omni_attenuation=1.60
 lumbre.shadow_enabled=true
 add_child(lumbre)
 lumbre.position=Vector3(-2.76,.88,-.73)

func _process(delta: float) -> void:
 super._process(delta)
 for card in fuego: card.visible=hogar_encendido
 if lumbre != null:
  lumbre.visible=hogar_encendido
  lumbre.light_energy=(.93+.092*sin(t*9.31)+.046*sin(t*17.8)) if hogar_encendido else 0.0
 if audio_hogar != null:
  if hogar_encendido and not audio_hogar.playing: audio_hogar.play()
  if not hogar_encendido and audio_hogar.playing: audio_hogar.stop()
 if ceniza != null and polvo != null: mover_particulas()


func particulas(n:String,count:int,color:Color,brillo:bool)->MultiMeshInstance3D:
 var nube:=MultiMeshInstance3D.new()
 var multi:=MultiMesh.new()
 var m:=SphereMesh.new()
 m.radius=.012
 m.height=.024
 m.radial_segments=6
 m.rings=3
 var mat:=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.vertex_color_use_as_albedo=true
 mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 mat.albedo_color=color
 if brillo:
  mat.emission_enabled=true
  mat.emission=color
  mat.emission_energy_multiplier=.72
 m.material=mat
 multi.transform_format=MultiMesh.TRANSFORM_3D
 multi.use_colors=true
 multi.mesh=m
 multi.instance_count=count
 multi.custom_aabb=AABB(Vector3(-5,0,-6),Vector3(10,4,10))
 nube.multimesh=multi
 nube.name=n
 nube.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(nube)
 return nube

func mover_particulas()->void:
 ceniza.visible=hogar_encendido
 for i in ceniza.multimesh.instance_count:
  var seed:=float(i)*2.399
  var u:=fposmod(t*.78+float(i)*.138,1.0)
  var p:=Vector3(-2.77+sin(seed+u*5.0)*(.28+.14*u),.58+u*1.12,-1.1+cos(seed+u*3.0)*.20)
  var z:=.29+.48*absf(sin(seed*8.4))
  var a:=smoothstep(.0,.13,u)*(1.0-smoothstep(.33,1.0,u))*.8
  ceniza.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*z),p))
  ceniza.multimesh.set_instance_color(i,Color(1.0,.48+.4*a,.19,a))
 for i in polvo.multimesh.instance_count:
  var seed:=float(i)*2.399
  var u:=fposmod(t*.078+float(i)*.0711,1.0)
  var p:=Vector3(.99+sin(seed)*(.47+u*.88)+.055*cos(t+seed),2.21-.92*u+.12*cos(seed*1.7),-3.30+u*3.02)
  var a:=(smoothstep(.03,.20,u)*(1.0-smoothstep(.71,.99,u)))*(.22+.08*sin(seed))
  polvo.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*(.31+.3*absf(sin(seed)))),p))
  polvo.multimesh.set_instance_color(i,Color(1.,.91,.73,a))
