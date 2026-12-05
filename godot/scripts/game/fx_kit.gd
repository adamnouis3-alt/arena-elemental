## Small mesh/material helpers shared by the visual layer (fx_*.gd, camp_visual.gd, world_props.gd).
## Primitive sizes follow three.js conventions: cone(r,h,seg) = CylinderGeometry(0,r,h) centred,
## cyl(top,bottom,h,seg), box(x,y,z). Flat shading (three's flatShading) is not reproduced.
extends RefCounted

static var _glow: Texture2D = null
static var _cache := {}


static func mat(c: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## MeshBasicMaterial: unshaded; colour may be HDR (>1).
static func basic(c: Color, alpha: float = 1.0, additive: bool = false, double_side: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	if alpha < 1.0 or additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if double_side:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func emissive(c: Color, e: Color, ei: float, rough: float = 0.5, metal: float = 0.0) -> StandardMaterial3D:
	var m := mat(c, rough, metal)
	m.emission_enabled = true
	m.emission = e
	m.emission_energy_multiplier = ei
	return m


static func hdr(hex: String, k: float) -> Color:
	var c := Color(hex)
	return Color(c.r * k, c.g * k, c.b * k)


static func cyl(top: float, bot: float, h: float, seg: int) -> CylinderMesh:
	var key := "cyl%s_%s_%s_%d" % [top, bot, h, seg]
	if _cache.has(key):
		return _cache[key]
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	_cache[key] = c
	return c


static func cone(r: float, h: float, seg: int) -> CylinderMesh:
	return cyl(0.0, r, h, seg)


static func box(x: float, y: float, z: float) -> BoxMesh:
	var key := "box%s_%s_%s" % [x, y, z]
	if _cache.has(key):
		return _cache[key]
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	_cache[key] = b
	return b


static func ball(r: float, seg: int = 8, rings: int = 6) -> SphereMesh:
	var key := "ball%s_%d_%d" % [r, seg, rings]
	if _cache.has(key):
		return _cache[key]
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = seg
	s.rings = rings
	_cache[key] = s
	return s


## OctahedronGeometry(r) / low icosahedron stand-in
static func octa(r: float) -> SphereMesh:
	return ball(r, 4, 2)


static func put(parent: Node, mesh: Mesh, m: Material, pos: Vector3, ry: float = 0.0, shadow: bool = true) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation.y = ry
	if not shadow:
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(o)
	return o


## three.js Euler 'XYZ' (matrix = Rx*Ry*Rz)
static func euler_xyz(rx: float, ry: float, rz: float) -> Basis:
	return Basis(Vector3.RIGHT, rx) * Basis(Vector3.UP, ry) * Basis(Vector3.BACK, rz)


## glowTex: 64 px radial gradient (1 → .45 at .3 → 0)
static func glow_tex() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_glow = t
	return _glow


## THREE.Sprite(SpriteMaterial({map:glowTex,color,opacity,blending:Additive,depthWrite:false}))
static func glow_material(c: Color, opacity: float, fog: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = glow_tex()
	m.albedo_color = Color(c.r, c.g, c.b, opacity)
	m.disable_fog = not fog
	return m


static func sprite(parent: Node, m: Material, pos: Vector3, sx: float, sy: float = -1.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var o := MeshInstance3D.new()
	o.mesh = q
	o.material_override = m
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.position = pos
	o.scale = Vector3(sx, sy if sy > 0 else sx, 1)
	parent.add_child(o)
	return o


## CircleGeometry(r, seg, thetaStart, thetaLength) in the XY plane (faces +z).
static func disc(r: float, seg: int, t0: float = 0.0, tl: float = TAU) -> ArrayMesh:
	var key := "disc%s_%d_%s_%s" % [r, seg, t0, tl]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := t0 + tl * i / seg
		var a1 := t0 + tl * (i + 1) / seg
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a1) * r, sin(a1) * r, 0))
		st.add_vertex(Vector3(cos(a0) * r, sin(a0) * r, 0))
	var m := st.commit()
	_cache[key] = m
	return m


## RingGeometry(inner, outer, thetaSeg, phiSeg, thetaStart, thetaLength) in the XY plane; with
## `colors` a Callable(x, y) -> float gives a grey vertex colour (slashFx). flat=true rotates it to XZ.
static func ring(inner: float, outer: float, seg: int, phi: int = 1, t0: float = 0.0, tl: float = TAU, colors: Callable = Callable(), flat: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in phi + 1:
		var rr := inner + (outer - inner) * j / phi
		var row := []
		for i in seg + 1:
			var a := t0 + tl * i / seg
			row.append(Vector2(cos(a) * rr, sin(a) * rr))
		pts.append(row)
	for j in phi:
		for i in seg:
			var quad := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j][i], pts[j + 1][i + 1], pts[j + 1][i]]
			for p in quad:
				var v: Vector2 = p
				if colors.is_valid():
					var k: float = colors.call(v.x, v.y)
					st.set_color(Color(k, k, k))
				st.set_normal(Vector3.UP if flat else Vector3.BACK)
				st.add_vertex(Vector3(v.x, 0, -v.y) if flat else Vector3(v.x, v.y, 0))
	return st.commit()


## RingGeometry(.85,1,64).rotateX(-PI/2) — shared ring of shockwaves, telegraphs and the rayo mark.
static func ring_g() -> ArrayMesh:
	if not _cache.has("ringG"):
		_cache["ringG"] = ring(0.85, 1.0, 64, 1, 0.0, TAU, Callable(), true)
	return _cache["ringG"]


## CircleGeometry(1,40).rotateX(-PI/2)
static func flat_disc() -> ArrayMesh:
	if not _cache.has("flatdisc"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 40:
			var a0 := TAU * i / 40.0
			var a1 := TAU * (i + 1) / 40.0
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3.ZERO)
			st.add_vertex(Vector3(cos(a0), 0, -sin(a0)))
			st.add_vertex(Vector3(cos(a1), 0, -sin(a1)))
		_cache["flatdisc"] = st.commit()
	return _cache["flatdisc"]


## Merge [mesh, Transform3D] pairs into one mesh (mergeGeometries).
static func merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	for p in parts:
		st.append_from(p[0], 0, p[1])
	st.generate_normals()
	return st.commit()
