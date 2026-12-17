extends SceneTree
const Layer:=preload("res://landscape/valley_understory.gd")
const Grass:=preload("res://landscape/valley_grassland.gd")
const Land:=preload("res://landscape/valley_data.gd")
const Forest:=preload("res://landscape/forest_plan.gd")
var bad:=0

func _initialize()->void:
	call_deferred("run")

func run()->void:
	check(Land.init_grid(),"suelo nativo")
	var coords:Array[Vector2]=[Vector2(-332,163),Vector2(88.7,397.8),Vector2(-430,123),Vector2(-215,-389),
		Vector2(147,500),Vector2(335,379),Vector2(429,211),Forest.GLADE,Land.Lake.CENTER,Vector2(593,387),Vector2(776,500)]
	var dense_counts:=PackedInt32Array()
	var patch_counts:=PackedVector2Array()
	var original_counts:=PackedInt32Array()
	var all_safe:=true
	var low:=0
	var tall:=0
	var total:=0
	var bench:=0.
	for point in coords:
		var key:=Layer.key_at(point)
		var base:=Layer.plan(key,Grass,true)
		var start:=Time.get_ticks_usec()
		var dense:=Layer.dense_plan(key,Grass,true,base)
		bench+=float(Time.get_ticks_usec()-start)/1000.
		dense_counts.append(dense.size())
		original_counts.append(base.size())
		var max_local:=0
		var cell_count:Dictionary={}
		var occupied:Dictionary={}
		for p in base: occupied[p.origin]=true
		for pose in dense:
			var p:=pose.origin
			var xz:=Vector2(p.x,p.z)
			all_safe=all_safe and not occupied.has(p) and Layer.dense_ground_ok(xz,Grass) 				and absf(p.y-Land.raw(p.x,p.z)+.018)<.0002
			occupied[p]=true
			var subkey:=Vector2i((xz/2.5).floor())
			cell_count[subkey]=cell_count.get(subkey,0)+1
			max_local=maxi(cell_count[subkey],max_local)
			var h:=pose.basis.y.length()
			if h<=.8: low+=1
			if h>=.99: tall+=1
		total+=dense.size()
		patch_counts.append(Vector2(cell_count.size(),max_local))
		check(dense.size()<=Layer.DENSE_CAP,"límite por sector "+str(key))
	check(all_safe,"cada raíz respeta los caminos, cauces, roca, lago y relieve")
	check(dense_counts[0]>270 and dense_counts[0]>original_counts[0]*.78 and dense_counts[1]>300
		and dense_counts[1]>original_counts[1]*.70,"densidad nueva importante tanto en el pinar como en la pradera")
	var landscapes:=0
	for i in range(2,7):
		if dense_counts[i]>190: landscapes+=1
	check(landscapes>=4,"no depende de las dos vistas: crece en otras laderas y praderas")
	check(dense_counts[7]==0 and dense_counts[8]==0 and dense_counts[10]==0,"se conservan el claro, lago y arena de playa")
	check(low>=total*.61 and tall>=total*.03 and patch_counts[0].y>=22,
		"base corta, islas de altura y mechones realmente agrupados")
	var mesh:=Layer.forage_grass()
	var old_mesh:=Layer.forage_grass(false)
	var revised_mesh:=Layer.forage_grass(true)
	var old_area:=horizontal_area(old_mesh)
	var revised_area:=horizontal_area(revised_mesh)
	check(revised_area>old_area*1.35 and revised_mesh.get_aabb().size.y<old_mesh.get_aabb().size.y*1.11,
		"hojas de colonia cubren más suelo, no son simplemente más altas")
	print("HIERBA_COLONIA Área horizontal m2 antes=",old_area," después=",revised_area,
		" ratio=",revised_area/old_area," activada=",Layer.colony_enabled())
	check(mesh.get_faces().size()==24*3 and mesh.get_aabb().size.y<.27
		and Layer.DENSE_RANGE+Layer.DENSE_FADE<Layer.RANGE and Layer.DENSE_RANGE+Layer.DENSE_FADE>Layer.RANGE-Layer.FADE,"hojas 3D delgadas, con límite de detalle cercano")
	var test_key:=Layer.key_at(coords[0])
	var test_base:=Layer.plan(test_key,Grass,true)
	var simulated_roots:=PackedVector3Array()
	for pose in test_base: simulated_roots.append(pose.origin)
	var stream:=Layer.create_dense_plan(test_key,Grass,true,simulated_roots)
	var stream_frames:=0
	var max_slice_ms:=0.
	while true:
		var step_start:=Time.get_ticks_usec()
		var done:=Layer.advance_dense(stream,Layer.DENSE_WORK)
		max_slice_ms=maxf(max_slice_ms,float(Time.get_ticks_usec()-step_start)/1000.)
		stream_frames+=1
		if done: break
	check(stream.poses==Layer.dense_plan(test_key,Grass,true,test_base) and stream_frames>=4,
		"patrón determinista y dividido en varios fotogramas de streaming")
	for i in 2:
		var cover:=root_coverage(coords[i])
		check(cover.y>=cover.x+.14,"más suelo a 20cm de una raíz en una ventana de 12m alrededor de la cámara")
		print("HIERBA_DENSA_COBERTURA ",coords[i]," antes_y_despues=",cover)
	check(Layer.dense_enabled()!=OS.get_cmdline_user_args().has("--hierba-densa-base"),"comparador aísla sólo la capa suplementaria")
	var tangent_error:=0.
	var sloped:=0
	for pose in stream.poses:
		var pos:=pose.origin
		var normal:=Layer.colony_basis(Vector2(pos.x,pos.z),0.).y
		if normal.y<.98: sloped+=1
		tangent_error=maxf(tangent_error,pose.basis.y.normalized().distance_to(normal if Layer.colony_enabled() else Vector3.UP))
	check(sloped>30 and tangent_error<.001,"las colonias siguen la pendiente; el comparador conserva tallos verticales")
	print("HIERBA_DENSA_SLICES pasos=",stream_frames," muestrapeor_ms=",max_slice_ms)
	print("HIERBA_DENSA_QA original=",original_counts," nuevas=",dense_counts," grupos=",patch_counts,
		" bajas=",low," altas=",tall," cpu_ms=",bench," forma=",mesh.get_aabb()," activada=",Layer.dense_enabled())
	quit(bad)

