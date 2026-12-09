# Paints the horse's coats from scratch, texel by texel, into assets/caballo/caballo_coats.png: nothing is
# taken from the AI texture (its light, shadow and colour were baked into it). Every texel knows where it is
# on the horse (position, normal and region rasterised from the baked hide), so the paint is made of:
#   regions   coat, mane and tail hair, black points, socks, star or blaze, muzzle, eye rims, hooves, each
#             with a ragged, hair-like edge
#   grain     short coat hair lying along the body, long strands down the mane and tail
#   form      occlusion and creases baked from the mesh (tools/blender/horse_maps.py), nothing else
#   coat      lighter belly, darker topline, dapples on the grey
# Usage: ./godot-check --script res://tools/dump_horse_paint.gd -- horse.json
#        ~/models/TRELLIS/.venv/bin/python tools/blender/horse_paint.py horse.json <maps dir with ao.png cav.png> assets/caballo [coat ...]
import sys, os, json, numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

src, maps, out_dir = sys.argv[1:4]
only = sys.argv[4:]
D = json.load(open(src))
N = 2048   # painted at this size, saved at half
V = np.array(D['v']); NRM = np.array(D['n']); UV = np.array(D['uv']); TAG = np.array(D['tag'])
IDX = np.array(D['idx']).reshape(-1, 3)
LM = {k: np.array(v) for k, v in D['lm'].items()}

# ---------------------------------------------------------------- the hide, per texel
attr = np.concatenate([V, NRM, TAG], 1)
buf = np.zeros((N, N, attr.shape[1])); cover = np.zeros((N, N), bool)
P = UV * N - 0.5
for tri in IDX:
    a, b, c = P[tri]
    x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1
    x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
    x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, N - 1), min(y1, N - 1)
    if x1 < x0 or y1 < y0: continue
    xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
    den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(den) < 1e-12: continue
    w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
    w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
    w2 = 1 - w0 - w1
    m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)   # a hair over the edge: no gaps at the seams
    if not m.any(): continue
    w = np.stack([w0[m], w1[m], w2[m]], 1)
    buf[ys[m], xs[m]] = w @ attr[tri]
    cover[ys[m], xs[m]] = True
# texels outside every triangle take their nearest painted neighbour's place on the horse (mip bleed)
near = ndi.distance_transform_edt(~cover, return_distances=False, return_indices=True)
buf = buf[near[0], near[1]]
X, Y, Z = buf[..., 0], buf[..., 1], buf[..., 2]
POS = buf[..., 0:3]
NY = buf[..., 4] / np.maximum(np.linalg.norm(buf[..., 3:6], axis=2), 1e-6)
HAIR, LEG = buf[..., 6], buf[..., 7]
LEGI = np.round(buf[..., 8] * 4).astype(int)

def grey(name):
    return np.asarray(Image.open(os.path.join(maps, name)).convert('L').resize((N, N), Image.LANCZOS)).astype(float) / 255
AO = grey('ao.png')
cav = grey('cav.png')
# the baked maps run out at the edges of the UV islands (the topline is one): there they read bright and the coat
# showed a pale rim. Texels within a few pixels of an island's edge take their values from the interior.
_inner = ndi.binary_erosion(cover, iterations=7)
_fill = ndi.distance_transform_edt(~_inner, return_distances=False, return_indices=True)
AO = AO[_fill[0], _fill[1]]
cav = cav[_fill[0], _fill[1]]
def norm_cav(sigma):
    c = ndi.gaussian_filter(cav, sigma); return (c - np.median(c)) / max(c.std(), 1e-4)
CREASE = norm_cav(2.0); MUSCLE = norm_cav(14.0)

def ss(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t)

