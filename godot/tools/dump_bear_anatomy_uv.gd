extends SceneTree
## Prints the local bear skin UV triangles for paint_fauna_surfaces.py.
func _initialize() -> void:
	var o:Node=(load("res://assets/oso_nuevo/oso.glb") as PackedScene).instantiate()
	var a:Array=o.find_child("bear",true,false).mesh.surface_get_arrays(0)
	var xyz:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var ind:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	for i in range(0,ind.size(),3):
		var row:=PackedStringArray()
		for j in 3:
			var p:=xyz[ind[i+j]]
			var t:=uv[ind[i+j]]
			var nose:=smoothstep(.939,.978,p.z)*smoothstep(.632,.673,p.y)*(1.-smoothstep(.752,.783,p.y))
			var pads:=1.-smoothstep(.011,.037,p.y)
			if nose>0. or pads>0.:
				row.append("%s,%s,%s,%s"%[t.x,t.y,nose,pads])
			else:
				row.append("%s,%s,0,0"%[t.x,t.y])
		print("TRI "+";".join(row))
	o.free()
	quit()
