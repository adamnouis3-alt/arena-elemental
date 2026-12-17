## Envainar y desenvainar (petición del dueño, no está en la referencia). Tecla Z (main.gd; volando, Z baja).
##   - Arma cuerpo a cuerpo: antes solo salía al atacar y volvía sola a la espalda a los 3 s (melee.gd draw_t).
##     Z la desenvaina y se queda en la mano (P.armed) hasta volver a pulsar Z, que la envaina. Atacar con ella
##     envainada sigue desenvainándola al momento, como antes.
##   - Báculo: Z lo cuelga a la espalda (P.sheath) o lo vuelve a sacar; lanzar un hechizo lo saca solo.
## Cada cambio pide el efecto "sheathe" / "unsheathe" (sonido y gesto del brazo en hero_model.gd).
## No se puede envainar a mitad de un golpe, muerto, cargando un hechizo ni con la guardia alta.
extends RefCounted


static func toggle(w) -> bool:
	var P = w.P
	if P.dead > 0 or P.atk != null or P.chan != null or P.grd:
		return false
	if P.hand == "baculo":
		if P.eq.baculo == null:
			return false
		if P.sheath:
			draw(w)
		else:
			P.sheath = true
			_fx(w, false)
		return true
	if P.eq.arma == null or String(P.eq.arma) == "puno":
		return false
	if P.armed or P.draw_t > 0:
		P.armed = false
		P.draw_t = 0.0
		_fx(w, false)
	else:
		P.armed = true
		P.draw_t = maxf(P.draw_t, 0.5)
		_fx(w, true)
	return true


## Saca el báculo (o el arma) sin esperar a la tecla.
static func draw(w) -> void:
	var P = w.P
	if P.hand == "baculo":
		if P.sheath:
			P.sheath = false
			_fx(w, true)
	elif not P.armed:
		P.armed = true
		P.draw_t = maxf(P.draw_t, 0.5)
		_fx(w, true)


## ¿Lleva el arma de la mano fuera?
static func drawn(P) -> bool:
	if P.hand == "baculo":
		return P.eq.baculo != null and not P.sheath
	return P.armed or P.draw_t > 0


static func _fx(w, out: bool) -> void:
	var P = w.P
	w.fx({"k": "unsheathe" if out else "sheathe", "p": P.pos + Vector3(0, 1.2, 0), "staff": P.hand == "baculo"})
	w.set_meta("sheath_t", 0.0) # gesto del brazo (hero_visual.gd lo lee como sheath_k)
	w.set_meta("sheath_out", out)
