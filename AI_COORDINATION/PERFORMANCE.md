# Rendimiento

**Método:** `tools/bench_fps.gd` (Godot 4.7.2 con ventana, 1920×1080, calidad «alta», sin vsync ni límite de FPS,
partida nueva sin guardar). Tramo «giro»: 20 s girando la cámara en el sitio. Tramo «carrera»: 20 s esprintando
en línea recta (171 m). Equipo: Ryzen 5 5500, RTX 5060 8 GB, 16 GB de RAM, Windows 11.

| Fecha | Versión | Giro (medio / 1 % bajo) | Carrera (medio / 1 % bajo / peor) |
|---|---|---|---|
| 2026-12-07 | v0.1.9 (`a2efc81`) | 35,1 / 11,6 FPS | 19,0 / 7,0 FPS / 148 ms |
| 2026-12-07 | v0.1.10 (`f6f00cd`) | 64,6 / 30,2 FPS | 46,9 / 17,2 FPS / 147 ms |
| 2026-12-07 | `mi-version` (v0.1.10 + movimiento anime) | 64,6 / 31,0 FPS | 45,4 / 21,8 FPS / 130 ms |
| 2026-12-07 | `mi-version` + vuelo y guardia nuevos (sobre `de80707`) | 65,2 / 37,2 FPS | 49,1 / 11,9 FPS / 148 ms |

La diferencia entre las dos últimas filas está dentro del ruido entre ejecuciones.

Hallazgo en v0.1.9 (ya resuelto en v0.1.10 por el equipo): `Terrain.ground` costaba 105 µs por llamada por las
llamadas a `jsmath` dentro del hash del ruido; con el hash en línea, 16 µs (paridad exacta, `test_parity.gd`).

## 2026-12-12 · rama `claude/v0.1.12-rendimiento` (sobre `godot-v0.1.12`) · IA de PNJ
`tools/prof_frame.gd`, 1280×720, RTX 5060 Ti, `sim.mobs` en ms por fotograma (v0.1.12 → rama):
orcos 2,77 → 1,79 · plains 1,65 → 1,19 · santuario 1,53 → 0,84 · elf_area 3,50 → 3,16.
Cambios: constantes `preload` en vez de `load()` en el bucle (≈1 µs cada una, varias por criatura y fotograma), accesores
`_x()` con caché en 28 archivos de `scripts/sim` (75 funciones), `Neutrals.applies` con caché por tipo, criaturas quietas se
saltan colisiones/terreno/cornisas (se revisan 1 de cada 8 pasos; la plaza y las hogueras se comprueban siempre) y LOD de IA
más fino (`LOD_R` 22/50/100/170 m, `LOD_K` 2/3/5/8; antes 30/80/160 con 2/4/6; el «ocupado» no cambia).
`ui.refresh` (minimapa de `hud_skin.gd`) 3,4 → 0,5 ms. Máx. 2 modelos de criatura nuevos por fotograma (`main.gd`).

## 2026-12-12 · rama `claude/flinton` · HUD del minimapa
`tools/prof_frame.gd` (1280×720, Linux, RTX 5060 Ti): `ui.refresh` costaba 3,4 ms por fotograma; 3,1 ms eran de
`hud_skin.gd _fill`, que recorría ~200 000 casillas del minimapa cada fotograma aunque ya estuviera completo.
Ahora devuelve en cuanto no queda nada por calcular y no barre el entorno si el jugador sigue en la misma casilla.
Resultado: `ui.refresh` 0,3–0,6 ms (ahorro ≈ 3 ms por fotograma). `run_all`: 48 fallos en pruebas de domar, reclutas,
carrera libre y wyvern (no tocan el HUD; el árbol tiene cambios sin confirmar de otras tareas).
