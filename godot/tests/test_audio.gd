## Sound (scripts/audio/*): every recipe synthesizes a clip of sane length and peak, the buses exist, the voice
## cap holds, the simulation hooks and the event/state mapping fire (counted through test sinks), the volume
## settings save and load, and a headless layer stays silent and safe. Nothing is heard here (Dummy driver).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Settings := preload("res://scripts/game/settings.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Recipes := preload("res://scripts/audio/recipes.gd")
const Ambience := preload("res://scripts/audio/ambience.gd")
const Music := preload("res://scripts/audio/music.gd")

const DT := 1.0 / 60.0


func run(h) -> void:
	Sfx.only_recorded = true # el modo «solo grabaciones», que sigue existiendo aunque esté apagado
	_only_new(h)
	Sfx.only_recorded = false # el resto prueba el sonido completo
	_recipes(h)
	_catalogue(h)
	_buses(h)
	_static_hook(h)
	_sim_hooks(h)
	_voice_cap(h)
	_events(h)
	_state(h)
	_ambience_music(h)
	_settings(h)
	_headless(h)
	_worker(h)
	Sfx.only_recorded = false
	h.finished = true


# ---------------------------------------------------------------- solo grabaciones nuevas
func _only_new(h) -> void:
	var n = Sfx.new()
	n.load_samples()
	h.ok(n.banks.has("horn_orco") and n.banks.has("orco_cry") and n.banks.has("parry") and n.banks.has("swing_slash"), "horns, voices and sword fighting stay")
	h.ok(not n.banks.has("step_grass") and not n.banks.has("coin"), "old and synthesized sounds are gone") # ui_click: lo da ElevenLabs
	n.free()


# ---------------------------------------------------------------- recipes
func _recipes(h) -> void:
	var rec = Recipes.new()
	var bad_len := []
	var bad_peak := []
	var n := 0
	for name in Recipes.all_names():
		var buf: PackedFloat32Array = rec.build(name, 0)
		n += 1
		var secs := buf.size() / float(rec.rate)
		if buf.is_empty() or secs < 0.03 or secs > 30.0:
			bad_len.append("%s %.2fs" % [name, secs])
		var pk := Recipes.peak(buf)
		var finite := true
		for j in range(0, buf.size(), 97):
			if is_nan(buf[j]) or is_inf(buf[j]):
				finite = false
				break
		if pk < 0.05 or pk > 1.0 or not finite:
			bad_peak.append("%s %.3f" % [name, pk])
		if Recipes.is_loop(name):
			h.near(secs, float(Recipes.LOOP_DUR[name]), 0.01, "loop %s lasts its LOOP_DUR" % name)
	h.ok(n >= 150, "at least 150 recipes (%d)" % n)
	h.ok(bad_len.is_empty(), "every recipe: non-empty, 0.03..30 s " + str(bad_len))
	h.ok(bad_peak.is_empty(), "every recipe: peak in 0.05..1, finite " + str(bad_peak))
	# deterministic: same name and variation → same samples; another variation differs
	var a: PackedFloat32Array = rec.build("swing_slash", 1)
	var b: PackedFloat32Array = rec.build("swing_slash", 1)
	var c: PackedFloat32Array = rec.build("swing_slash", 2)
	h.ok(a == b, "a recipe is deterministic")
	h.ok(a != c, "variations differ")
	# voices and loops at the low rate, steel at the full rate
	h.eq(Recipes.rate_for("v_pain0"), Recipes.VOICE_RATE, "voices at VOICE_RATE")
	h.eq(Recipes.rate_for("amb_wind"), Recipes.VOICE_RATE, "loops at VOICE_RATE")
	h.eq(Recipes.rate_for("parry"), Recipes.FULL_RATE, "steel at FULL_RATE")
	# a clip becomes a 16-bit AudioStreamWAV of the same length; loops loop
	rec.rate = Recipes.FULL_RATE
	var st: AudioStreamWAV = rec.to_stream(rec.build("parry", 0))
	h.ok(st != null and st.format == AudioStreamWAV.FORMAT_16_BITS, "to_stream: 16-bit WAV")
	h.ok(st != null and st.get_length() > 0.3, "to_stream keeps the length")
	rec.rate = Recipes.VOICE_RATE
	var lp: AudioStreamWAV = rec.to_stream(rec.build("amb_crickets", 0), true)
	h.eq(lp.loop_mode, AudioStreamWAV.LOOP_FORWARD, "loops loop")
	# every element has a cast and an impact
	for e in Recipes.ELEMS:
		h.ok(Recipes.SOUNDS.has("cast_" + e) and Recipes.SOUNDS.has("impact_" + e), "cast/impact for " + e)


