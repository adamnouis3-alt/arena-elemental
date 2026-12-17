extends SceneTree
const Layer := preload("res://landscape/valley_understory.gd")
const Grass := preload("res://landscape/valley_grassland.gd")
const Land := preload("res://landscape/valley_data.gd")
var bad:=0

func _initialize()->void:
	call_deferred("run")

func run()->void:
	check(Land.init_grid(),"altura nativa del valle disponible")
	var total:=0
	var all_moves:=0
	var all_low:=0
	var safe:=true
	var old_ms:=0.
	var new_ms:=0.
	var counts:=PackedInt32Array()
	var moves:=PackedInt32Array()
	for p:Vector2 in [Vector2(102,385),Vector2(339,376),Vector2(-345,126),Vector2(-279,146),
		Vector2(-260,185),Vector2(-335,157),Vector2(-327,215),Vector2(315,414),Vector2(593,387),Vector2(758,501)]:
		var key:=Layer.key_at(p)
		var time:=Time.get_ticks_usec()
		var base:=Layer.plan(key,Grass,true,false)
		old_ms+=float(Time.get_ticks_usec()-time)/1000.
		time=Time.get_ticks_usec()
		var next:=Layer.plan(key,Grass,true,true)
		new_ms+=float(Time.get_ticks_usec()-time)/1000.
		var old_points:Dictionary={}
		for root_pose in base: old_points[root_pose.origin]=true
		var changed:=0
		var seen:Dictionary={}
		for pose in next:
			var at:=pose.origin
			var xz:=Vector2(at.x,at.z)
			if not old_points.has(at):
				safe=safe and Land.raw(at.x,at.z,1)<=.012
				changed+=1
				if pose.basis.y.length()<.66: all_low+=1
			safe=safe and not seen.has(at) and Grass.eligible(xz) and absf(at.y-Land.raw(at.x,at.z)+.016)<.002
			seen[at]=true
		all_moves+=changed
		total+=base.size()
		counts.append(base.size())
		moves.append(changed)
		check(base.size()==next.size() and changed<=floori(base.size()*.21),"presupuesto exacto "+str(p))
	check(safe,"raíces sin duplicar, sobre terreno válido y más margen cerca del agua")
	check(all_moves>=total*.06 and all_low>=all_moves*.96 and moves[5]>0,
		"cobertura baja real en intersticios, incluido el borde del bosque")
	var outline:=Layer.small_grass(true)
	check(outline.get_faces().size()==Layer.small_grass(false).get_faces().size(),
		"cuatro hojas por mata sin subir polígonos")
	check(Layer.plan(Layer.key_at(Vector2(102,385)),Grass,true)==
		Layer.plan(Layer.key_at(Vector2(102,385)),Grass,true,Layer.interstitial()),"comparador selecciona el perfil esperado")
	print("ENTREMATAS_QA detalle original=",counts," movidas=",moves," bajas=",all_low,
		" total=",total," cpu_muestra_ms=",Vector2(old_ms,new_ms)," caras=",outline.get_faces().size()/3)
	quit(bad)

func check(ok:bool,what:String)->void:
	print("ENTREMATAS_QA ","OK " if ok else "FALLO ",what)
	if not ok: bad+=1
