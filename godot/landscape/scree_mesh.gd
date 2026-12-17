extends RefCounted
## Fracturas de planta poligonal, con estratos salientes y faldón enterrado.

const OUTLINE := [Vector2(-.50,-.22), Vector2(-.36,-.46), Vector2(.24,-.49),
	Vector2(.49,-.28), Vector2(.46,.20), Vector2(.26,.47), Vector2(-.30,.43), Vector2(-.50,.17)]
const SHELF_LEVELS := [0., .24, .49, .56, .81, 1.]
const SHELF_WIDTHS := [.91, 1., 1., .98, .86, .67]
const BLOCK_LEVELS := [0., .23, .76, 1.]
const BLOCK_WIDTHS := [.79, 1., .89, .64]
const CHIP_LEVELS := [0., .43, 1.]
const CHIP_WIDTHS := [.73, 1., .57]
const ROUND_LEVELS := [0., .27, .72, 1.]
const ROUND_WIDTHS := [.73, 1., .93, .49]
const PEBBLE_WIDTHS := [.77, 1., .58]

static func outline(rng: RandomNumberGenerator, point: Vector2, size: Vector3, angle: float,
		kind: int, rounded: bool) -> PackedVector2Array:
	var rim := PackedVector2Array()
	var taper := rng.randf_range(-.61,.61)
	var shear := rng.randf_range(-.23,.23)
	var skip := rng.randi_range(0,1)
	var sides:= (7 if kind==2 else 10) if rounded else OUTLINE.size()
	for i in range(sides):
		if not rounded and kind==2 and (i==skip or i==skip+4): continue
		var corner:=Vector2.from_angle(TAU*float(i)/sides-.5)*.5 if rounded else OUTLINE[i] as Vector2
		var jitter:=.035 if rounded else .115
		var cut:=corner+Vector2(rng.randf_range(-jitter,jitter),rng.randf_range(-jitter,jitter))
		cut.y = cut.y * (1. + cut.x*taper) + cut.x*shear
		rim.append(point + (cut * Vector2(size.x, size.z)).rotated(angle))
	return rim