# ---------------------------------------------------------------- every name the layer can ask for exists
func _catalogue(h) -> void:
	var missing := []
	for k in Sfx.LEVELS:
		if not Recipes.SOUNDS.has(k) and not Sfx.FILE_ONLY.has(k): # FILE_ONLY: solo como archivo (ElevenLabs)
			missing.append("LEVELS " + k)
	for kind in Sfx.VOICE:
		for what in Sfx.VOICE[kind]:
			if not Recipes.SOUNDS.has(String(Sfx.VOICE[kind][what][0])):
				missing.append("VOICE %s.%s" % [kind, what])
	var kinds: Array = Ref.tables().MOB.keys()
	for kind in kinds:
		for what in ["attack", "hurt", "death", "cry", "bite"]:
			var v: Array = Sfx.voice_for(String(kind), what)
			if not v.is_empty() and not Recipes.SOUNDS.has(String(v[0])):
				missing.append("voice_for %s %s" % [kind, what])
	for wt in ["puno", "daga", "katana", "espada", "lanza", "hacha", "mandoble", "elfica", "carmesi"]:
		for big in [false, true]:
			for st in ["", "sl", "ov", "pk"]:
				var s: Array = Sfx.swing_for(wt, big, st)
				if not Recipes.SOUNDS.has(String(s[0])):
					missing.append("swing %s" % s[0])
	for k in Ambience.LOOPS:
		if not Recipes.SOUNDS.has(k):
			missing.append("ambience " + k)
	for surf in ["grass", "stone", "wood", "snow", "sand", "water"]:
		if not Recipes.SOUNDS.has("step_" + surf):
			missing.append("step_" + surf)
	for k in ["mus_pad", "mus_combat", "horn", "wolf_howl", "dragon_roar", "wyvern_screech", "spider_hiss",
			"spectral_wail", "deer_alarm", "boar_squeal", "bear_roar", "goblin_cry", "orc_cry", "feint", "pounce",
			"struggle", "bleed", "conquest", "level_up", "chest_open", "door", "key", "coin", "craft", "build"]:
		if not Recipes.SOUNDS.has(k):
			missing.append(k)
	h.ok(missing.is_empty(), "every sound the layer can ask for has a recipe " + str(missing))
	h.eq(Sfx.armor_of("orco_esc"), "plate", "shield-breaker orc: plate")
	h.eq(Sfx.armor_of("golem"), "stone", "golem: stone")
	h.eq(Sfx.armor_of("espectro"), "ghost", "spectre: ghost")
	h.eq(Sfx.armor_of("lobo"), "flesh", "wolf: flesh")
	h.eq(Sfx.swing_for("espada", false, "ov")[0], "swing_over", "overhead")
	h.eq(Sfx.swing_for("espada", false, "pk")[0], "swing_stab", "stab")
	h.eq(Sfx.swing_for("espada", false, "sl")[0], "swing_slash", "slash")
	h.eq(Sfx.swing_for("mandoble", true, "")[0], "swing_heavy", "heavy greatsword")


