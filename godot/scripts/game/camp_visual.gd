## Goblin camps, tunnels and spike traps as meshes (mundo.html ~1067-1146 _build_camp / mound / traps)
## plus the visual part of campVis (~1167-1171: door follows c.gate, torches red while c.alarm>0, fire
## glow + sparks within 90 m of the camera, spikes up while trap.t>0).
## Built once from w.camps / w.tunnels / w.traps after world generation. worldgen.gd does not keep the
## stake positions, so they are recomputed here from the camp dict exactly as the reference loops
## (a from 0 by 1.05/R, skipping |wrapA(a-ga)| < (4.8/R)/2); the per-stake tilt/yaw/height jitter that the
## reference draws from rnd comes from a local RandomNumberGenerator seeded with the camp index, so it is
## NOT the browser's exact jitter. Never touches the world's rnd stream.
## Civilisation settlements (camps with c.civ = orco / elfo / delfo / enano; mundo_razas_wip.html
## 1202-1263) get their own look (_build_civ_camp): orc palisade of sharpened logs, white elven wall with
## ivy, obsidian spikes of the dark elves, crenellated dwarven wall; towers, houses, the leader's hall
## (orc longhouse, elven tree, dark pyramid, dwarven hall), the centre piece (bonfire, moon fountain,
## obelisk, forge brazier) and torches in the race colour (TS[civ].tc). The wall jitter the reference
## draws from its own rr() comes from the local RNG here.
extends Node3D

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const BV := preload("res://scripts/game/build_visual.gd") # texturas pintadas (BV.tex / BV.textured)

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
var _br_sig := ""
var _ram_root: Node3D = null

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


## Estilo anime: colores más vivos y cálidos (pieles claras, madera rojiza, estandartes bermellón).
var gob_ban: StandardMaterial3D # estandarte goblin bordado
var stripe_m: StandardMaterial3D # franjas de pintura ocre de las chozas goblin


func _mats() -> void:
	hide_m = K.mat(Color("#c89a62"), 0.95)
	log_m = K.mat(Color("#7c4c2a"), 0.95)
	bone_m = K.mat(Color("#f2e6c8"), 0.8)
	rock_m = K.mat(Color("#6a5e52"), 1.0)
	met_m = K.mat(Color("#7a7c8a"), 0.5, 0.6)
	red_m = K.mat(Color("#d8362a"), 0.9)
	red_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	stripe_m = K.mat(Color("#e0a040"), 0.9)
	# texturas pintadas: cuero cosido, madera con vetas, sillares, tela
	BV.textured(hide_m, "piel", Vector2(3, 2))
	BV.textured(log_m, "madera", Vector2(1, 2))
	BV.textured(rock_m, "piedra", Vector2(3, 2))
	BV.textured(met_m, "oro")
	BV.textured(red_m, "tela")
	gob_ban = K.mat(Color.WHITE, 0.9)
	gob_ban.albedo_texture = BV.banner_tex(Color("#d8362a"))
	gob_ban.cull_mode = BaseMaterial3D.CULL_DISABLED
	BV.textured(stripe_m, "tela", Vector2(3, 1))
	dark_m = K.basic(Color("#050404"), 1.0, false, true)
	stake_g = K.merge([[K.cyl(0.17, 0.2, 3.2, 6), Transform3D(Basis(), Vector3(0, 1.6, 0))],
		[K.cone(0.17, 0.55, 6), Transform3D(Basis(), Vector3(0, 3.47, 0))]])


## Settlement colours per race (TS[civ] of mundo_razas_wip.html: torches tc, fire fg/fc, banners ban).
const CIV_TS := {
	"orco": {"tc": "#ff6a30", "fg": "#ff7a3a", "ban": "#8a1a14"},
	"elfo": {"tc": "#9affc8", "fg": "#7affd0", "ban": "#2a7a4a"},
	"delfo": {"tc": "#b060ff", "fg": "#a050ff", "ban": "#5a1a8a"},
	"enano": {"tc": "#ffb060", "fg": "#ff9a40", "ban": "#1a3a7a"},
}

var stone_w: StandardMaterial3D
var stone_g: StandardMaterial3D
var obs_m: StandardMaterial3D
var dark_w: StandardMaterial3D
var leaf_m: StandardMaterial3D
var hide_d: StandardMaterial3D
var slate_m: StandardMaterial3D
var purp_m: StandardMaterial3D
var bark_m: StandardMaterial3D
var gold_m: StandardMaterial3D
# estilo anime: tejados de colores vivos, metales y runas que brillan (emisión, sin luces nuevas)
var jade_m: StandardMaterial3D # tejados élficos verde jade
var silver_m: StandardMaterial3D # remates de plata de los elfos oscuros
var bronze_m: StandardMaterial3D # bronce enano
var fur_m: StandardMaterial3D # pieles de los orcos
var rune_v: StandardMaterial3D # runas violetas (elfos oscuros)
var rune_c: StandardMaterial3D # runas turquesa (enanos)


