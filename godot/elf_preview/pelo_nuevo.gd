extends RefCounted
# v8 (sesión hair2): corona peinada desde la raya + banda trenzada de lóbulos + ondas largas coherentes.
# Pelo nuevo de la elfa: melena larga ondulada + corona de trenza (referencia: ref_hair2 / ref_hair3_ella en ~/models/pipeline/elfa_final/hair/).
# Todo se genera aquí, en espacio de malla (= esqueleto en reposo): guías sobre el cráneo que caen ondulando y no atraviesan el cuerpo,
# cintas con el atlas hair_atlas.png (misma UV/UV2 que el pelo viejo, así sirve hair.gdshader), y una trenza de 3 cabos que cruza la frente.
# Activo por defecto; PELO_VIEJO=1 conserva el pelo del GLB.

const FILAS := 84
const FILAS_CAP := 26
const PSI_NAC := 1.27      # psi del borde de la frente (nacimiento del pelo)
const PASO := 0.012                 # m entre puntos de la guía
const MARGEN_CUERPO := 0.011
var rng := RandomNumberGenerator.new()
var cs := Vector3(0, 0.0535, -0.016)      # centro y radios del cráneo (se recalculan con el cuero cabelludo)
var cr := Vector3(0.0787, 0.1035, 0.095)
var crh := Vector3(0.0787, 0.1035, 0.095)      # el cráneo real sobresale del elipsoide (frente y sienes): el pelo nace sobre esta versión mayor
var perfil: Array = []                    # por tramo de 1 cm en y: [y, hx, zc, hz]
const Y0 := 0.05
const DY := 0.01

func _bbox_cuero(raiz: Node) -> void:
	var m: MeshInstance3D = raiz.find_child("cuero", true, false)
	if m == null: return
	var a := m.get_aabb()
	cs = a.get_center(); cr = a.size * 0.5
	cr.x *= 1.0; cr.y = maxf(cr.y, 0.1)
	crh = cr * 1.09

func _perfil(raiz: Node) -> void:
	var cajas := {}
	for nombre in ["cuerpo", "vestido", "low"]:
		var m: MeshInstance3D = raiz.find_child(nombre, true, false)
		if m == null or m.mesh == null: continue
		for s in m.mesh.get_surface_count():
			var V: PackedVector3Array = m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in V:
				var lim := 0.17 if v.y > -0.40 else 0.26
				if absf(v.x) > lim or v.y > Y0 or v.y < -0.95: continue
				if nombre == "low" and absf(v.x) > 0.09: continue
				var k := int((Y0 - v.y) / DY)
				if not cajas.has(k): cajas[k] = Vector4(0.0, -9.0, 9.0, 0.0)
				var c: Vector4 = cajas[k]
				c.x = maxf(c.x, absf(v.x)); c.y = maxf(c.y, v.z); c.z = minf(c.z, v.z)
				cajas[k] = c
	var n := int((Y0 + 0.95) / DY) + 1
	for k in n:
		if cajas.has(k):
			var c: Vector4 = cajas[k]
			perfil.append([Y0 - k * DY, c.x, (c.y + c.z) * 0.5, (c.y - c.z) * 0.5])
		else:
			perfil.append(perfil[perfil.size() - 1] if perfil.size() > 0 else [Y0, 0.05, 0.0, 0.05])
	for _p in 4:      # suaviza el perfil (los vértices sueltos lo hacen dentado)
		for k in range(1, n - 1):
			for j in 1 + 3:
				perfil[k][j] = (perfil[k - 1][j] + 2.0 * perfil[k][j] + perfil[k + 1][j]) * 0.25

func _p(y: float) -> Array:
	var k := clampi(int(round((Y0 - y) / DY)), 0, perfil.size() - 1)
	return perfil[k]

# empuja un punto fuera del cráneo y del cuerpo. frente: true = el mechón cae por delante de los hombros
func _fuera(p: Vector3, frente: bool, extra: float) -> Vector3:
	var rr := cr + Vector3.ONE * (0.004 + extra)
	var d := (p - cs) / rr
	if d.length() < 1.0 and p.y > -0.02:
		p = cs + d.normalized() * rr
	if p.y <= Y0:
		var f := _p(p.y); var hx: float = f[1] + MARGEN_CUERPO + extra; var zc: float = f[2]; var hz: float = f[3] + MARGEN_CUERPO + extra
		var e := Vector2(p.x / hx, (p.z - zc) / hz)
		if e.length() < 1.0:
			if p.y > -0.13:      # a la altura de la cabeza/cuello: se aparta hacia fuera, nunca de un lado de la cara al otro
				var ee := e.normalized() if e.length() > 0.001 else Vector2(1.0, 0.0)
				p.x = ee.x * hx; p.z = zc + ee.y * hz
			else:
				var zz := hz * sqrt(maxf(1.0 - e.x * e.x, 0.0))
				p.z = (zc + zz + 0.002) if frente else (zc - zz - 0.002)
	return p


func sgn_w(a: float) -> float:
	return 1.0 if a >= 0.0 else -1.0


var lam_m := 0.30
var fase2 := 1.0
# buffers de malla (miembros para que los constructores de cintas los compartan)
var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array(); var uv2 := PackedVector2Array()
var cols := PackedColorArray(); var bones := PackedInt32Array(); var wts := PackedFloat32Array(); var idx := PackedInt32Array()
var ruta: Array = []      # trenza: muestras [psi, lam, alfa, theta]

