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
	var spot: Array = ["Orcos", "Goblins", "Elfos oscuros", "Hombres", "Enemigos"].map(func(t): return String(RW.SPOT.elfo) % t)
	var emute: Array = (RW.LINES.elfo + RW.WIN + spot + [RW.SHOUT.elfo, RW.FLEE]).filter(func(t): return VL.sound("elfo", t) == "")
	h.ok(emute.is_empty(), "every elf bubble is voiced (mute %s)" % str(emute))
	var dspot: Array = ["Elfos", "Enanos", "La colina", "Hombres", "Enemigos"].map(func(t): return String(RW.SPOT.delfo) % t)
	var dmute: Array = (RW.LINES.delfo + RW.WIN + dspot + [RW.SHOUT.delfo, RW.FLEE]).filter(func(t): return VL.sound("delfo", t) == "")
	h.ok(dmute.is_empty(), "every dark elf bubble is voiced (mute %s)" % str(dmute))
	var smute: Array = load("res://scripts/sim/human_army.gd").SOMBRIAS.filter(func(t): return not VL.sound("hueste", t).begins_with("voz_susurro_"))
	h.ok(smute.is_empty(), "every after-battle whisper is voiced (mute %s)" % str(smute))
	for race in ["orco", "enano"]:
		var mute: Array = (RW.LINES[race] + [RW.SHOUT[race], RW.FLEE]).filter(func(t): return VL.sound(race, t) == "")
		h.ok(mute.is_empty(), "every %s bubble is voiced (mute %s)" % [race, str(mute)])
	h.ok((WR.SHOUTS + WR.CHAT).all(func(t): return VL.sound("orco", t) != ""), "every wolf-rider line is voiced")
	var men: Array = RW.LINES.colina + RW.LINES.hueste + RW.WIN + [RW.SHOUT.colina, RW.SHOUT.hueste, RW.FLEE]
	for race in ["colina", "hueste", "rey"]:
		var mute: Array = men.filter(func(t): return VL.sound(race, t) == "")
		h.ok(mute.is_empty(), "every %s bubble is voiced (mute %s)" % [race, str(mute)])
	var dv := {}
	for i in 30:
		dv[VL.sound("enano", "¡Retirada!", "e%d" % i)] = true
	h.ok(dv.size() == 3 and VL.sound("enano", "¡Retirada!", "e1") == VL.sound("enano", "¡Retirada!", "e1"), "dwarves split three voices, each keeps its own (%s)" % str(dv.keys()))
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
	h.ok(got.has("voz_orco_line_00") and got.has(VL.sound("enano", "Echo de menos mi forja.", String(d.id))), "a new bubble is heard (%s)" % str(got))
	got.clear()
	n.update(w, DT, [])
	h.ok(not got.has("voz_orco_line_00"), "and only once")
	got.clear()
	n.creature("jinete_espectral", "cry", w.P.pos)
	h.ok(got == ["nazgul_voz"] and n.banks.has("nazgul_voz"), "the spectral rider has his recorded voice (%s)" % str(got))
	got.clear()
	n.creature("orco", "attack", w.P.pos)
	n.creature("orco_jefe", "death", w.P.pos)
	h.ok(got == ["orco_attack", "orco_death"], "orcs use their own voice (%s)" % str(got))
	got.clear()
	var s: Dictionary = Mobs.mk_mob(w, "soldado_colina", w.P.pos.x + 4.0, w.P.pos.z + 4.0, null, {"lvl": 5})
	s.army = "t"
	RW.say(w, s, "Escudos juntos.")
	n.update(w, DT, [])
	h.ok(got.has(VL.sound("hueste", "Escudos juntos.")), "a soldier of the host is heard (%s)" % str(got))
	got.clear()
	var k: Dictionary = Mobs.mk_mob(w, "caballero_colina", w.P.pos.x + 6.0, w.P.pos.z - 4.0, null, {"lvl": 5})
	k.army = "t"
	RW.say(w, k, "Escudos juntos.")
	n.update(w, DT, [])
	h.ok(got.has(VL.sound("rey", "Escudos juntos.")), "the king of men has his own voice (%s)" % str(got))
	var pr := WR.spawn_pair(w, w.P.pos.x + 20.0, w.P.pos.z, "orco", 1)
	pr[0].angry = 5.0
	WR.rider_tick(w, pr[1], DT, 0.0)
	var says: Array = RW.st(w).says
	h.ok(says.any(func(x): return String(x.id) == String(pr[1].id) and WR.SHOUTS.has(String(x.n))), "the wolf rider shouts as the fight starts")
	n.free()
	h.finished = true
