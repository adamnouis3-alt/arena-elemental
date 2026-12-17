## Dibujo de la fauna y del fuego del dragón (petición del usuario), creado y actualizado por fx_root.gd:
##  - aliento del Dragón Negro: cuerpo de llama (cono con ruido que se desplaza) + chispas desde el hueso
##    Head del modelo hasta la mira de la simulación (o.br), luz naranja, salpicadura en el suelo;
##  - aviso: brasas en la garganta (pose 1) y abanico rojo en el suelo ("dfire_tele");
##  - manchas de fuego (w.fire_patches): suelo chamuscado + llamas + algunas luces;
##  - carroña (w.carcasses): el animal tumbado sobre un charco oscuro, se hunde al final;
##  - aullidos de manada ("aullido"), rugido del oso ("oso_ruge") y del dragón ("dragon_roar").
## Solo aspecto: nada aquí toca la simulación ni usa w.rnd.
extends Node3D

const K := preload("res://scripts/game/fx_kit.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Fire := preload("res://scripts/sim/dragon_fire.gd")
const Settings := preload("res://scripts/game/settings.gd")

const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float power = 1.0;
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float along = UV.y; // 0 boca, 1 mira
	float t = TIME * 9.0 + seed;
	float n = n2(vec2(UV.x * 10.0, along * 6.0 - t)) * 0.55 + n2(vec2(UV.x * 23.0, along * 13.0 - t * 1.6)) * 0.45;
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float body = smoothstep(0.0, 0.06, along) * (1.0 - smoothstep(0.7, 1.0, along));
	float tongues = smoothstep(0.38 + along * 0.25, 0.85, n);
	float a = edge * body * tongues;
	vec3 hot = vec3(1.0, 0.85, 0.45);
	vec3 mid = vec3(1.0, 0.38, 0.05);
	vec3 cold = vec3(0.6, 0.06, 0.01);
	vec3 c = mix(hot, mid, smoothstep(0.0, 0.35, along + (n - 0.5) * 0.3));
	c = mix(c, cold, smoothstep(0.5, 1.0, along + (n - 0.5) * 0.3));
	ALBEDO = c * 1.7 * power;
	ALPHA = clamp(a * 0.95 * power, 0.0, 1.0);
}
"""

const PATCH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float life = 1.0;
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME * 3.0 + seed;
	float n = n2(p * 3.5 + vec2(seed, t)) * 0.55 + n2(p * 8.0 - vec2(t * 1.4, seed)) * 0.45;
	float disc = 1.0 - smoothstep(0.3, 1.0, r + (n - 0.5) * 0.6);
	float tongues = smoothstep(0.42, 0.8, n);
	float a = disc * (0.15 + tongues) * life;
	vec3 c = mix(vec3(1.0, 0.7, 0.2), vec3(0.85, 0.15, 0.02), smoothstep(0.0, 0.9, r + (0.5 - n) * 0.5));
	ALBEDO = c * (0.9 + tongues * 1.3);
	ALPHA = clamp(a * 0.8, 0.0, 1.0);
}
"""

var fxr = null # fx_root.gd (parts, shockwave, add_shake)
var main = null
var rng := RandomNumberGenerator.new()
var flames := {} # dragon id -> {node: MeshInstance3D, mat, light: OmniLight3D}
static var glb_flame := false # el Dragón Negro v5 dibuja su propio chorro (dragon_rig.gd): aquí no se pinta el cono
var patch_nodes: Array = [] # [scorch, fire] pairs
var patch_lights: Array[OmniLight3D] = []
var carc := {} # carcass id -> Node3D
var teles: Array = [] # {node, mat, t, d}
var _flame_sh: Shader
var _patch_sh: Shader
var _scorch_mat: StandardMaterial3D
var _blood_mat: StandardMaterial3D
var stats := {"breath_emits": 0, "teles": 0, "howls": 0, "roars": 0}