static func write(surface: SurfaceTool, origin: Vector3, point: Vector2, rim: PackedVector2Array,
		height: float, kind: int, rounded: bool, ground: Callable, rng: RandomNumberGenerator) -> float:
	var levels: Array = [SHELF_LEVELS, BLOCK_LEVELS, CHIP_LEVELS][kind]
	var widths: Array = [SHELF_WIDTHS, BLOCK_WIDTHS, CHIP_WIDTHS][kind]
	if rounded:
		if kind!=2: levels=ROUND_LEVELS
		widths=PEBBLE_WIDTHS if kind==2 else ROUND_WIDTHS
	var strata := rng.randf_range(.13, .90)
	var fracture := Vector2.from_angle(rng.randf()*TAU)
	var lean := rng.randf_range(.015,.075) if rounded else rng.randf_range(.04,.17)
	var axis := (rim[(rim.size() >> 1)-1] - rim[0]).normalized()
	var across := Vector2(-axis.y, axis.x)
	var reach := maxf(1., rim[0].distance_to(rim[4])*.35)
	var strike := (_ground(ground,point+axis*reach)-_ground(ground,point-axis*reach))/(2.*reach)
	var dip := (_ground(ground,point+across*reach)-_ground(ground,point-across*reach))/(2.*reach)
	var tilt := axis*strike + across*dip
	var base := PackedVector3Array()
	var offsets := PackedFloat32Array()
	var corners := PackedByteArray()
	var span := 0.
	for edge in range(rim.size()):
		var a := rim[edge]
		var b := rim[(edge+1)%rim.size()]
		# Se comprueban los cantos, sus interiores y los radios del apoyo contra la rejilla real.
		var steps := maxi(1, ceili(a.distance_to(b)/.68))
		for j in range(steps):
			var p := a.lerp(b,float(j)/steps)
			span = maxf(span,p.distance_to(point))
			base.append(Vector3(p.x,_ground(ground,p),p.y))
			corners.append(1 if j==0 else 0)
			var inner := p.lerp(point,.52)
			offsets.append(_ground(ground,inner)-tilt.dot(inner-point))
			offsets.append(base[-1].y-tilt.dot(p-point))
	offsets.sort()
	var bed := offsets[offsets.size() >> 1] - height*.24
	var burial := PackedFloat32Array()
	for i in range(base.size()):
		var a := base[i]
		var b := base[(i+1)%base.size()]
		var mid := a.lerp(b,.5)
		var deficit := mid.y-_ground(ground,Vector2(mid.x,mid.z))
		burial.append(maxf(0.,deficit))
	var breaks := PackedFloat32Array()
	for p: Vector3 in base:
		var radial := Vector2(p.x,p.z)-point
		var edge := radial.dot(fracture)/maxf(.2,span)
		breaks.append(smoothstep(-.48,.47,edge+.15*sin(edge*9.+strata*5.)))
	var rings: Array[PackedVector3Array] = []
	for row in range(levels.size()):
		var t: float = levels[row]
		var ring := PackedVector3Array()
		for i in range(base.size()):
			var p := base[i]
			var radial := Vector2(p.x,p.z)-point
			if row==0:
				p.y -= maxf(burial[i],burial[posmod(i-1,base.size())])+maxf(.018,height*.085)
			else:
				if kind!=2 and corners[i]:
					var previous := base[posmod(i-1,base.size())]
					var next := base[(i+1)%base.size()]
					radial += Vector2(previous.x+next.x-2.*p.x,previous.z+next.z-2.*p.z)*(.25+.13*t)
				var drift := fracture*span*lean*t
				var h := bed + tilt.dot(radial)*(.64 if kind==0 else .83) + height*(t + t*radial.dot(fracture)*.19/maxf(.2,span))
				var fractured_edge := sin(radial.dot(fracture)*4.2/maxf(.2,span)+strata*4.)
				var ledge := (.029 if row%2==0 else -.035)*fractured_edge
				if kind!=2 and not rounded:
					var along := radial.dot(axis)/span
					var folds := sin(along*11.+strata*6.+t*2.) + .41*sin(along*24.-t*5.)
					h += height*.043*folds
					ledge += .023*folds
				if kind==0 and not rounded and row==2: ledge-=lerpf(.085,.17,strata)*breaks[i]
				if kind==0 and not rounded and row==3: ledge+=.024*breaks[i]
				var horizontal := point+radial*(float(widths[row])+ledge)+drift
				# Si la cresta del terreno atraviesa la masa, el canto queda enterrado.
				p=Vector3(horizontal.x,maxf(h,base[i].y-height*(.14 if row==1 else .06)),horizontal.y)
			ring.append(p-origin)
		rings.append(ring)
	var maximum_gap := -INF
	for i in range(base.size()):
		var a := rings[0][i]+origin
		var b := rings[0][(i+1)%base.size()]+origin
		for t: float in [0., .25, .5, .75]:
			var p := a.lerp(b,t)
			maximum_gap=maxf(maximum_gap,p.y-_ground(ground,Vector2(p.x,p.z)))
	if maximum_gap>0.:
		var footing := rings[0]
		for i in range(footing.size()): footing[i].y-=maximum_gap+.004
		rings[0]=footing
		maximum_gap=-.004
	var top := rings[-1]
	var crown := Vector3.ZERO
	for p: Vector3 in top: crown+=p
	crown/=float(top.size())
	crown+=Vector3(fracture.x*span*.13, height*(.08 if kind==0 else .16), fracture.y*span*.13)
	if kind!=2 and not rounded:
		# Un hombro irregular bisela el remate. La ranura del estrato conserva sus dos cantos.
		var shoulder := PackedVector3Array()
		for p: Vector3 in top:
			var along := Vector2(p.x-crown.x,p.z-crown.z).dot(axis)/span
			var q := p.lerp(crown,.26+.08*sin(along*8.+strata*7.))
			q.y += height*(.047+.022*cos(along*12.+strata*4.))
			shoulder.append(q)
		rings.append(shoulder)
	var normals: Array[PackedVector3Array] = []
	if kind!=2 or rounded:
		for row in range(rings.size()):
			var band := PackedVector3Array()
			for i in range(top.size()): band.append(_normal(rings,row,i,crown))
			normals.append(band)
	for row in range(1,rings.size()):
		var rim0 := rings[row-1]
		var rim1 := rings[row]
		var soft := 1. if rounded else (0. if kind==2 else (.25 if kind==0 and row==3 else .73))
		for i in range(rim0.size()):
			var j := (i+1)%rim0.size()
			var a := _tint(rim0[i],row-1,kind,strata,breaks[i],rings.size(),rounded)
			var b := _tint(rim0[j],row-1,kind,strata,breaks[j],rings.size(),rounded)
			var c := _tint(rim1[j],row,kind,strata,breaks[j],rings.size(),rounded)
			var d := _tint(rim1[i],row,kind,strata,breaks[i],rings.size(),rounded)
			if soft==0.:
				_face(surface,rim0[i],rim0[j],rim1[j],a,b,c)
				_face(surface,rim0[i],rim1[j],rim1[i],a,c,d)
				continue
			var n0 := normals[row-1][i]
			var n1 := normals[row-1][j]
			var n2 := normals[row][j]
			var n3 := normals[row][i]
			_face(surface,rim0[i],rim0[j],rim1[j],a,b,c,n0,n1,n2,soft)
			_face(surface,rim0[i],rim1[j],rim1[i],a,c,d,n0,n2,n3,soft)
	top=rings[-1]
	var cap := Color(.73,.21 if kind==2 else .065,strata,1. if rounded else .40)
	for i in range(top.size()):
		var j := (i+1)%top.size()
		if kind==2 and not rounded:
			_face(surface,top[i],top[j],crown,cap,cap,cap)
		else:
			var a := _tint(top[i],rings.size()-1,kind,strata,breaks[i],rings.size(),rounded)
			var b := _tint(top[j],rings.size()-1,kind,strata,breaks[j],rings.size(),rounded)
			_face(surface,top[i],top[j],crown,a,b,cap,normals[-1][i],normals[-1][j],Vector3.UP,1.)
	return maximum_gap

