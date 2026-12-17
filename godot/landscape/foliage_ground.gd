extends RefCounted

const LEAF_DARK := Color("#3d5029")
const LEAF_LIGHT := Color("#8a9653")
const GRASS_DARK := Color("#534d2c")
const GRASS_LIGHT := Color("#9aab56")

static func natural_finish() -> bool:
	return not OS.get_cmdline_user_args().has("--vegetacion-forma-base")


static func meadow_finish() -> bool:
	return not OS.get_cmdline_user_args().has("--hierba-pradera-base")


static func grass(dry: bool = false) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed=7606
	var meadow:=meadow_finish()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 10 if dry else 13
	for i in range(count):
		var a := TAU*float(i)/count+rng.randf_range(-.3,.3)
		var out := Vector3(cos(a),0.,sin(a))
		var foot := out*rng.randf_range(.016,.105)
		var tip := foot+out*rng.randf_range(.09,.29)+Vector3.UP*rng.randf_range(.17,.48)
		if dry: tip = Vector3(tip.x*1.3,tip.y*.77,tip.z*1.3)
		var knee := foot.lerp(tip,.48)+Vector3.UP*.035-out*.035
		var green := LEAF_LIGHT.lerp(GRASS_LIGHT,rng.randf_range(.1,.85))
		if dry or i%5==0: green=green.lerp(Color("#b5a776"),rng.randf_range(.65,.96))
		var width:=rng.randf_range(.008,.018) if dry else rng.randf_range(.011,.024)
		var across:=out.cross(Vector3.UP)
		if meadow:
			var reach:=tip-foot
			knee=foot+Vector3(reach.x*.34,reach.y*.63,reach.z*.34)
			var lean:=.018*sin(float(i)*2.4)
			tip+=across*lean-Vector3.UP*reach.y*(.06+.11*float(i%3))
			green=Color("#617049").lerp(green,.38)
			tapered_grass(st,foot,knee,tip,across.rotated(out,lean*13.),width*.70,green)
		else:
			folded(st,foot,knee,tip,across,width,GRASS_DARK,green,.004)
	st.generate_normals()
	return st.commit()


# Cuatro caras con una nervadura baja, una base oscura y una punta sin brillo extra.
static func tapered_grass(st:SurfaceTool,foot:Vector3,knee:Vector3,tip:Vector3,across:Vector3,width:float,leaf:Color) -> void:
	var left:=knee+across*width
	var right:=knee-across*width*.86
	var rib:=knee+Vector3.UP*width*.20
	var base:=Color("#485039").lerp(leaf,.25)
	var left_color:=leaf.darkened(.06)
	var tip_color:=leaf.lerp(Color("#81815e"),.17)
	var points:=[foot,left,rib,right,tip]
	var colors:=[base,left_color,leaf,leaf,tip_color]
	for i:int in [0,1,2, 0,2,3, 1,4,2, 2,4,3]:
		st.set_color(colors[i])
		st.add_vertex(points[i])


static func fern() -> Mesh:
	var rng := RandomNumberGenerator.new()
	var natural := natural_finish()
	rng.seed=71085
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(6):
		var angle := TAU*i/6.+rng.randf_range(-.34,.34)
		var along := Vector3(cos(angle),0.,sin(angle))
		var across := along.cross(Vector3.UP)
		var reach := rng.randf_range(.42,.68)
		var rise := rng.randf_range(.22,.40)
		if natural and i%3==1: reach*=1.14; rise*=.79
		var previous := Vector3.ZERO
		for j in range(11):
			var t := (j+1)*.09 if j<10 else 1.
			var stem := frond_point(along,reach,rise,t)
			var w := .009*(1.-t)+.002
			for p: Vector3 in [previous-across*w,stem+across*w,stem-across*w,previous-across*w,previous+across*w,stem+across*w]:
				st.set_color(Color("#697044").lerp(Color("#84934e"),t) if natural else LEAF_LIGHT)
				st.add_vertex(p)
			previous = stem
			if j<2 or j>9: continue
			var spread := sin(pow(t,.65)*PI)*reach*.31
			for side: float in [-1.,1.]:
				var end := stem+across*side*spread+along*spread*.68+Vector3.UP*spread*.09
				var tint := Color("#436735").lerp(Color("#93a95c"),rng.randf_range(.22,.81))
				if natural:
					# Pinnas arqueadas y asimétricas: anchas al centro y ligeras en la punta.
					end=stem+across*side*spread*(1.12-.12*sin(j*1.6+i)) + along*spread*.56
					end.y+=spread*(.12-.24*t-.08*side*sin(j))
					tint=Color("#415937").lerp(tint,.54+.20*sin(i*1.61+j*.45))
				var edge := (end-stem).normalized().cross(Vector3.UP)
				var elbow:=stem.lerp(end,.47)+Vector3.UP*(.012 if natural else .0)
				folded(st,stem,elbow,end,edge,spread*(.35 if natural else .28),tint.darkened(.22 if natural else .26),tint,.010 if natural else .014)
	st.generate_normals()
	return st.commit()


