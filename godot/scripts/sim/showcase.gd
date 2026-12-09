## Muestra (F8): despeja, para la IA, te hace invulnerable y pone delante las criaturas nuevas, quietas y mirándote.
## /ai on las suelta. Solo si mandas tú (jugando solo o como anfitrión).
extends RefCounted

## tipo, distancia (m) y desplazamiento lateral (m) respecto a donde miras
const FOOT := [["jinete_espectral", 9.0, -7.5], ["caballero_espectral", 9.0, -5.0], ["orco", 9.0, -2.5], ["orco_jefe", 9.5, 0.0],
	["enano_gue", 8.0, 2.5], ["arana", 9.0, 5.5], ["jinete_orco", 15.0, -9.0], ["jinete_goblin", 15.0, -4.0], ["jinete_sombra", 15.0, 2.0],
	["wyvern", 27.0, -9.0], ["wyvern_gris", 25.0, 9.0],
	# integración de modelos nuevos: caballero, oso, Titán (gólem v2), zorro y Dragón Negro (más atrás, son grandes)
	["caballero_colina", 7.0, -1.0], ["oso", 11.0, 8.5], ["titan", 30.0, 0.0],
	["zorro_nueve_colas", 18.0, 14.0], ["dragon_negro", 42.0, -18.0]]


static func run(w) -> void:
	if not load("res://scripts/net/coop.gd").auth(w):
		w.msg("La muestra solo la puede poner el anfitrión")
		return
	var Admin = load("res://scripts/sim/admin.gd")
	var Mobs = load("res://scripts/sim/mobs.gd")
	for c in ["/clear mobs", "/ai off", "/god on", "/time day"]:
		Admin.run_cmd(w, c)
	var P = w.P
	var fw := Vector2(sin(P.yaw), cos(P.yaw))
	var side := Vector2(-fw.y, fw.x) # a tu derecha
	var made := 0
	for e in FOOT:
		var at: Vector2 = Vector2(P.pos.x, P.pos.z) + fw * float(e[1]) + side * float(e[2])
		var list: Array = []
		match String(e[0]):
			"jinete_orco": list = load("res://scripts/sim/wolf_riders.gd").spawn_pair(w, at.x, at.y, "orco")
			"jinete_goblin": list = load("res://scripts/sim/wolf_riders.gd").spawn_pair(w, at.x, at.y, "gob_gue")
			"jinete_sombra": list = load("res://scripts/sim/shadow_riders.gd").spawn_pair(w, at.x, at.y)
			_: list = [Mobs.mk_mob(w, String(e[0]), at.x, at.y, null, {"rar": 0})]
		for o in list:
			o.rot_y = atan2(P.pos.x - at.x, P.pos.z - at.y)
			if o.has("hd"):
				o.hd = o.rot_y
			o.angry = 0.0
			if o.boss:
				o.tmp = true
				o.home = {"x": at.x, "z": at.y}
		made += list.size()
	w.msg("Muestra: %d criaturas delante de ti. /ai on para soltarlas" % made)
