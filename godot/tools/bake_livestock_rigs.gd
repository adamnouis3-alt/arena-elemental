extends SceneTree
## Hornea vaca, oveja, carnero y cabra (íbice) como escenas con esqueleto, pesos de piel y clips.
## Los GLB del valle son esculturas estáticas (la vaca y la oveja solo traen formas de pastar y respirar):
## aquí se les pone un esqueleto de cuadrúpedo (columna, cuello, cabeza, cola y dos tramos por pata),
## se reparten los pesos por regiones medidas en la propia malla (columnas de las patas, vientre,
## cabeza delante de las manos, cola detrás de las patas) y se generan los clips idle, graze, walk,
## run y alert. Se generan LOD automáticos. La malla, los UV y los materiales originales no cambian.
##   godot --headless --path . --script res://tools/bake_livestock_rigs.gd
## Salida: res://assets/fauna_valle/rig/<especie>.scn
const OUT := "res://assets/fauna_valle/rig/"
const SPECIES := {
	"vaca": {"src": "res://assets/fauna_valle/bruna.glb", "walk_amp": .30, "run_amp": .55, "neck_up": .10, "tail": true},
	"oveja": {"src": "res://assets/fauna_valle/oveja.glb", "walk_amp": .34, "run_amp": .62, "neck_up": .05, "tail": false},
	"carnero": {"src": "res://assets/fauna_valle/carnero.glb", "walk_amp": .34, "run_amp": .62, "neck_up": .05, "tail": false, "head_k": 1.45},
	"cabra": {"src": "res://assets/fauna_valle/slateback-ibex-highland-2k.glb", "walk_amp": .36, "run_amp": .7, "neck_up": .12, "tail": true},
}
const LEGS := ["mano_i", "mano_d", "pata_i", "pata_d"] # delanteras y traseras, izquierda/derecha

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var only := ""
	for a in OS.get_cmdline_user_args(): only = a
	for id in SPECIES:
		if only != "" and only != id: continue
		bake(id, SPECIES[id])
	quit()


