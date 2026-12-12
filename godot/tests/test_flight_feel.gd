## Sensación de vuelo del wyvern y del Dragón Negro (petición del usuario: "dan saltos al subir y bajar"). Vuelo real
## (mobs.gd update_boss + flyer_roam.gd) dibujado con su rig real cada fotograma a 60 Hz, con la capa de vuelo
## (flight_layer.gd) aplicada a mano (llamada a mano: la prueba corre sin fotogramas). Comprueba los límites de flight_pose.gd:
##  - ritmo del aleteo entre 0,8× y 1,25×; nada de clips que se reinician ni de vaivén aleteo/planeo;
##  - alabeo y cabeceo continuos (sin saltos de un fotograma), rumbo con giro limitado;
##  - sin saltos verticales de la cadera (despegue, aterrizaje, ataques en el aire, baches del terreno);
##  - sin saltos de pose de los huesos (puntas de ala, cola, cabeza) al subir y bajar;
##  - picados y pasadas alineados con la trayectoria; montado, lo mismo.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Roam := preload("res://scripts/sim/flyer_roam.gd")
const Visual := preload("res://scripts/game/creature_visual.gd")
const FP := preload("res://scripts/game/flight_pose.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const WR := preload("res://scripts/sim/wyvern_ride.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const DT := 1.0 / 60.0

const SPEED_MAX := 1.25
const ROLL_STEP := 0.035 # rad por fotograma (2°)
const PITCH_STEP := 0.035
const YAW_STEP := 0.1 # rad por fotograma del cuerpo dibujado
const HEAD_STEP := 0.05 # rad por fotograma del rumbo de la simulación (en el aire)
const HIP_POP := 0.07 # m de segunda diferencia de la altura de la cadera (≈ 250 m/s²)
const CLIP_GAP := 0.3 # s mínimos entre cambios de clip de vuelo
const BONE_POP := 0.12 # unidades del esqueleto que salta una punta de ala, la cola o la cabeza en un fotograma

var _bones := {}


func run(h) -> void:
	_boss(h, "wyvern")
	_boss(h, "dragon_negro")
	_ride(h)
	h.finished = true


func _spot(x0: float, z0: float) -> Vector2:
	for i in 300:
		var a := i * 0.9
		var r := float(i) * 3.0
		var x := x0 + sin(a) * r
		var z := z0 + cos(a) * r
		if Terrain.ground(x, z) > 2.0 and Terrain.slope_at(x, z) < 0.2:
			return Vector2(x, z)
	return Vector2(x0, z0)


func _visual(h, kind: String) -> Array:
	var v := Visual.new()
	h.tree.root.add_child(v)
	v.setup(kind)
	var s: Dictionary = v.get_meta("dragon_glb")
	var sk := (s.model as Node3D).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_bones = {}
	return [v, s, sk]


func _grab_bones(sk: Skeleton3D) -> void:
	for n in ["wing_l_hand", "wing_r_hand", "tail_09", "head"]:
		var b := sk.find_bone(n)
		if b >= 0:
			_bones[n] = sk.get_bone_global_pose(b).origin


## Medidas acumuladas de un tramo de vuelo.
func _new_stats() -> Dictionary:
	return {"spd": 0.0, "roll": 0.0, "pitch": 0.0, "yaw": 0.0, "hip": 0.0, "hip_at": "", "bone": 0.0, "bone_at": "",
		"gap": 1e9, "gap_at": "", "air": 0.0, "glide": 0.0, "changes": 0, "prev": {}, "last_change": -1e9, "t": 0.0}


func _sample(st: Dictionary, v: Node3D, s: Dictionary, sk: Skeleton3D) -> void:
	var m: Node3D = s.model
	var ap: AnimationPlayer = s.ap
	var hips := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hips")).origin).y
	var yaw := v.rotation.y + m.rotation.y
	var cur := String(s.cur)
	var p: Dictionary = st.prev
	st.t = float(st.t) + DT
	if s.airborne:
		st.air = float(st.air) + DT
		if cur == "glide":
			st.glide = float(st.glide) + DT
		if cur in ["fly", "glide", "takeoff"]:
			st.spd = maxf(float(st.spd), absf(ap.speed_scale))
	if not p.is_empty():
		st.roll = maxf(float(st.roll), absf(m.rotation.z - float(p.roll)))
		st.pitch = maxf(float(st.pitch), absf(m.rotation.x - float(p.pitch)))
		st.yaw = maxf(float(st.yaw), absf(wrapf(yaw - float(p.yaw), -PI, PI)))
		# la cadera: sin saltos verticales (el impulso horneado del despegue es movimiento del clip, no salto)
		if p.has("hips0") and cur != "takeoff" and String(p.cur) != "takeoff":
			var d2 := absf(hips - 2.0 * float(p.hips) + float(p.hips0))
			if OS.get_environment("FEEL_DBG") != "" and d2 > 0.03:
				print("    pop %.2f s d2 %.3f hips %.3f cur %s<-%s mody %.3f h %.2f hv %.3f hc %.3f phase %.2f" % [st.t, d2, hips, cur, p.cur, m.position.y, float(s.get("h_now", 0)), float(s.get("hv", 0)), float(s.get("hc", 0)), ap.current_animation_position])
			if d2 > float(st.hip):
				st.hip = d2
				st.hip_at = "%.2f s %s<-%s" % [st.t, cur, p.cur]
		for n in _bones:
			if (p.bones as Dictionary).has(n) and cur != "takeoff" and not (n.begins_with("tail") and cur == "tail_swipe"): # el latigazo del coletazo es el golpe
				var bd: float = (_bones[n] as Vector3).distance_to(p.bones[n])
				if bd > float(st.bone):
					st.bone = bd
					st.bone_at = "%s %.2f s %s<-%s" % [n, st.t, cur, p.cur]
		if cur != String(p.cur):
			st.changes = int(st.changes) + 1
			var flight: bool = cur in ["fly", "glide"] and String(p.cur) in ["fly", "glide"]
			if flight:
				var gap := float(st.t) - float(st.last_change)
				if gap < float(st.gap):
					st.gap = gap
					st.gap_at = "%.2f s %s<-%s" % [st.t, cur, p.cur]
			st.last_change = st.t
	st.prev = {"roll": m.rotation.z, "pitch": m.rotation.x, "yaw": yaw, "hips": hips, "cur": cur, "bones": _bones.duplicate()}
	if not p.is_empty():
		st.prev.hips0 = p.hips


func _draw(v: Node3D, o: Dictionary, sk: Skeleton3D, t: float) -> void:
	v.position = o.pos
	v.rotation.y = o.rot_y
	v.scale = Vector3.ONE * float(o.vscale)
	v.anim(o, o.mv, t, DT)
	_layer(v, sk)


## La prueba corre sin fotogramas: la capa de vuelo (flight_layer.gd) se aplica a mano y se lee la pose resultante.
func _layer(v: Node3D, sk: Skeleton3D) -> void:
	(v.get_meta("dragon_glb").layer as Object).call("_process_modification_with_delta", DT)
	_grab_bones(sk)


func _check(h, name: String, st: Dictionary) -> void:
	print("  %s: ritmo≤%.2f alabeo %.3f cabeceo %.3f rumbo %.3f cadera %.3f m (%s) hueso %.3f (%s) aire %.1f s planeo %.1f s clips %d hueco %.2f s (%s)" % [
		name, st.spd, st.roll, st.pitch, st.yaw, st.hip, st.hip_at, st.bone, st.bone_at, st.air, st.glide, st.changes, st.gap, st.gap_at])
	h.ok(float(st.spd) <= SPEED_MAX + 1e-6, "%s: aleteo pesado (máx %.2f×)" % [name, st.spd])
	h.ok(float(st.roll) <= ROLL_STEP, "%s: alabeo continuo (%.3f rad/fotograma)" % [name, st.roll])
	h.ok(float(st.pitch) <= PITCH_STEP, "%s: cabeceo continuo (%.3f rad/fotograma)" % [name, st.pitch])
	h.ok(float(st.yaw) <= YAW_STEP, "%s: el cuerpo no gira de golpe (%.3f rad/fotograma)" % [name, st.yaw])
	h.ok(float(st.hip) <= HIP_POP, "%s: sin saltos verticales (%.3f m, %s)" % [name, st.hip, st.hip_at])
	h.ok(float(st.bone) <= BONE_POP, "%s: sin saltos de pose (%.3f, %s)" % [name, st.bone, st.bone_at])
	h.ok(float(st.gap) >= CLIP_GAP, "%s: sin vaivén aleteo/planeo (%.2f s, %s)" % [name, st.gap, st.gap_at])


## Jefe alado: despega, patrulla (giros y crestas), caza al jugador (picados, pasadas, aliento) y vuelve a posarse.
func _boss(h, kind: String) -> void:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.mob_pace = 1.0
	w.day_t = 0.3
	w.playing = true
	w.P.adm.god = true
	var sp := _spot(150.0, -120.0)
	var o: Dictionary = Mobs.mk_mob(w, kind, sp.x, sp.y)
	o.home = {"x": sp.x, "z": sp.y}
	w.P.pos = Vector3(sp.x + 600.0, 0.0, sp.y + 600.0)
	w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
	o.rm = {"st": "home", "t": 0.0, "wp": Vector2(sp.x, sp.y), "h": 0.0, "rest": 0.0}
	Roam._next(w, o, o.rm) # sale ya de patrulla
	var vv := _visual(h, kind)
	var v: Node3D = vv[0]
	var s: Dictionary = vv[1]
	var sk: Skeleton3D = vv[2]
	var st := _new_stats()
	var head_step := 0.0
	var fh_step := 0.0
	var dive_off := 0.0
	var ph := INF
	var pfs := INF
	var hunted := false
	var states := {}
	for i in 60 * 70:
		var t := i * DT
		if i == 60 * 30 and not hunted: # el jugador aparece bajo su ruta: caza
			hunted = true
			w.P.pos = o.pos + Vector3(sin(float(o.rot_y)), 0.0, cos(float(o.rot_y))) * 40.0
			w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
		if i == 60 * 52: # se va: vuelve a la guarida y se posa
			w.P.pos = Vector3(o.pos.x + 700.0, 0.0, o.pos.z + 700.0)
			w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
			o.rm.st = "home"
			o.home = {"x": o.pos.x + 90.0, "z": o.pos.z}
		w.T += DT
		Mobs.update_boss(w, o, DT, w.T)
		states[String(o.st)] = true
		if OS.get_environment("FEEL_T") != "" and absf(t - float(OS.get_environment("FEEL_T"))) < 0.2 and kind == OS.get_environment("FEEL_K"):
			print("    sim %.2f st %s y %.3f wy %.3f g %.3f fh %.2f vy %.2f v %.1f clip %s" % [t, o.st, o.y, float(o.get("wy", 0)), Terrain.ground(o.pos.x, o.pos.z), float(o.fh), float(o.get("fh_v", 0)), Vector2(o.vx, o.vz).length(), s.cur])
		_draw(v, o, sk, w.T)
		_sample(st, v, s, sk)
		var spd := Vector2(float(o.vx), float(o.vz)).length()
		if float(o.y) > 2.0 and spd > 3.0:
			var hd := atan2(float(o.vx), float(o.vz))
			if ph != INF:
				head_step = maxf(head_step, absf(wrapf(hd - ph, -PI, PI)))
			ph = hd
			if String(o.st) in ["dive", "swoop", "strafe"] and spd > 8.0:
				dive_off = maxf(dive_off, absf(wrapf(float(o.rot_y) - hd, -PI, PI)))
		else:
			ph = INF
		var fs := float(o.get("fh_s", 0.0))
		if pfs != INF and not String(o.st) in Roam.FAST_ST and float(o.get("fh", 0.0)) > 0.0:
			fh_step = maxf(fh_step, absf(fs - pfs))
		pfs = fs
	print("  %s estados: %s, rumbo sim %.3f rad/fotograma, objetivo de altura %.3f m/fotograma, cuerpo vs trayectoria en ataque %.2f rad" %
		[kind, states.keys(), head_step, fh_step, dive_off])
	_check(h, kind, st)
	h.ok(head_step <= HEAD_STEP, "%s: el rumbo gira limitado (%.3f rad/fotograma)" % [kind, head_step])
	h.ok(fh_step <= Roam.FH_RATE * DT + 1e-4, "%s: el objetivo de altura no salta (%.3f m/fotograma)" % [kind, fh_step])
	h.ok(dive_off < 0.6, "%s: picados y pasadas alineados con la trayectoria (%.2f rad)" % [kind, dive_off])
	h.ok(float(st.glide) > float(st.air) * 0.2, "%s: planea entre aletazos (%.1f de %.1f s)" % [kind, st.glide, st.air])
	h.ok(String(o.rm.get("st", "")) in ["home", "rest"] or float(o.y) < 0.5, "%s: vuelve a su guarida (%s, y %.1f)" % [kind, o.rm.get("st", ""), o.y])
	v.free()


## Montado: el jugador vuela el wyvern gris con giros, subidas y bajadas, y se posa.
func _ride(h) -> void:
	var w = World.new()
	w.spawning = false
	w.fauna = false
	w.playing = true
	w.P.adm.god = true
	var sp := _spot(-80.0, 60.0)
	var P = w.P
	var o: Dictionary = Mobs.mk_mob(w, WR.KIND, sp.x, sp.y, null, {"lvl": 1, "rar": 0})
	o.tame = true
	o.ridden = true
	P.mount = {"id": o.id, "kind": WR.KIND}
	P.pos = Vector3(sp.x, Terrain.ground(sp.x, sp.y) + 25.0, sp.y)
	P.on_ground = false
	var vv := _visual(h, WR.KIND)
	var v: Node3D = vv[0]
	var s: Dictionary = vv[1]
	var sk: Skeleton3D = vv[2]
	var st := _new_stats()
	var msc := float(Ref.mob(WR.KIND).get("mount_sc", 1.0)) * 1.3
	for i in 60 * 30:
		var t := i * DT
		w.input.fw = 1.0 if t < 24.0 else 0.0
		w.input.run = t > 4.0 and t < 22.0
		w.input.up = fmod(t, 10.0) < 2.0
		w.input.down = t > 22.0 or fmod(t, 10.0) > 8.0
		P.yaw = 0.6 * sin(t * 0.35) + 0.4 * sin(t * 0.9) # el ratón gira la cámara
		w.sim(DT)
		v.scale = Vector3.ONE * msc
		v.position = P.pos
		v.rotation.y = P.vis_rot
		var wob := {"wob": 0.0, "pose": 0, "id": o.id, "tame": true, "hp": 1.0, "y": WR.height(w)}
		v.anim(wob, P.hs, w.T, DT)
		_layer(v, sk)
		_sample(st, v, s, sk)
	_check(h, "montado", st)
	h.ok(P.on_ground, "montado: se posa al bajar")
	v.free()
