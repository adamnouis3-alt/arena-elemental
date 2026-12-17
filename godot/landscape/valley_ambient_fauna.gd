extends Node3D
## Fauna de ambiente de Planta 1. Cada plaza tiene alternativas ordenadas y una postura propia.
const Land := preload("res://landscape/valley_data.gd")
const Flora := preload("res://landscape/foliage_placement.gd")

const BASE_FLAG := "--fauna-pradera-base"
const PREVIEW_FLAG := "--fauna-pradera-nueva"
const SECONDARY_FLAG := "--fauna-pradera-secundaria"
const LOAD_DISTANCE := 32.0
const UNLOAD_DISTANCE := 49.0
const SHADOW_DISTANCE := 24.0
const SHADOW_EXIT := 28.0

# Activar cada entrada después de revisar el GLB en el juego. La previsualización
# admite únicamente estas rutas explícitas. Pies locales en metros, frente hacia -Z.
const SPECIES := {
	"bruna": {
		"path": "res://assets/fauna_valle/bruna.glb", "approved": true, "preview": true,
		"radius": 1.65, "height": 1.85, "feet": Rect2(-.30, -.71, .60, 1.52),
		"grade": .23, "hoof_error": .085,
	},
	"oveja": {
		"path": "res://assets/fauna_valle/oveja.glb", "approved": true, "preview": true,
		"radius": 1.0, "height": 1.25, "feet": Rect2(-.19, -.40, .38, .84),
		"grade": .27, "hoof_error": .065,
	},
	"carnero": {
		"path": "res://assets/fauna_valle/carnero.glb", "approved": true, "preview": true,
		"radius": 1.05, "height": 1.25, "feet": Rect2(-.15, -.28, .30, .74),
		"grade": .24, "hoof_error": .050,
	},
	"alce": {
		"path": "res://assets/fauna_valle/alce.glb", "approved": true, "preview": true,
		"secondary": true, "lake_margin": true,
		"radius": 2.05, "height": 2.75, "min_height": 2.30, "length": Vector2(2.55, 3.35),
		"feet": Rect2(-.17, -.20, .34, 1.33), "grade": .20, "hoof_error": .075,
	},
}
const PASTURE := {
	"label": "Pradera de la Loma",
	"center": Vector2(40., 339.),
	"lookout": Vector2(16.5, 335.),
	"slots": [
		{"species": "bruna", "sites": [Vector2(27.8, 338.5), Vector2(26.7, 341.), Vector2(29.1, 337.5)], "yaw": 1.27, "clips": ["idle", "breathing"]},
		{"species": "bruna", "sites": [Vector2(35.5, 342.3), Vector2(34.4, 345.4), Vector2(32.9, 341.2)], "yaw": -.62, "clips": ["graze_idle", "idle", "breathing"]},
		{"species": "oveja", "sites": [Vector2(40.4, 336.3), Vector2(41.9, 335.8), Vector2(38.6, 337.1)], "yaw": 1.92, "clips": ["graze_idle", "idle", "breathing"]},
		{"species": "oveja", "sites": [Vector2(44.1, 339.2), Vector2(43.8, 343.3), Vector2(43.2, 336.9)], "yaw": -.98, "clips": ["idle", "breathing"]},
		{"species": "carnero", "sites": [Vector2(48.6, 338.), Vector2(48.6, 342.), Vector2(48., 335.9)], "yaw": 2.77, "clips": []},
	],
}
const MOOSE_CLEARING := {
	"label": "Claro del Aliso",
	"center": Vector2(-52., 380.),
	"lake_margin": true,
	"slots": [
		# Añadir aquí solo tomas en el sitio revisadas con los cascos plantados.
		{"species": "alce", "sites": [Vector2(-52., 380.), Vector2(-56., 384.)], "yaw": -.95, "clips": []},
	],
}
const SECONDARY_HABITATS := [MOOSE_CLEARING]

var _world
var _landscape: Node3D
var _habitats: Array[Dictionary] = []
var _scenes: Dictionary = {}


