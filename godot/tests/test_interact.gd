## interact.gd (mundo.html ~551-557 setRes/deplete/resTick, ~1595-1640 findTarget/tLabel/interact/USE/eat,
## ~1657-1680 quest window). Part 1 uses an empty World with hand-placed trees/rocks/bushes/cacti/fires
## (same dict shape and collider kind as worldgen.gd) and goes through w.interact() → pets.interact →
## interact_other. Part 2 uses the seeded world: village NPC/forja/arcana, quest accept/progress/turn-in,
## chest loot (randf seeded) and tunnels.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ia := preload("res://scripts/sim/interact.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


func run(h) -> void:
	gather_tests(h)
	water_fire_tests(h)
	eat_tests(h)
	seeded_tests(h)
	h.finished = true


## Dry spot with no water within 12 m.
func dry_spot() -> Vector2:
	for i in 400:
		var a := i * 0.7
		var r := 60.0 + i * 0.7
		var x := sin(a) * r
		var z := cos(a) * r
		var good := true
		for k in 12:
			var b := k * 0.5236
			if Terrain.ground(x + sin(b) * 12, z + cos(b) * 12) < 1.0 or Terrain.ground(x, z) < 1.0:
				good = false
		if good:
			return Vector2(x, z)
	return Vector2(80, 80)


func new_world() -> Object:
	var w = World.new()
	w.spawning = false
	return w


func place(w, x: float, z: float, face_x: float, face_z: float) -> void:
	w.P.pos = Vector3(x, Terrain.ground(x, z), z)
	w.P.yaw = atan2(face_x - x, face_z - z)


## Puts the player 0.6 m from the collider edge, facing it.
func place_at(w, o: Dictionary, r: float) -> void:
	var a := 1.1
	var x: float = o.x - sin(a) * (r + 0.6)
	var z: float = o.z - cos(a) * (r + 0.6)
	place(w, x, z, o.x, o.z)


func hit(w) -> void:
	w.P.gather_cd = 0.0
	w.interact()


