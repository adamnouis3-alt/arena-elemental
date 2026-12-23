extends RefCounted

const SHADER := preload("res://landscape/foliage_wind.gdshader")
const Ground := preload("res://landscape/foliage_ground.gd")
const RADIUS := 1.35
const RECOVERY := .64
const SAMPLE_INTERVAL := .135
const SLOTS := 5

var enabled := true
var gale := 0. # clima (valley_weather.gd): 0 brisa de siempre .. 1 temporal
var blow := 0. # 1 solo con el clima «viento fuerte»: arranca hojas (valley_leaf_fall.gd)
var gale_dir := Vector2.RIGHT
var clock := 0.
var direction := Vector2.RIGHT
var pressure := PackedVector4Array()
var pressure_bounds := Vector4.ZERO
var history: Array[Vector4] = []
var materials: Array[ShaderMaterial] = []


func _init() -> void:
	pressure.resize(SLOTS)


func material(flexibility: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("pressure_radius",RADIUS)
	mat.set_shader_parameter("flexibility",flexibility)
	mat.set_shader_parameter("natural_finish",1. if Ground.natural_finish() else 0.)
	materials.append(mat)
	return mat


func advance(dt: float, foot: Vector3, on_ground: bool) -> void:
	clock += dt*(1.+1.7*gale)
	direction = Vector2.from_angle(.43 + .67*sin(clock*.30) + .25*sin(clock*.11+.7))
	direction = direction.lerp(gale_dir,clampf(gale*1.4,0.,.9)).normalized()
	if not history.is_empty() and foot.distance_squared_to(Vector3(history[0].x,history[0].y,history[0].z)) > 36.:
		history.clear()
	if on_ground:
		var sample := Vector4(foot.x,foot.y,foot.z,clock)
		if history.is_empty() or clock-history[0].w>=SAMPLE_INTERVAL:
			history.push_front(sample)
			if history.size()>=SLOTS: history.pop_back()
	for i in range(SLOTS):
		pressure[i] = Vector4.ZERO
		if i==0 and on_ground:
			pressure[i] = Vector4(foot.x,foot.y,foot.z,1.)
		elif i>0 and i<=history.size():
			var sample := history[i-1]
			sample.w = 1.-smoothstep(0.,RECOVERY,clock-sample.w)
			pressure[i] = sample
	var low := Vector2.INF
	var high := -Vector2.INF
	for sample in pressure:
		if sample.w<=0.: continue
		var center := Vector2(sample.x,sample.z)
		low = low.min(center)
		high = high.max(center)
	pressure_bounds = Vector4.ZERO if low==Vector2.INF else Vector4(low.x-RADIUS,low.y-RADIUS,high.x+RADIUS,high.y+RADIUS)
	for mat in materials:
		mat.set_shader_parameter("wind_clock",clock)
		mat.set_shader_parameter("wind_direction",direction)
		mat.set_shader_parameter("wind_enabled",1.+2.1*gale*gale if enabled else 0.)
		mat.set_shader_parameter("pressure",pressure)
		mat.set_shader_parameter("pressure_bounds",pressure_bounds)