func horizontal_area(mesh:Mesh)->float:
	var faces:=mesh.get_faces()
	var area:=0.
	for i in range(0,faces.size(),3):
		area+=absf((faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).y)*.5
	return area

func root_coverage(center:Vector2)->Vector2:
	# Raster only for measurement: fraction of 25cm sample points within 20cm of any real blade clump.
	var minp:=center-Vector2.ONE*6.
	var min_key:=Layer.key_at(minp-Vector2.ONE*.20)
	var max_key:=Layer.key_at(center+Vector2.ONE*6.20)
	var first:Dictionary={}
	var after:Dictionary={}
	for y in range(min_key.y,max_key.y+1):
		for x in range(min_key.x,max_key.x+1):
			var key:=Vector2i(x,y)
			var original:=Layer.plan(key,Grass,true)
			for pose in original: mark_root(pose,minp,first)
			var grown:=Layer.dense_plan(key,Grass,true,original)
			for pose in grown: mark_root(pose,minp,after)
	after.merge(first)
	var count:=48.*48.
	return Vector2(float(first.size())/count,float(after.size())/count)

func mark_root(pose:Transform3D,corner:Vector2,filled:Dictionary)->void:
	var p:=(Vector2(pose.origin.x,pose.origin.z)-corner)/.25
	var cell:=Vector2i(p.floor())
	for z in range(-1,2):
		for x in range(-1,2):
			var part:=cell+Vector2i(x,z)
			if part.x<0 or part.y<0 or part.x>=48 or part.y>=48: continue
			if (Vector2(part)+Vector2.ONE*.5).distance_squared_to(p)<=.8*.8: filled[part]=true

func check(ok:bool,what:String)->void:
	print("HIERBA_DENSA_QA ","OK " if ok else "FALLO ",what)
	if not ok: bad+=1