func _init() -> void:
	rng.seed = 0xd2a6
	_flame_sh = Shader.new()
	_flame_sh.code = FLAME_SHADER
	_patch_sh = Shader.new()
	_patch_sh.code = PATCH_SHADER
	_scorch_mat = K.basic(Color(0.05, 0.03, 0.02), 0.72, false, true)
	_scorch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scorch_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_blood_mat = K.basic(Color(0.22, 0.02, 0.02), 0.8, false, true)
	_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blood_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for i in 4:
		var l := OmniLight3D.new()
		l.light_color = Color("#ff7a28")
		l.omni_range = 7.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		patch_lights.append(l)


## Metros extra de cámara cerca de un jefe alado en combate (el dragón es enorme).
static func cam_extra(w, p: Vector3) -> float:
	var best := 0.0
	for o in w.ents:
		if not o.boss or o.dead or not o.get("fight", false):
			continue
		if o.kind != "dragon_negro" and o.kind != "wyvern":
			continue
		var d := JS.hypot(o.pos.x - p.x, o.pos.z - p.z)
		if d < 70:
			best = maxf(best, (3.5 if o.kind == "dragon_negro" else 1.5) * clampf((70.0 - d) / 30.0, 0.0, 1.0))
	return best


func update(w, dt: float, events: Array) -> void:
	if not ("fire_patches" in w and "carcasses" in w):
		return
	for ev in events:
		match String(ev.k):
			"aullido":
				_howl(w, ev)
			"oso_ruge":
				_bear_roar(w, ev)
			"dragon_roar":
				_dragon_roar(w, ev)
			"dfire_tele":
				_tele_cone(float(ev.x), float(ev.z), float(ev.a), float(ev.s), float(ev.r), float(ev.d))
			"bleed", "dust", "mash", "pounce", "snort":
				_ambush_fx(ev)
	_breaths(w, dt)
	_patches(w, dt)
	_carcasses(w)
	_update_teles(dt)
	_hud(w, dt)


# ---------------------------------------------------------------- aliento
func _vis(o: Dictionary):
	if main != null and "visuals" in main:
		return main.visuals.get(o.id)
	return null


func _mouth(o: Dictionary) -> Vector3:
	var v = _vis(o)
	if v != null and v.wyvern != null:
		var mp = v.wyvern.mouth_pos()
		if mp != null:
			return mp
	return Fire.mouth(o)


func _breaths(w, dt: float) -> void:
	var seen := {}
	for o in w.ents:
		if o.kind != "dragon_negro" or o.dead or o.gone:
			continue
		var pose := int(o.get("pose", 0))
		var br = o.get("br")
		var on: bool = br != null and bool(br.get("on", false))
		var aim: Vector3
		if on:
			aim = br.a
		elif pose == 3: # cliente: sin o.br, apunta al frente y abajo
			aim = Fire.ground_aim(o, float(o.rot_y), 14.0 + float(o.vscale) * Fire.MOUTH_Z)
			on = true
		if pose == 1 or pose == 3:
			_throat(o)
		if not on:
			continue
		seen[o.id] = true
		var m := _mouth(o)
		_flame(o, m, aim, dt)
	for id in flames.keys():
		if not seen.has(id):
			var f: Dictionary = flames[id]
			f.node.visible = false
			f.light.visible = false


func _throat(o: Dictionary) -> void:
	if fxr == null:
		return
	var m := _mouth(o)
	for i in 2:
		var v := Vector3(rng.randf() - 0.5, 0.6 + rng.randf(), rng.randf() - 0.5) * 1.6
		fxr.parts.emit(m + Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 0.5, v, 0.5 + rng.randf() * 0.4,
			K.hdr("#ff5a1a" if rng.randf() < 0.6 else "#ffc040", 2.4), 0.35 + rng.randf() * 0.3, 0)


