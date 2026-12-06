## Ataques por sorpresa y sus secuelas (petición del usuario, no está en la referencia), genérico para
## cualquier especie según creature_profiles.gd (fx):
##  - "pin": la criatura te tumba y se queda encima mordiendo. Forcejeo: cada clic suma 1/need a la barra
##    (need = golpes del perfil × tamaño del atacante frente al tuyo); la barra baja sola. Llena → te lo
##    quitas de encima (sale despedido y aturdido). Se acaba el tiempo → muerde con saña y se aparta.
##    Un aliado que le pegue al atacante te libera. Los PNJ forcejean solos.
##  - "knock": te derriba unos instantes (sin forcejeo). "grab": te agarra y te eleva (wyvern); forcejear
##    te suelta antes (y desde menos altura).
##  - estados "bleed" (Sangrado) y "poison" (Envenenado): daño por segundo hasta que se acaban o te curas
##    (una subida de vida de HEAL_STOP o más de golpe, p. ej. una poción, los corta).
## Solo el anfitrión decide (w.pins, w.afflictions); los clientes reciben su propio estado en la
## instantánea de criaturas (net_state / apply_net) y mandan sus clics ({"t": "pin"}).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Prof := preload("res://scripts/data/creature_profiles.gd")

const PLAYER_R := 0.75 # «tamaño» del jugador frente al radio del atacante
const NEED_MIN := 0.6 # × golpes: atacante mucho menor que tú
const NEED_MAX := 2.5 # × golpes: atacante enorme
const DECAY := 0.14 # la barra baja sola (por segundo)
const BITE_T := 0.9 # s entre mordiscos mientras te tiene inmovilizado
const FAIL_BITES := 2 # mordiscos extra si no te lo quitas a tiempo
const THROW_V := 9.0 # empujón al quitártelo de encima
const THROW_STUN := 1.4 # s aturdido tras salir despedido
const HEAL_STOP := 4.0 # subida de vida de golpe que corta el sangrado
const NPC_MASH := [0.22, 0.5] # barra por segundo de un PNJ (al azar)
const POSE_PIN := 6 # pose del atacante encima de la víctima
const POSE_THROWN := 7 # pose del atacante despedido
const MSG_PIN := "¡Te ha derribado! ¡Pulsa rápido! [clic]"
const MSG_FREE := "¡Te lo quitas de encima!"
const MSG_FREED := "¡Te han liberado!"
const MSG_FAIL := "¡Te muerde con saña!"
const MSG_GRAB := "¡Te ha atrapado! ¡Pulsa rápido! [clic]"
const MSG_KNOCK := "¡Te ha derribado!"
const MSG_BLEED := "Sangrado"
const MSG_POISON := "Envenenado"
const MSG_STOP := "Dejas de sangrar"


static func pins(w) -> Array:
	return w.pins


# ======================================================================= víctimas
## {vid, vt}: "me"/"p" el jugador local, id/"r" un jugador remoto, id/"e" una entidad (PNJ, mascota).
static func victim_of(q: Dictionary) -> Array:
	if q.get("local", false):
		return ["me", "p"]
	if q.has("pet"):
		return [String(q.pet.id), "e"]
	if q.has("kind"):
		return [String(q.id), "e"]
	return [String(q.id), "r"]


static func _remote(w, id: String):
	var cn = Coop.of(w)
	return cn.remotes.get(id) if cn != null else null


static func victim_pos(w, vid: String, vt: String):
	if vt == "p":
		return w.P.pos
	if vt == "r":
		var r = _remote(w, vid)
		return r.pos if r != null else null
	var e = w.find_ent(vid)
	return e.pos if e != null and not e.gone else null


static func victim_hp(w, vid: String, vt: String) -> float:
	if vt == "p":
		return float(w.P.hp)
	if vt == "r":
		var r = _remote(w, vid)
		return float(r.get("hp", 100.0)) if r != null else 0.0
	var e = w.find_ent(vid)
	return float(e.hp) if e != null and not e.gone else 0.0


static func victim_alive(w, vid: String, vt: String) -> bool:
	if vt == "p":
		return w.P.dead <= 0
	if vt == "r":
		var r = _remote(w, vid)
		return r != null and not (int(r.flags) & 2)
	var e = w.find_ent(vid)
	return e != null and not e.gone and not e.dead and float(e.hp) > 0


static func victim_r(w, vid: String, vt: String) -> float:
	if vt == "e":
		var e = w.find_ent(vid)
		if e != null:
			return maxf(0.4, float(e.r))
	return PLAYER_R


