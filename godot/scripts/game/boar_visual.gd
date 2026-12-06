## Jabalí acorazado (boar_kinds.gd; petición del usuario): el jabalí de producción (assets/open-world-wildlife.glb,
## nodo "jabali", el mismo que el jabalí salvaje: creature_visual.gd wildlife_source) con barda y su andar.
##
## Modelo: el GLB dentro de un nodo "WarBoar" a GLB_SC (más grande que el salvaje, sc 1,32) y WIDE más ancho
## (rechoncho). jabaliTorso, jabaliHead y jabaliTail pasan a colgar de un pivote "Body" (centro del tronco, BODY_Y)
## para que boten y cabeceen juntos; las cuatro patas jabaliLeg* siguen en la raíz del GLB y se colocan cada
## frame en la cadera que toque. Barda sobre el tronco y la cabeza del GLB, a la medida de su cuerpo (medido:
## lomo 1,05-1,15, cruz 1,3-1,39, medio ancho 0,33, pecho en z 0,6): crinera de tres placas sobre la cruz,
## pechera, flanqueras con ribete y remaches y gualdrapa azul enana debajo, grupera; careta con pincho y
## carrilleras en la cabeza; silla con perilla, borrén y estribos. Nodo "Seat" en lo alto de la silla: el jinete
## enano (seat_rider) y boar_riders.gd SEAT_Y / SEAT_Z se miden en él (×1 a o.vscale 1).
##
## Patas: las del GLB son de una pieza (cadera a pezuña). Cada frame se apuntan de la cadera a donde manda el
## paso y se estiran o encogen (scale.y) para llegar justo: en apoyo la pezuña queda clavada (se mueve hacia
## atrás a la velocidad del cuerpo: la fase avanza v / S por segundo y el apoyo recorre S·duty), en vuelo
## vuelve adelante en arco y la pata se encoge como si plegara. Trote (pares diagonales) y galope de carga
## (rotatorio, apoyo corto, cuerpo más bajo) se mezclan con la velocidad; el cuerpo bota dos veces por ciclo al
## trote y cabecea una vez por ciclo al galope. Cabeza: baja con los colmillos por delante al cargar (o.pose 2),
## cornada hacia arriba con la mandíbula abierta (o.pose 1), hozar parado.
extends RefCounted

const RIDER_HIP := 0.5 # civBody de los enanos: la cadera a 0,5 sobre los pies

const GLB_SC := 1.4
const WIDE := 1.15
## en unidades del GLB (× GLB_SC = metros a o.vscale 1)
const BODY_Y := 0.78
const SEAT := Vector3(0.0, 0.44, -0.2) # en Body: (0,78 + 0,44) × 1,4 = 1,708 (boar_riders.gd SEAT_Y)
## Orden de las patas: delantera izq., delantera der., trasera izq., trasera der.
const LEGS := ["jabaliLegFrontL", "jabaliLegFrontR", "jabaliLegRearL", "jabaliLegRearR"]
const TROT_OFF := [0.0, 0.5, 0.5, 0.0]
const GALLOP_OFF := [0.58, 0.68, 0.0, 0.1]
const TROT_DUTY := 0.55
const GALLOP_DUTY := 0.27
const STRETCH := Vector2(0.62, 1.24) # cuánto puede encoger / estirar una pata

const STEEL := Color("#70747c")
const GOLD := Color("#c89a3a")
const LEATHER := Color("#5a3420")
const CLOTH := Color("#22397a")


