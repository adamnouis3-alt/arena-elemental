## Visual-effects layer (scene only). Entry point for main.gd:
##   fx = FxRoot.new(); add_child(fx); fx.setup(self)
##   every frame, after world.sim(dt) and BEFORE world.events.clear():  fx.update(world, dt, world.events)
##   shake_a = maxf(shake_a, fx.take_shake())
## What it draws (ports of mundo.html):
##  - particles (emit/burst ~559-572) and the 6 pooled spell lights (flash/hold/release ~573-579);
##  - spell visuals mirrored from Spells.active(w) (fx_spells.gd, SPELL.* ~1317-1425) + explode/strike;
##  - melee slash arcs (slashFx ~1462-1470, mandoble potente shockwave), damage numbers (floater ~1268),
##    death/hit/block bursts, tame, double jump / fly / dash puffs, level-up burst (gainXP ~725),
##    loot pickup sparkle (updateLoot ~1304), enemy orbs (w.orbs, shootOrb ~1473) and goblin arrows
##    (w.arrows, shootArrow ~1057), boss effects (bossFx ~1508-1518: tele rings, boom, howl);
##  - goblin camps (camp_visual.gd), sky extras/water (fx_sky.gd), fireflies (updateWeather ~2272).
## Never draws from w.rnd: every cosmetic random number comes from local RandomNumberGenerators.
## The look (sizes on screen, colours, light intensities) cannot be verified headless.
extends Node3D

const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const Particles := preload("res://scripts/game/fx_particles.gd")
const FxSpells := preload("res://scripts/game/fx_spells.gd")
const FxSky := preload("res://scripts/game/fx_sky.gd")
const CampVisual := preload("res://scripts/game/camp_visual.gd")
const Weather := preload("res://scripts/sim/weather.gd")

## three PointLight intensity → Godot light_energy (not calibrated on screen)
const LIGHT_K := 0.15
## bossFx messages ('¡X despierta!', '¡El Lobo Alfa aúlla…', '¡X derrotado!') are only produced by the
## reference's bossFx; the sim emits the events without the message, so this layer adds it via w.msg.
var boss_msgs := true

var main = null
var parts # fx_particles.gd
var spells # fx_spells.gd
var sky = null # fx_sky.gd
var camp_vis = null # camp_visual.gd
var _camp_world = null
var lights: Array = [] # {l: OmniLight3D, t, dur, int, held}
var trans: Array = [] # transient effects {k, node, t, dur, ...}
var orb_nodes: Array = []
var arrow_nodes: Array = []
var _orb_mats := {}
var _arrow_mesh: ArrayMesh
var _arrow_mat: StandardMaterial3D
var _shake := 0.0
var _last_lvl := -1
var _last_fly := false
var _loot_seen := {} # loot id -> [pos, item]
var _time := 0.0
var rng := RandomNumberGenerator.new()
## Counters for tests (what was spawned from events).
var stats := {"floaters": 0, "slashes": 0, "shockwaves": 0, "levelups": 0, "pickups": 0, "tele": 0,
	"hit_bursts": 0, "fus_bursts": 0, "chains": 0, "aura_emits": 0, "duel": 0}
## Hero visual (hero_visual.gd: .model is hero_model.gd) for the fusion aura; resolved from main.hero
## when null. Tests may set it directly.
var hero_vis = null
## FusAura node (child of the hand weapon/staff in hand) and its element colour (FEL[e].c).
var aura: Node3D = null
var aura_color := Color.WHITE
## melee context of the current event list (set by "slash", see _event_list)
var _melee := false
var _melee_glow := ""
var _fus_p = null
var wild = null # wild_fx.gd: dragon fire, fire patches, carcasses, howls
var _last_pts: Array = []


func _init() -> void:
	rng.seed = 0xf00d
	parts = Particles.new()
	add_child(parts)
	spells = FxSpells.new()
	spells.fxr = self
	add_child(spells)
	for i in 6:
		var l := OmniLight3D.new()
		l.omni_range = 16
		l.light_energy = 0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		lights.append({"l": l, "t": 0.0, "dur": 0.0, "int": 0.0, "held": false})
	_arrow_mesh = K.merge([[K.cyl(0.02, 0.02, 0.85, 5), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)]])
	_arrow_mat = K.mat(Color("#6a4a2a"), 0.8)


## main: the main scene node (may be null in tests). Sky/water hook into main.env / main's water mesh.
func setup(m, use_legacy_sky: bool = true) -> void:
	main = m
	if use_legacy_sky and sky == null:
		sky = FxSky.new()
		add_child(sky)
		sky.setup(m)


func take_shake() -> float:
	var s := _shake
	_shake = 0.0
	return s


func add_shake(a: float) -> void:
	_shake = maxf(_shake, a)


# ---------------- lights ----------------
## function flash(pos,color,int,dur)
func flash(pos: Vector3, c: Color, intensity: float, dur: float) -> void:
	var o = null
	for q in lights:
		if not q.held and q.t >= q.dur:
			o = q
			break
	if o == null:
		for q in lights:
			if not q.held:
				o = q
				break
	if o == null:
		return
	o.l.position = pos
	o.l.light_color = c
	o.int = intensity
	o.dur = dur
	o.t = 0.0
	o.l.light_energy = intensity * LIGHT_K
	o.l.visible = true


func hold(c: Color, intensity: float):
	for q in lights:
		if not q.held and q.t >= q.dur:
			q.held = true
			q.l.light_color = c
			q.l.light_energy = intensity * LIGHT_K
			q.l.visible = true
			return q
	return null