static func _tint(p: Vector3, row: int, kind: int, strata: float, seam: float, rows: int, rounded: bool) -> Color:
	var shade := .68+.056*sin(p.x*.72+p.z*.53+strata*9.)
	if kind==0 and row==2 and not rounded: shade-=lerpf(.08,.19,strata)*seam
	if row==rows-1: shade+=.045
	return Color(shade,[.61,.22,.11][mini(row,2)],strata,1. if rounded else .40)

static func _normal(rings: Array[PackedVector3Array], row: int, i: int, crown: Vector3) -> Vector3:
	var rim := rings[row]
	var tangent := rim[(i+1)%rim.size()]-rim[posmod(i-1,rim.size())]
	var below := rings[maxi(0,row-1)][i]
	var above := rings[row+1][i] if row+1<rings.size() else rim[i].lerp(crown,.6)
	return (above-below).normalized().cross(tangent.normalized()).normalized()

static func _ground(ground: Callable, p: Vector2) -> float:
	return float(ground.call(p,0))

static func _face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		tint_a: Color, tint_b: Color, tint_c: Color, na := Vector3.ZERO,
		nb := Vector3.ZERO, nc := Vector3.ZERO, soft := 0.) -> void:
	var normal := (c-a).cross(b-a).normalized()
	surface.set_normal(normal.lerp(na,soft).normalized())
	surface.set_color(tint_a)
	surface.add_vertex(a)
	surface.set_normal(normal.lerp(nb,soft).normalized())
	surface.set_color(tint_b)
	surface.add_vertex(b)
	surface.set_normal(normal.lerp(nc,soft).normalized())
	surface.set_color(tint_c)
	surface.add_vertex(c)
