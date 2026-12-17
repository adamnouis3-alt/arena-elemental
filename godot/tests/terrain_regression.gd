extends SceneTree

const Land:=preload("res://landscape/valley_data.gd")
const Filter:=preload("res://landscape/terrain_filter.gd")
const Trail:=preload("res://landscape/trail_plan.gd")
const Ravine:=preload("res://landscape/ravine_plan.gd")
const Scree:=preload("res://landscape/scree_dressing.gd")
const DATA:="res://landscape/data/"

var failures:=0
var original:PackedFloat32Array
var filtered:PackedFloat32Array
var xs:PackedFloat32Array
var zs:PackedFloat32Array

func _initialize() -> void:
	check(Land.init_grid() and Land.plunge_pool,"cuadrícula de la poza activa")
	if failures: quit(failures); return
	xs=Land.x_axis
	zs=Land.z_axis
	original=_floats("terrain-poza.bin")
	filtered=Land.samples
	var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(DATA+"layout.json"))
	check(xs.size()==383 and zs.size()==350 and original.size()==filtered.size(),"rejilla nativa 383 × 350")
	check(filtered==Filter.apply(xs,zs,original,layout,Land.WATER_LEVEL),"recálculo determinista desde el original")
	_check_grid()
	var mask:=Filter._mask(xs,zs,original,layout,Land.WATER_LEVEL)
	_roughness(Rect2(-570.,-180.,880.,390.),"tierras bajas",7.,45.,mask)
	_roughness(Rect2(-530.,-630.,890.,330.),"laderas altas",85.,235.,mask)
	_support("río / triángulos recortados",_water_points("river.bin"))
	_support("poza / triángulos recortados",_water_points("poza.bin"))
	var pool:=PackedVector2Array()
	var banks:=PackedVector2Array()
	var north:=_floats("terrain-norte.bin")
	for j in range(zs.size()):
		for i in range(xs.size()):
			var k:=(j*xs.size()+i)*4
			if original[k]!=north[k]: pool.append(Vector2(xs[i],zs[j]))
			if zs[j]>180. and original[k+2]>.01: banks.append(Vector2(xs[i],zs[j]))
	_support("poza / vaso y labio excavados",pool)
	_support("orillas / máscara de ribera",banks)
	_support("cascada",_corridor(PackedVector2Array(Trail.CASCADE_LINE),3.2))
	_support("rebosadero",_corridor(PackedVector2Array([Vector2(-32.8,-318.1),Vector2(-23.84,-289.25)]),3.))
	_support("vado",_corridor(PackedVector2Array([Vector2(26.,337.),Vector2(26.,254.)]),2.))
	_support("barranco",_corridor(PackedVector2Array(Ravine.ROUTE),1.4))
	var west:=PackedVector2Array()
	for name:String in ["hub","west","west_link","upper"]:
		var lane:=PackedVector2Array()
		for row:Array in layout.lanes[name]: lane.append(Vector2(row[0],row[1]))
		west.append_array(_corridor(lane,6.))
	_support("senda oeste",west)
	_check_scree()
	quit(failures)

func _floats(name:String) -> PackedFloat32Array:
	return FileAccess.get_file_as_bytes(DATA+name).to_float32_array()

func _water_points(name:String) -> PackedVector2Array:
	var flat:=_floats(name)
	var points:=PackedVector2Array()
	for k in range(0,flat.size(),2): points.append(Vector2(flat[k],flat[k+1]))
	return points

func _corridor(line:PackedVector2Array,radius:float) -> PackedVector2Array:
	var points:=PackedVector2Array()
	for i in range(1,line.size()):
		var a:=line[i-1]; var b:=line[i]
		var side:=(b-a).normalized().orthogonal()*radius
		var steps:=maxi(1,ceili(a.distance_to(b)*2.))
		for j in range(steps+1):
			var p:=a.lerp(b,float(j)/steps)
			for t in [-1.,-.5,0.,.5,1.]: points.append(p+side*t)
	return points

func _support(label:String,points:PackedVector2Array) -> void:
	var seen:=PackedByteArray()
	seen.resize(xs.size()*zs.size())
	var vertices:=0
	var changes:=0
	var max_delta:=0.
	for p:Vector2 in points:
		var lx:=Land.lower_index(xs,p.x)
		var lz:=Land.lower_index(zs,p.y)
		# Cuatro esquinas de la celda y el anillo de vértices que sostienen sus normales.
		for j in range(maxi(0,lz-1),mini(zs.size(),lz+3)):
			for i in range(maxi(0,lx-1),mini(xs.size(),lx+3)):
				var v:=j*xs.size()+i
				if seen[v]: continue
				seen[v]=1
				vertices+=1
				var delta:=absf(filtered[v*4]-original[v*4])
				changes+=int(delta>0.)
				max_delta=maxf(max_delta,delta)
	check(vertices>0 and changes==0,"%s: %d muestras, %d vértices de apoyo, Δ máx %.6f m (%d cambios)" %
		[label,points.size(),vertices,max_delta,changes])

