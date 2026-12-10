## Barda del jabalí de guerra: láminas curvas ajustadas al cuerpo del GLB (se mide su contorno), con ribete y
## remaches, silla con perilla y borrén, gualdrapa festoneada y testera. La monta boar_visual.gd.
extends RefCounted

const ZN := 29 # rebanadas a lo largo
const AN := 21 # ángulos, del lomo (0) a la panza (π)

static var _grids := {} # "torso"/"head" -> contorno medido
static var _meshes := {} # nombre de pieza -> ArrayMesh (todos los jabalíes comparten mallas)
static var _tex: Array = [] # [albedo moteado, normales de martillado]


## Contorno de las mallas bajo `node` (sin `skip`): radio máximo por rebanada y ángulo en torno al eje y = cy.
static func _grid(key: String, node: Node3D, skip: Node, cy: float, z0: float, z1: float) -> Dictionary:
	if _grids.has(key):
		return _grids[key]
	var r := PackedFloat32Array()
	r.resize(ZN * AN)
	for found in node.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		if skip != null and (mi == skip or skip.is_ancestor_of(mi)):
			continue
		var x := Transform3D()
		var n: Node = mi
		while n != node:
			x = (n as Node3D).transform * x
			n = n.get_parent()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			var count: int = idx.size() if idx != null and idx.size() > 0 else v.size()
			for t in range(0, count - 2, 3):
				var tri := []
				for k in 3:
					tri.append(x * v[idx[t + k] if idx != null and idx.size() > 0 else t + k])
				for i in 7: # puntos dentro del triángulo: la malla es de pocos polígonos
					for j in 7 - i:
						var p: Vector3 = tri[0] + (tri[1] - tri[0]) * (i / 6.0) + (tri[2] - tri[0]) * (j / 6.0)
						var zi := int(round((p.z - z0) / (z1 - z0) * (ZN - 1)))
						if zi < 0 or zi >= ZN:
							continue
						var ai := int(round(atan2(absf(p.x), p.y - cy) / PI * (AN - 1)))
						var d := Vector2(p.x, p.y - cy).length()
						r[zi * AN + ai] = maxf(r[zi * AN + ai], d)
	# la crinera no cuenta: el lomo no sobresale de sus costados
	for zi in ZN:
		var side := 0.0
		for ai in range(3, 6):
			side = maxf(side, r[zi * AN + ai])
		for ai in 3:
			if side > 0.0:
				r[zi * AN + ai] = minf(r[zi * AN + ai], side + 0.035)
	var out := r.duplicate()
	for pass_i in 2: # rellenar huecos y suavizar
		var src := out.duplicate()
		for zi in ZN:
			for ai in AN:
				var sum := 0.0
				var w := 0.0
				var top := 0.0
				for dz in range(-1, 2):
					for da in range(-1, 2):
						var a := zi + dz
						var b := ai + da
						if a < 0 or a >= ZN or b < 0 or b >= AN or src[a * AN + b] <= 0.0:
							continue
						sum += src[a * AN + b]
						w += 1.0
						top = maxf(top, src[a * AN + b])
				if w > 0.0:
					out[zi * AN + ai] = (sum / w + top) * 0.5
	_grids[key] = {"r": out, "cy": cy, "z0": z0, "z1": z1}
	return _grids[key]


static func radius(g: Dictionary, z: float, phi: float) -> float:
	var fz := clampf((z - float(g.z0)) / (float(g.z1) - float(g.z0)) * (ZN - 1), 0.0, ZN - 1.001)
	var fa := clampf(absf(phi) / PI * (AN - 1), 0.0, AN - 1.001)
	var zi := int(fz)
	var ai := int(fa)
	var r: PackedFloat32Array = g.r
	return lerpf(lerpf(r[zi * AN + ai], r[zi * AN + ai + 1], fa - ai), lerpf(r[(zi + 1) * AN + ai], r[(zi + 1) * AN + ai + 1], fa - ai), fz - zi)


static func point(g: Dictionary, z: float, phi: float, off: float) -> Vector3:
	var r := radius(g, z, phi) + off
	return Vector3(sin(phi) * r, float(g.cy) + cos(phi) * r, z)


