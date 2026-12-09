## Montar el wyvern gris (petición del usuario, no está en la referencia). Se doma con carne (pets.gd, TAME) y se monta
## con H como cualquier montura. En el suelo corre (MOUNT.spd / run). Espacio despega (el salto de la montura) y, con
## Espacio apretado, sigue subiendo; Z o Mayús bajan; sin tocar nada se queda en el aire. Al llegar al suelo, vuelve a andar.
## tick(w, dt): lo llama horses.gd tick cada paso, después de la simulación del jugador, así que aquí se fija la
## velocidad vertical que esa simulación integrará en el paso siguiente (la gravedad no actúa mientras vuela).
## La gravedad de la simulación (22 m/s², player_sim.gd) se compensa con 22·dt para que no se hunda. Solo el jugador local. Sin tiradas de w.rnd.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")

const KIND := "wyvern_gris"
const CLIMB := 9.0
const SINK := 7.0
const CEIL := 150.0 # m sobre el suelo
const PULL := 7.0 # m de holgura sobre el terreno que sube delante
const SOFT := 5.0 # a menos de esto del suelo, baja más despacio


static func riding(w) -> bool:
	return w.P.mount != null and String(w.P.mount.kind) == KIND


## Altura sobre el suelo bajo la montura.
static func height(w) -> float:
	var P = w.P
	return maxf(0.0, P.pos.y - w.ground_at(P.pos.x, P.pos.z, P.pos.y))


static func tick(w, dt: float) -> void:
	var P = w.P
	if not riding(w) or P.dead > 0 or P.swim or P.on_ground:
		return
	var ctl: bool = w.playing and not w.ui_open
	var up: bool = ctl and w.input.up
	var down: bool = ctl and w.input.down
	var h := height(w)
	var want := 0.0
	if up and h < CEIL:
		want = CLIMB
	elif down:
		want = -SINK * clampf(h / SOFT, 0.15, 1.0) # se posa a ~1 m/s: sin golpe vertical al tocar el suelo
	# terreno que sube delante a buena velocidad: remonta solo (antes se estampaba contra la ladera)
	var hs := Vector2(P.vel.x, P.vel.z).length()
	if hs > 8.0:
		var g0: float = P.pos.y - h
		var clr := 1e9
		for k in [0.6, 1.2, 2.0]:
			var ax: float = P.pos.x + P.vel.x * k
			var az: float = P.pos.z + P.vel.z * k
			var ga: float = w.ground_at(ax, az, P.pos.y + 50.0)
			if ga > g0 + 1.5:
				clr = minf(clr, P.pos.y - ga)
		if clr < PULL:
			want = maxf(want, CLIMB * clampf((PULL - clr) / PULL + 0.3, 0.3, 1.0))
		if clr < PULL * 0.5: # tan empinado que no le da para subir: frena en el aire
			P.vel.x *= exp(-2.5 * dt)
			P.vel.z *= exp(-2.5 * dt)
	# el impulso del salto de despegue se agota enseguida; con Espacio sigue subiendo, con Z baja, y si no se queda quieta
	P.vel.y = lerpf(P.vel.y, want, minf(1.0, dt * (3.0 if want != 0.0 else 4.0))) + 22.0 * dt
	P.jumps = 0