func release(o) -> void:
	if o != null:
		o.held = false
		o.l.light_energy = 0
		o.l.visible = false
		o.t = 0.0
		o.dur = 0.0


func _update_lights(dt: float) -> void:
	for o in lights:
		if not o.held and o.t < o.dur:
			o.t += dt
			o.l.light_energy = o.int * LIGHT_K * maxf(0, 1 - o.t / o.dur)
			o.l.visible = o.t < o.dur


# ---------------- transient effects ----------------
## function shockwave(p,color,r1,dur)
## Anime: anillo del color (aditivo) con un filo blanco fino por fuera; se abre rápido y frena (ease-out).
func shockwave(p: Vector3, c: String, r1: float, dur: float) -> void:
	var m := K.basic(K.hdr(c, 1.25), 1.0, false, true) # con alfa: el color se lee sobre hierba y suelo claro
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var n := K.put(self, K.ring_g(), m, Vector3(p.x, Terrain.ground(p.x, p.z) + 0.08, p.z), 0.0, false)
	if not FxSpells._geo.has("shockW"):
		FxSpells._geo.shockW = K.ring(0.985, 1.012, 64, 1, 0.0, TAU, Callable(), true)
	var wm := K.basic(Color(2.2, 2.2, 2.2), 1.0, true, true)
	K.put(n, FxSpells._geo.shockW, wm, Vector3(0, 0.01, 0), 0.0, false)
	trans.append({"k": "shock", "node": n, "t": 0.0, "dur": dur, "r1": r1, "wm": wm})
	stats.shockwaves += 1


## Destello en forma de estrella (impactos): crece deprisa, gira un poco y se apaga. shape 0/1/2 como K.flare.
func star_flash(p: Vector3, c: Color, s: float, dur: float = 0.22, shape: float = 1.0) -> void:
	var n := K.flare(self, c, p, s * 0.4, 1.0, shape)
	trans.append({"k": "star", "node": n, "t": 0.0, "dur": dur, "s": s, "spin": rng.randf() * TAU})


func _floater(p: Vector3, n, e: String) -> void:
	# Opciones → «Mostrar nombres, diálogos y textos de combate»: apagada, ni cifras ni palabras de combate (daño, curación,
	# Crítico, Bloqueo, Esquiva, Inmune, estados, botín, doma...). Quedan el destello, el sonido, las partículas y las barras.
	# «!» y «?» son los marcadores de alerta de npc_ai: se quedan.
	if not load("res://scripts/game/settings.gd").show_texts and not (n is String and (n == "!" or n == "?")):
		stats.floaters += 1 # se cuenta el aviso aunque no se dibuje
		return
	var lb := Label3D.new()
	lb.text = str(int(n)) if (n is float or n is int) else str(n)
	var els: Dictionary = Ref.t("EL")
	var Magic = load("res://scripts/data/magic_data.gd") # los 8 elementos de la magia nueva y los antiguos
	lb.modulate = Color(Magic.color(e)) if (els.has(e) or Magic.EL.has(e)) else Color.WHITE
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.fixed_size = true
	# anime: cifras gruesas con borde oscuro del mismo tono, más grandes cuanto más daño; saltan al salir
	var big := (n is float or n is int) and float(n) >= 40
	lb.pixel_size = 0.0013 if big else 0.0011
	lb.font = _floater_font()
	lb.font_size = 44
	lb.outline_size = 16
	var mc: Color = lb.modulate
	lb.outline_modulate = Color.from_hsv(mc.h, minf(1.0, mc.s * 1.2 + 0.2), 0.16, 0.95) if mc.s > 0.1 else Color(0.08, 0.06, 0.12, 0.95)
	lb.no_depth_test = true
	lb.render_priority = 10
	lb.outline_render_priority = 9
	lb.position = p + Vector3((rng.randf() - 0.5) * 0.8, 1.2, (rng.randf() - 0.5) * 0.8)
	lb.scale = Vector3.ONE * 1.8
	add_child(lb)
	trans.append({"k": "floater", "node": lb, "t": 0.0, "dur": 1.0, "vx": (rng.randf() - 0.5) * 0.8})
	stats.floaters += 1


static var _ffont: Font = null


## Letra de los números de daño: negrita del sistema (si no hay, la de Godot).
static func _floater_font() -> Font:
	if _ffont == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Arial Black", "Segoe UI Black", "Impact", "Verdana", "DejaVu Sans"])
		sf.font_weight = 900
		_ffont = sf
	return _ffont