## Lámina: `f` (u de un borde al otro, v de delante a atrás) da el punto. Con ribete y, si se pide, remaches.
static func _plate(nm: String, parent: Node3D, f: Callable, mat: Material, rim: Material, nu := 18, nv := 6, rivets := 0, rim_r := 0.008) -> MeshInstance3D:
	if not _meshes.has(nm):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in nv + 1:
			for i in nu + 1:
				st.add_vertex(f.call(float(i) / nu, float(j) / nv))
		for j in nv:
			for i in nu:
				var a := j * (nu + 1) + i
				for k in [a, a + 1, a + nu + 2, a, a + nu + 2, a + nu + 1]:
					st.add_index(k)
		st.generate_normals()
		var edge: Array = []
		for i in nu + 1:
			edge.append(f.call(float(i) / nu, 0.0))
		for j in range(1, nv + 1):
			edge.append(f.call(1.0, float(j) / nv))
		for i in range(nu - 1, -1, -1):
			edge.append(f.call(float(i) / nu, 1.0))
		for j in range(nv - 1, -1, -1):
			edge.append(f.call(0.0, float(j) / nv))
		var rs := SurfaceTool.new()
		rs.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tube(rs, edge, rim_r)
		var pins: Array = []
		for k in rivets:
			pins.append(f.call((k + 0.5) / rivets, 0.82))
		for p in pins:
			_knob(rs, p, 0.017)
		_meshes[nm] = [st.commit(), rs.commit()]
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = _meshes[nm][0]
	mi.material_override = mat
	parent.add_child(mi)
	if rim != null:
		var e := MeshInstance3D.new()
		e.mesh = _meshes[nm][1]
		e.material_override = rim
		mi.add_child(e)
	return mi


static func _tube(st: SurfaceTool, pts: Array, r: float) -> void:
	for k in pts.size() - 1:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1]
		if a.distance_to(b) < 0.001:
			continue
		var d := (b - a).normalized()
		var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var y := d.cross(x)
		a -= d * r * 0.6 # se solapan: sin rendijas en las curvas
		b += d * r * 0.6
		for s in 5:
			var n0 := x * cos(TAU * s / 5) + y * sin(TAU * s / 5)
			var n1 := x * cos(TAU * (s + 1) / 5) + y * sin(TAU * (s + 1) / 5)
			for v in [[a, n0], [b, n0], [b, n1], [a, n0], [b, n1], [a, n1]]:
				st.set_normal(v[1])
				st.add_vertex(v[0] + v[1] * r)


static func _knob(st: SurfaceTool, at: Vector3, r: float) -> void:
	var dirs := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for pole in [Vector3.UP, Vector3.DOWN]:
		for i in 4:
			for d in [dirs[i], pole, dirs[(i + 1) % 4]]:
				st.set_normal(d)
				st.add_vertex(at + d * r)