# ---------------------------------------------------------------- buses
func _buses(h) -> void:
	Sfx.ensure_buses()
	var count := AudioServer.bus_count
	Sfx.ensure_buses()
	h.eq(AudioServer.bus_count, count, "ensure_buses is idempotent")
	for b in Sfx.BUSES:
		var i := AudioServer.get_bus_index(b)
		h.ok(i > 0, "bus %s exists" % b)
		if i > 0:
			h.eq(String(AudioServer.get_bus_send(i)), "Master", "bus %s sends to Master" % b)
	var fx := AudioServer.get_bus_index("Efectos")
	h.ok(AudioServer.get_bus_effect_count(fx) >= 1, "Efectos has the dungeon reverb")
	h.ok(not AudioServer.is_bus_effect_enabled(fx, 0), "reverb off by default")


# ---------------------------------------------------------------- the static hook
func _static_hook(h) -> void:
	var w := World.new()
	var got := []
	w.set_meta("sfx_sink", func(n, p, o): got.append([n, p, o]))
	Sfx.play(w, "door", Vector3(1, 2, 3), {"pitch": 0.8})
	h.eq(got.size(), 1, "sink sees the call")
	h.eq(String(got[0][0]), "door", "sink: name")
	h.ok((got[0][1] as Vector3).is_equal_approx(Vector3(1, 2, 3)), "sink: position")
	h.ok(not w.has_meta("sfx_q"), "no audio layer → nothing queued")
	w.set_meta("sfx_q", [])
	for i in Sfx.MAX_QUEUE + 20:
		Sfx.play(w, "ui_click")
	h.eq((w.get_meta("sfx_q") as Array).size(), Sfx.MAX_QUEUE, "queue is capped")
	Sfx.play(null, "door") # no world: no-op
	h.ok(true, "play(null) is safe")


# ---------------------------------------------------------------- hooks in the simulation
func _sim_hooks(h) -> void:
	var w := World.new()
	var got := []
	w.set_meta("sfx_sink", func(n, _p, o): got.append([n, o]))
	var P = w.P
	var o := Mobs.mk_mob(w, "orco_gue", P.pos.x + 2, P.pos.z, null, {"lvl": 1, "rar": 0})
	Combat.hurt(w, o, 5.0)
	var hits := got.filter(func(g): return g[0] == "hit")
	h.eq(hits.size(), 1, "combat.hurt → Sfx.play hit")
	if hits.size() > 0:
		h.eq(String(hits[0][1].kind), "orco_gue", "hit carries the creature kind")
	got.clear()
	var chest := {"i": 0, "x": P.pos.x, "y": P.pos.y, "z": P.pos.z}
	Interact.open_chest(w, chest)
	h.ok(got.any(func(g): return g[0] == "chest_open"), "interact.open_chest → chest_open")
	got.clear()
	P.inv.madera = 50
	P.inv.piedra = 50
	var craft_id := ""
	for r in load("res://scripts/sim/crafting.gd").recipes():
		if r.get("st") == null and load("res://scripts/sim/crafting.gd").can(w, r.need):
			craft_id = String(r.k)
			break
	if craft_id != "":
		load("res://scripts/sim/crafting.gd").craft(w, craft_id)
		h.ok(got.any(func(g): return g[0] == "craft"), "crafting.craft → craft")


