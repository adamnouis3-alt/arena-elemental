extends Node3D
## Plume particles in world scale; no compute dependency or external texture.
const N := 25
const VIDA := 5.85
var instancias: Array[MeshInstance3D] = []
var tiempo := 0.0
var nivel := 0.0

func _ready() -> void:
 var quad := QuadMesh.new()
 quad.size = Vector2.ONE
 var material := ShaderMaterial.new()
 material.shader = preload("res://loma_v12/humo_suave.gdshader")
 for i in N:
  var puff := MeshInstance3D.new()
  puff.name = "Voluta%02d" % i
  puff.mesh = quad
  puff.material_override = material
  puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  puff.extra_cull_margin = 2.0
  puff.set_instance_shader_parameter("fase",float(i)*.83)
  add_child(puff)
  instancias.append(puff)

func actualizar(dt: float, encendido: bool, densidad: float, viento: Vector2, noche: float) -> void:
 tiempo += dt
 nivel = lerpf(nivel, densidad if encendido else 0.0, 1.0-exp(-dt*(1.9 if encendido else .66)))
 visible = nivel > .001
 if not visible: return
 var color := Color(.63,.65,.67).lerp(Color(.43,.48,.56),clampf(noche,0.0,1.0)*.62)
 for i in N:
  var p := instancias[i]
  var edad := fposmod(tiempo+VIDA*float(i)/N, VIDA)
  var u := edad/VIDA
  var h := edad*(.76-.10*u)
  var seed := float(i)*2.399
  var wobble := smoothstep(.10,.82,u)*(.08+.17*u)
  p.position = Vector3(
   viento.x*pow(h,1.79)+sin(edad*1.7+seed)*wobble,
   h,
   viento.y*pow(h,1.74)+cos(edad*1.25+seed)*wobble*.72
  )
  var fade := smoothstep(0.0,.085,u)*(1.0-smoothstep(.43,1.0,u))
  var tint := color
  tint.a = nivel*fade*lerpf(1.17,.71,u)
  p.set_instance_shader_parameter("tinte",tint)
  p.set_instance_shader_parameter("tamano",.36+1.53*pow(u,1.17))
  p.set_instance_shader_parameter("giro",seed+edad*.25)
