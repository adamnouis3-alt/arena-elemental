"""Ropa élfica de la elfa: repinta las texturas de la túnica y el manto de la hechicera (verde bosque con ribetes dorados y
runas de luz cálida en vez del violeta). Uso (desde godot/): python3 tools/sorc_coat_elfica.py
Genera assets/elf_sorc/coats/elfica_{robe,drape}_{albedo,emit}.jpg"""
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
D = "assets/elf_sorc/"
def to_hsv(img):
    return np.asarray(img.convert("HSV"), dtype=np.float32) / 255
def from_hsv(h):
    return Image.fromarray((np.clip(h, 0, 1) * 255 + 0.5).astype(np.uint8), "HSV").convert("RGB")
def albedo(src, dst):
    h = to_hsv(Image.open(D + src))
    H, S, V = h[..., 0], h[..., 1], h[..., 2]
    gold = (H > 0.07) & (H < 0.20) & (S > 0.25)        # los ribetes dorados
    rune = (H > 0.68) & (H < 0.88) & (V > 0.55) & (S > 0.15)  # runas violeta claras
    cloth = ~gold & ~rune
    out = h.copy()
    out[..., 0] = np.where(cloth, 0.40, np.where(rune, 0.12, 0.115))   # verde / oro suave / oro
    out[..., 1] = np.where(cloth, np.clip(S * 0.6 + 0.10, 0, 0.46), np.where(rune, 0.30, np.clip(S * 0.7, 0, 0.78)))
    out[..., 2] = np.where(cloth, np.clip(V * 2.0 + 0.05, 0, 0.40), np.where(rune, 1.0, np.clip(V * 1.35 + 0.1, 0, 1.0)))
    from_hsv(out).save(D + "coats/" + dst, quality=92)
def emit(src, dst):
    e = np.asarray(Image.open(D + src).convert("RGB"), dtype=np.float32) / 255
    l = e.max(axis=2) * 0.8  # la runa se queda como luz cálida dorada
    out = np.stack([l * 1.0, l * 0.82, l * 0.42], axis=2)
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(D + "coats/" + dst, quality=92)
albedo("sorceress_robe_albedo.jpg", "elfica_robe_albedo.jpg")
albedo("sorceress_drape_albedo.jpg", "elfica_drape_albedo.jpg")
emit("sorceress_robe_emit.jpg", "elfica_robe_emit.jpg")
emit("sorceress_drape_emit.jpg", "elfica_drape_emit.jpg")
print("listo")
