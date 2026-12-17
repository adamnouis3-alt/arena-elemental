"""Pinta la cara del elfo (ojos, pestañas, cejas, labios, rubor) sobre una copia de su textura, por posiciones 3D de la
malla original (sin fotos). Uso, desde godot/:  python3 tools/paint_elf_face.py <face_mesh.json de dump_elf_face.gd>"""
import json, sys
import numpy as np
from PIL import Image

SRC, DST = 'assets/elf_hero/elfo_elf_albedo.jpg', 'assets/elf_hero/elfo_face_albedo.jpg'
d = json.load(open(sys.argv[1]))
V, UV, IX = np.array(d['v']), np.array(d['uv']), np.array(d['ix']).reshape(-1, 3)
tex = np.array(Image.open(SRC).convert('RGB')).astype(float)
H, W = tex.shape[:2]

pos = np.full((H, W, 3), np.nan)  # posición 3D de cada píxel de la cara
for t in IX:
    p = V[t]
    if p[:, 1].max() < 1.62 or p[:, 1].min() > 1.86 or p[:, 2].max() < 0.02:
        continue
    q = UV[t] * [W, H]
    x0, y0 = np.floor(q.min(0) - 1).astype(int)
    x1, y1 = np.ceil(q.max(0) + 1).astype(int)
    xs, ys = np.meshgrid(np.arange(max(x0, 0), min(x1, W)), np.arange(max(y0, 0), min(y1, H)))
    a, b, c = q
    den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(den) < 1e-9:
        continue
    px, py = xs + 0.5, ys + 0.5
    l0 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / den
    l1 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / den
    l2 = 1 - l0 - l1
    m = (l0 > -0.03) & (l1 > -0.03) & (l2 > -0.03)
    pos[ys[m], xs[m]] = l0[m, None] * p[0] + l1[m, None] * p[1] + l2[m, None] * p[2]

on = np.isfinite(pos[:, :, 0]) & (np.nan_to_num(pos[:, :, 2]) > 0.05)
P = pos[on]
C = tex[on].copy()
x, y = P[:, 0], P[:, 1]
ax = np.abs(x)
lum = lambda c: c @ [0.30, 0.59, 0.11]
rng = np.random.default_rng(7)
smooth = lambda e0, e1, v: np.clip((v - e0) / (e1 - e0), 0, 1) ** 2 * (3 - 2 * np.clip((v - e0) / (e1 - e0), 0, 1))


def blend(colour, alpha, keep=0.0):
    """mezcla `colour` con peso `alpha`; keep: cuánto conserva la luz y sombra de debajo"""
    global C
    t = np.broadcast_to(np.array(colour, float), C.shape)
    if keep:
        under = alpha > alpha.max() * 0.4
        base = max(40.0, float(np.mean(lum(C[under])))) if alpha.max() > 0 else 255.0
        t = t * (1 - keep + keep * lum(C) / base)[:, None]
    C = C + (t - C) * alpha[:, None]


def gauss(cx, cy, rx, ry):
    return np.exp(-(((ax - cx) / rx) ** 2 + ((y - cy) / ry) ** 2))


def line(points, widths):
    """distancia relativa (0 en el centro de la línea, 1 en su borde) y posición a lo largo (0..1)"""
    best, along = np.full(len(x), 9.0), np.zeros(len(x))
    n = len(points) - 1
    for i in range(n):
        a, b = np.array(points[i]), np.array(points[i + 1])
        ab = b - a
        u = np.clip(((ax - a[0]) * ab[0] + (y - a[1]) * ab[1]) / (ab @ ab), 0, 1)
        dist = np.hypot(ax - a[0] - ab[0] * u, y - a[1] - ab[1] * u)
        r = dist / (widths[i] + (widths[i + 1] - widths[i]) * u)
        take = r < best
        best[take], along[take] = r[take], (i + u[take]) / n
    return best, along


# piel: un punto más cálida, con color en pómulos, punta de la nariz y barbilla
C = C * [1.035, 1.0, 0.975]
blend([196, 112, 100], 0.16 * gauss(0.045, 1.733, 0.018, 0.013), 0.8)
blend([190, 110, 100], 0.10 * gauss(0.0, 1.727, 0.009, 0.008), 0.8)
blend([186, 112, 102], 0.08 * gauss(0.0, 1.668, 0.016, 0.010), 0.8)