## Daño sin empujón (mordisco, sangrado, veneno). by: el atacante (las entidades lo recuerdan).
static func hurt(w, vid: String, vt: String, d: float, by = null) -> void:
	if d <= 0:
		return
	var Combat = load("res://scripts/sim/combat.gd")
	if vt == "p":
		var P = w.P
		if P.adm.god:
			return
		var g: bool = P.grd
		P.grd = false # el sangrado no se para con la guardia
		Combat.hit_player(w, {"local": true, "id": "me"}, d, 0.0, 0.0, "")
		P.grd = g
	elif vt == "r":
		Combat.hit_player(w, {"local": false, "id": vid}, d, 0.0, 0.0, "")
	else:
		var e = w.find_ent(vid)
		if e == null or e.gone:
			return
		if e.tame:
			load("res://scripts/sim/pets.gd").pet_hurt(w, e, d)
		elif not e.get("folk", false) and not e.boss:
			load("res://scripts/sim/wildlife.gd").nat_hurt(w, e, d, 0.0, 0.0, by) # sin experiencia para el jugador
		else:
			e.hp = maxf(1.0, float(e.hp) - d) # los vecinos del pueblo quedan malheridos, no mueren
			e.flash = 0.15


# ======================================================================= estados (sangrado / veneno)
static func add_status(w, vid: String, vt: String, k: String, dps: float, t: float) -> void:
	if dps <= 0 or t <= 0:
		return
	var a: Dictionary = w.afflictions.get(vid, {})
	if a.is_empty():
		a = {"vt": vt, "hp": victim_hp(w, vid, vt), "acc": 0.0}
		w.afflictions[vid] = a
	var cur: Dictionary = a.get(k, {"dps": 0.0, "t": 0.0})
	a[k] = {"dps": maxf(float(cur.dps), dps), "t": maxf(float(cur.t), t)}
	if vt == "p":
		w.msg("¡" + (MSG_BLEED if k == "bleed" else MSG_POISON) + "!")


static func status_t(w, vid: String, k: String) -> float:
	var a = w.afflictions.get(vid)
	if a == null or not a.has(k):
		return 0.0
	return float(a[k].t)


static func _status_tick(w, dt: float) -> void:
	for vid in w.afflictions.keys():
		var a: Dictionary = w.afflictions[vid]
		var vt := String(a.vt)
		if not victim_alive(w, vid, vt):
			w.afflictions.erase(vid)
			continue
		var hp := victim_hp(w, vid, vt)
		if hp >= float(a.hp) + HEAL_STOP: # poción / curación: cortan el sangrado y el veneno
			if vt == "p":
				w.msg(MSG_STOP)
			w.afflictions.erase(vid)
			continue
		var dps := 0.0
		for k in ["bleed", "poison"]:
			if a.has(k):
				a[k].t = float(a[k].t) - dt
				if float(a[k].t) <= 0:
					a.erase(k)
				else:
					dps += float(a[k].dps)
		if not a.has("bleed") and not a.has("poison"):
			w.afflictions.erase(vid)
			continue
		a.acc = float(a.acc) + dps * dt
		if float(a.acc) >= 1.0:
			var d := floorf(float(a.acc))
			a.acc = float(a.acc) - d
			hurt(w, vid, vt, d)
			if vt == "p":
				w.fx({"k": "bleed", "p": w.P.pos + Vector3(0, 1.0, 0), "c": "#b0101a" if a.has("bleed") else "#6adf3a"})
		a.hp = victim_hp(w, vid, vt)


