## "Arctic Blood Wolf" look for the lobo GLB (also dressed up as the Lobo Alfa boss).
##
## Not in the reference: mundo.html paints the GLB with its own vertex colours. This keeps the GLB's
## geometry and pivots (so animLegs still drives it) and replaces the surface:
##   * skin: wolf_fur.gdshader — white/pale-grey fur, blood on chest/throat/muzzle/paws, an X scar on
##     each shoulder, claw rakes on the haunches, a gash across the snout, pale eyes;
##   * fur: wolf_fur_shell.gdshader on SHELLS stacked copies of the fur triangles, pushed out along
##     smooth normals, longer at the neck ruff, cheeks, belly and tail, short on the muzzle and paws.
## Per vertex, the rebuilt meshes carry the rest-pose "wolf space" position in UV (x, y) + UV2.x (z),
## the shell layer in UV2.y and a material id in COLOR.a (fur, teeth, dark, eye, tongue).
## Built meshes are cached per GLB mesh, so every wolf shares them; materials are per creature.
extends RefCounted

const SKIN := preload("res://assets/shaders/wolf_fur.gdshader")
const SHELL := preload("res://assets/shaders/wolf_fur_shell.gdshader")

const ID_FUR := 0
const ID_TEETH := 1
const ID_DARK := 2
const ID_EYE := 3
const ID_TONGUE := 4

const SHELLS := 12
const FUR_LEN := 0.036 # metres at model scale 1, before the per-region factor
const SHELL_RANGE := 34.0 # shells fade out past this camera distance (the skin keeps the look)

## Looks. "arctic_blood": the reference card (bloodied survivor). "alfa": icy, almost clean boss.
const LOOKS := {
	"arctic_blood": {
		"fur_light": Color(0.76, 0.74, 0.70), "fur_dark": Color(0.60, 0.59, 0.57),
		"fur_warm": Color(0.77, 0.71, 0.61), "eye_color": Color(0.62, 0.74, 0.80), "eye_glow": 0.0,
		"blood": 0.65, "scars": 1.0,
	},
	"alfa": {
		"fur_light": Color(0.72, 0.77, 0.82), "fur_dark": Color(0.50, 0.56, 0.64),
		"fur_warm": Color(0.70, 0.76, 0.82), "eye_color": Color(0.45, 0.85, 1.0), "eye_glow": 3.0,
		"blood": 0.12, "scars": 0.7,
	},
}