var xt_grp := -1.0
var raiz_fade := 1.0      # COLOR.a: 0 = el mechón nace con la raíz transparente (nacimiento suave); 1 = normal
func _add(pos: Vector3, nor: Vector3, uv: Vector2, u2: Vector2, sh: float = 1.0) -> void:
	var w: Array = _pesos(pos.y, pos.z < cs.z-.034)
	cols.append(Color(sh, sh, sh, raiz_fade)); verts.append(pos); norms.append(nor); uvs.append(uv); uv2.append(u2)
	bones.append_array([w[0], w[1], 0, 0]); var pa: float = w[2]
	if w[0] != w[1]: wts.append_array([pa, 1.0 - pa, 0.0, 0.0])
	else: wts.append_array([1.0, 0.0, 0.0, 0.0])

# punto sobre el cráneo: psi = ángulo en el plano sagital (0 arriba, + hacia la frente), lam = ángulo lateral desde la raya (0 raya, 1.57 a la altura de la oreja)
func _skull(psi: float, lam: float, lev: float) -> Vector3:
	var d := Vector3(sin(lam), cos(lam) * cos(psi), cos(lam) * sin(psi))
	var q := cs + d * crh
	return q + (d / crh).normalized() * lev

func _norm_skull(p: Vector3) -> Vector3:
	return ((p - cs) / (crh * crh)).normalized()

func _lamB(psi: float) -> float:      # lam de la trenza en ese psi (la ruta es monótona en psi)
	for i in ruta.size() - 1:
		var a: Array = ruta[i]; var b: Array = ruta[i + 1]
		if psi <= a[0] and psi >= b[0]:
			var t: float = (a[0] - psi) / maxf(a[0] - b[0], 0.0001)
			return lerpf(a[1], b[1], t)
	return 0.0

func _thB(alfa: float) -> float:      # theta de la trenza en ese alfa (|alfa|)
	var best := 0.0; var bd := 9.0
	for r in ruta:
		var d: float = absf(r[2] - alfa)
		if d < bd: bd = d; best = r[3]
	return best

func _guia(alfa: float, theta: float, largo: float, frente: bool, fase: float, amp: float, marco: bool = false) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var sgn := 1.0 if alfa >= 0.0 else -1.0
	var th_sale := maxf(1.42 + rng.randf() * 0.14, theta + 0.10)
	var al_sale := alfa
	if marco: al_sale = alfa + sgn * rng.randf_range(0.10, 0.30); th_sale = rng.randf_range(1.22, 1.34)
	elif frente: al_sale = sgn * rng.randf_range(1.40, 1.67)
	else: al_sale = alfa + rng.randf_range(-0.15, 0.15)
	var n_s := 14
	var p := Vector3.ZERO
	for i in n_s + 1:
		var t := float(i) / float(n_s)
		var e := t * t * (3.0 - 2.0 * t)
		var al := lerpf(alfa, al_sale, e); var th := lerpf(theta, th_sale, t)
		p = cs + Vector3(crh.x * sin(th) * sin(al), crh.y * cos(th), crh.z * sin(th) * cos(al)) + Vector3(sin(th) * sin(al) * 0.005, cos(th) * 0.005, sin(th) * cos(al) * 0.005)
		pts.append(p)
	if not frente:
		# From the actual skull root directly into a single, almost vertical fall.
		# Avoid pushing a loose trajectory around the nape/shoulder profile: that
		# produced a short, shelf-like curl before the long lengths.
		var col := clampf((absf(alfa) - 1.50) / (PI - 1.50),0.0,1.0)
		var rootp := pts[-1]
		var side := sgn * lerpf(.140,.001,col)
		var tex_w := clampf(xt_grp-.143,-.090,.090)*.16
		var thick := .008*cos(alfa*9.5+fase*.61)
		var nback := maxi(13,int((rootp.y+largo)/PASO))
		for bi in range(1,nback+1):
			var t := float(bi)/float(nback)
			var y := lerpf(rootp.y,-largo,t)
			var drop := smoothstep(.015,.247,rootp.y-y)
			var thinning := 1.0-.10*smoothstep(.34,1.0,t)
			var x := lerpf(rootp.x,side*thinning+tex_w,drop)
			# Restore the visible flowing S locks while keeping every lock centered
			# on its vertical guide. Phase follows world height, not strand length.
			var yy := -y
			var env := smoothstep(.10,.30,yy)*(.77+.21*smoothstep(.48,.83,yy))
			var phase := TAU*maxf(0.0,yy-.060)/(.284+.021*cos(alfa*.7))+.41*sin(alfa*2.9)+fase*.10
			x += amp*env*(.73+.13*sin(fase*.91))*sin(phase)
			var zt := -.113 - .083 * smoothstep(.02,.78,-y) - .026*smoothstep(.24,.75,-y)
			zt += .018*pow(absf(x)/.155,1.8) + thick
			zt += amp*.34*env*cos(phase+.62)
			var z := lerpf(rootp.z,zt,drop)
			if y < -.12:
				var f := _p(y)
				var rx: float = f[1]+.010
				var rz: float = f[3]+.010
				var need: float = f[2]-rz*sqrt(maxf(0.0,1.0-(x/rx)*(x/rx)))-.005-.011*smoothstep(.32,.68,-y)
				# Soft maximum: remain outside the gown without a sudden change
				# in the guide's direction at the clearance boundary.
				var a0 := -z; var a1 := -need
				z = -.5*(a0+a1+sqrt((a0-a1)*(a0-a1)+.000030))
			pts.append(Vector3(x,y,z))
		for pass_i in 4:
			for j in range(15,pts.size()-1):
				pts[j]=pts[j].lerp((pts[j-1]+pts[j+1])*.5,.34)
		return pts

	var dir := (pts[pts.size() - 1] - pts[maxi(pts.size() - 3, 0)]).normalized()
	var xt := sgn * ((0.092 + 0.035 * rng.randf()) if marco else ((xt_grp + 0.012 * rng.randf()) if xt_grp >= 0.0 else (0.05 + 0.20 * rng.randf())))      # los mechones del mismo grupo caen juntos (antes cada uno iba a su ancho y se cruzaban)
	var arc := 0.0
	var base := PackedVector3Array(); base.append(p)
	var q := p
	var ymin := -largo
	for i in 120:
		var g := Vector3(0, -1, 0)
		var h := clampf(arc / 0.10, 0.0, 1.0)
		dir = (dir * (1.0 - 0.30 * h) + g * (0.30 * h + 0.05)).normalized()
		dir.x += (xt - q.x) * 0.9 * h * PASO
		q += dir * PASO; arc += PASO
		if q.y < -0.056:
			var f := _p(q.y); var zt: float = f[2] + f[3] + 0.014
			q.z += (zt - q.z) * .17 * smoothstep(.054,.235,-q.y)
		if frente and q.y > -0.13 and q.y < 0.0: q.x += sgn * 0.0012
		base.append(q)
		if q.y < ymin: break
	# ondas en S grandes y coherentes: misma longitud de onda y deriva para todos (los vecinos ondulan en bloque), amplitud que crece con la caída
	var out := PackedVector3Array()
	for i in pts.size(): out.append(pts[i])
	arc = 0.0
	for i in range(1, base.size()):
		arc += PASO
		var r := clampf((arc - 0.03) / 0.16, 0.0, 1.0)
		var o := base[i]
		var yy := -base[i].y
		var env := r * (0.80 + 0.35 * sin(yy * 5.0 + fase2)) * (1.0 + 0.25 * clampf(yy / 0.5, 0.0, 1.0))      # más ancha hacia las puntas
		var w := amp * env
		var drift := 0.8 * sin(yy * 6.5 + fase2 * 1.7)
		var wf := w * (0.85 if frente else 0.27)
		o.x += (sgn if frente else 1.0) * wf * sin(TAU * yy / lam_m + fase + drift)      # atrás las dos mitades ondulan en la misma dirección (no en espejo): sin rombo central
		o.z += wf * 0.45 * cos(TAU * yy / lam_m * 0.9 + fase + 0.9 + drift)
		if frente:
			var clearface := smoothstep(.032,.070,o.z)*smoothstep(-.123,-.053,o.y)*(1.0-smoothstep(.047,.100,o.y))
			o.x = lerpf(o.x,sgn*maxf(absf(o.x),.068),clearface)
			if o.y < -.10: o.x = sgn * maxf(sgn * o.x, lerpf(.063,.141,smoothstep(.078,.38,-o.y)))
		out.append(_fuera(o, frente, 0.0))
	for _s in 3:
		for i in range(1, out.size() - 1):
			out[i] = out[i].lerp((out[i - 1] + out[i + 1]) * 0.5, 0.40)
	for i in range(pts.size(), out.size()): out[i] = _fuera(out[i], frente, 0.0)
	return out