func bake(id: String, spec: Dictionary) -> void:
	var src: Node3D = load(spec.src).instantiate()
	var mesh_node: MeshInstance3D = src if src is MeshInstance3D else src.find_children("*", "MeshInstance3D", true, false)[0]
	# Transformación de la malla dentro del GLB (la orientación -Z del valle va en un nodo padre).
	var to_root := Transform3D.IDENTITY
	var n: Node = mesh_node
	while n != null and n != src.get_parent():
		if n is Node3D: to_root = (n as Node3D).transform * to_root
		if n == src: break
		n = n.get_parent()
	# Hacia dónde mira el animal, en el espacio de la malla (el valle usa -Z como frente).
	var fwd_mesh: Vector3 = (to_root.basis.inverse() * Vector3(0, 0, -1)).normalized()
	var mirror := 1.0 if fwd_mesh.z < 0.0 else -1.0 # 1: el frente es -Z en la malla
	var src_mesh: ArrayMesh = mesh_node.mesh
	# ---- análisis en "espacio frente -Z": z' = z * mirror
	var pts := PackedVector3Array()
	for si in src_mesh.get_surface_count():
		var a: Array = src_mesh.surface_get_arrays(si)
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			pts.append(Vector3(v.x, v.y, v.z * mirror))
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in pts:
		lo = lo.min(p); hi = hi.max(p)
	var H := hi.y - lo.y
	var L := hi.z - lo.z
	# Pezuñas: vértices de la franja baja agrupados por cuadrante.
	var zc := (lo.z + hi.z) * .5
	var sums := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var cnt := [0, 0, 0, 0]
	for p in pts:
		if p.y > lo.y + H * .07: continue
		var q := (0 if p.z < zc else 2) + (0 if p.x < 0.0 else 1)
		sums[q] += p; cnt[q] += 1
	var hoof: Array[Vector3] = []
	for q in 4:
		hoof.append(sums[q] / float(maxi(1, cnt[q])) if cnt[q] > 0 else Vector3((-.2 if q % 2 == 0 else .2), 0, lo.z + L * (.25 if q < 2 else .75)))
	var front_z := (hoof[0].z + hoof[1].z) * .5
	var rear_z := (hoof[2].z + hoof[3].z) * .5
	var mid_z := (front_z + rear_z) * .5
	var half_w := (absf(hoof[0].x) + absf(hoof[1].x) + absf(hoof[2].x) + absf(hoof[3].x)) * .25
	# Vientre: el vértice más bajo cerca del eje, entre manos y patas.
	var belly := INF
	var top := -INF
	for p in pts:
		if absf(p.x) < half_w * .55 and absf(p.z - mid_z) < absf(rear_z - front_z) * .22:
			belly = minf(belly, p.y)
			top = maxf(top, p.y)
	if belly == INF: belly = H * .45
	belly = clampf(belly, H * .25, H * .62)
	# Radio de las patas medido a media caña.
	# mediana de la distancia a la columna (la ubre o la lana entre las patas no la inflan)
	var dists := PackedFloat32Array()
	for p in pts:
		if p.y < belly * .3 or p.y > belly * .6: continue
		var q := (0 if p.z < mid_z else 2) + (0 if p.x < 0.0 else 1)
		dists.append(Vector2(p.x - hoof[q].x, p.z - hoof[q].z).length())
	dists.sort()
	var leg_r := clampf((dists[dists.size() / 2] if dists.size() > 0 else .06) * 1.3, .035, .13)
	var joint_y := belly + (top - belly) * .3
	var knee_y := belly * .48
	# Cabeza: lo que queda por delante de las manos.
	var head_sum := Vector3.ZERO
	var head_n := 0
	for p in pts:
		if p.z < lo.z + (front_z - lo.z) * .45:
			head_sum += p; head_n += 1
	var head_c: Vector3 = head_sum / float(maxi(1, head_n)) if head_n > 0 else Vector3(0, top, lo.z)
	var neck_pos := Vector3(0, lerpf(belly, top, .72), front_z + (front_z - lo.z) * .05)
	var head_pos := Vector3(0, lerpf(neck_pos.y, head_c.y, .75), lerpf(neck_pos.z, head_c.z, .62))
	var tail_pos := Vector3(0, lerpf(belly, top, .8), rear_z + (hi.z - rear_z) * .55)
	print("RIG ", id, " H=%.2f L=%.2f vientre=%.2f lomo=%.2f patas=%s radio=%.2f cabeza=%s espejo=%d" % [H, L, belly, top, hoof, leg_r, head_c, mirror])
	# ---- esqueleto (posiciones devueltas al espacio de la malla)
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	var M := func(p: Vector3) -> Vector3: return Vector3(p.x, p.y, p.z * mirror)
	var bone_pos := {}
	var add := func(bname: String, parent: String, at: Vector3) -> void:
		var i := sk.add_bone(bname)
		bone_pos[bname] = at
		var local: Vector3 = at
		if parent != "":
			sk.set_bone_parent(i, sk.find_bone(parent))
			local = at - bone_pos[parent]
		sk.set_bone_rest(i, Transform3D(Basis(), M.call(local)))
		sk.set_bone_pose(i, Transform3D(Basis(), M.call(local)))
	add.call("raiz", "", Vector3.ZERO)
	add.call("lomo", "raiz", Vector3(0, joint_y, mid_z))
	add.call("cuello", "lomo", neck_pos)
	add.call("cabeza", "cuello", head_pos)
	add.call("cola", "lomo", tail_pos)
	for q in 4:
		var h: Vector3 = hoof[q]
		add.call(LEGS[q], "lomo", Vector3(h.x * .92, joint_y, h.z))
		add.call(LEGS[q] + "_b", LEGS[q], Vector3(h.x, knee_y if q < 2 else knee_y * 1.08, h.z))
	# ---- pesos
	var B := func(bname: String) -> int: return sk.find_bone(bname)
	var out_mesh := ImporterMesh.new()
	var custom_mask := 0
	for k in 4:
		custom_mask |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + k * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	for si in src_mesh.get_surface_count():
		var arrays: Array = src_mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(verts.size() * 4)
		weights.resize(verts.size() * 4)
		for vi in verts.size():
			var v := verts[vi]
			var p := Vector3(v.x, v.y, v.z * mirror)
			var w := {}
			# Patas: por debajo del vientre (con transición) y cerca de la columna de su pezuña.
			var q := (0 if p.z < mid_z else 2) + (0 if p.x < 0.0 else 1)
			var h: Vector3 = hoof[q]
			var col_d := Vector2(p.x - lerpf(h.x, h.x * .92, clampf(p.y / joint_y, 0, 1)), p.z - h.z).length()
			var leg_k := (1.0 - smoothstep(belly - H * .04, belly + H * .1, p.y)) * (1.0 - smoothstep(leg_r * 1.4, leg_r * 2.6, col_d))
			if p.z < front_z - leg_r * 1.8 or p.z > rear_z + leg_r * 2.2: leg_k = 0.0
			if leg_k > 0.0:
				var low := 1.0 - smoothstep(knee_y - H * .05, knee_y + H * .06, p.y)
				w[B.call(LEGS[q] + "_b")] = leg_k * low
				w[B.call(LEGS[q])] = leg_k * (1.0 - low)
			var rest := 1.0 - leg_k
			# Cuello y cabeza por delante de las manos; cola por detrás de las patas.
			var ahead := clampf((front_z - p.z) / maxf(.05, front_z - lo.z), 0.0, 1.0)
			var behind := clampf((p.z - rear_z) / maxf(.05, hi.z - rear_z), 0.0, 1.0)
			var above := smoothstep(belly - H * .05, belly + H * .1, p.y)
			var neck_k := smoothstep(.0, .3, ahead) * above
			var head_k := smoothstep(.42, .7, ahead) * above
			# Cuernos y cabeza enteros con la cabeza: esfera alrededor del centro de la cabeza y, por
			# encima del lomo en la mitad delantera, todo lo que sobresale (cuernos que se curvan atrás).
			var head_r := head_c.distance_to(neck_pos) * float(spec.get("head_k", 1.0))
			head_k = maxf(head_k, 1.0 - smoothstep(head_r * .55, head_r * .85, p.distance_to(head_c)))
			if p.y > top + H * .03 and p.z < rear_z: head_k = maxf(head_k, smoothstep(top + H * .03, top + H * .08, p.y))
			neck_k = maxf(neck_k, head_k)
			var tail_k := smoothstep(.35, .85, behind) * (smoothstep(belly, tail_pos.y, p.y) if spec.tail else 0.0)
			if absf(p.x) > half_w * 1.1: tail_k = 0.0
			w[B.call("cabeza")] = w.get(B.call("cabeza"), 0.0) + rest * head_k
			w[B.call("cuello")] = w.get(B.call("cuello"), 0.0) + rest * (neck_k - head_k)
			w[B.call("cola")] = w.get(B.call("cola"), 0.0) + rest * (1.0 - neck_k) * tail_k
			w[B.call("lomo")] = w.get(B.call("lomo"), 0.0) + rest * (1.0 - neck_k) * (1.0 - tail_k)
			# Los 4 mayores, normalizados.
			var keys := w.keys().filter(func(k): return w[k] > .001)
			keys.sort_custom(func(a, b): return w[a] > w[b])
			var total := 0.0
			for k in mini(4, keys.size()): total += w[keys[k]]
			for k in 4:
				if k < keys.size() and total > 0.0:
					bones[vi * 4 + k] = keys[k]; weights[vi * 4 + k] = w[keys[k]] / total
				else:
					bones[vi * 4 + k] = 0; weights[vi * 4 + k] = 0.0
			if keys.is_empty():
				bones[vi * 4] = B.call("lomo"); weights[vi * 4] = 1.0
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		var mat: Material = src_mesh.surface_get_material(si)
		if mat != null:
			mat = mat.duplicate()
			_coat(mat, src_mesh.surface_get_format(si))
		out_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat, src_mesh.surface_get_name(si), src_mesh.surface_get_format(si) & custom_mask)
	out_mesh.generate_lods(60.0, 25.0, [])
	var final_mesh: ArrayMesh = out_mesh.get_mesh()
	# ---- escena: Raíz (orientación del GLB) > Esqueleto > Malla, + AnimationPlayer
	var root := Node3D.new()
	root.name = id.capitalize()
	var orient := Node3D.new()
	orient.name = "Orientacion"
	orient.transform = to_root
	root.add_child(orient)
	orient.add_child(sk)
	var skin := Skin.new()
	for bi in sk.get_bone_count():
		skin.add_named_bind(sk.get_bone_name(bi), sk.get_bone_global_rest(bi).affine_inverse())
	var mi := MeshInstance3D.new()
	mi.name = "Cuerpo"
	mi.mesh = final_mesh
	mi.skin = skin
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap)
	var lib := AnimationLibrary.new()
	var ctx := {"sk": sk, "mirror": mirror, "spec": spec, "H": H, "belly": belly, "neck": neck_pos, "head": head_pos, "joint": joint_y, "knee": knee_y, "head_c": head_c}
	for clip in ["idle", "graze", "walk", "run", "alert"]:
		lib.add_animation(clip, make_clip(clip, ctx))
	ap.add_animation_library("", lib)
	for c in root.find_children("*", "", true, false): c.owner = root
	root.set_meta("rig_info", {"altura": H, "largo": L, "vientre": belly, "pezunas": hoof, "espejo": mirror})
	var packed := PackedScene.new()
	packed.pack(root)
	var path := OUT + id + ".scn"
	var err := ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS)
	print("RIG_GUARDADO ", id, " ", path, " err=", err, " superficies=", final_mesh.get_surface_count())
	root.free()
	src.free()


