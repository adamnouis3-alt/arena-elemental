## Recolorea las texturas de la ropa del héroe VRM (se ejecuta una vez; no es un test):
## rojo → violeta (forro, pañuelo, faldones) y dorado → plata (ribetes y botones), como la hoja de personaje.
## Guarda assets/heroe/<material>_main.png y _shade.png; hero_vrm.gd los pone en lugar de los originales.
## Uso: Godot --headless --path . --script res://tools/vrm_recolor.gd
extends SceneTree

const VIOLET_H := 0.76


func _initialize() -> void:
	var r: Node = (load("res://assets/heroe/heroe.vrm") as PackedScene).instantiate()
	var done := {}
	for mi in r.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mt := m.get_active_material(i) as ShaderMaterial
			if mt == null or done.has(mt.resource_name):
				continue
			var nm := String(mt.resource_name).replace(" (Instance)", "")
			if not ("CLOTH" in nm):
				continue
			done[mt.resource_name] = true
			for slot in ["_MainTex", "_ShadeTexture"]:
				var tx: Texture2D = mt.get_shader_parameter(slot)
				if tx == null:
					continue
				var img := tx.get_image()
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGBA8)
				var n := _recolor(img)
				if n == 0:
					continue # sin rojos ni dorados: se queda la textura original
				var out := "res://assets/heroe/%s%s.png" % [nm, "_main" if slot == "_MainTex" else "_shade"]
				img.save_png(out)
				print("RECOLOR ", out, " ", img.get_size(), " cambiados=", n)
	r.free()
	quit()


## Rojos saturados → violeta (conserva luz y saturación); dorados/ocres → plata fría (sin saturación).
static func _recolor(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.01 or c.s < 0.22:
				continue
			var h := c.h
			if h > 0.86 or h < 0.035: # rojo y granate
				img.set_pixel(x, y, Color.from_hsv(VIOLET_H, minf(1.0, c.s * 1.05), minf(1.0, c.v * 1.08), c.a))
				n += 1
			elif h >= 0.06 and h <= 0.17 and c.v > 0.3: # dorado
				var v := clampf(c.v * 0.95, 0.0, 1.0)
				img.set_pixel(x, y, Color.from_hsv(0.62, 0.08, v, c.a))
				n += 1
	return n