func _catmull(P: PackedVector3Array, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var m := P.size()
	for k in n:
		var t := float(k) / float(n - 1) * float(m - 1)
		var i := clampi(int(t), 0, m - 2); var u := t - i
		var p0 := P[maxi(i - 1, 0)]; var p1 := P[i]; var p2 := P[i + 1]; var p3 := P[mini(i + 2, m - 1)]
		out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u))
	return out

func _pesos(y: float, behind: bool = false) -> Array:      # [hueso a, hueso b, peso de a]  (0 Head, 1 Neck, 2 Chest)
	if behind:
		if y > -.095: return [0,1,1.0]
		if y > -.212: return [0,1,smoothstep(-.212,-.095,y)]
		if y > -.392: return [1,2,smoothstep(-.392,-.212,y)]
		return [2,2,1.0]

	if y > -0.10: return [0, 1, 1.0]
	if y > -0.26: return [0, 1, clampf((y + 0.26) / 0.16, 0.0, 1.0)]
	if y > -0.45: return [1, 2, clampf((y + 0.45) / 0.19, 0.0, 1.0)]
	return [2, 2, 1.0]


# cinta de un mechón. forma 0 = melena (se afina a la punta), 1 = corona (huso, pegada al cráneo)
func _cinta(C: PackedVector3Array, anch: float, col: int, lift: float, abre: float, azar: float, capa: int, forma: int) -> void:
	var n := C.size()
	var base := verts.size()
	for i in n:
		var u := float(i) / float(n - 1)
		var T := (C[mini(i + 1, n - 1)] - C[maxi(i - 1, 0)]).normalized()
		var N: Vector3
		if forma >= 1: N = _norm_skull(C[i])
		else: N = Vector3(C[i].x, 0.0, C[i].z).normalized() if (C[i].y < 0.0) else (C[i] - cs).normalized()
		N = N - T * N.dot(T)
		N = N.normalized() if N.length() > 0.01 else Vector3(0, 0, 1)
		if forma == 0: N = N.rotated(T, 0.30 * sin(u * 5.0 + azar * 20.0) * smoothstep(0.22, 0.45, u))
		var S := T.cross(N).normalized()
		var wd: float
		var c: Vector3
		if forma == 2:
			wd = anch * (0.80 + 0.20 * sin(u * PI))      # raíz ancha: tapa el nacimiento sin triángulos de piel
			c = C[i] + N * lift + S * abre * sin(u * PI)
		elif forma == 1:
			wd = anch * (0.28 + 0.72 * pow(sin(u * PI), 0.6)) * (1.0 + 0.10 * sin(u * 9.0 + azar * 30.0))      # nace afilado: borde suave, sin corte plano
			c = C[i] + N * lift + S * abre * sin(u * PI)
		else:
			wd = anch * lerpf(1.45, 0.07, pow(u, 0.8)) * (1.0 + 0.12 * sin(u * 11.0 + azar * 30.0))
			c = C[i] + N * lift * smoothstep(0.10, 0.40, u) + S * abre * u * u
		var sh := 0.82 + 0.18 * float(capa) / 5.0      # capas más parecidas: menos escalones de luz entre cintas
		if forma == 0:
			var face_edge := smoothstep(.028,.070,c.z)*smoothstep(-.115,-.045,c.y)*(1.0-smoothstep(.049,.097,c.y))
			wd *= 1.0-.33*face_edge

		if forma == 0:
			# The last overlying lock at the root of the ear only.
			var yy := c.y
			var xx := absf(c.x)
			var target_x := .103 + .31*(yy-.029)
			var pos_weight := exp(-pow((yy-.030)/.026,2.0)-pow((xx-target_x)/.015,2.0))
			var z_weight := smoothstep(-.058,-.026,c.z)*(1.0-smoothstep(-.006,.030,c.z))
			var shift := smoothstep(.20,.62,pos_weight*z_weight)
			c.z -= .010*shift
			c.x -= .0026*sgn_w(c.x)*shift
		var va := 0.001 + 0.998 * u
		_add(c - S * wd * 0.5, N, Vector2((col + 0.015) / 8.0, va), Vector2(u, azar), sh)
		_add(c + S * wd * 0.5, N, Vector2((col + 0.015 + 0.97) / 8.0, va), Vector2(u, azar), sh)
	for i in n - 1:
		var o := base + i * 2
		idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])

