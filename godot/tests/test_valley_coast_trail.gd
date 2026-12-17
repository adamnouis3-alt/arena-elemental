extends SceneTree
const Trail:=preload("res://landscape/valley_coast_trail.gd")
const River:=preload("res://landscape/valley_tributary.gd")
const Land:=preload("res://landscape/valley_data.gd")
var bad:=0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	check(Land.init_grid(),"rejilla nativa cargada")
	if not Trail.enabled():
		print("LEVANTE_QA modo base; costa y geometrías nativas conservadas")
		quit(1 if bad>0 else 0)
		return
	var route:=Trail.centerline()
	var tex:=Trail._mask_texture()
	var image:=tex.get_image()
	var all_dry:=true
	var min_ground:=INF
	var cover:=true
	var length:=Trail.total_length()
	var widest_step:=0.
	var max_grade:=0.
	var min_river_gap:=INF
	for i in route.size():
		var p:Vector2=route[i]
		var terrain:=Land.ground(p.x,p.y)
		all_dry=all_dry and terrain>=.085
		min_ground=minf(min_ground,terrain)
		if River.REACH.has_point(p):
			var q:=River.profile(p)
			min_river_gap=minf(min_river_gap,q.z-River._width(q,p)*1.31)
			all_dry=all_dry and River.surface_at(p,terrain)==INF
		if i<route.size()-4:
			var uv:Vector2=(p-Trail.RECT.position)/Trail.RECT.size
			var target:=Vector2i((uv*Vector2(image.get_size())).floor())
			cover=cover and image.get_pixelv(target).r>.61
		if i>0:
			var a:Vector2=route[i-1]
			var step:=p.distance_to(a)
			widest_step=maxf(widest_step,step)
			var grade:=absf(terrain-Land.ground(a.x,a.y))/step
			max_grade=maxf(max_grade,grade)
	check(length>430. and length<490. and widest_step<4.2,"curvas con resolución de pocos metros")
	check(cover,"la senda está pintada de forma continua en el terreno")
	check(all_dry and min_river_gap>4.0,"trazado seco sin puentes, cauce profundo ni obstáculos en el agua")
	check(max_grade<.44,"la pendiente máxima local permite caminar")
	var p0:Vector2=route[0]
	check(Land.raw(p0.x,p0.y,1)>.38,"el arranque enlaza con el sendero de pastos existente")
	print("LEVANTE_TEST longitud_m=",snappedf(length,.1)," mínimo_sobre_mar=",snappedf(min_ground,.01)," máxima_pendiente=",snappedf(max_grade,.001),
		" separación_agua=",snappedf(min_river_gap,.01)," mapa_px=",image.get_size()," extremos=",route[0]," -> ",route[-1])
	quit(1 if bad>0 else 0)

func check(ok:bool,label:String) -> void:
	print("LEVANTE_QA ","OK " if ok else "FALLO ",label)
	if not ok: bad+=1