# ---------------------------------------------------------------- voice cap
func _voice_cap(h) -> void:
	var tree: SceneTree = h.tree
	var n = Sfx.new(true)
	tree.root.add_child(n)
	n.listener_pos = Vector3.ZERO
	var rec = Recipes.new()
	rec.rate = Recipes.FULL_RATE
	var clip: AudioStreamWAV = rec.to_stream(rec.build("parry", 0)) # ~0.5 s
	for k in ["parry", "hit_flesh", "step_grass", "level_up"]:
		n.banks[k] = [clip]
	# one sound at once, many times: at most MAX_SAME
	for i in 10:
		n._clock += 0.05
		n.emit("hit_flesh", Vector3(i * 0.1, 0, 0))
	var same := 0
	for p in n._pool3:
		if n.busy(p) and n._info[p][0] == "hit_flesh":
			same += 1
	h.ok(same <= Sfx.MAX_SAME and same > 0, "one sound never takes more than MAX_SAME voices (%d)" % same)
	# far more sounds than voices: the pool never exceeds VOICES_3D
	var played := 0
	for i in 80:
		n._clock += 0.001
		n._last_start.clear()
		if n.emit(["parry", "hit_flesh", "step_grass"][i % 3], Vector3(i * 0.05, 0, 0)):
			played += 1
	var busy: Array = n.voices_busy()
	h.ok(int(busy[0]) <= Sfx.VOICES_3D, "voice cap holds (%d busy of %d)" % [busy[0], Sfx.VOICES_3D])
	h.ok(played > 0, "voices were used")
	# a full pool of important sounds is not interrupted by footsteps
	n.stop_all()
	for i in Sfx.VOICES_3D:
		n.banks["t%d" % i] = [clip]
		n._last_start.clear()
		n.emit("t%d" % i, Vector3(0, 0, 0), {"prio": 8})
	h.eq(int(n.voices_busy()[0]), Sfx.VOICES_3D, "the pool fills up")
	n._last_start.clear()
	h.ok(not n.emit("step_grass", Vector3.ZERO), "a footstep cannot steal an important voice")
	n._last_start.clear()
	h.ok(n.emit("level_up", Vector3.ZERO, {"prio": 9}), "a higher priority steals the oldest")
	# beyond its range a sound is not played at all
	n.stop_all()
	n._last_start.clear()
	h.ok(not n.emit("step_grass", Vector3(500, 0, 0)), "out of range → not played")
	# interface pool (2D)
	for i in 20:
		n._last_start.clear()
		n.emit("level_up")
	h.ok(int(n.voices_busy()[1]) <= Sfx.VOICES_2D, "2D voice cap holds")
	# MIN_GAP: the same sound twice in one instant plays once
	n.stop_all()
	n._last_start.clear()
	h.ok(n.emit("parry", Vector3.ZERO), "first parry plays")
	h.ok(not n.emit("parry", Vector3.ZERO), "second parry in the same instant is dropped")
	n.stop_all()
	n.queue_free()