# lóbulo de trenza: rombo abombado inclinado; los vecinos alternan la inclinación y forman la espiga del trenzado
func _lobulo(c: Vector3, N: Vector3, T: Vector3, B: Vector3, ang: float, largo: float, ancho: float, domo: float, v0: float, azar: float, sh0: float) -> void:
	var e1 := T.rotated(N, ang); var e2 := B.rotated(N, ang)
	var NU := 7; var NV := 5
	var base := verts.size()
	for i in NU:
		var a := lerpf(-1.0, 1.0, float(i) / float(NU - 1))
		var hw := ancho * pow(maxf(1.0 - pow(absf(a), 2.6), 0.0), 0.55)      # extremos romos: cuerda redondeada, no hoja
		for j in NV:
			var b := lerpf(-1.0, 1.0, float(j) / float(NV - 1))
			var h := domo * (1.0 - a * a) * (1.0 - 0.7 * b * b)
			var pos := c + e1 * (a * largo * 0.5) + e2 * (b * hw * 0.5) + N * h
			var nn := (N + e1 * a * 0.9 + e2 * b * 0.6).normalized()
			var sh := sh0 * (0.62 + 0.38 * (1.0 - a * a) * (1.0 - 0.5 * b * b))
			_add(pos, nn, Vector2((7.0 + 0.04 + 0.92 * (b * 0.5 + 0.5)) / 8.0, v0 + 0.18 * (a * 0.5 + 0.5)), Vector2(0.5, azar), sh)
	for i in NU - 1:
		for j in NV - 1:
			var o := base + i * NV + j
			idx.append_array([o, o + 1, o + NV, o + 1, o + NV + 1, o + NV])

func _banda_trenza(Cc: PackedVector3Array, ancho: float, paso: float, domo: float, afina: float) -> void:
	# Trenza de 3 cabos vista de frente: espiga. Cada paso pone un cabo grueso y redondeado que cruza en diagonal de un borde hacia el centro, alternando lados; se solapan como en la referencia.
	var L := PackedFloat32Array(); L.append(0.0)
	for i in range(1, Cc.size()): L.append(L[i - 1] + (Cc[i] - Cc[i - 1]).length())
	var total: float = L[L.size() - 1]
	var k := 0; var s := 0.0
	while s < total:
		var i := 1
		while i < L.size() - 1 and L[i] < s: i += 1
		var f := (s - L[i - 1]) / maxf(L[i] - L[i - 1], 0.00001)
		var c0 := Cc[i - 1].lerp(Cc[i], f)
		var T := (Cc[mini(i + 1, Cc.size() - 1)] - Cc[maxi(i - 2, 0)]).normalized()
		var N := _norm_skull(c0); N = (N - T * N.dot(T)).normalized()
		var B := T.cross(N).normalized()
		var u := s / total
		var esc := (1.0 - afina * smoothstep(0.7, 1.0, u)) * (0.50 + 0.50 * smoothstep(0.0, 0.10, u))      # la trenza nace más fina en la frente: sin bultos
		var lado := -1.0 if k % 2 == 0 else 1.0
		var cc: Vector3 = c0 + B * lado * ancho * 0.24 * esc + N * (0.0008 * float(k % 2))
		var ang := lado * 0.80      # diagonal hacia el centro de la banda
		_lobulo(cc, N, T, B, ang, ancho * 1.05 * esc, paso * 1.9 * esc, domo * esc * (1.0 + 0.15 * float(k % 2)), 0.02 + 0.55 * rng.randf(), rng.randf(), 0.84 + 0.16 * float(k % 2))
		k += 1; s += paso * 0.5

