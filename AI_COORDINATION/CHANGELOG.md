# Historial de cambios

## Rama `mi-version` (local, sin subir) · sobre v0.1.10 (`f6f00cd`)
- Anime Dash en lugar de la voltereta (C): cuerpo lanzado hacia delante, salida suave a la carrera, no atraviesa
  muros ni criaturas, invulnerable mientras dura. Impulso aéreo con su propia pose.
- Acrobacias aéreas ocasionales al saltar corriendo, en el doble salto o al encadenar con un dash o un aterrizaje:
  giro lateral, voltereta, giro de 360°, postura de combate e impulso con estela.
- Caída libre larga con brazos abiertos; aterrizajes con polvo y onda de impacto los fuertes.
- Cámara: seguimiento suave, FOV al esprintar y en el dash, hundimiento al aterrizar, choque con rocas y edificios.
- Efectos: imágenes residuales, líneas de velocidad, estela de viento.
- `tools/bench_fps.gd`: banco de FPS.
- Pose del dash corregida (zancada baja, no patada); imágenes residuales más tenues y tomadas ya en la pose.
  `tools/shot_moves.gd`: capturas del dash, las acrobacias y la caída libre.