func _check_grid() -> void:
	var minimum:=INF
	var maximum:=-INF
	var peak_before:=-INF
	var peak_after:=-INF
	var moved:=0
	var material_changes:=0
	var wet_changes:=0
	var finite:=true
	for k in range(0,original.size(),4):
		var delta:=filtered[k]-original[k]
		minimum=minf(minimum,delta); maximum=maxf(maximum,delta)
		peak_before=maxf(peak_before,original[k]); peak_after=maxf(peak_after,filtered[k])
		finite=finite and is_finite(filtered[k])
		moved+=int(delta!=0.)
		if original[k]<=Land.WATER_LEVEL or filtered[k]<=Land.WATER_LEVEL:
			wet_changes+=int(delta!=0.)
		for channel in range(1,4): material_changes+=int(original[k+channel]!=filtered[k+channel])
	check(finite and moved>10000 and minimum>-.861 and maximum<.861,
		"vértices retocados: %d / %d, Δ [%+.5f, %+.5f] m, cota máxima %.5f → %.5f m" %
		[moved,original.size()/4,minimum,maximum,peak_before,peak_after])
	check(material_changes==0 and wet_changes==0,"canales de material intactos y ninguna muestra gana ni pierde agua")

func _roughness(box:Rect2,label:String,y_min:float,y_max:float,mask:PackedFloat32Array) -> void:
	var before:=PackedFloat32Array()
	var after:=PackedFloat32Array()
	var open_before:=PackedFloat32Array()
	var open_after:=PackedFloat32Array()
	for j in range(2,zs.size()-2):
		for i in range(2,xs.size()-2):
			var k:=(j*xs.size()+i)*4
			if not box.has_point(Vector2(xs[i],zs[j])) or original[k]<y_min or original[k]>y_max: continue
			before.append(_rough_sample(original,i,j,k))
			after.append(_rough_sample(filtered,i,j,k))
			if mask[j*xs.size()+i]==1.:
				open_before.append(before[-1])
				open_after.append(after[-1])
	before.sort(); after.sort()
	var q:=floori(.95*(before.size()-1))
	var reduction:=100.*(1.-after[q]/before[q])
	check(reduction>8. and before.size()>1000,
		"%s x=[%.0f, %.0f), z=[%.0f, %.0f), y=[%.0f, %.0f] m: %d vértices, p95 %.5f → %.5f m (%.2f %%)" %
		[label,box.position.x,box.end.x,box.position.y,box.end.y,y_min,y_max,before.size(),before[q],after[q],reduction])
	open_before.sort(); open_after.sort()
	q=floori(.95*(open_before.size()-1))
	reduction=100.*(1.-open_after[q]/open_before[q])
	# Hay zonas bajas ya por debajo de 5 mm antes del filtro.
	check((reduction>15. or (open_before[q]<.005 and open_after[q]<.005)) and open_before.size()>1000,
		"%s fuera de las zonas protegidas y su transición: %d vértices, p95 %.5f → %.5f m (%.2f %%)" %
		[label,open_before.size(),open_before[q],open_after[q],reduction])

func _rough_sample(map:PackedFloat32Array,i:int,j:int,k:int) -> float:
	var stride:=xs.size()*4
	var x:=lerpf(_curvature(map,i-1,j,k-4),_curvature(map,i+1,j,k+4),inverse_lerp(xs[i-1],xs[i+1],xs[i]))
	var z:=lerpf(_curvature(map,i,j-1,k-stride),_curvature(map,i,j+1,k+stride),inverse_lerp(zs[j-1],zs[j+1],zs[j]))
	return absf(_curvature(map,i,j,k)-(x+z)*.5)

func _curvature(map:PackedFloat32Array,i:int,j:int,k:int) -> float:
	# La variación de la curvatura local mide aristas y puntas de pocas celdas.
	var stride:=xs.size()*4
	var x:=lerpf(map[k-4],map[k+4],inverse_lerp(xs[i-1],xs[i+1],xs[i]))
	var z:=lerpf(map[k-stride],map[k+stride],inverse_lerp(zs[j-1],zs[j+1],zs[j]))
	return map[k]-(x+z)*.5

func _check_scree() -> void:
	var rock:=Scree.new()
	var stats:Dictionary=rock.install(func(p:Vector2,channel:int): return Land.raw(p.x,p.y,channel))
	var count:int=stats.shelves+stats.blocks+stats.gravel
	check(stats.shelves>55 and stats.blocks>110 and stats.gravel>1500 and stats.chute_slabs>9,
		"pedrera instalada con afloramientos, bloques, grava y losas del cauce")
	check(stats.rounded>count*.25 and stats.angular>count*.25 and stats.rounded+stats.angular==count
		and stats.span_min_m<.12 and stats.span_max_m>7.,"dos familias de formas y tamaños nominales entre grava y losas")
	check(stats.batches==rock.get_child_count() and stats.batches<100 and stats.triangles<155000
		and stats.max_gap_m<=0.,"malla por lotes, dentro del presupuesto y con sus apoyos enterrados")
	rock.free()

func check(ok:bool,label:String) -> void:
	if ok: print("TERRENO OK ",label)
	else:
		printerr("TERRENO ERROR ",label)
		failures+=1
