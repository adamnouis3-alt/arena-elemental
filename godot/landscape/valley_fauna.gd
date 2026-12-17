extends RefCounted
## Fauna local colocada después de los troncos y las piedras. No activa el generador del mapa original.
const Land := preload("res://landscape/valley_data.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Horses := preload("res://scripts/sim/horses.gd")
const Wildlife := preload("res://scripts/sim/wildlife.gd")
const Forest := preload("res://landscape/forest_plan.gd")

const WOLVES := [Vector2(-452,146),Vector2(-449,157),Vector2(-472,147),Vector2(-428,146),Vector2(-474,120)]
const PASTURE := [Vector2(96,385),Vector2(111,385),Vector2(102,392),Vector2(119,379),Vector2(86,393)]
const BEARS := [Vector2(389,-150),Vector2(444,-161),Vector2(452,-174),Vector2(423,-162),Vector2(361,-152)]
const HERD := "valle_pradera_del_vado"

# Independent habitats; no predators are added to the introductory route or the horse meadows.
const LAKE_DEER:=[Vector2(-110.,309.),Vector2(-115.,307.),Vector2(-126.,305.),Vector2(-121.,303.)]
const PINE_DEER:=[Vector2(-225.,193.),Vector2(-227.,198.),Vector2(-219.,195.),Vector2(-222.,200.)]
const EAST_HORSES:=[Vector2(638.,447.),Vector2(624.,467.),Vector2(660.,500.),Vector2(603.,462.),Vector2(656.,492.)]
const EAST_HERD:="valle_pradera_levante"

static func expanded() -> bool:
	return not OS.get_cmdline_user_args().has("--fauna-ampliada-base")

static func add(w) -> Dictionary:
	if w.has_meta("poblacion_valle"):
		return w.get_meta("poblacion_valle")
	var out := {"lobos":0,"caballos":0,"osos":0,"manada":"","pradera":"","oso":"","ciervos":0,"caballos_orientales":0,"grupos":[]}
	for site:Vector2 in WOLVES:
		var valid := Forest.cover(site)>.16
		for i in range(4):
			var a := i*2.4
			var reach := 1.5+i*.7
			var p := site+Vector2(sin(a),cos(a))*reach
			valid = valid and safe(w,p,.90,1.3,.57)
		if not valid: continue
		var first: int=w.ents.size()
		var pack:=Wildlife.spawn_pack(w,site.x,site.y,4,{"lvl":2,"rar":0})
		for i in range(first,w.ents.size()):
			flag(w.ents[i],"Bosque occidental")
		out.lobos=pack.ids.size()
		out.manada=pack.id
		break
	for site:Vector2 in PASTURE:
		var valid := true
		for i in range(4):
			var p:=site+Vector2.from_angle(i*TAU/4.+.72)*(2.8+float(i%2)*1.14)
			valid=valid and safe(w,p,1.18,2.1,.39) and Horses.grazing_ground(w,p.x,p.y)
		if not valid: continue
		for i in range(4):
			var p:=site+Vector2.from_angle(i*TAU/4.+.72)*(2.8+float(i%2)*1.14)
			var horse:=Mobs.mk_mob(w,"caballo",p.x,p.y,null,{"lvl":1,"rar":0})
			horse.herd=HERD
			flag(horse,"Pradera del Vado")
		out.caballos=4
		out.pradera=HERD
		break
	for site:Vector2 in BEARS:
		if not safe(w,site,1.7,2.85,.61) or Land.raw(site.x,site.y)<32.: continue
		var bear:=Mobs.mk_mob(w,"oso",site.x,site.y,null,{"lvl":4,"rar":0})
		flag(bear,"Ladera oriental")
		out.osos=1
		out.oso=bear.id
		break
	if expanded():
		var lake:=add_deer(w,LAKE_DEER,"Orilla norte del Lago del Aliso",true)
		var woods:=add_deer(w,PINE_DEER,"Claro entre pinar y ribera",false)
		var levante:=add_east_horses(w)
		for group in [lake,woods,levante]:
			if not group.is_empty(): out.grupos.append(group)
		out.ciervos=int(lake.get("count",0))+int(woods.get("count",0))
		out.caballos_orientales=int(levante.get("count",0))
	out.adicionales=0
	if expanded() and more_enabled():
		var more:=add_more(w)
		out.adicionales=int(more.count)
		out.grupos_mas=more.groups
	w.set_meta("poblacion_valle",out)
	print("VALLE_FAUNA ",out)
	return out

static func add_deer(w,sites:Array,label:String,lake:bool) -> Dictionary:
	for site:Vector2 in sites:
		var allowed:=site.distance_to(Land.START)>112.
		for i in 3:
			var a:=i*2.1
			var p:=site+Vector2(sin(a),cos(a))*(1.2+i*.9)
			allowed=allowed and safe(w,p,1.,1.95,.36) and free_of_hunters(w,p,74.)
			if lake and Land.Lake.enabled():
				allowed=allowed and Land.ground(p.x,p.y)>Land.Lake.LEVEL+.48 and Land.Lake.shape(p)>1.21
		if not allowed: continue
		var animals:=Wildlife.spawn_herd(w,site.x,site.y,3,{"lvl":1,"rar":0})
		for animal:Dictionary in animals:
			flag(animal,label)
		return group_data(label,site,animals)
	return {}

static func add_east_horses(w) -> Dictionary:
	for site:Vector2 in EAST_HORSES:
		var allowed:=true
		for i in 3:
			var p:=east_paddock(site,i)
			allowed=allowed and safe(w,p,1.3,2.1,.33) and Horses.grazing_ground(w,p.x,p.y) and free_of_hunters(w,p,95.)
		if not allowed: continue
		var animals:Array=[]
		for i in 3:
			var p:=east_paddock(site,i)
			var horse:=Mobs.mk_mob(w,"caballo",p.x,p.y,null,{"lvl":1,"rar":0})
			horse.herd=EAST_HERD
			flag(horse,"Pradera oriental de Levante")
			animals.append(horse)
		return group_data("Pradera oriental de Levante",site,animals)
	return {}

static func east_paddock(site:Vector2,i:int) -> Vector2:
	return site+Vector2.from_angle(float(i)*TAU/3.+.84)*(3.45+float(i%2)*1.5)

static func free_of_hunters(w,p:Vector2,d:float) -> bool:
	for o:Dictionary in w.ents:
		if o.kind not in ["lobo","oso"]: continue
		var q:Vector3=o.pos
		if p.distance_squared_to(Vector2(q.x,q.z))<d*d: return false
	return true

static func group_data(label:String,site:Vector2,animals:Array) -> Dictionary:
	var ids:Array=[]
	for o:Dictionary in animals: ids.append(o.id)
	return {"region":label,"center":site,"count":animals.size(),"ids":ids}

static func baseline_intact(w) -> bool:
	var data:Dictionary=w.get_meta("poblacion_valle",{})
	var expected:=17+int(data.get("ciervos",0))+int(data.get("caballos_orientales",0))+int(data.get("adicionales",0))
	return int(w.ents.size())==expected and not w.spawning and int(data.get("lobos",0))==4 and int(data.get("caballos",0))==4 and int(data.get("osos",0))==1

static func flag(animal:Dictionary, region: String) -> void:
	animal.fauna_valle=region
	animal.fauna_origin=animal.pos

static func safe(w,p: Vector2, width: float, tall: float, grade: float) -> bool:
	var y:=Land.ground(p.x,p.y)
	if y<1.6 or Land.raw(p.x,p.y,1)>.022 or Land.raw(p.x,p.y,2)>.28:
		return false
	var dx:=Land.raw(p.x+1.3,p.y)-Land.raw(p.x-1.3,p.y)
	var dz:=Land.raw(p.x,p.y+1.3)-Land.raw(p.x,p.y-1.3)
	if Vector2(dx,dz).length()/2.6>grade: return false
	if w.cols.blocked(p.x,p.y,width,y,tall): return false
	return w.cols.push_boxes_xz(p.x,p.y,width,y,tall).distance_squared_to(p)<.00001


# ---------------------------------------------------------------- fauna adicional
## Más manadas por todo el valle: ciervos, caballos, dos manadas de lobos y dos osos. Se colocan con una búsqueda
## sacudida con su propio generador (no toca `w.rnd`), lejos del inicio, de las sendas y entre sí.
const MORE_SEED:=551207
const MORE_PLAN:=[["ciervo",8,3,95.],["caballo",3,3,170.],["lobo",2,4,300.],["oso",2,1,300.]]
static var _lane_pts:Array[Vector2]=[]

static func more_enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--fauna-mas-base")

static func lane_distance(p:Vector2) -> float:
	if _lane_pts.is_empty():
		var plan=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
		if plan is Dictionary:
			for lane in (plan.get("lanes",{}) as Dictionary).values():
				for pt in lane: _lane_pts.append(Vector2(float(pt[0]),float(pt[1])))
	var d:=1e9
	for q in _lane_pts: d=minf(d,p.distance_to(q))
	return d

static func add_more(w) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=MORE_SEED
	var out:={"count":0,"groups":[]}
	var centers:Array[Vector2]=[]
	for row:Array in MORE_PLAN:
		var kind:String=row[0]
		var made:=0
		for tries in 900:
			if made>=int(row[1]): break
			var site:=Vector2(rng.randf_range(-740.,720.),rng.randf_range(-620.,640.))
			if site.distance_to(Land.START)<float(row[3]) or lane_distance(site)<(60. if kind in ["ciervo","caballo"] else 140.): continue
			var near:=false
			for c in centers: if c.distance_to(site)<140.: near=true;break
			if near: continue
			var n:int=row[2]
			var spots:Array[Vector2]=[]
			var ok:=true
			for i in n:
				var p:=site+Vector2.from_angle(float(i)*TAU/float(n)+.6)*(2.8+float(i%2)*1.3)
				spots.append(p)
				var grade:=.36 if kind!="oso" else .55
				ok=ok and safe(w,p,1.2 if kind!="oso" else 1.7,2.1 if kind!="oso" else 2.85,grade) and free_of_hunters(w,p,90.)
				if kind=="caballo": ok=ok and Horses.grazing_ground(w,p.x,p.y)
				if not ok: break
			if not ok: continue
			var animals:Array=[]
			var label:="Fauna del valle"
			match kind:
				"ciervo": animals=Wildlife.spawn_herd(w,site.x,site.y,n,{"lvl":1,"rar":0})
				"caballo":
					var hid:="valle_caballos_"+str(made)
					for p in spots:
						var h:=Mobs.mk_mob(w,"caballo",p.x,p.y,null,{"lvl":1,"rar":0})
						h.herd=hid
						animals.append(h)
				"lobo":
					var first:int=w.ents.size()
					Wildlife.spawn_pack(w,site.x,site.y,n,{"lvl":2+made,"rar":0})
					for i in range(first,w.ents.size()): animals.append(w.ents[i])
				"oso": animals=[Mobs.mk_mob(w,"oso",site.x,site.y,null,{"lvl":4+made,"rar":0})]
			for a:Dictionary in animals: flag(a,label)
			centers.append(site)
			out.groups.append(group_data(label,site,animals))
			out.count+=animals.size()
			made+=1
	return out
