# Errores resueltos

- **2026-12-07 (`mi-version`) · El dash podía atravesar postes finos con pocos FPS.** A 22 m/s y 20 FPS el héroe
  avanzaba 1,1 m por fotograma y el empuje de colisión solo se hacía al final. Ahora el movimiento rápido se divide
  en pasos de 0,3 m (`player_sim.gd _sweep`). Prueba: `test_mobility.gd` «dash at 20 FPS stops at a 15 cm post».
- **2026-12-07 (`mi-version`) · El FOV de la cámara dependía de los FPS** (`lerp(…, 0.15)` por fotograma). Ahora
  `1 - exp(-9·dt)`.