## function slashFx(o,f,T,big,sd,glow)
func _slash(o: Vector3, f: float, T: String, big: bool, sd: float, glow: String) -> void:
	var col := K.hdr(glow if glow != "" else ("#ffe6c8" if T == "mandoble" else ("#d8fff0" if T == "elfica" else "#e8f4ff")), 2.6 if glow != "" else 1.7)
	var thrust := T == "lanza" or (T == "elfica" and big) # espadas élficas (elf_gear.gd): la potente es una estocada
	var W: Dictionary = Ref.wpn(T) if Ref.t("WPN").has(T) else {}
	var R: float = float(W.get("reach", 2.6)) if W.get("reach", 0) else 2.6
	var full := big and (T == "espada" or T == "hacha" or T == "mandoble")
	var ln := TAU if full else (0.35 if thrust else (0.9 if T == "daga" or T == "puno" else 2.2))
	var key := "slash%.2f" % ln
	var geo: ArrayMesh = FxSpells._geo.get(key)
	if geo == null:
		var kf := func(x: float, y: float) -> float:
			var u := clampf((atan2(y, x) + ln / 2) / ln, 0, 1)
			var v := clampf((sqrt(x * x + y * y) - 0.74) / 0.26, 0, 1)
			return pow(sin(u * PI), 0.8) * (0.08 + 0.92 * v * v) * (1.0 if ln > 6 else 0.35 + 0.65 * u)
		geo = K.ring(0.74, 1.0, 48, 3, -ln / 2, ln, kf)
		FxSpells._geo[key] = geo
	var m := K.basic(col, 0.9, true, true)
	m.vertex_color_use_as_albedo = true
	var g := Node3D.new()
	g.position = Vector3(o.x, o.y + 1.05, o.z)
	g.rotation.y = f
	add_child(g)
	var g2 := Node3D.new()
	g.add_child(g2)
	var mi := MeshInstance3D.new()
	mi.mesh = geo
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g2.add_child(mi)
	var r := R + 1 if thrust else R * 0.95
	var scl := Vector3.ONE * (r * 0.8)
	var rot := Vector3.ZERO
	if thrust:
		rot = Vector3(PI / 2, 0, PI / 2)
		scl = Vector3(r * 1.4, r * 0.25, 1)
	elif (T == "espada" or T == "mandoble") and not full:
		rot = Vector3(0, PI / 2, PI / 2 + 0.75)
		g2.rotation.z = sd * 0.55
		g.position.y += 0.15
	else:
		rot = Vector3(PI / 2, 0, PI / 2)
		if T == "katana":
			g2.rotation.z = sd * 0.2
		elif T == "elfica": # arcos fluidos en diagonal
			g2.rotation.z = sd * 0.38
	mi.basis = K.euler_xyz(rot.x, rot.y, rot.z) * Basis.from_scale(scl)
	# anime: filo blanco nítido en el borde exterior del arco
	var ekey := "slashE%.2f" % ln
	if not FxSpells._geo.has(ekey):
		var ef := func(x: float, y: float) -> float:
			var u := clampf((atan2(y, x) + ln / 2) / ln, 0, 1)
			return pow(sin(u * PI), 1.5) * (1.0 if ln > 6 else 0.2 + 0.8 * u)
		FxSpells._geo[ekey] = K.ring(0.95, 1.0, 48, 1, -ln / 2, ln, ef)
	var em := K.basic(Color(2.0, 2.0, 2.0), 0.9, true, true)
	em.vertex_color_use_as_albedo = true
	var edge := MeshInstance3D.new()
	edge.mesh = FxSpells._geo[ekey]
	edge.material_override = em
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(edge)
	for i in (14 if glow != "" else 6):
		var a: float = f + (parts.r() - 0.5) * ln
		var rr: float = r * (0.6 + parts.r() * 0.4)
		parts.emit(Vector3(o.x + sin(a) * rr, g.position.y + (parts.r() - 0.5) * 0.6, o.z + cos(a) * rr), Vector3(sin(a) * 2, parts.r(), cos(a) * 2), 0.35, col * 0.4, 0.18, 0)
	trans.append({"k": "slash", "node": g, "mi": mi, "mat": m, "em": em, "t": 0.0, "dur": 0.32 if full else 0.2, "full": full})
	stats.slashes += 1
	if T == "mandoble" and big:
		var c := o + Vector3(sin(f), 0, cos(f)) * 1.8
		shockwave(c, glow if glow != "" else "#e8e0d0", 5, 0.5)
		parts.burst(Vector3(c.x, Terrain.ground(c.x, c.z) + 0.3, c.z), Color("#9a938a"), 40, 7, 0.45, 0.7, -12)
		add_shake(0.45)
		flash(c, Color(glow if glow != "" else "#ffe0b0"), 14, 0.3)


## bossFx tele: pulsing ring + growing fill disc for m.d seconds
func _tele(x: float, z: float, r: float, d: float, c: String) -> void:
	var y := maxf(Terrain.ground(x, z), 0) + 0.1
	var rm := K.basic(K.hdr(c, 2.2), 1.0, false, true)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var ring := K.put(self, K.ring_g(), rm, Vector3(x, y, z), 0.0, false)
	ring.scale = Vector3.ONE * r
	var fill := K.put(self, K.flat_disc(), K.basic(Color(c), 0.18, false, true), Vector3(x, y - 0.02, z), 0.0, false)
	fill.scale = Vector3.ONE * 0.001
	trans.append({"k": "tele", "node": ring, "fill": fill, "t": 0.0, "dur": d, "r": r})
	stats.tele += 1


