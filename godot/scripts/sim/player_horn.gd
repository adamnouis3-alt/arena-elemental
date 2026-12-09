## Cuerno del jugador (tecla 9, petición del usuario). Suena el cuerno de plata de los elfos si juegas con el elfo
## (elf_skin.gd) o el de los hombres de la colina si juegas con el héroe (samples.gd "horn_<fac>").
## Al tocarlo: tus mascotas vuelven (pet_orders.gd "ven"), tus hombres de la colina te siguen (recruits.gd "seg"),
## los enemigos armados más débiles que estén peleando cerca huyen (npc_ai.gd start_flee) y los campamentos
## cercanos lo oyen (camps.gd raise_alarm). Enfriamiento CD s. El efecto lo aplica el anfitrión: un invitado manda
## {t:'phorn', x, y, z, lvl, fac} (coop.gd) y el cuerno (fx "horn") llega a todos por los efectos de siempre.
extends RefCounted

const CD := 20.0
const SCARE_R := 25.0 # m: los enemigos más débiles que tú huyen
const LVL_GAP := 2 # huyen si su nivel es al menos 2 menos que el tuyo
const ALARM_R := 60.0 # m más allá del radio del campamento
const ALARM := 12.0
const FACS := ["elfo", "colina"]

const Coop := preload("res://scripts/net/coop.gd")
const JS := preload("res://scripts/core/jsmath.gd")


static func fac_for(elf: bool) -> String:
	return "elfo" if elf else "colina"


## Segundos que faltan para poder volver a tocarlo.
static func wait_left(w) -> float:
	return maxf(0.0, float(w.P.get_meta("horn_t", -1e9)) + CD - float(w.T))


## Tecla 9. True si se ha tocado.
static func blow(w, fac: String) -> bool:
	var P = w.P
	if P.dead > 0:
		return false
	var left := wait_left(w)
	if left > 0.0:
		w.msg("El cuerno aún resuena (%d s)" % ceili(left))
		return false
	P.set_meta("horn_t", float(w.T))
	var m := {"t": "phorn", "x": P.pos.x, "y": P.pos.y, "z": P.pos.z, "lvl": int(P.lvl), "fac": fac if fac in FACS else "colina"}
	w.msg("¡Tocas el cuerno!")
	if Coop.auth(w):
		apply(w, m)
	else:
		Coop.of(w).send(m)
	# las mascotas y los hombres de la colina acuden (esas órdenes ya viajan por red solas)
	if not P.pets.is_empty():
		load("res://scripts/sim/pet_orders.gd").order_all(w, "ven")
	var Rec = load("res://scripts/sim/recruits.gd")
	if not Rec.active(w).is_empty():
		Rec.order(w, "seg")
	return true


## Anfitrión (o en solitario): sonido y anillos para todos, huida de los débiles y alarma de los campamentos.
## También recibe el mensaje de un invitado: todo se valida. Devuelve cuántos enemigos huyen.
static func apply(w, m: Dictionary) -> int:
	var x := clampf(float(m.get("x", 0.0)), -5000.0, 5000.0)
	var y := clampf(float(m.get("y", 0.0)), -500.0, 2000.0)
	var z := clampf(float(m.get("z", 0.0)), -5000.0, 5000.0)
	var lvl := clampi(int(m.get("lvl", 1)), 1, 999)
	var fac := String(m.get("fac", "colina"))
	if not fac in FACS:
		fac = "colina"
	w.fx({"k": "horn", "x": x, "z": z, "p": Vector3(x, y + 1.9, z), "r": SCARE_R, "fac": fac})
	var Npc = load("res://scripts/sim/npc_ai.gd")
	var from := {"pos": Vector3(x, y, z)}
	var n := 0
	for o in w.ents:
		if o.gone or o.dead or bool(o.get("tame", false)) or bool(o.get("boss", false)) or o.has("rec") \
				or bool(o.get("folk", false)) or o.has("guard") or float(o.get("angry", 0.0)) <= 0.0:
			continue
		var k := String(o.kind)
		if Npc.faction(k) == "" or Npc.is_leader(k) or int(o.get("lvl", 1)) > lvl - LVL_GAP:
			continue
		if JS.hypot(float(o.pos.x) - x, float(o.pos.z) - z) > SCARE_R or float(o.get("flee", 0.0)) > 0.0:
			continue
		Npc.start_flee(w, o, from)
		n += 1
	var Camps = load("res://scripts/sim/camps.gd")
	for c in w.camps:
		if JS.hypot(float(c.x) - x, float(c.z) - z) < float(c.get("R", 20.0)) + ALARM_R:
			Camps.raise_alarm(w, c, ALARM)
	return n
