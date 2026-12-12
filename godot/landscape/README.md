# Planta 1 integrada en Arena Elemental 0.1.12

El lanzador `Jugar Arena Elemental - Planta 1.sh` carga escenas y HUD reales, con Forward+ para el agua y la bruma. En el menú se entra con **Jugar**. **F9** cambia de cielo. Los datos locales de esta rama se guardan aparte de la instalación existente.

El paisaje y su altura de colisión proceden del mismo terreno aprobado. El único desplazamiento vertical pone el agua en Y=0, que es el nivel usado por la simulación original; las coordenadas del minimapa se ajustan a la nueva extensión. No se monta el HUD del prototipo y no hay edificios antiguos ni sus colisiones invisibles. Hay lobos, un oso y caballos en la simulación nativa; no se han reintroducido casas, puentes ni la fortaleza. Sin `--valle`, la ruta de arranque original sigue disponible.

Comprobación: ejecutar Godot con `--headless --path . --script res://tests/test_valle_integrado.gd -- --valle`. El test usa el mundo, el HUD y el movimiento de Elemental, no el controlador del prototipo.

F9 alterna las tres variantes de Pinewater: Día HDR, Hora dorada HDR y Dorada HDR con bruma. Los panoramas y el shader de puesta de sol son los originales. Las nubes del pase experimental ya no se renderizan.

## Ladera norte
`python landscape/sculpt_north.py` reproduce la capa de relieve desde la cuadrícula base. El nuevo terreno conserva exactamente las alturas del lecho del río y el carril de cada senda, ensancha el talud de la ruta alta y añade barrancos y espolones. La simulación y la malla leen la misma cuadrícula. `north_grove.gd` distribuye pinos y frondosas geométricas por rodales y deja claros. `--ladera-base` vuelve al terreno y arbolado previos para una comparación de prueba; no cambia el HDR ni el resto de la partida. `tests/capture_valley_slope.gd` toma dos vistas de 1080p con cámaras fijas dentro de la escena nativa.