# Capa de volumen de TRELLIS bajo los hombros: la melena de TRELLIS (assets/elfa_hair_trellis.glb) rellena el fondo (se ve el vestido a través de las cintas) y las cintas de arriba dan la hebra.
func _trellis_capa(raiz: Node, viejo: MeshInstance3D, skin: Skin) -> void:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path("res://elf_preview/assets/elfa_hair_trellis.glb"), st) != OK: print("PELO TRELLIS: no carga"); return
	var scn := doc.generate_scene(st)
	var mis := scn.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty(): return
	var msh: Mesh = (mis[0] as MeshInstance3D).mesh
	var ar := msh.surface_get_arrays(0)
	var V: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var mat0 := msh.surface_get_material(0) as BaseMaterial3D
	var sy := 0.90; var sxz := 0.78; var yaw := PI; var extra := 0.012; var atras := 0.04
	var ycorte := float(OS.get_environment("PELO_YCORTE")) if OS.get_environment("PELO_YCORTE") != "" else -0.10      # solo por debajo de la mandíbula: arriba mandan la corona y la trenza
	var oy := cs.y + cr.y + 0.010 - 0.5 * sy
	var rot := Basis(Vector3.UP, yaw)
	var nv := PackedVector3Array(); nv.resize(V.size()); var nn := PackedVector3Array(); nn.resize(V.size())
	var bn := PackedInt32Array(); bn.resize(V.size() * 4); var wt := PackedFloat32Array(); wt.resize(V.size() * 4)
	for i in V.size():
		var q := rot * V[i]
		var ke := lerpf(sxz, sxz * 1.28, smoothstep(0.05, 0.38, q.y))
		var p := Vector3(q.x * ke + cs.x, q.y * sy + oy, q.z * ke + cs.z - atras * smoothstep(0.15, -0.25, q.y))
		p = _fuera(p, p.z > float(_p(p.y)[2]), extra)
		nv[i] = p
		var w: Array = _pesos(p.y); var pa: float = w[2]
		bn[i * 4] = w[0]; bn[i * 4 + 1] = w[1]
		if w[0] != w[1]: wt[i * 4] = pa; wt[i * 4 + 1] = 1.0 - pa
		else: wt[i * 4] = 1.0
	var ix3 := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		if nv[ix[t]].y > ycorte or nv[ix[t + 1]].y > ycorte or nv[ix[t + 2]].y > ycorte: continue
		if nv[ix[t]].z > cs.z or nv[ix[t + 1]].z > cs.z or nv[ix[t + 2]].z > cs.z: continue      # solo el fondo de atrás: delante lo cubren las cintas y el volumen asomaba en láminas
		ix3.append(ix[t]); ix3.append(ix[t + 1]); ix3.append(ix[t + 2])
	for t in range(0, ix3.size(), 3):
		var fnm := (nv[ix3[t + 1]] - nv[ix3[t]]).cross(nv[ix3[t + 2]] - nv[ix3[t]])
		nn[ix3[t]] += fnm; nn[ix3[t + 1]] += fnm; nn[ix3[t + 2]] += fnm
	for i in nn.size(): nn[i] = nn[i].normalized()
	var a2 := []; a2.resize(Mesh.ARRAY_MAX)
	a2[Mesh.ARRAY_VERTEX] = nv; a2[Mesh.ARRAY_NORMAL] = nn; a2[Mesh.ARRAY_TEX_UV] = ar[Mesh.ARRAY_TEX_UV]
	a2[Mesh.ARRAY_BONES] = bn; a2[Mesh.ARRAY_WEIGHTS] = wt; a2[Mesh.ARRAY_INDEX] = ix3
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform sampler2D tex : source_color, filter_linear_mipmap;\nuniform vec3 plata : source_color = vec3(0.58, 0.57, 0.59);\nvoid fragment(){ vec3 c = texture(tex, UV).rgb; float l = dot(c, vec3(0.333)); ALBEDO = plata * (0.55 + 0.75 * smoothstep(0.05, 0.9, l)); ROUGHNESS = 0.55; SPECULAR = 0.3; }"
	var m2 := ShaderMaterial.new(); m2.shader = sh
	if mat0 != null: m2.set_shader_parameter("tex", mat0.albedo_texture)
	if OS.get_environment("PELO_COLOR") == "rubia": m2.set_shader_parameter("plata", Color(0.70, 0.57, 0.38))
	var mi := MeshInstance3D.new(); mi.name = "pelo_volumen"; mi.mesh = am; mi.material_override = m2
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	viejo.get_parent().add_child(mi); mi.skeleton = viejo.skeleton; mi.skin = skin
	scn.free()
	print("PELO TRELLIS (volumen): ", nv.size(), " vértices, ", ix3.size() / 3, " triángulos")

# La coronilla es una sola superficie por lado, no un mosaico de tarjetas.
# U recorre la raya y V sigue las hebras peinadas hacia la sien y la nuca.
var frente_real := PackedFloat32Array()

func _frente_fitted(p: Vector3, gap: float) -> Vector3:
	const NX := 193
	const NY := 124
	if frente_real.size() != NX*NY or p.z < .018 or absf(p.x) > .102:
		return p
	var fx := (p.x+.105)/.0011
	var fy := (p.y-.030)/.0011
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	if ix < 0 or ix >= NX-1 or iy < 0 or iy >= NY-1: return p
	var a := iy*NX+ix
	var zs := Vector4(frente_real[a],frente_real[a+1],frente_real[a+NX],frente_real[a+NX+1])
	if minf(minf(zs.x,zs.y),minf(zs.z,zs.w))<.010: return p
	var z := lerpf(lerpf(zs.x,zs.y,(fx-float(ix))),lerpf(zs.z,zs.w,(fx-float(ix))),(fy-float(iy)))
	var dst := maxf(p.z,z+gap)
	var use := (1.0-smoothstep(.077,.101,absf(p.x)))*smoothstep(.016,.040,p.z)
	p.z = lerpf(p.z,dst,use)
	return p

