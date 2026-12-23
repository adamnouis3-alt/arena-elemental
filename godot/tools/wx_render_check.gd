## Comprobación a mano (con ventana): dibuja unos frames con nieve cuajada, charcos, hielo, tornado, rayo y aurora
## para que Godot compile los shaders del clima y saque sus errores por consola. Uso:
##   Godot --path . --script res://tools/wx_render_check.gd
extends SceneTree

const Wx := preload("res://scripts/sim/weather.gd")

var main
var n := 0


func _process(_d: float) -> bool:
	n += 1
	if n == 1:
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		main.finish_terrain(true)
		main.finish_world(true)
		main.world.P.adm.god = true
		main.world.P.pos = Vector3(0, 3, 8)
	elif n == 5:
		Wx.force(main.world, "tornado")
		var wx := Wx.state(main.world)
		wx.tor.a = 1.0
		wx.strike = main.world.P.pos + Vector3(30, 0, 0)
		wx.strike_t = 0.3
		wx.snow_acc = 0.7
		wx.wet_acc = 1.0
		wx.ice = 1.0
	elif n == 30:
		main.world.day_t = 0.0
		Wx.force(main.world, "aurora")
		Wx.state(main.world).w = 0.0
	elif n == 50:
		Wx.force(main.world, "arena")
	elif n == 70:
		print("WX_RENDER_CHECK_DONE")
		return true
	return false
