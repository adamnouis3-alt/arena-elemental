"""Atlas de ramilletes para los arbustos del valle (tarjetas con recorte alfa).

Genera assets/flora/arbusto_hojas.png (1024x1024, 2x2 celdas):
  0 ramillete denso verde oscuro   1 brotes claros
  2 ramillete con bayas rojas      3 hojas oliva/secas
Uso: python3 -I tools/gen_bush_leaf_atlas.py
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SS = 2            # supermuestreo
CELL = 512
OUT = Path(__file__).resolve().parent.parent / "assets" / "flora" / "arbusto_hojas.png"

PALETTES = [
    [(46, 74, 34), (58, 92, 40), (38, 62, 30), (70, 102, 46)],
    [(84, 122, 52), (104, 140, 60), (72, 108, 46), (122, 152, 70)],
    [(40, 70, 34), (52, 86, 40), (34, 58, 28), (62, 96, 44)],
    [(98, 104, 52), (120, 118, 60), (84, 90, 44), (136, 124, 66)],
]


def leaf(draw, x, y, ang, length, width, col, rng):
    """Hoja lanceolada con nervio central: polígono con punta y base estrechas."""
    pts_l, pts_r = [], []
    n = 14
    for i in range(n + 1):
        t = i / n
        # perfil: base estrecha, máximo al 40 %, punta aguda
        w = width * math.sin(math.pi * min(1.0, t * 1.05)) ** 0.8 * (1.0 - 0.35 * t)
        w *= 1.0 + 0.06 * math.sin(t * 31.0 + rng.random())  # leve dentado
        px = x + math.cos(ang) * length * t
        py = y + math.sin(ang) * length * t
        nx, ny = -math.sin(ang), math.cos(ang)
        pts_l.append((px + nx * w, py + ny * w))
        pts_r.append((px - nx * w, py - ny * w))
    poly = pts_l + pts_r[::-1]
    shade = 0.82 + 0.36 * rng.random()
    c = tuple(max(0, min(255, int(v * shade))) for v in col)
    draw.polygon(poly, fill=c + (255,))
    # mitad en sombra (pliegue del nervio) y nervio claro
    half = [(x, y)] + pts_l + [(x + math.cos(ang) * length, y + math.sin(ang) * length)]
    dark = tuple(int(v * 0.78) for v in c)
    draw.polygon(half, fill=dark + (255,))
    rib = tuple(min(255, int(v * 1.28 + 10)) for v in c)
    draw.line([(x, y), (x + math.cos(ang) * length * 0.92, y + math.sin(ang) * length * 0.92)],
              fill=rib + (255,), width=max(1, int(width * 0.12)))


def berry(draw, x, y, r, rng):
    base = (150 + int(rng.random() * 40), 18 + int(rng.random() * 14), 34 + int(rng.random() * 16))
    draw.ellipse([x - r, y - r, x + r, y + r], fill=base + (255,))
    draw.ellipse([x - r * 0.75, y - r * 0.2, x + r * 0.8, y + r * 0.95], fill=tuple(int(v * 0.7) for v in base) + (255,))
    draw.ellipse([x - r * 0.5, y - r * 0.6, x - r * 0.05, y - r * 0.15], fill=(240, 170, 170, 255))


def sprig(img, ox, oy, kind, seed):
    rng = random.Random(seed)
    d = ImageDraw.Draw(img)
    S = CELL * SS
    pal = PALETTES[kind]
    bark = (74, 58, 40)
    # tallo principal curvo desde la base hacia arriba, con ramillas laterales
    stems = []
    for s in range(3):
        bx = ox + S * (0.5 + (s - 1) * 0.1)
        by = oy + S * 0.98
        ang = -math.pi / 2 + (s - 1) * 0.42 + rng.uniform(-0.12, 0.12)
        pts = [(bx, by)]
        x, y = bx, by
        segs = 10
        L = S * rng.uniform(0.75, 0.9)
        for i in range(segs):
            ang += rng.uniform(-0.09, 0.09)
            x += math.cos(ang) * L / segs
            y += math.sin(ang) * L / segs
            pts.append((x, y))
        stems.append(pts)
        d.line(pts, fill=bark + (255,), width=int(S * 0.012))
    leaves = []
    for pts in stems:
        for i in range(2, len(pts)):
            x, y = pts[i]
            px, py = pts[i - 1]
            ang = math.atan2(y - py, x - px)
            for side in (-1, 1):
                if rng.random() < 0.15:
                    continue
                la = ang + side * rng.uniform(0.5, 1.05)
                length = S * rng.uniform(0.13, 0.2) * (1.0 - 0.3 * i / len(pts))
                leaves.append((x, y, la, length, length * rng.uniform(0.22, 0.3), rng.choice(pal)))
        # brote terminal
        x, y = pts[-1]
        px, py = pts[-2]
        leaves.append((x, y, math.atan2(y - py, x - px), S * 0.16, S * 0.04, pal[3]))
    # relleno: hojas sueltas para que la tarjeta lea como masa y no como raspa
    for _ in range(38):
        x = ox + S * rng.uniform(0.18, 0.82)
        y = oy + S * rng.uniform(0.12, 0.85)
        leaves.append((x, y, rng.uniform(0, math.tau), S * rng.uniform(0.1, 0.16), S * rng.uniform(0.028, 0.045), rng.choice(pal)))
    rng.shuffle(leaves)
    for l in leaves:
        leaf(d, *l, rng)
    if kind == 2:
        for _ in range(9):
            cx = ox + S * rng.uniform(0.25, 0.75)
            cy = oy + S * rng.uniform(0.2, 0.7)
            for _ in range(rng.randint(3, 6)):
                berry(d, cx + rng.uniform(-1, 1) * S * 0.035, cy + rng.uniform(-1, 1) * S * 0.035, S * rng.uniform(0.016, 0.024), rng)


def main():
    S = CELL * SS
    img = Image.new("RGBA", (2 * S, 2 * S), (0, 0, 0, 0))
    for k in range(4):
        sprig(img, (k % 2) * S, (k // 2) * S, k, 9100 + k * 37)
    img = img.resize((2 * CELL, 2 * CELL), Image.LANCZOS)
    # Sangrado del color bajo el alfa: sin halos negros en los mipmaps.
    rgb = img.convert("RGB")
    alpha = img.getchannel("A")
    mask = alpha.point(lambda a: 255 if a > 8 else 0)
    bleed = rgb.copy()
    for _ in range(8):
        grown = bleed.filter(ImageFilter.MaxFilter(5))
        bleed = Image.composite(bleed, grown, mask)
        mask = mask.filter(ImageFilter.MaxFilter(5))
    out = bleed.convert("RGBA")
    out.putalpha(alpha)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    out.save(OUT)
    print("escrito", OUT, out.size)


if __name__ == "__main__":
    sys.exit(main())