# alrededor de los ojos: piel limpia (fuera el dibujo viejo), con un pliegue y una sombra suaves
for sx in (-1, 1):
    rn = np.hypot((ax - 0.0365) / 0.0235, (y - 1.7762) / np.where(y < 1.7762, 0.0210, 0.0140))  # hacia abajo llega más: bajo el ojo quedaban pliegues viejos
    half = np.sign(x) == sx
    ring = half & (rn > 0.95) & (rn < 1.45) & (lum(C) > np.percentile(lum(C), 35)) & (y < 1.7840)
    A = np.stack([np.ones(len(x)), ax - 0.0365, y - 1.776], 1)
    coef = np.linalg.lstsq(A[ring], C[ring], rcond=None)[0]
    skin = A @ coef
    grain = rng.normal(0.0, 2.2, len(x))[:, None]
    al = (half * (1 - smooth(0.62, 1.12, rn)) * (1 - smooth(1.7815, 1.7865, y)))[:, None]
    C = C + (np.clip(skin + grain, 0, 255) - C) * al
# los mismos contornos calcados que LID_UP/LID_DOWN de scripts/game/elf_face.gd
u = np.clip((ax - 0.0193) / 0.0328, 0, 1)
ks = np.linspace(0, 1, 13)
top = np.interp(u, ks, [1.7717, 1.7751, 1.7769, 1.7782, 1.7790, 1.7796, 1.7799, 1.7799, 1.7797, 1.7793, 1.7787, 1.7777, 1.7767])
bot = np.interp(u, ks, [1.7717, 1.7719, 1.7722, 1.7720, 1.7717, 1.7715, 1.7714, 1.7716, 1.7720, 1.7727, 1.7739, 1.7755, 1.7767])
bow = np.clip(4 * u * (1 - u), 0, None)
span = smooth(0.0185, 0.024, ax) * (1 - smooth(0.050, 0.057, ax))
blend([138, 108, 98], 0.55 * np.exp(-((y - np.interp(u, ks, [1.7763, 1.7780, 1.7802, 1.7815, 1.7825, 1.7832, 1.7835, 1.7836, 1.7835, 1.7831, 1.7823, 1.7811, 1.7800])) / 0.0007) ** 2) * span, 0.7)  # pliegue del párpado
blend([166, 134, 122], 0.28 * np.exp(-((y - (top + 0.0017)) / 0.0016) ** 2) * span, 0.8)  # párpado de arriba
blend([150, 104, 96], 0.22 * gauss(0.021, 1.781, 0.007, 0.006), 0.8)  # hueco junto a la nariz
blend([226, 190, 172], 0.20 * np.exp(-((y - (bot - 0.0014)) / 0.0008) ** 2) * span, 0.5)  # luz en el párpado de abajo
blend([150, 122, 112], 0.16 * np.exp(-((y - (bot - 0.0042)) / 0.0013) ** 2) * span, 0.8)  # surco de debajo
blend([150, 122, 112], 0.6 * np.exp(-((y - bot) / 0.0006) ** 2) * span, 0.6)  # borde de abajo

# pestañas: la línea del párpado de arriba, con el rabillo hacia fuera, y una muy fina abajo
r, u = line([(0.0192, 1.7732), (0.0270, 1.7782), (0.0372, 1.7803), (0.0465, 1.7803), (0.0535, 1.7777), (0.0575, 1.7772)],
            [0.0003, 0.0006, 0.0008, 0.0009, 0.0008, 0.0002])
blend([70, 48, 42], 0.55 * (1 - smooth(0.55, 1.25, r)))
r, u = line([(0.0220, 1.7720), (0.0372, 1.7712), (0.0520, 1.7740)], [0.0002, 0.0005, 0.0005])
blend([110, 80, 72], 0.22 * (1 - smooth(0.4, 1.3, r)))

# las cejas son las suyas: aquí no se tocan (los pelos van como geometría, elf_face.gd _brow)


out = tex.copy()
out[on] = np.clip(C, 0, 255)
changed = on.copy()
for _ in range(3):  # margen alrededor de las islas de UV, para que no se vean costuras
    for ax_, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
        near = np.roll(changed, s, ax_) & ~changed & ~np.isfinite(pos[:, :, 0])
        out[near] = np.roll(out, s, ax_)[near]
        changed |= near