# ---------------------------------------------------------------- events → sounds
func _events(h) -> void:
	var tree: SceneTree = h.tree
	var w := World.new()
	var n = Sfx.new()
	tree.root.add_child(n)
	var got := []
	n.sink = func(s, _p, _o): got.append(s)
	var P = w.P
	var p: Vector3 = P.pos + Vector3(0, 1, 0)
	var wolf := Mobs.mk_mob(w, "lobo", P.pos.x + 3, P.pos.z, null, {"lvl": 1, "rar": 0})
	var evs := [
		{"k": "parry", "p": p, "perfect": true}, {"k": "parry", "p": p, "perfect": false}, {"k": "gbreak", "p": p},
		{"k": "block", "p": p}, {"k": "kick", "p": p, "hit": true}, {"k": "feint", "p": P.pos},
		{"k": "slash", "p": P.pos, "f": 0.0, "w": "mandoble", "big": true, "sd": 1},
		{"k": "slash", "p": P.pos, "f": 0.0, "w": "daga", "big": false, "sd": 1, "_net": true},
		{"k": "cast", "e": "rayo", "o": p}, {"k": "explode", "p": p, "r": 3.0, "e": "hielo"},
		{"k": "strike", "p": p}, {"k": "horn", "x": 10.0, "z": 10.0, "p": p, "r": 75.0},
		{"k": "sever", "p": p}, {"k": "aullido", "x": 5.0, "z": 5.0, "id": wolf.id},
		{"k": "oso_ruge", "x": 5.0, "z": 5.0}, {"k": "dragon_roar", "x": 5.0, "z": 5.0, "id": "nope"},
		{"k": "dfire_tele", "x": 5.0, "z": 5.0, "d": 1.0}, {"k": "pounce", "p": P.pos, "id": wolf.id},
		{"k": "mash", "p": P.pos}, {"k": "bleed", "p": p}, {"k": "conquest", "x": 0.0, "z": 0.0, "n": "x"},
		{"k": "mantle", "p": P.pos}, {"k": "dash", "p": P.pos}, {"k": "doublejump", "p": P.pos},
		{"k": "tame", "p": p}, {"k": "set_el", "e": "luz"}, {"k": "wind", "id": wolf.id, "p": p},
		{"k": "roar", "n": "Titán de Magma", "x": 0.0, "z": 0.0}, {"k": "boom", "x": 0.0, "z": 0.0, "r": 5.0},
		{"k": "prj_shot", "p": p, "item": "flechas", "arrow": true}, {"k": "snort", "p": P.pos, "id": "x"},
	]
	n.update(w, DT, evs)
	for want in ["parry_perfect", "parry", "gbreak", "block", "kick", "feint", "swing_heavy", "swing_light",
			"cast_rayo", "impact_hielo", "impact_rayo", "horn", "sever", "wolf_howl", "bear_roar", "dragon_roar",
			"inhale", "pounce", "wolf_growl", "mash", "bleed", "conquest", "vault", "dash", "whoosh_air", "tame",
			"set_element", "bear_roar", "boom", "bow_release", "snort"]:
		h.ok(got.has(want), "event → " + want)
	# a dragon's breath: inhale now, the flame a moment later
	got.clear()
	n._process(1.0)
	h.ok(got.has("flame"), "dfire_tele → flame after the inhale")
	# each race blows its own recorded horn (samples.gd); an unknown race falls back to the synthesized one
	var smp: Dictionary = load("res://scripts/audio/samples.gd").load_all()
	for f in ["orco", "gob", "elfo", "delfo", "enano", "colina"]:
		h.ok(smp.has("horn_" + f) and (smp["horn_" + f][0] as AudioStream).get_length() > 1.5, "recorded horn of " + f)
	n.load_samples()
	got.clear()
	n.update(w, DT, [{"k": "horn", "x": 10.0, "z": 10.0, "p": p, "r": 75.0, "fac": "orco"},
		{"k": "horn", "x": 10.0, "z": 10.0, "p": p, "r": 75.0, "fac": "torre"}])
	h.ok(got.has("horn_orco"), "orc horn → horn_orco")
	h.ok(got.has("horn"), "a race with no recording → the synthesized horn")
	h.eq(load("res://scripts/audio/samples.gd").base("horn_elfo"), "horn", "a race horn uses the horn's level and range")
	# queued simulation hooks are resolved: a blade on a plated orc, a creature's voice
	got.clear()
	Sfx.play(w, "hit", p, {"kind": "orco_esc", "e": ""})
	Sfx.play(w, "hit", p, {"kind": "golem", "e": ""})
	Sfx.play(w, "hit", p, {"kind": "lobo", "e": "fuego"}) # a spell: its impact is heard instead
	Sfx.play(w, "creature", p, {"kind": "gob_gue", "what": "attack"})
	Sfx.play(w, "creature", p, {"kind": "orco_jefe", "what": "cry"})
	Sfx.play(w, "door", p)
	n.update(w, DT, [])
	h.ok(got.has("hit_plate") or got.has("arrow_hit") or got.has("hit_plate_blunt"), "hit on plate " + str(got))
	h.ok(got.has("hit_stone"), "hit on a golem → stone")
	h.ok(not got.has("hit_flesh"), "an elemental hit adds no blade sound")
	h.ok(got.has("goblin_grunt"), "goblin attack → goblin_grunt")
	h.ok(got.has("orco_cry"), "orc chief battle cry → orco_cry (own voice)")
	h.ok(got.has("door"), "plain sound names pass through")
	h.eq((w.get_meta("sfx_q") as Array).size(), 0, "queue drained")
	n.queue_free()


