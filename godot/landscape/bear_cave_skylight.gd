extends RefCounted
## A single star-shaped but nonconvex karst opening, shared by the roof,
## restored mountain, rock throat and native traversal.
const CENTER:=Vector2(13.45,-48.95)
const EDGE:= [
	Vector2(11.98,-49.59),Vector2(12.32,-49.87),Vector2(12.48,-49.77),
	Vector2(12.81,-50.21),Vector2(13.29,-50.31),Vector2(13.48,-50.05),
	Vector2(13.89,-50.20),Vector2(14.20,-50.06),Vector2(14.22,-49.78),
	Vector2(14.65,-49.69),Vector2(14.78,-49.43),Vector2(14.62,-49.16),
	Vector2(14.73,-48.75),Vector2(14.53,-48.40),Vector2(14.23,-48.47),
	Vector2(13.96,-47.98),Vector2(13.61,-47.68),Vector2(13.26,-47.78),
	Vector2(13.13,-48.04),Vector2(12.66,-48.04),Vector2(12.35,-48.20),
	Vector2(12.30,-48.53),Vector2(12.49,-48.73),Vector2(12.14,-49.02),
]
static var _outline:=PackedVector2Array(EDGE)

static func contains(p:Vector2,inset:float=0.) -> bool:
	if not Geometry2D.is_point_in_polygon(p,_outline): return false
	if inset<=0.: return true
	for i in EDGE.size():
		var a:Vector2=EDGE[i]
		var b:Vector2=EDGE[(i+1)%EDGE.size()]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))<inset: return false
	return true

static func may_cut(a:Vector3,b:Vector3,c:Vector3) -> bool:
	return minf(a.x,minf(b.x,c.x))<14.80 and maxf(a.x,maxf(b.x,c.x))>11.97 and minf(a.z,minf(b.z,c.z))<-47.67 and maxf(a.z,maxf(b.z,c.z))>-50.33

static func signed(p:Vector3,o:Vector2,d:Vector2) -> float:
	return d.cross(Vector2(p.x,p.z)-o)

## Star-shaped sectors tile the true nonconvex aperture. Subtract each
## sector by exact half-planes, preserving source winding and attributes.
static func outside(a:Vector3,b:Vector3,c:Vector3) -> PackedVector3Array:
	var remaining: Array[PackedVector3Array]=[PackedVector3Array([a,b,c])]
	for i in EDGE.size():
		var left:Vector2=EDGE[i]
		var right:Vector2=EDGE[(i+1)%EDGE.size()]
		var cleared:Array[PackedVector3Array]=[]
		for piece in remaining:
			var bounds:=Rect2(Vector2(piece[0].x,piece[0].z),Vector2.ZERO)
			for p in piece: bounds=bounds.expand(Vector2(p.x,p.z))
			var sector:=Rect2(CENTER,Vector2.ZERO).expand(left).expand(right)
			if not bounds.intersects(sector,true):
				cleared.append(piece)
			else:
				subtract_sector(piece,[CENTER,left,right],cleared)
		remaining=cleared
		if remaining.is_empty(): break
	var result:=PackedVector3Array()
	for p in remaining:
		for i in range(1,p.size()-1):
			if (p[i]-p[0]).cross(p[i+1]-p[0]).length_squared()>1e-10:
				result.append(p[0])
				result.append(p[i])
				result.append(p[i+1])
	return result

static func subtract_sector(source:PackedVector3Array,edges:Array,keep:Array[PackedVector3Array]) -> void:
	var remainder:=source
	for i in 3:
		if remainder.size()<3: break
		var point:Vector2=edges[i]
		var direction:Vector2=edges[(i+1)%3]-point
		var positive:=PackedVector3Array()
		var negative:=PackedVector3Array()
		var last:Vector3=remainder[-1]
		var prev:=signed(last,point,direction)
		for next in remainder:
			var now:=signed(next,point,direction)
			if (prev>=0.)!=(now>=0.):
				var crossing:=last.lerp(next,prev/(prev-now))
				positive.append(crossing)
				negative.append(crossing)
			if now>=0.: positive.append(next)
			else: negative.append(next)
			last=next
			prev=now
		if negative.size()>=3: keep.append(negative)
		remainder=positive