static func install(game: Node3D) -> Node3D:
	var args := OS.get_cmdline_user_args()
	if args.has(BASE_FLAG):
		return null
	# Con el ganado nuevo (valley_livestock.gd) las vacas y ovejas de la pradera se mueven solas;
	# aquí solo queda el alce del claro.
	var habitat_defs: Array = [] if preload("res://landscape/valley_livestock.gd").enabled() else [PASTURE]
	if Land.Lake.enabled():
		habitat_defs.append_array(SECONDARY_HABITATS)
	var available := {}
	for habitat: Dictionary in habitat_defs:
		for slot: Dictionary in habitat.slots:
			var id: String = slot.species
			if available.has(id):
				continue
			var spec: Dictionary = SPECIES[id]
			var preview_allowed: bool = spec.preview and args.has(PREVIEW_FLAG)
			if spec.get("secondary", false):
				preview_allowed = preview_allowed and args.has(SECONDARY_FLAG)
			var allowed: bool = spec.approved or preview_allowed
			var exists := allowed and ResourceLoader.exists(spec.path, "PackedScene")
			available[id] = exists
			print("VALLE_PRADERA asset=", id, " estado=", "disponible" if exists else ("ausente_o_sin_importar" if allowed else "sin_aprobar"), " ruta=", spec.path)
	if not available.values().has(true):
		return null
	var layer := new()
	layer.name = "FaunaAmbientalDelValle"
	layer._world = game.world
	layer._landscape = game.valley_renderer
	for habitat: Dictionary in habitat_defs:
		if habitat.slots.any(func(slot): return available[slot.species]):
			layer._habitats.append({"def": habitat, "available": available, "near": false, "pending": [], "animals": [], "cover": []})
	# Los modelos se piden ya durante la carga: pedirlos al acercarse (32 m) daba un tirón de 60–170 ms
	# al empezar a andar junto a la Pradera de la Loma (texturas y pipelines dentro del fotograma).
	if not args.has("--pradera-carga-base"):
		for id: String in available:
			if available[id] and not layer._scenes.has(id):
				var error := ResourceLoader.load_threaded_request(SPECIES[id].path, "PackedScene")
				layer._scenes[id] = {"pending": error == OK, "scene": null}
	game.add_child(layer)
	return layer


# Recoge las cargas pedidas por adelantado que nadie llegó a usar (p. ej. un hábitat no visitado):
# sin esto el cargador en hilos deja una instancia viva al salir.
func _exit_tree() -> void:
	for id: String in _scenes:
		if _scenes[id].pending:
			_scenes[id].pending = false
			ResourceLoader.load_threaded_get(SPECIES[id].path)


func update_view(player: Vector3, camera: Vector3, enabled: bool) -> void:
	visible = enabled
	# Un único alta por fotograma, incluso si coinciden varios hábitats.
	var can_spawn := true
	for habitat in _habitats:
		var distance := xz(player).distance_to(habitat.def.center)
		if habitat.near and (not enabled or distance > UNLOAD_DISTANCE):
			for animal: Dictionary in habitat.animals:
				animal.node.hide()
				animal.node.queue_free()
			habitat.animals.clear()
			habitat.pending.clear()
			habitat.near = false
		if not enabled:
			continue
		if not habitat.near and distance <= LOAD_DISTANCE:
			habitat.near = true
			habitat.cover = cover_bounds(_landscape, habitat.def.center, habitat.def.get("lake_margin", false))
			for anchor: Dictionary in plan_habitat(_world, habitat.def, habitat.cover):
				if habitat.available[anchor.species]:
					habitat.pending.append(anchor)
					print("VALLE_PRADERA ancla=", habitat.def.label, " especie=", anchor.species, " pos=", anchor.pose.origin)
		if can_spawn and not habitat.pending.is_empty():
			can_spawn = not _spawn_next(habitat, player)
		for animal: Dictionary in habitat.animals:
			var metres := camera.distance_to(animal.node.position)
			var shadow := metres < (SHADOW_EXIT if animal.shadow else SHADOW_DISTANCE)
			if shadow != animal.shadow:
				animal.shadow = shadow
				for geometry: GeometryInstance3D in animal.geometry:
					geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var animator: AnimationPlayer = animal.animator
			if animator != null:
				animator.active = metres < 39.0


