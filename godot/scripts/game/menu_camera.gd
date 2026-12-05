## Start-menu cinematic camera + start-card vignette shader. Pure static functions (headless-testable).
##
## Wiring (done by the lead, not here):
##  - main.gd: `const MenuCamera := preload("res://scripts/game/menu_camera.gd")`, plus
##    `var menu_t := 0.0` and `var menu_blend := 0.0`. At the top of `_update_cam(dt)`, when
##    `ui.start.visible and world.generated`: advance menu_t/menu_blend by dt, call
##    `menu_frame(cam.position, <previous look>, world.P.pos, menu_t, menu_blend, Terrain.ground)`
##    (= orbit_pose() passed through safe_pos(), blended from the current camera during the first
##    ~1 s), apply pos/look/fov to `cam` and return. Reset menu_blend to 0 when the card hides.
##  - ui_root.gd `_build_start()`: `start.color = Color(1, 1, 1, 1)` and
##    `start.material = ShaderMaterial` with `shader = vignette_shader()`, so the world shows through.
extends RefCounted

const PERIOD := 100.0 # seconds per full revolution
const R_MID := 16.0
const R_AMP := 3.0 # radius breathes in [13, 19]
const R_PERIOD := 37.0
const H_MID := 7.5
const H_AMP := 1.5 # height above center.y in [6, 9]
const H_PERIOD := 23.0
const LOOK_UP := 1.2
const FOV := 60.0
const FOV_AMP := 1.5
const FOV_PERIOD := 53.0
const MIN_CLEAR := 2.5 # metres above ground
const BLEND_TIME := 1.0


## Slow orbit around `center`; smooth (C-infinity) and deterministic in t.
static func orbit_pose(center: Vector3, t: float) -> Dictionary:
	var a := TAU * t / PERIOD
	var r := R_MID + R_AMP * sin(TAU * t / R_PERIOD)
	var h := H_MID + H_AMP * sin(TAU * t / H_PERIOD + 1.3)
	var pos := center + Vector3(sin(a) * r, h, cos(a) * r)
	return {
		"pos": pos,
		"look": center + Vector3(0, LOOK_UP, 0),
		"fov": FOV + FOV_AMP * sin(TAU * t / FOV_PERIOD),
	}


## Keeps `pos` at least MIN_CLEAR above ground.call(x, z) (also checks a small ring around it so a
## ridge right next to the camera does not clip the near plane).
static func safe_pos(pos: Vector3, ground: Callable) -> Vector3:
	var g: float = ground.call(pos.x, pos.z)
	for k in 4:
		var ang := k * PI * 0.5
		var gk: float = ground.call(pos.x + cos(ang) * 0.75, pos.z + sin(ang) * 0.75)
		g = maxf(g, gk)
	return Vector3(pos.x, maxf(pos.y, g + MIN_CLEAR), pos.z)


## One menu-camera frame: orbit pose, made terrain-safe, blended from the current camera
## (cur_pos/cur_look) while `blend` (seconds since the card appeared) < BLEND_TIME.
static func menu_frame(cur_pos: Vector3, cur_look: Vector3, center: Vector3, t: float, blend: float, ground: Callable) -> Dictionary:
	var pose := orbit_pose(center, t)
	var pos := safe_pos(pose.pos, ground)
	var look: Vector3 = pose.look
	var fov: float = pose.fov
	var k := clampf(blend / BLEND_TIME, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k) # smoothstep
	return {"pos": cur_pos.lerp(pos, k), "look": cur_look.lerp(look, k), "fov": fov}


const VIGNETTE_CODE := """shader_type canvas_item;

uniform vec4 base_col : source_color = vec4(0.0196, 0.0235, 0.0392, 1.0);
uniform float alpha_center = 0.25;
uniform float alpha_edge = 0.85;

void fragment() {
	vec2 p = UV - vec2(0.5, 0.5);
	p.x *= 1.25;
	float d = length(p) * 1.6;
	float v = smoothstep(0.12, 1.0, d);
	float a = mix(alpha_center, alpha_edge, v);
	vec3 warm = vec3(0.10, 0.045, 0.015);
	vec3 cool = vec3(0.015, 0.035, 0.09);
	float w = 0.5 + 0.5 * sin(TIME * 0.07 + UV.x * 2.4 - UV.y * 1.3);
	vec3 tint = mix(cool, warm, w) * (0.35 + 0.65 * v);
	COLOR = vec4(base_col.rgb + tint * 0.6, a);
}
"""


## canvas_item shader: alpha ~.25 in the centre to ~.85 at the edges, colour near #05060a,
## with a slow warm/cool drift driven by TIME.
static func vignette_shader() -> Shader:
	var s := Shader.new()
	s.code = VIGNETTE_CODE
	return s
