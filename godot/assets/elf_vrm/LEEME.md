# Elfos de VRoid Studio

Si dejas aquí un `.vrm`, el juego lo usa para los elfos en lugar de los modelos de IA (`scripts/game/elf_vrm.gd`).
Le pone las animaciones del héroe: anda, trota y corre según su velocidad, alterna tajos, se pone en guardia y retrocede si le golpeas. La espada élfica va en una mano y el arco en la otra.
Si no hay ningún `.vrm`, todo sigue como antes.

## Nombres de archivo

| Archivo | Quién lo usa |
|---|---|
| `elfo.vrm` | elfos (todos los roles que no tengan archivo propio) |
| `elfo_arq.vrm` | arqueros élficos |
| `delfo.vrm` | elfos oscuros |
| `delfo_arq.vrm` | arqueros elfos oscuros |
| `elfo_rey.vrm`, `delfo_cha.vrm`, … | un rol concreto (`gue`, `exp`, `arq`, `cha`, `esc`, `rey`, `mer`), si quieres |

Basta con `elfo.vrm` y `delfo.vrm` para empezar.

## En VRoid Studio (gratis: vroid.com o Steam)

1. **Nuevo modelo**: elige el cuerpo base (femenino o masculino).
2. **Cara**:
   - Busca en el apartado de las **orejas** los controles de forma y alarga la punta hasta que queden de elfo. El nombre exacto cambia según la versión.
   - Ojos verdes para los elfos y violetas o rojos para los elfos oscuros.
3. **Piel**: clara para los elfos y gris violácea (por ejemplo `#6c5c84`) para los elfos oscuros.
4. **Pelo**: largo; rubio para los elfos y blanco o plateado para los oscuros. El pelo de VRoid se mece al moverse.
5. **Ropa**:
   - Elfos: túnica verde, cuero marrón y hombreras plateadas.
   - Elfos oscuros: violeta muy oscuro con adornos plateados.
   - Arqueros: capucha o capa.
6. **No pongas arma**: el juego les da la espada o el arco.
7. **Exportar** (botón de exportar → VRM):
   - Versión VRM 0.x o 1.0; las dos valen.
   - Reducción de polígonos a unos **20 000–30 000 triángulos**. Habrá muchos elfos a la vez.
   - Atlas de texturas de **2048**.
   - Deja activados los *spring bones* del pelo.
8. Guarda el archivo aquí con el nombre de la tabla y avisa a Claude, o abre el proyecto en Godot para que lo importe.

## Licencia

El repositorio es **público**. Un modelo que hagas tú en VRoid Studio es tuyo y se puede subir.
Si descargas un VRM de VRoid Hub u otro sitio, su licencia tiene que permitir usarlo en un juego y redistribuirlo.
