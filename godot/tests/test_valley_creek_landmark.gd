extends SceneTree
## From the checkout: Godot --headless --path . --script res://tests/test_valley_creek_landmark.gd -- --valle
## Add --require-creek-hook to validate integration through the normal boot scene.

const Landmark := preload("res://landscape/valley_creek_landmark.gd")
const Land := preload("res://landscape/valley_data.gd")
const Runner := preload("res://scripts/sim/player_sim.gd")
const Hero := preload("res://scripts/sim/player_state.gd")
const DT := 1. / 60.
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not Land.requested() or change_scene_to_file("res://scenes/boot.tscn") != OK:
		quit(2)
		return
	await scene_changed
	await scene_changed
	var game := current_scene as Node3D
	game.saves_enabled = false
	game.finish_world(true)
	game.set_process(false)
	var valley: Node3D = game.valley_renderer
	var world = game.world
	var site := valley.get_node_or_null(NodePath(Landmark.ROOT_NAME)) as Node3D
	var linked := site != null
	var args := OS.get_cmdline_user_args()
	var active := Land.LevanteTrail.enabled() and Land.Tributary.enabled() and not args.has("--pasamanos-afluente-base")
	_check(Landmark.enabled() == active, "feature follows native route, tributary and A/B switches")
	if not active:
		_check(site == null and Landmark.install(valley) == null and _collider_count(world) == 0,
			"baseline creates neither geometry nor collisions")
		quit(1 if failures else 0)
		return
	if args.has("--require-creek-hook"):
		_check(linked and _collider_count(world) > 0, "normal boot installed mesh and registered solids")
	site = Landmark.install(valley)
	if site == null:
		_check(false, "landmark site valid on the current terrain")
		quit(1)
		return
	var colliders_before := _collider_count(world)
	var boxes: int = world.cols.boxes.size()
	var surfaces: int = world.cols.surfs.size()
	Landmark.register(site, world)
	Landmark.register(site, world)
	var colliders := _collider_count(world)
	_check(colliders == site.get_meta("solids").size() and colliders <= Landmark.MAX_COLLIDERS
		and (not linked or colliders == colliders_before)
		and world.cols.boxes.size() == boxes and world.cols.surfs.size() == surfaces,
		"finite landmark solids registered once with no extra walk surface")

	var instance := site.get_child(0) as MeshInstance3D
	var mesh := instance.mesh as ArrayMesh
	var stats := _mesh_stats(instance)
	_check(Landmark.install(valley) == site and site.get_child_count() == 1 and mesh.get_surface_count() == 2
		and stats.triangles <= Landmark.MAX_TRIANGLES and stats.valid and instance.visibility_range_end == Landmark.VIEW_DISTANCE
		and instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"one bounded two-material mesh with finite geometry and zero shadow draws")
	_check(stats.clearance > .60 and stats.buried_edges > 20 and stats.burial < -.003,
		"slate bases are buried and all geometry clears the painted trail")

	var contact: PackedFloat32Array = site.get_meta("stone_contact")
	_check(contact.size() == 4 and contact[0] < 0. and contact[1] < 0. and contact[2] < 0. and contact[3] < 0.,
		"every natural slate piece has a terrain-seated footing")

	var sight := Landmark.CREEK_VIEW
	var stream: MeshInstance3D = valley.tributary_mesh
	var stream_y := _mesh_height(stream, sight)
	var bed := Land.ground(sight.x, sight.y)
	var water = world.get_meta("valley_water")
	var deep := Vector2(605., 362.)
	var water_y: float = water.surface_at(deep, Land.ground(deep.x, deep.y))
	var drawn_deep := _mesh_height(stream, deep)
	var bank := Landmark.STANDING_POINT
	var bank_y := Land.ground(bank.x, bank.y)
	var drawn_bank := -INF
	for child in valley.get_children():
		if child is MeshInstance3D and child.material_override == valley.ground_material:
			drawn_bank = maxf(drawn_bank, _mesh_height(child, bank))
	var shore := _sample_shores(stream, sight)
	_check(shore.wetted_span > 3. and shore.depth_near >= -.003 and shore.depth_near < .08
		and shore.depth_far >= -.003 and shore.depth_far < .08, "both edges of native water meet the ground")
	var clear_view := true
	for i in range(1, 18):
		var t := float(i) / 18.
		var p := bank.lerp(sight, t)
		var line_y := lerpf(bank_y + 1.65, stream_y, t)
		var crest := maxf(Land.ground(p.x, p.y), _mesh_height(instance, p))
		clear_view = clear_view and line_y > crest
	_check(absf(drawn_bank - bank_y) < .003 and stream_y - bed > .65
		and absf(drawn_deep - water_y - .011) < .05 and bank_y - stream_y > .70
		and clear_view, "native terrain and water mesh agree with simulation and retain a clear sightline")

	var rail := Landmark.RAIL_A.lerp(Landmark.RAIL_B, .5)
	var rail_y := Land.ground(rail.x, rail.y)
	_check(world.cols.blocked(rail.x, rail.y, Runner.BODY_R, rail_y)
		and not world.cols.blocked(rail.x, rail.y, Runner.BODY_R, rail_y + 1.35),
		"the rail blocks a player on foot and clears a player above the timber")
	var route_clear := true
	for z in range(366, 379):
		var axis_point := Vector2(590.1, z)
		for step in range(-8, 9):
			var p := axis_point + Vector2(float(step) * .25, 0.)
			var profile := Land.LevanteTrail.profile(p)
			if profile.x <= profile.z:
				var y := Land.ground(p.x, p.y)
				var pushed: Vector2 = world.cols.push_boxes_xz(p.x, p.y, Runner.BODY_R, y, 1.8)
				route_clear = route_clear and not world.cols.blocked(p.x, p.y, Runner.BODY_R, y) and p.distance_to(pushed) < .001
	_check(route_clear, "native Levante corridor is clear across the local painted width")
	_check(_walk(world, water), "native player can walk past the landmark and turn off the path to the dry bay")

	# Rebuild the same site without touching the live renderer or its collision registry.
	var isolated := Node3D.new()
	var rebuilt := Landmark.install(isolated)
	var repeated := rebuilt.get_child(0) as MeshInstance3D
	_check(rebuilt.position == site.position and repeated.mesh.get_faces() == mesh.get_faces()
		and rebuilt.get_meta("solids") == site.get_meta("solids"), "repeat output is deterministic")
	isolated.free()

	print("CREEK_QA linked=", linked, " bounds=", mesh.get_aabb().size, " colliders=", colliders,
		" supports_world_y=", [Land.ground(Landmark.RAIL_A.x, Landmark.RAIL_A.y), Land.ground(Landmark.RAIL_B.x, Landmark.RAIL_B.y)],
		" bank_y=", bank_y, " stream_y=", stream_y, " bed_y=", bed, " shores=", shore, " geometry=", stats)
	for arg: String in args:
		if arg.begins_with("--creek-shot=") and DisplayServer.get_name() != "headless":
			await _capture(game, arg.trim_prefix("--creek-shot="))
	quit(1 if failures else 0)


