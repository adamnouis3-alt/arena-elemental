extends RefCounted
## Real three-dimensional conifer boughs, tapering wood, and separate needle geometry/LOD.
const Assets := preload("res://landscape/ecology_assets.gd")

static func conifer(seed_value: int, shape: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var bark := Assets.mesh_surface()
	var crown := Assets.mesh_surface()
	var simplified := Assets.mesh_surface()
	var tree_shadow := Assets.mesh_surface()
	var classic := OS.get_cmdline_user_args().has("--bosque-perf-base")
	var tall := [13.7,16.9,12.6][shape] as float
	var max_spread := [3.7,2.95,4.35][shape] as float
	var drift := [Vector2(.6,-.25),Vector2(-.43,.30),Vector2(1.0,.62)][shape] as Vector2
	var axis: Array[Vector3] = []
	var widths: Array[float] = []
	for i in range(10):
		var t:=float(i)/9.
		axis.append(spine(t,tall,drift))
		widths.append(lerpf(.61 if shape!=1 else .49,.028,pow(t,.53)))
	axis[0].y=-.24
	Assets.tube(bark,axis,widths,rng,12)
	var coarse_bark:=Assets.mesh_surface()
	Assets.tube(coarse_bark,[axis[0],axis[2],axis[4],axis[7],axis[9]],
		[widths[0],widths[2],widths[4],widths[7],widths[9]],rng,7)
	var dark := Color("#273821")
	var lit := Color("#62794b")
	for j in range(10):
		var level := lerpf(.30,.965,float(j)/9.)
		var t := (level-.30)/.665
		var boughs := 6 if j<6 else 4
		for i in range(boughs):
			var angle := TAU*float(i)/boughs+float(j)*2.39996+rng.randf_range(-.24,.24)
			var direction := Vector3(cos(angle),0.,sin(angle))
			var side := direction.cross(Vector3.UP)
			var root := spine(level+rng.randf_range(-.037,.040),tall,drift)
			var reach := max_spread*lerpf(1.0,.16,pow(t,1.2))*rng.randf_range(.60,1.16)
			var sag := rng.randf_range(-.63,.19)*(1.-t)
			var bend := root+reach*.49*direction+Vector3.UP*sag
			var tip := root+reach*direction+Vector3.UP*(sag+rng.randf_range(.18,.56))
			Assets.tube(bark,[root,bend,tip],[.13*(1.-t*.67),.055*(1.-t*.50),.013],rng,7)
			var breadth := clampf(reach*.57,.18,1.58)
			var hue:=dark.lerp(lit,rng.randf_range(.27,.56)+t*.19)
			# Cada abanico se abre desde una ramilla. No hay conos ni masas sólidas de hojas.
			for k in range(5):
				var side_sign := -1. if k%2==0 else 1.
				var p := bend.lerp(tip,.13+float(k)*.19)+side*side_sign*breadth*.10
				var heading := (direction+side*side_sign*rng.randf_range(.33,.86)).normalized()
				var shoot_length := reach*rng.randf_range(.32,.54)
				var lift := rng.randf_range(-.28,.45)*sqrt(reach)
				var end := p+heading*shoot_length+Vector3.UP*lift
				var knee := p.lerp(end,.53)+Vector3.UP*(.05+breadth*.045)
				Assets.tube(bark,[p,knee,end],[.016,.009,.0026],rng,5)
				var outer := heading.cross(Vector3.UP)
				for m in range(20):
					var frac := (float(m)+rng.randf())/20.
					var shoot := p.lerp(knee,frac).lerp(knee.lerp(end,frac),frac)
					var s := -1. if m%2==0 else 1.
					var aim := (heading*rng.randf_range(.26,.64)+outer*s*rng.randf_range(.35,.91)
						+Vector3.UP*rng.randf_range(-.17,.69)).normalized()
					var len := clampf(.16+breadth*.35,.20,.63)*rng.randf_range(.73,1.27) * (1.-.34*pow(frac,1.9))
					var c := hue.lerp(lit,rng.randf_range(0.,.26))
					var fine_width := rng.randf_range(.017,.041)
					needle(crown,shoot,aim,len,fine_width,c)
					if m%4==0:
						var wide := rng.randf_range(.037,.082)
						if classic or m%8==0:
							needle(simplified,shoot,aim,len*(1.46 if classic else 1.57),wide*(1. if classic else 1.43),c)
					if not classic and m%10==0:
						needle(tree_shadow,shoot,aim,len*1.62,fine_width*2.7,c)

	var result := {"wood":bark.commit(),"far_wood":coarse_bark.commit(),"crown":Assets.finish(crown),
		"far_crown":Assets.finish(simplified),"height":tall,"width":max_spread}
	if not classic:
		result["shadow"]=Assets.finish(tree_shadow)
	return result

static func spine(t: float, tall: float, drift: Vector2) -> Vector3:
	return Vector3(drift.x*t*t+.12*sin(t*8.),tall*t,drift.y*t*t+.11*sin(t*12.))

# Tres caras de sección plegada y una punta fina. El reverso sigue visible.
static func needle(st: SurfaceTool, start: Vector3, direction: Vector3, length_m: float, width: float, tint: Color) -> void:
	var side := direction.cross(Vector3.UP).normalized()*width
	var raised := side.normalized().cross(direction).normalized()
	var belly := start+direction*length_m*.49
	var tine := start+direction*length_m+raised*length_m*.12
	var left := belly+side
	var right := belly-side
	var ridge := belly+raised*width*.36
	for tri in [[start,left,ridge],[left,tine,ridge],[ridge,tine,right],[start,ridge,right]]:
		for v: Vector3 in tri:
			st.set_color(tint.lightened(.18) if v==ridge or v==tine else tint.darkened(.07))
			st.add_vertex(v)
