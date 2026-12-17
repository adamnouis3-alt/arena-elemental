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
## Personajes que se pueden elegir (ajuste «personaje», settings.gd). vrm: modelo; tex: carpeta con la ropa
## recoloreada (o ""); clips: animaciones de Blender (catana_clips.gd) o "" para la pose de los pivotes de siempre.
## El orden de las claves es el del menú (Settings.CHARACTERS).
const CHARS := {
	"heroe": {"vrm": PATH, "tex": "res://assets/heroe/", "clips": ""},
	"catana": {"vrm": "res://assets/heroe_nuevo/heroe_nuevo_v2.vrm", "tex": "",
		"clips": "res://assets/heroe_catana/clips.json", "vaina": "res://assets/heroe_catana/vaina.glb"},
}

var ch := "heroe" # clave de CHARS
var root: Node3D
var sk: Skeleton3D
var vs := 1.0 # unidades de g por unidad del VRM
var hip_g := 0.0 # altura de la cadera en unidades de g
var _gr := {} # índice de hueso -> Basis global de reposo
var _i := {} # nombre -> índice
var _hips_pos := Vector3.ZERO
var clips = null # catana_clips.gd (null: sin animaciones de UAL 2)
const CatanaClips := preload("res://scripts/game/catana_clips.gd")


func _init(c: String = "heroe") -> void:
	ch = c if valid(c) else "heroe"


## Personaje que existe y tiene su modelo en el proyecto.
static func valid(c: String) -> bool:
	return CHARS.has(c) and ResourceLoader.exists(String(CHARS[c].vrm))


static func available() -> bool:
	return ResourceLoader.exists(path())


## VRM que se monta: el del personaje, o el que se pase en la línea de órdenes con `-- vrm=res://...` (para probar
## un personaje nuevo, p. ej. en tools/shot.gd, sin sustituir al héroe del juego).
static func path(c: String = "heroe") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vrm=") and ResourceLoader.exists(a.substr(4)):
			return a.substr(4)
	return String(CHARS.get(c, CHARS.heroe).vrm)


## Monta el VRM en el héroe `hm` (hero_model.gd), oculta las piezas procedurales y recoloca los pivotes.
func attach(hm) -> void:
	var info: Dictionary = CHARS[ch]
	root = (load(path(ch)) as PackedScene).instantiate()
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
	# las armas (espalda y mano) se quedan: el VRM no trae las suyas
	var gear: Array = [hm.w_back, hm.s_back, hm.w_hand, hm.w_hand_l, hm.s_hand].filter(func(n): return n != null)
	for mi in hm.g.find_children("*", "MeshInstance3D", true, false):
		if mi != hm.orb and not gear.any(func(n): return n == mi or n.is_ancestor_of(mi)):
			mi.visible = false
	hm.cape.visible = false
	tune_springs(root, sk) # pelo y faldones con física (antes de entrar al árbol: el VRM lee los muelles en _ready)
	hm.g.add_child(root)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		mi.set_meta("deco", true) # no cuenta como pieza del modelo
		mi.set_meta("no_toon", true) # ya trae su shader anime (MToon)
		_retexture(mi, String(info.tex))
	# pivotes en las articulaciones del VRM (relativos al pivote del cuerpo, que sube a la cadera)
	var hip := Vector3(0, hip_g, 0)
	hm.arm_l.position = _bone_g("RightUpperArm") - hip
	hm.arm_r.position = _bone_g("LeftUpperArm") - hip
	hm.leg_l.position = _bone_g("RightUpperLeg") - hip
	hm.leg_r.position = _bone_g("LeftUpperLeg") - hip
	# animaciones de Blender del personaje encima de esta pose (catana_clips.gd); sin el archivo, todo sigue igual
	var cp := String(info.clips)
	if cp != "" and CatanaClips.available(cp):
		clips = CatanaClips.new(cp, String(info.get("vaina", "")))
		if not clips.setup(self, hm):
			clips = null


## Quita el VRM (al cambiar de personaje): hero_model vuelve a montar otro en el siguiente anim.
func detach() -> void:
	if clips != null:
		clips.free_props()
	clips = null
	if root != null and is_instance_valid(root):
		root.get_parent().remove_child(root)
		root.queue_free()
	root = null


