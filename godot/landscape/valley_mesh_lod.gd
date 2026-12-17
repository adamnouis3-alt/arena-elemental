extends Node
## Niveles de detalle (LOD) para las mallas procedurales del valle.
## Pinos y encinas se generan en tiempo de ejecución sin LOD, así que se dibujaban completos hasta 640 m
## (también en las cascadas de sombra). Quien crea la malla la registra con `remember` mientras aún tiene
## los arrays en la CPU (leerlos después de la GPU para el fotograma 25–45 ms). Los LOD se calculan en hilos
## de trabajo (ImporterMesh.generate_lods) y la misma ArrayMesh se reescribe con sus índices simplificados:
## las referencias de otros módulos no cambian y Godot elige el nivel por error en pantalla (< 1 px).
## La reescritura va con presupuesto por fotograma para no dar tirones. `--lod-base` lo desactiva.

const MIN_TRIS := 1500 # por debajo no compensa
const BUDGET_US := 2000 # tiempo máximo por fotograma en el hilo principal
const FLAGS_MASK := ~((1 << Mesh.ARRAY_FORMAT_CUSTOM_BASE) - 1) # conserva formatos custom y compresión

static var jobs: Array[Dictionary] = []
static var _on := -1
var done := 0
var started := 0

static func enabled() -> bool:
	if _on < 0: _on = int(not OS.get_cmdline_user_args().has("--lod-base") and DisplayServer.get_name() != "headless")
	return _on == 1

## Registra una malla recién creada con los arrays de cada superficie (en orden) y lanza el cálculo.
static func remember(mesh: ArrayMesh, surfaces: Array) -> void:
	if not enabled() or mesh == null or surfaces.size() != mesh.get_surface_count(): return
	var tris := 0
	for a: Array in surfaces:
		var idx = a[Mesh.ARRAY_INDEX]
		tris += (idx.size() if idx != null and idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	if tris < MIN_TRIS: return
	var formats := []
	for s in mesh.get_surface_count(): formats.append(mesh.surface_get_format(s) & FLAGS_MASK)
	var job := {"mesh": weakref(mesh), "surfaces": surfaces.duplicate(), "formats": formats, "out": []}
	job["task"] = WorkerThreadPool.add_task(_build.bind(job), false, "LOD del valle")
	jobs.append(job)

## Atajo para SurfaceTool: commit con registro.
static func commit(st: SurfaceTool) -> ArrayMesh:
	if not enabled(): return st.commit()
	var arrays := st.commit_to_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	remember(mesh, [arrays])
	return mesh

static func install(parent: Node) -> Node:
	if not enabled(): return null
	var lod := new()
	lod.name = "LodDelValle"
	lod.started = Time.get_ticks_msec()
	parent.add_child(lod)
	return lod

func _process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var i := 0
	while i < jobs.size() and Time.get_ticks_usec() - t0 < BUDGET_US:
		var job: Dictionary = jobs[i]
		if not WorkerThreadPool.is_task_completed(job.task):
			i += 1
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		jobs.remove_at(i)
		_apply(job)
	if jobs.is_empty():
		print("VALLE_LOD mallas=", done, " ms=", Time.get_ticks_msec() - started)
		set_process(false)

## Hilo de trabajo: solo datos propios (ImporterMesh nuevo), nada de la escena.
static func _build(job: Dictionary) -> void:
	var im := ImporterMesh.new()
	for s in job.surfaces.size():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, job.surfaces[s], [], {}, null, "", job.formats[s])
	im.generate_lods(25., 60., [])
	var out: Array = job.out
	for s in im.get_surface_count():
		var lods := {}
		for l in im.get_surface_lod_count(s):
			lods[im.get_surface_lod_size(s, l)] = im.get_surface_lod_indices(s, l)
		out.append({"arrays": im.get_surface_arrays(s), "lods": lods})

func _apply(job: Dictionary) -> void:
	var m: ArrayMesh = job.mesh.get_ref()
	var out: Array = job.out
	if m == null or out.size() != m.get_surface_count(): return
	if out.all(func(o): return (o.lods as Dictionary).is_empty()): return
	var mats := []
	var names := []
	for s in m.get_surface_count():
		mats.append(m.surface_get_material(s))
		names.append(m.surface_get_name(s))
	var aabb := m.custom_aabb
	m.clear_surfaces()
	for s in out.size():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[s].arrays, [], out[s].lods, job.formats[s])
		m.surface_set_material(s, mats[s])
		if names[s] != "": m.surface_set_name(s, names[s])
	m.custom_aabb = aabb
	done += 1