func _q_corona(u: float, v: float, side: float, lift: float = 0.0) -> Vector3:
	var root := 1.101 - .049*exp(-pow(v/.24,2.0)) - .034 * exp(-pow((v-.34)/.23,2.0)) + .396 * v*v + .0035*sin(18.0*v+side*.8)
	var back := -1.57 + .14 * v
	var psi := lerpf(root, back, u) - .17 * sin(v * PI) * sin(PI * u)
	var lam := 1.455 * pow(maxf(v,0.0),.96)
	var fullness := .0021 + .0057 * sin(PI * pow(v,.70)) * (.68 + .32 * sin(PI*u))
	fullness += .00115 * sin(u*39.0+.9*sin(v*5.0)+side*.25) * smoothstep(.08,.31,v) * (1.0-smoothstep(.72,.99,v))
	fullness += .00060*sin(u*74.0+.58*sin(v*9.5+u*.88)) * sin(PI*v)
	fullness += (.0069+.00115*sin(u*24.0+side*.35)) * pow(maxf(sin(PI*v),0.0),.84) * (1.-.52*smoothstep(.70,1.0,u))
	var p := _skull(psi,side*lam,fullness+lift)
	var gap := .0062 + lift + .00055 * sin(v*PI) * (0.50+0.50*sin(u*63.0 + .84*sin(v*5.0)))
	return _frente_fitted(p,gap)

func _corona_continua(viejo: MeshInstance3D, skin: Skin) -> void:
	const NU := 184
	const NV := 92
	var vv := PackedVector3Array()
	var no := PackedVector3Array()
	var uv := PackedVector2Array()
	var tan := PackedFloat32Array()
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	var ix := PackedInt32Array()
	for side: float in [-1.0,1.0]:
		var start := vv.size()
		for i in range(NU+1):
			for j in range(NV+1):
				var u := float(i)/NU
				var v := float(j)/NV
				var p := _q_corona(u,v,side)
				var T := (_q_corona(u+.0007,v,side)-p).normalized()
				var B := (_q_corona(u,v+.0007,side)-p).normalized()
				var n := T.cross(B).normalized()
				if n.dot(p-cs)<0.0: n=-n
				var sign_t := 1.0 if n.cross(T).dot(B)>=0.0 else -1.0
				vv.append(p); no.append(n); uv.append(Vector2(u,v))
				tan.append_array([T.x,T.y,T.z,sign_t])
				bo.append_array([0,0,0,0]); we.append_array([1.0,0.0,0.0,0.0])
		for i in NU:
			for j in NV:
				var a := start+i*(NV+1)+j
				var b := a+1
				var c := a+NV+1
				var e := c+1
				if side > 0.0: ix.append_array([a,b,c,b,e,c])
				else: ix.append_array([a,c,b,b,c,e])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vv; arr[Mesh.ARRAY_NORMAL] = no
	arr[Mesh.ARRAY_TANGENT] = tan; arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_BONES] = bo; arr[Mesh.ARRAY_WEIGHTS] = we
	arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var mi := MeshInstance3D.new(); mi.name = "coronilla_raya"; mi.mesh = mesh
	var mat := ShaderMaterial.new(); mat.shader = preload("res://elf_preview/corona_raya.gdshader")
	mi.material_override = mat
	viejo.get_parent().add_child(mi); mi.skeleton = viejo.skeleton; mi.skin = skin

# Controlled groups of atlas strand ribbons add visible locks over the continuous scalp.
# Their flow is traced on the fitted crown. Nothing extends past the root edge.
func _capas_corona() -> void:
	for side: float in [-1.0,1.0]:
		for group in 21:
			var u_part := .123+.825*float(group)/20.0
			var u_exit := clampf(u_part + .068*sin(PI*u_part)+rng.randf_range(.014,.064),.052,.982)
			var arch := rng.randf_range(-.016,.031)
			var swell := rng.randf_range(.0025,.0052)
			var collar := rng.randf_range(.54,.91)
			var count := 8 if group<14 else 7
			for i in count:
				var spread := (float(i)/maxf(float(count-1),1.0)-.5)
				var ur := clampf(u_part+spread*.035+rng.randf_range(-.005,.005),.025,.974)
				var ue := clampf(u_exit+spread*.064,.029,.990)
				var vs := rng.randf_range(.045,.100)+.021*absf(spread)
				var ve := collar + rng.randf_range(-.035,.059)
				var ribbon := PackedVector3Array()
				var softness := pow(maxf(0.0,1.0-absf(spread)*1.25),1.35)
				for k in 27:
					var f := float(k)/26.0
					var t := smoothstep(0.0,1.0,f)
					var pu := lerpf(ur,ue,t) + arch*sin(PI*t) + .0025*sin(7.*t+float(group)*.71)
					var pv := lerpf(vs,ve,f)
					var mass := .0008+swell*softness*sin(PI*pow(f,.80))+.0009*absf(spread)*sin(2.0*PI*f)
					ribbon.append(_q_corona(pu,pv,side,mass))
				raiz_fade = 0.0
				var ancho := rng.randf_range(.0041,.0075) * (1.0+.15*softness)
				_cinta(ribbon,ancho,2+(group+i)%4,0.0,.0006*spread,rng.randf(),1+i%4,1)
	raiz_fade = 0.0