func _civ_mats() -> void:
	if stone_w != null:
		return
	stone_w = K.mat(Color("#f6f2e6"), 0.85)
	stone_g = K.mat(Color("#b4a48c"), 0.85)
	obs_m = K.emissive(Color("#3c3058"), Color("#1c0838"), 1.0, 0.45, 0.3)
	dark_w = K.mat(Color("#6e4a2e"), 0.85)
	leaf_m = K.mat(Color("#52c05a"), 0.85)
	hide_d = K.mat(Color("#a86e40"), 0.85)
	slate_m = K.mat(Color("#3a66b8"), 0.85)
	purp_m = K.emissive(Color("#7a44c4"), Color("#300a62"), 1.0, 0.85)
	bark_m = K.mat(Color("#8a6038"), 0.85)
	gold_m = K.mat(Color("#f2c440"), 0.3, 0.8)
	jade_m = K.mat(Color("#2cb487"), 0.8)
	silver_m = K.mat(Color("#d4d6ea"), 0.3, 0.7)
	bronze_m = K.mat(Color("#cf8a3c"), 0.35, 0.7)
	fur_m = K.mat(Color("#e2d2b0"), 1.0)
	rune_v = K.basic(Color(1.5, 0.6, 2.8).linear_to_srgb())
	rune_c = K.basic(Color(0.5, 2.0, 2.6).linear_to_srgb())
	# texturas pintadas (se multiplican por el color: cada raza conserva su paleta)
	for e in [[stone_w, "piedra", Vector2(3, 2)], [stone_g, "piedra", Vector2(3, 2)], [obs_m, "piedra", Vector2(2, 3)],
			[dark_w, "madera", Vector2(1, 2)], [hide_d, "piel", Vector2(3, 2)], [slate_m, "tejas", Vector2(4, 2)],
			[purp_m, "tejas", Vector2(4, 2)], [bark_m, "madera", Vector2(2, 4)], [gold_m, "oro", Vector2.ONE],
			[jade_m, "tejas", Vector2(5, 2)], [silver_m, "oro", Vector2.ONE], [bronze_m, "oro", Vector2.ONE],
			[fur_m, "piel", Vector2(2, 2)], [rune_v, "runa", Vector2(3, 1)], [rune_c, "runa", Vector2(3, 1)], [leaf_m, "suave", Vector2(2, 2)]]:
		BV.textured(e[0], e[1], e[2])


## Banderola en un mástil (decorado, sin colisión): mástil vertical y paño doble cara hacia un lado.
func _flag(x: float, y: float, z: float, ry: float, cloth: Material, pole: Material, h := 2.4) -> void:
	K.put(self, K.cyl(0.05, 0.06, h, 5), pole, Vector3(x, y + h / 2, z))
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.65)
	K.put(self, q, cloth, Vector3(x + cos(ry) * 0.58, y + h - 0.4, z - sin(ry) * 0.58), ry, false)
	K.put(self, K.ball(0.1, 6, 4), gold_m if gold_m != null else pole, Vector3(x, y + h + 0.06, z))


static func is_civ(c: Dictionary) -> bool:
	return CIV_TS.has(str(c.get("civ", "")))


func build(w) -> void:
	_mats()
	for c in w.camps:
		var n0 := get_child_count()
		if is_civ(c):
			_build_civ_camp(c)
		else:
			_build_camp(c)
		# performance: the camp's static pieces become one mesh per material (mesh_merge.gd); the door, torches
		# and fire glow stay their own nodes (update() moves them)
		var rec: Dictionary = camps[-1]
		var keep: Array = [rec.get("door"), rec.get("fire_glow")] + rec.get("torches", [])
		load("res://scripts/game/mesh_merge.gd").merge(self, get_children().slice(n0), keep)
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
	rec.stake_a = angles # segment lookup when a siege breaches the palisade (siege.gd)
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
		_flag(x, y + th + 3.6, z, a, gob_ban, log_m, 1.8) # banderola roja en lo alto
		for r in 4: # cuernos en las esquinas del tejado
			var ra := a + PI / 4 + r * PI / 2
			var hn := K.put(self, K.cone(0.09, 0.7, 5), bone_m, Vector3(x + sin(ra) * 1.45, y + th + 2.45, z + cos(ra) * 1.45))
			hn.basis = K.euler_xyz(cos(ra) * 0.7, 0, -sin(ra) * 0.7)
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
		K.put(self, K.cyl(1.6, 1.84, 0.32, 7), stripe_m, Vector3(x, y + 0.5, z), a) # franja pintada
		K.put(self, K.cyl(0.62, 0.78, 0.22, 7), red_m, Vector3(x, y + 2.05, z), a)
		for k2 in 3: # palos asomando por la punta
			var st := K.put(self, K.cyl(0.04, 0.05, 1.0, 4), log_m, Vector3(x, y + 3.0, z))
			st.basis = K.euler_xyz(0.35 * cos(k2 * 2.1), 0, 0.35 * sin(k2 * 2.1))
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
		K.put(self, K.cyl(4.36 * s, 4.46 * s, 0.35, 8), stripe_m, Vector3(x, y + 2.55 * s, z)) # alero pintado
		K.put(self, K.cyl(3.4 * s, 3.6 * s, 0.4, 8), red_m, Vector3(x, y + 0.2, z)) # zócalo rojo
		_flag(x, y + 5.4 * s, z, a, gob_ban, log_m, 2.6)
		var dx := x - sin(a) * 3.55 * s
		var dz := z - cos(a) * 3.55 * s
		K.put(self, K.box(1.8, 2.3, 0.1), dark_m, Vector3(dx, y + 1.1, dz), a, false)
		for k in [-1, 1]:
			var bx: float = dx + cos(a) * k * 1.4
			var bz: float = dz - sin(a) * k * 1.4
			var pm := QuadMesh.new()
			pm.size = Vector2(0.8, 2.4)
			K.put(self, pm, gob_ban, Vector3(bx, y + 2, bz), a, false)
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
		var tc: Color = TORCH_ALARM if al else rec.get("tc", TORCH_IDLE)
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
					Vector3((r.call() - 0.5) * 0.4, 2 + r.call() * 1.5, (r.call() - 0.5) * 0.4), 0.7, K.hdr(rec.get("fc", "#ff8a3a"), 1.8), 0.45, 0)
	for tr in traps:
		tr.sp.position.y = 0.05 if float(tr.tp.t) > 0 else -0.32
	_siege_vis(w)