func gather_tests(h) -> void:
	var w = new_world()
	var s := dry_spot()
	# --- tree (worldgen shape: hp 4, col r = .35*s, t 'tree')
	var tr := {"x": s.x, "z": s.y, "h": Terrain.height(s.x, s.y), "s": 1.0, "k": 0, "removed": false, "hp": 4}
	w.trees.append(tr)
	tr.col = w.cols.add_col(tr.x, tr.z, 0.35, "tree", 0)
	place_at(w, tr, 0.35)
	var tg = Ia.find_target(w)
	h.eq(tg.k if tg else "", "tree", "tree is the target")
	h.eq(Ia.prompt_for(w), "[E] Talar árbol", "tree prompt (LABEL.tree)")
	w.interact()
	h.eq(w.P.inv.madera, 2, "chop 1: +2 madera")
	h.eq(int(tr.hp), 3, "chop 1: tree hp 4→3")
	h.eq(w.last_msg(), "+2 Madera", "chop message")
	h.eq(w.P.xp, 2, "chop gives 2 XP")
	h.near(w.P.gather_cd, 0.4, 1e-9, "gatherCd .4")
	h.eq(w.P.q.n, 2, "quest 'Primeros pasos' counts gathered madera")
	w.interact() # still on cooldown: nothing
	h.eq(w.P.inv.madera, 2, "no chop while gatherCd > 0")
	hit(w)
	hit(w)
	h.eq(w.P.inv.madera, 6, "chop 3: 6 madera")
	h.eq(tr.removed, false, "tree still standing after 3 hits")
	hit(w)
	h.eq(w.P.inv.madera, 10, "4th chop fells the tree: +2 +2 bonus")
	h.eq(tr.removed, true, "tree removed")
	h.eq(tr.col.off, true, "tree collider off")
	h.eq(int(tr.hp), 4, "setRes resets hp to 4")
	h.eq(w.last_msg(), "¡Árbol talado! +4 Madera", "felled message")
	h.eq(w.P.q.n, 8, "quest counts only the +2 per hit (8/10)")
	h.ok(Ia.find_target(w) == null or Ia.find_target(w).k != "tree", "felled tree is no longer a target")
	# respawn: RESP.tree = 180 s, checked once per second
	for i in 179:
		Ia.update(w, 1.0)
	h.eq(tr.removed, true, "tree still gone after 179 s")
	Ia.update(w, 1.0)
	Ia.update(w, 1.0)
	h.eq(tr.removed, false, "tree back after 180 s")
	h.eq(tr.col.off, false, "tree collider back on")
	hit(w)
	h.eq(w.P.inv.madera, 12, "respawned tree can be chopped")
	h.eq(w.P.q.done, true, "10 madera gathered → quest done")

	# --- iron ore rock
	var w2 = new_world()
	var rk := {"x": s.x, "z": s.y, "s": 1.2, "ore": "hierro", "removed": false, "hp": 4}
	w2.rocks.append(rk)
	rk.col = w2.cols.add_col(rk.x, rk.z, 1.2 * 0.9, "rock", 0)
	place_at(w2, rk, 1.08)
	h.eq(Ia.prompt_for(w2), "[E] Picar hierro", "ore rock prompt")
	var a0: int = w2.rnd.a
	w2.interact()
	h.eq(w2.P.inv.piedra, 2, "ore rock: +2 piedra")
	h.eq(w2.P.inv.hierro, 1, "ore rock: +1 hierro")
	h.eq(w2.last_msg(), "+2 Piedra · +1 Hierro", "ore message")
	h.eq(w2.rnd.a, a0, "ore rock draws no rnd()")
	for i in 3:
		hit(w2)
	h.eq(w2.P.inv.piedra, 10, "4 hits: 8 + 2 bonus piedra")
	h.eq(w2.P.inv.hierro, 4, "4 hits: 4 hierro")
	h.eq(w2.last_msg(), "¡Roca rota! +4 Piedra", "rock broken message")
	h.eq(rk.removed, true, "rock removed")
	for i in 239:
		Ia.update(w2, 1.0)
	h.eq(rk.removed, true, "rock still gone at 239 s")
	Ia.update(w2, 1.0)
	Ia.update(w2, 1.0)
	h.eq(rk.removed, false, "rock back after 240 s (RESP.rock)")

	# --- plain rock: 12 % crystal from the world rnd stream
	var w3 = new_world()
	var r2 := {"x": s.x, "z": s.y, "s": 1.2, "ore": null, "removed": false, "hp": 4}
	w3.rocks.append(r2)
	r2.col = w3.cols.add_col(r2.x, r2.z, 1.08, "rock", 0)
	place_at(w3, r2, 1.08)
	h.eq(Ia.prompt_for(w3), "[E] Picar roca", "plain rock prompt")
	var expect_cr := 0
	for i in 4:
		var m := JS.mulberry(0)
		m.a = w3.rnd.a
		var cr := m.next() < 0.12
		hit(w3)
		if cr:
			expect_cr += 1
		if i < 3:
			h.eq(w3.last_msg(), "+2 Piedra · +1 Cristal" if cr else "+2 Piedra", "plain rock hit %d message" % i)
	h.eq(w3.P.inv.cristal, expect_cr, "crystals match rnd()<.12 draws")
	h.eq(w3.P.inv.piedra, 10, "plain rock total piedra")

	# --- bush
	var w4 = new_world()
	var b := {"x": s.x, "z": s.y, "removed": false}
	w4.bushes.append(b)
	b.col = w4.cols.add_col(b.x, b.z, 0.7, "bush", 0, true)
	place_at(w4, b, 0.7)
	h.eq(Ia.prompt_for(w4), "[E] Recoger bayas", "bush prompt")
	w4.interact()
	h.eq(w4.P.inv.bayas, 3, "bush: +3 bayas")
	h.eq(w4.last_msg(), "+3 Bayas", "bush message")
	h.eq(b.removed, true, "bush emptied at once")
	h.eq(b.col.off, true, "bush collider off")
	h.eq(w4.P.xp, 2, "bush gives 2 XP")
	for i in 119:
		Ia.update(w4, 1.0)
	h.eq(b.removed, true, "bush empty at 119 s")
	Ia.update(w4, 1.0)
	Ia.update(w4, 1.0)
	h.eq(b.removed, false, "bush refilled after 120 s (RESP.bush)")

	# --- cactus
	var w5 = new_world()
	var c := {"x": s.x, "z": s.y, "s": 1.0}
	w5.cacti.append(c)
	w5.cols.add_col(c.x, c.z, 0.4, "cactus", 0)
	place_at(w5, c, 0.4)
	h.eq(Ia.prompt_for(w5), "[E] Beber del cactus", "cactus prompt")
	w5.P.water = 50.0
	w5.interact()
	h.near(w5.P.water, 68.0, 1e-9, "cactus: +18 water")
	h.near(w5.P.gather_cd, 2.0, 1e-9, "cactus: gatherCd 2")
	h.eq(w5.last_msg(), "Bebes el agua del cactus", "cactus message")
	h.eq(w5.P.xp, 0, "cactus gives no XP")
	w5.P.water = 95.0
	hit(w5)
	h.near(w5.P.water, 100.0, 1e-9, "cactus water clamps at 100")


