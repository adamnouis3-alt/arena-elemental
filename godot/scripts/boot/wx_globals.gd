## Valores globales `wx_*` del clima (landscape/weather_surface.gdshaderinc). Están en project.godot, pero un
## paquete de actualización (boot.gd) no vuelve a leer project.godot: quien venga de una versión anterior no los
## tendría y los shaders del valle no compilarían. Es el primer recurso de main.tscn para ir antes que ellos.
## Un valor global nuevo se añade aquí y en project.godot.
extends RefCounted

const NAMES := ["wx_wet", "wx_snow", "wx_ice", "wx_rain", "wx_time", "wx_wind"]


static func _static_init() -> void:
	for n in NAMES:
		if ProjectSettings.has_setting("shader_globals/" + n):
			continue
		var wind: bool = n == "wx_wind"
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC4 if wind else RenderingServer.GLOBAL_VAR_TYPE_FLOAT, Vector4(1, 0, 0, 0) if wind else 0.0)
