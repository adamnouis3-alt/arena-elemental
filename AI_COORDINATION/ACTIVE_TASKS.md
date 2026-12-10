# Tareas activas

| Tarea | Responsable | Rama | Archivos | Estado |
|---|---|---|---|---|
| Movimiento anime del héroe: dash, acrobacias, caída, cámara, efectos | IA de la sesión `mi-version` | `mi-version` (local) | player_sim.gd, player_state.gd, hero_model.gd, hero_visual.gd, hero_clips.gd (solo `PROC_KEYS`), main.gd (`_update_cam`), fx_root.gd (`dash`, `doublejump`), anime_move_fx.gd (nuevo), tests/test_mobility.gd | Hecho en local; pendiente de revisión del equipo |
| Vuelo anime, acrobacias de vuelo, guardia con arma, aterrizaje | IA de la sesión `mi-version` | `mi-version` (local) | tools/blender/hero_moves.py, assets/anim/anime/, tools/bake_hero_clips.gd (paquete `anime`, `_armed_idle`), assets/anim/hero_clips.res, hero_clips.gd, hero_visual.gd, player_sim.gd, player_state.gd, tests | Hecho en local; pendiente de revisión del equipo |
| HUD de fantasía oscura (minimapa, paneles, misiones, armas) | IA de la sesión `mi-version` | `mi-version` (local) | hud.gd, hud_style.gd (nuevo), hud_minimap.gd (nuevo), tests/test_ui.gd | Hecho en local; pendiente de revisión |
| Carreras anime del héroe (ninja / espadachín) | IA de la sesión `mi-version` | `mi-version` (local) | hero_moves.py, hero_moves.glb, hero_clips.res, hero_clips.gd, bake_hero_clips.gd, tests/test_hero_clips.gd | Hecho en local; pendiente de revisión |
| Personajes (menú y selección), datos del creador, animación compartida, carrera ninja, rigs y transiciones | IA de la sesión `mi-version` (lado) | `mi-version` (local) | main_menu.gd, menu_button.gd (icono), ui_root.gd (`menu_key`), character_select.gd, character_preview.gd, character_data.gd (nuevos), hero_moves.py, hero_clips.gd/.res, bake_hero_clips.gd, elf_skin.gd, move_feel.gd, shared_anim.gd | En curso por fases: 1-2, 4 y 3 hechas; quedan 5-6 |
| Tirones de 130–150 ms al correr por el mundo | — (libre) | — | por investigar | Medido, sin empezar |

Antes de tocar un archivo de esta tabla, escribe en AGENT_MESSAGES.md.