## Física del pelo y la ropa (muelles VRMC_springBone de VRoid, los mueve addons/vrm/vrm_secondary.gd):
## VRoid exporta el pelo muy frenado (drag 0,8: casi no se mueve) y los faldones del abrigo sin freno ni
## colisionadores (tiemblan y atraviesan las piernas). Aquí: pelo más suelto que se balancea al correr y girar,
## faldones con algo de freno y un poco de peso, y cápsulas en caderas y piernas para que la tela no las cruce.
## Valores absolutos (no multiplica): el recurso es compartido y se puede montar más de un héroe.
const HAIR_DRAG := 0.42
const HAIR_STIFF := 0.75 # × la rigidez de VRoid
const COAT_DRAG := 0.22
const COAT_STIFF := 0.9
const COAT_GRAV := 0.12
const LEG_R := 0.085 # radios en metros del VRM
const HIP_R := 0.14
static var _grp = null


static func tune_springs(vrm: Node, skel: Skeleton3D) -> int:
	var sec: Node = null
	for n in vrm.find_children("*", "", true, false):
		if "spring_bones" in n and "collider_groups" in n:
			sec = n
			break
	if sec == null or skel == null:
		return 0
	if _grp == null:
		_grp = _body_colliders(skel) # uno para todos los héroes (el recurso de muelles es compartido)
	var grp = _grp
	var tuned := 0
	for sb in sec.spring_bones:
		if sb == null:
			continue
		var nm := String(sb.comment)
		var coat := nm.begins_with("Tops") or nm.contains("Skirt") or nm.contains("Coat")
		var hair := nm.begins_with("Hair")
		if not coat and not hair:
			continue
		var n: int = sb.drag_force.size()
		var drag := PackedFloat64Array()
		var grav := PackedFloat64Array()
		for j in n:
			var last := j == n - 1 # el último valor es el de la punta (VRoid pone 1)
			drag.append(float(sb.drag_force[j]) if last else (HAIR_DRAG if hair else COAT_DRAG))
			grav.append(float(sb.gravity_power[j]) if j < sb.gravity_power.size() and last else (0.0 if hair else COAT_GRAV))
		sb.drag_force = drag
		sb.drag_force_scale = 1.0
		if coat:
			sb.gravity_power = grav
			sb.gravity_scale = 1.0
		sb.stiffness_scale = HAIR_STIFF if hair else COAT_STIFF
		if grp != null and not sb.collider_groups.has(grp):
			sb.collider_groups.append(grp)
		tuned += 1
	return tuned


## Cápsulas de caderas y piernas (en el espacio de cada hueso: tail = el hueso siguiente en reposo).
static func _body_colliders(skel: Skeleton3D):
	var CG = load("res://addons/vrm/vrm_collider_group.gd")
	var C = load("res://addons/vrm/vrm_collider.gd")
	if CG == null or C == null:
		return null
	var g = CG.new()
	var add := func(bone: String, child: String, r: float) -> void:
		var i := skel.find_bone(bone)
		if i < 0:
			return
		var c = C.new()
		c.bone = bone
		c.radius = r
		var ci := skel.find_bone(child) if child != "" else -1
		if ci >= 0:
			c.is_capsule = true
			c.offset = Vector3.ZERO
			c.tail = skel.get_bone_rest(ci).origin
		g.colliders.append(c)
	add.call("Hips", "", HIP_R)
	for s in ["Left", "Right"]:
		add.call(s + "UpperLeg", s + "LowerLeg", LEG_R)
		add.call(s + "LowerLeg", s + "Foot", LEG_R * 0.85)
	return g


func _bone_g(b: String) -> Vector3:
	return sk.get_bone_global_rest(_i[b]).origin * vs


## Ropa recoloreada (<tex><material>_main.png, p. ej. assets/heroe/), si existe; tex "" = la del VRM tal cual.
static func _retexture(mi: MeshInstance3D, tex: String = "res://assets/heroe/") -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as ShaderMaterial
		if m == null:
			continue
		var nm := String(m.resource_name).replace(" (Instance)", "")
		if nm.ends_with("_SKIN") and tex != "": # (solo el héroe del abrigo) con el sol del juego la piel de VRoid sale casi blanca: un tono más cálido
			m.set_shader_parameter("_Color", Color(0.9, 0.8, 0.76))
			m.set_shader_parameter("_ShadeColor", Color(0.78, 0.6, 0.62))
		var p := tex + nm + "_main.png"
		if tex != "" and ResourceLoader.exists(p):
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
	if clips != null:
		clips.apply(hm, s, t)