static func _mat(b, c: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	b.mats.append(m)
	return m


static func _mi(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO, scl := Vector3.ONE, nm := "") -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation = rot
	o.scale = scl
	if nm != "":
		o.name = nm
	parent.add_child(o)
	return o


static func _node(nm: String, pos: Vector3, parent: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n


static func _sph(r: float, half := false) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * (1.0 if half else 2.0)
	s.is_hemisphere = half
	s.radial_segments = 16
	s.rings = 8
	return s


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3(x, y, z)
	return bm


static func _cyl(rt: float, rb: float, h: float, seg := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _reparent(n: Node3D, to: Node3D) -> void:
	var p := n.position
	n.get_parent().remove_child(n)
	to.add_child(n)
	n.position = p - to.position


## Builds the war boar into a mob_models.gd builder `b` (b.root, b.mats, b.extra) on the GLB boar. No "legs"
## meta: the gait is this file's (creature_visual.gd calls animate()). Returns false without the GLB.
static func build_into(b, _opt: Dictionary) -> bool:
	var src: Node3D = load("res://scripts/game/creature_visual.gd").wildlife_source("jabali")
	if src == null:
		return false
	var root: Node3D = b.root
	var wb := _node("WarBoar", Vector3.ZERO, root)
	wb.scale = Vector3(GLB_SC * WIDE, GLB_SC, GLB_SC)
	wb.add_child(src)
	src.position = Vector3.ZERO
	# own materials (hit flash), fur colour from COLOR_0 like the wild boar (creature_visual.gd _bind_wildlife)
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var m: Material = inst.get_active_material(0)
		if m is StandardMaterial3D:
			var c := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			if inst.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
				c.vertex_color_use_as_albedo = true
			inst.material_override = c
			b.mats.append(c)
	var torso := src.find_child("jabaliTorso", true, false) as Node3D
	var head := src.find_child("jabaliHead", true, false) as Node3D
	var tail := src.find_child("jabaliTail", true, false) as Node3D
	var jaw := src.find_child("jabaliHeadJaw", true, false) as Node3D
	if torso == null or head == null or tail == null:
		return false
	var body := _node("Body", Vector3(0, BODY_Y, 0), src)
	for n in [torso, head, tail]:
		_reparent(n, body)
	var legs: Array = []
	for i in 4:
		var lg := src.find_child(LEGS[i], true, false) as Node3D
		if lg == null:
			return false
		var hip: Vector3 = lg.position
		var sole := _node("Sole", Vector3(0, -hip.y, 0), lg) # the hoof's sole: leg length = hip height
		legs.append([lg, hip, sole, i < 2, hip.y])
	var steel := _mat(b, STEEL, 0.38, 0.75)
	var gold := _mat(b, GOLD, 0.35, 0.8)
	var leather := _mat(b, LEATHER, 0.8)
	var cloth := _mat(b, CLOTH, 0.9)
	# barda (Body: y 0 = 0,78 del GLB)
	var bard := _node("Barding", Vector3.ZERO, body)
	for k in 3: # crinera sobre la cruz
		_mi(_sph(0.3, true), steel, Vector3(0, 0.44 - k * 0.07, 0.12 + k * 0.15), bard, Vector3(0.2 + k * 0.25, 0, 0), Vector3(1.15, 0.42, 0.6), "Crinet%d" % k)
	_mi(_box(0.6, 0.36, 0.06), steel, Vector3(0, -0.04, 0.62), bard, Vector3(0.28, 0, 0), Vector3.ONE, "Peytral")
	_mi(_box(0.62, 0.035, 0.07), gold, Vector3(0, 0.14, 0.67), bard, Vector3(0.28, 0, 0))
	_mi(_sph(0.4, true), steel, Vector3(0, 0.2, -0.5), bard, Vector3(-0.15, 0, 0), Vector3(0.9, 0.5, 0.62), "Crupper")
	for s in [-1.0, 1.0]:
		var fl := _mi(_box(0.04, 0.32, 0.62), steel, Vector3(s * 0.355, 0.0, -0.14), bard, Vector3(0, 0, s * 0.14), Vector3.ONE, "Flank")
		_mi(_box(0.05, 0.035, 0.64), gold, Vector3(0, 0.17, 0), fl)
		for k in 3:
			_mi(_sph(0.02), gold, Vector3(s * 0.025, 0.04, -0.2 + k * 0.2), fl)
		_mi(_box(0.025, 0.13, 0.6), cloth, Vector3(s * 0.39, -0.22, -0.14), bard, Vector3(0, 0, s * 0.1), Vector3.ONE, "Caparison")
	# silla, gualdrapa, perilla contra la cruz, borrén, estribos
	_mi(_box(0.56, 0.03, 0.5), cloth, Vector3(0, 0.355, -0.2), bard, Vector3.ZERO, Vector3.ONE, "Blanket")
	_mi(_box(0.38, 0.07, 0.42), leather, Vector3(0, 0.39, -0.2), bard, Vector3.ZERO, Vector3.ONE, "Saddle")
	_mi(_box(0.34, 0.13, 0.06), leather, Vector3(0, 0.46, -0.42), bard, Vector3(-0.2, 0, 0), Vector3.ONE, "Cantle")
	_mi(_box(0.2, 0.1, 0.06), leather, Vector3(0, 0.46, 0.01), bard, Vector3(0.25, 0, 0), Vector3.ONE, "Pommel")
	for s in [-1.0, 1.0]:
		_mi(_box(0.02, 0.34, 0.035), leather, Vector3(s * 0.4, 0.2, -0.2), bard, Vector3(0, 0, s * 0.22))
		_mi(_box(0.11, 0.025, 0.08), steel, Vector3(s * 0.45, 0.03, -0.2), bard, Vector3.ZERO, Vector3.ONE, "Stirrup")
	var seat := _node("Seat", SEAT, body)
	# cabeza del GLB (origen en la nuca: hocico hacia +z, colmillos en la mandíbula)
	_mi(_box(0.3, 0.045, 0.42), steel, Vector3(0, 0.3, 0.26), head, Vector3(0.38, 0, 0), Vector3.ONE, "Chanfron")
	_mi(_box(0.32, 0.03, 0.05), gold, Vector3(0, 0.33, 0.06), head, Vector3(0.38, 0, 0))
	_mi(_cyl(0.0, 0.04, 0.16, 6), gold, Vector3(0, 0.38, 0.2), head, Vector3(0.7, 0, 0), Vector3.ONE, "Spike")
	for s in [-1.0, 1.0]:
		_mi(_box(0.03, 0.15, 0.24), steel, Vector3(s * 0.3, 0.08, 0.12), head, Vector3(0.1, s * 0.15, 0), Vector3.ONE, "Cheek")
	b.extra.boar = {"wb": wb, "src": src, "body": body, "head": head, "jaw": jaw, "tail": tail, "seat": seat,
		"legs": legs, "ph": 0.0, "gore": 0.0, "last_pose": 0, "jaw0": jaw.rotation.x if jaw else 0.0}
	b.extra.head = head
	b.extra.seat = seat
	return true


## Pure gait maths (tests): foot offset [dz, lift] of a leg at phase p (0..1) with stride S and duty.
static func foot(p: float, S: float, duty: float, lift: float) -> Vector2:
	p = fposmod(p, 1.0)
	if p < duty:
		return Vector2(S * duty * (0.5 - p / duty), 0.0)
	var s := (p - duty) / (1.0 - duty)
	var e := s * s * (3.0 - 2.0 * s)
	return Vector2(S * duty * (-0.5 + e), lift * pow(sin(PI * s), 0.6)) # the hoof snaps up before it swings forward


## Stride length (GLB units per cycle) and the trot→gallop mix for a GLB-space speed `v`.
static func stride(v: float) -> Dictionary:
	var g := clampf((v - 5.0) / 2.5, 0.0, 1.0)
	g = g * g * (3.0 - 2.0 * g)
	var st := clampf(0.45 + 0.1 * v, 0.45, 0.9)
	var sg := minf(2.0, 1.3 + 0.07 * v)
	return {"g": g, "S": lerpf(st, sg, g), "duty": lerpf(TROT_DUTY, GALLOP_DUTY, g), "lift": lerpf(0.09, 0.15, g)}


## Leg aim: hip → sole target (dy < 0 below, dz forward) → [rotation.x, length scale]. rotation.x > 0 swings
## the leg backward (the GLB leg hangs along -Y from its hip).
static func aim(dy: float, dz: float, rest: float) -> Vector2:
	var d := sqrt(dy * dy + dz * dz)
	return Vector2(-atan2(dz, -dy), clampf(d / rest, STRETCH.x, STRETCH.y))


## creature_visual.gd hook: `sp` is the ground speed in m/s (o.mv, or P.hs for the player's mount).
static func animate(v: Node3D, o: Dictionary, sp: float, t: float, dt: float) -> void:
	var ex: Dictionary = v.get_meta("mm_extra", {})
	var B = ex.get("boar")
	if B == null:
		return
	var vs := maxf(0.05, absf(v.scale.y)) * GLB_SC
	var vm := sp / vs # GLB-space speed
	var G := stride(vm)
	var amp := clampf(vm / 0.6, 0.0, 1.0)
	B.ph = fmod(float(B.ph) + dt * vm / float(G.S), 1000.0)
	var ph: float = B.ph
	var g: float = G.g
	v.set_meta("boar_sp", sp)
	# body: trot bounce (2 per cycle), gallop heave and rocking (1 per cycle), lower at the charge
	var trot_b := -0.022 * cos(TAU * 2.0 * ph) * (1.0 - g) * amp
	var gal_b := 0.045 * sin(TAU * ph + 0.6) * g
	var pitch := 0.1 * sin(TAU * ph - 0.5) * g + 0.06 * g
	var by := BODY_Y + trot_b + gal_b - 0.07 * g
	var body: Node3D = B.body
	body.position.y = by
	body.rotation.x = pitch
	body.rotation.z = 0.025 * sin(TAU * ph) * (1.0 - g) * amp
	var pb := Basis(Vector3.RIGHT, pitch)
	for i in 4:
		var L: Array = B.legs[i]
		var lg: Node3D = L[0]
		var rest: Vector3 = L[1]
		var len0: float = L[4]
		var hip: Vector3 = Vector3(0, by, 0) + pb * (rest - Vector3(0, BODY_Y, 0))
		hip.x = rest.x
		var off := lerpf(float(TROT_OFF[i]), float(GALLOP_OFF[i]), g)
		var f := foot(ph + off, float(G.S), float(G.duty), float(G.lift))
		var fz := rest.z + f.x * amp
		var fy := f.y * amp
		lg.position = hip
		var a := aim(fy - hip.y, fz - hip.z, len0)
		lg.rotation.x = a.x
		lg.scale = Vector3(1.0, a.y, 1.0)
	# head: tusks forward at the charge, the gore toss (jaw open), rooting about while it stands
	var pose := int(o.get("pose", 0))
	if pose == 1 and int(B.last_pose) != 1:
		B.gore = 0.35
	B.last_pose = pose
	B.gore = maxf(0.0, float(B.gore) - dt)
	var hx := 0.0
	var jx := 0.0
	if B.gore > 0.0:
		var k: float = 1.0 - float(B.gore) / 0.35
		hx = 0.3 - 0.95 * sin(PI * k) # down then flung up
		jx = 0.35 * sin(PI * k)
	elif pose == 2 or g > 0.6:
		hx = 0.3 + 0.05 * sin(TAU * ph)
	elif vm < 0.3:
		var root_k := clampf(sin(t * 0.3 + float(o.get("wob", 0.0)) * 1.3) * 2.0, 0.0, 1.0)
		hx = 0.4 * root_k + sin(t * 7.0) * 0.04 * root_k
	else:
		hx = 0.06 * sin(TAU * 2.0 * ph) * amp
	var head: Node3D = B.head
	head.rotation.x = lerpf(head.rotation.x, hx, minf(1.0, dt * 12.0))
	head.rotation.y = lerpf(head.rotation.y, sin(t * 0.7 + float(o.get("wob", 0.0))) * 0.25 if vm < 0.3 else 0.0, minf(1.0, dt * 4.0))
	var jaw = B.jaw
	if jaw is Node3D:
		(jaw as Node3D).rotation.x = float(B.jaw0) + jx
	var tail: Node3D = B.tail
	tail.rotation.z = sin(t * (9.0 if vm > 1 else 3.0)) * (0.3 if vm > 1 else 0.5)
	tail.rotation.x = -0.6 * g


## creature_visual.gd hook for a dwarf rider (o.rides): glued to the boar's saddle (so it bobs and pitches
## with the body), legs astride the saddle and over the flank plates, reins in the left hand, leaning into
## the charge. Falls back to the sim position when the boar's visual is not found.
static func seat_rider(v: Node3D, o: Dictionary, dt: float) -> void:
	var par := v.get_parent()
	var vis = par.get("visuals") if par != null else null
	var bv = (vis as Dictionary).get(String(o.rides)) if vis is Dictionary else null
	if bv is Node3D and (bv as Node3D).is_inside_tree() and v.is_inside_tree():
		var ex: Dictionary = (bv as Node3D).get_meta("mm_extra", {})
		var seat = ex.get("seat")
		if seat is Node3D:
			var ob: Basis = (seat as Node3D).global_transform.basis.orthonormalized()
			var sc := v.scale
			v.global_transform = Transform3D(ob * Basis.from_scale(sc), (seat as Node3D).global_position - ob.y * RIDER_HIP * sc.y)
	var bsp := float((bv as Node3D).get_meta("boar_sp", 0.0)) if bv is Node3D else 0.0
	var gal := clampf((bsp - 7.0) / 6.0, 0.0, 1.0)
	var legs = v.get("legs")
	if legs is Array:
		for i in (legs as Array).size():
			var lg: Node3D = legs[i]
			var s := -1.0 if i == 0 else 1.0
			lg.rotation = Vector3(-0.3, 0.0, s * 0.95)
	var ex2: Dictionary = v.get_meta("mm_extra", {})
	var torso = ex2.get("torso")
	if torso is Node3D:
		(torso as Node3D).rotation.x = lerpf((torso as Node3D).rotation.x, 0.08 + 0.3 * gal, minf(1.0, dt * 8.0))
		(torso as Node3D).rotation.y = 0.0
		(torso as Node3D).rotation.z = 0.0
	var aL = ex2.get("aL")
	if aL is Node3D and (int(o.get("af", 0)) & 8) == 0: # reins (unless the horn is at his mouth)
		(aL as Node3D).rotation.x = lerpf((aL as Node3D).rotation.x, -0.75, minf(1.0, dt * 10.0))