func _update_trans(dt: float) -> void:
	var i := trans.size() - 1
	while i >= 0:
		var e: Dictionary = trans[i]
		e.t += dt
		var t: float = e.t
		var dur: float = e.dur
		var k := t / dur
		var keep := t < dur
		match e.k:
			"shock":
				var ke := 1.0 - pow(1.0 - minf(k, 1.0), 3.0)
				e.node.scale = Vector3.ONE * (0.5 + float(e.r1) * ke)
				e.node.material_override.albedo_color.a = maxf(0, 1 - k) * maxf(0, 1 - k)
				e.wm.albedo_color.a = maxf(0, 1 - k * 1.3)
			"floater":
				# salta grande y se asienta (0,15 s), sube frenando y se desvanece al final
				var pk := clampf(t / 0.15, 0, 1)
				e.node.scale = Vector3.ONE * lerpf(1.8, 1.0, 1.0 - pow(1.0 - pk, 2.0))
				e.node.position.y += dt * (2.4 * maxf(0.2, 1.0 - t))
				e.node.position.x += dt * float(e.get("vx", 0.0))
				var al := clampf((1.0 - t) / 0.35, 0, 1)
				e.node.modulate.a = al
				e.node.outline_modulate.a = al * 0.95
				keep = t <= 1
			"star":
				var ks := 1.0 - pow(1.0 - minf(k, 1.0), 2.0)
				e.node.scale = Vector3.ONE * float(e.s) * (0.4 + 0.6 * ks)
				var smt := e.node.material_override as ShaderMaterial
				smt.set_shader_parameter("alpha", maxf(0, 1 - k * k))
				smt.set_shader_parameter("spin", float(e.spin) + k * 0.6)
			"slash":
				e.mat.albedo_color.a = maxf(0, 0.85 * (1 - k))
				e.em.albedo_color.a = maxf(0, 0.9 * (1 - k * 1.2))
				e.mi.basis = e.mi.basis * Basis.from_scale(Vector3.ONE * (1 + dt * 1.2))
				if e.full:
					e.node.rotation.y -= dt * 14
			"chain":
				pass
			"tele":
				var kk := minf(1, t / dur)
				e.fill.scale = Vector3.ONE * maxf(0.001, float(e.r) * kk)
				e.node.material_override.albedo_color.a = 0.5 + 0.5 * absf(sin(t * 14))
		if not keep:
			if e.has("fill"):
				e.fill.free()
			e.node.free()
			trans.remove_at(i)
		i -= 1


func count_trans(kind: String) -> int:
	var n := 0
	for e in trans:
		if e.k == kind:
			n += 1
	return n


# ---------------- events ----------------
## burst parameters per colour, from the reference's call sites: [mul, n, sp, size, life, grav]
const BURSTS := {
	"#c8302a": [1.0, 20, 3.0, 0.25, 0.4, -8.0], # trampa de pinchos
	"#c8a878": [1.0, 10, 3.0, 0.2, 0.3, 0.0], # flecha goblin
	"#6a5a48": [1.0, 40, 4.0, 0.4, 0.8, -6.0], # túnel
	"#ffe14a": [2.0, 14, 3.0, 0.25, 0.3, 0.0], # rayo (lanzamiento)
	"#7aff7a": [2.0, 24, 3.0, 0.35, 0.6, 2.0], # chamán goblin
	"#8a6038": [1.0, 14, 4.0, 0.25, 0.5, -10.0], # talar
	"#9a968e": [1.0, 14, 4.0, 0.25, 0.5, -10.0], # picar
	"#ffd84a": [2.0, 50, 4.0, 0.35, 0.8, 2.0], # cofre
	"#c8a8ff": [2.0, 40, 4.0, 0.35, 0.7, 2.0],
	"#5aa0ff": [1.0, 30, 3.0, 0.3, 0.7, 2.0],
	"#7fd0ff": [1.0, 12, 3.0, 0.25, 0.5, -8.0],
	"#9ad8ff": [2.0, 60, 4.0, 0.4, 0.9, 2.0],
	"#cfefff": [2.0, 60, 4.0, 0.4, 0.9, 2.0],
	"#ff2a5a": [1.0, 40, 3.0, 0.35, 0.8, 2.0],
	"#ff5a6a": [1.0, 30, 3.0, 0.3, 0.7, 2.0],
}
const FLASHES := {"#3a9bff": [14.0, 0.4], "#d6efe9": [10.0, 0.3], "#8ee8ff": [12.0, 0.3]}


