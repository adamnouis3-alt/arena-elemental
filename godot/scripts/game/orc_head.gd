## La cabeza de cada orco de orc_rig.gd según su id (igual en todos los equipos): con yelmo o sin él y, a
## cabeza descubierta, casi siempre calvo; si no, pelo corto, pelusa o una cresta baja. Solo aspecto.
extends RefCounted

const HELM := "orc_gear_helm"
const COLORS := ["#14100c", "#241a10", "#3a2a1a", "#5a564e"]
const STYLES := {"corto": [900, 0.018, 0.032], "pelusa": [1100, 0.007, 0.012], "cresta": [420, 0.035, 0.065],
	"largos": [48, 0.18, 0.34]} # unos pocos pelos largos y lacios # mechones, largo

static var _meshes := {} # estilo -> ArrayMesh, en el marco del hueso Head


## [lleva yelmo, estilo de pelo ("" = calvo), color].
static func pick(id: String) -> Array:
	var h := id.md5_buffer()
	var helm := h[8] % 2 == 0
	var r := h[9] % 20
	var style := "" if r < 10 else ("largos" if r < 14 else ("corto" if r < 16 else ("pelusa" if r < 18 else "cresta")))
	return [helm, style, COLORS[h[10] % COLORS.size()]]


static func style(cv: Node3D, id: String) -> void:
	var s: Dictionary = cv.get_meta("orc_glb")
	var sk: Skeleton3D = s.skel
	var p := pick(id)
	var helm := bool(p[0]) and not bool(cv.get("merchant")) # el mercader ya lleva sombrero
	var hm := sk.find_child(HELM, true, false) as MeshInstance3D
	if hm != null:
		hm.visible = helm
	s.helm = helm
	s.hair = "" if helm else String(p[1])
	if s.hair == "":
		return
	var body: MeshInstance3D = s.body
	if body == null or sk.find_bone("Head") < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.name = "Pelo"
	ba.bone_name = "Head"
	sk.add_child(ba)
	var mi := MeshInstance3D.new()
	mi.name = "Mechones"
	mi.mesh = _mesh(String(s.hair), sk, body)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(p[2])
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.set_meta("no_outline", true)
	ba.add_child(mi)


## Triángulos del cuero cabelludo (coronilla y nuca, sin frente baja, cara ni orejas), en el marco de Head.
static func _scalp(sk: Skeleton3D, body: MeshInstance3D) -> Array:
	var hb := sk.find_bone("Head")
	var bind := -1
	for i in body.skin.get_bind_count():
		if body.skin.get_bind_name(i) == &"Head" or body.skin.get_bind_bone(i) == hb:
			bind = i
	var out := []
	if bind < 0:
		return out
	var rest := sk.get_bone_global_rest(hb)
	var to_skel: Transform3D = rest * body.skin.get_bind_pose(bind)
	var to_bone := rest.affine_inverse()
	for surf in body.mesh.get_surface_count():
		var a := body.mesh.surface_get_arrays(surf)
		var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var q := [to_skel * V[idx[t]], to_skel * V[idx[t + 1]], to_skel * V[idx[t + 2]]]
			var c: Vector3 = (q[0] + q[1] + q[2]) / 3.0
			var d := c - rest.origin # skull: top .22 m over the Head bone, centre .01 ahead of it
			var top := d.y > 0.18 and d.z < 0.09
			var nape := d.y > 0.09 and d.z < -0.01
			if not (top or nape) or absf(c.x) > 0.095:
				continue
			out.append([to_bone * (q[0] as Vector3), to_bone * (q[1] as Vector3), to_bone * (q[2] as Vector3)])
	return out


static func _mesh(style_: String, sk: Skeleton3D, body: MeshInstance3D) -> ArrayMesh:
	if _meshes.has(style_):
		return _meshes[style_]
	var tris := _scalp(sk, body)
	if style_ == "cresta": # solo la franja central
		tris = tris.filter(func(t): return absf((t[0] as Vector3).x + (t[1] as Vector3).x + (t[2] as Vector3).x) / 3.0 < 0.025)
	if tris.is_empty():
		return null
	var area := PackedFloat32Array()
	var total := 0.0
	for t in tris:
		total += ((t[1] as Vector3) - t[0]).cross((t[2] as Vector3) - t[0]).length()
		area.append(total)
	var hb := sk.get_bone_global_rest(sk.find_bone("Head")).basis.inverse()
	var up := (hb * Vector3.UP).normalized()
	var back := (hb * Vector3.BACK * -1.0).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var def: Array = STYLES[style_]
	var center := Vector3(0, 0.12, 0) # dentro del cráneo: orienta la normal hacia fuera
	for i in int(def[0]):
		var t: Array = tris[mini(area.bsearch(rng.randf() * total), tris.size() - 1)]
		var u := sqrt(rng.randf())
		var v := rng.randf()
		var p: Vector3 = (t[0] as Vector3) * (1.0 - u) + (t[1] as Vector3) * u * (1.0 - v) + (t[2] as Vector3) * u * v
		var n: Vector3 = ((t[1] as Vector3) - t[0]).cross((t[2] as Vector3) - t[0]).normalized()
		if n.dot(p - center) < 0.0:
			n = -n
		if style_ == "largos":
			_lock(st, p, n, back, up, rng.randf_range(float(def[1]), float(def[2])), rng)
			continue
		var lay := 0.25 if style_ == "cresta" else 0.9 # cuánto se peina hacia atrás
		var dir: Vector3 = (n * (1.0 if style_ != "cresta" else 0.4) + (up if style_ == "cresta" else Vector3.ZERO) + (back * lay - up * 0.2)
			+ Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 0.7).normalized()
		if dir.dot(n) < 0.15:
			dir = (dir + n * 0.5).normalized()
		var side := dir.cross(n).normalized() * 0.0022
		var tip := p + dir * rng.randf_range(float(def[1]), float(def[2]))
		for w in [p - side, p + side, tip]:
			st.set_normal(n)
			st.add_vertex(w)
	_meshes[style_] = st.commit()
	return _meshes[style_]


## Un pelo largo: sale de la piel, se va hacia atrás y cae con su peso, cada vez más fino.
static func _lock(st: SurfaceTool, p: Vector3, n: Vector3, back: Vector3, up: Vector3, len_: float, rng: RandomNumberGenerator) -> void:
	var dir := (n + back * 0.8 + Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 0.5).normalized()
	var side := dir.cross(up).normalized() * 0.0026
	var at := p
	var segs := 6
	for k in segs:
		var next := at + dir * (len_ / segs)
		dir = (dir - up * 0.45 + back * 0.12).normalized()
		var w0 := side * (1.0 - float(k) / segs)
		var w1 := side * (1.0 - float(k + 1) / segs)
		for v in [at - w0, at + w0, next + w1, at - w0, next + w1, next - w1]:
			st.set_normal(n)
			st.add_vertex(v)
		at = next