static func frond_point(along: Vector3, reach: float, rise: float, t: float) -> Vector3:
	return along*reach*t + Vector3.UP*rise*sin(t*2.26)


static func reeds() -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed=6502
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(7):
		var a := TAU*i/7.+rng.randf_range(-.4,.4)
		var out := Vector3(cos(a),0.,sin(a))
		var across := out.cross(Vector3.UP)
		var foot := out*rng.randf_range(.04,.16)
		var height := rng.randf_range(.62,1.08)
		var top := foot+out*.12+Vector3.UP*height
		for side in [out,across]:
			folded(st,foot,foot.lerp(top,.62),top,side,.012,GRASS_DARK,Color("#8b9150"),.009)
			folded(st,top-Vector3.UP*.12,top,top+Vector3.UP*.05,side,.026,Color("#554333"),Color("#806137"),.013)
		for j in range(2):
			var base := foot.lerp(top,j*.31)
			var side := across*(1. if j==0 else -1.)
			var tip := base+side*rng.randf_range(.20,.40)+Vector3.UP*height*rng.randf_range(.38,.60)
			folded(st,base,base.lerp(tip,.54)+Vector3.UP*.10,tip,out,.026,GRASS_DARK,LEAF_LIGHT,.01)
	st.generate_normals()
	return st.commit()


static func shrub() -> Mesh:
	var rng := RandomNumberGenerator.new()
	var natural := natural_finish()
	rng.seed=22389
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(14):
		var a := TAU*float(i)/14.+rng.randf_range(-.21,.21)
		var out := Vector3(cos(a),0.,sin(a))
		var foot := out*rng.randf_range(.015,.09)
		var tip := out*rng.randf_range(.25,.67)+Vector3.UP*rng.randf_range(.31,.77)
		if natural: tip=Vector3(tip.x*1.08,tip.y*.88,tip.z*1.08)
		var knee := foot.lerp(tip,.56)+Vector3.UP*.10-out*.058
		var wood := Color("#5c4834")
		folded(st,foot,knee,tip,out.cross(Vector3.UP),.012,wood,wood,.018)
		for j in range(5):
			var t := .19+float(j)*.17
			var stem := knee.lerp(tip,t)
			for side in [-1.,1.]:
				var axis := out.rotated(Vector3.UP,side*rng.randf_range(.59,1.34))
				var reach := rng.randf_range(.11,.22)*(1.-t*.41)
				var end := stem+axis*reach+Vector3.UP*rng.randf_range(-.016,.076)
				var tint := LEAF_DARK.lerp(LEAF_LIGHT,rng.randf_range(.12,.83))
				if natural:
					var light:=.54+.23*sin(i*1.41+j*.62+side*.4)
					tint=Color("#435639").lerp(Color("#80945e"),light)
					end.y-=.036*float(j>=2)
				folded(st,stem,stem.lerp(end,.52)+Vector3.UP*.012,end,axis.cross(Vector3.UP),reach*(.405 if natural else .30),tint.darkened(.18),tint,.007 if natural else .012)
	st.generate_normals()
	return st.commit()


# Una nervadura elevada da volumen a las hojas a corta distancia sin texturas recortadas.
static func folded(st: SurfaceTool, foot: Vector3, knee: Vector3, tip: Vector3, across: Vector3, width: float, base: Color, edge: Color, ridge: float) -> void:
	var left := knee+across*width
	var right := knee-across*width
	var center := knee+Vector3.UP*ridge
	for face in [[foot,left,center],[foot,center,right],[left,tip,center],[center,tip,right]]:
		for p: Vector3 in face:
			st.set_color(base if p==foot else edge)
			st.add_vertex(p)
