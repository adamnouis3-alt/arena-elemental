extends Node3D

const Plan := preload("res://landscape/ravine_plan.gd")
const Kit := preload("res://landscape/trail_kit.gd")
const Woods := preload("res://landscape/woodland_module.gd")
const Land := preload("res://landscape/valley_data.gd")

# Afloramientos a los lados de la senda y grupos quebrados en la orilla, con huecos entre ellos.
# Cada fila tiene posición, perfil, escala y giro de estrato.
const ROCKS := [
	[Vector2(-124, -395), 2, Vector3(2.0, 1.9, 1.4), -.51],
	[Vector2(-116, -392), 0, Vector3(1.8, 1.05, 1.4), -.19],
	[Vector2(-126, -373), 1, Vector3(2.1, 1.61, 1.8), .31],
	[Vector2(-145, -335), 2, Vector3(1.8, 1.68, 1.3), .84],
	[Vector2(-154, -299), 1, Vector3(2.2, 1.9, 1.6), -.71],
	[Vector2(-127, -290), 0, Vector3(2.5, 1.97, 1.3), -.15],
	[Vector2(-92, -289), 2, Vector3(2.8, 2.4, 1.6), .16],
	[Vector2(-67, -309), 2, Vector3(2.85, 2.15, 2.3), -.62],
	[Vector2(-58, -307), 0, Vector3(2.5, 1.85, 1.5), -.44],
	[Vector2(-51.8, -312), 1, Vector3(1.78, 1.66, 1.51), .33],
	[Vector2(-47.5, -330), 2, Vector3(3.55, 2.6, 2.3), -.28],
	[Vector2(-44.7, -332), 0, Vector3(2.65, 2.2, 1.6), -.42],
	[Vector2(-44, -320), 2, Vector3(2.15, 1.72, 1.6), -.55],
	[Vector2(-42.5, -322), 0, Vector3(2.05, 1.34, 1.48), -.39],
	[Vector2(-41, -324), 0, Vector3(1.56, .89, 1.12), -.71],
	[Vector2(-41, -330.0), 0, Vector3(2.2, 1.73, 1.3), .24],
	[Vector2(-40.9, -332.0), 1, Vector3(2.2, 1.56, 1.65), .83],
	[Vector2(-30.1, -332.4), 2, Vector3(2.9, 2.21, 1.98), -.55],
	[Vector2(-28.8, -330.5), 0, Vector3(2.02, 1.24, 1.58), -.32],
	[Vector2(-26.7, -330.2), 1, Vector3(2.65, 2.19, 1.75), -.41],
	[Vector2(-24, -327), 2, Vector3(3.25, 2.36, 2.18), .21],
	[Vector2(-24.95, -324.65), 0, Vector3(2.45, 1.95, 1.58), -.36],
	[Vector2(-39.3, -316.8), 0, Vector3(2.15, .99, 1.31), .55],
	[Vector2(-39.5, -315.2), 2, Vector3(1.49, 1.44, 1.33), .31],
]
const TUFTS := [
	Vector2(-122, -395), Vector2(-117, -391), Vector2(-122, -377), Vector2(-129, -380),
	Vector2(-148, -330), Vector2(-155, -301), Vector2(-141, -295), Vector2(-94, -289),
	Vector2(-68, -310), Vector2(-59, -306), Vector2(-53, -311), Vector2(-46, -331),
	Vector2(-43.5, -326.9), Vector2(-43.5, -319.6), Vector2(-41.7, -321.5),
	Vector2(-39.3, -317), Vector2(-27, -332.8), Vector2(-26.5, -326.1), Vector2(-25, -318.7),
]

func install(sample: Callable, water: float, impact: Vector2) -> void:
	name = "OrillasDelBarranco"
	var slate := ShaderMaterial.new()
	slate.shader = preload("res://landscape/trail_stone.gdshader")
	slate.set_shader_parameter("stone_tex", preload("res://landscape/assets/cliff.jpg"))
	slate.set_shader_parameter("ravine_stone", true)
	slate.set_shader_parameter("pool_height", water - Land.WATER_LEVEL)
	slate.set_shader_parameter("splash_center", impact)
	var forms := [Kit.shale(12), Kit.shale(25), Kit.shale(38)]
	for row in ROCKS:
		var point: Vector2 = row[0]
		var size: Vector3 = row[2]
		# El margen usa la envolvente del bloque girado, incluso cerca de las curvas.
		if Plan.distance_to_tread(point) < 1.55 + Vector2(.72 * size.x, .56 * size.z).length():
			continue
		var node := MeshInstance3D.new()
		node.mesh = forms[row[1]]
		node.material_override = slate
		var dx := float(sample.call(point + Vector2.RIGHT, 0)) - float(sample.call(point + Vector2.LEFT, 0))
		var dz := float(sample.call(point + Vector2.DOWN, 0)) - float(sample.call(point + Vector2.UP, 0))
		var tilt := Vector3(-dx, 2.8, -dz).normalized()
		var basis := Basis(Quaternion(Vector3.UP, tilt)) * Basis(Vector3.UP, row[3])
		var y := float(sample.call(point, 0)) - .23 * size.y
		node.transform = Transform3D(basis.scaled_local(size), Vector3(point.x, y, point.y))
		node.visibility_range_end = 190.
		add_child(node)

	var reeds := ShaderMaterial.new()
	reeds.shader = preload("res://landscape/woodland.gdshader")
	reeds.set_shader_parameter("wind_strength", .12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 83721
	var green := Woods.tuft(207, false)
	var dry := Woods.tuft(419, true)
	for anchor: Vector2 in TUFTS:
		for i in range(4):
			var point := anchor + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(.08, .83)
			var y := float(sample.call(point, 0))
			if y < water + .12 or Plan.distance_to_tread(point) < 2.25:
				continue
			var blade := MeshInstance3D.new()
			blade.mesh = green if y < water + 4. else dry
			blade.material_override = reeds
			blade.position = Vector3(point.x, y - .055, point.y)
			blade.rotation.y = rng.randf() * TAU
			blade.scale = Vector3(.96, rng.randf_range(1.15, 2.56), .96)
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			blade.visibility_range_end = 95.
			add_child(blade)