Image.fromarray(out.astype(np.uint8)).save(DST, quality=95)
# el mapa de normales, plano alrededor de los ojos (allí manda la malla alisada)
nimg = Image.open('assets/elf_hero/elfo_elf_normal.png').convert('RGB')
N = np.array(nimg.resize((W, H)), np.float64)
rn = np.hypot((ax - 0.0365) / 0.0235, (y - 1.7762) / 0.0140)
flat = (1 - smooth(0.75, 1.25, rn))[:, None]
n = N[on]
N[on] = n + (np.array([128.0, 128.0, 255.0]) - n) * flat
Image.fromarray(N.astype(np.uint8)).save('assets/elf_hero/elfo_face_normal.png')
# la cara sin retocar lleva solo lo de los ojos: el mismo trabajo de párpados sobre la textura original
C = np.array(Image.open(SRC).convert('RGB'), np.float64)[on]
# alrededor de los ojos: piel limpia (fuera el dibujo viejo), con un pliegue y una sombra suaves
for sx in (-1, 1):
    rn = np.hypot((ax - 0.0365) / 0.0235, (y - 1.7762) / np.where(y < 1.7762, 0.0210, 0.0140))  # hacia abajo llega más: bajo el ojo quedaban pliegues viejos
    half = np.sign(x) == sx
    ring = half & (rn > 0.95) & (rn < 1.45) & (lum(C) > np.percentile(lum(C), 35)) & (y < 1.7840)
    A = np.stack([np.ones(len(x)), ax - 0.0365, y - 1.776], 1)
    coef = np.linalg.lstsq(A[ring], C[ring], rcond=None)[0]
    skin = A @ coef
    grain = rng.normal(0.0, 2.2, len(x))[:, None]
    al = (half * (1 - smooth(0.62, 1.12, rn)) * (1 - smooth(1.7815, 1.7865, y)))[:, None]
    C = C + (np.clip(skin + grain, 0, 255) - C) * al
# los mismos contornos calcados que LID_UP/LID_DOWN de scripts/game/elf_face.gd
u = np.clip((ax - 0.0193) / 0.0328, 0, 1)
ks = np.linspace(0, 1, 13)
top = np.interp(u, ks, [1.7717, 1.7751, 1.7769, 1.7782, 1.7790, 1.7796, 1.7799, 1.7799, 1.7797, 1.7793, 1.7787, 1.7777, 1.7767])
bot = np.interp(u, ks, [1.7717, 1.7719, 1.7722, 1.7720, 1.7717, 1.7715, 1.7714, 1.7716, 1.7720, 1.7727, 1.7739, 1.7755, 1.7767])
bow = np.clip(4 * u * (1 - u), 0, None)
span = smooth(0.0185, 0.024, ax) * (1 - smooth(0.050, 0.057, ax))
blend([138, 108, 98], 0.55 * np.exp(-((y - np.interp(u, ks, [1.7763, 1.7780, 1.7802, 1.7815, 1.7825, 1.7832, 1.7835, 1.7836, 1.7835, 1.7831, 1.7823, 1.7811, 1.7800])) / 0.0007) ** 2) * span, 0.7)  # pliegue del párpado
blend([166, 134, 122], 0.28 * np.exp(-((y - (top + 0.0017)) / 0.0016) ** 2) * span, 0.8)  # párpado de arriba
blend([150, 104, 96], 0.22 * gauss(0.021, 1.781, 0.007, 0.006), 0.8)  # hueco junto a la nariz
blend([226, 190, 172], 0.20 * np.exp(-((y - (bot - 0.0014)) / 0.0008) ** 2) * span, 0.5)  # luz en el párpado de abajo
blend([150, 122, 112], 0.16 * np.exp(-((y - (bot - 0.0042)) / 0.0013) ** 2) * span, 0.8)  # surco de debajo
blend([150, 122, 112], 0.6 * np.exp(-((y - bot) / 0.0006) ** 2) * span, 0.6)  # borde de abajo

eyes = np.array(Image.open(SRC).convert('RGB'), np.float64)
eyes[on] = np.clip(C, 0, 255)
Image.fromarray(eyes.astype(np.uint8)).save('assets/elf_hero/elfo_eyes_albedo.jpg', quality=95)
print('escrito', DST, on.sum(), 'píxeles de cara')
