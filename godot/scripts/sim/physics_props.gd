## Física de objetos sueltos (no está en la referencia): el botín (w.loot) sale despedido al caer, rebota contra el
## suelo, choca con rocas y postes (collision.gd), rueda cuesta abajo y flota en el agua en vez de quedarse
## clavado en el aire donde murió la criatura. Determinista: el impulso sale del id del objeto (no usa w.rnd, así
## que no mueve nada del mundo). En cooperativo, los invitados reciben el botín ya en su sitio y solo se asienta.
## l.y es el centro de la bola que dibuja main.gd: descansa REST por encima del suelo.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const G := 20.0 # gravedad de los objetos (m/s²)
const REST := 0.5 # altura de reposo de l.y sobre el suelo (la de drop_loot)
const R := 0.22 # radio de la bola de botín
const BOUNCE := 0.38 # parte de la velocidad que conserva al rebotar
const FRIC := 3.5 # rozamiento en el suelo (1/s)
const ROLL := 6.0 # aceleración cuesta abajo por unidad de pendiente
const ROLL_MIN := 0.35 # pendiente a partir de la que rueda
const WATER_Y := 0.0 # superficie del agua (fx_sky.gd)
const FLOAT_Y := 0.12 # l.y flotando (la bola asoma)
const MAX_T := 12.0 # pase lo que pase, a los 12 s se queda quieto


## Impulso inicial del botín recién soltado (drop_loot): un salto hacia arriba y hacia un lado.
static func launch(l: Dictionary, power: float = 1.0) -> void:
	var hsh := absi(hash(str(l.id)))
	var a := float(hsh % 6283) / 1000.0
	var sp := (1.6 + float((hsh / 6283) % 100) / 60.0) * power
	l.vx = sin(a) * sp
	l.vz = cos(a) * sp
	l.vy = (4.2 + float((hsh / 628300) % 100) / 70.0) * power
	l.rest = false


## Un paso de física de un objeto. Devuelve true mientras se mueve.
static func tick(w, l: Dictionary, dt: float) -> bool:
	if bool(l.get("rest", false)):
		return false
	var vx := float(l.get("vx", 0.0))
	var vy := float(l.get("vy", 0.0))
	var vz := float(l.get("vz", 0.0))
	var x := float(l.x)
	var y := float(l.y)
	var z := float(l.z)
	vy -= G * dt
	x += vx * dt
	y += vy * dt
	z += vz * dt
	# choca con rocas, postes y paredes como un cuerpo pequeño (pies = y - REST)
	var feet := y - REST
	var p2: Vector2 = w.cols.push_out_xz(x, z, R, feet, 0.5)
	p2 = w.cols.push_boxes_xz(p2.x, p2.y, R, feet, 0.5)
	if p2.x != x or p2.y != z: # rebote contra la pared: pierde la velocidad hacia ella
		var nx := p2.x - x
		var nz := p2.y - z
		var nl := JS.hypot(nx, nz)
		if nl > 1e-5:
			nx /= nl
			nz /= nl
			var vn := vx * nx + vz * nz
			if vn < 0:
				vx -= (1.0 + BOUNCE) * vn * nx
				vz -= (1.0 + BOUNCE) * vn * nz
		x = p2.x
		z = p2.y
	var fl := floor_y(w, x, z, feet + 0.3) + REST
	var wet := Terrain.ground(x, z) < WATER_Y - 0.25 and w.cols.cave_at(x, z, feet) == null
	if wet and y < FLOAT_Y + 0.4: # agua: flota (el empuje anula la gravedad), sube a la superficie y se frena
		vy += G * dt
		vy = JS.lerp_js(vy, (FLOAT_Y - y) * 4.0, minf(1, dt * 5))
		vx *= maxf(0, 1 - dt * 1.2)
		vz *= maxf(0, 1 - dt * 1.2)
	var on := false
	if y <= fl:
		y = fl
		on = true
		if vy < -2.0:
			vy = -vy * BOUNCE
		else:
			vy = 0.0
		# rozamiento y rodar cuesta abajo
		var k := maxf(0, 1 - FRIC * dt)
		vx *= k
		vz *= k
		var sx := Terrain.ground(x + 0.5, z) - Terrain.ground(x - 0.5, z)
		var sz := Terrain.ground(x, z + 0.5) - Terrain.ground(x, z - 0.5)
		var sl := JS.hypot(sx, sz)
		if sl > ROLL_MIN and fl - REST <= Terrain.ground(x, z) + 0.05:
			vx -= sx / sl * ROLL * minf(sl, 1.5) * dt
			vz -= sz / sl * ROLL * minf(sl, 1.5) * dt
	x = JS.clampf_js(x, -Terrain.HALF + 10, Terrain.HALF - 10)
	z = JS.clampf_js(z, -Terrain.HALF + 10, Terrain.HALF - 10)
	l.x = x
	l.y = y
	l.z = z
	l.vx = vx
	l.vy = vy
	l.vz = vz
	var still := on and absf(vy) < 0.01 and JS.hypot(vx, vz) < 0.15
	if (still and not wet) or float(l.get("t", 0.0)) > MAX_T:
		l.rest = true
		l.vx = 0.0
		l.vy = 0.0
		l.vz = 0.0
		return false
	return true


## Suelo bajo un objeto: terreno, construcciones, mazmorras y cimas de rocas y postes.
static func floor_y(w, x: float, z: float, y: float) -> float:
	if w.cols.has_method("stand_at"):
		return w.cols.stand_at(x, z, y)
	return w.ground_at(x, z, y)
