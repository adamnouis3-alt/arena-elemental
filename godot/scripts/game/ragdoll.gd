## Muerte con física (estilo ragdoll, no está en la referencia): el cuerpo de una criatura muerta sale despedido
## en la dirección del golpe mortal (o.dk, combat.gd hurt), gira en el aire según por dónde le dieron, rebota al
## caer y se arrastra un poco por el suelo antes de quedarse tumbado. Después sigue el tumbado y el hundirse de
## main.gd (_sync_corpses), que arranca desde la postura en que acabó el vuelo.
## Solo visual: no toca la simulación ni la red (en un invitado, sin o.dk, sale despedido lejos del jugador).
## Uso desde main.gd: Ragdoll.init(corpse, o, world) al crear el cadáver y, al principio del bucle de
## _sync_corpses, `if Ragdoll.step(c, dt, world): continue` mientras vuela.
extends RefCounted

const G := 22.0 # gravedad (la del jugador)
const MAX_V := 13.0 # velocidad horizontal máxima del cuerpo
const UP_MIN := 2.6 # salto mínimo hacia arriba al morir
const SPIN := 5.0 # rad/s de giro por cada 10 m/s de golpe
const BOUNCE := 0.3
const DRAG := 6.0 # rozamiento al arrastrarse por el suelo (1/s)
const MAX_T := 2.0 # como mucho 2 s de vuelo


## Prepara el vuelo del cadáver `c` (diccionario de main.gd: n, t, side, z0, x0, y0, sc) de la criatura `o`.
static func init(c: Dictionary, o, w) -> void:
	var n: Node3D = c.n
	var pos := n.position
	var k := Vector3.ZERO
	var lift := 0.0
	if o != null and o.get("dk") is Array and (o.dk as Array).size() == 3:
		k = Vector3(float(o.dk[0]), 0.0, float(o.dk[2]))
		lift = float(o.dk[1])
	if k.length() < 0.5 and w != null: # sin golpe conocido: lejos del jugador
		var away := Vector3(pos.x - w.P.pos.x, 0.0, pos.z - w.P.pos.z)
		k = away.normalized() * 3.0 if away.length() > 0.01 else Vector3(0, 0, 3)
	var heavy := maxf(1.0, sqrt(maxf(0.2, float(c.sc))))
	if o != null and bool(o.get("boss", false)):
		heavy *= 8.0 # los jefes casi no se mueven (combat.gd ya les quita el 90 % del empuje)
	var v := k * (0.9 / heavy)
	if v.length() > MAX_V:
		v = v.normalized() * MAX_V
	v.y = (UP_MIN + k.length() * 0.18 + lift * 0.6) / heavy
	c.rv = v
	c.rt = 0.0
	c.fly = true
	# giro: lo que empuja hacia delante del cuerpo lo voltea (x), lo que empuja de lado lo tumba (z)
	var yaw := n.rotation.y
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var kl := maxf(1.0, k.length())
	c.ax = k.dot(fwd) / kl * SPIN * minf(1.5, kl / 10.0 + 0.3) / heavy
	c.az = -k.dot(right) / kl * SPIN * minf(1.5, kl / 10.0 + 0.3) / heavy
	if absf(float(c.az)) > 0.2:
		c.side = -1.0 if float(c.az) > 0.0 else 1.0 # sigue cayendo hacia donde ya giraba


## Un paso del vuelo. Devuelve true mientras el cuerpo vuela (main.gd no anima ese cadáver todavía).
static func step(c: Dictionary, dt: float, w) -> bool:
	if not bool(c.get("fly", false)):
		return false
	var n: Node3D = c.n
	if not is_instance_valid(n):
		c.fly = false
		return false
	c.rt = float(c.rt) + dt
	var v: Vector3 = c.rv
	v.y -= G * dt
	var p := n.position + v * dt
	var gy: float = w.ground_at(p.x, p.z, p.y + 0.5) if w != null else 0.0
	if p.y <= gy:
		p.y = gy
		if v.y < -3.0:
			v.y = -v.y * BOUNCE
			c.ax = float(c.ax) * 0.5
			c.az = float(c.az) * 0.5
		else:
			v.y = 0.0
		var dk := maxf(0.0, 1.0 - DRAG * dt)
		v.x *= dk
		v.z *= dk
	n.position = p
	n.rotation.x = wrapf(n.rotation.x + float(c.ax) * dt, -PI, PI)
	n.rotation.z = wrapf(n.rotation.z + float(c.az) * dt, -PI, PI)
	# el cuerpo se va tumbando hacia su lado mientras vuela (cae de costado, como el tumbado de main.gd)
	n.rotation.z = lerp_angle(n.rotation.z, float(c.get("side", 1.0)) * 1.45, minf(1.0, dt * 3.0))
	c.ax = float(c.ax) * maxf(0.0, 1.0 - dt * 1.2)
	c.az = float(c.az) * maxf(0.0, 1.0 - dt * 1.2)
	c.rv = v
	if p.y <= gy + 0.001:
		c.gt = float(c.get("gt", 0.0)) + dt # tiempo arrastrándose por el suelo
	var rest := p.y <= gy + 0.001 and v.y == 0.0 and (Vector2(v.x, v.z).length() < 0.4 or float(c.gt) > 0.3)
	if rest or float(c.rt) > MAX_T:
		# a tumbarse: main.gd anima desde aquí (z0/x0 = postura actual, y0 = suelo)
		c.fly = false
		c.t = 0.0
		c.z0 = n.rotation.z
		c.x0 = n.rotation.x
		c.y0 = gy # main.gd sube 0,22·sc al tumbarse (el cuerpo de lado no se hunde)
		return false
	return true