func torch_color(i: int) -> Color:
	return camps[i].torch_mat.albedo_color


## Civilisation settlement (mundo_razas_wip.html 1202-1263). Same record shape as _build_camp (door,
## torches, torch_mat, fire_glow, fire_pos) plus tc / fc (race torch and fire colours) and civ.
func _build_civ_camp(c: Dictionary) -> void:
	_civ_mats()
	var H := func(x: float, z: float) -> float: return Terrain.height(x, z)
	var civ: String = c.civ
	var D: Dictionary = CIV_TS[civ].duplicate()
	for key in ["tc", "fg", "ban"]: # civs_gen.gd keeps TS colours on the camp
		if c.has(key) and typeof(c[key]) == TYPE_STRING:
			D[key] = c[key]
	var R: float = c.R
	var ga: float = c.ga
	var cx: float = c.x
	var cz: float = c.z
	var at := func(a: float, r: float) -> Vector2: return Vector2(cx + sin(a) * r, cz + cos(a) * r)
	rng.seed = 31337 + int(c.get("i", 0)) * 104729
	var rec := {"c": c, "civ": civ, "torches": [], "stake_xf": [], "tc": Color(D.tc), "fc": String(D.fg)}
	var wm: StandardMaterial3D = {"orco": dark_w, "elfo": stone_w, "delfo": obs_m, "enano": stone_g}[civ]
	var bc := Color(D.ban) # estandarte más vivo (estilo anime): mismo tono, más saturado y luminoso
	var vc := Color.from_hsv(bc.h, minf(1.0, bc.s * 1.05), maxf(bc.v, 0.7))
	var ban_m := K.mat(Color.WHITE, 0.85) # paño bordado: el color va en la textura
	ban_m.albedo_texture = BV.banner_tex(vc)
	ban_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var band_m := BV.textured(K.mat(vc, 0.85), "tela", Vector2(4, 1)) # franjas y aleros pintados del color de la raza
	# muralla
	var step: float = {"orco": 1.0, "elfo": 2.0, "delfo": 1.25, "enano": 2.2}[civ] / R
	var segs: Array = []
	var a0 := 0.0
	while a0 < 6.283:
		if absf(JS.wrap_a(a0 - ga)) > 2.6 / R:
			segs.append(a0)
		a0 += step
	var wg: Mesh
	match civ:
		"orco":
			wg = K.merge([[K.cyl(0.22, 0.27, 4.2, 6), Transform3D(Basis(), Vector3(0, 2.1, 0))],
				[K.cone(0.22, 0.6, 6), Transform3D(Basis(), Vector3(0, 4.5, 0))]])
		"elfo":
			wg = K.merge([[K.box(2.1, 2.6, 0.5), Transform3D(Basis(), Vector3(0, 1.2, 0))]])
		"delfo":
			wg = K.merge([[K.cone(0.6, 5.4, 4), Transform3D(Basis(), Vector3(0, 2.5, 0))]])
		_:
			wg = K.merge([[K.box(2.3, 3.6, 1.1), Transform3D(Basis(), Vector3(0, 1.6, 0))],
				[K.box(0.7, 0.6, 1.1), Transform3D(Basis(), Vector3(-0.6, 3.7, 0))],
				[K.box(0.7, 0.6, 1.1), Transform3D(Basis(), Vector3(0.6, 3.7, 0))]])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = wg
	mm.instance_count = segs.size()
	var deco: MultiMesh = null
	if civ == "elfo":
		deco = MultiMesh.new()
		deco.transform_format = MultiMesh.TRANSFORM_3D
		deco.mesh = K.ball(0.75, 5, 3)
		deco.instance_count = segs.size()
	# remate de la muralla (solo decorado): albardilla dorada élfica, franja de runas enana, punta de plata oscura
	var trim: MultiMesh = null
	var trim_m: StandardMaterial3D = null
	if civ in ["elfo", "enano", "delfo"]:
		trim = MultiMesh.new()
		trim.transform_format = MultiMesh.TRANSFORM_3D
		trim.mesh = {"elfo": K.box(2.16, 0.16, 0.62), "enano": K.box(1.4, 0.16, 1.14), "delfo": K.cone(0.16, 0.9, 4)}[civ]
		trim.instance_count = segs.size()
		trim_m = {"elfo": gold_m, "enano": rune_c, "delfo": silver_m}[civ]
	var tilt := civ == "orco" or civ == "delfo"
	var given: Array = c.get("wall", [])
	if given.size() == segs.size() and not given.is_empty(): # civs_gen.gd: the browser's own rr() jitter
		segs.clear()
		for q in given:
			segs.append(float(q.a))
	for i in segs.size():
		var a: float = segs[i]
		var p: Vector2 = at.call(a, R)
		var py: float = H.call(p.x, p.y) - 0.3
		var rx := (rng.randf() - 0.5) * 0.16 if tilt else 0.0
		var ry := rng.randf() * 6 if civ == "orco" else a
		var rz := (rng.randf() - 0.5) * 0.16 if tilt else 0.0
		var sy := 1.0
		if civ == "delfo":
			sy = 0.8 + rng.randf() * 0.5
		elif civ == "orco":
			sy = 0.85 + rng.randf() * 0.3
		if i < given.size() and given.size() == segs.size():
			var q: Dictionary = given[i]
			p = Vector2(float(q.x), float(q.z))
			py = float(q.y)
			rx = float(q.rx)
			ry = float(q.ry)
			rz = float(q.rz)
			sy = float(q.sy)
		var b := K.euler_xyz(rx, ry, rz)
		var xf := Transform3D(b * Basis.from_scale(Vector3(1, sy, 1)), Vector3(p.x, py, p.y))
		mm.set_instance_transform(i, xf)
		rec.stake_xf.append(xf)
		if deco != null:
			deco.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(1.4, 0.8, 0.7)), Vector3(p.x, py + 2.8, p.y)))
		if trim != null:
			if civ == "delfo": # punta de plata que sigue la inclinación y la altura de la púa
				trim.set_instance_transform(i, Transform3D(xf.basis, xf * Vector3(0, 4.75, 0)))
			else:
				trim.set_instance_transform(i, Transform3D(b, xf * Vector3(0, 2.55 if civ == "elfo" else 2.7, 0)))
	var wmi := MultiMeshInstance3D.new()
	wmi.name = "CivWall"
	wmi.multimesh = mm
	wmi.material_override = wm
	add_child(wmi)
	if deco != null:
		var dmi := MultiMeshInstance3D.new()
		dmi.multimesh = deco
		dmi.material_override = leaf_m
		add_child(dmi)
	if trim != null:
		var tmi := MultiMeshInstance3D.new()
		tmi.multimesh = trim
		tmi.material_override = trim_m
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tmi)
	rec.stakes = segs.size()
	rec.stake_mm = mm
	rec.stake_a = segs # segment lookup when a siege breaches the wall (siege.gd)
	# puerta
	var gp: Vector2 = at.call(ga, R)
	var gx := gp.x
	var gz := gp.y
	var gy: float = H.call(gx, gz)
	var tx := cos(ga)
	var tz := -sin(ga)
	for s in [-1, 1]:
		var px: float = gx + tx * s * 2.8
		var pz: float = gz + tz * s * 2.8
		var py: float = H.call(px, pz)
		match civ:
			"enano":
				K.put(self, K.box(1.6, 6, 1.6), wm, Vector3(px, py + 2.6, pz), ga)
				K.put(self, K.box(1.85, 0.45, 1.85), bronze_m, Vector3(px, py + 5.75, pz), ga) # capitel de bronce
				K.put(self, K.box(0.26, 3.4, 1.64), rune_c, Vector3(px, py + 2.9, pz), ga, false) # runas
			"delfo":
				K.put(self, K.cone(0.8, 7, 4), wm, Vector3(px, py + 3.2, pz), ga)
				K.put(self, K.cyl(0.55, 0.6, 0.25, 4), rune_v, Vector3(px, py + 2.0, pz), ga, false) # anillo de runas
				K.put(self, K.cyl(0.36, 0.4, 0.2, 4), silver_m, Vector3(px, py + 3.6, pz), ga)
				K.sprite(self, K.glow_material(Color(D.tc), 0.85), Vector3(px, py + 6.4, pz), 1.4)
			"elfo":
				K.put(self, K.cyl(0.45, 0.55, 5.6, 10), wm, Vector3(px, py + 2.6, pz))
				K.put(self, K.ball(1, 5, 3), leaf_m, Vector3(px, py + 5.6, pz))
				K.put(self, K.cyl(0.52, 0.52, 0.22, 10), gold_m, Vector3(px, py + 4.7, pz)) # anillos dorados
				K.put(self, K.cyl(0.6, 0.6, 0.22, 10), gold_m, Vector3(px, py + 0.4, pz))
			_:
				K.put(self, K.cyl(0.35, 0.42, 5.6, 7), wm, Vector3(px, py + 2.5, pz))
				for s2 in [-1, 1]:
					var h2 := K.put(self, K.cone(0.13, 1, 5), bone_m, Vector3(px + tx * s2 * 0.3, py + 5.6, pz + tz * s2 * 0.3))
					h2.rotation.z = s2 * 0.5
				K.put(self, K.ball(0.55, 6, 4), fur_m, Vector3(px, py + 5.0, pz)).scale = Vector3(1, 0.6, 1) # piel atada
		var bq := QuadMesh.new()
		bq.size = Vector2(0.9, 2.4)
		K.put(self, bq, ban_m, Vector3(px + sin(ga) * 0.75, py + 3.4, pz + cos(ga) * 0.75), ga, false)
	K.put(self, K.box(6.2, 0.5, 0.6), wm, Vector3(gx, gy + 5.1, gz), ga)
	var acc: StandardMaterial3D = {"elfo": gold_m, "enano": bronze_m, "delfo": silver_m, "orco": band_m}[civ]
	K.put(self, K.box(6.5, 0.18, 0.72), acc, Vector3(gx, gy + 5.42, gz), ga) # remate del dintel
	var door_m: StandardMaterial3D = {"elfo": K.mat(Color("#e6cc92"), 0.85), "orco": dark_w, "delfo": obs_m, "enano": bronze_m}[civ]
	rec.door = K.put(self, K.box(4.8, 3.4, 0.3), door_m, Vector3(gx, gy + 1.7 + 3.6, gz), ga)
	rec.door.scale.y = 0.3
	rec.gy = gy
	# torres con arqueros
	var crystal := K.basic(Color(1.6, 0.6, 3.0).linear_to_srgb())
	for s in [-1, 1]:
		var a: float = ga + s * 0.62
		var tp: Vector2 = at.call(a, R - 2.6)
		var x := tp.x
		var z := tp.y
		var y: float = H.call(x, z)
		var th := 6.0
		match civ:
			"orco":
				for o in [[-0.8, -0.8], [0.8, -0.8], [-0.8, 0.8], [0.8, 0.8]]:
					K.put(self, K.cyl(0.12, 0.15, th + 2.6, 6), dark_w, Vector3(x + o[0], y + (th + 2.6) / 2 - 0.2, z + o[1]))
				K.put(self, K.box(2.6, 0.24, 2.6), dark_w, Vector3(x, y + th, z), a)
				K.put(self, K.cone(2, 1.6, 4), hide_d, Vector3(x, y + th + 3, z), a + PI / 4)
				_flag(x, y + th + 3.5, z, a, ban_m, dark_w, 2.0) # estandarte de guerra
				for r in 4: # cuernos en las esquinas
					var ra := a + PI / 4 + r * PI / 2
					var hn := K.put(self, K.cone(0.1, 0.8, 5), bone_m, Vector3(x + sin(ra) * 1.5, y + th + 2.45, z + cos(ra) * 1.5))
					hn.basis = K.euler_xyz(cos(ra) * 0.7, 0, -sin(ra) * 0.7)
			"elfo":
				K.put(self, K.cyl(0.9, 1.1, th, 10), stone_w, Vector3(x, y + th / 2 - 0.2, z))
				K.put(self, K.cyl(1.6, 1.4, 0.25, 12), stone_w, Vector3(x, y + th, z))
				for j in 4:
					K.put(self, K.cyl(0.07, 0.07, 2.6, 5), gold_m, Vector3(x + sin(j * 1.571 + 0.785) * 1.3, y + th + 1.3, z + cos(j * 1.571 + 0.785) * 1.3))
				K.put(self, K.cone(2, 2.2, 10), jade_m, Vector3(x, y + th + 3.4, z)) # tejado verde jade
				K.put(self, K.cyl(2.06, 2.06, 0.16, 10), gold_m, Vector3(x, y + th + 2.35, z)) # alero dorado
				K.put(self, K.ball(0.2, 8, 5), gold_m, Vector3(x, y + th + 4.55, z))
				K.put(self, K.cone(0.11, 1.1, 6), gold_m, Vector3(x, y + th + 5.15, z)) # aguja
				K.put(self, K.cyl(1.0, 1.0, 0.16, 10), gold_m, Vector3(x, y + 2.2, z))
			"delfo":
				K.put(self, K.cyl(0.8, 1.3, th, 6), obs_m, Vector3(x, y + th / 2 - 0.2, z))
				K.put(self, K.cyl(1.6, 1.6, 0.25, 6), obs_m, Vector3(x, y + th, z))
				for j in 6:
					var ka := j / 6.0 * 6.283
					K.put(self, K.cone(0.12, 1.2, 4), silver_m, Vector3(x + sin(ka) * 1.5, y + th + 0.7, z + cos(ka) * 1.5))
				K.put(self, K.cyl(0.99, 1.0, 0.2, 6), rune_v, Vector3(x, y + 3.8, z), 0.0, false) # anillos de runas
				K.put(self, K.cyl(1.15, 1.16, 0.2, 6), rune_v, Vector3(x, y + 1.8, z), 0.0, false)
				K.put(self, K.octa(0.4), crystal, Vector3(x, y + th + 3.2, z), 0.0, false)
				K.sprite(self, K.glow_material(Color(D.tc), 0.85), Vector3(x, y + th + 3.2, z), 1.6)
			_:
				K.put(self, K.box(2.8, th + 0.2, 2.8), stone_g, Vector3(x, y + th / 2 - 0.1, z))
				for o in [[-1.1, -1.1], [1.1, -1.1], [-1.1, 1.1], [1.1, 1.1]]:
					K.put(self, K.box(0.6, 0.7, 0.6), stone_g, Vector3(x + o[0], y + th + 0.35, z + o[1]))
				K.put(self, K.box(2.9, 0.3, 2.9), bronze_m, Vector3(x, y + th - 0.45, z)) # cinta de bronce
				K.put(self, K.box(0.3, 2.4, 2.84), rune_c, Vector3(x, y + th / 2, z), 0.0, false) # runas
				_flag(x, y + th, z, a, ban_m, bronze_m, 2.6)
	# casas
	for i in 6:
		var a: float = ga + 1.15 + i * (6.283 - 2.3) / 5
		var hp: Vector2 = at.call(a, R * (0.5 + (i % 2) * 0.18))
		var x := hp.x
		var z := hp.y
		var y: float = H.call(x, z)
		if absf(JS.wrap_a(a - (ga + PI))) < 0.5:
			continue
		match civ:
			"orco":
				K.put(self, K.cone(2.3, 3.4, 6), hide_d, Vector3(x, y + 1.5, z), a)
				for s2 in [-1, 1]:
					var t2 := K.put(self, K.cone(0.1, 1, 5), bone_m, Vector3(x + cos(a) * s2 * 0.3, y + 3.3, z - sin(a) * s2 * 0.3))
					t2.rotation.z = s2 * 0.5
				K.put(self, K.cyl(1.8, 1.98, 0.35, 6), band_m, Vector3(x, y + 0.4, z), a) # franja pintada
				K.put(self, K.ball(0.55, 6, 4), fur_m, Vector3(x, y + 2.5, z)).scale = Vector3(0.95, 0.5, 0.95) # collar de piel
			"elfo":
				K.put(self, K.cyl(1.7, 1.9, 2.4, 12), stone_w, Vector3(x, y + 1.1, z))
				var dome := SphereMesh.new()
				dome.radius = 1.95
				dome.height = 1.95
				dome.is_hemisphere = true
				dome.radial_segments = 12
				dome.rings = 3
				K.put(self, dome, jade_m, Vector3(x, y + 2.3, z)) # cúpula verde jade
				K.put(self, K.cyl(1.97, 1.97, 0.14, 12), gold_m, Vector3(x, y + 2.32, z)) # alero dorado
				K.put(self, K.ball(0.18, 8, 5), gold_m, Vector3(x, y + 4.3, z))
				K.put(self, K.cone(0.1, 0.9, 6), gold_m, Vector3(x, y + 4.8, z))
				K.sprite(self, K.glow_material(Color(D.tc), 0.6), Vector3(x - sin(a) * 1.95, y + 1.6, z - cos(a) * 1.95), 0.9)
			"delfo":
				K.put(self, K.cyl(1.6, 1.9, 2.6, 6), obs_m, Vector3(x, y + 1.2, z), a)
				K.put(self, K.cone(2, 3.4, 6), purp_m, Vector3(x, y + 4.1, z), a)
				K.put(self, K.cone(0.1, 1.4, 4), silver_m, Vector3(x, y + 6.3, z)) # aguja de plata
				K.put(self, K.cyl(2.04, 2.04, 0.14, 6), silver_m, Vector3(x, y + 2.42, z), a)
				K.put(self, K.cyl(1.66, 1.69, 0.2, 6), rune_v, Vector3(x, y + 2.0, z), a, false) # runas
				K.sprite(self, K.glow_material(Color(D.tc), 0.7), Vector3(x - sin(a) * 1.95, y + 1.5, z - cos(a) * 1.95), 0.8)
			_:
				K.put(self, K.box(3.4, 2.6, 3.4), stone_g, Vector3(x, y + 1.2, z), a)
				K.put(self, K.cone(2.9, 1.8, 4), slate_m, Vector3(x, y + 3.4, z), a + PI / 4)
				K.put(self, K.box(0.5, 1.4, 0.5), stone_g, Vector3(x + 1, y + 3.6, z + 0.6))
				K.put(self, K.ball(0.22, 6, 4), bronze_m, Vector3(x, y + 4.35, z))
				K.put(self, K.box(3.5, 0.2, 3.5), bronze_m, Vector3(x, y + 2.5, z), a) # cornisa de bronce
				K.put(self, K.box(1.0, 0.22, 0.06), rune_c, Vector3(x - sin(a) * 1.73, y + 2.0, z - cos(a) * 1.73), a, false) # runas sobre la puerta
		var dd: float = {"enano": 1.72, "orco": 1.62}.get(civ, 1.93)
		var dq := QuadMesh.new()
		dq.size = Vector2(1, 1.7)
		K.put(self, dq, dark_m, Vector3(x - sin(a) * dd, y + 0.85, z - cos(a) * dd), a + PI, false)
	# salón del líder
	if true:
		var a := ga + PI
		var hp: Vector2 = at.call(a, R * 0.52)
		var x := hp.x
		var z := hp.y
		var y: float = H.call(x, z)
		var rad := 3.8
		match civ:
			"orco":
				K.put(self, K.cyl(3.6, 3.9, 3.4, 8), dark_w, Vector3(x, y + 1.5, z))
				K.put(self, K.cone(4.8, 3.6, 8), hide_d, Vector3(x, y + 4.9, z))
				K.put(self, K.cyl(4.84, 4.92, 0.4, 8), band_m, Vector3(x, y + 3.2, z)) # alero rojo
				K.put(self, K.ball(0.9, 8, 5), fur_m, Vector3(x, y + 6.2, z)).scale = Vector3(1, 0.5, 1)
				for j in [-1, 1]:
					_flag(x + cos(a) * j * 4.2, y, z - sin(a) * j * 4.2, a, ban_m, dark_w, 6.5)
				for j in 6:
					var ka := j / 6.0 * 6.283
					var h2 := K.put(self, K.cone(0.14, 1.2, 5), bone_m, Vector3(x + sin(ka) * 1.4, y + 6.6, z + cos(ka) * 1.4))
					h2.rotation.z = sin(ka) * 0.4
			"elfo":
				rad = 2.4
				K.put(self, K.cyl(1.7, 2.5, 11, 9), bark_m, Vector3(x, y + 5.2, z))
				K.put(self, K.cyl(2.5, 2.6, 0.3, 9), gold_m, Vector3(x, y + 0.5, z)) # anillos dorados del árbol
				K.put(self, K.cyl(2.2, 2.25, 0.22, 9), gold_m, Vector3(x, y + 3.2, z))
				for q in [[0, 11, 0, 4.5], [2.6, 9.6, 1, 3.2], [-2.4, 9.8, -1.2, 3.4], [0.8, 10, -2.6, 3], [-1, 12.6, 0.6, 3]]:
					K.put(self, K.ball(q[3], 8, 5), leaf_m, Vector3(x + q[0], y + q[1], z + q[2]))
				for j in 5:
					K.sprite(self, K.glow_material(Color(D.tc), 0.6), Vector3(x + sin(j * 1.3) * 3, y + 8.5 + j * 0.5, z + cos(j * 1.3) * 3), 1.2)
			"delfo":
				rad = 2.8
				K.put(self, K.cone(4.8, 8, 4), obs_m, Vector3(x, y + 3.6, z), a + PI / 4)
				K.put(self, K.cyl(3.62, 3.72, 0.25, 4), rune_v, Vector3(x, y + 1.5, z), a + PI / 4, false) # franjas de runas
				K.put(self, K.cyl(2.12, 2.2, 0.22, 4), rune_v, Vector3(x, y + 4.0, z), a + PI / 4, false)
				K.put(self, K.cyl(0.0, 0.62, 0.9, 4), silver_m, Vector3(x, y + 7.2, z), a + PI / 4) # punta de plata
				K.put(self, K.octa(0.7), K.basic(Color(1.8, 0.6, 3.2).linear_to_srgb()), Vector3(x, y + 8.4, z), 0.0, false)
				K.sprite(self, K.glow_material(Color(D.tc), 0.7), Vector3(x, y + 8.4, z), 4)
			_:
				rad = 3.25
				K.put(self, K.box(7.4, 4.6, 6.4), stone_g, Vector3(x, y + 2, z), a)
				K.put(self, K.cone(5.2, 2.6, 4), slate_m, Vector3(x, y + 5.6, z), a + PI / 4)
				K.put(self, K.box(7.6, 0.3, 6.6), bronze_m, Vector3(x, y + 4.35, z), a) # cornisa de bronce
				K.put(self, K.box(5.0, 0.32, 6.46), rune_c, Vector3(x, y + 3.4, z), a, false) # friso de runas
				K.put(self, K.ball(0.35, 8, 5), bronze_m, Vector3(x, y + 7.0, z))
				K.put(self, K.box(0.9, 2.4, 0.9), stone_g, Vector3(x + cos(a) * 2.4, y + 6, z - sin(a) * 2.4))
				K.sprite(self, K.glow_material(Color("#ff8a3a"), 0.6), Vector3(x + cos(a) * 2.4, y + 7.4, z - sin(a) * 2.4), 1.6)
		var dx := x - sin(a) * rad
		var dz := z - cos(a) * rad
		K.put(self, K.box(2, 2.6, 0.12), dark_m, Vector3(dx, y + 1.2, dz), a, false)
		for j in [-1, 1]:
			var bq := QuadMesh.new()
			bq.size = Vector2(0.8, 2.6)
			K.put(self, bq, ban_m, Vector3(dx + cos(a) * j * 1.5, y + 2.1, dz - sin(a) * j * 1.5), a, false)
	# centro: hoguera, fuente lunar, obelisco o brasero de forja
	if true:
		var y: float = H.call(cx, cz)
		var fy := y + 1.0
		match civ:
			"orco":
				for j in 10:
					var a2 := j / 10.0 * 6.283
					var l := K.put(self, K.cyl(0.14, 0.14, 1.6, 6), dark_w, Vector3(cx + sin(a2) * 0.6, y + 0.2, cz + cos(a2) * 0.6))
					l.basis = K.euler_xyz(0, a2, PI / 2 - 0.35)
			"elfo":
				var rim := K.put(self, K.cyl(1.8, 1.9, 0.7, 20), stone_w, Vector3(cx, y + 0.25, cz))
				rim.name = "MoonFountain"
				var pool := K.put(self, K.disc(1.75, 20), K.basic(Color(0.5, 1.6, 1.5).linear_to_srgb()), Vector3(cx, y + 0.62, cz), 0.0, false) # rim is a closed cylinder here: water on top
				pool.rotation.x = -PI / 2
				K.put(self, K.cyl(1.92, 1.92, 0.12, 20), gold_m, Vector3(cx, y + 0.6, cz)) # borde dorado
				fy = y + 0.8
			"delfo":
				K.put(self, K.cyl(0.5, 0.8, 4.5, 4), obs_m, Vector3(cx, y + 2, cz))
				K.put(self, K.cyl(0.71, 0.73, 0.2, 4), rune_v, Vector3(cx, y + 1.0, cz), 0.0, false) # runas
				K.put(self, K.cyl(0.6, 0.62, 0.2, 4), rune_v, Vector3(cx, y + 2.8, cz), 0.0, false)
				fy = y + 4.8
			_:
				K.put(self, K.cyl(1.1, 1.3, 1, 8), stone_g, Vector3(cx, y + 0.4, cz))
				K.put(self, K.cyl(1.22, 1.24, 0.16, 8), rune_c, Vector3(cx, y + 0.45, cz), 0.0, false) # runas
				K.put(self, K.cyl(1.14, 1.14, 0.14, 8), bronze_m, Vector3(cx, y + 0.92, cz))
				K.put(self, K.box(0.8, 0.4, 0.35), met_m, Vector3(cx + 1.8, y + 0.7, cz))
				fy = y + 1.2
		rec.fire_glow = K.sprite(self, K.glow_material(Color(D.fg), 0.9), Vector3(cx, fy, cz), 4)
		rec.fire_pos = Vector3(cx, fy - 0.6, cz)
	rec.torch_mat = K.glow_material(Color(D.tc), 0.85)
	var post_m: StandardMaterial3D = {"elfo": gold_m, "enano": bronze_m, "delfo": silver_m}.get(civ, dark_w)
	for j in 7:
		var a: float = ga + 0.35 + j * (6.283 - 0.7) / 6
		var tp: Vector2 = at.call(a, R - 1.8)
		var y: float = H.call(tp.x, tp.y)
		K.put(self, K.cyl(0.06, 0.08, 2.6, 5), post_m, Vector3(tp.x, y + 1.3, tp.y))
		rec.torches.append(K.sprite(self, rec.torch_mat, Vector3(tp.x, y + 2.75, tp.y), 1.5))
	camps.append(rec)


