## Elfos hechos en VRoid Studio (assets/elf_vrm/*.vrm), como el héroe (hero_vrm.gd): pelo, ropa y ojos de verdad,
## separados del cuerpo, con su shader anime (MToon) y el pelo que se mece (springbones del VRM). Si existe un VRM
## para la raza y el rol se usa en lugar del elfo glTF; si no, nada cambia.
##   assets/elf_vrm/<raza>_<rol>.vrm  >  <raza>_arq.vrm (arqueros)  >  <raza>.vrm      raza: elfo | delfo
## Las animaciones son las del héroe (assets/anim/hero_clips.res, Universal Animation Library CC0 ya pasada al
## esqueleto humanoide de Godot "GeneralSkeleton"), que valen para cualquier VRM de VRoid; elf_motion.gd elige
## paso, tajos, guardia y golpe recibido. Los tajos de esa biblioteca van con la mano LeftHand del VRM: ahí va la
## espada; el arco, en la otra.
extends RefCounted

const DIR := "res://assets/elf_vrm/"
const CLIPS := "res://assets/anim/hero_clips.res"
const HEIGHT := {"elfo": 1.86, "delfo": 1.82} # metros
## Solo para pruebas: un VRM que sustituye a todos (p. ej. el del héroe).
static var override_path := ""


static func path(race: String, role: String) -> String:
	if override_path != "":
		return override_path
	for nm in [race + "_" + role, race + ("_arq" if role == "arq" else ""), race]:
		var p: String = DIR + String(nm) + ".vrm"
		if ResourceLoader.exists(p):
			return p
	return ""


## Monta el VRM en la criatura `cv` (creature_visual.gd). Falso si no se pudo (se usa el elfo glTF).
static func setup(cv: Node3D, p: String, race: String, role: String) -> bool:
	var ps := load(p) as PackedScene
	if ps == null:
		return false
	var root := ps.instantiate() as Node3D
	var sk := root.find_child("GeneralSkeleton", true, false) as Skeleton3D
	var ap := root.find_child("AnimationPlayer", false, false) as AnimationPlayer
	if sk == null:
		root.free()
		return false
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		root.add_child(ap)
	ap.root_node = ap.get_path_to(sk.get_parent())
	root.name = "ElfVRM"
	# a la altura del elfo
	var top := 0.0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mi as MeshInstance3D).get_aabb().end.y)
		mi.set_meta("no_toon", true) # ya trae su shader anime (MToon)
	if top > 0.5:
		root.scale = Vector3.ONE * (float(HEIGHT.get(race, 1.84)) / top)
	cv.add_child(root)
	cv.set("skel_ref", sk)
	cv.set("anim_player", ap)
	cv.set("rig", true)
	cv.set("model_path", p)
	if not load("res://scripts/game/elf_motion.gd").attach(cv, ap, p, CLIPS):
		return false
	_arms(cv, sk, race, role)
	return true


## Espada (en la mano de los tajos) o arco (en la otra), y lo que lleve el rol, de los mismos constructores que
## los elfos glTF (mob_models.gd civ_hand_props).
static func _arms(cv: Node3D, sk: Skeleton3D, race: String, role: String) -> void:
	var head_y := sk.get_bone_global_rest(sk.find_bone("Head")).origin.y
	var MM = load("res://scripts/game/mob_models.gd")
	var want: Array = ["bow"] if role == "arq" else (["staff"] if role == "cha" else [])
	var P: Dictionary = MM.civ_hand_props(race, want, 0.12) if not want.is_empty() else {}
	var frames := {
		# en espacio del modelo (los huesos del VRM no giran como los del elfo glTF): arco y bastón de pie
		"HandR": ["LeftHand", Basis(), 0.07],
		"HandL": ["RightHand", Basis(), 0.07],
	}
	for key in frames:
		if not P.has(key):
			continue
		var f: Array = frames[key]
		var bi := sk.find_bone(f[0])
		var rest := sk.get_bone_global_rest(bi)
		var g: Node3D = P[key]
		g.transform = _upright(g, _idle_hand(cv, sk, bi), rest.origin)
		_attach(sk, f[0]).add_child(g)
	if P.has("mats"):
		for m in P.mats:
			(cv.get("mats") as Array).append(m)
	if P.has("extra") and P.extra.has("bow"):
		cv.set_meta("civ_bow", P.extra.bow)
	if role != "arq" and role != "cha":
		# la hoja élfica (elf_gear_models.gd), con la empuñadura en la mano y la punta hacia delante
		var GM = load("res://scripts/game/elf_gear_models.gd")
		var blade := MeshInstance3D.new()
		blade.name = "ElfBlade"
		blade.mesh = GM.blade_mesh(Color(0, 0, 0, 0))
		blade.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.07, 0.02))
		_attach(sk, "LeftHand").add_child(blade)
		cv.set("sword", blade)
	cv.set_meta("elf_vrm_head", head_y)


static func _attach(sk: Skeleton3D, bone: String) -> BoneAttachment3D:
	for c in sk.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_name == bone:
			return c
	var ba := BoneAttachment3D.new()
	ba.name = bone
	ba.bone_name = bone
	sk.add_child(ba)
	return ba


## La pose global de la mano a mitad del clip de reposo (los clips bajan los brazos de la pose en T del VRM).
static func _idle_hand(cv: Node3D, sk: Skeleton3D, bi: int) -> Transform3D:
	var ap: AnimationPlayer = cv.get("anim_player")
	if ap == null or not ap.has_animation("ual/idle"):
		return sk.get_bone_global_rest(bi)
	var a := ap.get_animation("ual/idle")
	var g := Transform3D()
	var chain: Array[int] = []
	var i := bi
	while i >= 0:
		chain.push_front(i)
		i = sk.get_bone_parent(i)
	for b in chain:
		var loc := sk.get_bone_rest(b)
		var tr := a.find_track(NodePath("GeneralSkeleton:" + sk.get_bone_name(b)), Animation.TYPE_ROTATION_3D)
		if tr >= 0:
			loc.basis = Basis(a.rotation_track_interpolate(tr, a.length * 0.5)).scaled(loc.basis.get_scale())
		g = g * loc
	return g


## Transformación local (respecto a la mano en `hand`) que deja la pieza `g` de pie: su eje más largo vertical, el
## mediano hacia delante (la curva del arco), centrada en la mano.
static func _upright(g: Node3D, hand: Transform3D, _rest_at: Vector3) -> Transform3D:
	var box := AABB()
	var first := true
	for mi in g.find_children("*", "MeshInstance3D", true, false) + ([g] if g is MeshInstance3D else []):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var bb: AABB = (g.global_transform.affine_inverse() * m.global_transform if m.is_inside_tree() else _rel(g, m)) * m.mesh.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var sz := box.size
	var ax := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var order := [0, 1, 2]
	order.sort_custom(func(x, y): return sz[x] > sz[y])
	# columnas: el eje largo de la pieza -> arriba, el mediano -> delante (+Z), el corto -> a un lado
	var B := Basis()
	var inv := Basis(ax[order[2]], ax[order[0]], ax[order[1]]) # destino X,Y,Z desde los ejes locales
	B = inv.inverse()
	var want := Transform3D(B, hand.origin) * Transform3D(Basis(), -box.get_center())
	return hand.affine_inverse() * want


static func _rel(g: Node3D, m: Node3D) -> Transform3D:
	var t := Transform3D()
	var n: Node = m
	while n != null and n != g:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
