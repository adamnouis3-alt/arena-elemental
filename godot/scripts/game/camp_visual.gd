## Goblin camps, tunnels and spike traps as meshes (mundo.html ~1067-1146 _build_camp / mound / traps)
## plus the visual part of campVis (~1167-1171: door follows c.gate, torches red while c.alarm>0, fire
## glow + sparks within 90 m of the camera, spikes up while trap.t>0).
## Built once from w.camps / w.tunnels / w.traps after world generation. worldgen.gd does not keep the
## stake positions, so they are recomputed here from the camp dict exactly as the reference loops
## (a from 0 by 1.05/R, skipping |wrapA(a-ga)| < (4.8/R)/2); the per-stake tilt/yaw/height jitter that the
## reference draws from rnd comes from a local RandomNumberGenerator seeded with the camp index, so it is
## NOT the browser's exact jitter. Never touches the world's rnd stream.
extends Node3D

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const K := preload("res://scripts/game/fx_kit.gd")

const TORCH_IDLE := Color("#ffa050")
const TORCH_ALARM := Color("#ff3020")

## Per camp: {c, stakes: int, stake_mm: MultiMesh, stake_xf: Array[Transform3D], door, torches: Array,
##            torch_mat, fire_glow}
var camps: Array = []
## Per trap: {tp, sp: Node3D}
var traps: Array = []
var tunnels: Array = []
var rng := RandomNumberGenerator.new()
var particles = null # fx_particles.gd (optional, set by fx_root)

var hide_m: StandardMaterial3D
var log_m: StandardMaterial3D
var bone_m: StandardMaterial3D
var rock_m: StandardMaterial3D
var met_m: StandardMaterial3D
var red_m: StandardMaterial3D
var dark_m: StandardMaterial3D
var stake_g: ArrayMesh


## Stake angles of camp c (the reference's `stakes` array).
static func stake_angles(c: Dictionary) -> Array:
	var R: float = c.R
	var ga: float = c.ga
	var gw := 4.8 / R
	var out: Array = []
	var a := 0.0
	while a < 6.283:
		if absf(JS.wrap_a(a - ga)) >= gw / 2:
			out.append(a)
		a += 1.05 / R
	return out


func _mats() -> void:
	hide_m = K.mat(Color("#8a6a48"), 0.95)
	log_m = K.mat(Color("#5a3e26"), 0.95)
	bone_m = K.mat(Color("#d8ccb0"), 0.8)
	rock_m = K.mat(Color("#3e3a35"), 1.0)
	met_m = K.mat(Color("#56565e"), 0.5, 0.6)
	red_m = K.mat(Color("#7a1e18"), 0.9)
	red_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark_m = K.basic(Color("#050404"), 1.0, false, true)
	stake_g = K.merge([[K.cyl(0.17, 0.2, 3.2, 6), Transform3D(Basis(), Vector3(0, 1.6, 0))],
		[K.cone(0.17, 0.55, 6), Transform3D(Basis(), Vector3(0, 3.47, 0))]])


func build(w) -> void:
	_mats()
	for c in w.camps:
		_build_camp(c)
	for tn in w.tunnels:
		_mound(tn)
	for tp in w.traps:
		_trap(tp)