# ======================================================================= el ataque por sorpresa
## La criatura o alcanza a q con su ataque por sorpresa: daño (×espalda), efectos del perfil.
## Devuelve "pin" / "grab" / "knock" / "hit".
static func pounce_hit(w, o: Dictionary, q: Dictionary) -> String:
	var Reach = load("res://scripts/sim/reach.gd")
	if Reach.airborne(w, q) or not Reach.vertical_ok(o, q): # no grabbing a flyer out of the air (reach.gd)
		return "miss"
	var fx: Dictionary = Prof.of(o.kind).get("fx", {})
	var v := victim_of(q)
	var vid: String = v[0]
	var vt: String = v[1]
	var dmg: float = float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(Ref.mob(o.kind).get("dmg", 8))
	if fx.has("back"): # por la espalda: daño doble y sangrado
		var face := _victim_face(w, vid, vt, q)
		var to_o := atan2(float(o.pos.x) - float(q.pos.x), float(o.pos.z) - float(q.pos.z))
		if absf(JS.wrap_a(to_o - face)) > 1.9:
			dmg *= float(fx.back)
	hurt(w, vid, vt, dmg, o)
	if fx.has("bleed"):
		add_status(w, vid, vt, "bleed", float(fx.bleed[0]), float(fx.bleed[1]))
	if fx.has("poison"):
		add_status(w, vid, vt, "poison", float(fx.poison[0]), float(fx.poison[1]))
	if not victim_alive(w, vid, vt) or pinned_by(w, vid) != null:
		return "hit"
	if fx.has("pin"):
		start(w, o, vid, vt, "pin", float(fx.pin[0]), int(fx.pin[1]), float(fx.pin[2]))
		return "pin"
	if fx.has("grab"):
		start(w, o, vid, vt, "grab", float(fx.grab[0]), int(fx.grab[1]), 0.0, float(fx.grab[2]))
		return "grab"
	if fx.has("knock"):
		start(w, o, vid, vt, "knock", float(fx.knock), 0, 0.0)
		return "knock"
	return "hit"


static func _victim_face(w, vid: String, vt: String, q: Dictionary) -> float:
	if vt == "p":
		return float(w.P.yaw)
	if vt == "r":
		var r = _remote(w, vid)
		return float(r.get("face", 0.0)) if r != null else 0.0
	return float(q.get("rot_y", 0.0))


static func need_for(w, o: Dictionary, vid: String, vt: String, clicks: int) -> int:
	if clicks <= 0:
		return 0
	var ratio := clampf(float(o.r) / victim_r(w, vid, vt), NEED_MIN, NEED_MAX)
	return maxi(2, int(round(clicks * ratio)))


static func start(w, o: Dictionary, vid: String, vt: String, kind: String, t: float, clicks: int, bite: float, h: float = 0.0) -> Dictionary:
	var p = victim_pos(w, vid, vt)
	var pin := {"vid": vid, "vt": vt, "aid": String(o.id), "kind": kind, "t": t, "T": t, "prog": 0.0,
		"need": need_for(w, o, vid, vt, clicks), "bite": bite, "bite_t": BITE_T * 0.6, "hp0": float(o.hp), "h": h,
		"pos": p if p != null else o.pos, "mash": [NPC_MASH[0] + w.r() * (NPC_MASH[1] - NPC_MASH[0])] if vt == "e" else [0.0]}
	w.pins.append(pin)
	o.pinning = vid
	o.pose = POSE_PIN if kind != "knock" else int(o.pose)
	if vt == "p":
		var P = w.P
		P.atk = null
		P.chan = null
		P.grd = false
		P.vel = Vector3.ZERO
		if P.mount != null:
			load("res://scripts/sim/pets.gd").dismount(w)
		P.fly = false
		w.msg(MSG_GRAB if kind == "grab" else (MSG_KNOCK if kind == "knock" else MSG_PIN))
		w.fx({"k": "shake", "a": 0.7 if kind != "knock" else 0.4})
	if kind == "knock" or kind == "pin":
		w.fx({"k": "dust", "p": pin.pos, "c": "#8a7a5a"})
	return pin


static func pinned_by(w, vid: String):
	for p in w.pins:
		if String(p.vid) == vid:
			return p
	return null


static func _release(w, pin: Dictionary, how: String) -> void:
	w.pins.erase(pin)
	var o = w.find_ent(String(pin.aid))
	var vt := String(pin.vt)
	var vid := String(pin.vid)
	if o != null:
		o.erase("pinning")
		o.pose = 0
		o.y = 0.0
		o.angry = maxf(float(o.angry), 12.0) # sigue la pelea a cara descubierta
		var vp = victim_pos(w, vid, vt)
		if how == "free" or how == "freed":
			if vp != null:
				var dx: float = o.pos.x - vp.x
				var dz: float = o.pos.z - vp.z
				var l := maxf(0.01, JS.hypot(dx, dz))
				if l < 0.05:
					dx = sin(float(o.rot_y))
					dz = cos(float(o.rot_y))
					l = 1.0
				o.kx = dx / l * THROW_V
				o.kz = dz / l * THROW_V
				o.vy = 4.0
			load("res://scripts/sim/duel.gd").stun(o, THROW_STUN)
			o.pose = POSE_THROWN
			o.pose_t = 0.6
		else:
			o.atk = maxf(float(o.atk), 1.2)
	if String(pin.kind) == "grab":
		vp_drop(w, pin)
	if vt == "p":
		if w.P.has_meta("pin"):
			w.P.remove_meta("pin")
		if how == "free":
			w.msg(MSG_FREE)
		elif how == "freed":
			w.msg(MSG_FREED)
		elif how == "fail" and String(pin.kind) == "pin":
			w.msg(MSG_FAIL)
	if vt == "e":
		var e = w.find_ent(vid)
		if e != null:
			e.erase("pinned")


