extends SceneTree
const Grass:=preload("res://landscape/valley_grassland.gd")
const Ground:=preload("res://landscape/valley_understory.gd")
const Land:=preload("res://landscape/valley_data.gd")
const SITES:=[Vector2(88.7,397.8),Vector2(-332.,163.),Vector2(339.,376.),Vector2(-216.,-386.),
	Vector2(423.,110.),Vector2(593.,387.),Vector2(605.,407.),Vector2(-101.,379.),Vector2(393.,-305.),Vector2(757.,501.),
	Vector2(-374.,74.),Vector2(-87.,-342.),Vector2(-504.,-181.),Vector2(233.,-168.)]

func _initialize()->void:
	call_deferred("run")

func planned(fast:bool,verify_outputs:bool) -> Array:
	var result:Array=[]
	for p:Vector2 in SITES:
		var g:=Grass.plan_cell(Grass.cell_of(p),true,fast)
		var key:=Ground.key_at(p)
		var a:=Ground.plan(key,Grass,true,true,fast)
		var d:=Ground.dense_plan(key,Grass,true,a,fast)
		if verify_outputs: result.append([g,a,d])
	return result

func run()->void:
	if not Land.init_grid():
		quit(1)
		return
	var before:=planned(false,true)
	var after:=planned(true,true)
	var same:=true
	var count:=0
	var max_y:=0.
	var max_tangent:=0.
	for i in range(SITES.size()):
		same=same and before[i][0]==after[i][0] and before[i][1]==after[i][1]
		var dense_left:Array=before[i][2]
		var dense_right:Array=after[i][2]
		same=same and dense_left.size()==dense_right.size()
		for j in range(mini(dense_left.size(),dense_right.size())):
			var a:Transform3D=dense_left[j]
			var b:Transform3D=dense_right[j]
			max_y=maxf(max_y,absf(a.origin.y-b.origin.y))
			max_tangent=maxf(max_tangent,a.basis.y.distance_to(b.basis.y))
			same=same and a.origin==b.origin and a.basis.is_equal_approx(b.basis)
			count+=1
	print("GRASS_CPU_MATCH ",same," tiles=",SITES.size()," dense=",count," y_err=",max_y," normal_err=",max_tangent)
	var baseline: Array[float]=[]
	var fast: Array[float]=[]
	for repeat in range(7):
		for step in range(2):
			var use_fast:bool=(repeat+step)%2==1
			var start:=Time.get_ticks_usec()
			planned(use_fast,false)
			var ms:=float(Time.get_ticks_usec()-start)/1000.
			if use_fast: fast.append(ms)
			else: baseline.append(ms)
	baseline.sort()
	fast.sort()
	print("GRASS_CPU_COMPARE baseline_ms=",baseline," fast_ms=",fast,
		" medians_ms=",Vector2(baseline[3],fast[3])," saved_percent=",100.*(1.-fast[3]/baseline[3]))
	quit(0 if same else 1)
