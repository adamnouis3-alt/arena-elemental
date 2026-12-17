# Recorta una lámina de iconos pintados (generada con IA sobre fondo negro liso) en iconos sueltos con transparencia.
# Uso: python3 tools/iconos_ia.py LAMINA.png COLUMNAS FILAS forma1,forma2,... [salida=assets/ui/items]
# Cada celda: el fondo se quita rellenando desde el borde de la celda los píxeles casi negros (así no se borran las
# zonas oscuras dentro del objeto); el canto se suaviza y el objeto se centra en un cuadrado de 128 px.
# Una forma "-" deja esa celda sin usar. ui_kit.gd painted() carga el resultado.
import sys, os
from collections import deque
import numpy as np
from PIL import Image

SIZE = 128
BG = 26      # luminancia por debajo de la cual un píxel unido al borde es fondo
SOFT = 52    # hasta aquí, junto al fondo, el canto es semitransparente
HOLE = 8     # hueco cerrado: luminancia máxima
HOLE_MIN = 300  # y tamaño mínimo en píxeles (las sombras pequeñas del objeto se quedan)


def cut(cell):
    a = np.asarray(cell.convert('RGB')).astype(np.int32)
    lum = (a[..., 0] * 3 + a[..., 1] * 6 + a[..., 2]) // 10
    h, w = lum.shape
    bg = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        q.append((0, x)); q.append((h - 1, x))
    for y in range(h):
        q.append((y, 0)); q.append((y, w - 1))
    while q:
        y, x = q.popleft()
        if bg[y, x] or lum[y, x] > BG:
            continue
        bg[y, x] = True
        if y > 0: q.append((y - 1, x))
        if y < h - 1: q.append((y + 1, x))
        if x > 0: q.append((y, x - 1))
        if x < w - 1: q.append((y, x + 1))
    # huecos cerrados (entre el arco y la cuerda, dentro de una cadena): manchas grandes casi negras sin salida al borde
    seen = bg.copy()
    for y0, x0 in zip(*np.nonzero((lum <= HOLE) & ~bg)):
        if seen[y0, x0]:
            continue
        comp = []
        q = deque([(y0, x0)])
        seen[y0, x0] = True
        while q:
            y, x = q.popleft()
            comp.append((y, x))
            for yy, xx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= yy < h and 0 <= xx < w and not seen[yy, xx] and lum[yy, xx] <= HOLE:
                    seen[yy, xx] = True
                    q.append((yy, xx))
        if len(comp) >= HOLE_MIN:
            ys, xs = zip(*comp)
            bg[list(ys), list(xs)] = True
    alpha = np.where(bg, 0, 255).astype(np.float32)
    # canto: píxel oscuro que toca el fondo → alfa según su luz
    near = np.zeros_like(bg)
    near[1:] |= bg[:-1]; near[:-1] |= bg[1:]; near[:, 1:] |= bg[:, :-1]; near[:, :-1] |= bg[:, 1:]
    edge = near & ~bg & (lum < SOFT)
    alpha[edge] = np.clip((lum[edge] - BG) / (SOFT - BG), 0.15, 1.0) * 255
    rgba = np.dstack([a.astype(np.uint8), alpha.astype(np.uint8)])
    img = Image.fromarray(rgba, 'RGBA')
    ys, xs = np.nonzero(alpha > 10)
    if len(xs) == 0:
        return None
    img = img.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    s = max(img.size)
    sq = Image.new('RGBA', (int(s * 1.08), int(s * 1.08)), (0, 0, 0, 0))
    sq.paste(img, ((sq.width - img.width) // 2, (sq.height - img.height) // 2))
    return sq.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    src, cols, rows, names = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4].split(',')
    out = sys.argv[5] if len(sys.argv) > 5 else 'assets/ui/items'
    os.makedirs(out, exist_ok=True)
    im = Image.open(src)
    cw, ch = im.width / cols, im.height / rows
    for i, n in enumerate(names):
        if n == '-' or i >= cols * rows:
            continue
        r, c = divmod(i, cols)
        ic = cut(im.crop((int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch))))
        if ic is None:
            print('vacía:', n); continue
        ic.save(os.path.join(out, n + '.png'))
        print('ok', n)


main()