# ---------------------------------------------------------------- state → sounds
func _state(h) -> void:
	var tree: SceneTree = h.tree
	var w := World.new()
	var n = Sfx.new()
	tree.root.add_child(n)
	var got := []
	n.sink = func(s, _p, _o): got.append(s)
	var P = w.P
	var s0: int = w.rnd.a
	n.update(w, DT, []) # first frame: snapshots only
	h.eq(got.size(), 0, "first frame plays nothing")
	# footsteps while walking on the ground
	P.on_ground = true
	for i in 60:
		P.pos.x += 5.0 * DT
		n.update(w, DT, [])
	var steps := got.filter(func(s): return String(s).begins_with("step_"))
	h.ok(steps.size() >= 2 and steps.size() <= 8, "walking 1 s → a few steps (%d)" % steps.size())
	h.ok(got.has("step_stone"), "the plaza is stone underfoot")
	got.clear()
	# hurt, then a big hit, then death
	P.hp = 90.0
	n.update(w, DT, [])
	h.ok(got.has("v_pain0"), "hp drop → pain")
	got.clear()
	n._ps.pain = 0.0
	P.hp = 40.0
	n.update(w, DT, [])
	h.ok(got.has("v_pain_big0"), "a big hp drop → a scream")
	P.dead = 4.0
	P.hp = 0.0
	n.update(w, DT, [])
	h.ok(got.has("v_death0"), "death → death cry")
	P.dead = 0.0
	P.hp = 100.0
	n.update(w, DT, [])
	got.clear()
	# jump and land
	P.on_ground = false
	P.vel.y = 6.0
	n.update(w, DT, [])
	h.ok(got.has("jump"), "leaving the ground upward → jump")
	for i in 40:
		n.update(w, DT, [])
	P.on_ground = true
	n.update(w, DT, [])
	h.ok(got.has("land"), "landing after a short fall → land")
	got.clear()
	# level up, roll, bow drawn, into the water
	P.lvl += 1
	P.roll_t = 0.4
	P.bow_t = 0.0
	n.update(w, DT, [])
	h.ok(got.has("level_up"), "level up")
	h.ok(got.has("roll"), "roll")
	h.ok(got.has("bow_draw"), "bow drawn")
	P.roll_t = 0.0
	P.bow_t = -1.0
	P.swim = true
	n.update(w, DT, [])
	h.ok(got.has("splash"), "into the water → splash")
	P.swim = false
	# a window opens and closes
	got.clear()
	w.ui_open = true
	n.update(w, DT, [])
	w.ui_open = false
	n.update(w, DT, [])
	h.ok(got.has("ui_open") and got.has("ui_close"), "windows open / close")
	# a wolf nearby: hurt, attacks (pose), dies
	got.clear()
	var wolf := Mobs.mk_mob(w, "lobo", P.pos.x + 4, P.pos.z, null, {"lvl": 1, "rar": 0})
	s0 = w.rnd.a # mk_mob draws; the audio layer must not
	n.update(w, DT, [])
	wolf.hp = float(wolf.hp) - 5.0
	n.update(w, DT, [])
	h.ok(got.has("wolf_yelp"), "wolf hurt → yelp")
	for i in 40:
		n.update(w, DT, [])
	wolf.pose = 1
	n.update(w, DT, [])
	h.ok(got.has("wolf_growl") and got.has("wolf_bite"), "wolf attack pose → growl + bite")
	wolf.dead = 5.0
	n.update(w, DT, [])
	h.ok(got.has("wolf_death"), "wolf dies → death")
	# loot picked up beside the player: gold clinks
	got.clear()
	w.loot.append({"id": "l1", "item": "oro", "n": 1, "x": P.pos.x, "y": P.pos.y, "z": P.pos.z})
	n.update(w, DT, [])
	w.loot.clear()
	n.update(w, DT, [])
	h.ok(got.has("coin"), "gold picked up → coin")
	h.eq(w.rnd.a, s0, "the audio layer never draws from w.rnd")
	h.ok(Sfx.surface(w, Vector3(0, 30, 0)) == "stone", "above the plaza → stone")
	h.ok(Sfx.step_period(2.0) > Sfx.step_period(8.0), "running steps come faster")
	n.queue_free()


