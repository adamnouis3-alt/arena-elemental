## Héroe anime de VRoid (assets/heroe/heroe.vrm, solo en estilo anime): sustituye a la vista las piezas de
## hero_model.gd por el modelo VRM y mueve sus huesos con los mismos pivotes que animHero (cuerpo, piernas y
## brazos), así que andar, correr, atacar, montar, nadar, volar y los duelos siguen igual. Las armas, el orbe del
## báculo y la lógica no cambian: siguen colgadas de los pivotes, que se recolocan en los hombros y caderas del VRM.
##
## Cada hueso se orienta en espacio del modelo: global = Δ_ancestros · Δ · reposo_global, así que su pose local es
## reposo_global(padre)⁻¹ · Δ · reposo_global(hueso) (las Δ de los antepasados se anulan).
## Las texturas de la ropa se recolorean con tools/vrm_recolor.gd (rojo → violeta, dorado → plata).
extends RefCounted

const PATH := "res://assets/heroe/heroe.vrm"
const HEIGHT := 1.72 # metros (el VRM de VRoid mide 1,77)
const VRM_H := 1.77
const ARM_DOWN := PI / 2 - 0.1 # de la pose en T a brazos caídos, un poco separados del abrigo

var root: Node3D
var sk: Skeleton3D
var vs := 1.0 # unidades de g por unidad del VRM
var hip_g := 0.0 # altura de la cadera en unidades de g
var _gr := {} # índice de hueso -> Basis global de reposo
var _i := {} # nombre -> índice
var _hips_pos := Vector3.ZERO


static func available() -> bool:
	return ResourceLoader.exists(PATH)


## Monta el VRM en el héroe `hm` (hero_model.gd), oculta las piezas procedurales y recoloca los pivotes.
func attach(hm) -> void:
	root = (load(PATH) as PackedScene).instantiate()
	root.name = "VRM"
	vs = HEIGHT / VRM_H / hm.g.scale.x
	root.scale = Vector3.ONE * vs
	sk = root.find_child("GeneralSkeleton", true, false)
	for i in sk.get_bone_count():
		_i[sk.get_bone_name(i)] = i
		_gr[i] = sk.get_bone_global_rest(i).basis
	_hips_pos = sk.get_bone_rest(_i.Hips).origin
	hip_g = sk.get_bone_global_rest(_i.Hips).origin.y * vs
	# piezas de mkHero fuera de la vista (siguen existiendo: pivotes, recuentos y armas no cambian)
	for mi in hm.g.find_children("*", "MeshInstance3D", true, false):
		if mi != hm.orb:
			mi.visible = false
	hm.cape.visible = false
	hm.g.add_child(root)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		mi.set_meta("deco", true) # no cuenta como pieza del modelo
		mi.set_meta("no_toon", true) # ya trae su shader anime (MToon)
		_retexture(mi)
	# pivotes en las articulaciones del VRM (relativos al pivote del cuerpo, que sube a la cadera)
	var hip := Vector3(0, hip_g, 0)
	hm.arm_l.position = _bone_g("RightUpperArm") - hip
	hm.arm_r.position = _bone_g("LeftUpperArm") - hip
	hm.leg_l.position = _bone_g("RightUpperLeg") - hip
	hm.leg_r.position = _bone_g("LeftUpperLeg") - hip


func _bone_g(b: String) -> Vector3:
	return sk.get_bone_global_rest(_i[b]).origin * vs


## Ropa recoloreada (assets/heroe/<material>_main.png), si existe.
static func _retexture(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as ShaderMaterial
		if m == null:
			continue
		var nm := String(m.resource_name).replace(" (Instance)", "")
		if nm.ends_with("_SKIN"): # con el sol del juego la piel de VRoid sale casi blanca: un tono más cálido
			m.set_shader_parameter("_Color", Color(0.9, 0.8, 0.76))
			m.set_shader_parameter("_ShadeColor", Color(0.78, 0.6, 0.62))
		var p := "res://assets/heroe/%s_main.png" % nm
		if ResourceLoader.exists(p):
			m.set_shader_parameter("_MainTex", load(p))


## Pose local de `b` para que su orientación global sea Δ · reposo (con los antepasados ya girados).
func _rot(b: String, d: Basis) -> void:
	var i: int = _i[b]
	var p := sk.get_bone_parent(i)
	var pb: Basis = _gr[p] if p >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(i, (pb.inverse() * d * _gr[i]).orthonormalized().get_rotation_quaternion())


## Copia la pose de los pivotes de animHero (llamar al final de hero_model.anim).
func pose(hm, s: Dictionary, t: float) -> void:
	hm.body.position.y += hip_g - 0.5 # el pivote del cuerpo va a la altura de la cadera del VRM
	var body_b := Basis.from_euler(hm.body.rotation, EULER_ORDER_XYZ)
	_rot("Hips", body_b)
	sk.set_bone_pose_position(_i.Hips, _hips_pos + (hm.body.position - Vector3(0, hip_g, 0)) / vs)
	var cast: bool = s.get("cast", false)
	var atk = s.get("atk")
	# brazos: el pivote cuelga hacia -y; en la pose en T el brazo izquierdo del VRM apunta a +x y el derecho a -x
	for side in [[hm.arm_r, "Left", -1.0], [hm.arm_l, "Right", 1.0]]:
		var piv: Node3D = side[0]
		var nm: String = side[1]
		var sg: float = side[2]
		var down := Basis(Vector3.BACK, sg * ARM_DOWN)
		_rot(nm + "UpperArm", Basis.from_euler(piv.rotation, EULER_ORDER_XYZ) * down)
		# codo algo doblado hacia delante; más al lanzar hechizos o golpear
		var e := 0.22 + (0.35 if cast else 0.0) + (0.2 if atk != null else 0.0)
		_rot(nm + "LowerArm", Basis(Vector3.UP, sg * e))
		_rot(nm + "Hand", Basis.IDENTITY)
	# piernas: rodilla doblada cuando la pierna va atrás (paso) o muy adelante (montado, sentado)
	for side in [[hm.leg_r, "Left"], [hm.leg_l, "Right"]]:
		var piv: Node3D = side[0]
		var nm: String = side[1]
		_rot(nm + "UpperLeg", Basis.from_euler(piv.rotation, EULER_ORDER_XYZ))
		var lx: float = piv.rotation.x
		var k := maxf(0.0, lx) * 0.9 + maxf(0.0, -lx - 0.7) * 2.2
		if float(s.get("hs", 0.0)) > 0.6 and s.get("ground", false):
			k += 0.15
		_rot(nm + "LowerLeg", Basis(Vector3.RIGHT, k))
		_rot(nm + "Foot", Basis(Vector3.RIGHT, -k * 0.4))
	# cabeza: respira un poco y compensa la inclinación del cuerpo para mirar al frente
	var lean: float = hm.body.rotation.x
	_rot("Neck", Basis(Vector3.RIGHT, -lean * 0.35 + sin(t * 2.6) * 0.02))