# ---------------------------------------------------------------- noise in the horse's own space (no seams)
def _hash(i, j, k, seed):
    h = (i * 374761393 + j * 668265263 + k * 2147483647 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0
def noise(p, seed=0):
    f = np.floor(p); t = p - f; t = t * t * (3 - 2 * t)
    i, j, k = (f[..., n].astype(np.int64) for n in range(3))
    r = 0
    for di in (0, 1):
        for dj in (0, 1):
            for dk in (0, 1):
                w = (t[..., 0] if di else 1 - t[..., 0]) * (t[..., 1] if dj else 1 - t[..., 1]) * (t[..., 2] if dk else 1 - t[..., 2])
                r = r + w * _hash(i + di, j + dj, k + dk, seed)
    return r
def streaks(flow, across, along, seed):
    """Noise drawn out along `flow` (unit vectors per texel): `across` and `along` cycles per metre."""
    d = (POS * flow).sum(2, keepdims=True)
    return noise(POS * across - flow * d * (across - along), seed)

def unit(v): return v / np.linalg.norm(v)
# which way the hair lies: down the legs and the hanging hair, down the face, down and back on the neck,
# back along the trunk
head = ss(-1.0, -1.08, Z) * ss(1.25, 1.35, Y)
neck = ss(-0.4, -0.55, Z) * ss(0.95, 1.1, Y) * (1 - head)
down = np.clip(np.maximum(LEG, HAIR), 0, 1)
FLOW = (np.array([0, -0.2, 1.0])[None, None] * (1 - head - neck)[..., None]
        + unit(LM['MUZZLE'] - LM['POLL'])[None, None] * head[..., None]
        + np.array([0, -0.6, 0.8])[None, None] * neck[..., None])
FLOW = FLOW * (1 - down)[..., None] + np.array([0, -1.0, 0])[None, None] * down[..., None]
FLOW = FLOW / np.maximum(np.linalg.norm(FLOW, axis=2, keepdims=True), 1e-6)
DOWN = np.zeros_like(POS); DOWN[..., 1] = -1
COAT_GRAIN = 0.6 * streaks(FLOW, 150, 14, 1) + 0.4 * streaks(FLOW, 60, 6, 2)
STRAND = 0.55 * streaks(DOWN, 110, 3.5, 3) + 0.3 * streaks(DOWN, 45, 2, 4) + 0.15 * streaks(DOWN, 220, 8, 5)
EDGE = noise(POS * 38, 6)          # ragged edges of markings
PATCH = noise(POS * 5, 7)          # slow drift of tone over the coat

# ---------------------------------------------------------------- regions
hair = ss(0.38, 0.62, HAIR + 0.5 * (STRAND - 0.5))
knee = np.where(Z < 0, 0.5, 0.58)
points = LEG * (1 - ss(knee - 0.05, knee + 0.12, Y + 0.09 * (EDGE - 0.5)))
sock_h = 1 - ss(0.22, 0.32, Y + 0.07 * (EDGE - 0.5))
hoof = ss(0.5, 0.8, LEG) * (1 - ss(0.07, 0.085, Y + 0.012 * (EDGE - 0.5))) * (1 - hair)
coronet = ss(0.5, 0.8, LEG) * np.exp(-((Y - 0.088) / 0.012) ** 2) * (1 - hair)
muzzle = 1 - ss(0.08, 0.2, np.linalg.norm(POS - LM['MUZZLE'], axis=2))
lips = 1 - ss(0.03, 0.09, np.linalg.norm(POS - (LM['MUZZLE'] + np.array([0, -0.05, 0.0])), axis=2))
eye = np.minimum(np.linalg.norm(POS - LM['EYE'], axis=2), np.linalg.norm(POS - LM['EYE'] * np.array([-1, 1, 1]), axis=2))
eye_rim = 1 - ss(0.03, 0.075, eye)
face = (Z < -1.1) & (Y > 1.3)
star = np.where(face, 1 - ss(0.035, 0.06, np.linalg.norm(POS - LM['FOREHEAD'], axis=2) + 0.02 * (EDGE - 0.5)), 0)
along = np.clip((LM['FOREHEAD'][1] - Y) / (LM['FOREHEAD'][1] - LM['MUZZLE'][1]), 0, 1)
mid = LM['FOREHEAD'][None, None] + (LM['MUZZLE'] + np.array([0, 0.06, 0]) - LM['FOREHEAD'])[None, None] * along[..., None]
blaze = np.where(face, 1 - ss(0.03, 0.05, np.linalg.norm(POS - mid, axis=2) + 0.014 * (EDGE - 0.5)), 0)
trunk = ss(-0.5, -0.3, Z) * ss(0.75, 0.9, Y) * (1 - LEG) * (1 - hair)
rs = np.random.RandomState(7)
spots = rs.uniform([-0.4, 0.7, -0.6], [0.4, 1.7, 0.9], (5200, 3))
f1 = cKDTree(spots).query(POS.reshape(-1, 3))[0].reshape(N, N)
dapple = (1 - ss(0.018, 0.05, f1)) * trunk * ss(0.2, -0.5, NY)          # flanks and quarters, not the back

# ---------------------------------------------------------------- form: the mesh's own shape, nothing painted in
occ = 0.50 + 0.55 * np.clip(AO, 0, 1) ** 1.7
form = occ * np.clip(1 + 0.16 * np.clip(CREASE, -3, 0) + 0.05 * np.clip(CREASE, 0, 2), 0.6, 1.1) \
           * np.clip(1 + 0.07 * np.clip(MUSCLE, -2.5, 2.5), 0.8, 1.2)
form = form / np.percentile(form, 95)

def mix(a, b, t): return a * (1 - t[..., None]) + b * t[..., None]
def col(c): return np.array(c, float)[None, None]
WHITE = col(D['white_hair'])

# ---------------------------------------------------------------- anatomy, painted: the same muscles horse_mesh.gd raises
AP = np.stack([np.abs(X), Y, Z], 2)
def blob(c, r):
    return np.exp(-(((AP - np.array(c)) / np.array(r)) ** 2).sum(2) * 1.2)
skin_ = (1 - ss(0.3, 0.6, HAIR))
LIGHT = sum(k * blob(c, r) for c, r, k in (
    ((0.21, 1.24, -0.52), (0.13, 0.19, 0.15), 1.0), ((0.20, 1.02, -0.66), (0.11, 0.11, 0.11), 0.7), ((0.10, 0.99, -0.74), (0.06, 0.12, 0.09), 0.6),
    ((0.18, 0.82, -0.60), (0.08, 0.13, 0.08), 0.7), ((0.21, 1.30, 0.50), (0.15, 0.16, 0.18), 1.0), ((0.19, 0.94, 0.60), (0.11, 0.14, 0.11), 0.7),
    ((0.13, 1.56, -0.74), (0.08, 0.14, 0.12), 0.8), ((0.23, 1.14, 0.0), (0.10, 0.13, 0.35), 0.55), ((0.10, 1.60, -1.10), (0.05, 0.07, 0.07), 0.7),
    ((0.0, 1.66, -1.22), (0.035, 0.12, 0.08), 0.6))) * skin_
SHADE = sum(k * blob(c, r) for c, r, k in (
    ((0.21, 1.12, -0.33), (0.045, 0.22, 0.045), 1.0), ((0.0, 0.97, -0.77), (0.022, 0.13, 0.09), 0.8), ((0.23, 1.05, 0.40), (0.05, 0.19, 0.045), 0.9),
    ((0.11, 1.42, -0.72), (0.08, 0.035, 0.09), 0.8), ((0.13, 0.92, -0.47), (0.11, 0.05, 0.09), 0.7), ((0.14, 0.94, 0.42), (0.11, 0.06, 0.08), 0.7),
    ((0.09, 1.50, -1.20), (0.045, 0.05, 0.05), 0.7), ((0.10, 1.775, -1.12), (0.035, 0.025, 0.035), 0.8), ((0.17, 1.33, -0.42), (0.1, 0.03, 0.12), 0.45))) * skin_
# the cannon bone and the tendon behind it, with the dark groove between them
LEGC = np.array([(-0.137, -0.562), (0.135, -0.561), (-0.129, 0.589), (0.132, 0.595)])
dz = Z - LEGC[np.clip(LEGI, 0, 3), 1]
cannon = ss(0.5, 0.8, LEG) * skin_ * ss(0.20, 0.27, Y) * (1 - ss(0.44, 0.52, Y))
groove = cannon * np.exp(-((dz - 0.018) / 0.008) ** 2)
tendon = cannon * (np.exp(-((dz - 0.042) / 0.011) ** 2) + 0.7 * np.exp(-((dz + 0.030) / 0.014) ** 2))
knees = ss(0.5, 0.8, LEG) * skin_ * np.exp(-((Y - 0.55) / 0.04) ** 2) * ss(0.0, -0.035, dz)
# ears, whisker dots, the soft rim of skin round the eye
EARS = ss(1.845, 1.87, Y) * ss(-1.0, -1.06, Z) * ss(0.028, 0.05, np.abs(X)) * skin_
ring = np.exp(-((eye - 0.062) / 0.016) ** 2)
wh = cKDTree(rs.uniform([-0.1, 1.28, -1.34], [0.1, 1.40, -1.22], (260, 3))).query(POS.reshape(-1, 3))[0].reshape(N, N)
whisk = (1 - ss(0.0035, 0.0065, wh)) * (1 - ss(0.07, 0.11, np.linalg.norm(POS - LM['MUZZLE'], axis=2)))

def paint(name):
    S = D['coats'][name]
    live = name != 'sombra'
    base = col(S['coat']) * np.ones((N, N, 1))
    # the living coat: tone drifts, lighter under the belly and inside the legs, darker along the topline
    tone = 1 + 0.10 * (PATCH - 0.5) + 0.10 * ss(0.1, -0.7, NY) * (1 - ss(0.9, 1.25, Y)) - 0.10 * ss(0.5, 0.95, NY) * trunk
    c = base * tone[..., None]
    if live:
        gain = {'bay': 1.34, 'chestnut': 1.20, 'black': 1.9, 'grey': 1.12}.get(name, 1.0)
        c = c * gain
        warm = c * np.array([1.30, 1.22, 1.05]) + 0.025
        if name == 'black': warm = c * np.array([1.7, 1.7, 1.95]) + 0.07   # a cool sheen on the muscles: black has to read in the toon light
        c = mix(c, warm, np.clip(LIGHT, 0, 1) * (0.75 if name not in ('white', 'black') else (0.3 if name == 'white' else 1.0)))
        c = mix(c, c * np.array([0.52, 0.48, 0.55]), np.clip(SHADE, 0, 1) * (0.8 if name != 'white' else 0.4))
        if name != 'grey':
            c = mix(c, c * 1.30 + 0.015, dapple * 0.62)
    if name == 'grey':
        c = mix(c, c * 1.35 + 0.05, dapple * 0.8)
    if S.get('points') is not None:
        soft = LEG * (1 - ss(knee - 0.16, knee + 0.26, Y + 0.09 * (EDGE - 0.5))) if live else points
        pt = np.array(S['points'], float)
        if live and name == 'bay': pt = np.array([0.165, 0.105, 0.075])
        c = mix(c, col(pt), soft)
    for k in S.get('socks', []):
        c = mix(c, WHITE, (LEGI == k) * ss(0.4, 0.7, LEG) * sock_h)
    mz = np.array(S['muzzle'], float)
    if live and name != 'white': mz = mz * 0.7 + np.array([0.16, 0.12, 0.11])
    c = mix(c, col(mz), muzzle)
    c = mix(c, c * 0.72, lips * 0.8)
    c = mix(c, c * 0.5, eye_rim * (0.35 if live else 0.7))
    if S.get('face') == 'star': c = mix(c, WHITE, star)
    if S.get('face') == 'blaze': c = mix(c, WHITE, blaze)
    if live:
        c = mix(c, c * 1.55 + 0.03, np.clip(tendon, 0, 1) * 0.55 + knees * 0.6)
        c = mix(c, c * 0.45, groove * 0.75)
        c = mix(c, c * 1.5 + 0.08, ring * 0.6)
        c = mix(c, c * 0.35, EARS * ss(0.35, 0.8, noise(POS * 22, 12)) * 0.0 + EARS * ss(1.93, 1.96, Y) * 0.8)
        c = mix(c, col([0.52, 0.37, 0.31]), EARS * ss(0.2, 0.75, -buf[..., 5]) * (1 - ss(1.92, 1.95, Y)) * 0.6)
        c = mix(c, c * 0.35, whisk * 0.8)
    c = c * (1 + (0.62 if live else 0.16) * (COAT_GRAIN - 0.5))[..., None]
    if live:
        c = c * (1 + 0.20 * (streaks(FLOW, 22, 3, 21) - 0.5) * (1 - hair))[..., None]      # swirls and sheen that follow the lie of the coat
    # mane and tail: strands, darker in their depth, a little worn and lighter toward the tips
    h = col(S['hair']) * (0.72 + 0.62 * STRAND)[..., None] * (0.75 + 0.35 * np.clip(AO, 0, 1) ** 1.5)[..., None]
    c = mix(c, h, hair)
    # hooves: horn (pale under a white sock), growth rings, the dark coronet above
    pale = np.zeros((N, N))
    for k in S.get('socks', []): pale = np.maximum(pale, (LEGI == k).astype(float))
    horn = mix(col([0.10, 0.09, 0.08]) * np.ones((N, N, 1)), col([0.44, 0.38, 0.31]) * np.ones((N, N, 1)), pale)
    horn = horn * (0.8 + 0.3 * streaks(DOWN, 90, 6, 8) + 0.05 * np.sin(Y * 520))[..., None]
    c = mix(c, c * 0.6, coronet * (1 - pale) * 0.7)
    c = mix(c, horn, hoof)
    t = np.clip(form, 0, 1)[..., None]
    tint = np.array([0.90, 0.93, 1.0]) * (1 - t) + np.array([1.03, 1.0, 0.95]) * t      # cool shadows, warm lights
    rgb = np.clip(c * form[..., None] * tint, 0, 1)
    print('painted', name, flush=True)
    return Image.fromarray((rgb * 255).astype(np.uint8), 'RGB').resize((N // 2, N // 2), Image.LANCZOS)

# one atlas, a tile per coat in scheme order, COLS across (horse_mesh.gd PAINT_COLS): the coat's mesh
# carries the tile in its UVs, so every horse shares one material
COLS = 3
names = D['order']
T = N // 2
path = os.path.join(out_dir, 'caballo_coats.png')
rows = (len(names) + COLS - 1) // COLS
atlas = Image.open(path).convert('RGB') if only and os.path.exists(path) else Image.new('RGB', (COLS * T, rows * T))
for i, name in enumerate(names):
    if not only or name in only:
        atlas.paste(paint(name), ((i % COLS) * T, (i // COLS) * T))
atlas.save(path)