# ---------------------------------------------------------------- ambience and music (pure parts)
func _ambience_music(h) -> void:
	var t := Ambience.targets_for("pradera", true, 10.0, 0.0, 0.0, 0.0, 0.0, false, false)
	h.ok(float(t.amb_crickets) > 0.5, "night meadow → crickets")
	h.ok(float(t.amb_wind) > 0.0 and float(t.amb_wind_cold) == 0.0, "meadow wind")
	t = Ambience.targets_for("tundra", true, 10.0, 0.0, 0.0, 0.0, 0.0, false, false)
	h.ok(float(t.amb_wind_cold) > 0.0 and float(t.amb_crickets) == 0.0, "tundra: cold wind, no crickets")
	t = Ambience.targets_for("desierto", false, 10.0, 0.0, 0.0, 0.0, 0.0, false, false)
	h.ok(float(t.amb_wind_desert) > 0.0, "desert wind")
	t = Ambience.targets_for("pradera", false, 10.0, 0.0, 0.0, 0.0, 0.0, true, false)
	h.ok(float(t.amb_cave) > 0.5 and float(t.amb_wind) == 0.0 and float(t.amb_fire) > 0.0, "dungeon: cave air and torches")
	t = Ambience.targets_for("pradera", false, 10.0, 0.8, 0.6, 0.9, 0.7, false, false)
	h.ok(float(t.amb_rain) > 0.5 and float(t.amb_water) > 0.0 and float(t.amb_sea) > 0.5 and float(t.amb_fire) > 0.5, "rain, water, sea, fire")
	h.ok(float(Ambience.targets_for("pradera", false, 120.0, 0.0, 0.0, 0.0, 0.0, false, false).amb_wind) > float(t.amb_wind) - 0.3, "windier up high")
	var m := Music.targets(0, false, false, false)
	h.ok(float(m[0]) > 0.0 and float(m[1]) == 0.0, "music: pad only when calm")
	m = Music.targets(2, false, false, false)
	h.ok(float(m[1]) > 0.0 and float(m[0]) < 1.0, "music: combat layer with enemies alert")
	h.eq(float(Music.targets(2, false, false, true)[1]), 0.0, "no combat music while dead")
	# the danger count drives the music: an angry wolf near the player
	var tree: SceneTree = h.tree
	var w := World.new()
	var n = Sfx.new()
	tree.root.add_child(n)
	var far_cam := Camera3D.new() # the listener far away: danger still counts around the player
	tree.root.add_child(far_cam)
	far_cam.global_position = w.P.pos + Vector3(500, 50, 0)
	far_cam.make_current()
	n.update(w, DT, [])
	var wolf := Mobs.mk_mob(w, "lobo", w.P.pos.x + 6, w.P.pos.z, null, {"lvl": 1, "rar": 0})
	wolf.angry = 10.0
	n.update(w, DT, [])
	n.update(w, DT, [])
	h.ok(n.danger >= 1, "an angry wolf nearby counts as danger")
	h.ok(n.music.danger_t > 0.0, "music knows")
	far_cam.queue_free()
	n.queue_free()


