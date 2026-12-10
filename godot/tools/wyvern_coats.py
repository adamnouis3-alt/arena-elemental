#!/usr/bin/env python3
"""Colores del wyvern gris: repinta su albedo (escamas y membrana por separado, conservando el detalle).
Uso (desde godot/): python3 tools/wyvern_coats.py  -> assets/wyvern_gris/capas/<nombre>.jpg"""
import numpy as np
from PIL import Image

D = "assets/wyvern_gris/"
# nombre: escamas (sombra, medio, luz), membrana (sombra, medio, luz)
COATS = {
    "negro":  (((4, 4, 6), (26, 26, 32), (104, 100, 106)), ((14, 3, 6), (74, 14, 24), (150, 40, 48))),
    "blanco": (((86, 100, 122), (182, 196, 212), (250, 252, 255)), ((78, 108, 148), (140, 178, 212), (214, 238, 255))),
}
PIVOT = (0.0, 0.24, 0.72)  # luminancia de la original que cae en sombra / medio / luz


def ramp(lum, cols):
    return np.stack([np.interp(lum, PIVOT, [c[i] for c in cols]) for i in range(3)], axis=-1)


img = np.asarray(Image.open(D + "wyvern_gris_wyvern_albedo.jpg").convert("RGB"), dtype=np.float32) / 255.0
r, g, b = img[..., 0], img[..., 1], img[..., 2]
lum = 0.299 * r + 0.587 * g + 0.114 * b
# membrana = morado (rojo por encima del verde); las escamas son gris azulado (verde >= rojo)
mem = np.clip(((r - g) / (img.max(axis=-1) + 1e-3) + 0.02) / 0.14, 0.0, 1.0)[..., None]
used = np.clip(lum / 0.03, 0.0, 1.0)[..., None]  # el fondo negro del atlas se queda negro
for name, (scales, membrane) in COATS.items():
    out = ramp(lum, scales) * (1.0 - mem) + ramp(lum, membrane) * mem
    Image.fromarray((out * used).clip(0, 255).astype(np.uint8)).save(D + "capas/%s.jpg" % name, quality=92)
    print(name)
