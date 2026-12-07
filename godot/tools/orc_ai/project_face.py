# Proyecta la cara de la imagen de referencia (ojos, boca, flequillo, orejas) sobre la parte frontal visible de la
# cabeza de un elfo de IA ya construido (build_elf.py). Los triángulos frontales de la cabeza pasan a una segunda
# primitiva con UV planares sobre un recorte de la referencia (ampliado), material "Elf_AI_Face".
# Uso: project_face.py <model.gltf> <ref.png> [--skin RRGGBB] [--debug out.png]
# (copia para orcos de tools/elf_ai/project_face.py: material Orc_AI_Face, la piel recoloreada como el cuerpo)
import sys, os, json, struct
import numpy as np
from PIL import Image, ImageFilter

args = sys.argv[1:]
dbg = None
skin_hex = None
if '--skin' in args:
    i = args.index('--skin'); skin_hex = args[i + 1]; del args[i:i + 2]
if '--debug' in args:
    i = args.index('--debug'); dbg = args[i + 1]; del args[i:i + 2]
gl_path, ref_path = args[:2]
d = os.path.dirname(gl_path)
G = json.load(open(gl_path))
bins = [bytearray(open(os.path.join(d, b['uri']), 'rb').read()) for b in G['buffers']]
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}

def acc(i):
    a = G['accessors'][i]; bv = G['bufferViews'][a['bufferView']]
    n = NC[a['type']]
    return np.frombuffer(bytes(bins[bv['buffer']]), CT[a['componentType']], count=a['count'] * n,
                         offset=bv.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(a['count'], n)

def add(arr, ctype, typ, target=None, minmax=False):
    b = 1 if len(bins) > 1 else 0
    while len(bins[b]) % 4: bins[b].append(0)
    off = len(bins[b]); raw = arr.tobytes(); bins[b] += raw
    bv = {'buffer': b, 'byteOffset': off, 'byteLength': len(raw)}
    if target: bv['target'] = target
    G['bufferViews'].append(bv)
    a = {'bufferView': len(G['bufferViews']) - 1, 'componentType': ctype, 'count': len(arr), 'type': typ}
    if minmax: a['min'] = arr.min(0).tolist(); a['max'] = arr.max(0).tolist()
    G['accessors'].append(a)
    return len(G['accessors']) - 1

# la malla del cuerpo de IA (la que tiene UV) y su piel
mi = next(i for i, m in enumerate(G['meshes']) if m['name'].endswith('_body'))
mesh = G['meshes'][mi]
if len(mesh['primitives']) > 1:
    sys.exit('ya proyectada: reconstruye con build_elf.py primero')
prim = mesh['primitives'][0]
V = acc(prim['attributes']['POSITION']).astype(np.float64)
F = acc(prim['indices']).reshape(-1, 3).astype(np.int64)
node = next(n for n in G['nodes'] if n.get('mesh') == mi)
skin = G['skins'][node['skin']]
ibm = acc(skin['inverseBindMatrices']).reshape(-1, 4, 4)
jn = [G['nodes'][j]['name'] for j in skin['joints']]
def joint(nm):
    m = np.linalg.inv(ibm[jn.index(nm)].T)  # glTF por columnas
    return m[:3, 3]
neck_y = joint('Neck')[1]; head_y = joint('Head')[1]

# ---- referencia: máscara del personaje sobre fondo liso
im = Image.open(ref_path).convert('RGB')
A = np.asarray(im).astype(np.float64)
bg = np.median(np.concatenate([A[:4].reshape(-1, 3), A[-4:].reshape(-1, 3), A[:, :4].reshape(-1, 3), A[:, -4:].reshape(-1, 3)]), 0)
mask = np.abs(A - bg).max(2) > 18
# pelo blanco o plateado sobre fondo claro: cerrar huecos y rellenar el interior del personaje
import scipy.ndimage as ndi
mask = ndi.binary_fill_holes(ndi.binary_closing(mask, np.ones((9, 9)), iterations=2))
ys, xs = np.nonzero(mask)
# ---- rasterizador ortográfico frontal (x→u, y→v), con profundidad z (mayor = más cerca)
def raster(scale, ox, oy, W, H, want_depth=False):
    P = np.stack([V[:, 0] * scale + ox, -V[:, 1] * scale + oy, V[:, 2]], 1)
    sil = np.zeros((H, W), bool)
    zb = np.full((H, W), -1e9)
    tid = np.full((H, W), -1)
    for t, (a, b, c) in enumerate(F):
        pa, pb, pc = P[a], P[b], P[c]
        x0 = int(max(0, np.floor(min(pa[0], pb[0], pc[0])))); x1 = int(min(W - 1, np.ceil(max(pa[0], pb[0], pc[0]))))
        y0 = int(max(0, np.floor(min(pa[1], pb[1], pc[1])))); y1 = int(min(H - 1, np.ceil(max(pa[1], pb[1], pc[1]))))
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (pb[1] - pc[1]) * (pa[0] - pc[0]) + (pc[0] - pb[0]) * (pa[1] - pc[1])
        if abs(den) < 1e-12: continue
        w0 = ((pb[1] - pc[1]) * (gx - pc[0]) + (pc[0] - pb[0]) * (gy - pc[1])) / den
        w1 = ((pc[1] - pa[1]) * (gx - pc[0]) + (pa[0] - pc[0]) * (gy - pc[1])) / den
        w2 = 1 - w0 - w1
        ins = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not ins.any(): continue
        sub = sil[y0:y1 + 1, x0:x1 + 1]; sub |= ins
        if want_depth:
            z = w0 * pa[2] + w1 * pb[2] + w2 * pc[2]
            zs = zb[y0:y1 + 1, x0:x1 + 1]; ts = tid[y0:y1 + 1, x0:x1 + 1]
            upd = ins & (z > zs)
            zs[upd] = z[upd]; ts[upd] = t
    return (sil, zb, tid) if want_depth else sil

# 1) todo el cuerpo: cajas
mx0, mx1 = V[:, 0].min(), V[:, 0].max(); my0, my1 = V[:, 1].min(), V[:, 1].max()
s0 = (ys.max() - ys.min()) / (my1 - my0)
ox0 = (xs.min() + xs.max()) / 2 - (mx0 + mx1) / 2 * s0
oy0 = ys.max() + my0 * s0
# 2) la cabeza: busca escala y desplazamiento que mejor casan las siluetas por encima del cuello
Hh, Ww = mask.shape
top = int(oy0 - my1 * s0) - 10
bot = int(oy0 - neck_y * s0) + 5
win = (slice(max(0, top), bot), slice(0, Ww))
F_all = F
headF = F[(V[F, 1].min(1) > neck_y - 0.05)]
F = headF
best = (-1, s0, ox0, oy0)
for ds in np.linspace(0.92, 1.08, 9):
    for dx in np.linspace(-12, 12, 9):
        for dy in np.linspace(-14, 14, 8):
            s = s0 * ds; ox = (ox0 - (xs.min() + xs.max()) / 2) * ds + (xs.min() + xs.max()) / 2 + dx
            oy = (oy0 - ys.max()) * ds + ys.max() + dy
            sil = raster(s, ox, oy, Ww, Hh)[win]
            m = mask[win]
            iou = (sil & m).sum() / max(1, (sil | m).sum())
            if iou > best[0]: best = (iou, s, ox, oy)
iou, s, ox, oy = best
print('head silhouette IoU %.3f scale %.1f px/m' % (iou, s))
# fino
for it in range(2):
    for ds in np.linspace(0.98, 1.02, 5):
        for dx in np.linspace(-3, 3, 5):
            for dy in np.linspace(-3, 3, 5):
                s2 = s * ds; ox2 = ox + dx + (ox - (xs.min() + xs.max()) / 2) * (ds - 1); oy2 = oy + dy + (oy - ys.max()) * (ds - 1)
                sil = raster(s2, ox2, oy2, Ww, Hh)[win]
                m = mask[win]
                v = (sil & m).sum() / max(1, (sil | m).sum())
                if v > best[0]: best = (v, s2, ox2, oy2)
    iou, s, ox, oy = best
print('refined IoU %.3f' % iou)
# 3) triángulos frontales visibles de la cabeza
sil, zb, tid = raster(s, ox, oy, Ww, Hh, True)
vis = np.zeros(len(F), bool)
vis[np.unique(tid[tid >= 0])] = True
n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
front = vis & (n[:, 2] > 0.3) & (V[F, 1].min(1) > neck_y + 0.01)
# un triángulo visible que toca la máscara de fondo (fuera del personaje) no se proyecta
P = np.stack([V[:, 0] * s + ox, -V[:, 1] * s + oy], 1)
cen = P[F].mean(1).astype(int)
cen[:, 0] = np.clip(cen[:, 0], 0, Ww - 1); cen[:, 1] = np.clip(cen[:, 1], 0, Hh - 1)
front &= mask[cen[:, 1], cen[:, 0]]
print('face triangles', int(front.sum()), 'of', len(F), 'head tris')
# 4) recorte de la referencia, ampliado ×3, y UV
fv = np.unique(F[front])
u0, u1 = P[fv, 0].min() - 6, P[fv, 0].max() + 6
v0, v1 = P[fv, 1].min() - 6, P[fv, 1].max() + 6
crop = im.crop((int(u0), int(v0), int(np.ceil(u1)), int(np.ceil(v1))))
K = 3
crop = crop.resize((crop.size[0] * K, crop.size[1] * K), Image.LANCZOS).filter(ImageFilter.UnsharpMask(2, 60, 2))
if skin_hex: # the same recolour as build_orc.py --skin
    tgt = np.array([int(skin_hex[i:i + 2], 16) for i in (0, 2, 4)], np.float64) / 255.0
    hsv = np.array(crop.filter(ImageFilter.MedianFilter(5)).convert('HSV')).astype(np.float64)
    hue = hsv[..., 0] * 360 / 255; sat = hsv[..., 1] / 255; val = hsv[..., 2] / 255
    m = (hue > 44) & (hue < 120) & (sat > 0.15) & (val > 0.1)
    mi = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    mk = np.array(mi.filter(ImageFilter.GaussianBlur(1.5))).astype(np.float64)[..., None] / 255
    fa = np.array(crop).astype(np.float64) / 255
    lum = 0.3 * fa[..., 0] + 0.59 * fa[..., 1] + 0.11 * fa[..., 2]
    shade = np.clip(lum / max(np.median(lum[m]) if m.any() else 0.5, 1e-3), 0.35, 1.45) ** 0.8
    crop = Image.fromarray((np.clip(fa * (1 - mk) + tgt[None, None, :] * shade[..., None] * mk, 0, 1) * 255).astype(np.uint8))
cw, ch = crop.size
UV = np.zeros((len(V), 2), np.float32)
UV[:, 0] = (P[:, 0] - int(u0)) * K / cw
UV[:, 1] = (P[:, 1] - int(v0)) * K / ch
name = os.path.splitext(os.path.basename(gl_path))[0]
tex = name + '_face.png'
crop.save(os.path.join(d, tex))
if dbg:
    o = im.copy().convert('RGB'); px = np.asarray(o).copy()
    px[sil & ~mask] = [255, 0, 0]; px[mask & ~sil] = [0, 0, 255]
    Image.fromarray(px).crop((int(u0) - 80, int(v0) - 60, int(u1) + 80, int(v1) + 60)).resize((600, int(600 * (v1 - v0 + 120) / (u1 - u0 + 160)))).save(dbg)
# 5) glTF: la cabeza frontal en su propia primitiva
headset = set(map(tuple, headF[front]))
keep = np.array([tuple(t) not in headset for t in F_all])
rest_idx = F_all[keep].astype(np.uint32).ravel()
face_idx = headF[front].astype(np.uint32).ravel()
uv_acc = add(UV, 5126, 'VEC2', 34962)
G['images'].append({'uri': tex})
G['textures'].append({'source': len(G['images']) - 1, 'sampler': G['textures'][0].get('sampler', 0)} if 'sampler' in G['textures'][0] else {'source': len(G['images']) - 1})
mat0 = G['materials'][prim['material']]
fm = json.loads(json.dumps(mat0)); fm['name'] = 'Orc_AI_Face'
fm['pbrMetallicRoughness']['baseColorFactor'] = [1.0, 1.0, 1.0, 1.0]
fm['pbrMetallicRoughness']['baseColorTexture'] = {'index': len(G['textures']) - 1}
G['materials'].append(fm)
prim['indices'] = add(rest_idx, 5125, 'SCALAR', 34963)
fprim = {'attributes': dict(prim['attributes']), 'indices': add(face_idx, 5125, 'SCALAR', 34963), 'material': len(G['materials']) - 1}
fprim['attributes']['TEXCOORD_0'] = uv_acc
mesh['primitives'].append(fprim)
for b, raw in zip(G['buffers'], bins):
    b['byteLength'] = len(raw)
for b, raw in zip(G['buffers'], bins):
    open(os.path.join(d, b['uri']), 'wb').write(raw)
json.dump(G, open(gl_path, 'w'), indent=1)
print('wrote', gl_path, tex, crop.size)