# ---------------------------------------------------------------- settings
func _settings(h) -> void:
	var d := Settings.defaults()
	for k in ["vol_music", "vol_sfx", "vol_ambient", "vol_ui"]:
		h.ok(d.has(k), "setting " + k)
	var path := "user://ajustes-test-audio.cfg"
	var s := Settings.defaults()
	s.vol_music = 0.3
	s.vol_sfx = 0.7
	s.vol_ambient = 0.0
	s.vol_ui = 0.55
	h.ok(Settings.save_to(s, path), "save")
	var cf := ConfigFile.new()
	cf.load(path)
	h.near(float(cf.get_value("sonido", "vol_music")), 0.3, 1e-9, "sonido/vol_music in the file")
	var l := Settings.load_from(path)
	h.near(float(l.vol_music), 0.3, 1e-9, "load vol_music")
	h.near(float(l.vol_sfx), 0.7, 1e-9, "load vol_sfx")
	h.near(float(l.vol_ambient), 0.0, 1e-9, "load vol_ambient")
	h.near(float(l.vol_ui), 0.55, 1e-9, "load vol_ui")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var bad := Settings.sanitize({"vol_music": 7.0, "vol_sfx": -1.0, "vol_ui": "x"})
	h.near(float(bad.vol_music), 1.0, 1e-9, "clamped high")
	h.near(float(bad.vol_sfx), 0.0, 1e-9, "clamped low")
	h.near(float(bad.vol_ui), 0.8, 1e-9, "bad type → default")
	# applied to the buses
	var keep := {}
	for b in Sfx.BUSES:
		var i := AudioServer.get_bus_index(b)
		keep[b] = [AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)]
	var master_db := AudioServer.get_bus_volume_db(0)
	var master_mute := AudioServer.is_bus_mute(0)
	Settings.apply_audio(l)
	h.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Música")), linear_to_db(0.3), 1e-3, "Música bus volume")
	h.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Efectos")), linear_to_db(0.7), 1e-3, "Efectos bus volume")
	h.ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambiente")), "volume 0 mutes Ambiente")
	h.ok(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Interfaz")), "Interfaz on")
	for b in Sfx.BUSES:
		var i := AudioServer.get_bus_index(b)
		AudioServer.set_bus_volume_db(i, keep[b][0])
		AudioServer.set_bus_mute(i, keep[b][1])
	AudioServer.set_bus_volume_db(0, master_db)
	AudioServer.set_bus_mute(0, master_mute)


# ---------------------------------------------------------------- headless: silent and safe
func _headless(h) -> void:
	var tree: SceneTree = h.tree
	h.ok(Sfx.silent_host(), "this run has nothing to hear (headless / Dummy)")
	var n = Sfx.new()
	h.ok(not n.enabled, "headless: the layer is off")
	tree.root.add_child(n)
	var w := World.new()
	var s0: int = w.rnd.a
	for i in 30:
		w.P.pos.x += 0.1
		n.update(w, DT, [{"k": "parry", "p": w.P.pos, "perfect": true}, {"k": "horn", "x": 1.0, "z": 1.0}])
		n._process(DT)
	h.eq(n.clips_built, 0, "headless: nothing synthesized")
	h.ok(not n.emit("parry", Vector3.ZERO), "headless: emit plays nothing")
	h.eq(int(n.voices_busy()[0]) + int(n.voices_busy()[1]), 0, "headless: no voice busy")
	h.ok(int(n.play_counts.get("parry_perfect", 0)) >= 30, "headless: the logic still runs (counts)")
	h.eq(w.rnd.a, s0, "headless: w.rnd untouched")
	Sfx.ui("ui_click")
	h.ok(true, "Sfx.ui is safe")
	n.queue_free()
	# Settings.apply_audio works even before any layer exists (it creates the buses)
	Settings.apply_audio(Settings.defaults())
	h.ok(AudioServer.get_bus_index("Música") >= 0, "apply_audio makes the buses")


# ---------------------------------------------------------------- the build thread
func _worker(h) -> void:
	var tree: SceneTree = h.tree
	var n = Sfx.new(true)
	tree.root.add_child(n) # starts the worker
	h.ok(n._task >= 0, "the worker thread started")
	n.finish_building()
	var want: int = Sfx.job_list().size()
	h.eq(n.clips_built, want, "every clip built off the main thread and turned into a stream")
	h.ok(n.is_ready(), "is_ready")
	var short := []
	for k in n.banks:
		for st in n.banks[k]:
			if st == null or (st as AudioStream).get_length() < 0.03: # synthesized WAV or recorded Ogg (samples.gd)
				short.append(k)
	h.ok(short.is_empty(), "every stream has a length " + str(short))
	h.eq((n.banks["mus_pad"][0] as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD, "music loops")
	h.ok(n.synth_usec > 0, "synthesis time is measured")
	n.queue_free()
