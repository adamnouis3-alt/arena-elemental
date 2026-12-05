## Terrain mesh + vertex colours ("terreno", mundo.html ~390-404). Heights come from terrain.gd (exact
## port). Differences from the reference, kept small on purpose and listed in MIGRATION.md:
##  - normals use central differences of H on the grid instead of three.js computeVertexNormals();
##  - the per-pixel detail-noise shader patch (terrMat.onBeforeCompile) is not ported.
## Colours: the reference sets sRGB values and lerps in linear space; we do the same and store linear
## vertex colours (material has vertex_color_is_srgb = false).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const SEG := 256


static func _lin(r: float, g: float, b: float) -> Color:
	return Color(r, g, b).srgb_to_linear()


## Vertex colour for a point with height h and normal y-component ny (port of the colour loop).
static func color_at(x: float, z: float, h: float, ny: float) -> Color:
	var v := Terrain.fbm(x / 40.0, z / 40.0, 3)
	var c := _lin(0.25 + v * 0.05, 0.43 + v * 0.06, 0.17)
	c = c.lerp(_lin(0.36, 0.5, 0.2), JS.smooth(-0.2, 0.4, Terrain.fbm(x / 120.0 + 5, z / 120.0, 3)))
	c = c.lerp(_lin(0.74, 0.68, 0.5), 1 - JS.smooth(0.6, 1.8, h))
	c = c.lerp(_lin(0.4 + v * 0.05, 0.38 + v * 0.05, 0.36), 1 - JS.smooth(0.7, 0.84, ny))
	var dw := Terrain.des_w(x, z)
	var sw := Terrain.sno_w(x, z)
	c = c.lerp(_lin(0.86 + v * 0.04, 0.72 + v * 0.04, 0.47), dw * JS.smooth(0.5, 1.5, h))
	c = c.lerp(_lin(0.6, 0.58, 0.52), sw * 0.5)
	c = c.lerp(_lin(0.93, 0.95, 1), maxf(JS.smooth(46, 56, h + v * 6), sw * JS.smooth(1.2, 3, h) * JS.smooth(0.1, 0.6, v + 0.5)) * JS.smooth(0.55, 0.75, ny))
	c = c.lerp(_lin(0.5, 0.46, 0.4), 1 - JS.smooth(Terrain.PLAZA, Terrain.PLAZA + 8, JS.hypot(x, z)))
	return c


## Builds the full S x S terrain as one ArrayMesh with (seg+1)^2 vertices. ~6 s at SEG=256 in
## GDScript, so the scene calls this from a worker thread.
static func build(seg: int = SEG) -> ArrayMesh:
	var n := seg + 1
	var step := Terrain.S / seg
	var hs := PackedFloat64Array()
	hs.resize(n * n)
	for j in n:
		var z := -Terrain.HALF + j * step
		for i in n:
			hs[j * n + i] = Terrain.height(-Terrain.HALF + i * step, z)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	for j in n:
		var z := -Terrain.HALF + j * step
		for i in n:
			var x := -Terrain.HALF + i * step
			var h: float = hs[j * n + i]
			var hl: float = hs[j * n + maxi(i - 1, 0)]
			var hr: float = hs[j * n + mini(i + 1, n - 1)]
			var hd: float = hs[maxi(j - 1, 0) * n + i]
			var hu: float = hs[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, 2 * step, hd - hu).normalized()
			verts[j * n + i] = Vector3(x, h, z)
			norms[j * n + i] = nrm
			cols[j * n + i] = color_at(x, z, h, nrm.y)
	var idx := PackedInt32Array()
	idx.resize(seg * seg * 6)
	var k := 0
	for j in seg:
		for i in seg:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx[k] = a; idx[k + 1] = b; idx[k + 2] = c
			idx[k + 3] = b; idx[k + 4] = d; idx[k + 5] = c
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # winding not verified visually yet
	m.surface_set_material(0, mat)
	return m


# ---------------- dark zone overlay (not in the reference) ----------------
## Ash / charcoal ground of the Tierras Sombrías (landmarks.gd zone around the Torre Oscura) blended over the
## reference colour c by k (0..1). Grey with no green, so the grass shader grows nothing there.
static func dark_color(c: Color, x: float, z: float, k: float) -> Color:
	if k <= 0.0:
		return c
	var v := Terrain.fbm(x / 18.0 + 11.0, z / 18.0, 2)
	var ash := _lin(0.15 + v * 0.06, 0.135 + v * 0.05, 0.15 + v * 0.06)
	return c.lerp(ash, clampf(k, 0.0, 1.0) * 0.93)


## Re-colours the vertices of a built terrain mesh inside the zones (Terrain.height/biome untouched).
## Returns the number of vertices changed.
static func tint_zones(m: ArrayMesh, zones: Array) -> int:
	if m == null or m.get_surface_count() == 0 or zones.is_empty():
		return 0
	var Lm = load("res://scripts/world/landmarks.gd")
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var n := 0
	for i in vs.size():
		var p := vs[i]
		var k := 0.0
		for Z in zones:
			k = maxf(k, Lm.zone_k(Z, p.x, p.z))
		if k > 0.0:
			cs[i] = dark_color(cs[i], p.x, p.z, k)
			n += 1
	arr[Mesh.ARRAY_COLOR] = cs
	var mat := m.surface_get_material(0)
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	return n
