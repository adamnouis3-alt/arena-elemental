extends Node3D
## Set noche = 0.0 in daylight; 1.0 at night. No global scene settings are modified.
@export_range(0.0, 1.0, 0.01) var noche := 1.0
@export_range(0.0, 0.16, 0.01) var titileo := 0.074
@export var hogar_encendido := true
@export_range(0.0, 0.23, 0.01) var densidad_humo := 0.16
@export var viento_humo := Vector2(0.105, -0.024)
var humo: Node3D
var t := 0.0
var lamps: Array[Node3D] = []
var glass: Array[StandardMaterial3D] = []
var phases: Array[float] = []

func _ready() -> void:
 humo = preload("res://loma_v12/humo_chimenea.gd").new()
 humo.name = "HumoDeLaChimenea"
 humo.position = Vector3(-2.77,8.05,-1.38)
 add_child(humo)
 calar_cristales()
 haz("Ventana sala",Vector3(1.95,1.73,4.03),Vector3(2.07,.26,5.25),3.35,1.34,39.0,.22)
 haz("Ventana alta",Vector3(.32,5.2,3.98),Vector3(.58,3.22,5.23),3.45,.52,39.0,.41)
 haz("Ventana lateral",Vector3(-4.42,1.83,.56),Vector3(-5.65,.24,.63),3.2,.63,38.0,.81)
 haz("Ventana trasera",Vector3(.97,1.81,-3.98),Vector3(.96,.30,-5.22),3.25,.58,38.0,.94)
 farol("Farol de la puerta",Vector3(-.22,2.60,4.17),2.65,.63,.1)
 farol("Farol del porche",Vector3(1.86,2.02,6.08),2.3,.88,1.8,true)
 farol("Farol del establo",Vector3(6.10,1.98,1.91),2.65,.71,2.7)
 farol("Hogar en el umbral",Vector3(-.84,1.07,3.92),2.42,.61,.8)
 ajustar(0.0)

func calar_cristales() -> void:
 for o in $Modelo.find_children("*","MeshInstance3D",true,false):
  var m: MeshInstance3D = o
  for i in m.mesh.get_surface_count():
   var source := m.mesh.surface_get_material(i) as StandardMaterial3D
   if source == null or not source.resource_name.begins_with("Loma_"): continue
   if not ("Ventana_Calidez" in source.resource_name or "Farol_Calidez" in source.resource_name): continue
   var local := source.duplicate() as StandardMaterial3D
   local.emission_enabled=true
   if "Ventana" in source.resource_name:
    local.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    local.roughness=.21
    local.set_meta("es_vidrio",true)
    local.albedo_color=Color(.73,.79,.78,.13)
   local.set_meta("emision_base",1.48 if "Ventana" in source.resource_name else 2.80)
   m.set_surface_override_material(i,local)
   glass.append(local)
   phases.append(float(glass.size())*1.387)

func haz(n: String,p: Vector3,objetivo: Vector3,r: float,e: float,angulo: float,phase: float) -> void:
 var x:= SpotLight3D.new()
 x.name=n
 x.light_color=Color("#ffc586")
 x.spot_range=r
 x.spot_angle=angulo
 x.spot_attenuation=1.48
 x.spot_angle_attenuation=.59
 add_child(x)
 x.position=p
 x.look_at(to_global(objetivo))
 x.set_meta("base",e)
 x.set_meta("fase",phase)
 lamps.append(x)

func farol(n: String,p: Vector3,r: float,e: float,phase: float,sombra := false) -> void:
 var x:= OmniLight3D.new()
 x.name=n
 x.light_color=Color("#ffb76e")
 x.omni_range=r
 x.omni_attenuation=1.65
 x.shadow_enabled=sombra
 add_child(x)
 x.position=p
 x.set_meta("base",e)
 x.set_meta("fase",phase)
 lamps.append(x)

func _process(delta: float) -> void:
 ajustar(delta)
 if humo != null:
  humo.actualizar(delta, hogar_encendido, densidad_humo, viento_humo, noche)

func ajustar(delta: float) -> void:
 t+=delta
 var f:=smoothstep(.07,.93,noche)
 for o: Light3D in lamps:
  var phase := float(o.get_meta("fase"))
  var wave := sin(t*5.2+phase)*.54+sin(t*12.1+phase*.6)*.30+sin(t*19.6-phase)*.16
  o.light_energy=float(o.get_meta("base"))*f*(1.0+titileo*wave)
  o.visible=f>.001
 for i in glass.size():
  var g:=glass[i]
  g.emission_energy_multiplier=float(g.get_meta("emision_base"))*f*(1.0+titileo*.68*sin(t*4.8+phases[i]))
  if g.has_meta("es_vidrio"):
   g.albedo_color=Color(.73,.79,.78,lerpf(.11,.29,f))
   g.emission_energy_multiplier*=.66