func _mesh_stats(instance: MeshInstance3D) -> Dictionary:
	var mesh := instance.mesh as ArrayMesh
	var result := {"triangles": 0, "valid": true, "clearance": INF, "buried_edges": 0, "burial": -INF}
	for s in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		result.triangles += points.size() / 3
		for i in points.size():
			var p := instance.to_global(points[i])
			result.valid = result.valid and p.is_finite() and absf(normals[i].length() - 1.) < .005
			var profile := Land.LevanteTrail.profile(Vector2(p.x, p.z))
			result.clearance = minf(result.clearance, profile.x - profile.z)
			if s != 1 or absf(colors[i].g - .61) > .01:
				continue
			var j := i - i % 3 + (i + 1) % 3
			if absf(colors[j].g - .61) > .01:
				continue
			result.buried_edges += 1
			for t in [0., .25, .5, .75, 1.]:
				var edge := p.lerp(instance.to_global(points[j]), t)
				result.burial = maxf(result.burial, edge.y - Land.ground(edge.x, edge.z))
	return result


func _mesh_height(instance: MeshInstance3D, p: Vector2) -> float:
	var local := instance.to_local(Vector3(p.x, 0., p.y))
	var bounds := instance.get_aabb()
	if not Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z).has_point(Vector2(local.x, local.z)):
		return -INF
	var from := Vector3(local.x, bounds.end.y + 1., local.z)
	var to := Vector3(local.x, bounds.position.y - 1., local.z)
	var faces := instance.mesh.get_faces()
	var height := -INF
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			height = maxf(height, instance.to_global(hit).y)
	return height


func _sample_shores(stream: MeshInstance3D, sight: Vector2) -> Dictionary:
	var result := {"wetted_span": 0., "depth_near": INF, "depth_far": INF}
	var edges := PackedFloat32Array()
	for side in [-1., 1.]:
		var wet := sight
		var dry := sight + Vector2(side * 10., 0.)
		if is_finite(_mesh_height(stream, dry)):
			return result
		for i in 12:
			var p := wet.lerp(dry, .5)
			if is_finite(_mesh_height(stream, p)):
				wet = p
			else:
				dry = p
		edges.append(wet.x)
		result["depth_near" if side < 0. else "depth_far"] = _mesh_height(stream, wet) - Land.ground(wet.x, wet.y)
	result.wetted_span = edges[1] - edges[0]
	return result


func _walk(world, water) -> bool:
	world.P = Hero.new()
	var points := [Vector2(588.65, 366.12), Vector2(590.87, 376.08), Landmark.PATH_POINT, Landmark.STANDING_POINT]
	var start: Vector2 = points[0]
	world.P.pos = Vector3(start.x, Land.ground(start.x, start.y) + .065, start.y)
	world.input = {"fw": 1., "st": 0., "run": false, "up": false, "down": false,
		"crouch": false, "guard": false, "use": false, "atk": false}
	for target: Vector2 in points.slice(1):
		var arrived := false
		for i in 280:
			var p := Vector2(world.P.pos.x, world.P.pos.z)
			var d := target - p
			if d.length() < .26:
				arrived = true
				break
			world.P.yaw = atan2(d.x, d.y)
			Runner.update_player(world, DT, world.T)
			world.events.clear()
			var surface: float = water.surface_at(p, Land.ground(p.x, p.y))
			if world.P.swim or world.P.fly or world.P.climb or world.P.mantle != null or (is_finite(surface) and world.P.pos.y < surface):
				return false
		if not arrived:
			return false
	return world.P.on_ground


func _collider_count(world) -> int:
	var count := 0
	for cell: Array in world.cols.grid.values():
		for entry: Dictionary in cell:
			count += int(entry.t == Landmark.COLLIDER_TAG)
	return count


func _capture(game: Node3D, path: String) -> void:
	game.hud.visible = false
	game._apply_valley_light(0)
	var cam: Camera3D = game.cam
	cam.fov = 52.
	cam.look_at_from_position(Vector3(588.6, 5.5, 375.35), Vector3(596.9, 3.38, 371.65))
	for i in 24:
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path) == OK, "saved native viewport capture")


func _check(ok: bool, label: String) -> void:
	print("CREEK_QA ", "OK " if ok else "FAIL ", label)
	failures += int(not ok)