func _event(w, ev: Dictionary) -> void:
	match ev.k:
		"explode":
			var p: Vector3 = ev.p
			var r: float = ev.r
			var c: String = load("res://scripts/data/magic_data.gd").color(String(ev.e))
			var e := String(ev.e)
			var esh: int = FxSpells.el_shape(e)
			parts.burst(p, K.hdr(c, 2.2), 70, r * 3.2, 0.55, 0.7, -6.0 if e == "tierra" else 0.0, esh if esh != 1 else -1)
			parts.burst(p, K.hdr(c, 1.8), 20, r * 2.4, 0.4, 0.6, 0.0, 1)
			parts.burst(p, Color(1.6, 1.6, 1.6), 20, r * 4, 0.22, 0.35, 0.0, 4) # chispas alargadas
			if e == "fuego" or e == "tierra" or e == "oscuridad": # humo estilizado que sube
				parts.burst(p, K.hdr(c, 0.45) if e != "tierra" else Color("#8a7a62") * 0.8, 10, r * 0.8, 0.9, 0.9, 2.0, 5)
			flash(p, Color(c), 22, 0.45)
			shockwave(p, c, r * 1.6, 0.45)
			star_flash(p, K.hdr(c, 1.6), clampf(r * 2.6, 3.0, 16.0), 0.3, 2.0 if r > 3 else 1.0)
			star_flash(p, K.hdr(c, 1.2), clampf(r * 1.6, 2.5, 10.0), 0.4, 0.0)
			add_shake(0.35)
		"strike":
			var s: Vector3 = ev.p
			flash(s + Vector3(0, 3, 0), Color("#fff4c0"), 40, 0.4)
			parts.burst(s, K.hdr("#d8ecff", 2.5), 50, 14, 0.3, 0.45, -6, 4)
			parts.burst(s, K.hdr("#7ab4ff", 2.2), 20, 10, 0.35, 0.4, 0, 1)
			shockwave(s, "#7ab4ff", 6, 0.4)
			star_flash(s + Vector3(0, 0.5, 0), K.hdr("#7ab4ff", 1.6), 8.0, 0.25, 1.0)
			add_shake(0.5)
		"flash":
			var fp: Array = FLASHES.get(String(ev.c).to_lower(), [18.0, 0.5])
			flash(ev.p, Color(ev.c), fp[0], fp[1])
		"burst":
			var c := String(ev.c).to_lower()
			var b: Array = BURSTS.get(c, [1.0, 20, 4.0, 0.3, 0.4, 0.0])
			parts.burst(ev.p, K.hdr(c, b[0]), b[1], b[2], b[3], b[4], b[5])
		"floater":
			_floater(ev.p, ev.n, String(ev.get("e", "")))
		"fus_burst":
			# fusProc: burst(v,C(F.c).multiplyScalar(2.2),12,3.5,.28,.4)
			parts.burst(ev.p, K.hdr(ev.c, 2.2), 12, 3.5, 0.28, 0.4)
			stats.fus_bursts += 1
		"chain":
			_chain(ev.a, ev.b, String(ev.c))
		"blade_contact":
			parts.burst(ev.p, K.hdr("#ffe1a3", 1.7), 12, 4, .18, .24, 0.0, 4)
		"block":
			parts.burst(ev.p, K.hdr("#ffe8a0", 2), 14, 6, 0.2, 0.3, 0.0, 4)
			star_flash(ev.p, K.hdr("#ffe8a0", 1.4), 1.6, 0.16)
		# ---- magia: destello al lanzar, escudo que se levanta y que recibe golpes ----
		"cast":
			var mc: String = load("res://scripts/data/magic_data.gd").color(String(ev.e))
			star_flash(ev.o, K.hdr(mc, 1.6), 1.4 + 0.6 * int(ev.get("tier", 0)), 0.18, 1.0)
		"shield":
			spells.shield_pop()
			var sp: Vector3 = w.P.pos + Vector3(0, 1.0, 0)
			var shc: String = load("res://scripts/data/magic_data.gd").color(String(ev.e))
			star_flash(sp, K.hdr(shc, 1.4), 4.5, 0.3, 2.0)
			shockwave(w.P.pos, shc, 3.5, 0.45)
		"shield_hit":
			spells.shield_hit()
		# ---- duel.gd (Oathless-style guard/kick; not in the reference) ----
		"parry":
			if bool(ev.get("perfect", false)):
				star_flash(ev.p, K.hdr("#8ee8ff", 1.6), 3.2, 0.25, 2.0)
				parts.burst(ev.p, K.hdr("#fff6c8", 3.0), 34, 7, 0.22, 0.35)
				parts.burst(ev.p, K.hdr("#8ee8ff", 2.2), 12, 3, 0.3, 0.45)
				flash(ev.p, Color("#fff0c0"), 18, 0.25)
				add_shake(0.18)
			else:
				parts.burst(ev.p, K.hdr("#ffd88a", 2.2), 18, 5, 0.2, 0.3)
				flash(ev.p, Color("#ffd88a"), 8, 0.18)
			stats.duel += 1
		"gbreak":
			parts.burst(ev.p, K.hdr("#ff8a3a", 2.4), 30, 6, 0.25, 0.45, -8)
			parts.burst(ev.p, Color("#9a938a"), 10, 3, 0.3, 0.5, -10)
			add_shake(0.35)
			stats.duel += 1
		"kick":
			if bool(ev.get("hit", false)):
				parts.burst(ev.p, Color("#b8a888"), 18, 4, 0.35, 0.45, -8)
				parts.burst(ev.p, K.hdr("#ffffff", 1.6), 8, 5, 0.18, 0.2)
				add_shake(0.2)
			else:
				parts.burst(ev.p, Color("#b8a888"), 6, 2, 0.3, 0.35, -6)
			stats.duel += 1
		"stun":
			parts.burst(ev.p, K.hdr("#ffe14a", 2.2), 24, 3, 0.25, 0.7, 2)
			shockwave(ev.p, "#ffe14a", 2.2, 0.4)
			stats.duel += 1
		"feint": # Q feint (melee.gd): the drawn-back swing pulled in, a faint grey whisk at the chest
			parts.burst(ev.p + Vector3(0, 1.3, 0), K.hdr("#d8d4cc", 1.2), 10, 2.2, 0.15, 0.25)
			stats.duel += 1
		"wind":
			# a melee creature winds up (duel.gd telegraph): red ring under it until the blow + a glint
			_tele(ev.x, ev.z, ev.r, ev.d, "#ff4a3a")
			parts.burst(ev.p, K.hdr("#ff6a4a", 2.4), 6, 1.2, 0.25, 0.3)
			stats.duel += 1
		"die":
			# the body falls and stays (main.gd _sync_corpses): only a little dust where it drops, no flash
			parts.burst(ev.p - Vector3(0, 0.6, 0), Color("#9a938a"), 16, 2.5, 0.35, 0.6, -6)
		"slash":
			_slash(ev.p, ev.f, String(ev.w), bool(ev.big), float(ev.get("sd", 1)), String(ev.get("glow", "")))
		"tame":
			parts.burst(ev.p, K.hdr("#ff8ab0", 1.6), 40, 3, 0.35, 0.9, 2)
		"doublejump":
			var p: Vector3 = ev.p
			parts.burst(p + Vector3(0, 0.2, 0), K.hdr("#d6efe9", 0.7), 18, 3, 0.3, 0.4)
			shockwave(p, "#d6efe9", 1.5, 0.3)
			if String(ev.get("trick", "")) == "estela": # impulso aéreo con estela de energía
				parts.burst(p + Vector3(0, 0.8, 0), K.hdr("#9fe6ff", 1.6), 26, 4, 0.35, 0.5, 0, 1)
		"vault", "climb", "leap", "droll": # free-run (freerun.gd): a puff of dust where the move starts / lands
			var p: Vector3 = ev.p
			parts.burst(p + Vector3(0, 0.15, 0), K.hdr("#b9ae9a", 0.5), 12 if ev.k == "climb" else 16, 2.2, 0.28, 0.4)
		"dash": # dash (player_sim.gd): sobrio. El jugador local saca polvo u hojas del suelo en dash_fx.gd; aquí solo
			# un soplo de aire tenue hacia atrás (y, para los compañeros del cooperativo, algo de polvo apagado)
			var p: Vector3 = ev.p
			var dd: Vector3 = ev.get("d", Vector3.ZERO)
			var air := bool(ev.get("air", false))
			if dd != Vector3.ZERO:
				for i in 4:
					var v := -dd * rng.randf_range(2.5, 4.5) + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.0, 0.6), rng.randf_range(-0.6, 0.6))
					parts.emit(p + Vector3(0, rng.randf_range(0.4, 1.3), 0), v, rng.randf_range(0.16, 0.24), Color(0.16, 0.17, 0.18), 0.22, 0.0, 4)
			if ev.get("_net", false) and not air:
				parts.burst(p + Vector3(0, 0.15, 0), Color(0.13, 0.12, 0.1), 6, 1.6, 0.45, 0.45, -0.5, 5)
			add_shake(0.025)
		"dashstop": # el dash choca con una criatura: chispazo corto
			parts.burst(ev.p, K.hdr("#ffffff", 1.2), 12, 4, 0.25, 0.25)
			add_shake(0.15)
		"tele":
			_tele(ev.x, ev.z, ev.r, ev.d, ev.c)
		"boom":
			var x: float = ev.x
			var z: float = ev.z
			var p := Vector3(x, maxf(Terrain.ground(x, z), 0) + 0.6, z)
			var r: float = ev.r
			parts.burst(p, K.hdr(ev.c, 2.2), 120, r * 2.4, 0.6, 0.9, -6)
			parts.burst(p, Color("#6a5a50"), 50, r * 1.6, 0.5, 1, -14)
			shockwave(p, ev.c, r * 1.5, 0.5)
			flash(p, Color(ev.c), 30, 0.6)
			if JS.hypot(w.P.pos.x - x, w.P.pos.z - z) < 90:
				add_shake(0.8)
		"horn":
			# war horn (npc_ai.gd): three slow amber rings from the horn-bearer + a brass glint at its head
			var hp_: Vector3 = ev.get("p", Vector3(float(ev.x), 0, float(ev.z)))
			var gy: float = w.ground_at(float(ev.x), float(ev.z), hp_.y) if w != null else hp_.y - 2.0
			for i in 3:
				shockwave(Vector3(float(ev.x), gy + 0.2 + i * 0.6, float(ev.z)), "#ffb34a", 10.0 + i * 8.0, 0.9 + i * 0.35)
			parts.burst(hp_, K.hdr("#ffcf6a", 2.0), 14, 2.0, 0.3, 0.6, 1)
			flash(hp_, Color("#ffb34a"), 8, 0.4)
			stats.duel += 1
		"sever":
			# cut limb (dismember.gd): a spray of blood (dark ichor for the spectral knight)
			var bc := Color(String(ev.get("c", "#8a0a0a")))
			parts.burst(ev.p, bc, 34, 4.5, 0.18, 0.9, -12)
			parts.burst(ev.p, bc.darkened(0.3), 16, 2.0, 0.28, 0.5, -16)
			if bool(ev.get("ichor", false)):
				parts.burst(ev.p, K.hdr("#5a7aff", 1.4), 10, 1.5, 0.2, 0.6, 2)
			stats.duel += 1
		"howl":
			shockwave(Vector3(ev.x, 0, ev.z), "#8ee8ff", 14, 0.8)
			if boss_msgs and JS.hypot(w.P.pos.x - float(ev.x), w.P.pos.z - float(ev.z)) < 90:
				w.msg("¡El Lobo Alfa aúlla y llama a la manada!")
		"roar":
			if boss_msgs and JS.hypot(w.P.pos.x - float(ev.x), w.P.pos.z - float(ev.z)) < 90:
				w.msg("¡%s despierta!" % ev.n)
		"win":
			if boss_msgs:
				w.msg("¡%s derrotado!" % ev.n)


