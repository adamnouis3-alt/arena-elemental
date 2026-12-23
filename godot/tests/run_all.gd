## Headless test runner:  ./godot-check --script res://tests/run_all.gd
## Exit code 0 only if every test file reports zero failures.
extends SceneTree

const FILES := [
	"res://tests/test_parity.gd",
	"res://tests/test_tame_ride.gd",
	"res://tests/test_animal_taming.gd",
	"res://tests/test_scene.gd",
	"res://tests/test_worldgen.gd",
	"res://tests/test_spells.gd",
	"res://tests/test_wolf_look.gd",
	"res://tests/test_wolf_rig.gd",
	"res://tests/test_orc_rig.gd",
	"res://tests/test_spider_rig.gd",
	"res://tests/test_dragon_rig.gd",
	"res://tests/test_shared_anim.gd",
	"res://tests/test_player_gait.gd",
	"res://tests/test_movimiento.gd",
	"res://tests/test_wyvern_ride.gd",
	"res://tests/test_unseen.gd",
	"res://tests/test_bear.gd",
	"res://tests/test_camps.gd",
	"res://tests/test_interact.gd",
	"res://tests/test_crafting.gd",
	"res://tests/test_building.gd",
	"res://tests/test_inventory.gd",
	"res://tests/test_save.gd",
	"res://tests/test_weather.gd",
	"res://tests/test_weather_scene.gd",
	"res://tests/test_weather_fx.gd",
	"res://tests/test_admin.gd",
	"res://tests/test_models.gd",
	"res://tests/test_ui.gd",
	"res://tests/test_net.gd",
	"res://tests/test_fx.gd",
	"res://tests/test_fx2.gd",
	"res://tests/test_movement.gd",
	"res://tests/test_ai.gd",
	"res://tests/test_water.gd",
	"res://tests/test_gfx_pass.gd",
	"res://tests/test_join.gd",
	"res://tests/test_menu_emblem.gd",
	"res://tests/test_menu_camera.gd",
	"res://tests/test_pvp.gd",
	"res://tests/test_orcs.gd",
	"res://tests/test_war_horn.gd",
	"res://tests/test_player_horn.gd",
	"res://tests/test_duel.gd",
	"res://tests/test_menu.gd",
	"res://tests/test_skills.gd",
	"res://tests/test_attributes.gd",
	"res://tests/test_toon.gd",
	"res://tests/test_weapon_tiers.gd",
	"res://tests/test_civ_markets.gd",
	"res://tests/test_landmarks.gd",
	"res://tests/test_autoupdate.gd",
	"res://tests/test_civs.gd",
	"res://tests/test_civ_visuals.gd",
	"res://tests/test_town_folk.gd",
	"res://tests/test_oath_models.gd",
	"res://tests/test_access.gd",
	"res://tests/test_netplay.gd",
	"res://tests/test_projectiles.gd",
	"res://tests/test_npc_ai.gd",
	"res://tests/test_builders.gd",
	"res://tests/test_mobility.gd",
	"res://tests/test_wildlife.gd",
	"res://tests/test_creatures.gd",
	"res://tests/test_mob_brains.gd",
	"res://tests/test_dungeons.gd",
	"res://tests/test_elf_gear.gd",
	"res://tests/test_boar_riders.gd",
	"res://tests/test_wolf_riders.gd",
	"res://tests/test_voices.gd",
	"res://tests/test_race_wars.gd",
	"res://tests/test_reactions.gd",
	"res://tests/test_neutrals.gd",
	"res://tests/test_hide_texts.gd",
	"res://tests/test_hud_new.gd",
	"res://tests/test_neutrals2.gd",
	"res://tests/test_diplomacy.gd",
	"res://tests/test_shadow_wyverns.gd",
	"res://tests/test_human_army.gd",
	"res://tests/test_siege.gd",
	"res://tests/test_war_armies.gd",
	"res://tests/test_captive_econ.gd",
	"res://tests/test_breach_slaves.gd",
	"res://tests/test_recruits.gd",
	"res://tests/test_tactics.gd",
	"res://tests/test_npc_brains.gd",
	"res://tests/test_takedowns.gd",
	"res://tests/test_hero_clips.gd",
	"res://tests/test_ual_foes.gd",
	"res://tests/test_orc_ai.gd",
	"res://tests/test_freerun.gd",
	"res://tests/test_movement_feel.gd",
	"res://tests/test_shadow_riders.gd",
	"res://tests/test_melee.gd",
	"res://tests/test_audio.gd",
	"res://tests/test_air.gd",
	"res://tests/test_flyer_roam.gd",
	"res://tests/test_flyer_brains.gd",
	"res://tests/test_flight_feel.gd",
	"res://tests/test_elf_rig.gd",
	"res://tests/test_npc_life.gd",
	"res://tests/test_physics.gd",
	"res://tests/test_grimoire.gd",
	"res://tests/test_plantas.gd",
	"res://tests/test_ciudades.gd",
	"res://tests/test_online.gd",
	"res://tests/test_pet_orders.gd",
	"res://tests/test_hit_target.gd",
	"res://tests/test_perf_lod.gd",
	"res://tests/test_stuck_rescue.gd",
]


var _ran := false


## Tests run on the first frame so the scene tree is live (nodes added to root get _ready()).
func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run_all()
	return false


func _run_all() -> void:
	var H := preload("res://tests/harness.gd")
	var total_p := 0
	var total_f := 0
	var only := OS.get_environment("ONLY_TEST")
	for path in FILES:
		if only != "" and not path.contains(only):
			continue
		var script = load(path)
		if script == null:
			printerr("cannot load ", path)
			total_f += 1
			continue
		var h = H.new(path.get_file())
		h.tree = self
		var t0 := Time.get_ticks_msec()
		var inst = script.new() if script.can_instantiate() else null
		if inst == null:
			h.ok(false, "script failed to compile: " + path)
		else:
			inst.run(h)
			# A GDScript runtime error aborts run() silently; require the end marker.
			h.ok(h.finished, "test body ran to completion (no runtime error)")
		print("%-28s passed %4d  failed %3d  (%d ms)" % [path.get_file(), h.passed, h.failed, Time.get_ticks_msec() - t0])
		total_p += h.passed
		total_f += h.failed
	print("TOTAL passed %d failed %d" % [total_p, total_f])
	print("RESULT: " + ("PASS" if total_f == 0 else "FAIL"))
	quit(0 if total_f == 0 else 1)
