extends RefCounted

const DenMountain:=preload("res://landscape/bear_mountain.gd")
const Tributary:=preload("res://landscape/valley_tributary.gd")
const TerrainFilter:=preload("res://landscape/terrain_filter.gd")
const Highland:=preload("res://landscape/valley_highland_sculpt.gd")
const Coast:=preload("res://landscape/valley_coast.gd")
const Lake:=preload("res://landscape/valley_lake.gd")
const LevanteTrail:=preload("res://landscape/valley_coast_trail.gd")
const Relief:=preload("res://landscape/valley_relief.gd")
const WATER_LEVEL:=4.35
const START:=Vector2(7.5,333.)
const SIZE:=Vector2(1600.,1400.)
const HALF_X:=800.
const HALF_Z:=700.
static var x_axis:PackedFloat32Array
static var z_axis:PackedFloat32Array
static var samples:PackedFloat32Array
static var north_sculpted:=false
static var plunge_pool:=false

static func requested() -> bool:
	return OS.get_cmdline_user_args().has("--valle")

static func ravine_polished() -> bool:
	return plunge_pool and not OS.get_cmdline_user_args().has("--barranco-base")

static func init_grid() -> bool:
	if not samples.is_empty(): return true
	var plan=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/data/layout.json"))
	if not plan is Dictionary: return false
	var xs:=PackedFloat32Array(plan.get("x",[]))
	var zs:=PackedFloat32Array(plan.get("z",[]))
	var baseline_path:="res://landscape/data/terrain.bin"
	var sculpt_path:="res://landscape/data/terrain-norte.bin"
	north_sculpted=not OS.get_cmdline_user_args().has("--ladera-base") and FileAccess.file_exists(sculpt_path)
	var pool_path:="res://landscape/data/terrain-poza.bin"
	plunge_pool=north_sculpted and not OS.get_cmdline_user_args().has("--cascada-base") and not OS.get_cmdline_user_args().has("--senda-base") and FileAccess.file_exists(pool_path) and FileAccess.file_exists("res://landscape/data/poza.bin")
	var selected:=pool_path if plunge_pool else (sculpt_path if north_sculpted else baseline_path)
	var raw_samples:=FileAccess.get_file_as_bytes(selected).to_float32_array()
	if raw_samples.size()!=xs.size()*zs.size()*4 and plunge_pool:
		plunge_pool=false
		raw_samples=FileAccess.get_file_as_bytes(sculpt_path).to_float32_array()
	if raw_samples.size()!=xs.size()*zs.size()*4 and north_sculpted:
		north_sculpted=false
		raw_samples=FileAccess.get_file_as_bytes(baseline_path).to_float32_array()
	print("ELEMENTAL_NORTH_PASS enabled=",north_sculpted)
	if xs.size()<2 or zs.size()<2 or raw_samples.size()!=xs.size()*zs.size()*4: return false
	x_axis=xs
	z_axis=zs
	# La malla y la simulación reciben la misma rejilla antes de interpolar.
	samples=TerrainFilter.apply(xs,zs,raw_samples,plan,WATER_LEVEL) if plunge_pool else raw_samples
	if Highland.enabled(): samples=Highland.sculpt(xs,zs,samples,WATER_LEVEL)
	if Tributary.enabled(): samples=Tributary.sculpt(xs,zs,samples,WATER_LEVEL)
	if not OS.get_cmdline_user_args().has("--cueva-oso-base"):
		samples=DenMountain.sculpt(xs,zs,samples)
	if Relief.enabled(): samples=Relief.sculpt(xs,zs,samples,plan,WATER_LEVEL)
	if Coast.enabled(): samples=Coast.sculpt(xs,zs,samples,WATER_LEVEL)
	if LevanteTrail.enabled(): samples=LevanteTrail.sculpt(xs,zs,samples,WATER_LEVEL)
	if Lake.enabled(): samples=Lake.sculpt(xs,zs,samples,WATER_LEVEL)
	preload("res://landscape/loma_layout.gd").shape(xs,zs,samples,WATER_LEVEL)
	return true

static func lower_index(axis:PackedFloat32Array,v:float) -> int:
	var lo:=0
	var hi:=axis.size()-1
	while hi-lo>1:
		var mid:=(lo+hi)>>1
		if axis[mid]<=v: lo=mid
		else: hi=mid
	return lo

static func raw(x:float,z:float,channel:int=0) -> float:
	var i:=lower_index(x_axis,x)
	var j:=lower_index(z_axis,z)
	var u:=clampf(inverse_lerp(x_axis[i],x_axis[i+1],x),0.,1.)
	var v:=clampf(inverse_lerp(z_axis[j],z_axis[j+1],z),0.,1.)
	var stride:=x_axis.size()*4
	var k:=i*4+j*stride+channel
	var a:=samples[k];var b:=samples[k+4];var c:=samples[k+stride];var d:=samples[k+stride+4]
	if u+v<=1.0: return a*(1.-u-v)+b*u+c*v
	return b*(1.-v)+c*(1.-u)+d*(u+v-1.)

static func ground(x:float,z:float) -> float:
	# Gameplay water in Elemental is Y=0. Only the vertical datum changes.
	return raw(x,z)-WATER_LEVEL
