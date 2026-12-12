# Errores resueltos

- **2026-12-07 (`mi-version`) · El dash podía atravesar postes finos con pocos FPS.** A 22 m/s y 20 FPS el héroe
  avanzaba 1,1 m por fotograma y el empuje de colisión solo se hacía al final. Ahora el movimiento rápido se divide
  en pasos de 0,3 m (`player_sim.gd _sweep`). Prueba: `test_mobility.gd` «dash at 20 FPS stops at a 15 cm post».
- **2026-12-07 (`mi-version`) · El FOV de la cámara dependía de los FPS** (`lerp(…, 0.15)` por fotograma). Ahora
  `1 - exp(-9·dt)`.

## 2026-12-12 · PNJ atascados contra obstáculos (rama `claude/v0.1.12-rendimiento`)
Medido con `tools/ai_stuck.gd` (nuevo): bandas de orcos que respondían a un cuerno caminaban en línea recta hacia el punto
de reunión (`npc_ai.gd _idle`, rama `o.help`) sin buscar camino, y `tactics.gd` solo rodea cuando hay objetivo. Se quedaban
clavadas contra muros/vallas con velocidad 4–6 m/s y 0 m de avance. Arreglo genérico en `mobs.gd`: si intenta avanzar y
el paso se cancela ~0,8 s, gira ~75° hacia un lado ~0,9 s (`o.blk`, `o.blx`) y alterna el lado. Atascos medidos en 6 zonas ×
30 s: ≈90 → ≈45 (banda de orcos ≈60 → ≈20).

Seguimiento (mismo día): el rescate ahora es progresivo (0,9 / 1,8 / 2,7 / 3,6 s, mismo lado hasta el cuarto intento).
La llamada de ayuda (`npc_ai.gd _idle`, `o.help`) camina con el mapa de rutas (`tactics.gd go_to`, nuevo: puertas y rodeos)
cuando la línea recta está bloqueada. Con `tools/ai_stuck.gd` (atascado = casi sin desplazamiento ≥ 9 s) los elfos del
campamento 3 y la banda de orcos dejaron de quedarse contra la muralla: 3–8 atascos largos por ejecución → 1 (un orco de
patrulla que da vueltas, falso positivo del detector). Queda un arquero elfo en modo «represalia» (`ret=me`).