## Events in order. A "slash" (meleeHit's slashFx) opens a melee context: each following "floater" that is
## a weapon hit gets meleeHit's per-target burst(v,C(W.glow||'#ffffff').multiplyScalar(1.5),10,4,.25,.3)
## (mundo.html ~1459). Floaters that fusProc adds (same position as its "fus_burst", or a rayo chain target
## followed by a "chain" event) do not. The context ends at the first event kind meleeHit cannot emit.
const MELEE_KINDS := ["floater", "block", "die", "win", "fus_burst", "chain"]


func _event_list(w, events: Array) -> void:
	_melee = false
	_fus_p = null
	for i in events.size():
		var ev: Dictionary = events[i]
		var k: String = ev.k
		if k == "slash":
			_melee = true
			_melee_glow = String(ev.get("glow", ""))
			_fus_p = null
		elif not MELEE_KINDS.has(k):
			_melee = false
		elif k == "fus_burst":
			_fus_p = ev.p
		elif k == "floater" and _melee and _is_weapon_hit(events, i):
			_fus_p = null
			parts.burst(ev.p, K.hdr(_melee_glow if _melee_glow != "" else "#ffffff", 1.5), 10, 6, 0.22, 0.3, 0.0, 4)
			star_flash(ev.p, K.hdr(_melee_glow if _melee_glow != "" else "#fff4d8", 1.4), 2.0, 0.16, 1.0)
			stats.hit_bursts += 1
		_event(w, ev)