## Pelaje con color de vértice (lo mismo que valley_ambient_fauna._apply_authored_vertex_coat).
func _coat(mat: Material, fmt: int) -> void:
	if not (mat is StandardMaterial3D) or (fmt & Mesh.ARRAY_FORMAT_COLOR) == 0: return
	var m := mat as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = false
	if m.albedo_texture == null:
		m.albedo_color = Color("#c59874") if m.resource_name == "Pelaje bruno mate" else Color.WHITE


# ------------------------------------------------------------------ clips
## Ángulos en "espacio frente -Z": + en X adelanta el pie y levanta la cabeza hacia delante.
func make_clip(clip: String, c: Dictionary) -> Animation:
	var spec: Dictionary = c.spec
	var a := Animation.new()
	var len := {"idle": 4.0, "graze": 6.0, "walk": 1.15, "run": .56, "alert": 3.0}[clip] as float
	a.length = len
	a.loop_mode = Animation.LOOP_LINEAR
	var keys := 24 if clip in ["walk", "run"] else 30
	var sk: Skeleton3D = c.sk
	var bones := ["lomo", "cuello", "cabeza", "cola"] + LEGS + LEGS.map(func(l): return l + "_b")
	var tracks := {}
	for b in bones:
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath("Orientacion/Esqueleto:" + b))
		tracks[b] = t
	var tpos := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(tpos, NodePath("Orientacion/Esqueleto:lomo"))
	var lomo_rest: Vector3 = sk.get_bone_rest(sk.find_bone("lomo")).origin
	# Inclinación del cuello que lleva el hocico casi al suelo (para pastar).
	var neck: Vector3 = c.neck
	var head_c: Vector3 = c.head_c
	var arm := Vector2(head_c.z - neck.z, head_c.y - neck.y)
	var target := Vector2(arm.length() * -.55, -(neck.y - c.H * .1))
	var graze_pitch := clampf(-arm.angle_to(target), -1.25, 0.0)
	for k in keys + 1:
		var t := len * float(k) / float(keys)
		var ph := t / len * TAU
		var r := {}
		for b in bones: r[b] = Vector3.ZERO
		var lift := 0.0
		match clip:
			"idle":
				r["cuello"] = Vector3(spec.neck_up * .5 + .03 * sin(ph), .12 * sin(ph * .5), 0)
				r["cabeza"] = Vector3(.05 * sin(ph * 2.0), .1 * sin(ph * .5 + .7), .03 * sin(ph))
				r["lomo"] = Vector3(.008 * sin(ph * 2.0), 0, 0)
				r["cola"] = Vector3(-.35, .35 * sin(ph * 2.0), 0)
				lift = .004 * sin(ph * 2.0)
			"alert":
				r["cuello"] = Vector3(spec.neck_up + .22, .18 * sin(ph * .5), 0)
				r["cabeza"] = Vector3(-.12, .15 * sin(ph * .5 + .4), 0)
				r["cola"] = Vector3(-.15, .1 * sin(ph * 3.0), 0)
			"graze":
				# baja el cuello, arranca hierba (tirones cortos) y mastica; a mitad levanta un poco
				var down := 1.0 - .25 * smoothstep(.55, .7, t / len) * (1.0 - smoothstep(.8, .95, t / len))
				var tug := .05 * maxf(0.0, sin(ph * 6.0))
				r["cuello"] = Vector3(graze_pitch * down + tug, .08 * sin(ph), 0)
				r["cabeza"] = Vector3(-.15 * down + .04 * sin(ph * 12.0), .06 * sin(ph * 1.5), 0)
				r["lomo"] = Vector3(-.03 * down, 0, 0)
				r["mano_i"] = Vector3(-.04 * down, 0, 0)
				r["mano_d"] = Vector3(-.04 * down, 0, 0)
				r["cola"] = Vector3(-.35, .4 * sin(ph * 2.0), 0)
			"walk", "run":
				var run := clip == "run"
				var amp: float = spec.run_amp if run else spec.walk_amp
				# paso lateral (andar) o galope corto (correr): fases de cada pata
				var phases := [.25, .75, 0.0, .5] if not run else [.0, .12, .5, .62]
				for q in 4:
					var lp: float = ph + phases[q] * TAU
					var swing := sin(lp)
					var stance := cos(lp) # >0: el casco va hacia atrás apoyado
					var flex := maxf(0.0, -cos(lp + .6)) # rodilla doblada en el vuelo
					r[LEGS[q]] = Vector3(amp * swing, 0, 0)
					r[LEGS[q] + "_b"] = Vector3(-flex * (1.1 if q < 2 else .7) * (1.25 if run else 1.0), 0, 0)
				r["lomo"] = Vector3((.07 * sin(ph)) if run else .01 * sin(ph * 2.0), .02 * sin(ph) if not run else 0.0, .015 * sin(ph))
				r["cuello"] = Vector3(spec.neck_up + (.09 * sin(ph + 1.) if run else .05 * sin(ph * 2.0)), 0, 0)
				r["cabeza"] = Vector3(-.04 * sin(ph * 2.0), 0, 0)
				r["cola"] = Vector3(-.2 if run else -.35, .15 * sin(ph), 0)
				lift = (.06 * maxf(0.0, sin(ph * 2.0 + .4)) if run else .012 * sin(ph * 2.0))
		for b in bones:
			var e: Vector3 = r[b]
			# Espejo: en una malla con frente +Z, el giro en X cambia de signo (y el de Y también).
			var qr := Quaternion.from_euler(Vector3(e.x * c.mirror, e.y * c.mirror, e.z))
			a.rotation_track_insert_key(tracks[b], t, qr)
		a.position_track_insert_key(tpos, t, lomo_rest + Vector3(0, lift, 0))
	return a