func water_fire_tests(h) -> void:
	# --- water: find a spot whose ground is below -.2
	var w = new_world()
	var found := false
	for i in 4000:
		var x := -500.0 + (i % 64) * 16.0
		var z := -500.0 + int(i / 64) * 16.0
		if Terrain.ground(x, z) < -0.5:
			w.P.pos = Vector3(x, 0, z)
			found = true
			break
	h.ok(found, "found a water spot")
	h.eq(Ia.prompt_for(w), "[E] Beber agua", "water prompt")
	w.P.water = 40.0
	w.interact()
	h.near(w.P.water, 70.0, 1e-9, "drink: +30 water")
	h.eq(w.last_msg(), "Has bebido agua", "drink message")
	w.P.water = 90.0
	hit(w)
	h.near(w.P.water, 100.0, 1e-9, "drink clamps at 100")
	var s := dry_spot()
	place(w, s.x, s.y, s.x, s.y + 1)
	h.eq(Ia.find_target(w), null, "no target on dry empty ground")
	w.P.swim = true
	h.eq(Ia.find_target(w).k, "water", "swimming → water target")
	w.P.swim = false

	# --- campfire
	var f := {"x": s.x + 1.5, "y": Terrain.ground(s.x, s.y), "z": s.y}
	w.fires.append(f)
	h.eq(Ia.prompt_for(w), "[E] Descansar junto al fuego", "fire prompt without meat")
	w.P.inv.carne = 3
	h.eq(Ia.prompt_for(w), "[E] Asar carne", "fire prompt with meat")
	hit(w)
	h.eq(w.P.inv.asado, 3, "fire roasts all meat")
	h.eq(w.P.inv.carne, 0, "meat consumed")
	h.eq(w.last_msg(), "Has asado 3 de carne · reapareces aquí", "roast message")
	h.eq(w.P.spawn, [f.x, f.y, f.z], "fire sets spawn point")
	hit(w)
	h.eq(w.last_msg(), "Reaparecerás junto a esta hoguera", "rest message")


func eat_tests(h) -> void:
	var w = new_world()
	var P = w.P
	Ia.eat(w)
	h.eq(w.last_msg(), "No tienes comida: recoge bayas o caza", "eat with no food")
	P.food = 20.0 # comida de ahora (inventory_ops.gd): asado +60/+20, bayas +10, carne fresca +22/+4
	P.hp = 60.0
	P.inv.asado = 1
	P.inv.bayas = 1
	P.inv.carne = 1
	Ia.eat(w)
	h.near(P.food, 80.0, 1e-9, "asado: +60 de hambre")
	h.near(P.hp, 80.0, 1e-9, "asado: +20 de vida")
	h.eq(w.last_msg(), "Comes carne asada", "asado message")
	h.eq(P.inv.asado, 0, "asado eaten first")
	P.water = 50.0
	Ia.eat(w)
	h.near(P.food, 90.0, 1e-9, "bayas: +10 food")
	h.near(P.water, 55.0, 1e-9, "bayas: +5 water")
	h.eq(w.last_msg(), "Comes bayas", "bayas message")
	Ia.eat(w)
	h.near(P.food, 100.0, 1e-9, "carne: +22 de hambre, tope 100")
	h.near(P.hp, 84.0, 1e-9, "carne fresca: +4 de vida")
	h.eq(w.last_msg(), "Carne cruda… mejor ásala en una hoguera", "carne message")
	P.hp = 3.0
	P.inv.carne = 1
	Ia.eat(w)
	h.near(P.hp, 7.0, 1e-9, "carne fresca con poca vida: +4")
	# potions (key T)
	Ia.use_item(w, "pocion")
	h.eq(w.last_msg(), "No tienes pociones", "no potion message")
	P.inv.pocion = 2
	P.hp = 30.0
	Ia.use_item(w, "pocion")
	h.near(P.hp, 80.0, 1e-9, "pocion: +50 hp")
	h.eq(w.last_msg(), "Poción de vida: +50 de vida", "pocion message")
	Ia.use_item(w, "pocion")
	h.near(P.hp, 100.0, 1e-9, "pocion clamps to MHP")
	h.eq(P.inv.pocion, 0, "potions consumed")
	P.mp = 10.0
	P.inv.elixir = 1
	Ia.use_item(w, "elixir")
	h.near(P.mp, P.mmp(), 1e-9, "elixir fills mana")
	h.near(P.elix_t, 40.0, 1e-9, "elixir: elixT 40")
	P.inv.nucleo = 1
	Ia.use_item(w, "nucleo")
	h.near(P.mhp(), 125.0, 1e-9, "nucleo: +25 max hp")
	h.near(P.hp, 125.0, 1e-9, "nucleo: hp to new max")
	# equip from bag
	P.inv.espada = 1
	Ia.use_item(w, "espada")
	h.eq(P.eq.arma, "espada", "equip espada")
	h.eq(P.inv.katana, 1, "old katana back in the bag")
	h.eq(P.inv.espada, 0, "espada left the bag")
	h.eq(w.last_msg(), "Equipado: " + Ref.item_name("espada"), "equip message")
	Ia.unequip(w, "arma")
	h.eq(P.eq.arma, null, "unequip")
	h.eq(P.inv.espada, 1, "unequipped to bag")
	h.eq(w.last_msg(), "Te quitas: " + Ref.item_name("espada"), "unequip message")
	P.dead = 1.0
	P.inv.pocion = 1
	Ia.use_item(w, "pocion")
	h.eq(P.inv.pocion, 1, "no item use while dead")