func _flame(o: Dictionary, m: Vector3, aim: Vector3, dt: float) -> void:
	var f: Dictionary = flames.get(o.id, {})
	if f.is_empty():
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.25
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 20
		cm.rings = 8
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		var mat := ShaderMaterial.new()
		mat.shader = _flame_sh
		mat.set_shader_parameter("seed", rng.randf() * 50.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var l := OmniLight3D.new()
		l.light_color = Color("#ff8a30")
		l.shadow_enabled = false
		add_child(l)
		f = {"node": mi, "mat": mat, "light": l}
		flames[o.id] = f
	var axis := aim - m
	var L := minf(axis.length(), Fire.RANGE + 4.0)
	if L < 0.5:
		return
	var dir := axis / axis.length()
	var end := m + dir * L
	var mi2: MeshInstance3D = f.node
	mi2.visible = not glb_flame
	var y_axis := -dir # parte de arriba del cilindro (estrecha) en la boca
	var x_axis := y_axis.cross(Vector3.UP if absf(y_axis.y) < 0.95 else Vector3.RIGHT).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	var R := L * tan(Fire.CONE_HALF) * 0.8 + 0.4
	mi2.transform = Transform3D(Basis(x_axis * R, y_axis * L, z_axis * R), (m + end) * 0.5)
	(f.mat as ShaderMaterial).set_shader_parameter("power", 0.85 + 0.15 * sin(rng.randf() * 6.28))
	var l2: OmniLight3D = f.light
	l2.visible = true
	l2.position = m + dir * (L * 0.45)
	l2.omni_range = L * 0.9
	l2.light_energy = 7.0 + rng.randf() * 3.0
	if fxr == null:
		return
	# chispas a lo largo del chorro
	var n := int(ceil(dt * 420.0))
	var side := Vector3(x_axis)
	var up2 := Vector3(z_axis)
	for i in n:
		var spd := 30.0 + rng.randf() * 10.0
		var spread := tan(Fire.CONE_HALF) * spd * 0.85
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf())
		var v := dir * spd + (side * cos(a) + up2 * sin(a)) * spread * rr
		var life := L / spd * (0.75 + rng.randf() * 0.35)
		var hot := rng.randf()
		var c := K.hdr("#ffe8a0", 1.6) if hot < 0.2 else (K.hdr("#ff9020", 1.4) if hot < 0.65 else K.hdr("#ff3a0a", 1.3))
		fxr.parts.emit(m + dir * rng.randf() * 1.2, v, life, c, 0.5 + rng.randf() * 1.1 * (0.4 + rr), 0)
	# salpicadura y humo de brasas donde cae
	for i in int(ceil(dt * 160.0)):
		var v2 := Vector3(rng.randf() - 0.5, 0.4 + rng.randf(), rng.randf() - 0.5) * 7.0 + dir * 4.0
		v2.y = absf(v2.y) + 2.0
		fxr.parts.emit(end + Vector3(rng.randf() - 0.5, 0.2, rng.randf() - 0.5) * 2.5, v2, 0.5 + rng.randf() * 0.5,
			K.hdr("#ff7a20" if rng.randf() < 0.7 else "#ffd060", 2.4), 0.7 + rng.randf() * 1.0, -6)
	stats.breath_emits += n


# ---------------------------------------------------------------- manchas de fuego
func _patches(w, dt: float) -> void:
	var P: Array = w.fire_patches
	while patch_nodes.size() < P.size():
		var sc := MeshInstance3D.new()
		sc.mesh = K.flat_disc()
		sc.material_override = _scorch_mat
		sc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sc)
		var fi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2, 2)
		fi.mesh = pm
		var mat := ShaderMaterial.new()
		mat.shader = _patch_sh
		mat.set_shader_parameter("seed", rng.randf() * 40.0)
		fi.material_override = mat
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fi)
		patch_nodes.append([sc, fi])
	var cam_p: Vector3 = w.P.pos
	var order: Array = []
	for i in patch_nodes.size():
		var pr: Array = patch_nodes[i]
		var sc2: MeshInstance3D = pr[0]
		var fi2: MeshInstance3D = pr[1]
		if i >= P.size():
			sc2.visible = false
			fi2.visible = false
			continue
		var p: Dictionary = P[i]
		var r: float = p.r
		var life := clampf(float(p.t) / 1.2, 0.0, 1.0) # se apaga en el último segundo
		var b := _ground_basis(float(p.x), float(p.z), r)
		var y := float(p.y) + 0.12
		sc2.visible = true
		sc2.transform = Transform3D(b.scaled(Vector3(r * 1.25, 1, r * 1.25)), Vector3(p.x, y - 0.03, p.z))
		fi2.visible = life > 0.01
		fi2.transform = Transform3D(b.scaled(Vector3(r, 1, r)), Vector3(p.x, y, p.z))
		(fi2.material_override as ShaderMaterial).set_shader_parameter("life", life)
		if fxr != null and rng.randf() < dt * 30.0 * life:
			var a := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * r * 0.8
			fxr.parts.emit(Vector3(p.x + sin(a) * rr, y + 0.1, p.z + cos(a) * rr), Vector3((rng.randf() - 0.5) * 0.6, 2.2 + rng.randf() * 2.2, (rng.randf() - 0.5) * 0.6),
				0.45 + rng.randf() * 0.4, K.hdr("#ff8a2a" if rng.randf() < 0.7 else "#ffd060", 2.2), 0.6 + rng.randf() * 0.8, 1.5)
		order.append([Vector2(p.x - cam_p.x, p.z - cam_p.z).length(), i, life])
	order.sort_custom(func(x, y2): return x[0] < y2[0])
	for li in patch_lights.size():
		var l: OmniLight3D = patch_lights[li]
		if li >= order.size():
			l.visible = false
			continue
		var p2: Dictionary = P[order[li][1]]
		l.visible = true
		l.position = Vector3(p2.x, float(p2.y) + 1.2, p2.z)
		l.light_energy = (2.5 + rng.randf() * 1.2) * float(order[li][2])


