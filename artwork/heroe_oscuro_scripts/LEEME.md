# Héroe oscuro en Blender: cómo seguir

El personaje está en `artwork/heroe_oscuro.blend`. Lo construyen los scripts de `pasos/` sobre el héroe anime del juego. Ejecutarlos otra vez no rompe nada: cada script borra su versión anterior y la vuelve a crear.

## Preparar Blender
1. Abre `artwork/heroe_oscuro.blend` en Blender.
2. Arriba, pasa a la pestaña **Scripting**.
   - A la izquierda está la **vista 3D**.
   - Debajo, la **consola de Python**.
   - En el centro, el **editor de texto**.
3. Escribe esto en la consola y pulsa Intro. Solo hace falta una vez cada vez que abres el archivo.
   ```python
   import sys; sys.path.insert(0, bpy.path.abspath("//heroe_oscuro_scripts")); import util
   ```

## Rehacer el personaje entero
```python
[util.run(n) for n in ('reposo', 'abrigo', 'accesorios', 'emblema', 'retoque', 'pose', 'guardar')]
```

Hay que ejecutarlos en ese orden:
- **reposo** pone el esqueleto en la pose en T, porque las piezas se colocan sobre el cuerpo en reposo.
- **retoque** va después de **abrigo**.
- **pose** va al final.

Para rehacer solo una parte, por ejemplo la espada:
```python
util.run('espada'); util.run('pose')
```

`util.run` abre el script en el editor de texto para que lo veas y lo ejecuta.

## Qué hace cada script

**`abrigo.py`**
- Oscurece la textura del abrigo.
- Crea el faldón largo con los bajos rotos (`Ropa_faldon`) y el cuello alto (`Ropa_cuello`).

**`accesorios.py`**
- Jersey negro y cinturones con hebillas.
- Correa del pecho y cadenas.
- Correas de muslos y botas.
- Guantes y brazaletes.

**`emblema.py`**: el sello violeta de la espalda.

**`retoque.py`**: quita los bordados plateados y el violeta de las solapas del abrigo.

**`espada.py`**: la espada maldita.

**`pose.py`**: la pose de la hoja de concepto, con la espada en la mano.

**`guardar.py`**: capturas de frente, espalda y lado en `artwork/capturas/`, y guarda el `.blend`.

## Cambiar cosas tocando números

Cambia el número en el script, guarda el script (Ctrl+S) y vuelve a lanzar la línea de «Rehacer».

**Abrigo** (`abrigo.py`)

| Qué quieres cambiar | Dónde se cambia |
|---|---|
| Largo del abrigo | `Z1` (más bajo = más largo) |
| Lo rotos que están los bajos | la línea `tira = rnd.choice(...)` |
| Lo abierto que está por delante | `ABIERTO` |
| Alto del cuello | `0.19` |
| Lo que se abre el cuello | `0.085` |
| Color del forro | `FORRO = util.mat("...", (rojo, verde, azul))`, con valores de 0 a 1 |

**Accesorios** (`accesorios.py`)

| Qué quieres cambiar | Dónde se cambia |
|---|---|
| Altura de los cinturones | `banda("Acc_cinturon1", ..., 1.0, ...)` (el 1.0 es la altura en metros) |
| Una cadena | `cadena(nombre, inicio, fin, caída, eslabones, hueso)` |

Para añadir una cadena, copia una línea de `cadena(...)` y cambia los números.

**Pose** (`pose.py`): `girar("hueso", "eje", math.radians(grados))`. Por ejemplo, para bajar más el brazo izquierdo, sube el 72.

**Espada** (`espada.py`)

| Qué quieres cambiar | Dónde se cambia |
|---|---|
| Largo | `LARGO` |
| Ancho | `0.085` en `ancho()` |
| Tamaño de los pinchos | `0.055` |
| Separación de los pinchos | `paso` |

## Retocar a mano (sin scripts)

Las piezas que hagas a mano se pierden si vuelves a ejecutar su script, porque el script las rehace. Cuando algo te guste, deja de usar el script de esa parte.

**Seleccionar**
- Clic sobre una pieza.
- Para ver qué pieza es, mira la lista de arriba a la derecha.

**Mover, girar y escalar**
- Mover: G.
- Girar: R.
- Escalar: S.
- Después de la tecla, pulsa X, Y o Z para hacerlo en un solo eje.
- Clic para aceptar. Clic derecho o Esc para cancelar.

**Editar la forma**
1. Con la pieza seleccionada, pulsa **Tab** para entrar en modo edición.
2. Pulsa 1, 2 o 3 para elegir puntos, aristas o caras.
3. Con G, R y S mueves lo que hayas elegido.
4. E extruye: saca caras nuevas de las que tienes elegidas.
5. Vuelve a pulsar **Tab** para salir.

**Pintar sobre la textura**
1. Selecciona `Body` y pasa a la pestaña **Texture Paint**.
2. Pinta directamente sobre el modelo.
3. Guarda la imagen: menú **Image → Save**.

**Moverte por la vista**
- Girar: rueda del ratón pulsada.
- Desplazar: Mayús + rueda.
- Zoom: girar la rueda.
- Vista de frente, de lado y desde arriba: teclado numérico 1, 3 y 7.

**Deshacer**: Ctrl+Z.

**Guardar**: Ctrl+S.

## Antes de subirlo al repositorio

El `.blend` guarda por dentro la carpeta donde se guardó, y esa ruta lleva tu nombre de usuario de Windows. No lo subas sin limpiar esto antes.
