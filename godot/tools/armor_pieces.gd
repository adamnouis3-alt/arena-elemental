extends SceneTree
# Visor de la armadura del elfo: piezas por hueso dominante + pincel para cortarlas a mano.
# Ratón: arrastrar (fuera del panel) = girar · clic derecho/central = mover vista · rueda = zoom.
# Pincel (B o casilla): clic izquierdo pinta los triángulos bajo el cursor con la pieza elegida; Mayús = borra a Torso.
# Teclas: B pincel · [ ] radio del pincel · E / Mayús+E separar · Ctrl+Z deshacer · S guardar cortes · L cargar cortes.
# Los cortes se guardan en user://armadura_cortes.json (ruta absoluta en el panel tras guardar).
# Ejecutar: godot --path godot --script res://tools/armor_pieces.gd

const GLB := "res://assets/elf_hero/elfo.glb"
const NORMAL := "res://assets/elf_hero/elfo_armor_normal.png"
const SAVE := "user://armadura_cortes.json"
const PANEL_W := 330.0
const BASE_TARGETS := ["Torso", "HipPlate.L", "HipPlate.R"]
const UNDO_MAX := 40

var cam: Camera3D
var root3: Node3D
var pieces := {} # nombre -> {mi, cen, n (triángulos), dir}
var hid := {} # nombre -> true si la pieza está oculta
var yaw := 0.6
var pitch := 0.15
var dist := 5.2
var explode := 0.25
var drag := false
var pan := false
var tgt := Vector3(0, 0.15, 0)
var list: VBoxContainer
var piece_box: VBoxContainer
var target_box: OptionButton
var brush_box: CheckButton
var status: Label
var mat: Material
var vpos := PackedVector3Array() # vértices en el espacio del modelo
var vnr := PackedVector3Array()
var vuv := PackedVector2Array()
var tri := PackedInt32Array() # 3 índices por triángulo
var tri_cen := PackedVector3Array() # centro de cada triángulo
var tri_name := PackedStringArray() # pieza de cada triángulo (lo que se edita y se guarda)
var body_c := Vector3.ZERO
var brush := false
var painting := false
var painted_stroke := false
var radius := 40.0 # píxeles
var target := "HipPlate.L"
var undo_stack: Array = []


func _initialize() -> void:
	var win := root
	win.title = "Armadura del elfo - piezas"
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var pm := ProceduralSkyMaterial.new()
	pm.sky_top_color = Color(0.45, 0.5, 0.6)
	pm.sky_horizon_color = Color(0.75, 0.75, 0.78)
	pm.ground_bottom_color = Color(0.2, 0.2, 0.22)
	pm.ground_horizon_color = Color(0.6, 0.6, 0.62)
	sky.sky_material = pm
	e.sky = sky
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.13, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.ambient_light_energy = 1.0
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.6
	root.add_child(fill)
	root3 = Node3D.new()
	root.add_child(root3)
	cam = Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	root.window_input.connect(_input) # SceneTree no recibe _input solo
	root.gui_embed_subwindows = false
	_build()
	_ui()
	_cam()