## Al soltar un agarre: la víctima cae desde la altura a la que iba (daño por caída).
static func vp_drop(w, pin: Dictionary) -> bool:
	var vt := String(pin.vt)
	var lift: float = float(pin.get("lift", 0.0))
	if lift <= 0.5:
		return false
	var d := maxf(0.0, (lift - 1.5) * 4.0)
	if vt == "p":
		w.P.vel = Vector3(0, -2.0, 0)
		w.P.on_ground = false
	hurt(w, String(pin.vid), vt, d)
	return true


# ======================================================================= paso del anfitrión
static func tick(w, dt: float) -> void:
	if not Coop.auth(w):
		return
	_status_tick(w, dt)
	for pin in w.pins.duplicate():
		_pin_tick(w, pin, dt)


static func _pin_tick(w, pin: Dictionary, dt: float) -> void:
	var vid := String(pin.vid)
	var vt := String(pin.vt)
	var o = w.find_ent(String(pin.aid))
	if o == null or o.gone or o.dead or float(o.hp) <= 0 or not victim_alive(w, vid, vt):
		_release(w, pin, "end")
		return
	if float(o.hp) < float(pin.hp0) - 0.5: # un aliado le ha pegado: te suelta
		_release(w, pin, "freed")
		return
	pin.t = float(pin.t) - dt
	var kind := String(pin.kind)
	if vt == "e": # los PNJ forcejean solos
		pin.prog = float(pin.prog) + float(pin.mash[0]) * dt * 8.0 / maxf(1.0, float(pin.need))
		var e = w.find_ent(vid)
		if e != null:
			e.pinned = String(o.id)
			e.stun = maxf(float(e.get("stun", 0.0)), 0.2)
			e.vx = 0.0
			e.vz = 0.0
	else:
		pin.prog = maxf(0.0, float(pin.prog) - DECAY * dt)
	# el atacante, encima de la víctima (o con ella en las garras)
	var vp = victim_pos(w, vid, vt)
	if vp != null:
		var a := atan2(float(vp.x) - float(o.pos.x), float(vp.z) - float(o.pos.z))
		if kind == "grab":
			pin.lift = minf(float(pin.h), float(pin.get("lift", 0.0)) + dt * 4.0)
			var gp := Vector3(o.pos.x, Terrain.ground(o.pos.x, o.pos.z) + float(pin.lift), o.pos.z)
			if vt == "p":
				w.P.pos = gp
				w.P.vel = Vector3.ZERO
			pin.pos = gp
		elif kind == "pin":
			o.pos = Vector3(vp.x - sin(a) * 0.5, vp.y, vp.z - cos(a) * 0.5)
			o.y = 0.25
			o.rot_y = a
			o.face = a
			o.vx = 0.0
			o.vz = 0.0
			o.kx = 0.0
			o.kz = 0.0
			pin.pos = vp
		else:
			pin.pos = vp
	if kind == "pin":
		o.pose = POSE_PIN
		pin.bite_t = float(pin.bite_t) - dt
		if pin.bite_t <= 0:
			pin.bite_t = BITE_T
			hurt(w, vid, vt, float(o.dm) * float(pin.bite), o)
			w.fx({"k": "burst", "p": (pin.pos as Vector3) + Vector3(0, 0.5, 0), "c": "#b0101a"})
	if int(pin.need) > 0 and float(pin.prog) >= 1.0:
		_release(w, pin, "free")
		return
	if float(pin.t) <= 0:
		if kind == "pin":
			for i in FAIL_BITES:
				hurt(w, vid, vt, float(o.dm), o)
			var a2: Dictionary = w.afflictions.get(vid, {})
			if a2.has("bleed"):
				a2.bleed.t = float(a2.bleed.t) * 1.5
		_release(w, pin, "fail")