func _ground_basis(x: float, z: float, r: float) -> Basis:
	var hx := Terrain.ground(x + r, z) - Terrain.ground(x - r, z)
	var hz := Terrain.ground(x, z + r) - Terrain.ground(x, z - r)
	var n := Vector3(-hx, 2.0 * r, -hz).normalized()
	var xa := Vector3(1, 0, 0)
	xa = (xa - n * xa.dot(n)).normalized()
	return Basis(xa, n, xa.cross(n).normalized())


# ---------------------------------------------------------------- carroña
func _carcasses(w) -> void:
	var seen := {}
	for c in w.carcasses:
		seen[c.id] = true
		var n: Node3D = carc.get(c.id)
		if n == null:
			n = Node3D.new()
			n.name = "Carrona"
			var pool := MeshInstance3D.new()
			pool.mesh = K.flat_disc()
			pool.material_override = _blood_mat
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pool.scale = Vector3(1.3, 1, 0.9) * float(c.sc)
			pool.position.y = 0.06
			n.add_child(pool)
			var cv = load("res://scripts/game/creature_visual.gd").new()
			if w.has_meta("elemental_valley"):
				load("res://landscape/valley_fauna_look.gd").setup(cv, String(c.kind), true)
			else:
				cv.setup(String(c.kind))
			cv.scale = Vector3.ONE * float(c.sc)
			if cv.has_meta("spider_glb"):
				load("res://scripts/game/spider_rig.gd").die(cv, true)
			elif cv.has_meta("wolf_glb"): # el lobo nuevo se tumba con el último fotograma de su clip de muerte
				load("res://scripts/game/wolf_rig.gd").die(cv, true)
			else:
				cv.rotation.z = 1.45 # tumbado de lado
				cv.position = Vector3(0.35 * float(c.sc), 0.25 * float(c.sc), 0)
			n.add_child(cv)
			n.rotation.y = float(c.rot)
			add_child(n)
			carc[c.id] = n
		var sink := maxf(0.0, 4.0 - float(c.t)) * 0.35
		n.position = Vector3(c.x, float(c.y) - sink, c.z)
	for id in carc.keys():
		if not seen.has(id):
			carc[id].queue_free()
			carc.erase(id)