## A breached segment drops out of the palisade. The ram is a log the army pushes (siege.gd rams()).
func _siege_vis(w) -> void:
	if not w.has_meta("sg") or log_m == null:
		return
	var S: Dictionary = w.get_meta("sg")
	var sig := ""
	var walls: Dictionary = S.walls
	for rec0 in camps:
		var key := str(int(rec0.c.i))
		var wall = walls.get(key, null)
		if wall == null:
			continue
		sig += key + ":"
		for k in wall.br:
			sig += str(int(k)) + ","
		sig += ";"
	if sig != _br_sig:
		_br_sig = sig
		var SG = load("res://scripts/sim/siege.gd")
		for rec2 in camps:
			var angles: Array = rec2.get("stake_a", [])
			var xfs: Array = rec2.stake_xf
			var mm: MultiMesh = rec2.stake_mm
			if mm == null or angles.size() != xfs.size():
				continue
			var wall2 = walls.get(str(int(rec2.c.i)), null)
			var br: Array = wall2.br if wall2 != null else []
			for i in xfs.size():
				var xf: Transform3D = xfs[i]
				if br.has(SG.seg_of(rec2.c, float(angles[i]))):
					xf.basis = Basis.from_scale(Vector3(0.001, 0.001, 0.001))
				mm.set_instance_transform(i, xf)
	var has_ram := not (S.ops as Dictionary).is_empty() or not (S.get("net_rams", []) as Array).is_empty()
	if not has_ram:
		if _ram_root != null:
			_ram_root.queue_free()
			_ram_root = null
		return
	var list: Array = load("res://scripts/sim/siege.gd").rams(w)
	if list.is_empty():
		if _ram_root != null:
			_ram_root.queue_free()
			_ram_root = null
		return
	if _ram_root == null:
		_ram_root = Node3D.new()
		_ram_root.name = "Arietes"
		add_child(_ram_root)
	while _ram_root.get_child_count() < list.size():
		var n := MeshInstance3D.new()
		n.mesh = K.box(1.1, 1.3, 4.6)
		n.material_override = log_m
		_ram_root.add_child(n)
	while _ram_root.get_child_count() > list.size():
		var last := _ram_root.get_child(_ram_root.get_child_count() - 1)
		_ram_root.remove_child(last)
		last.free()
	for i in list.size():
		var ram: Dictionary = list[i]
		var n2 := _ram_root.get_child(i) as MeshInstance3D
		var y := Terrain.ground(float(ram.x), float(ram.z))
		n2.position = Vector3(float(ram.x), y + 0.7, float(ram.z))
		n2.rotation.y = float(ram.hd)
		n2.visible = String(ram.st) != "wreck"