func _is_weapon_hit(events: Array, i: int) -> bool:
	var p: Vector3 = events[i].p
	if _fus_p != null and (_fus_p as Vector3).is_equal_approx(p):
		return false
	var j := i + 1
	while j < events.size() and (events[j].k == "die" or events[j].k == "win" or events[j].k == "block"):
		j += 1
	if j < events.size() and events[j].k == "chain" and (events[j].b as Vector3).is_equal_approx(p):
		return false
	return true


## chainFx(a,b,col): boltMesh(boltPts(a,b,8,1.4),.05), colour C(col)*2.5, lives .18 s
func _chain(a: Vector3, b: Vector3, c: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_last_pts = spells.bolt_pts(a, b, 8, 1.4)
	FxSpells.bolt_mesh(st, _last_pts, 0.05)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = K.basic(K.hdr(c, 2.5), 1.0, false, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# anime: núcleo blanco fino dentro del rayo de color
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	FxSpells.bolt_mesh(st2, _last_pts, 0.022)
	var core := MeshInstance3D.new()
	core.mesh = st2.commit()
	core.material_override = K.basic(Color(4, 4, 4), 1.0, false, true)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(core)
	add_child(mi)
	trans.append({"k": "chain", "node": mi, "t": 0.0, "dur": 0.18})
	stats.chains += 1


## fusAura(dt) (mundo.html 1052-1053): while the weapon/staff in hand has a fusion and is visible, emit
## at its world position with probability dt*26: jitter ±.175 x/z, +0..0.7 y, vel (0,.8,0), life .45,
## C(FEL[e].c)*2, size .2. The FusAura node (child of the hand mesh) marks the emitter and its colour;
## it has no geometry of its own (the reference's aura is only these particles).
func _fus_aura(w, dt: float) -> void:
	var hv = hero_vis
	if hv == null and main != null and "hero" in main:
		hv = main.hero
	var P = w.P
	var model = hv.model if hv != null and "model" in hv else null
	var hand_n: Node3D = null
	var fu = null
	if model != null and P.dead <= 0:
		var staff: bool = P.hand == "baculo"
		var id = P.eq.baculo if staff else P.eq.arma
		fu = P.fus.get(id) if id != null and id != "" else null
		hand_n = model.s_hand if staff else model.w_hand
	var fel: Dictionary = Ref.t("FEL")
	if fu == null or hand_n == null or not fel.has(fu.e):
		if aura != null and is_instance_valid(aura):
			aura.visible = false
		return
	if aura == null or not is_instance_valid(aura):
		aura = Node3D.new()
		aura.name = "FusAura"
	if aura.get_parent() != hand_n:
		if aura.get_parent() != null:
			aura.get_parent().remove_child(aura)
		hand_n.add_child(aura)
	aura_color = Color(fel[fu.e].c)
	aura.set_meta("e", fu.e)
	aura.visible = hand_n.visible # if(!h||!h.visible)return
	if not aura.visible:
		return
	if false and parts.r() < dt * 26: # (petición del usuario) sin chispas de la fusión en la mano
		var hp: Vector3 = hand_n.global_position if hand_n.is_inside_tree() else P.pos + Vector3(0, 1, 0)
		parts.emit(Vector3(hp.x + (parts.r() - 0.5) * 0.35, hp.y + parts.r() * 0.7, hp.z + (parts.r() - 0.5) * 0.35), Vector3(0, 0.8, 0), 0.45, K.hdr(fel[fu.e].c, 2), 0.2, 0)
		stats.aura_emits += 1


# ---------------- per-frame ----------------
func update(w, dt: float, events: Array) -> void:
	_time += dt
	if camp_vis == null or not is_same(_camp_world, w):
		if w.generated and not w.camps.is_empty():
			build_camps(w)
	_event_list(w, events)
	_wild_fx(w, dt, events)
	load("res://scripts/game/shadow_rider_visual.gd").fx_update(self, w, dt, events) # jinetes de la sombra: miedo, golpe, manchas
	spells.sync(w, dt)
	_fus_aura(w, dt)
	_sync_orbs(w)
	_sync_arrows(w)
	_state_fx(w)
	_statuses(w, dt)
	var cp: Vector3 = w.P.pos
	if main != null and "cam" in main and main.cam != null and main.cam.is_inside_tree():
		cp = main.cam.global_position
	if camp_vis != null:
		camp_vis.update(w, dt, w.T, cp)
	if sky != null and is_inside_tree():
		sky.update(w, dt, cp)
	if main != null and "props" in main and main.props != null and main.props.has_method("animate"):
		main.props.animate(w, dt, _time)
	_update_trans(dt)
	_update_lights(dt)
	parts.step(dt)


## Fauna y fuego del dragón (wild_fx.gd; no está en la referencia).
func _wild_fx(w, dt: float, events: Array) -> void:
	if wild == null:
		wild = load("res://scripts/game/wild_fx.gd").new()
		wild.name = "WildFx"
		wild.fxr = self
		add_child(wild)
	wild.main = main
	wild.update(w, dt, events)


func build_camps(w) -> void:
	if camp_vis != null:
		camp_vis.free()
	camp_vis = CampVisual.new()
	camp_vis.particles = parts
	add_child(camp_vis)
	camp_vis.build(w)
	_camp_world = w


func _orb_mat(c: String) -> StandardMaterial3D:
	if not _orb_mats.has(c):
		_orb_mats[c] = K.basic(K.hdr(c, 2.2))
	return _orb_mats[c]


## shootOrb visuals: sphere .22 (x1.8 when dmg>10) + a trail particle per frame.
func _sync_orbs(w) -> void:
	var L: Array = w.orbs
	while orb_nodes.size() < L.size():
		var m := MeshInstance3D.new()
		m.mesh = K.ball(0.22, 10, 8)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		orb_nodes.append(m)
	for i in orb_nodes.size():
		var m: MeshInstance3D = orb_nodes[i]
		if i >= L.size():
			m.visible = false
			continue
		var ob: Dictionary = L[i]
		var big: bool = float(ob.dmg) > 10
		m.visible = true
		m.position = ob.pos
		m.scale = Vector3.ONE * (1.8 if big else 1.0)
		m.material_override = _orb_mat(String(ob.c))
		parts.emit(ob.pos, Vector3(parts.r() - 0.5, parts.r() - 0.5, parts.r() - 0.5), 0.4, K.hdr(ob.c, 0.8), 0.5 if big else 0.3, 0)


## shootArrow visuals: thin cylinder looking along its velocity.
func _sync_arrows(w) -> void:
	var L: Array = w.arrows if "arrows" in w else []
	while arrow_nodes.size() < L.size():
		var m := MeshInstance3D.new()
		m.mesh = _arrow_mesh
		m.material_override = _arrow_mat
		add_child(m)
		arrow_nodes.append(m)
	for i in arrow_nodes.size():
		var m: MeshInstance3D = arrow_nodes[i]
		if i >= L.size():
			m.visible = false
			continue
		var ar: Dictionary = L[i]
		var v: Vector3 = ar.vel
		m.visible = true
		m.position = ar.pos
		if v.length() > 1e-4:
			var vd := v.normalized()
			m.basis = Basis.looking_at(vd, Vector3.UP if absf(vd.y) < 0.99 else Vector3.RIGHT, true)


## Effects the sim does not announce as events: level-up (gainXP), fly start (setFly), loot pickup.
func _state_fx(w) -> void:
	var P = w.P
	var lvl: int = int(P.lvl)
	if _last_lvl >= 0 and lvl > _last_lvl:
		var p: Vector3 = P.pos + Vector3(0, 1, 0)
		parts.burst(p, K.hdr("#ffe08a", 2), 60, 6, 0.4, 0.9, 2)
		shockwave(P.pos, "#ffe08a", 5, 0.6)
		flash(p, Color("#ffe08a"), 18, 0.6)
		stats.levelups += 1
	_last_lvl = lvl
	var fl: bool = bool(P.fly)
	if fl and not _last_fly:
		parts.burst(P.pos + Vector3(0, 0.5, 0), K.hdr("#d6efe9", 0.8), 40, 6, 0.35, 0.6)
		shockwave(P.pos, "#d6efe9", 3, 0.4)
	_last_fly = fl
	var now := {}
	for l in w.loot:
		now[l.id] = true
		_loot_seen[l.id] = [Vector3(l.x, l.y, l.z), l.item]
	for id in _loot_seen.keys():
		if now.has(id):
			continue
		var rec: Array = _loot_seen[id]
		_loot_seen.erase(id)
		var lp: Vector3 = rec[0]
		# picked up (the player is next to it) vs expired
		if P.dead <= 0 and JS.hypot(P.pos.x - lp.x, P.pos.z - lp.z) < 2.5:
			var items: Dictionary = Ref.t("ITEMS")
			var c := Color(items[rec[1]].c) if items.has(rec[1]) else Color.WHITE
			stats.pickups += 1 # (petición del usuario) sin chispas de colores al recoger


## Status/ambient particles: poison on creatures (~1050) and night fireflies (updateWeather ~2272).
func _statuses(w, dt: float) -> void:
	for o in w.ents:
		if float(o.get("poi", 0)) > 0 and not o.gone and rng.randf() < dt * 10:
			var c: Vector3 = o.pos + Vector3(0, float(o.get("cy", 0.5)), 0)
			parts.emit(c + Vector3((rng.randf() - 0.5) * 0.6, (rng.randf() - 0.5) * 0.6, (rng.randf() - 0.5) * 0.6), Vector3(0, 0.7, 0), 0.6, K.hdr("#7ad84a", 1.5), 0.25, 0)
	# (petición del usuario) sin luciérnagas mágicas alrededor del jugador al caminar de noche
	if false and w.is_night() and rng.randf() < dt * 14:
		var bi := Terrain.biome(w.P.pos.x, w.P.pos.z)
		if bi != "tundra" and bi != "desierto":
			var a := rng.randf() * 6.283
			var r := 4 + rng.randf() * 22
			var x: float = w.P.pos.x + sin(a) * r
			var z: float = w.P.pos.z + cos(a) * r
			var g := Terrain.ground(x, z)
			if g > 1:
				parts.emit(Vector3(x, g + 0.5 + rng.randf() * 2, z), Vector3((rng.randf() - 0.5) * 0.6, (rng.randf() - 0.2) * 0.4, (rng.randf() - 0.5) * 0.6),
					3 + rng.randf() * 2, K.hdr("#c8ff6a", 0.9), 0.16, 0)