# ---------------------------------------------------------------- avisos y gritos
func _tele_cone(x: float, z: float, a: float, s: float, r: float, d: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var rings := 8
	var pts: Array = []
	for ri in rings + 1:
		var rr := r * float(ri) / rings
		var row: Array = []
		for si in segs + 1:
			var ang := a - s + 2.0 * s * float(si) / segs
			var px := x + sin(ang) * rr
			var pz := z + cos(ang) * rr
			row.append(Vector3(px, maxf(Terrain.ground(px, pz), 0.0) + 0.18, pz))
		pts.append(row)
	for ri in rings:
		for si in segs:
			var p0: Vector3 = pts[ri][si]
			var p1: Vector3 = pts[ri][si + 1]
			var p2: Vector3 = pts[ri + 1][si + 1]
			var p3: Vector3 = pts[ri + 1][si]
			var u0 := float(ri) / rings
			var u1 := float(ri + 1) / rings
			for q in [[p0, u0], [p1, u0], [p2, u1], [p0, u0], [p2, u1], [p3, u1]]:
				st.set_uv(Vector2(0, q[1]))
				st.add_vertex(q[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := K.basic(K.hdr("#ff3a12", 1.2), 0.2, false, true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	teles.append({"node": mi, "mat": m, "t": 0.0, "d": d})
	stats.teles += 1


func _update_teles(dt: float) -> void:
	for e in teles.duplicate():
		e.t += dt
		if e.t >= e.d:
			e.node.queue_free()
			teles.erase(e)
			continue
		(e.mat as StandardMaterial3D).albedo_color.a = 0.12 + 0.12 * absf(sin(float(e.t) * 9.0))


func _howl(w, ev: Dictionary) -> void:
	stats.howls += 1
	if fxr == null:
		return
	var x := float(ev.x)
	var z := float(ev.z)
	fxr.shockwave(Vector3(x, 0, z), "#b8c8e8", 9.0, 1.1)
	fxr.shockwave(Vector3(x, 0, z), "#b8c8e8", 16.0, 1.6)


func _bear_roar(w, ev: Dictionary) -> void:
	stats.roars += 1
	if fxr == null:
		return
	var x := float(ev.x)
	var z := float(ev.z)
	var g := maxf(Terrain.ground(x, z), 0.0)
	fxr.shockwave(Vector3(x, 0, z), "#d8b080", 7.0, 0.7)
	fxr.parts.burst(Vector3(x, g + 0.4, z), Color("#8a7a60"), 26, 4.0, 0.7, 0.8, -4)
	if JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < 25:
		fxr.add_shake(0.25)


func _dragon_roar(w, ev: Dictionary) -> void:
	stats.roars += 1
	if fxr == null:
		return
	var x := float(ev.x)
	var z := float(ev.z)
	fxr.shockwave(Vector3(x, 0, z), "#ff2a3a", 22.0, 1.2)
	if JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < 70:
		fxr.add_shake(0.35)


# ---------------------------------------------------------------- emboscadas y forcejeo (afflictions.gd)
func _ambush_fx(ev: Dictionary) -> void:
	if fxr == null or not ev.has("p"):
		return
	var p: Vector3 = ev.p
	match String(ev.k):
		"bleed": # gotas de sangre
			for i in 5:
				fxr.parts.emit(p + Vector3(rng.randf() - 0.5, rng.randf() * 0.4, rng.randf() - 0.5) * 0.6,
					Vector3(rng.randf() - 0.5, 0.5 + rng.randf(), rng.randf() - 0.5), 0.6, Color(ev.get("c", "#b0101a")), 0.18, 9.0)
		"dust", "snort": # polvo al derribar / el jabalí escarba
			for i in (14 if ev.k == "dust" else 6):
				var a := rng.randf() * TAU
				fxr.parts.emit(p + Vector3(sin(a), 0.1, cos(a)) * 0.6, Vector3(sin(a) * 2.5, 0.8 + rng.randf(), cos(a) * 2.5), 0.7,
					Color(ev.get("c", "#9a8a6a")), 0.45, 1.5)
		"mash": # cada clic del forcejeo: chispazo de esfuerzo
			fxr.parts.emit(p + Vector3(0, 1.0, 0), Vector3(rng.randf() - 0.5, 2.0, rng.randf() - 0.5) * 2.0, 0.3, Color("#ffe28a"), 0.25, 0.0)
		"pounce": # sale de la maleza: hojas
			for i in 10:
				fxr.parts.emit(p + Vector3(rng.randf() - 0.5, 0.6 + rng.randf() * 0.6, rng.randf() - 0.5),
					Vector3(rng.randf() - 0.5, 1.0 + rng.randf(), rng.randf() - 0.5) * 3.0, 0.9, Color("#4a7a2a"), 0.22, 4.0)


## Aviso de forcejeo («¡Pulsa rápido! [clic]» y barra) y estados (Sangrado / Envenenado) del jugador local.
var hud_layer: CanvasLayer
var hud_box: Control
var hud_msg: Label
var hud_bar: ProgressBar
var hud_time: ProgressBar
var hud_status: Label
var hud_vig: ColorRect
var _hud_t := 0.0


func _hud_build() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "WildHud"
	hud_layer.layer = 5
	add_child(hud_layer)
	hud_vig = ColorRect.new()
	hud_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vig.color = Color(0.6, 0.0, 0.0, 0.0)
	hud_layer.add_child(hud_vig)
	hud_box = VBoxContainer.new()
	hud_box.anchor_left = 0.5
	hud_box.anchor_right = 0.5
	hud_box.anchor_top = 0.62
	hud_box.anchor_bottom = 0.62
	hud_box.offset_left = -210
	hud_box.offset_right = 210
	hud_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_box)
	hud_msg = Label.new()
	hud_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_msg.add_theme_font_size_override("font_size", 30)
	hud_msg.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_msg.add_theme_constant_override("outline_size", 8)
	hud_box.add_child(hud_msg)
	hud_bar = _bar(Color("#ffd23a"), 22)
	hud_box.add_child(hud_bar)
	hud_time = _bar(Color("#e04a3a"), 6)
	hud_box.add_child(hud_time)
	hud_status = Label.new()
	hud_status.anchor_left = 0.5
	hud_status.anchor_right = 0.5
	hud_status.anchor_top = 0.0
	hud_status.offset_left = -200
	hud_status.offset_right = 200
	hud_status.offset_top = 64
	hud_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_status.add_theme_font_size_override("font_size", 22)
	hud_status.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_status.add_theme_constant_override("outline_size", 6)
	hud_layer.add_child(hud_status)


func _bar(c: Color, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(420, h)
	b.max_value = 1.0
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.set_corner_radius_all(4)
	bg.border_color = Color(1, 1, 1, 0.5)
	bg.set_border_width_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = c
	fg.set_corner_radius_all(4)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b


func _hud(w, dt: float) -> void:
	if not ("pins" in w):
		return
	if hud_layer == null:
		_hud_build()
	_hud_t += dt
	var Aff = load("res://scripts/sim/afflictions.gd")
	var pin = Aff.my_pin(w)
	hud_box.visible = pin != null and Settings.hud_style != "nuevo" # en el nuevo no hay texto suelto de la atrapación
	var vig := 0.0
	if pin != null:
		var kind := String(pin.kind)
		var mashing := int(pin.need) > 0
		hud_msg.text = ("¡Te ha atrapado! " if kind == "grab" else "") + ("¡Pulsa rápido! [clic]" if mashing else "¡Derribado!")
		var pulse := 0.5 + 0.5 * sin(_hud_t * 14.0)
		hud_msg.add_theme_color_override("font_color", Color(1.0, 0.85 + 0.15 * pulse, 0.3 + 0.5 * pulse))
		hud_msg.scale = Vector2.ONE * (1.0 + 0.06 * pulse)
		hud_msg.pivot_offset = hud_msg.size * 0.5
		hud_bar.visible = mashing
		hud_bar.value = float(pin.prog)
		hud_time.value = clampf(float(pin.t) / maxf(0.01, float(pin.T)), 0.0, 1.0)
		vig = 0.18 + 0.08 * pulse
	var parts: Array = []
	var a = w.afflictions.get("me")
	if a != null:
		if a.has("bleed"):
			parts.append("🩸 Sangrado %d s" % ceili(float(a.bleed.t)))
			vig = maxf(vig, 0.06 + 0.05 * sin(_hud_t * 5.0))
		if a.has("poison"):
			parts.append("☠ Envenenado %d s" % ceili(float(a.poison.t)))
	hud_status.text = "   ".join(parts)
	hud_status.add_theme_color_override("font_color", Color("#ff5a4a") if a != null and a.has("bleed") else Color("#8aff5a"))
	hud_status.visible = not parts.is_empty() and Settings.hud_style != "nuevo"
	hud_vig.color.a = JS.lerp_js(hud_vig.color.a, vig, minf(1.0, dt * 8.0))
	hud_vig.color.g = 0.25 if a != null and a.has("poison") and not a.has("bleed") else 0.0