func lookout_name(player: Vector3) -> String:
	for habitat in _habitats:
		if habitat.def.has("lookout") and not habitat.animals.is_empty() and xz(player).distance_to(habitat.def.lookout) < 5.0:
			return habitat.def.label
	return ""


func _spawn_next(habitat: Dictionary, player: Vector3) -> bool:
	for anchor: Dictionary in habitat.pending:
		var id: String = anchor.species
		var spec: Dictionary = SPECIES[id]
		if not _scenes.has(id):
			var error := ResourceLoader.load_threaded_request(spec.path, "PackedScene")
			_scenes[id] = {"pending": error == OK, "scene": null}
			if error != OK:
				print("VALLE_PRADERA asset=", id, " estado=error_carga ", error)
		var state: Dictionary = _scenes[id]
		if state.pending:
			var status := ResourceLoader.load_threaded_get_status(spec.path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			state.pending = false
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				state.scene = ResourceLoader.load_threaded_get(spec.path) as PackedScene
			print("VALLE_PRADERA asset=", id, " estado=", "importado" if state.scene != null else "error_carga")
		if state.scene == null:
			habitat.pending.erase(anchor)
			return false
		var point: Vector2 = xz(anchor.pose.origin)
		# Deja espacio al jugador incluso si la importación acabó justo a su lado.
		if xz(player).distance_to(point) < float(spec.radius) + 1.0:
			continue
		habitat.pending.erase(anchor)
		if not clear_ground(_world, point, spec, habitat.cover):
			return false
		return _add_animal(habitat, anchor, state)
	return false


func _add_animal(habitat: Dictionary, anchor: Dictionary, state: Dictionary) -> bool:
	var imported: Node = state.scene.instantiate()
	var geometry := imported.find_children("*", "MeshInstance3D", true, false)
	if imported is MeshInstance3D:
		geometry.push_front(imported)
	if not imported is Node3D or not fits_site(imported, geometry, SPECIES[anchor.species]):
		imported.free()
		state.scene = null
		print("VALLE_PRADERA asset=", anchor.species, " estado=geometria_o_escala_invalida")
		return true
	var animal := Node3D.new()
	animal.name = "%s_%02d" % [anchor.species.capitalize(), anchor.index + 1]
	animal.transform = anchor.pose
	for mesh: MeshInstance3D in geometry:
		mesh.set_meta("no_toon", true)
		_apply_authored_vertex_coat(mesh.mesh as ArrayMesh)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var players := imported.find_children("*", "AnimationPlayer", true, false)
	for player: AnimationPlayer in players:
		player.autoplay = ""
	var clips: Array = anchor.clips
	if OS.get_cmdline_user_args().has("--pastoreo-base") and clips.has("graze_idle"):
		clips = clips.filter(func(clip): return clip != "graze_idle")
	var selected := stationary_clip(players, clips)
	animal.add_child(imported)
	add_child(animal)
	var animator: AnimationPlayer = selected.get("player")
	if animator != null:
		var clip: StringName = selected.clip
		var duration := animator.get_animation(clip).length
		var index: int = anchor.index
		animator.play(clip, -1., .92 + float(index % 4) * .045)
		animator.seek(duration * fposmod(.19 + float(index) * .37, 1.), true)
	habitat.animals.append({"node": animal, "geometry": geometry, "animator": animator, "shadow": false})
	print("VALLE_PRADERA ejemplar=", animal.name, " pose=", selected.get("clip", "reposo_estatico"))
	return true


static func fits_site(root: Node3D, geometry: Array, spec: Dictionary) -> bool:
	var bottom := INF
	var top := -INF
	var front := INF
	var rear := -INF
	var has_imported_mesh := false
	for mesh: MeshInstance3D in geometry:
		if mesh.mesh == null:
			continue
		has_imported_mesh = has_imported_mesh or mesh.mesh is ArrayMesh
		var pose := mesh.transform
		var parent := mesh.get_parent_node_3d()
		while parent != null:
			pose = parent.transform * pose
			if parent == root:
				break
			parent = parent.get_parent_node_3d()
		for i in 8:
			var corner := pose * mesh.get_aabb().get_endpoint(i)
			if not corner.is_finite() or xz(corner).length() > float(spec.radius):
				return false
			bottom = minf(bottom, corner.y)
			top = maxf(top, corner.y)
			front = minf(front, corner.z)
			rear = maxf(rear, corner.z)
	if spec.has("length"):
		var limits: Vector2 = spec.length
		if rear - front < limits.x or rear - front > limits.y:
			return false
	return has_imported_mesh and absf(bottom) <= .08 and top <= float(spec.height) \
		and top >= float(spec.get("min_height", float(spec.height) * .6))


## glTF COLOR_0 is linear and contains the coat. Godot can miss the flag on
## a neutral roughness-only surface. The reviewed assets share one mesh resource;
## set it once, never instance separate materials or add another draw.
static func _apply_authored_vertex_coat(mesh: ArrayMesh) -> void:
	if mesh == null or mesh.has_meta("valley_coat_checked"):
		return
	mesh.set_meta("valley_coat_checked", true)
	for i in mesh.get_surface_count():
		if (mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) == 0:
			continue
		var material := mesh.surface_get_material(i) as StandardMaterial3D
		if material == null:
			continue
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = false
		if material.albedo_texture == null:
			# Recover Bruna's chestnut coat under the bright meadow sky;
			# retain the painted muzzle, horns, hooves and fleece ungraded.
			material.albedo_color = Color("#c59874") if material.resource_name == "Pelaje bruno mate" else Color.WHITE


static func stationary_clip(players: Array, preferred: Array) -> Dictionary:
	for wanted: String in preferred:
		for player: AnimationPlayer in players:
			for clip: StringName in player.get_animation_list():
				if String(clip).get_file().to_lower() != wanted:
					continue
				var anim := player.get_animation(clip)
				if anim.loop_mode == Animation.LOOP_LINEAR and anim.length > .1 and anim.get_track_count() > 0:
					return {"player": player, "clip": clip}
	return {}


static func plan_habitat(world, habitat: Dictionary, cover: Array[AABB]) -> Array[Dictionary]:
	var anchors: Array[Dictionary] = []
	for index in habitat.slots.size():
		var slot: Dictionary = habitat.slots[index]
		var spec: Dictionary = SPECIES[slot.species]
		for point: Vector2 in slot.sites:
			if not clear_ground(world, point, spec, cover):
				continue
			if anchors.any(func(other): return xz(other.pose.origin).distance_to(point) < float(other.radius) + float(spec.radius) + .85):
				continue
			var pose := grounded_pose(point, slot.yaw, spec)
			if pose.is_empty():
				continue
			var transform: Transform3D = pose.transform
			transform.origin.y += float(slot.get("lift", 0.0))
			anchors.append({"index": index, "species": slot.species, "pose": transform, "radius": spec.radius, "clips": slot.clips})
			break
	return anchors


static func clear_ground(world, point: Vector2, spec: Dictionary, cover: Array[AABB]) -> bool:
	var y := Land.ground(point.x, point.y)
	var radius: float = spec.radius
	var height: float = spec.height
	var lake_margin: bool = spec.get("lake_margin", false)
	if lake_margin and not near_lake(point):
		return false
	var center := Vector3(point.x, y, point.y)
	var footprint := AABB(center - Vector3(radius, .12, radius), Vector3(radius * 2., height + .12, radius * 2.))
	for bounds: AABB in cover:
		if footprint.intersects(bounds):
			return false
	for animal: Dictionary in world.ents:
		if lake_margin:
			var buffer := 75.0 if animal.kind in ["lobo", "oso"] else (24.0 if animal.kind == "ciervo" else 0.0)
			if buffer > 0.0 and xz(animal.pos).distance_to(point) < buffer:
				return false
		if animal.kind == "caballo":
			var origin: Vector3 = animal.get("fauna_origin", animal.pos)
			if xz(origin).distance_to(point) < 28.0 or xz(animal.pos).distance_to(point) < radius + 3.0:
				return false
	for i in 9:
		var p := point if i == 8 else point + Vector2.from_angle(TAU * float(i) / 8.) * (radius + .35)
		var ground := Land.ground(p.x, p.y)
		if lake_margin:
			var film := Land.Lake._film(p)
			if film.y > 0.0 and Land.raw(p.x, p.y) < film.x + .40:
				return false
		if ground < 1.6 or Land.raw(p.x, p.y, 1) > .016 or Land.raw(p.x, p.y, 2) > .25 or Land.raw(p.x, p.y, 3) > .52:
			return false
		if not is_inf(Land.Tributary.surface_at(p, ground)) or absf(world.ground_at(p.x, p.y, ground + .6) - ground) > .1:
			return false
	return not world.cols.blocked(point.x, point.y, radius + .25, y - .28, height + .45) \
		and world.cols.push_boxes_xz(point.x, point.y, radius + .25, y - .28, height + .45).is_equal_approx(point)


static func near_lake(point: Vector2) -> bool:
	if not Land.Lake.enabled():
		return false
	var toward := (Land.Lake.CENTER - point).normalized()
	for angle: float in [-.62, 0., .62]:
		for reach: float in [5., 10., 17., 24., 30.]:
			var p := point + toward.rotated(angle) * reach
			var film := Land.Lake._film(p)
			if film.y > 0.0 and Land.raw(p.x, p.y) < film.x - .12:
				return true
	return false


static func grounded_pose(point: Vector2, yaw: float, spec: Dictionary) -> Dictionary:
	var feet: Rect2 = spec.feet
	var local := [feet.position, Vector2(feet.end.x, feet.position.y), Vector2(feet.position.x, feet.end.y), feet.end]
	var samples := PackedVector3Array()
	for hoof: Vector2 in local:
		var p := point + hoof.rotated(-yaw)
		samples.append(Vector3(p.x, Land.ground(p.x, p.y), p.y))
	var right := (samples[1] - samples[0] + samples[3] - samples[2]).normalized()
	var back := (samples[2] - samples[0] + samples[3] - samples[1]).normalized()
	var up := back.cross(right).normalized()
	if up.y < 1.0 / sqrt(1.0 + pow(float(spec.grade), 2.0)):
		return {}
	var basis := Basis(right, up, right.cross(up)).orthonormalized()
	var lowest := INF
	var highest := -INF
	for i in samples.size():
		var offset: Vector3 = basis * Vector3(local[i].x, 0., local[i].y)
		var p := point + xz(offset)
		var height := Land.ground(p.x, p.y) - offset.y
		lowest = minf(lowest, height)
		highest = maxf(highest, height)
	if highest - lowest > float(spec.hoof_error):
		return {}
	return {"transform": Transform3D(basis, Vector3(point.x, highest, point.y))}


static func cover_bounds(landscape: Node3D, center: Vector2, lake_margin: bool = false) -> Array[AABB]:
	var result: Array[AABB] = []
	var search := Rect2(center - Vector2(60., 60.), Vector2(120., 120.))
	# El matorral dibujado por MultiMesh no tiene colisión. Usa el volumen de cada
	# planta en los sectores de alrededor, sin tomar toda la parcela por maciza.
	for batch: MultiMeshInstance3D in landscape.find_children("*", "MultiMeshInstance3D", true, false):
		var kind := int(batch.get_meta("planta", -1))
		var meadow := int(batch.get_meta("planta_ladera", -1))
		var label := String(batch.name)
		if not (kind in [Flora.Plant.MATORRAL, Flora.Plant.JUNCO] or meadow >= 2 \
				or int(batch.get_meta("arbusto_labrado", -1)) == 0 or label.begins_with("Matorral") \
				or (lake_margin and label.begins_with("Juncos"))):
			continue
		var batch_bounds := batch.global_transform * batch.get_aabb()
		if not search.intersects(xz_rect(batch_bounds)):
			continue
		var model_bounds := batch.multimesh.mesh.get_aabb()
		for i in batch.multimesh.instance_count:
			var bounds := batch.global_transform * batch.multimesh.get_instance_transform(i) * model_bounds
			if search.intersects(xz_rect(bounds)):
				result.append(bounds.grow(.22))
	return result


static func xz_rect(bounds: AABB) -> Rect2:
	return Rect2(xz(bounds.position), xz(bounds.size))


static func xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