## Metal martillado y tela: un moteado y su relieve, proyectados por los tres ejes (las láminas no llevan UV).
static func skin(m: StandardMaterial3D, bump := 0.6, scale := 2.2) -> void:
	if _tex.is_empty():
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.07
		var img := n.get_seamless_image(128, 128)
		var tone := Image.create(128, 128, false, Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				var v := 0.84 + 0.22 * img.get_pixel(x, y).r
				tone.set_pixel(x, y, Color(v, v, v))
		tone.generate_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		img.bump_map_to_normal_map(1.5)
		img.generate_mipmaps()
		_tex = [ImageTexture.create_from_image(tone), ImageTexture.create_from_image(img)]
	m.albedo_texture = _tex[0]
	m.normal_enabled = true
	m.normal_texture = _tex[1]
	m.normal_scale = bump
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale


## Toda la barda. `bard` cuelga del cuerpo y `head` es la cabeza del GLB; `seat_y` es la altura del asiento.
static func build(body: Node3D, bard: Node3D, head: Node3D, jaw: Node3D, seat_y: float, steel: StandardMaterial3D,
		gold: StandardMaterial3D, leather: StandardMaterial3D, cloth: StandardMaterial3D) -> void:
	for m in [steel, gold, leather, cloth]:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	steel.roughness = 0.5
	skin(steel, 0.25, 1.6)
	skin(leather, 0.8, 4.0)
	skin(cloth, 0.5, 7.0)
	var torso := body.get_node("jabaliTorso") as Node3D if body.has_node("jabaliTorso") else body
	var g := _grid("torso", body, head, 0.0, -0.72, 0.68) if torso != null else {}
	# crinera: tres láminas solapadas sobre la cruz
	for k in 3:
		var za := 0.44 - k * 0.125
		var wide := 0.92 + k * 0.14
		_plate("Crinet%d" % k, bard, func(u, v): return point(g, za - v * 0.16, (u - 0.5) * 2.0 * wide, 0.045 + k * 0.006 - 0.022 * v + 0.012 * sin(PI * u)), steel, gold, 20, 4, 6)
	# hombreras redondeadas a cada lado del pecho
	for s in [-1.0, 1.0]:
		_plate("Peytral" if s > 0 else "Peytral2", bard, func(u, v):
			var z: float = 0.52 - v * 0.34
			var lo := 1.02 - 0.16 * sin(PI * v)
			var hi := 1.78 + 0.42 * sin(PI * v)
			return point(g, z, s * lerpf(lo, hi, u), 0.04 + 0.025 * sin(PI * u) * sin(PI * v)), steel, gold, 10, 8, 4)
		# faldón del flanco, redondeado por abajo
		_plate("Flank" if s > 0 else "Flank2", bard, func(u, v):
			var z: float = 0.17 - v * 0.55
			var lo := 0.92
			var hi := 1.7 + 0.34 * sin(PI * v)
			return point(g, z, s * lerpf(lo, hi, u), 0.038 + 0.022 * sin(PI * u)), steel, gold, 8, 10, 0)
		# gualdrapa festoneada bajo el faldón
		_plate("Caparison" if s > 0 else "Caparison2", bard, func(u, v):
			var z: float = 0.2 - v * 0.62
			var lo := 1.55
			var hi := 2.12 + 0.2 * sin(PI * v) + 0.13 * absf(sin(v * PI * 4.0))
			return point(g, z, s * lerpf(lo, hi, u), 0.022 + 0.035 * u * u), cloth, gold, 7, 24, 0, 0.009)
	# grupera: cuatro láminas que bajan hacia la cola
	for k in 3:
		var za := -0.36 - k * 0.105
		var wide := 1.4 - k * 0.14
		_plate("Crupper" if k == 0 else "Crupper%d" % k, bard, func(u, v): return point(g, za - v * 0.13, (u - 0.5) * 2.0 * wide, 0.048 - 0.006 * k - 0.024 * v + 0.01 * sin(PI * u)), steel, gold, 22, 4, 7)
	# manta, silla con borrén y perilla, y estribos
	_plate("Blanket", bard, func(u, v): return point(g, 0.04 - v * 0.44, (u - 0.5) * 2.0 * 1.0, 0.016), cloth, gold, 20, 8)
	_plate("Saddle", bard, func(u, v):
		var z: float = 0.03 - v * 0.46
		var a: float = (u - 0.5) * 1.5
		var p: Vector3 = point(g, z, a, 0.045)
		var top: float = seat_y - 0.03 - 0.1 * (1.0 - cos(a)) + 0.13 * pow(absf(v * 2.0 - 1.0), 3.0)
		p.y = maxf(p.y, top)
		return p, leather, gold, 14, 12, 0, 0.014)
	for s in [-1.0, 1.0]:
		var low := point(g, -0.17, s * 1.75, 0.085)
		_plate("StirrupStrap%d" % int(s + 1), bard, func(u, v):
			var p := point(g, -0.17 + (u - 0.5) * 0.05, s * lerpf(0.75, 1.75, v), 0.07 + 0.015 * v)
			return p, leather, null, 2, 8)
		var ring := MeshInstance3D.new()
		ring.name = "Stirrup" if s > 0 else "Stirrup2"
		var tm := TorusMesh.new()
		tm.inner_radius = 0.043
		tm.outer_radius = 0.062
		tm.rings = 14
		tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = gold
		ring.position = low + Vector3(s * 0.01, -0.05, 0)
		ring.rotation.z = PI / 2
		bard.add_child(ring)
	# testera: del testuz al hocico, estrechándose, con una cresta y una púa
	var hg := _grid("head", head, jaw, 0.04, -0.1, 0.66)
	_plate("Chanfron", head, func(u, v):
		var z: float = -0.02 + v * 0.5
		var wide: float = lerpf(0.78, 0.34, smoothstep(0.1, 1.0, v))
		var a: float = (u - 0.5) * 2.0 * wide
		return point(hg, z, a, 0.02 + 0.026 * pow(maxf(0.0, cos(a / wide * PI * 0.5)), 6.0)), steel, gold, 14, 14)
	var horn := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.045
	cm.height = 0.2
	cm.radial_segments = 8
	horn.mesh = cm
	horn.material_override = gold
	horn.position = point(hg, 0.14, 0.0, 0.1)
	horn.rotation.x = 0.75
	head.add_child(horn)
