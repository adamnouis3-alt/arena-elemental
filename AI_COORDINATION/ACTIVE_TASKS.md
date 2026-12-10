# Tareas activas

| Tarea | Responsable | Rama | Archivos | Estado |
|---|---|---|---|---|
| Movimiento anime del héroe: dash, acrobacias, caída, cámara, efectos | IA de la sesión `mi-version` | `mi-version` (local) | player_sim.gd, player_state.gd, hero_model.gd, hero_visual.gd, hero_clips.gd (solo `PROC_KEYS`), main.gd (`_update_cam`), fx_root.gd (`dash`, `doublejump`), anime_move_fx.gd (nuevo), tests/test_mobility.gd | Hecho en local; pendiente de revisión del equipo |
| Vuelo anime, acrobacias de vuelo, guardia con arma, aterrizaje | IA de la sesión `mi-version` | `mi-version` (local) | tools/blender/hero_moves.py, assets/anim/anime/, tools/bake_hero_clips.gd (paquete `anime`, `_armed_idle`), assets/anim/hero_clips.res, hero_clips.gd, hero_visual.gd, player_sim.gd, player_state.gd, tests | Hecho en local; pendiente de revisión del equipo |
| HUD de fantasía oscura (minimapa, paneles, misiones, armas) | IA de la sesión `mi-version` | `mi-version` (local) | hud.gd, hud_style.gd (nuevo), hud_minimap.gd (nuevo), tests/test_ui.gd | Hecho en local; pendiente de revisión |
| Carreras de guerrero del héroe y del elfo (sustituyen a ninja / espadachín) | IA de la sesión `mi-version` | `mi-version` (local) | hero_moves.py, hero_moves.glb, hero_clips.res, hero_clips.gd, bake_hero_clips.gd, elf_skin.gd, tools/shot_carrera.gd, tests/test_hero_clips.gd, test_elf_skin.gd, test_shared_anim.gd | Hecho en local; pendiente de revisión |
| Personajes (menú y selección), datos del creador, animación compartida, carrera ninja, rigs y transiciones | IA de la sesión `mi-version` (lado) | `mi-version` (local) | main_menu.gd, menu_button.gd (icono), ui_root.gd (`menu_key`), character_select.gd, character_preview.gd, character_data.gd (nuevos), hero_moves.py, hero_clips.gd/.res, bake_hero_clips.gd, elf_skin.gd, move_feel.gd, shared_anim.gd | Hecho en local (fases 1-6); pendiente de revisión |
| Plaza de inicio estilo SAO (fase 1: plaza; luego casas, tiendas, muralla) | IA de la sesión `mi-version` (lado) | `mi-version` (local) | town.gd, town_plaza.gd, tools/shot_plaza.gd (nuevos), world_props.gd, ground_cover.gd, terrain_mesh.gd, main.gd (`_build_world`), fox_guardian.gd | Fase 1 hecha en local |
| Mejora visual: dash (presentación), césped, árboles y ambiente | IA de la sesión `mi-version` (lado) | `mi-version` (local) | dash_fx.gd, ground_cover.gd (nuevos), anime_move_fx.gd, fx_root.gd (`dash`), hero_model.gd (pose del dash), hero_visual.gd, move_feel.gd, main.gd (FOV del dash, `_anime_mood`), world_props.gd, terrain_mesh.gd, tools/shot_paisaje.gd | Hecho en local; pendiente de revisión |
| Tirones de 130–150 ms al correr por el mundo | — (libre) | — | por investigar | Medido, sin empezar |

Antes de tocar un archivo de esta tabla, escribe en AGENT_MESSAGES.md.