func seeded_tests(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	w.spawning = false
	var P = w.P
	var V: Dictionary = w.village
	# --- Maestra Ilia: accept / progress / turn in
	place(w, V.nx + 1.0, V.nz, V.nx, V.nz)
	h.eq(Ia.find_target(w).k, "npc", "NPC target near Maestra Ilia")
	h.eq(Ia.prompt_for(w), "[E] Hablar con la Maestra Ilia", "NPC prompt")
	w.interact()
	h.eq(Ia.ui(w), "quest", "quest window open")
	h.eq(w.ui_open, true, "uiOpen")
	var qv: Dictionary = w.get_meta("quest_view")
	h.eq(qv.t, "Primeros pasos", "first quest title")
	h.eq(qv.greet, "«Bienvenida, aprendiz. Este mundo está lleno de peligros… y de maravillas. Empieza por lo básico.»", "welcome line")
	h.eq(qv.progress, "Progreso: 0/10", "progress 0/10")
	h.eq(qv.reward, "Recompensa: 60 XP · 2 poción de vida", "reward line")
	h.eq(qv.footer, "Misión 1 de 13", "footer")
	var hp0: float = P.hp
	P.gather_cd = 0.0
	w.interact()
	h.eq(P.gather_cd, 0.0, "interact ignored while a window is open")
	Ia.close_ui(w)
	h.eq(w.ui_open, false, "quest window closed")
	Combat.q_event(w, "gather", "madera", 6)
	Combat.q_event(w, "gather", "piedra", 6)
	h.eq(P.q.n, 6, "only madera counts")
	Combat.q_event(w, "gather", "madera", 6)
	h.eq(P.q.n, 10, "progress capped at n")
	h.eq(P.q.done, true, "quest done")
	hit(w)
	qv = w.get_meta("quest_view")
	h.eq(qv.greet, "«¡Lo has conseguido! Toma tu recompensa, te la has ganado.»", "done line")
	h.eq(qv.can_turn_in, true, "turn-in button shown")
	var xp0: int = P.xp
	Ia.quest_turn_in(w)
	h.eq(P.inv.pocion, 2, "reward: 2 pociones")
	h.eq(P.lvl * 100000 + P.xp, 1 * 100000 + xp0 + 60, "reward: 60 XP (no level up)")
	h.eq(P.q.i, 1, "next quest")
	h.eq(Ia.ui(w), "quest", "window re-opened after turn in")
	qv = w.get_meta("quest_view")
	h.eq(qv.t, "Un fuego para el campamento", "second quest shown")
	h.eq(qv.greet, "«Sigue así. El mundo necesita magos valientes.»", "follow-up line")
	Ia.close_ui(w)
	h.ok(P.hp == hp0, "hp untouched")
	# --- forja / mesa arcana
	place(w, V.fx + 2.5, V.fz, V.fx, V.fz)
	h.eq(Ia.prompt_for(w), "[E] Usar la forja", "forge prompt")
	hit(w)
	h.eq(Ia.ui(w), "inv", "forge opens the inventory")
	Ia.close_ui(w)
	place(w, V.ax + 2.0, V.az, V.ax, V.az)
	h.eq(Ia.prompt_for(w), "[E] Usar la mesa arcana (hechizos)", "arcana prompt")
	hit(w)
	h.eq(Ia.ui(w), "inv", "arcana opens the inventory")
	h.eq(w.get_meta("iv_tab"), "craft", "arcana switches to the craft tab")
	Ia.close_ui(w)
	# --- chest (Math.random → randf, seeded here)
	var c: Dictionary = w.chests[0]
	place(w, c.x + 1.5, c.z, c.x, c.z)
	P.pos.y = c.y
	w.set_meta("now_ms", 1.0e12)
	h.eq(Ia.prompt_for(w), "[E] Abrir cofre", "chest prompt")
	var inv0: Dictionary = P.inv.duplicate()
	seed(4242)
	var exp: Dictionary = {}
	var parts: Array = []
	for k in 3:
		var e: Array = Ia.CHEST_POOL[int(randf() * Ia.CHEST_POOL.size())]
		var n: int = int(e[1]) + int(randf() * (int(e[2]) - int(e[1]) + 1))
		exp[e[0]] = exp.get(e[0], 0) + n
		parts.append("%d %s" % [n, Ref.item_name(e[0]).to_lower()])
	seed(4242)
	xp0 = P.xp
	var lv0: int = P.lvl
	hit(w)
	for k in exp:
		h.eq(P.inv[k] - inv0[k], exp[k], "chest loot " + k)
	h.eq(w.last_msg(), "Cofre: " + ", ".join(parts), "chest message")
	h.eq(P.xp - xp0 if P.lvl == lv0 else 40, 40, "chest gives 40 XP")
	h.eq(float(P.chest[int(c.i)]), 1.0e12 + 900000.0, "chest refills in 15 min")
	h.eq(c.open, true, "chest lid open")
	h.eq(Ia.prompt_for(w), "[E] Cofre vacío (vuelve en 15 min)", "empty chest prompt")
	hit(w)
	h.eq(w.last_msg(), "Este cofre está vacío por ahora", "empty chest message")
	w.set_meta("now_ms", 1.0e12 + 900001.0)
	h.eq(Ia.prompt_for(w), "[E] Abrir cofre", "chest ready again after 15 min")
	# --- tunnel via E
	if w.tunnels.size() >= 2:
		var tn: Dictionary = w.tunnels[0]
		var nx: Dictionary = w.tunnels[1]
		place(w, tn.ex, tn.ez, tn.x, tn.z)
		h.eq(Ia.prompt_for(w), "[E] Entrar en el túnel y escapar", "tunnel prompt")
		hit(w)
		h.near(P.pos.x, nx.ex, 1e-4, "tunnel exit x (Vector3 is float32)")
		h.near(P.pos.z, nx.ez, 1e-4, "tunnel exit z (Vector3 is float32)")
		h.eq(w.last_msg(), "Sales por el %s: tus perseguidores te pierden el rastro" % String(nx.n).to_lower(), "tunnel message")
	else:
		h.ok(false, "seeded world has >= 2 tunnels")
	# --- seeded tree in the world arrays
	var ti := -1
	for i in w.trees.size():
		var t: Dictionary = w.trees[i]
		if t.removed:
			continue
		var lone := true
		for o in w.cols.near_cols(t.x, t.z):
			if o != t.col and not o.off and JS.hypot(o.x - t.x, o.z - t.z) < 5:
				lone = false
		if lone and Terrain.ground(t.x, t.z) > 1:
			ti = i
			break
	h.ok(ti >= 0, "found a lone seeded tree")
	if ti >= 0:
		var t: Dictionary = w.trees[ti]
		place_at(w, t, t.col.r)
		var tg = Ia.find_target(w)
		h.eq(tg.k if tg else "", "tree", "seeded tree targeted")
		h.eq(int(tg.o.i) if tg else -1, ti, "seeded tree index")
		var m0: int = P.inv.madera
		for k in 4:
			hit(w)
		h.eq(P.inv.madera - m0, 10, "seeded tree: 10 madera")
		h.eq(t.removed, true, "seeded tree felled")