func _skull(x: float, y: float, z: float, s: float = 1.0, ry: float = 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = Vector3(x, y, z)
	g.scale = Vector3.ONE * s
	g.rotation.y = ry
	add_child(g)
	var a := K.put(g, K.ball(0.16, 8, 6), bone_m, Vector3.ZERO)
	a.scale = Vector3(1, 0.9, 1.1)
	for e in [-1, 1]:
		K.put(g, K.ball(0.045, 6, 4), dark_m, Vector3(e * 0.06, 0.01, 0.14))
	return g


func _build_camp(c: Dictionary) -> void:
	var H := func(x: float, z: float) -> float: return Terrain.height(x, z)
	var R: float = c.R
	var ga: float = c.ga
	var cx: float = c.x
	var cz: float = c.z
	var big: bool = int(c.lvl) > 15
	rng.seed = 7919 + int(c.i) * 104729
	var rec := {"c": c, "torches": [], "stake_xf": []}
	# empalizada
	var angles := stake_angles(c)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stake_g
	mm.instance_count = angles.size()
	for i in angles.size():
		var a: float = angles[i]
		var px := cx + sin(a) * R
		var pz := cz + cos(a) * R
		var b := K.euler_xyz((rng.randf() - 0.5) * 0.14, rng.randf() * 6, (rng.randf() - 0.5) * 0.14)
		b = b * Basis.from_scale(Vector3(1, 0.85 + rng.randf() * 0.3, 1))
		var xf := Transform3D(b, Vector3(px, H.call(px, pz) - 0.3, pz))
		mm.set_instance_transform(i, xf)
		rec.stake_xf.append(xf)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = log_m
	add_child(mi)
	rec.stakes = angles.size()
	rec.stake_mm = mm
	# puerta
	var gx := cx + sin(ga) * R
	var gz := cz + cos(ga) * R
	var gy: float = H.call(gx, gz)
	var tx := cos(ga)
	var tz := -sin(ga)
	for s in [-1, 1]:
		var px: float = gx + tx * s * 2.6
		var pz: float = gz + tz * s * 2.6
		K.put(self, K.cyl(0.28, 0.32, 5, 7), log_m, Vector3(px, H.call(px, pz) + 2.2, pz))
		_skull(px, H.call(px, pz) + 4.9, pz, 1.4, ga)
	K.put(self, K.box(5.6, 0.4, 0.4), log_m, Vector3(gx, gy + 4.4, gz), ga)
	rec.door = K.put(self, K.box(4.7, 3.4, 0.3), log_m, Vector3(gx, gy + 1.7 + 3.6, gz), ga)
	rec.door.scale.y = 0.3
	rec.gy = gy
	# torres
	for s in [-1, 1]:
		var a: float = ga + s * 0.62
		var tr := R - 2.4
		var x := cx + sin(a) * tr
		var z := cz + cos(a) * tr
		var y: float = H.call(x, z)
		var th := 5.4
		for o in [[-0.8, -0.8], [0.8, -0.8], [-0.8, 0.8], [0.8, 0.8]]:
			K.put(self, K.cyl(0.11, 0.14, th + 2.6, 6), log_m, Vector3(x + o[0], y + (th + 2.6) / 2 - 0.2, z + o[1]))
		K.put(self, K.box(2.5, 0.22, 2.5), log_m, Vector3(x, y + th, z), a)
		for r in 4:
			var ra := a + r * PI / 2
			K.put(self, K.box(2.5, 0.5, 0.08), log_m, Vector3(x + sin(ra) * 1.22, y + th + 0.45, z + cos(ra) * 1.22), ra)
		K.put(self, K.cone(1.95, 1.5, 4), hide_m, Vector3(x, y + th + 3, z), a + PI / 4)
	# chozas
	var nH := 7 if big else 5
	for i in nH:
		var a: float = ga + 1.15 + i * (6.283 - 2.3) / (nH - 1)
		var r: float = R * (0.5 + (i % 2) * 0.18)
		var x := cx + sin(a) * r
		var z := cz + cos(a) * r
		var y: float = H.call(x, z)
		if absf(JS.wrap_a(a - (ga + PI))) < 0.5:
			continue
		K.put(self, K.cone(2.1, 3, 7), hide_m, Vector3(x, y + 1.4, z), a)
		K.put(self, K.disc(0.6, 8, 0, PI), dark_m, Vector3(x - sin(a) * 1.15, y + 0.02, z - cos(a) * 1.15), a + PI, false)
		var p := K.put(self, K.cyl(0.05, 0.05, 1.6, 5), log_m, Vector3(x - sin(a) * 1.6 + 1, y + 0.8, z - cos(a) * 1.6))
		_skull(p.position.x, y + 1.7, p.position.z, 0.8)
	# gran casa del rey
	if true:
		var a := ga + PI
		var r := R * 0.52
		var x := cx + sin(a) * r
		var z := cz + cos(a) * r
		var y: float = H.call(x, z)
		var s := 1.25 if big else 1.0
		K.put(self, K.cyl(3.3 * s, 3.5 * s, 2.8 * s, 8), log_m, Vector3(x, y + 1.2 * s, z))
		K.put(self, K.cone(4.3 * s, 3.2 * s, 8), hide_m, Vector3(x, y + 4.1 * s, z))
		var dx := x - sin(a) * 3.55 * s
		var dz := z - cos(a) * 3.55 * s
		K.put(self, K.box(1.8, 2.3, 0.1), dark_m, Vector3(dx, y + 1.1, dz), a, false)
		for k in [-1, 1]:
			var bx: float = dx + cos(a) * k * 1.4
			var bz: float = dz - sin(a) * k * 1.4
			var pm := QuadMesh.new()
			pm.size = Vector2(0.8, 2.4)
			K.put(self, pm, red_m, Vector3(bx, y + 2, bz), a, false)
			_skull(bx, y + 3.4, bz, 1.1, a + PI)
		for k in 5:
			var hx := sin(k / 5.0 * 6.283) * 1.2
			var h2 := K.put(self, K.cone(0.12, 0.9, 5), bone_m, Vector3(x + hx * s, y + 5.6 * s, z + cos(k / 5.0 * 6.283) * 1.2 * s))
			h2.rotation.z = hx * 0.3
	# hoguera, tótem y antorchas
	if true:
		var x := cx
		var z := cz
		var y: float = H.call(x, z)
		for k in 8:
			var a := k / 8.0 * 6.283
			var l := K.put(self, K.cyl(0.12, 0.12, 1.3, 6), log_m, Vector3(x + sin(a) * 0.5, y + 0.15, z + cos(a) * 0.5))
			l.basis = K.euler_xyz(0, a, PI / 2 - 0.3)
		rec.fire_glow = K.sprite(self, K.glow_material(Color("#ff8a3a"), 0.9), Vector3(x, y + 1, z), 4)
		rec.fire_pos = Vector3(x, y, z)
		var tx2 := x + sin(ga) * 4
		var tz2 := z + cos(ga) * 4
		var ty: float = H.call(tx2, tz2)
		K.put(self, K.cyl(0.22, 0.3, 4.6, 7), log_m, Vector3(tx2, ty + 2.3, tz2))
		for k in 3:
			_skull(tx2, ty + 1.6 + k * 1.1, tz2 + 0.25, 1.1, ga)
		for s2 in [-1, 1]:
			var h3 := K.put(self, K.cone(0.14, 1.1, 5), bone_m, Vector3(tx2 + s2 * 0.45, ty + 4.6, tz2))
			h3.rotation.z = -s2 * 0.9
	rec.torch_mat = K.glow_material(TORCH_IDLE, 0.85)
	for k in 7:
		var a: float = ga + 0.35 + k * (6.283 - 0.7) / 6
		var x := cx + sin(a) * (R - 1.6)
		var z := cz + cos(a) * (R - 1.6)
		var y: float = H.call(x, z)
		K.put(self, K.cyl(0.06, 0.08, 2.6, 5), log_m, Vector3(x, y + 1.3, z))
		rec.torches.append(K.sprite(self, rec.torch_mat, Vector3(x, y + 2.75, z), 1.5))
	camps.append(rec)


## mound(x,z,ry): tunnel entrance (camp tunnels and hidden tunnels).
func _mound(tn: Dictionary) -> void:
	var ry := atan2(float(tn.ex) - float(tn.x), float(tn.ez) - float(tn.z))
	var g := Node3D.new()
	g.position = Vector3(tn.x, Terrain.height(tn.x, tn.z), tn.z)
	g.rotation.y = ry
	add_child(g)
	var hs := SphereMesh.new()
	hs.radius = 2.6
	hs.height = 2.6
	hs.is_hemisphere = true
	hs.radial_segments = 9
	hs.rings = 3
	var m := K.put(g, hs, rock_m, Vector3.ZERO)
	m.scale = Vector3(1, 0.75, 1)
	var hole := K.put(g, K.disc(1.05, 14, 0, PI), dark_m, Vector3(0, 0.02, 2.28), 0.0, false)
	hole.scale = Vector3(1, 1.3, 1)
	for s in [-1, 1]:
		K.put(g, K.cyl(0.12, 0.14, 2, 6), log_m, Vector3(s * 1.15, 0.9, 2.2))
	K.put(g, K.box(2.6, 0.22, 0.25), log_m, Vector3(0, 1.9, 2.2))
	tunnels.append(g)


func _trap(tp: Dictionary) -> void:
	var g := Node3D.new()
	g.position = Vector3(tp.x, float(tp.y) + 0.02, tp.z)
	add_child(g)
	K.put(g, K.box(1.5, 0.06, 1.5), log_m, Vector3.ZERO)
	var sp := Node3D.new()
	g.add_child(sp)
	for i in 9:
		K.put(sp, K.cone(0.07, 0.5, 5), met_m, Vector3(((i % 3) - 1) * 0.42, 0.2, (int(i / 3.0) - 1) * 0.42))
	sp.position.y = -0.32
	traps.append({"tp": tp, "sp": sp})


## campVis visual part. `t` = world time, `cam` = camera position (null → player position).
func update(w, dt: float, t: float, cam = null) -> void:
	var cp: Vector3 = cam if cam != null else w.P.pos
	for rec in camps:
		var c: Dictionary = rec.c
		var d := JS.hypot(cp.x - float(c.x), cp.z - float(c.z))
		if d < 120:
			c.found = true # campVis: if(d<120)c.found=true (read by the compass/map)
		var gate: float = c.gate
		rec.door.position.y = float(rec.gy) + 1.7 + 3.6 * (1 - gate)
		rec.door.scale.y = 0.3 + 0.7 * gate
		var al: bool = float(c.alarm) > 0
		var tc: Color = TORCH_ALARM if al else TORCH_IDLE
		rec.torch_mat.albedo_color = Color(tc.r, tc.g, tc.b, 0.85)
		for l in rec.torches:
			var s := 1.5 + (0.35 * sin(t * 9 + l.position.x) if al else 0.08 * sin(t * 7 + l.position.z))
			l.scale = Vector3(s, s, 1)
		if d < 90:
			var fs := 4 + sin(t * 11) * 0.3
			rec.fire_glow.scale = Vector3(fs, fs, 1)
			if particles != null and rng.randf() < dt * 30:
				var fp: Vector3 = rec.fire_pos
				var r := rng.randf
				particles.emit(Vector3(fp.x + (r.call() - 0.5) * 0.8, fp.y + 0.4, fp.z + (r.call() - 0.5) * 0.8),
					Vector3((r.call() - 0.5) * 0.4, 2 + r.call() * 1.5, (r.call() - 0.5) * 0.4), 0.7, K.hdr("#ff8a3a", 1.8), 0.45, 0)
	for tr in traps:
		tr.sp.position.y = 0.05 if float(tr.tp.t) > 0 else -0.32


func torch_color(i: int) -> Color:
	return camps[i].torch_mat.albedo_color
