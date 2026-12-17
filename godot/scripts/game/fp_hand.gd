## Primera persona: dónde va la mano que lleva el arma, respecto a la cámara, y hacia dónde apunta la hoja
## (el estilo de la foto de referencia: mano abajo a la derecha, hoja arriba y hacia delante). Lo comparten el
## héroe, el elfo y la elfa: cada uno coloca su mano real ahí con `reach` (fp_arms.gd). Se anima con el estado
## del jugador (P.atk, P.grd, P.cast_t…), no con los clips del cuerpo, así que al andar, correr, volar o ir de lado
## la mano no se mueve de sitio ni el cuerpo entra en la vista.
extends RefCounted

## Espacio de la cámara: -z = delante, +x = derecha, +y = arriba.
const HAND_REST := Vector3(0.15, -0.09, -0.50)
const BLADE_REST := Vector3(-0.32, 0.62, -0.72)
const HAND_GUARD := Vector3(0.08, -0.16, -0.48)
const BLADE_GUARD := Vector3(-0.02, 0.97, -0.24)

## Tajos: [mano, hoja, giro] al final de la preparación y del barrido. 0 = de derecha a izquierda, 1 = diagonal,
## 2 = golpe descendente (el pesado).
const SWINGS := [
	[[Vector3(0.30, -0.10, -0.42), Vector3(0.45, 0.85, -0.30), 0.5], [Vector3(-0.22, -0.26, -0.56), Vector3(-0.75, 0.40, -0.55), -0.4]],
	[[Vector3(0.27, 0.02, -0.42), Vector3(0.35, 0.90, -0.30), 0.2], [Vector3(-0.16, -0.40, -0.54), Vector3(-0.60, -0.10, -0.80), 0.3]],
	[[Vector3(0.18, 0.12, -0.32), Vector3(0.08, 0.99, 0.10), 0.0], [Vector3(0.05, -0.42, -0.58), Vector3(-0.02, 0.15, -0.99), 0.0]],
]

var pos := HAND_REST
var blade := BLADE_REST
var roll := 0.0
var _t := 0.0
var _bob := 0.0
var _bobk := 0.0
var _swing := 0
var _last_t := -1.0
var _show := 1.0


func update(P, dt: float) -> void:
	_t += dt
	var sheathed: bool = P is Object and P.has_meta("sheathed") and bool(P.get_meta("sheathed")) and P.atk == null and not P.grd
	_show = move_toward(_show, 0.0 if sheathed else 1.0, dt * 4.0)
	var p := HAND_REST
	var b := BLADE_REST
	var r := 0.0
	# balanceo suave al andar y correr: pequeño, la mano no se aleja de su sitio
	var hs := float(P.hs) if P.on_ground and not P.fly else 0.0
	_bobk = lerpf(_bobk, clampf(hs / 8.0, 0.0, 1.0), 1.0 - exp(-dt * 8.0))
	_bob += dt * (6.0 + hs * 0.7)
	p += Vector3(sin(_bob * 0.5) * 0.010, absf(sin(_bob * 0.5)) * 0.014 - 0.007, 0.0) * _bobk
	p += Vector3(0, sin(_t * 1.6) * 0.004, 0)
	if P.swim:
		p.y += sin(_t * 2.4) * 0.02 - 0.03
	var A = P.atk
	if A != null and A is Dictionary and A.has("t"):
		var t := float(A.t)
		if _last_t < 0.0 or t < _last_t:
			_swing = 2 if bool(A.get("big", false)) or String(A.get("ty", "")) == "ov" else ((_swing + 1) % 2)
		_last_t = t
		var wu := maxf(0.001, float(A.get("wu", float(A.dur) * 0.35)))
		var rl := maxf(0.001, float(A.get("rl", float(A.dur) * 0.3)))
		var rc := maxf(0.001, float(A.get("rc", float(A.dur) - wu - rl)))
		var a: Array = SWINGS[_swing][0]
		var c: Array = SWINGS[_swing][1]
		var f: float
		if t < wu:
			f = smoothstep(0.0, 1.0, t / wu)
			p = p.lerp(a[0], f)
			b = b.lerp(a[1], f)
			r = lerpf(0.0, float(a[2]), f)
		elif t < wu + rl:
			f = smoothstep(0.0, 1.0, (t - wu) / rl)
			p = (a[0] as Vector3).lerp(c[0], f)
			b = (a[1] as Vector3).lerp(c[1], f)
			r = lerpf(float(a[2]), float(c[2]), f)
		else:
			f = smoothstep(0.0, 1.0, (t - wu - rl) / rc)
			p = (c[0] as Vector3).lerp(p, f)
			b = (c[1] as Vector3).lerp(b, f)
			r = lerpf(float(c[2]), 0.0, f)
	else:
		_last_t = -1.0
		if P.grd: # guardia: la hoja en vertical delante del rostro
			p = HAND_GUARD
			b = BLADE_GUARD
		elif float(P.cast_t) > 0.0 or float(P.thr_t) > 0.0: # conjuro o lanzamiento: la mano empuja hacia delante
			var k := sin(clampf(1.0 - float(P.cast_t) / 0.32, 0.0, 1.0) * PI)
			p += Vector3(-0.06, 0.08, -0.08) * k
			b = b.lerp(Vector3(0, 0.55, -0.83), k)
	p.y -= (1.0 - _show) * 0.5 # envainada: la mano baja y sale de la vista
	var fast := 30.0 if A != null else 14.0
	pos = pos.lerp(p, 1.0 - exp(-dt * fast))
	blade = blade.lerp(b, 1.0 - exp(-dt * fast)).normalized()
	roll = lerpf(roll, r, 1.0 - exp(-dt * 20.0))


## Cámara de primera persona (main.gd _update_cam): ojo y orientación del jugador, sin depender de la cámara real.
static func eye_basis(P) -> Basis:
	var cp := cos(P.pitch)
	var f := Vector3(sin(P.yaw) * cp, -sin(P.pitch), cos(P.yaw) * cp)
	return Basis.looking_at(f, Vector3.UP)


static func eye_pos(P, seat := 0.0) -> Vector3:
	return P.pos + Vector3(0, (0.55 if P.swim else 1.62) + seat, 0) + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 0.15