func _trenzado_tubular(c: PackedVector3Array, width: float, taper: float) -> void:
	var arc := PackedFloat32Array([0.0])
	for k in range(1,c.size()): arc.append(arc[-1]+c[k].distance_to(c[k-1]))
	var length := arc[-1]
	for strand in 3:
		var ps := PackedVector3Array()
		var refs := PackedVector3Array()
		for k in c.size():
			var u: float = arc[k]/length
			var P := c[k]
			var T := (c[mini(k+1,c.size()-1)]-c[maxi(k-1,0)]).normalized()
			var N := _norm_skull(P)
			var B := T.cross(N).normalized()
			var amp := (.095+.905*smoothstep(0.0,.15,u)) * (1.0-taper*smoothstep(.76,1.0,u))
			var phi: float = TAU*arc[k]/.050 + TAU*float(strand)/3.0
			ps.append(P+B*width*.305*cos(phi)*amp + N*(.31*sin(phi*2.0)+.11)*width*amp)
			refs.append(N)
		var base := verts.size()
		const SIDES := 10
		for k in ps.size():
			var u: float = arc[k]/length
			var T := (ps[mini(k+1,ps.size()-1)]-ps[maxi(k-1,0)]).normalized()
			var B := T.cross(refs[k]).normalized()
			var N := B.cross(T).normalized()
			var radius := width * (.095+.905*smoothstep(0.,.14,u)) * (1.0-taper*smoothstep(.78,1.0,u))
			radius *= .268 * (1.0 + .11 * sin(arc[k]*143.0 + float(strand)))
			for j in range(SIDES+1):
				var z := float(j)/SIDES
				var phi := TAU*z
				var no := (N*cos(phi)+B*sin(phi)*1.13).normalized()
				var vp := ps[k]+(N*cos(phi)*.81+B*sin(phi))*radius
				_add(vp,no,Vector2((7.025+.94*z)/8.0,clampf(.012+fposmod(arc[k]*9.0,1.0)*.975,.01,.99)),Vector2(.025,float(strand)*.21),.89+.10*maxf(0.0,cos(phi)))
		for k in range(ps.size()-1):
			for j in SIDES:
				var a := base+k*(SIDES+1)+j
				var b := a+1; var f := a+(SIDES+1); var q := f+1
				idx.append_array([a,f,b,b,f,q])