# ======================================================================= forcejeo (clics)
## Un clic del jugador local: si está atrapado, cuenta para el forcejeo (y no ataca). true = consumido.
static func mash(w) -> bool:
	var pin = my_pin(w)
	if pin == null:
		return false
	if int(pin.need) <= 0:
		return true # derribado: no puede atacar
	pin.prog = minf(1.0, float(pin.prog) + 1.0 / float(pin.need))
	w.fx({"k": "mash", "p": w.P.pos})
	if not Coop.auth(w):
		var cn = Coop.of(w)
		if cn != null:
			cn.send({"t": "pin", "a": "m"})
	elif float(pin.prog) >= 1.0:
		_release(w, pin, "free")
	return true


## Clic de un cliente (coop.gd _on_msg "pin").
static func mash_remote(w, from: String) -> void:
	var pin = pinned_by(w, from)
	if pin != null and int(pin.need) > 0:
		pin.prog = minf(1.0, float(pin.prog) + 1.0 / float(pin.need))
		if float(pin.prog) >= 1.0:
			_release(w, pin, "free")


## El registro del jugador local (anfitrión: "me"; cliente: el espejo con su id).
static func my_pin(w):
	return pinned_by(w, "me")


## player_sim.gd: atrapado / derribado / agarrado → sin control. Devuelve true si el jugador está retenido.
static func player_tick(w, dt: float) -> bool:
	var P = w.P
	var pin = my_pin(w)
	if pin == null or P.dead > 0:
		if P.has_meta("pin"):
			P.remove_meta("pin")
		return false
	P.set_meta("pin", String(pin.kind))
	P.vel = Vector3.ZERO
	P.hs = 0.0
	P.atk = null
	P.grd = false
	P.slide = false
	P.mantle = null
	if String(pin.kind) == "grab":
		P.pos = pin.pos
	if not Coop.auth(w): # el espejo del cliente: la barra baja también aquí (se corrige con cada instantánea)
		pin.prog = maxf(0.0, float(pin.prog) - DECAY * dt)
		pin.t = float(pin.t) - dt
	return true


# ======================================================================= red
## Para la instantánea de criaturas (protocol.gd ents): atrapados y estados de los jugadores.
static func net_state(w) -> Dictionary:
	var pn: Array = []
	for p in w.pins:
		if String(p.vt) == "e":
			continue
		var id := "host" if String(p.vt) == "p" else String(p.vid)
		var q: Vector3 = p.pos
		pn.append([id, String(p.aid), String(p.kind), snappedf(float(p.prog), 0.01), snappedf(float(p.t), 0.01), snappedf(float(p.T), 0.01),
			int(p.need), snappedf(q.x, 0.01), snappedf(q.y, 0.01), snappedf(q.z, 0.01)])
	var af := {}
	for vid in w.afflictions:
		var a: Dictionary = w.afflictions[vid]
		if String(a.vt) == "e":
			continue
		var id2 := "host" if String(a.vt) == "p" else String(vid)
		af[id2] = [snappedf(float(a.get("bleed", {"t": 0.0}).t), 0.1), snappedf(float(a.get("poison", {"t": 0.0}).t), 0.1)]
	return {"pn": pn, "af": af}


## Cliente: guarda solo lo suyo, con id "me" (para el HUD y para retenerlo en player_tick).
static func apply_net(w, pn, af, my_id: String) -> void:
	var mine = null
	if pn is Array:
		for row in pn:
			if row is Array and row.size() >= 10 and String(row[0]) == my_id:
				mine = row
	var old = pinned_by(w, "me")
	w.pins.clear()
	if mine != null:
		var prog := float(mine[3])
		if old != null and String(old.aid) == String(mine[1]):
			prog = maxf(prog, float(old.prog)) # no deshacer los clics aún sin confirmar
		w.pins.append({"vid": "me", "vt": "p", "aid": String(mine[1]), "kind": String(mine[2]), "prog": prog, "t": float(mine[4]),
			"T": float(mine[5]), "need": int(mine[6]), "pos": Vector3(float(mine[7]), float(mine[8]), float(mine[9]))})
	w.afflictions.clear()
	if af is Dictionary and af.has(my_id):
		var r = af[my_id]
		var a := {"vt": "p", "hp": w.P.hp, "acc": 0.0}
		if float(r[0]) > 0:
			a.bleed = {"dps": 0.0, "t": float(r[0])}
		if float(r[1]) > 0:
			a.poison = {"dps": 0.0, "t": float(r[1])}
		if a.has("bleed") or a.has("poison"):
			w.afflictions["me"] = a
