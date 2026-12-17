extends Node3D

const Motion := preload("res://landscape/water_motion.gd")
const MAX_RIPPLES := 8
const RING_LIFE := 1.18
var _materials: Array[ShaderMaterial] = []
var _ripples := PackedVector4Array()
var _directions := PackedVector2Array()
var _count := 0
var _drops: Array[CPUParticles3D] = []
var _next_drop := 0

func install(landscape) -> Motion:
	name = "HuellasEnElAgua"
	var river: MeshInstance3D = landscape.river_mesh
	var pool: Node3D
	if landscape.trail_dressing != null:
		pool = landscape.trail_dressing.get_node_or_null("PozaDelBarranco")
	var surface: MeshInstance3D = pool.get_node("AguaHorizontal") if pool != null else null
	var impact: Vector2 = pool.stats.impact if pool != null else Vector2.ZERO
	if DisplayServer.get_name() != "headless":
		_materials.append(landscape.river_pine)
		if surface != null: _materials.append(surface.material_override)
		if landscape.tributary_mesh!=null: _materials.append(landscape.tributary_mesh.material_override)
		if landscape.lake_mesh!=null: _materials.append(landscape.lake_mesh.material_override)
		var args:=OS.get_cmdline_user_args()
		if args.has("--reflejos-agua-base"):
			for mat in _materials: mat.set_shader_parameter("reflection_gain",0.0)
		if args.has("--reflejos-traza-base"):
			for mat in _materials: mat.set_shader_parameter("reflection_trace_v2",false)
		_ripples.resize(MAX_RIPPLES)
		_directions.resize(MAX_RIPPLES)
		_make_drops()
	return Motion.new(river,surface,impact,landscape.lake_mesh)

func tick(dt: float, events: Array) -> void:
	if _materials.is_empty(): return
	var active := _count > 0
	var kept := 0
	for i in range(_count):
		var ring := _ripples[i]
		ring.z += dt
		if ring.z < RING_LIFE:
			_ripples[kept] = ring
			_directions[kept] = _directions[i]
			kept += 1
	_count = kept
	for event: Dictionary in events:
		var entry: bool = event.k == "water_entry"
		if not entry and event.k != "water_wake": continue
		var pos: Vector3 = event.p
		var strength: float = event.f
		if _count == MAX_RIPPLES:
			for i in range(1,MAX_RIPPLES):
				_ripples[i-1] = _ripples[i]
				_directions[i-1] = _directions[i]
			_count -= 1
		_ripples[_count] = Vector4(pos.x,pos.z,0.,strength if entry else -strength)
		_directions[_count] = event.get("dir", Vector2.ZERO)
		_count += 1
		if entry:
			var burst := _drops[_next_drop]
			_next_drop = (_next_drop+1)%_drops.size()
			burst.global_position = pos+Vector3.UP*.07
			burst.initial_velocity_min = 1.6+strength*1.2
			burst.initial_velocity_max = 2.5+strength*3.6
			burst.restart()
			burst.emitting = true
	if active or _count > 0:
		for material in _materials:
			material.set_shader_parameter("water_ripple_count",_count)
			material.set_shader_parameter("water_ripples",_ripples)
			material.set_shader_parameter("water_wake_dirs",_directions)

func _make_drops() -> void:
	var drop := SphereMesh.new()
	drop.radius = .041
	drop.height = .082
	drop.radial_segments = 5
	drop.rings = 2
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(.72,.86,.83,.86)
	material.render_priority = 4
	material.vertex_color_use_as_albedo = true
	drop.material = material
	var fade := Gradient.new()
	fade.set_color(0,Color.WHITE)
	fade.set_color(1,Color(1.,1.,1.,0.))
	for i in range(3):
		var burst := CPUParticles3D.new()
		burst.name = "Gotas"
		burst.mesh = drop
		burst.amount = 22
		burst.lifetime = .62
		burst.lifetime_randomness = .26
		burst.one_shot = true
		burst.explosiveness = 1.
		burst.emitting = false
		burst.direction = Vector3.UP
		burst.spread = 63.
		burst.gravity = Vector3(0.,-16.,0.)
		burst.scale_amount_min = .55
		burst.scale_amount_max = 1.30
		burst.color_ramp = fade
		burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst.set_meta("no_toon",true)
		add_child(burst)
		_drops.append(burst)
