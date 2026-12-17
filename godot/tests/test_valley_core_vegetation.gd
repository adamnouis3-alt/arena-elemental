extends SceneTree
## Orlas nativas con el mundo real e instancias agrupadas.
const Fill:=preload("res://landscape/valley_core_vegetation.gd")
const Land:=preload("res://landscape/valley_data.gd")
var bad:=0

func _initialize()->void:
	call_deferred("_test")

func _test()->void:
	var game:Node3D=load("res://scenes/main.tscn").instantiate()
	game.saves_enabled=false
	root.add_child(game)
	await process_frame
	game.finish_world(true)
	game.ui.start_game()
	game.set_process(false)
	var eco=game.valley_renderer.ecology
	if not Fill.enabled():
		ok(eco!=null and eco.core_fill.is_empty(),"comparación: sin orlas, se conserva la ecología")
	else:
		var result:Dictionary=eco.core_fill if eco!=null else {}
		if result.is_empty():
			ok(false,"el paisaje nativo instala las orlas")
		else:
			var roots:PackedVector3Array=result.roots
			var zones:PackedInt32Array=result.zones
			var counts:PackedInt32Array=result.counts
			ok(roots.size()>1100 and roots.size()<=Fill.CAP and result.sectors<=75 and result.new_sectors<=52,"presupuesto acotado y repartido en sectores")
			ok(zones.size()==Fill.POINTS.size() and zones.count(0)==0 and counts[2]+counts[3]>160,
				"vegetación alta y baja en las orlas, laderas y pastos")
			var safe:=true
			var unique:Dictionary={}
			for root_pos in roots:
				var p:=Vector2(root_pos.x,root_pos.z)
				var kind:=int(root_pos.y)
				safe=safe and Fill.permitted(p,kind) and eco.vegetation.plantable(p,.72,.69,.34,.396)
				unique[p]=true
			ok(safe and unique.size()==roots.size(),"sin pavimento, agua, roca, ni centros de pasto ocupados")
			var batched:=0
			for child in eco.get_children():
				if child is MultiMeshInstance3D and child.has_meta("planta_ladera") and child.material_override is ShaderMaterial:
					batched+=1
			ok(batched>0,"los nuevos grupos utilizan los lotes nativos con viento y recorte por distancia")
			print("VALLE_ORLAS_QA cuentas=",counts," reparto=",zones," sectores=",result.sectors," lotes_tierra=",batched)
	game.queue_free()
	await process_frame
	quit(1 if bad else 0)

func ok(value:bool,label:String)->void:
	print("VALLE_ORLAS_QA ","OK " if value else "FALLO ",label)
	if not value: bad+=1