func _build() -> void:
	var model: Node = (load(GLB) as PackedScene).instantiate()
	root.add_child(model)
	var mi := model.find_child("elf_armor", true, false) as MeshInstance3D
	var skel := mi.get_node(mi.skeleton) as Skeleton3D
	var ar := (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var bn: PackedInt32Array = ar[Mesh.ARRAY_BONES]
	var wt: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
	var per := bn.size() / v.size()
	mat = mi.get_active_material(0)
	if mat is BaseMaterial3D and ResourceLoader.exists(NORMAL):
		var m := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
		m.normal_enabled = true
		m.normal_texture = load(NORMAL)
		mat = m
	# paso al espacio de la raíz de la escena
	var xf := Transform3D.IDENTITY
	var nd: Node = mi
	while nd != null and nd != root:
		if nd is Node3D:
			xf = (nd as Node3D).transform * xf
		nd = nd.get_parent()
	vpos.resize(v.size())
	vnr.resize(v.size())
	for i in v.size():
		vpos[i] = xf * v[i]
		vnr[i] = (xf.basis * nr[i]).normalized()
	vuv = uv
	tri = idx
	# hueso dominante de cada vértice; las placas de cadera salen aparte (región de elf_hip_plates.gd)
	var dom := PackedStringArray()
	dom.resize(v.size())
	for i in v.size():
		var best := 0.0
		var bi := 0
		for k in per:
			if wt[i * per + k] > best:
				best = wt[i * per + k]
				bi = bn[i * per + k]
		var bname := skel.get_bone_name(bi)
		if bname == "Hips" and absf(v[i].x) >= 0.12 and v[i].y >= 0.78 and v[i].y <= 0.995 and v[i].z >= -0.12:
			bname = "HipPlate.L" if v[i].x > 0.0 else "HipPlate.R"
		if bname in ["ChestPlate", "Hips", "HipPlate.L", "HipPlate.R"]:
			bname = "Torso" # peto, cadera y placas laterales, una sola pieza
		dom[i] = bname
	# cada triángulo va a la pieza que más vértices suyos tenga
	var nt := tri.size() / 3
	tri_name.resize(nt)
	tri_cen.resize(nt)
	var cen_sum := Vector3.ZERO
	for t in nt:
		var c := {}
		for j in 3:
			var n: String = dom[tri[t * 3 + j]]
			c[n] = int(c.get(n, 0)) + 1
		var best_n := ""
		var top := 0
		for n in c:
			if int(c[n]) > top:
				top = int(c[n])
				best_n = n
		tri_name[t] = best_n
		tri_cen[t] = (vpos[tri[t * 3]] + vpos[tri[t * 3 + 1]] + vpos[tri[t * 3 + 2]]) / 3.0
		cen_sum += tri_cen[t]
	body_c = cen_sum / maxf(1.0, nt)
	model.queue_free()
	if _load_cuts():
		print("Cortes cargados: ", ProjectSettings.globalize_path(SAVE))
	root3.position = -body_c
	_rebuild()


## Crea una malla por pieza a partir de tri_name (sin tocar la lista de la interfaz).
func _rebuild() -> void:
	for c in root3.get_children():
		root3.remove_child(c)
		c.queue_free()
	pieces.clear()
	var groups := {}
	for t in tri_name.size():
		var n := tri_name[t]
		if not groups.has(n):
			groups[n] = PackedInt32Array()
		var g: PackedInt32Array = groups[n]
		g.append(t)
		groups[n] = g
	for name in groups:
		var tl: PackedInt32Array = groups[name]
		var remap := {}
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pu := PackedVector2Array()
		var pi := PackedInt32Array()
		var cen := Vector3.ZERO
		for t in tl:
			for j in 3:
				var vi: int = tri[t * 3 + j]
				if not remap.has(vi):
					remap[vi] = pv.size()
					pv.append(vpos[vi])
					pn.append(vnr[vi])
					pu.append(vuv[vi])
					cen += vpos[vi]
				pi.append(remap[vi])
		cen /= maxf(1.0, pv.size())
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pv
		a[Mesh.ARRAY_NORMAL] = pn
		a[Mesh.ARRAY_TEX_UV] = pu
		a[Mesh.ARRAY_INDEX] = pi
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(0, mat)
		var p := MeshInstance3D.new()
		p.mesh = am
		p.visible = not hid.has(name)
		root3.add_child(p)
		pieces[name] = {"mi": p, "cen": cen, "n": tl.size(), "dir": cen - body_c}
	_apply()


func _apply() -> void:
	for name in pieces:
		var d: Vector3 = pieces[name]["dir"]
		(pieces[name]["mi"] as MeshInstance3D).position = d * explode


func _ui() -> void:
	var cl := CanvasLayer.new()
	root.add_child(cl)
	var pc := PanelContainer.new()
	pc.position = Vector2(10, 10)
	cl.add_child(pc)
	list = VBoxContainer.new()
	pc.add_child(list)
	var h := Label.new()
	h.text = "E / Mayús+E: separar · Arrastrar: girar · Clic der./central: mover · Rueda: zoom"
	list.add_child(h)
	brush_box = CheckButton.new()
	brush_box.text = "Pincel (B): clic izq. pinta"
	brush_box.toggled.connect(_on_brush)
	list.add_child(brush_box)
	var tl := Label.new()
	tl.text = "Pieza destino del pincel:"
	list.add_child(tl)
	target_box = OptionButton.new()
	target_box.item_selected.connect(_on_target)
	list.add_child(target_box)
	status = Label.new()
	list.add_child(status)
	var row := HBoxContainer.new()
	list.add_child(row)
	row.add_child(_btn("Guardar (S)", _save_cuts))
	row.add_child(_btn("Cargar (L)", _load_cuts_btn))
	row.add_child(_btn("Deshacer", _undo))
	var pl := Label.new()
	pl.text = "Piezas (clic = ocultar/mostrar)"
	list.add_child(pl)
	piece_box = VBoxContainer.new()
	list.add_child(piece_box)
	list.add_child(_btn("Mostrar todas", _show_all))
	_refresh()
	_say("[ ] radio %d px · Mayús = borra a Torso · Ctrl+Z deshacer" % int(radius))


func _btn(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.pressed.connect(cb)
	return b


## Rehace la lista de destinos y de piezas a partir del estado actual.
func _refresh() -> void:
	if target_box == null:
		return
	var names := {}
	for s in BASE_TARGETS:
		names[s] = true
	for s in tri_name:
		names[s] = true
	var keys := names.keys()
	keys.sort()
	target_box.clear()
	for i in keys.size():
		target_box.add_item(keys[i])
		if keys[i] == target:
			target_box.select(i)
	for c in piece_box.get_children():
		piece_box.remove_child(c)
		c.queue_free()
	var pnames := pieces.keys()
	pnames.sort()
	for name in pnames:
		var b := CheckButton.new()
		b.text = "%s  (%d tri)" % [name, pieces[name]["n"]]
		b.button_pressed = not hid.has(name)
		b.toggled.connect(_on_piece.bind(name))
		piece_box.add_child(b)


func _say(msg: String) -> void:
	if status:
		status.text = msg


func _on_brush(on: bool) -> void:
	brush = on
	painting = false
	_say("Pincel %s · pieza destino: %s · radio %d px" % ["ACTIVO" if on else "apagado", target, int(radius)])


func _on_target(i: int) -> void:
	target = target_box.get_item_text(i)
	_say("Destino: " + target)


func _on_piece(on: bool, name: String) -> void:
	if on:
		hid.erase(name)
	else:
		hid[name] = true
	if pieces.has(name):
		(pieces[name]["mi"] as MeshInstance3D).visible = on


func _show_all() -> void:
	hid.clear()
	for name in pieces:
		(pieces[name]["mi"] as MeshInstance3D).visible = true
	_refresh()


func _push_undo() -> void:
	undo_stack.push_back(tri_name.duplicate())
	if undo_stack.size() > UNDO_MAX:
		undo_stack.pop_front()


func _undo() -> void:
	if undo_stack.is_empty():
		_say("Nada que deshacer")
		return
	tri_name = undo_stack.pop_back()
	_rebuild()
	_refresh()
	_say("Deshecho")


## Pinta los triángulos cuyo centro cae dentro del radio del cursor.
func _paint(pos: Vector2) -> void:
	var r2 := radius * radius
	var paint_as := "Torso" if Input.is_key_pressed(KEY_SHIFT) else target
	var n := 0
	for t in tri_name.size():
		var off := Vector3.ZERO
		if pieces.has(tri_name[t]):
			off = (pieces[tri_name[t]]["mi"] as MeshInstance3D).position
		var wp := root3.position + off + tri_cen[t]
		if cam.is_position_behind(wp):
			continue
		if cam.unproject_position(wp).distance_squared_to(pos) <= r2 and tri_name[t] != paint_as:
			tri_name[t] = paint_as
			n += 1
	if n > 0:
		painted_stroke = true
	_say("Pintando %d triángulos → %s" % [n, paint_as])


func _save_cuts() -> void:
	var names := []
	for s in tri_name:
		names.append(s)
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		_say("No se pudo escribir " + SAVE)
		return
	f.store_string(JSON.stringify({"names": names}))
	f.close()
	_say("Guardado: " + ProjectSettings.globalize_path(SAVE))


## Lee los cortes guardados; devuelve false si no hay o no encajan con la malla.
func _load_cuts() -> bool:
	if not FileAccess.file_exists(SAVE):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not (data is Dictionary) or not data.has("names"):
		return false
	var names: Array = data["names"]
	if names.size() != tri_name.size():
		return false
	for t in names.size():
		tri_name[t] = str(names[t])
	return true


func _load_cuts_btn() -> void:
	_push_undo()
	if _load_cuts():
		_rebuild()
		_refresh()
		_say("Cortes cargados")
	else:
		_say("No hay cortes guardados que encajen")


func _cam() -> void:
	var c := tgt
	cam.look_at_from_position(c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist, c)


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and painting:
			painting = false
			if painted_stroke:
				_rebuild()
				_refresh()
			painted_stroke = false
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.position.x > PANEL_W:
			if brush:
				if mb.pressed:
					_push_undo()
					painting = true
					_paint(mb.position)
			else:
				drag = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			pan = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(1.0, dist * 0.92)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(12.0, dist * 1.08)
	elif ev is InputEventMouseMotion:
		var m := ev as InputEventMouseMotion
		if painting:
			_paint(m.position)
		elif pan:
			tgt += (cam.global_transform.basis.x * -m.relative.x + cam.global_transform.basis.y * m.relative.y) * 0.0016 * dist
		elif drag:
			yaw -= m.relative.x * 0.006
			pitch = clampf(pitch + m.relative.y * 0.006, -1.4, 1.4)
	elif ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var k := ev as InputEventKey
		if k.keycode == KEY_E:
			explode = clampf(explode + (-0.15 if k.shift_pressed else 0.15), 0.0, 3.0)
			_apply()
		elif k.keycode == KEY_B:
			brush_box.button_pressed = not brush_box.button_pressed
		elif k.keycode == KEY_BRACKETLEFT:
			radius = maxf(4.0, radius - 5.0)
			_say("Radio %d px" % int(radius))
		elif k.keycode == KEY_BRACKETRIGHT:
			radius = minf(300.0, radius + 5.0)
			_say("Radio %d px" % int(radius))
		elif k.keycode == KEY_Z and k.ctrl_pressed:
			_undo()
		elif k.keycode == KEY_S:
			_save_cuts()
		elif k.keycode == KEY_L:
			_load_cuts_btn()
	_cam()
