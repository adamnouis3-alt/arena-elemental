## Física nueva (no está en la referencia): cimas de rocas y postes (collision.gd top_at / stand_at), escalón al
## andar, daño por caída y vadeo (player_sim.gd), botín que salta, rebota, rueda y flota (physics_props.gd),
## vuelo del cadáver (game/ragdoll.gd), borlas con muelle (game/spring_chain.gd, weapon_look.gd) y muelles del
## pelo y la ropa del VRM (hero_vrm.gd tune_springs).
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Phys := preload("res://scripts/sim/physics_props.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Ragdoll := preload("res://scripts/game/ragdoll.gd")
const Spring := preload("res://scripts/game/spring_chain.gd")

const DT := 1.0 / 60.0

var spot := Vector2.ZERO # llano y seco
var sdir := Vector2(0, 1)
var lake := Vector2.INF # agua honda


func run(h) -> void:
	_find_spots(h)
	_tops(h)
	_stand_on_rock(h)
	_step_up(h)
	_fall_damage(h)
	_wade(h)
	_loot(h)
	_loot_water(h)
	_ragdoll(h)
	_spring(h)
	_weapon_tassel(h)
	_vrm_springs(h)
	_flight_rules(h)
	_jump_buffer(h)
	h.finished = true


## Volar solo con Botas de levitación o el Hechizo de vuelo (flight.gd).
func _flight_rules(h) -> void:
	var Ref = load("res://scripts/data/ref_data.gd")
	var Inv = load("res://scripts/sim/inventory_ops.gd")
	var Flight = load("res://scripts/sim/flight.gd")
	h.ok(Ref.t("ITEMS").has("botas_lev") and Ref.t("EQUIP").botas_lev.s == "botas", "Botas de levitación: objeto de la ranura botas")
	h.ok(Ref.t("USE").has("h_vuelo"), "Hechizo de vuelo: se puede leer")
	h.ok((Ref.t("RECIPES") as Array).any(func(r): return r.k == "botas_lev" and r.get("st") == "arcana"), "receta de las botas en la mesa arcana")
	h.ok((Ref.t("RECIPES") as Array).any(func(r): return r.k == "h_vuelo"), "receta del hechizo")
	# sin nada: ni G ni el triple salto vuelan
	var w = fresh()
	w.playing = true
	var P = w.P
	PlayerSim.set_fly(w, true)
	h.eq(P.fly, false, "sin botas ni hechizo: G no vuela")
	h.eq(w.last_msg(), Flight.NEED_MSG, "aviso de lo que hace falta para volar")
	PlayerSim.jump_press(w, 1000.0)
	step(w, 8)
	PlayerSim.jump_press(w, 1300.0)
	step(w, 5)
	PlayerSim.jump_press(w, 1600.0)
	h.eq(P.fly, false, "sin botas: el tercer salto no vuela")
	# con las botas: vuela y gasta maná
	w = fresh()
	w.playing = true
	P = w.P
	P.inv["botas_lev"] = 1
	Inv.equip(w, "botas_lev")
	h.eq(P.eq.botas, "botas_lev", "botas equipadas")
	h.near(P.spd_mul(), 1.15, 1e-6, "las botas de levitación también dan +15 % de velocidad")
	P.pos.y += 20.0
	PlayerSim.set_fly(w, true)
	h.eq(P.fly, true, "con botas: vuela")
	var mp0: float = P.mp
	step(w, 60)
	h.ok(P.mp < mp0 - 3.0, "con botas: volar gasta maná (%.1f → %.1f)" % [mp0, P.mp])
	# quitarse las botas en el aire: deja de volar y cae despacio, sin daño
	P.pos.y = Terrain.ground(P.pos.x, P.pos.z) + 25.0
	Inv.unequip(w, "botas")
	step(w, 1)
	h.eq(P.fly, false, "sin botas en el aire: deja de volar")
	var vmin := 0.0
	for i in 600:
		step(w, 1)
		vmin = minf(vmin, P.vel.y)
		if P.on_ground:
			break
	h.ok(vmin >= Flight.FEATHER_VY - 0.01 or not P.on_ground, "caída lenta: nunca más de %.1f m/s (%.2f)" % [-Flight.FEATHER_VY, vmin])
	h.ok(P.on_ground, "llega al suelo")
	h.eq(P.hp, 100.0, "caída lenta: sin daño")
	# hechizo: vuela sin gastar maná y se acaba
	w = fresh()
	w.playing = true
	P = w.P
	P.inv["h_vuelo"] = 1
	h.ok(Inv.use_item(w, "h_vuelo"), "leer el hechizo")
	h.eq(int(P.inv["h_vuelo"]), 0, "el hechizo se gasta")
	h.ok(Flight.can_fly(P), "con el hechizo se puede volar")
	P.mp = 3.0 # aunque no quede maná
	PlayerSim.set_fly(w, true)
	h.eq(P.fly, true, "hechizo: vuela sin maná")
	step(w, 120)
	h.near(P.mp, 3.0, 1e-6, "hechizo: no gasta maná")
	P.set_meta("fly_t", Flight.WARN_T + 0.05)
	step(w, 6)
	h.ok(w.msgs.any(func(m): return str(m).find("se acaba") >= 0), "aviso antes de que se acabe")
	P.set_meta("fly_t", 0.01)
	step(w, 2)
	h.eq(P.fly, false, "se acaba el hechizo: deja de volar")
	h.ok(float(P.get_meta("feather_t", 0.0)) > 0.0, "y cae despacio")
	# poner P.fly a mano (admin, pruebas, red) no lo corta
	w = fresh()
	w.P.fly = true
	w.P.pos.y += 10.0
	step(w, 5)
	h.eq(w.P.fly, true, "P.fly puesto a mano: no lo corta flight.gd")


## Salto guardado: Espacio un instante antes de aterrizar salta al tocar el suelo.
func _jump_buffer(h) -> void:
	var w = fresh()
	w.playing = true
	var P = w.P
	P.pos.y += 0.4 # aterriza en ~0,1 s (dentro de JUMP_BUF)
	P.vel = Vector3(0, -3, 0)
	P.on_ground = false
	P.jumps = 1 # ya hizo el doble salto: la pulsación no hace nada en el aire
	PlayerSim.jump_press(w, 1000.0)
	h.eq(P.fly, false, "sin botas: no vuela")
	var jumped := false
	for i in 30:
		step(w, 1)
		if P.vel.y > 5.0:
			jumped = true
			break
	h.ok(jumped, "salto guardado: vuelve a saltar al aterrizar")
	# una pulsación demasiado pronto (0,5 s antes) no se guarda
	w = fresh()
	w.playing = true
	P = w.P
	P.pos.y += 6.0
	P.on_ground = false
	P.jumps = 1
	PlayerSim.jump_press(w, 1000.0)
	var again := false
	for i in 90:
		step(w, 1)
		if P.on_ground:
			break
	step(w, 2)
	again = P.vel.y > 5.0
	h.ok(not again and P.on_ground, "pulsado mucho antes: no salta solo")


func _find_spots(h) -> void:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 13:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.25 or Terrain.ground(px, pz) < 1.0:
				good = false
		if good:
			spot = Vector2(x, z)
			sdir = Vector2(sin(a), cos(a))
			break
	h.ok(spot != Vector2.ZERO, "sitio llano encontrado")
	for i in 3000:
		var a := i * 0.37
		var r := 40.0 + i * 0.9
		var x := sin(a) * r
		var z := cos(a) * r
		if Terrain.ground(x, z) < -2.5 and absf(x) < Terrain.HALF - 30 and absf(z) < Terrain.HALF - 30:
			lake = Vector2(x, z)
			break
	h.ok(lake != Vector2.INF, "agua honda encontrada")


func fresh() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	PlayerSim._last_space = -1e9
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.yaw = atan2(sdir.x, sdir.y)
	return w


func step(w, n: int) -> void:
	for i in n:
		w.sim(DT)


func _tops(h) -> void:
	var w = fresh()
	var c = w.cols
	var x := spot.x + sdir.x * 6
	var z := spot.y + sdir.y * 6
	var g := Terrain.ground(x, z)
	var post: Dictionary = c.add_col_h(x, z, 0.8, 1.2)
	h.near(c.top_at(x, z, g + 1.0), g + 1.2, 1e-4, "cima de un poste a 0,2 m de los pies: cuenta")
	h.eq(c.top_at(x, z, g), -1e9, "cima a 1,2 m por encima de los pies: no sube sola")
	h.near(c.stand_at(x + 0.5, z, g + 1.25), g + 1.2, 1e-4, "stand_at: encima del poste (dentro de su radio)")
	h.near(c.stand_at(x + 1.2, z, g + 1.25), Terrain.ground(x + 1.2, z), 1e-4, "fuera del radio: el terreno")
	h.near(c.ground_at(x, z, g + 1.25), maxf(g, -1e9), 1e-4, "ground_at no cambia (el resto del juego)")
	var tree: Dictionary = c.set_h(c.add_col(x + 20, z, 0.5, "tree", 0), 6.0)
	var gt := Terrain.ground(x + 20, z)
	h.eq(c.top_at(x + 20, z, gt + 6.0), -1e9, "los árboles no tienen cima donde ponerse")
	post.off = true
	h.eq(c.top_at(x, z, g + 1.0), -1e9, "círculo apagado (roca minada): sin cima")


func _stand_on_rock(h) -> void:
	var w = fresh()
	var P = w.P
	var x := spot.x + sdir.x * 3
	var z := spot.y + sdir.y * 3
	var g := Terrain.ground(x, z)
	var rock: Dictionary = w.cols.add_col(x, z, 1.2, "rock", 0)
	rock.h = 1.0 # como worldgen: altura de la roca sobre el terreno
	P.pos = Vector3(x, g + 3.0, z)
	P.on_ground = false
	P.vel = Vector3.ZERO
	step(w, 90)
	h.ok(P.on_ground, "cae y se queda de pie")
	h.near(P.pos.y, g + 1.0, 0.03, "de pie encima de la roca, no dentro")
	h.near(Vector2(P.pos.x, P.pos.z).distance_to(Vector2(x, z)), 0.0, 0.05, "no la escupe a un lado")
	h.eq(P.hp, 100.0, "3 m de caída no duelen")
	# andar hasta el borde y bajar (andar va a 1,15 m/s: 2 s pasan el radio de 1,2 m)
	w.input.fw = 1.0
	step(w, 120)
	w.input.fw = 0.0
	step(w, 30)
	h.ok(P.pos.y < g + 0.6, "al salir de la roca baja al suelo")


func _step_up(h) -> void:
	var w = fresh()
	var P = w.P
	var x := spot.x + sdir.x * 2.5
	var z := spot.y + sdir.y * 2.5
	var low: Dictionary = w.cols.add_col(x, z, 0.6, "rock", 0)
	low.h = 0.3
	w.input.fw = 1.0
	var over := false
	for i in 240: # andando (1,15 m/s) hasta pasar la roca a 2,5 m
		step(w, 1)
		over = over or P.pos.y > Terrain.ground(P.pos.x, P.pos.z) + 0.2
	h.ok(Vector2(P.pos.x - spot.x, P.pos.z - spot.y).dot(sdir) > 3.4, "un canto de 0,3 m se pasa andando (%.2f m)" % Vector2(P.pos.x - spot.x, P.pos.z - spot.y).dot(sdir))
	h.ok(over, "y se sube encima, no lo rodea")
	var w2 = fresh()
	var hi: Dictionary = w2.cols.add_col(x, z, 0.6, "rock", 0)
	hi.h = 1.2
	w2.input.fw = 1.0
	step(w2, 240)
	h.ok(w2.P.pos.y < Terrain.ground(w2.P.pos.x, w2.P.pos.z) + 0.2, "una roca de 1,2 m no se sube andando (hay que saltar o escalar)")


func _fall_damage(h) -> void:
	var w = fresh()
	var P = w.P
	h.eq(PlayerSim.fall_damage(w, 10.0), 0.0, "10 m/s: sin daño")
	h.eq(PlayerSim.fall_damage(w, PlayerSim.FALL_SAFE), 0.0, "justo en el límite: sin daño")
	h.near(PlayerSim.fall_damage(w, 20.0), 20.0, 1e-6, "20 m/s: (20 - 15) × 4 = 20")
	h.near(P.hp, 80.0, 1e-6, "vida 100 → 80")
	h.near(PlayerSim.fall_damage(w, 20.0, true), 10.0, 1e-6, "rodando: la mitad")
	P.adm.god = true
	h.eq(PlayerSim.fall_damage(w, 40.0), 0.0, "modo dios: nada")
	P.adm.god = false
	# caída real: 12 m ≈ 23 m/s → (23 - 15) × 4 ≈ 32
	var w2 = fresh()
	w2.P.pos.y += 12.0
	w2.P.on_ground = false
	for i in 300:
		step(w2, 1)
		if w2.P.on_ground:
			break
	h.ok(w2.P.hp < 75.0 and w2.P.hp > 60.0, "12 m de caída: unos 32 de daño (vida %.1f)" % w2.P.hp)
	# saltar (1,4 m) y doble salto no duelen
	var w3 = fresh()
	PlayerSim.jump_press(w3, 0.0)
	step(w3, 20)
	PlayerSim.jump_press(w3, 2000.0)
	step(w3, 120)
	h.eq(w3.P.hp, 100.0, "salto y doble salto: sin daño")


func _wade(h) -> void:
	h.eq(PlayerSim.wade_mul(0.0), 1.0, "en seco: velocidad normal")
	h.near(PlayerSim.wade_mul(0.45), 0.775, 1e-6, "agua por las rodillas: 77,5 %")
	h.near(PlayerSim.wade_mul(5.0), PlayerSim.WADE_MUL, 1e-6, "más hondo: como mucho WADE_MUL")


func _loot(h) -> void:
	var w = fresh()
	var c := Vector3(spot.x, Terrain.ground(spot.x, spot.y) + 1.0, spot.y)
	Combat.drop_loot(w, "cristal", 1, c)
	var l: Dictionary = w.loot[0]
	h.ok(float(l.vy) > 3.0, "el botín sale hacia arriba")
	var y0 := float(l.y)
	var top := y0
	for i in 600:
		w.P.pos = Vector3(spot.x + 50, Terrain.ground(spot.x + 50, spot.y), spot.y) # lejos: que no lo recoja
		Combat.update_loot(w, DT, 0.0)
		top = maxf(top, float(l.y))
	h.ok(top > y0 + 0.3, "salta (%.2f m)" % (top - y0))
	h.ok(bool(l.get("rest", false)), "acaba quieto")
	h.near(float(l.y), Terrain.ground(float(l.x), float(l.z)) + Phys.REST, 0.05, "descansa sobre el suelo")
	var d := Vector2(float(l.x), float(l.z)).distance_to(Vector2(c.x, c.z))
	h.ok(d > 0.2 and d < 6.0, "se aparta un poco de donde cayó (%.2f m)" % d)
	# mismo id → mismo impulso (cooperativo / repeticiones)
	var a := {"id": 77}
	var b := {"id": 77}
	Phys.launch(a)
	Phys.launch(b)
	h.eq([a.vx, a.vy, a.vz], [b.vx, b.vy, b.vz], "impulso determinista por id")
	# contra un poste: rebota y no lo atraviesa
	var w2 = fresh()
	var px := spot.x + 1.0
	w2.cols.add_col_h(px, spot.y, 0.5, 3.0)
	var l2 := {"id": 5, "item": "cristal", "n": 1, "x": spot.x, "y": Terrain.ground(spot.x, spot.y) + 0.6, "z": spot.y, "t": 0.0, "vx": 6.0, "vy": 0.0, "vz": 0.0}
	for i in 60:
		Phys.tick(w2, l2, DT)
	h.ok(float(l2.x) < px - 0.5, "rebota en el poste (x %.2f)" % float(l2.x))


func _loot_water(h) -> void:
	if lake == Vector2.INF:
		return
	var w = fresh()
	var l := {"id": 9, "item": "cristal", "n": 1, "x": lake.x, "y": 2.0, "z": lake.y, "t": 0.0, "vx": 0.0, "vy": 0.0, "vz": 0.0}
	for i in 360:
		l.t = float(l.t) + DT
		Phys.tick(w, l, DT)
	h.near(float(l.y), Phys.FLOAT_Y, 0.15, "en el agua flota en la superficie (y %.2f)" % float(l.y))
	h.ok(float(l.y) > Terrain.ground(lake.x, lake.y) + 1.0, "no se hunde hasta el fondo")


func _ragdoll(h) -> void:
	var w = fresh()
	var n := Node3D.new()
	h.tree.root.add_child(n)
	var gx := spot.x
	var gz := spot.y
	n.position = Vector3(gx, Terrain.ground(gx, gz), gz)
	var c := {"n": n, "t": 0.0, "side": 1.0, "z0": 0.0, "x0": 0.0, "y0": n.position.y, "sc": 1.0}
	var o := {"dk": [8.0, 0.0, 0.0], "boss": false}
	Ragdoll.init(c, o, w)
	h.ok(c.fly and float(c.rv.x) > 5.0 and float(c.rv.y) > 2.0, "sale despedido en la dirección del golpe y hacia arriba")
	var top := n.position.y
	var frames := 0
	while Ragdoll.step(c, DT, w) and frames < 300:
		top = maxf(top, n.position.y)
		frames += 1
	h.ok(top > c.y0 - 1.0 and top > Terrain.ground(gx, gz) + 0.2, "vuela por el aire")
	h.ok(n.position.x > gx + 1.0, "aterriza lejos del sitio (%.2f m)" % (n.position.x - gx))
	h.ok(not c.fly and float(c.t) == 0.0, "acaba y deja el tumbado a main.gd")
	h.near(float(c.y0), w.ground_at(n.position.x, n.position.z, n.position.y + 0.5), 0.02, "y0 = suelo donde cayó")
	h.ok(frames < int(Ragdoll.MAX_T / DT) + 2, "como mucho MAX_T de vuelo")
	# jefe: apenas se mueve
	var n2 := Node3D.new()
	h.tree.root.add_child(n2)
	n2.position = Vector3(gx, Terrain.ground(gx, gz), gz)
	var c2 := {"n": n2, "t": 0.0, "side": 1.0, "z0": 0.0, "x0": 0.0, "y0": n2.position.y, "sc": 3.0}
	Ragdoll.init(c2, {"dk": [8.0, 0.0, 0.0], "boss": true}, w)
	h.ok(float(c2.rv.x) < 1.0, "un jefe grande casi no sale volando")
	n.queue_free()
	n2.queue_free()


func _spring(h) -> void:
	var holder := Node3D.new()
	h.tree.root.add_child(holder)
	var piv := Node3D.new()
	piv.set_script(Spring)
	holder.add_child(piv)
	for i in 120:
		piv.step(DT)
	h.ok(piv.dir.distance_to(Vector3.DOWN) < 0.05, "quieta: cuelga hacia abajo")
	# el arma acelera hacia +x: la borla se queda atrás (hacia -x)
	for i in 10:
		holder.position.x += 0.05 * (i + 1)
		piv.step(DT)
	h.ok(piv.dir.x < -0.15, "al acelerar el arma se queda atrás (dir.x %.2f)" % piv.dir.x)
	var swing := 0.0
	for i in 600:
		piv.step(DT)
		swing = absf(piv.dir.x)
	h.ok(swing < 0.05, "y se para oscilando")
	# el arma boca abajo: la borla sigue colgando hacia el suelo
	holder.rotation.z = PI
	for i in 600:
		piv.step(DT)
	h.ok(piv.dir.y < -0.5 or piv.rest_dir.angle_to(piv.basis * piv.rest_dir) <= Spring.MAX_ANG + 0.01, "con el arma girada no atraviesa el límite")
	holder.queue_free()


func _weapon_tassel(h) -> void:
	var WL = load("res://scripts/game/weapon_look.gd")
	var g: Node3D = WL.model("katana_r3")
	if g == null:
		h.ok(false, "katana_r3.glb existe")
		return
	h.tree.root.add_child(g)
	var piv := g.find_child("Borla_pivote", true, false)
	h.ok(piv != null, "la katana rara tiene la borla en un pivote con muelle")
	if piv != null:
		var names := []
		for c in piv.get_children():
			names.append(String(c.name).substr(0, 4))
		names.sort()
		h.eq(names, ["Borl", "Cord", "Cuen"], "cordón, cuenta y borla cuelgan del pivote")
		h.ok(piv.position.y < -0.2 and piv.position.y > -0.3, "pivote en lo alto del cordón (%.3f)" % piv.position.y)
	var plain: Node3D = WL.model("katana")
	if plain != null:
		h.ok(plain.find_child("Borla_pivote", true, false) == null, "la katana normal no lleva borla")
		plain.free()
	g.queue_free()


func _vrm_springs(h) -> void:
	var HV = load("res://scripts/game/hero_vrm.gd")
	if not HV.available():
		return
	var r: Node3D = (load(HV.PATH) as PackedScene).instantiate()
	var sk: Skeleton3D = r.find_child("GeneralSkeleton", true, false)
	var n: int = HV.tune_springs(r, sk)
	h.ok(n >= 30, "muelles de pelo y abrigo ajustados (%d)" % n)
	var sec: Node = null
	for x in r.find_children("*", "", true, false):
		if "spring_bones" in x:
			sec = x
			break
	var hair_ok := true
	var coat_ok := true
	for sb in sec.spring_bones:
		var nm := String(sb.comment)
		if nm.begins_with("Hair"):
			hair_ok = hair_ok and absf(float(sb.drag_force[0]) - HV.HAIR_DRAG) < 1e-6 and sb.collider_groups.size() >= 1
		elif nm.begins_with("Tops"):
			coat_ok = coat_ok and absf(float(sb.drag_force[0]) - HV.COAT_DRAG) < 1e-6 and sb.collider_groups.size() >= 1
	h.ok(hair_ok, "pelo: menos freno que VRoid y choca con el cuerpo")
	h.ok(coat_ok, "abrigo: algo de freno y colisionadores en caderas y piernas")
	var g1 := 0
	for sb in sec.spring_bones:
		g1 += sb.collider_groups.size()
	var n2: int = HV.tune_springs(r, sk)
	var g2 := 0
	for sb in sec.spring_bones:
		g2 += sb.collider_groups.size()
	h.eq(g2, g1, "montar otro héroe no duplica los colisionadores")
	h.ok(n2 == n, "y ajusta lo mismo")
	r.free()
