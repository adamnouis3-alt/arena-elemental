## Voces de orco y enano (voice_lines.gd, samples.gd, sfx.gd): cada frase tiene su clip, las viñetas se oyen, el orco
## usa su propia voz y el jinete de lobo grita al entrar en combate.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Samples := preload("res://scripts/audio/samples.gd")
const VL := preload("res://scripts/data/voice_lines.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const WR := preload("res://scripts/sim/wolf_riders.gd")

const DT := 1.0 / 60.0


func run(h) -> void:
	var smp: Dictionary = Samples.load_all()
	var gone: Array = VL.files().keys().filter(func(k): return not smp.has(k))
	h.ok(gone.is_empty(), "every spoken line has its clip (missing %s)" % str(gone))
	for k in ["orco_cry", "orco_attack", "orco_hurt", "orco_death"]:
		h.ok(smp.has(k), "orc voice: " + k)
	h.eq((smp.get("enano_cry", []) as Array).size(), 6, "the dwarf has six battle cries")
	for race in ["orco", "enano"]:
		var mute: Array = (RW.LINES[race] + [RW.SHOUT[race], RW.FLEE]).filter(func(t): return VL.sound(race, t) == "")
		h.ok(mute.is_empty(), "every %s bubble is voiced (mute %s)" % [race, str(mute)])
	h.ok((WR.SHOUTS + WR.CHAT).all(func(t): return VL.sound("orco", t) != ""), "every wolf-rider line is voiced")
	var w = World.new()
	w.spawning = false
	var got: Array = []
	var n = Sfx.new()
	n.sink = func(snd, _p, _o): got.append(snd)
	n.load_samples()
	var o: Dictionary = Mobs.mk_mob(w, "orco", w.P.pos.x + 5.0, w.P.pos.z, null, {"lvl": 5})
	var d: Dictionary = Mobs.mk_mob(w, "enano_gue", w.P.pos.x - 5.0, w.P.pos.z, null, {"lvl": 5})
	RW.say(w, o, "Marchad, gusanos.")
	RW.say(w, d, "Echo de menos mi forja.")
	n.update(w, DT, [])
	h.ok(got.has("voz_orco_line_00") and got.has("voz_enano_line_02"), "a new bubble is heard (%s)" % str(got))
	got.clear()
	n.update(w, DT, [])
	h.ok(not got.has("voz_orco_line_00"), "and only once")
	got.clear()
	n.creature("orco", "attack", w.P.pos)
	n.creature("orco_jefe", "death", w.P.pos)
	h.ok(got == ["orco_attack", "orco_death"], "orcs use their own voice (%s)" % str(got))
	var pr := WR.spawn_pair(w, w.P.pos.x + 20.0, w.P.pos.z, "orco", 1)
	pr[0].angry = 5.0
	WR.rider_tick(w, pr[1], DT, 0.0)
	var says: Array = RW.st(w).says
	h.ok(says.any(func(x): return String(x.id) == String(pr[1].id) and WR.SHOUTS.has(String(x.n))), "the wolf rider shouts as the fight starts")
	n.free()
	h.finished = true
