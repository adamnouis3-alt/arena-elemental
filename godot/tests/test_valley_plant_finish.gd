extends SceneTree
## Perfiles de cerca y de lejos: se comparan dos modos sin subir el coste geométrico.
const Ground:=preload("res://landscape/foliage_ground.gd")
const Grass:=preload("res://landscape/valley_grassland.gd")
const Wind:=preload("res://landscape/foliage_wind.gd")
const Pine:=preload("res://landscape/foliage_pine.gd")
var bad:=0

func _initialize()->void:
	call_deferred("_test")

func _test()->void:
	var near_counts:=PackedInt32Array()
	var far_counts:=PackedInt32Array()
	var shapes:Array[AABB]=[]
	for kind in Grass.VARIETIES:
		var close:=Grass.species(kind,true)
		var far:=Grass.species(kind,false)
		near_counts.append(close.get_faces().size()/3)
		far_counts.append(far.get_faces().size()/3)
		shapes.append(close.get_aabb())
	var fern:=Ground.fern()
	var bush:=Ground.shrub()
	check(near_counts==PackedInt32Array([100,100,160]) and far_counts==PackedInt32Array([24,24,48]),
		"hierba cercana y lejana con el número original de triángulos")
	check(fern.get_faces().size()==516*3 and bush.get_faces().size()==616*3,"helecho y matorral 3D sin nuevas caras")
	var wind:=Wind.new()
	var grass_mat:=wind.material(.90)
	var pines:=Pine.new()
	var profile:=1. if Ground.natural_finish() else 0.
	check(grass_mat.get_shader_parameter("natural_finish")==profile and pines.needles.get_shader_parameter("natural_finish")==profile,
		"el comparador cambia juntos el acabado de la hierba y las copas")
	wind.advance(.27,Vector3(10.,0.,6.),true)
	check(grass_mat.get_shader_parameter("wind_clock")>.25 and grass_mat.get_shader_parameter("wind_enabled")>.99,
		"el mismo controlador mantiene ráfagas y pisadas")
	print("VEGETACION_ACABADO_QA modo=",profile," cerca=",near_counts," lejos=",far_counts," formas=",shapes,
		" helecho=",fern.get_aabb()," mata=",bush.get_aabb())
	quit(1 if bad else 0)

func check(ok:bool,what:String)->void:
	print("VEGETACION_ACABADO_QA ","OK " if ok else "FALLO ",what)
	if not ok: bad+=1
