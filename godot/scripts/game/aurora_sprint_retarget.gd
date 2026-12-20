extends RefCounted

## Studio samples carry the scale of their preview mannequin. Use their
## motion, not their bone lengths. The shipped idle provides the target
## dimensions. Preserve the verified planted toe trajectories in game.
static func fit(sk:Skeleton3D,raw:Array[Transform3D],ref:Array[Transform3D],captured:Dictionary,to_skin:Transform3D)->Array[Transform3D]:
	var p:=PackedVector3Array()
	var q:Array[Basis]=[]
	for i in sk.get_bone_count():
		p.append(raw[i].origin)
		q.append(raw[i].basis)
	var h:=sk.find_bone("Hips")
	var up:=to_skin.basis*Vector3.UP
	p[h]+=up*.134
	var fit_legs:Dictionary={}
	for suffix:String in [".L",".R"]:
		var th:=sk.find_bone("Thigh"+suffix)
		var kn:=sk.find_bone("Shin"+suffix)
		var ft:=sk.find_bone("Foot"+suffix)
		var to:=sk.find_bone("Toe"+suffix)
		var km:=sk.find_bone("KneeMid"+suffix)
		var hip:=p[h]+q[h]*ref[h].basis.inverse()*(ref[th].origin-ref[h].origin)
		var upper:=ref[kn].origin.distance_to(ref[th].origin)
		var lower:=ref[ft].origin.distance_to(ref[kn].origin)
		var toe:=p[to]
		var ankle:=toe+(p[ft]-toe).normalized()*ref[ft].origin.distance_to(ref[to].origin)
		var ray:=ankle-hip
		var axis:=ray.normalized()
		var reach:=clampf(ray.length(),absf(upper-lower)+.001,upper+lower-.001)
		var along:=(upper*upper-lower*lower+reach*reach)/(2.*reach)
		var bend:=p[kn]-p[th]
		bend=(bend-axis*bend.dot(axis)).normalized()
		var knee:=hip+axis*along+bend*sqrt(maxf(0.,upper*upper-along*along))
		var thigh_turn:=Basis(Quaternion((p[kn]-p[th]).normalized(),(knee-hip).normalized()))
		var shin_turn:=Basis(Quaternion((p[ft]-p[kn]).normalized(),(ankle-knee).normalized()))
		fit_legs[th]=Transform3D(thigh_turn*q[th],hip)
		fit_legs[kn]=Transform3D(shin_turn*q[kn],knee)
		fit_legs[ft]=Transform3D(q[ft],ankle)
		fit_legs[to]=Transform3D(q[to],toe)
		if km>=0:
			fit_legs[km]=Transform3D(thigh_turn*q[km],knee+thigh_turn*(p[km]-p[kn]))
	var out:Array[Transform3D]=[]
	var seated_names:=["Spine","Chest","Clavicle.L","Clavicle.R","UpperArm.L","UpperArm.R","Neck","Head"]
	for i in sk.get_bone_count():
		var parent:=sk.get_bone_parent(i)
		var name:=String(sk.get_bone_name(i))
		var parent_pose:=out[parent] if parent>=0 else Transform3D.IDENTITY
		if fit_legs.has(i):
			out.append(fit_legs[i])
			continue
		if not captured.has(name):
			out.append(parent_pose*sk.get_bone_rest(i))
			continue
		if i==h or parent<0 or name=="Root":
			out.append(Transform3D(q[i],p[i]))
			continue
		var ref_local:=ref[parent].affine_inverse()*ref[i]
		var this_rot:=q[i]
		var this_pos:=parent_pose.origin
		if name in seated_names:
			this_pos=parent_pose*ref_local.origin
			if name=="Neck":
				var rest_on_chest:=(parent_pose.basis*ref_local.basis).orthonormalized()
				this_rot=this_rot.slerp(rest_on_chest,.62).orthonormalized()
			elif name=="Head":
				# Keep her gaze out of the collar while retaining the
				# small directional change in the authored run.
				this_rot=this_rot.slerp(ref[i].basis.orthonormalized(),.60).orthonormalized()
		else:
			var intended:=p[i]-p[parent]
			this_pos+=intended.normalized()*ref_local.origin.length()
		out.append(Transform3D(this_rot,this_pos))
	return out
