extends RefCounted
## Planta de la cueva primordial compartida por talla, suelo y colisión.
## X se mide lateralmente desde la boca; S (profundidad) crece hacia el interior.
const SITE:=Vector2(387.,-280.)
const DEPTH:=56.6
const COVER_DEPTH:=63.5
const BOSS_LOCAL:=Vector2(10.,-46.)
const GATE_LOCAL:=Vector2(9.35,-30.)
const SAFE_EXIT_LOCAL:=Vector2(9.0,-28.35)
const ARENA_CENTER_LOCAL:=Vector2(10.,-43.9)
const ARENA_BOUNDS:=Rect2(Vector2(387.5,-334.),Vector2(19.,23.))
const ARENA_WIDTH:=6.7
const WALK: Array[Vector2]=[
	Vector2(.02,.85),Vector2(.23,-3.3),Vector2(.89,-6.0),Vector2(1.86,-10.0),
	Vector2(2.85,-13.1),Vector2(5.15,-18.0),Vector2(7.44,-23.0),Vector2(9.05,-28.0),
	Vector2(9.35,-30.0),Vector2(9.75,-35.0),Vector2(10.47,-42.0),BOSS_LOCAL,
]
# Profundidad, deriva, semiancho, altura, anchura de la falda inicial, altura exterior inicial.
const SECTIONS: Array=[
	[0.,0.,2.85,3.54,8.4,6.45],
	[1.1,.13,2.77,3.22,8.75,6.64],
	[3.5,.30,2.25,2.95,9.3,6.94],
	[5.6,.89,2.54,3.10,9.1,7.20],
	[8.3,1.62,3.27,3.83,8.6,6.80],
	[10.8,1.83,3.49,3.91,7.8,5.75],
	[13.,2.85,3.73,4.20,7.1,5.25],
	[17.,4.7,4.43,4.93,6.8,4.90],
	[21.,6.5,4.65,4.54,6.4,4.50],
	[24.,8.05,3.90,4.19,6.1,4.10],
	[27.,9.0,3.25,4.22,5.8,3.94],
	[30.,9.35,3.48,4.40,6.3,4.20],
	[34.,9.65,5.78,5.38,7.4,5.60],
	[38.,10.15,8.15,7.26,9.7,7.20],
	[43.,10.58,8.71,7.67,10.4,7.70],
	[49.,9.71,7.97,7.24,9.6,7.20],
	[52.,9.25,6.7,6.24,8.5,6.24],
	[55.,9.38,2.52,3.27,6.4,3.94],
	[56.6,9.33,.16,.29,5.2,2.24],
	[59.,9.33,0.,0.,3.55,.65],
	[63.5,9.30,0.,0.,2.26,-.17],
]

static func section(s:float,attribute:int) -> float:
	for i in range(1,SECTIONS.size()):
		var b:Array=SECTIONS[i]
		if s>b[0]: continue
		var a:Array=SECTIONS[i-1]
		var f:=clampf(inverse_lerp(a[0],b[0],s),0.,1.)
		# La interpolación conserva exactamente las cotas del umbral y la sala.
		return lerpf(a[attribute],b[attribute],f)
	return SECTIONS[-1][attribute]

static func cut_width(s:float) -> float:
	# The native grid is irregular and wide on the eastern ridge. Extra
	# undisturbed interpolation support prevents triangles rising into the chamber.
	return maxf(6.8,section(s,2)+3.6+6.6*smoothstep(8.,23.,s))

static func cover_width(s:float) -> float:
	var lip:=section(s,4)+lerpf(6.3,1.8,smoothstep(0.,19.,s))
	var buried:=cut_width(s)+7.80
	return lerpf(lip,buried,smoothstep(7.,15.,s))

static func raw_floor(mouth:float,x:float,s:float) -> float:
	var center:=section(s,1)
	var cross:=x-center
	# Arena ligeramente inclinada, pero sin graderíos ni plataformas construidas.
	var slope:=minf(s,28.)*.135+maxf(0.,s-28.)*.047
	var roll:=lerpf(.073,.021,smoothstep(25.,34.,s))
	return mouth+slope+x*roll+.24*sin(s*.30+x*.20)+.073*cross*cos(s*.21)*smoothstep(8.,22.,s)*(1.-smoothstep(27.,34.,s))