func montar(raiz: Node, hmat: ShaderMaterial) -> void:
	var viejo: MeshInstance3D = raiz.find_child("pelo", true, false)
	if viejo == null or viejo.skeleton.is_empty(): print("PELO NUEVO: no encuentro pelo/skeleton"); return
	var sk: Skeleton3D = viejo.get_node(viejo.skeleton)
	var hb := sk.find_bone("Head"); var nb := sk.find_bone("Neck"); var cb := sk.find_bone("Chest")
	if hb < 0 or nb < 0 or cb < 0: print("PELO NUEVO: faltan huesos"); return
	_bbox_cuero(raiz); _perfil(raiz)
	frente_real = FileAccess.get_file_as_bytes("res://elf_preview/coronilla_frente.f32").to_float32_array()
	rng.seed = 2026
	var skin := Skin.new()
	for b in [hb, nb, cb]: skin.add_bind(b, sk.get_bone_global_rest(b).affine_inverse())
	# ---------------- 1) ruta de la trenza (psi, lam): sale junto a la raya, cruza sobre la oreja y se junta atrás
	var ctrl := [[1.08,.24],[1.013,.47],[.845,.71],[.615,.93],[.27,1.115],[-.09,1.13],[-.47,1.02],[-.83,.77],[-1.19,.38],[-1.43,.023]]
	var cp := PackedVector3Array()
	for c in ctrl: cp.append(Vector3(c[0], c[1], 0.0))
	var cr_ := _catmull(cp, 80)
	for q in cr_:
		var p := _skull(q.x, q.y, 0.0); var d := p - cs
		ruta.append([q.x, q.y, absf(atan2(d.x / crh.x, d.z / crh.z)), acos(clampf(d.y / crh.y, -1.0, 1.0))])
	_corona_continua(viejo,skin)
	_capas_corona()
	# Two swept braids sit inside the silhouette and meet behind the head.
	for lado: float in [-1.0,1.0]:
		var tr := PackedVector3Array()
		for ii in cr_.size():
			var q: Vector3 = cr_[ii]
			var entry := smoothstep(0.0,0.18,float(ii)/float(cr_.size()-1))
			var point := _skull(q.x,lado*q.y,lerpf(-.0038,.0075,entry))
			tr.append(_frente_fitted(point,lerpf(-.003,.0042,entry)))
		_trenzado_tubular(_catmull(tr,256),.0170,.37)
		# Face wisps are separated from the scalp instead of piling onto the part.
		for k in 34:
			var vt := rng.randf_range(.23,.82)
			var uu := rng.randf_range(-.018,.013)
			var wisp := PackedVector3Array()
			for j in 17:
				var t := float(j)/16.0
				wisp.append(_q_corona(uu+lerpf(-.015,.13,t),clampf(vt+lerpf(-.04,.18,t),.007,.95),lado,.00035+.0013*sin(t*PI)))
			raiz_fade = 0.0
			_cinta(wisp,rng.randf_range(.00034,.00079),4+rng.randi()%2,0.0,0.0,rng.randf(),3,1)
	var cradle := PackedVector3Array()
	for k in 21:
		var t := float(k)/20.0
		cradle.append(_skull(lerpf(-1.39,-1.62,t),0.,.0112+.003*t))
	var crown_end := cradle[-1]
	for k in 10:
		var t := float(k+1)/10.0
		cradle.append(crown_end+Vector3(.003*sin(t*PI),-.113*t,-.019*t))
	_trenzado_tubular(_catmull(cradle,115),.0175,.75)
	raiz_fade = 0.0
	# ---------------- 4) melena larga: mechones en grupos (hebras vecinas comparten onda y fase), nacen bajo la trenza
	var nloc := 250
	for l in nloc:
		var sg := -1.0 if l % 2 == 0 else 1.0
		var alfa0 := rng.randf_range(0.95, PI) * sg      # el pelo largo de delante arranca a los lados de la cara (no sobre la frente ni los ojos)
		var aa := absf(alfa0)
		var thB := _thB(aa)
		if aa < ruta[0][2]: continue
		var theta0 := rng.randf_range(thB + 0.10, 1.55)
		if theta0 > 1.55: continue
		var largo0 := rng.randf_range(0.67, 1.01) * (1.0 + 0.08 * sin(alfa0 * 2.3 + 0.5))
		var amp0 := 0.035 * rng.randf_range(0.90, 1.12) * (1.0 + 0.2 * sin(aa * 1.3 + 0.7))      # simétricos en |alfa|: las dos mitades ondulan juntas y no se cruzan en el centro
		lam_m = 0.207 * (1.0 + 0.10 * sin(aa * 0.7 + 1.1)) * rng.randf_range(0.98, 1.03)
		var fase0 := 5.0 * sin(alfa0) + 0.7 * sin(2.0 * alfa0 + 0.6) + rng.randf() * 0.10      # frente de onda inclinado y distinto por columna (continuo en el centro)      # el frente de onda se inclina suave de lado a lado (continuo en el centro)
		var gc := rng.randi() % 4
		var gcol := gc if gc < 2 else 2 + gc % 2
		var gfrente := absf(alfa0) < 1.55
		xt_grp = rng.randf_range(0.05, 0.25)
		var nst := 11 if gfrente else 17      # los mechones de delante son gruesos y compactos (antes cuerdas finas sueltas)
		for s in nst:
			var alfa := alfa0 + rng.randf_range(-0.04, 0.04)
			var theta := clampf(theta0 + rng.randf_range(-0.04, 0.04), thB + 0.02, 1.56)
			var frente := absf(alfa) + (rng.randf() - 0.5) * .11 < 1.55
			var fino := rng.randf() < (0.06 if gfrente else 0.18)
			var anch := rng.randf_range(0.010, 0.020) * (1.32 if frente else 1.18) if not fino else rng.randf_range(0.006, 0.011)
			var largo := largo0 * rng.randf_range(0.93, 1.07)
			var col := gcol if not fino else 4 + rng.randi() % 2
			var g := _guia(alfa, theta, largo, frente, fase0 + rng.randf_range(-0.30, 0.30) * (0.35 if gfrente else 1.0), amp0 * rng.randf_range(0.9, 1.1) * (1.4 if fino else 1.0), false)
			if g.size() < 6: continue
			var capa := rng.randi() % 6
			_cinta(_catmull(g, FILAS), anch, col, float(capa) * 0.0030 + rng.randf_range(0.0, 0.003), rng.randf_range(-0.024, 0.024), rng.randf(), capa, 0)
	# ---------------- 5) mechones que enmarcan la cara: finos, desde el arranque de la trenza, caen por delante de la oreja
	for m in (0 if OS.get_environment("PELO_DBG") == "nomarco" else 44):
		var sg := -1.0 if m % 12 < 5 else 1.0
		var rr: Array = ruta[rng.randi_range(2, 14)]
		var alfa: float = sg * (float(rr[2]) + rng.randf_range(0.02, 0.12)); var theta: float = rr[3] + rng.randf_range(0.03, 0.12)
		lam_m = 0.26 * rng.randf_range(0.9, 1.1); fase2 = 1.0
		var g := _guia(alfa, theta, rng.randf_range(0.50, 0.80), true, rng.randf() * TAU, 0.032 * rng.randf_range(0.7, 1.3), true)
		if g.size() < 6: continue
		_cinta(_catmull(g, FILAS), rng.randf_range(0.007, 0.014), 2 + rng.randi() % 3, 0.004 + rng.randf() * 0.004, rng.randf_range(-0.02, 0.02), rng.randf(), 5, 0)
	# Keep intact cards; the material softly feathers the portions over the
	# forehead instead of deleting full triangles across the hairline.

	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_TEX_UV2] = uv2; arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new(); mi.name = "pelo_nuevo"; mi.mesh = am; mi.material_override = hmat
	mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	viejo.get_parent().add_child(mi); mi.skeleton = viejo.skeleton; mi.skin = skin
	for o in raiz.find_children("*", "MeshInstance3D", true, false):
		var nm := String(o.name)
		if o != mi and (nm == "cuero" or nm.begins_with("pelo") or nm.begins_with("trenza") or nm.begins_with("borla")): o.visible = false
	if OS.get_environment("PELO_TRELLIS") == "1": _trellis_capa(raiz, viejo, skin)      # apagado por defecto (no aportaba); PELO_TRELLIS=1 lo vuelve a poner
	hmat.set_shader_parameter("onda", 0.0); hmat.set_shader_parameter("push_cuerpo", 0.0)
	if OS.get_environment("PELO_COLOR") == "rubia": hmat.set_shader_parameter("tint", Color(0.90, 0.76, 0.52)); hmat.set_shader_parameter("root_tint", Color(0.60, 0.46, 0.28))      # rubia dorada
	else: hmat.set_shader_parameter("tint", Color(0.58, 0.542, 0.512)); hmat.set_shader_parameter("root_tint", Color(0.40, 0.369, 0.342))      # medido en la referencia: luminancia media 0.62, R-B +0.05 (plata rosado, no neutro)      # referencia: raíz gris frío, plata, brillos perla
	hmat.set_shader_parameter("borde_cara", 0.58)
	hmat.set_shader_parameter("tone_var", 0.135); hmat.set_shader_parameter("sheen", 0.24); hmat.set_shader_parameter("root_len", 0.22)
	print("ARGENTUM XXIV: continuous hairline and waves on vertical guides; ", verts.size(), " vértices, ", idx.size() / 3, " triángulos")
