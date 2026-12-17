extends RefCounted
## Arboledas añadidas al final de `GROVES` (valley_ecology.gd): faldas de las cordilleras y praderas del sur.
## Rejilla con sacudida y su propio generador, así no mueve ningún árbol anterior ni gasta `rnd` del mundo.
const SPACING:=84.

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--arboleda-base") and not OS.get_cmdline_user_args().has("--relieve-base")

static func groves(existing:Array) -> Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=772911
	var out:=[]
	var z:=-640.
	while z<=660.:
		var x:=-760.
		while x<=720.:
			var c:=Vector2(x,z)+Vector2(rng.randf_range(-.4,.4),rng.randf_range(-.4,.4))*SPACING
			x+=SPACING
			if absf(c.x)>770. or absf(c.y)>670.: continue
			if c.x>420. and c.y>330.: continue # costa de Levante
			var crowd:=false
			for g in existing:
				if (g[0] as Vector2).distance_to(c)<(g[1] as float)*.9: crowd=true;break
			if crowd: continue
			var edge:=minf(minf(c.x+800.,700.-c.y),maxf(800.-c.x,0.))
			# Más bosque cuanto más cerca de las cordilleras; las encinas bajan a lo llano.
			var density:=lerpf(.5,1.,1.-smoothstep(60.,360.,edge))*rng.randf_range(.65,1.)
			var r:=rng.randf_range(34.,58.)
			out.append([c,r,int(r*.42*density)+8,clampf(smoothstep(60.,420.,edge)*.55+rng.randf_range(0.,.15),.05,.6)])
		z+=SPACING
	return out