## Estilo anime (Toon.active()): pelaje nevado de dos tonos (lomo gris azulado, vientre crema), menos sangre,
## ojos ámbar que brillan con un punto blanco, y la luz en bandas del toon (toon_kit.gd) en piel y pelo.
const LOOKS_ANIME := {
	"arctic_blood": {
		"fur_light": Color(0.95, 0.96, 0.99), "fur_dark": Color(0.52, 0.6, 0.78), "fur_warm": Color(1.0, 0.95, 0.86),
		"eye_color": Color(1.0, 0.74, 0.22), "eye_glow": 0.7, "blood": 0.3, "scars": 0.6,
		"guard_density": 95.0, "under_density": 170.0,
	},
	"alfa": {
		"fur_light": Color(0.88, 0.95, 1.0), "fur_dark": Color(0.36, 0.52, 0.82), "fur_warm": Color(0.92, 0.97, 1.0),
		"eye_color": Color(0.45, 0.92, 1.0), "eye_glow": 3.0, "blood": 0.04, "scars": 0.5,
		"guard_density": 95.0, "under_density": 170.0,
	},
}
## Luz en bandas (misma receta que toon_kit.gd) para los shaders del pelaje.
const TOON_LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float b1 = smoothstep(-0.08, 0.22, ndl);
	float b2 = smoothstep(0.28, 0.58, ndl);
	float sh = LIGHT_IS_DIRECTIONAL ? smoothstep(0.25, 0.55, ATTENUATION) : 1.0;
	float lit = b1 * sh;
	float level = mix(0.34, 0.72, b2);
	float fall = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(vec3(0.52, 0.60, 0.74) * 0.26, vec3(level), lit) * fall;
	float rim = smoothstep(0.58, 0.86, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * lit;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * rim * 0.24 * fall;
}
"""
## Ojo anime en la piel: iris más claro abajo, pupila oscura y punto de brillo (eye_c = centro del ojo +x).
const EYE_CODE := """vec3 q = vec3(abs(wp.x), wp.y, wp.z) - eye_c;
		alb *= mix(1.15, 0.45, smoothstep(-0.02, 0.03, q.y));
		alb *= mix(0.15, 1.0, smoothstep(0.01, 0.016, length(q)));
		em += alb * eye_glow;
		float hl = 1.0 - smoothstep(0.008, 0.011, length(q - vec3(0.004, 0.016, 0.012)));
		alb = mix(alb, vec3(1.0), hl);
		em += vec3(1.2) * hl;"""

static var _toon_sh := {}
static var _cache := {} # GLB mesh instance id -> {"skin": ArrayMesh, "shell": ArrayMesh, "ids": PackedInt32Array}


## Material id from the GLB's painted colour (linear) and the vertex position in its own mesh.
static func classify(c: Color, p: Vector3, part: String) -> int:
	if part == "Head" and c.r > 0.35 and c.b < c.r * 0.62 and c.g < c.r * 0.93 and p.z < 0.47 and p.y > 0.0:
		return ID_EYE
	if c.r > 0.15 and c.r > c.g * 2.0 and c.r > c.b * 1.8:
		return ID_TONGUE
	if c.r > 0.8 and c.g > 0.7:
		return ID_TEETH
	if maxf(c.r, maxf(c.g, c.b)) < 0.12 and c.b - c.r < 0.02:
		return ID_DARK
	return ID_FUR


## Which way the fur is combed at `w` on `part` (wolf space, before projecting onto the surface).
static func comb_dir(w: Vector3, part: String) -> Vector3:
	if part.begins_with("Leg"):
		return Vector3(0, -1, -0.15).normalized()
	if part == "Tail":
		return Vector3(0, -0.75, -1).normalized()
	if part == "Torso" and w.y < 0.75:
		return Vector3(signf(w.x) * 0.3, -1, -0.3).normalized() # belly hangs down
	return Vector3(0, -0.35, -1).normalized() # head and back: towards the tail


## How long the fur is at wolf-space point `w` on `part` (× FUR_LEN).
static func fur_factor(w: Vector3, part: String) -> float:
	match part:
		"Tail":
			return 2.4
		"HeadJaw":
			return 0.4
		"Head":
			if w.z > 0.95:
				return 0.35 # muzzle
			if w.y > 1.33:
				return 0.5 # ears
			return 1.0 + 0.6 * smoothstep(0.08, 0.2, absf(w.x)) # cheek ruff
		"Torso":
			var ruff := 1.0 - smoothstep(0.0, 0.42, w.distance_to(Vector3(0, 0.95, 0.52)))
			var belly := 1.0 - smoothstep(0.62, 0.8, w.y)
			return 1.1 + 1.0 * ruff + 0.5 * belly
	# legs: feathered at the top, short down at the paws
	return lerpf(0.5, 0.9, smoothstep(0.15, 0.55, w.y))


## Transform of `n` relative to `root` in the rest pose.
static func rest_xf(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != null and n != root:
		xf = n.transform * xf
		n = n.get_parent() as Node3D
	return xf


static func part_of(mi: Node, prefix: String) -> String:
	var p := mi.get_parent()
	while p != null and not String(p.name).begins_with(prefix):
		p = p.get_parent()
	return String(p.name).substr(prefix.length()) if p else ""


static func build(mesh: Mesh, xf: Transform3D, part: String) -> Dictionary:
	var key := mesh.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var a := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(verts.size())
		for i in verts.size():
			idx[i] = i
	var n := verts.size()
	var ids := PackedInt32Array()
	ids.resize(n)
	var wpos := PackedVector3Array()
	wpos.resize(n)
	var out_cols := PackedColorArray()
	out_cols.resize(n)
	var uv := PackedVector2Array()
	uv.resize(n)
	var uv2 := PackedVector2Array()
	uv2.resize(n)
	# smooth normals: the GLB is faceted (one normal per face), shells need one per position
	var acc := {}
	for i in n:
		var c := cols[i] if cols.size() == n else Color.GRAY
		ids[i] = classify(c, verts[i], part)
		var w := xf * verts[i]
		wpos[i] = w
		out_cols[i] = Color(c.r, c.g, c.b, ids[i] / 8.0)
		uv[i] = Vector2(w.x, w.y)
		uv2[i] = Vector2(w.z, 0)
		var k := Vector3i((verts[i] * 2000.0).round())
		acc[k] = acc.get(k, Vector3.ZERO) + norms[i]
	# fur skin gets smooth normals so the GLB's facets do not show through the coat
	var skin_n := norms.duplicate()
	for i in n:
		if ids[i] == ID_FUR:
			skin_n[i] = (acc[Vector3i((verts[i] * 2000.0).round())] as Vector3).normalized()
	var skin_a := []
	skin_a.resize(Mesh.ARRAY_MAX)
	skin_a[Mesh.ARRAY_VERTEX] = verts
	skin_a[Mesh.ARRAY_NORMAL] = skin_n
	skin_a[Mesh.ARRAY_COLOR] = out_cols
	skin_a[Mesh.ARRAY_TEX_UV] = uv
	skin_a[Mesh.ARRAY_TEX_UV2] = uv2
	skin_a[Mesh.ARRAY_INDEX] = idx
	var skin := ArrayMesh.new()
	skin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, skin_a)
	# shells: only triangles whose three corners are fur
	var tri := PackedInt32Array()
	var used := {}
	for t in range(0, idx.size(), 3):
		if ids[idx[t]] == ID_FUR and ids[idx[t + 1]] == ID_FUR and ids[idx[t + 2]] == ID_FUR:
			for j in 3:
				tri.append(idx[t + j])
				used[idx[t + j]] = true
	var shell: ArrayMesh = null
	if not tri.is_empty():
		var src: Array = used.keys()
		src.sort()
		var remap := {}
		for j in src.size():
			remap[src[j]] = j
		var to_local := xf.basis.inverse()
		var sv := PackedVector3Array()
		var sn := PackedVector3Array()
		var sc := PackedColorArray()
		var su := PackedVector2Array()
		var su2 := PackedVector2Array()
		var si := PackedInt32Array()
		for L in range(1, SHELLS + 1):
			var h := float(L) / SHELLS
			for i in src:
				var nn: Vector3 = acc[Vector3i((verts[i] * 2000.0).round())].normalized()
				var flen := FUR_LEN * fur_factor(wpos[i], part)
				# strands rise from the skin, then lie down along the comb direction
				var comb := to_local * comb_dir(wpos[i], part)
				comb = (comb - nn * comb.dot(nn)).normalized() if absf(comb.dot(nn)) < 0.98 else Vector3.ZERO
				sv.append(verts[i] + nn * flen * h * (1.0 - 0.45 * h) + comb * flen * h * h * 0.9)
				sn.append(nn)
				sc.append(out_cols[i])
				su.append(uv[i])
				su2.append(Vector2(uv2[i].x, h))
			var base := (L - 1) * src.size()
			for t in tri:
				si.append(base + remap[t])
		var sa := []
		sa.resize(Mesh.ARRAY_MAX)
		sa[Mesh.ARRAY_VERTEX] = sv
		sa[Mesh.ARRAY_NORMAL] = sn
		sa[Mesh.ARRAY_COLOR] = sc
		sa[Mesh.ARRAY_TEX_UV] = su
		sa[Mesh.ARRAY_TEX_UV2] = su2
		sa[Mesh.ARRAY_INDEX] = si
		shell = ArrayMesh.new()
		shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
	var res := {"skin": skin, "shell": shell, "ids": ids}
	_cache[key] = res
	return res


## Variante toon de un shader del pelaje (cacheada): luz en bandas, colores menos apagados, ojo anime.
static func toon_shader(base: Shader) -> Shader:
	if _toon_sh.has(base):
		return _toon_sh[base]
	var c := base.code.replace("shader_type spatial;", "shader_type spatial;\nuniform vec3 eye_c = vec3(0.16, 1.13, 0.89);")
	c = c.replace("mix(0.62, 0.95, far)", "mix(0.9, 1.0, far)").replace("fur *= mix(0.6, 1.0,", "fur *= mix(0.84, 1.0,")
	c = c.replace("em += eye_color * eye_glow;", EYE_CODE)
	var s := Shader.new()
	s.code = c + TOON_LIGHT
	_toon_sh[base] = s
	return s


static func make_materials(look: String, noise_seed: float) -> Array[ShaderMaterial]:
	var toon: bool = load("res://scripts/game/toon_kit.gd").active()
	var L: Dictionary = LOOKS_ANIME[look] if toon else LOOKS[look]
	var out: Array[ShaderMaterial] = []
	for sh in [SKIN, SHELL]:
		var m := ShaderMaterial.new()
		m.shader = toon_shader(sh) if toon else sh
		for k in L:
			m.set_shader_parameter(k, L[k])
		m.set_shader_parameter("seed", noise_seed)
		if sh == SKIN:
			m.set_shader_parameter("shell_range", SHELL_RANGE)
		out.append(m)
	return out


## Dresses the "lobo" GLB sub-tree `src` in place. Returns [skin_material, shell_material].
static func apply(src: Node3D, look: String, noise_seed: float) -> Array[ShaderMaterial]:
	var mats := make_materials(look, noise_seed)
	var K = load("res://scripts/game/toon_kit.gd")
	if K.active():
		# contorno de dibujo animado en la piel y el centro del ojo para el brillo anime
		mats[0].next_pass = K.outline(Color(0.11, 0.12, 0.17))
		var hd := src.find_child("loboHead", true, false) as Node3D
		if hd != null:
			mats[0].set_shader_parameter("eye_c", rest_xf(hd, src) * Vector3(0.164, 0.075, 0.405))
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var part := part_of(m, "lobo")
		var built := build(m.mesh, rest_xf(m, src), part)
		m.mesh = built.skin
		m.material_override = mats[0]
		if built.shell:
			var s := MeshInstance3D.new()
			s.name = "FurShell"
			s.mesh = built.shell
			s.material_override = mats[1]
			s.transform = m.transform
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.visibility_range_end = SHELL_RANGE
			s.visibility_range_end_margin = 6.0
			s.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			m.get_parent().add_child(s)
	return mats
