## Admin console runCmd (mundo.html ~1210-1258): every command's effect and its Spanish feedback.
## Uses an empty world (World.new()) with a hand-built camp list, lairs and village for /teleport + /clear.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Adm := preload("res://scripts/sim/admin.gd")
const Wx := preload("res://scripts/sim/weather.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Mazmorras := preload("res://scripts/sim/dungeon_sim.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


func mk_world():
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(0, Terrain.PLAZA_Y, 8)
	w.camps = [
		{"i": 0, "x": 150.0, "z": 20.0, "ga": 0.5, "R": 14.0, "pop": true, "cd": 0.0, "alarm": 50.0},
		{"i": 1, "x": -160.0, "z": -90.0, "ga": 2.0, "R": 22.0, "pop": true, "cd": 0.0, "alarm": 10.0},
	]
	w.lairs = [{"k": "alfa", "x": 120.0, "z": 200.0, "h": 5.0}, {"k": "wyvern", "x": -200.0, "z": 150.0, "h": 9.0}]
	w.village = {"x": 30.0, "z": 60.0, "h": 4.0}
	return w


func run(h) -> void:
	var w = mk_world()
	var P = w.P
	h.eq(Adm.run_cmd(w, "   "), "", "empty input → nothing")
	h.eq(Adm.norm("Báculo  Astral"), "baculo_astral", "norm: lower + strip accents + spaces→_")
	h.eq(Adm.norm("ÑANDÚ"), "nandu", "norm ñ/ú")

	var help := Adm.run_cmd(w, "/help")
	h.eq(help.split("\n").size(), Adm.ADM_HELP.size(), "/help prints the ADM_HELP lines")
	h.eq(help.split("\n")[0], "/god · invulnerabilidad", "/help first line")
	var L: Array = Adm.log_lines(w)
	h.eq(L[0].t, "> /help", "echo line logged")
	h.eq(L[0].c, "#c8a8ff", "echo colour")
	h.eq(Adm.run_cmd(w, "ayuda").split("\n").size(), Adm.ADM_HELP.size(), "no leading slash + alias ayuda")
	h.eq(Adm.run_cmd(w, "/admin"), "La consola ya está abierta", "/admin")

	# god
	h.eq(Adm.run_cmd(w, "/god"), "Invulnerabilidad activada", "/god toggles on")
	h.eq(P.adm.god, true, "god on")
	h.eq(Adm.run_cmd(w, "/god on"), "Invulnerabilidad activada", "/god on")
	h.eq(Adm.run_cmd(w, "/god off"), "Invulnerabilidad desactivada", "/god off")
	h.eq(P.adm.god, false, "god off")
	h.eq(Adm.log_lines(w)[-1].c, "#9ae8a8", "ok colour")

	# level
	P.hp = 10.0
	h.eq(Adm.run_cmd(w, "/level 50"), "Nivel 50", "/level 50")
	h.eq(P.lvl, 50, "lvl 50")
	h.eq(P.xp, 0, "xp reset")
	h.near(P.hp, P.mhp(), 1e-9, "hp = MHP")
	h.near(P.mp, P.mmp(), 1e-9, "mp = MMP")
	h.eq(Adm.run_cmd(w, "/nivel 999"), "Nivel 200", "/nivel clamps to 200")
	h.eq(Adm.run_cmd(w, "/level abc"), "Nivel 1", "/level NaN → 1")
	h.eq(Adm.run_cmd(w, "/level 0"), "Nivel 1", "/level 0 → 1 (0||1)")

	# give
	var k0: int = P.inv.katana
	h.eq(Adm.run_cmd(w, "/give katana 3"), "+3 Katana", "/give katana 3")
	h.eq(P.inv.katana, k0 + 3, "katana +3")
	h.eq(Adm.run_cmd(w, "/give katana_legendaria"), "+1 Katana carmesí", "alias katana_legendaria → carmesi")
	h.eq(P.inv.carmesi, 1, "carmesi +1")
	h.eq(Adm.run_cmd(w, "/give Gran poción 2"), "+1 Gran poción", "name match by norm (second word is the count arg → 'poción' NaN → 1)")
	h.eq(Adm.run_cmd(w, "/give cuer 5000"), "+999 Cuero", "partial name + count clamp 999")
	h.eq(Adm.run_cmd(w, "/give pluma_de_tormenta 2"), "+2 Pluma de tormenta", "full normalized name")
	var bad := Adm.run_cmd(w, "/give xyzzy")
	h.ok(bad.begins_with("No existe ese objeto. Ejemplos: madera, piedra, bayas"), "unknown item message")
	h.eq(Adm.log_lines(w)[-1].c, "#ff8a8a", "error colour")
	h.eq(Adm.run_cmd(w, "/give"), "+1 Madera", "/give with no args gives madera (''.includes quirk)")

	# giveall / spell
	var w2 = mk_world()
	h.eq(Adm.run_cmd(w2, "/giveall"), "Todos los objetos añadidos", "/giveall")
	h.eq(w2.P.inv.madera, 25, "giveall: 25 of materials")
	h.eq(w2.P.inv.katana, 1, "giveall: 1 of EQUIP")
	h.eq(w2.P.inv.h_fuego, 1, "giveall: 1 of FUSE")
	h.eq(w2.P.inv.chispa, 25, "giveall: essences 25")
	h.eq(Adm.run_cmd(w2, "/spell unlockall"), "Todos los hechizos (×5) y esencias (×10) añadidos", "/spell unlockall")
	h.eq(w2.P.inv.h_rayo, 6, "spell: FUSE +5")
	h.eq(w2.P.inv.oscura, 35, "spell: ESS +10")
	h.eq(Adm.run_cmd(w2, "/spell"), "Uso: /spell unlockall", "/spell usage")

	# unlockall (master code)
	var w3 = mk_world()
	var P3 = w3.P
	P3.inv.madera = 500
	h.ok(Adm.run_cmd(w3, "/unlockall").begins_with("Código maestro: todo desbloqueado"), "/unlockall")
	h.ok(P3.adm.god and P3.adm.free, "unlockall: god + free build")
	h.eq(P3.lvl, 200, "unlockall: level 200")
	h.eq(P3.bonus.fly, 1, "unlockall: flight bonus")
	h.eq(P3.max_pets(), 4, "unlockall: 4 pets")
	h.eq(P3.inv.katana, 1, "unlockall: equipment")
	h.eq(P3.inv.h_fuego, 5, "unlockall: spells x5")
	h.eq(P3.inv.chispa, 99, "unlockall: essences")
	h.eq(P3.inv.madera, 500, "unlockall never lowers a stack")
	h.near(P3.hp, P3.mhp(), 1e-9, "unlockall: full hp")
	h.eq(Adm.run_cmd(mk_world(), "todo"), Adm.run_cmd(mk_world(), "/everything"), "aliases todo / everything")

	# moblevel
	h.eq(Adm.run_cmd(w, "/moblevel 150"), "Las nuevas criaturas tendrán nivel 150", "/moblevel 150")
	h.eq(P.adm.ml, 150, "ml 150")
	h.eq(Adm.run_cmd(w, "/moblevel 0"), "Nivel de criaturas automático según la zona", "/moblevel 0")
	h.eq(P.adm.ml, 0, "ml 0")
	Adm.run_cmd(w, "/moblevel 900")
	h.eq(P.adm.ml, 300, "ml clamp 300")
	Adm.run_cmd(w, "/moblevel 0")

	# spawn
	var n0: int = w.ents.size()
	h.eq(Adm.run_cmd(w, "/spawn lobo 3"), "3 criaturas creadas", "/spawn lobo 3")
	h.eq(w.ents.size(), n0 + 3, "3 ents")
	var ok_pos := true
	for i in range(n0, n0 + 3):
		var o: Dictionary = w.ents[i]
		var d := Vector2(o.pos.x - P.pos.x, o.pos.z - P.pos.z).length()
		ok_pos = ok_pos and o.kind == "lobo" and d >= 10 - 1e-6 and d <= 15 + 1e-6 and o.angry == 0.0
	h.ok(ok_pos, "spawned lobos 10-15 m away, not angry")
	h.eq(Adm.run_cmd(w, "/spawn oso"), "1 criatura creada", "/spawn oso (singular)")
	n0 = w.ents.size()
	Adm.run_cmd(w, "/spawn goblin 5")
	var all_gob := true
	for i in range(n0, w.ents.size()):
		all_gob = all_gob and Adm.GOBS.has(w.ents[i].kind)
	h.ok(w.ents.size() == n0 + 5 and all_gob, "/spawn goblin picks from GOBS")
	n0 = w.ents.size()
	Adm.run_cmd(w, "/spawn asesino")
	h.eq(w.ents[-1].kind, "gob_exp", "asesino → gob_exp")
	h.eq(w.ents[-1].lvl, 15, "asesino level max(15, ml||15)")
	Adm.run_cmd(w, "/spawn espectro 100")
	h.eq(w.ents.size(), n0 + 1 + 60, "count clamp 60")
	h.ok(Adm.run_cmd(w, "/spawn wyvern").begins_with("Criaturas: goblin, guerrero"), "bosses refused in plain /spawn")
	h.ok(Adm.run_cmd(w, "/spawn").begins_with("Criaturas: "), "/spawn with no kind → list")
	h.eq(Adm.run_cmd(w, "/spawn jabalí 2"), "2 criaturas creadas", "accents normalized (jabalí)")
	h.eq(Adm.run_cmd(w, "/spawn arana"), "1 criatura creada", "arana")
	var bm := Adm.run_cmd(w, "/spawn boss")
	h.eq(bm, "Jefe invocado: " + String(Ref.mob("wyvern").n), "/spawn boss default dragon → wyvern")
	var b: Dictionary = w.ents[-1]
	h.eq(b.kind, "wyvern", "wyvern spawned")
	h.eq(b.get("tmp"), true, "boss tmp")
	h.ok(absf(b.home.x - b.pos.x) < 1e-4 and absf(b.home.z - b.pos.z) < 1e-4, "boss home at its spawn")
	var bd := Vector2(b.pos.x - P.pos.x, b.pos.z - P.pos.z).length()
	h.ok(bd >= 16 - 1e-6 and bd <= 21 + 1e-6, "boss 16-21 m away")
	h.eq(Adm.run_cmd(w, "/spawn boss alfa"), "Jefe invocado: " + String(Ref.mob("alfa").n), "/spawn boss alfa")
	h.eq(Adm.run_cmd(w, "/spawn boss golem"), "Jefe invocado: " + String(Ref.mob("titan").n), "golem → titan")
	var rm := Adm.run_cmd(w, "/spawn boss rey")
	var rey: Dictionary = w.ents[-1]
	h.eq(rey.kind, "gob_rey", "rey spawned")
	h.eq(rey.lvl, 30, "rey level 30")
	h.eq(rey.rar, 6, "rey rarity 6 (único)")
	h.eq(rey.angry, 60.0, "rey angry 60")
	h.eq(rm, "Jefe invocado: " + String(Ref.mob("gob_rey").n), "rey message uses mobName")
	h.eq(Adm.run_cmd(w, "/spawn boss pato"), "Jefes: dragon, alfa, titan, rey, caudillo, reina, matriarca, rey_enano, arana (Reina Araña)", "Jefe desconocido")
	h.ok(help.contains("arana = Reina Araña"), "La ayuda incluye a la Reina Araña")
	_test_spider_queen(h)

	# clear: removes wild mobs + tmp bosses, keeps pets and lair bosses; resets camps
	var lair_boss: Dictionary = Mobs.mk_mob(w, "titan", 100, 100)
	var pet: Dictionary = Mobs.mk_mob(w, "lobo", 2, 2)
	pet.tame = true
	var expect := 0
	for o in w.ents:
		if not o.tame and (not o.boss or o.get("tmp", false)):
			expect += 1
	h.eq(Adm.run_cmd(w, "/clear mobs"), "%d criaturas eliminadas (los campamentos vuelven en 1 min)" % expect, "/clear message with count")
	h.eq(w.ents.size(), 2, "only the lair boss and the pet remain")
	h.ok(w.ents.has(lair_boss) and w.ents.has(pet), "lair boss + pet kept")
	h.ok(w.camps[0].pop == false and w.camps[0].cd == 60.0 and w.camps[0].alarm == 0.0, "camp reset pop/cd/alarm")
	h.ok(w.camps[1].pop == false and w.camps[1].cd == 60.0 and w.camps[1].alarm == 0.0, "camp 1 reset")

	# teleport
	P.fly = true
	P.vel = Vector3(3, 4, 5)
	h.eq(Adm.run_cmd(w, "/teleport goblin_camp"), "Teletransportado", "/teleport goblin_camp")
	var c0: Dictionary = w.camps[0]
	h.near(P.pos.x, c0.x + sin(c0.ga) * (c0.R + 12), 1e-4, "camp 0 x = x+sin(ga)*(R+12)")
	h.near(P.pos.z, c0.z + cos(c0.ga) * (c0.R + 12), 1e-4, "camp 0 z")
	h.near(P.pos.y, w.ground_at(P.pos.x, P.pos.z, Terrain.ground(P.pos.x, P.pos.z) + 30) + 0.1, 1e-4, "y = groundAt(x,z,ground+30)+.1")
	h.eq(P.fly, false, "tp stops flying")
	h.eq(P.vel, Vector3.ZERO, "tp zeroes velocity")
	Adm.run_cmd(w, "/tp goblin_city")
	var c1: Dictionary = w.camps[1]
	h.near(P.pos.x, c1.x + sin(c1.ga) * (c1.R + 12), 1e-4, "goblin_city → camp 1")
	Adm.run_cmd(w, "/tp aldea")
	h.ok(P.pos.x == 34.0 and P.pos.z == 65.0, "aldea → village +4,+5")
	Adm.run_cmd(w, "/tp santuario")
	h.ok(P.pos.x == 0.0 and P.pos.z == 8.0, "santuario → 0,8")
	Adm.run_cmd(w, "/tp dragon")
	h.ok(P.pos.x == -164.0 and P.pos.z == 150.0, "dragon → wyvern lair x+36")
	Adm.run_cmd(w, "/tp alfa")
	h.ok(P.pos.x == 156.0 and P.pos.z == 200.0, "alfa lair")
	Adm.run_cmd(w, "/tp 12.5 -40")
	h.ok(P.pos.x == 12.5 and P.pos.z == -40.0, "coordinates")
	Adm.run_cmd(w, "/tp 9999 -9999")
	h.ok(P.pos.x == Terrain.HALF - 15 and P.pos.z == -Terrain.HALF + 15, "coordinates clamped to ±(HALF-15)")
	h.eq(Adm.run_cmd(w, "/tp nowhere"), "Lugares: goblin_camp, goblin_city, orcos, elfos, elfos_oscuros, enanos, mercado, mercado2, aldea, santuario, alfa, titan, wyvern, o coordenadas x z", "unknown place")
	h.eq(Adm.run_cmd(w, "/tp 5"), "Lugares: goblin_camp, goblin_city, orcos, elfos, elfos_oscuros, enanos, mercado, mercado2, aldea, santuario, alfa, titan, wyvern, o coordenadas x z", "one coordinate is not enough")
	var we = World.new()
	h.ok(Adm.run_cmd(we, "/tp goblin_city").begins_with("Lugares:"), "no camps → error")
	# tp while mounted dismounts
	var wm = mk_world()
	var mnt: Dictionary = Mobs.mk_mob(wm, "lobo", 1, 8)
	mnt.tame = true
	mnt.ridden = true
	wm.P.mount = {"id": mnt.id, "kind": "lobo"}
	Adm.run_cmd(wm, "/tp aldea")
	h.eq(wm.P.mount, null, "tp dismounts")
	h.eq(mnt.ridden, false, "mount released")

	# setrarity
	h.eq(Adm.run_cmd(w, "/setrarity mítico"), "Rareza fijada: " + String(Ref.t("RARS")[5].n), "/setrarity mítico")
	h.eq(P.adm.rar, 5, "rar 5")
	h.eq(Adm.run_cmd(w, "/setrarity legendary"), "Rareza fijada: Legendario", "english alias")
	h.eq(Adm.run_cmd(w, "/setrarity foo"), "Rarezas: comun, poco_comun, raro, epico, legendario, mitico, unico, auto", "bad rarity")
	h.eq(P.adm.rar, 4, "unchanged after bad rarity")
	h.eq(Adm.run_cmd(w, "/setrarity"), "Rareza aleatoria", "/setrarity → auto")
	h.eq(P.adm.rar, -1, "rar -1")

	# fusion
	var FEL: Dictionary = Ref.t("FEL")
	var els: Array = FEL.keys()
	P.hand = "arma"
	P.eq.arma = "katana"
	P.fus = {}
	var fm := Adm.run_cmd(w, "/fusion test")
	h.eq(P.fus.katana, {"e": els[0], "r": 3, "lv": 3}, "first fusion = first element, r 3, lv 3")
	h.eq(fm, "Katana + %s (%s, nv 3): %s" % [FEL[els[0]].n, Ref.t("RARS")[3].n, FEL[els[0]].d], "fusion message")
	Adm.run_cmd(w, "/setrarity unico")
	Adm.run_cmd(w, "/fusion")
	h.eq(P.fus.katana, {"e": els[1], "r": 5, "lv": 3}, "next element, rarity min(5, rar)")
	P.hand = "baculo"
	Adm.run_cmd(w, "/fusion")
	h.ok(P.fus.has(P.eq.baculo), "fusion applies to the staff when it is in hand")
	for i in els.size():
		Adm.run_cmd(w, "/fusion")
	P.hand = "arma"
	Adm.run_cmd(w, "/setrarity auto")
	P.eq.arma = null
	h.eq(Adm.run_cmd(w, "/fusion"), "Equipa un arma primero", "fusion without weapon")
	P.eq.arma = "katana"

	# build
	h.eq(Adm.run_cmd(w, "/build unlockall"), "Construcción y fabricación gratis activadas", "/build unlockall on")
	h.eq(P.adm.free, true, "free on")
	h.eq(Adm.run_cmd(w, "/build unlockall"), "Construcción gratis desactivada", "/build unlockall off")
	h.eq(Adm.run_cmd(w, "/build"), "Uso: /build unlockall", "/build usage")

	# ai
	h.eq(Adm.run_cmd(w, "/ai off"), "IA de criaturas desactivada", "/ai off")
	h.eq(P.adm.noai, true, "noai")
	h.eq(Adm.run_cmd(w, "/ia"), "IA de criaturas activada", "/ia toggles")
	h.eq(Adm.run_cmd(w, "/ai on"), "IA de criaturas activada", "/ai on")

	# dmg
	h.eq(Adm.run_cmd(w, "/dmg 5"), "Multiplicador de daño ×5", "/dmg 5")
	h.near(P.adm.dm, 5.0, 1e-12, "dm 5")
	h.eq(Adm.run_cmd(w, "/damage 2.5"), "Multiplicador de daño ×2.5", "/damage 2.5")
	h.eq(Adm.run_cmd(w, "/dmg 0.01"), "Multiplicador de daño ×0.1", "clamp .1")
	h.eq(Adm.run_cmd(w, "/dmg 1000"), "Multiplicador de daño ×100", "clamp 100")
	h.eq(Adm.run_cmd(w, "/dmg x"), "Multiplicador de daño ×1", "NaN → 1")

	# weather
	h.eq(Adm.run_cmd(w, "/weather storm"), "Clima: tormenta eléctrica", "/weather storm")
	var wx := Wx.state(w)
	h.ok(wx.on and wx.t == 180.0 and wx.w == 1.0, "storm: on, t 180, w 1")
	h.ok(float(wx.sev) >= Wx.SEV_STORM, "storm: severe front")
	h.eq(Adm.run_cmd(w, "/clima despejado"), "Clima: despejado", "/clima despejado")
	h.ok(not wx.on and wx.t == 240.0, "clear: off, t 240")
	wx.w = 0.0
	h.eq(Adm.run_cmd(w, "/weather rain"), "Clima: lluvia", "/weather rain")
	h.ok(wx.on and wx.t == 180.0 and wx.w == 0.0, "rain: on, t 180, w unchanged")
	h.eq(Adm.run_cmd(w, "/clima niebla"), "Clima: niebla", "/clima niebla")
	h.ok(not wx.on and float(wx.fog_hold) > 0.0, "fog: dry, mist held")
	h.eq(Adm.run_cmd(w, "/weather sand"), "Clima: tormenta de arena", "/weather sand")
	h.eq(Adm.run_cmd(w, "/weather tornado"), "Clima: tornado", "/weather tornado")
	h.ok(wx.tor != null, "tornado spawned")
	h.eq(Adm.run_cmd(w, "/clima granizo"), "Clima: granizo", "/clima granizo")
	h.eq(Adm.run_cmd(w, "/weather wind"), "Clima: viento fuerte", "/weather wind")

	# time
	h.eq(Adm.run_cmd(w, "/time night"), "Es de noche", "/time night")
	h.near(w.day_t, 0.85, 1e-12, "dayT .85")
	h.eq(w.is_night(), true, "is night")
	h.eq(Adm.run_cmd(w, "/hora dia"), "Es de día", "/hora → day")
	h.near(w.day_t, 0.38, 1e-12, "dayT .38")
	h.eq(Adm.run_cmd(w, "/time noche"), "Es de noche", "noche")

	# testarena
	var wa = mk_world()
	wa.P.lvl = 7
	wa.P.hp = 5.0
	h.eq(Adm.run_cmd(wa, "/testarena"), "Arena de pruebas: 6 goblins de nivel 7 a tu alrededor", "/testarena")
	h.ok(wa.P.pos.x == 0.0 and wa.P.pos.z == Terrain.PLAZA + 22, "teleported to 0, PLAZA+22")
	h.eq(wa.ents.size(), 6, "6 goblins")
	var ok_a := true
	for o in wa.ents:
		var d := Vector2(o.pos.x - wa.P.pos.x, o.pos.z - wa.P.pos.z).length()
		ok_a = ok_a and Adm.GOBS.has(o.kind) and o.lvl == 7 and d >= 14 - 1e-6 and d <= 19 + 1e-6
	h.ok(ok_a, "arena goblins: GOBS kinds, level 7, 14-19 m")
	h.near(wa.P.hp, wa.P.mhp(), 1e-9, "arena heals")

	# invasion
	var wi = mk_world()
	wi.P.lvl = 3
	h.eq(Adm.run_cmd(wi, "/invasion"), "Oleada de 8 goblins de nivel 3", "/invasion")
	h.eq(wi.ents.size(), 8, "8 goblins")
	var ok_i := true
	for o in wi.ents:
		var d := Vector2(o.pos.x - wi.P.pos.x, o.pos.z - wi.P.pos.z).length()
		ok_i = ok_i and o.angry == 60.0 and o.lvl == 3 and d >= 32 - 1e-6 and d <= 37 + 1e-6
	h.ok(ok_i, "invasion goblins angry 60, level 3, 32-37 m")
	h.eq(wi.last_msg(), "¡Invasión goblin!", "invasion broadcast message")
	Adm.run_cmd(wi, "/moblevel 40")
	Adm.run_cmd(wi, "/invasion")
	h.eq(wi.ents[-1].lvl, 40, "invasion uses moblevel when set")

	# heal
	P.hp = 1.0
	P.mp = 2.0
	P.st = 3.0
	P.food = 4.0
	P.water = 5.0
	h.eq(Adm.run_cmd(w, "/curar"), "Curado", "/curar")
	h.ok(P.hp == P.mhp() and P.mp == P.mmp() and P.st == 100.0 and P.food == 100.0 and P.water == 100.0, "heal restores all")

	# unknown
	h.eq(Adm.run_cmd(w, "/foo"), "Comando desconocido. Escribe /help", "unknown command")
	h.eq(Adm.run_cmd(w, "/GOD"), "Invulnerabilidad activada", "command name normalized (upper case)")
	h.ok(Adm.log_lines(w).size() <= 120, "log capped at 120")
	h.finished = true


func _test_spider_queen(h) -> void:
	var w = mk_world()
	var base = mk_world()
	Adm.run_cmd(w, "/moblevel 150")
	Adm.run_cmd(w, "/setrarity comun")
	for alias in ["arana", "araña", "reina_arana", "reina_araña", "aranareina"]:
		var n: int = w.ents.size()
		h.eq(Adm.run_cmd(w, "/spawn boss " + alias), "Jefe invocado: Reina Araña", "Alias " + alias)
		h.eq(w.ents.size(), n + 1, "Aparece una criatura con " + alias)
		var reina: Dictionary = w.ents.back()
		h.eq(reina.kind, "arana", "Tipo de la Reina Araña")
		h.ok(reina.get("dboss", false) and not reina.has("dg"), "Jefa de mazmorra en el mundo abierto")
		h.eq(Mazmorras.ent_name(reina), "Reina Araña", "Nombre sobre la criatura")
		h.eq(reina.rar, 6, "Rareza única")
		h.eq(reina.lvl, 18, "Nivel de la mazmorra")
		h.ok(reina.hp == 1780.0 and reina.max == 1780.0, "Vida de la mazmorra")
		var arana := Mobs.mk_mob(base, "arana", reina.pos.x, reina.pos.z, reina.id, {"lvl": 18, "rar": 6})
		h.near(reina.vscale, arana.vscale * 1.3, 1e-6, "Escala visual de la jefa")
	Adm.run_cmd(w, "/spawn boss reina")
	h.eq(w.ents.back().kind, "elfo_rey", "El alias reina invoca a la reina elfa")
