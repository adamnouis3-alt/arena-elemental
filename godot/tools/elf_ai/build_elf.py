## AI elf body onto the game's elf rig. Usage (TRELLIS venv python):
##   build_elf.py <ai.glb> <rig.gltf> <out_dir> <out_name> [--drop NodeName ...]
## Keeps the rig's skeleton, clips and props; moves the joints to fit the AI body (arms rotated rigidly into
## its A-pose), recomputes the inverse bind matrices, shifts every translation key by its joint's rest change
## (so the clips keep their motion with the new limb lengths), weights the body to the bones, and writes
## <out_name>.gltf + .bin + .png. The body node keeps the name `<rig>_Hide`.
import sys, os, json, copy, struct
import numpy as np
import trimesh
from PIL import Image

args = sys.argv[1:]
# --tight: brazos pegados a un abrigo largo; cilindros del brazo y de la mano más estrechos
tight = '--tight' in args
args = [a for a in args if a != '--tight']
drop = []
if '--drop' in args:
    i = args.index('--drop'); drop = args[i + 1:]; args = args[:i]
ai_path, rig_path, out_dir, out_name = args
os.makedirs(out_dir, exist_ok=True)
rig_dir = os.path.dirname(rig_path)
G = json.load(open(rig_path))
old_bin = open(os.path.join(rig_dir, G['buffers'][0]['uri']), 'rb').read()
names = [n.get('name', '') for n in G['nodes']]
NI = {n: i for i, n in enumerate(names)}

CT = {5126: ('f', 4), 5125: ('I', 4), 5123: ('H', 2), 5121: ('B', 1)}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}

def read_acc(i):
    a = G['accessors'][i]; bv = G['bufferViews'][a['bufferView']]
    fmt, sz = CT[a['componentType']]; n = NC[a['type']]
    off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride', sz * n)
    out = np.zeros((a['count'], n), np.float64)
    for k in range(a['count']):
        out[k] = struct.unpack_from('<' + fmt * n, old_bin, off + k * stride)
    return out

# ---------------------------------------------------------------- transforms
def q2m(q):
    x, y, z, w = q
    return np.array([[1 - 2*(y*y+z*z), 2*(x*y - z*w), 2*(x*z + y*w)],
                     [2*(x*y + z*w), 1 - 2*(x*x+z*z), 2*(y*z - x*w)],
                     [2*(x*z - y*w), 2*(y*z + x*w), 1 - 2*(x*x+y*y)]])

def m2q(m):
    t = np.trace(m)
    if t > 0:
        s = np.sqrt(t + 1.0) * 2; w = 0.25 * s
        x = (m[2,1] - m[1,2]) / s; y = (m[0,2] - m[2,0]) / s; z = (m[1,0] - m[0,1]) / s
    elif m[0,0] > m[1,1] and m[0,0] > m[2,2]:
        s = np.sqrt(1.0 + m[0,0] - m[1,1] - m[2,2]) * 2
        w = (m[2,1] - m[1,2]) / s; x = 0.25 * s; y = (m[0,1] + m[1,0]) / s; z = (m[0,2] + m[2,0]) / s
    elif m[1,1] > m[2,2]:
        s = np.sqrt(1.0 + m[1,1] - m[0,0] - m[2,2]) * 2
        w = (m[0,2] - m[2,0]) / s; x = (m[0,1] + m[1,0]) / s; y = 0.25 * s; z = (m[1,2] + m[2,1]) / s
    else:
        s = np.sqrt(1.0 + m[2,2] - m[0,0] - m[1,1]) * 2
        w = (m[1,0] - m[0,1]) / s; x = (m[0,2] + m[2,0]) / s; y = (m[1,2] + m[2,1]) / s; z = 0.25 * s
    q = np.array([x, y, z, w]); return q / np.linalg.norm(q)

def trs(n):
    M = np.eye(4)
    R = q2m(n.get('rotation', [0, 0, 0, 1])); S = np.diag(n.get('scale', [1, 1, 1]))
    M[:3, :3] = R @ S; M[:3, 3] = n.get('translation', [0, 0, 0]); return M

parent = {}
for i, n in enumerate(G['nodes']):
    for c in n.get('children', []): parent[c] = i

def world(i, local):
    M = local[i]
    while i in parent:
        i = parent[i]; M = local[i] @ M
    return M

local_old = [trs(n) for n in G['nodes']]
skin = G['skins'][0]
joints = skin['joints']
jn = [names[j] for j in joints]
W_old = {names[j]: world(j, local_old) for j in joints}
head_old = {k: W_old[k][:3, 3].copy() for k in jn}
def yaxis(k): return W_old[k][:3, 1] / np.linalg.norm(W_old[k][:3, 1])

# ---------------------------------------------------------------- the AI body
sc = trimesh.load(ai_path)
mesh = list(sc.geometry.values())[0] if hasattr(sc, 'geometry') else sc
V = np.array(mesh.vertices, np.float64)
F = np.array(mesh.faces, np.int64)
UV = np.array(mesh.visual.uv, np.float64)
tex = mesh.visual.material.baseColorTexture
# stand it on the ground, centred, as tall as the old body (hair and ears included)
hide_top = 0.0
for i, n in enumerate(G['nodes']):
    if names[i].endswith('_Hide'):
        mi = G['meshes'][n['mesh']]
        for p in mi['primitives']:
            hide_top = max(hide_top, G['accessors'][p['attributes']['POSITION']]['max'][1])
H = hide_top if hide_top > 0 else 1.86
lo, hi = V.min(0), V.max(0)
s = H / (hi[1] - lo[1])
V = (V - np.array([(lo[0] + hi[0]) / 2, lo[1], 0])) * s
r = H / 1.858 # height ratio to the old rig
# front to back: the legs' middle at knee height where the old shins were (the hair down the back would
# drag a whole-body centre backwards)
kn = (np.abs(V[:, 1] - head_old['Shin.L'][1] * r) < 0.03) & (np.abs(V[:, 0]) < 0.22)
V[:, 2] -= (np.percentile(V[kn, 2], 10) + np.percentile(V[kn, 2], 90)) / 2 - head_old['Shin.L'][2]

# welded index: TRELLIS splits the hide along its texture seams
key = np.round(V * 4000).astype(np.int64)
_, weld, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
inv = inv.reshape(-1)
canon = weld[inv]
nv = len(V)

# ---------------------------------------------------------------- landmarks -> joints
def slab(y, half=0.02, mask=None):
    m = np.abs(V[:, 1] - y) < half
    return m if mask is None else m & mask

head_new = {}
for k in jn:
    head_new[k] = head_old[k] * np.array([1, r, 1]) # heights by ratio; x / z refined below
# spine: the old rig's line (the body is placed by its legs above)
head_new['Root'] = np.zeros(3)
# legs: each joint at the middle of its leg's slice
for side, sg in [('L', 1), ('R', -1)]:
    for k in ['Thigh', 'Shin', 'Foot']:
        y = head_new[k + '.' + side][1]
        m = slab(y, 0.025, (sg * V[:, 0] > 0.015) & (sg * V[:, 0] < 0.2))
        if m.sum() > 10:
            pts = V[m]
            head_new[k + '.' + side][0] = (np.percentile(pts[:, 0], 10) + np.percentile(pts[:, 0], 90)) / 2
            head_new[k + '.' + side][2] = (np.percentile(pts[:, 2], 10) + np.percentile(pts[:, 2], 90)) / 2
hip_y = head_new['Pelvis'][1]
# arms: a line through the arm's vertices; shoulder where it meets the shoulder width, wrist a hand short of the tip
arm_info = {}
for side, sg in [('L', 1), ('R', -1)]:
    m = (sg * V[:, 0] > 0.19 * r) & (V[:, 1] > 0.4 * H) & (V[:, 1] < 0.84 * H)
    pts = V[m]
    c = pts.mean(0)
    u, sv, vt = np.linalg.svd(pts - c)
    d = vt[0] * np.sign(vt[0][0] * sg)
    t = (pts - c) @ d
    tip = c + d * t.max()
    t_sh = (0.15 * r * sg - c[0]) / d[0]
    sh = c + d * t_sh
    sh[1] = max(sh[1], head_new['UpperArm.' + side][1] - 0.04)
    wrist = tip - d * 0.17 * r
    if tight: # brazos caídos junto a un abrigo: hombro y muñeca a la altura de la referencia, x medida en el corte
        sh = head_new['UpperArm.' + side].copy(); sh[0] = 0.17 * r * sg
        wy = head_old['Hand.' + side][1] * r + 0.04
        sl = V[(np.abs(V[:, 1] - wy) < 0.03) & (sg * V[:, 0] > 0.15)]
        wrist = np.array([np.median(sl[:, 0]), wy, np.median(sl[:, 2])])
        d = (wrist - sh) / np.linalg.norm(wrist - sh)
        tip = wrist + d * 0.17 * r
    elbow = sh + (wrist - sh) * 0.47
    head_new['UpperArm.' + side] = sh
    head_new['Forearm.' + side] = elbow
    head_new['Hand.' + side] = wrist
    arm_info[side] = (sh, d, tip)

# ---------------------------------------------------------------- new bind frames
TAIL = {'Pelvis': 'Chest', 'Chest': 'Neck', 'Neck': 'Head', 'UpperArm.L': 'Forearm.L', 'Forearm.L': 'Hand.L',
        'UpperArm.R': 'Forearm.R', 'Forearm.R': 'Hand.R', 'Thigh.L': 'Shin.L', 'Shin.L': 'Foot.L',
        'Thigh.R': 'Shin.R', 'Shin.R': 'Foot.R'}
def arc(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    v = np.cross(a, b); c = np.dot(a, b)
    if np.linalg.norm(v) < 1e-9: return np.eye(3)
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K * (1 / (1 + c))
delta = {}
for k in jn:
    if k in TAIL:
        delta[k] = arc(head_old[TAIL[k]] - head_old[k], head_new[TAIL[k]] - head_new[k])
for k in jn: # leaves follow their parent's turn
    if k not in delta:
        p = names[parent[NI[k]]]
        delta[k] = delta.get(p, np.eye(3))
for k in ['Pelvis', 'Chest', 'Neck', 'Head', 'Hair', 'Hem', 'Root']: # the trunk keeps its frames
    delta[k] = np.eye(3)
W_new = {}
for k in jn:
    M = np.eye(4); M[:3, :3] = delta[k] @ W_old[k][:3, :3]; M[:3, 3] = head_new[k]
    W_new[k] = M
# Hair and Hem ride their parent rigidly (same offset in the parent's frame)
for k in ['Hair', 'Hem']:
    p = names[parent[NI[k]]]
    W_new[k] = W_new[p] @ np.linalg.inv(W_old[p]) @ W_old[k]
    head_new[k] = W_new[k][:3, 3]

local_new = [m.copy() for m in local_old]
for j in joints:
    k = names[j]
    pw = np.eye(4)
    if j in parent:
        pj = parent[j]
        pw = W_new[names[pj]] if names[pj] in W_new else world(pj, local_old)
    local_new[j] = np.linalg.inv(pw) @ W_new[k]

# ---------------------------------------------------------------- weights
segs = {}
for k in jn:
    h = head_new[k]
    if k in TAIL: t = head_new[TAIL[k]]
    elif k == 'Head': t = h + np.array([0, 0.22 * r, 0])
    elif k.startswith('Hand'): t = arm_info[k[-1]][2]
    elif k.startswith('Foot'): t = h + W_new[k][:3, 1] * 0.2 * r
    else: t = h + W_new[k][:3, 1] * 0.08
    segs[k] = (h, t)
def segdist(P, a, b):
    ab = b - a; t = np.clip(((P - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1), t
D = {k: segdist(V, *segs[k])[0] for k in jn}
bone_ids = {k: i for i, k in enumerate(jn)}
allow = {k: np.ones(nv, bool) for k in jn}
x, y, z = V[:, 0], V[:, 1], V[:, 2]
knee_y = head_new['Shin.L'][1]
hand_zone = {}
neck_y = head_new['Neck'][1]
for side, sg in [('L', 1), ('R', -1)]:
    sh, d, tip = arm_info[side]
    along = (V - sh) @ d
    off = np.linalg.norm((V - sh) - along[:, None] * d, axis=1)
    ar, hr = (0.06, 0.1) if tight else (0.085, 0.22)
    on_arm = (sg * x > 0.1 * r) & (along > -0.03) & (off < ar * r) & (y < neck_y) & (y > tip[1] - 0.03 * r)
    # la mano abierta (dedos separados) cae fuera del cilindro del brazo: todo lo que pasa de la muñeca es mano
    aw = (head_new['Hand.' + side] - sh) @ d
    hand_zone[side] = (sg * x > sg * head_new['Hand.' + side][0] - 0.1 * r) & (along > aw - 0.02 * r) & (off < hr * r) & (y < neck_y) & (y > tip[1] - 0.03 * r)
    on_arm = on_arm | hand_zone[side]
    for k in ['UpperArm', 'Forearm', 'Hand']:
        allow[k + '.' + side] = on_arm
    on_leg = (sg * x > -0.01) & (y < hip_y + 0.04)
    for k in ['Thigh', 'Shin', 'Foot']:
        allow[k + '.' + side] = on_leg
for k in ['Pelvis', 'Chest', 'Neck', 'Head']:
    allow[k] = y > knee_y + 0.05
allow['Hair'][:] = False
allow['Root'][:] = False
allow['Hem'][:] = False
arm_any = allow['UpperArm.L'] | allow['UpperArm.R']
for k in ['Pelvis', 'Chest', 'Neck', 'Head']:
    allow[k] &= ~arm_any | (y > neck_y) # an arm vertex belongs to the arm
Wt = np.zeros((nv, len(jn)))
for k in jn:
    w = 1.0 / np.maximum(D[k], 0.012) ** 4
    Wt[:, bone_ids[k]] = np.where(allow[k], w, 0.0)
# above the neck: the head alone
headm = y > head_new['Head'][1] + 0.02 * r
Wt[headm] = 0; Wt[headm, bone_ids['Head']] = 1
handm = np.zeros(nv, bool)
for side in ['L', 'R']:
    sh, d, tip = arm_info[side]
    hm = hand_zone[side] & (((V - sh) @ d) > ((head_new['Hand.' + side] - sh) @ d) + 0.03 * r)
    Wt[hm] = 0; Wt[hm, bone_ids['Hand.' + side]] = 1
    handm |= hm
    if os.environ.get('DBG'): print('hand', side, int(hand_zone[side].sum()), int(hm.sum()), 'wrist', head_new['Hand.' + side], 'tip', tip)
# a skirt hanging clear of the thighs also follows the pelvis
for side in ['L', 'R']:
    th = bone_ids['Thigh.' + side]
    cloth = (Wt[:, th] > 0) & (D['Thigh.' + side] > 0.085 * r) & (y > knee_y)
    Wt[cloth, bone_ids['Pelvis']] += Wt[cloth].sum(1) * 0.6
empty = Wt.sum(1) == 0
Wt[empty, bone_ids['Chest']] = 1
Wt /= Wt.sum(1, keepdims=True)
# smooth along the welded surface, every seam copy sharing its canonical vertex's weights
Wc = Wt[weld].copy()
nu = len(weld)
E = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
E = inv[E]
E = E[E[:, 0] != E[:, 1]]
E = np.unique(np.sort(E, 1), axis=0)
deg = np.bincount(E.ravel(), minlength=nu).astype(np.float64)
locked = (headm | handm)[weld]
for _ in range(4):
    acc = np.zeros_like(Wc)
    np.add.at(acc, E[:, 0], Wc[E[:, 1]]); np.add.at(acc, E[:, 1], Wc[E[:, 0]])
    nb = acc / np.maximum(deg, 1)[:, None]
    new = 0.5 * Wc + 0.5 * nb
    new[deg == 0] = Wc[deg == 0]
    new[locked] = Wc[locked]
    Wc = new
Wt = Wc[inv]
if os.environ.get('DBG'):
    for lo, hi in [(0, 0.3), (0.3, 0.5), (0.5, 0.65), (0.65, 0.85)]:
        m = (y > lo * H) & (y < hi * H)
        tot = Wt[m].sum(0); print('band', lo, hi, m.sum(), {jn[i]: round(float(tot[i] / m.sum()), 3) for i in np.argsort(-tot)[:6]})
order = np.argsort(-Wt, 1)[:, :4]
J4 = order.astype(np.uint16)
W4 = np.take_along_axis(Wt, order, 1)
W4 /= W4.sum(1, keepdims=True)
# smooth normals on the welded surface
fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
Nc = np.zeros((nu, 3))
for k in range(3): np.add.at(Nc, inv[F[:, k]], fn)
Nc /= np.maximum(np.linalg.norm(Nc, axis=1, keepdims=True), 1e-12)
N = Nc[inv]

# ---------------------------------------------------------------- write
G2 = copy.deepcopy(G)
blob = bytearray()
def add_view(data, target=None):
    while len(blob) % 4: blob.append(0)
    off = len(blob); blob.extend(data)
    v = {'buffer': 1, 'byteOffset': off, 'byteLength': len(data)}
    if target: v['target'] = target
    G2['bufferViews'].append(v); return len(G2['bufferViews']) - 1
def add_acc(arr, ctype, typ, target=None, minmax=False):
    fmt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[ctype]
    a = np.ascontiguousarray(arr, fmt)
    bv = add_view(a.tobytes(), target)
    acc = {'bufferView': bv, 'componentType': ctype, 'count': len(a), 'type': typ}
    if minmax:
        acc['min'] = a.min(0).tolist(); acc['max'] = a.max(0).tolist()
    G2['accessors'].append(acc); return len(G2['accessors']) - 1
pos_a = add_acc(V, 5126, 'VEC3', 34962, True)
nrm_a = add_acc(N, 5126, 'VEC3', 34962)
uv_a = add_acc(UV * np.array([1, -1]) + np.array([0, 1]), 5126, 'VEC2', 34962)
j_a = add_acc(J4, 5123, 'VEC4', 34962)
w_a = add_acc(W4, 5126, 'VEC4', 34962)
i_a = add_acc(F.reshape(-1), 5125, 'SCALAR', 34963)
img_name = out_name + '.png'
Image.fromarray(np.array(tex.convert('RGB'))).save(os.path.join(out_dir, img_name))
G2.setdefault('images', []).append({'uri': img_name})
G2.setdefault('samplers', []).append({'magFilter': 9729, 'minFilter': 9987})
G2.setdefault('textures', []).append({'sampler': len(G2['samplers']) - 1, 'source': len(G2['images']) - 1})
G2['materials'].append({'name': 'Elf_AI', 'doubleSided': True,
                        'pbrMetallicRoughness': {'baseColorTexture': {'index': len(G2['textures']) - 1},
                                                 'metallicFactor': 0.0, 'roughnessFactor': 0.85}})
G2['meshes'].append({'name': out_name + '_body', 'primitives': [{
    'attributes': {'POSITION': pos_a, 'NORMAL': nrm_a, 'TEXCOORD_0': uv_a, 'JOINTS_0': j_a, 'WEIGHTS_0': w_a},
    'indices': i_a, 'material': len(G2['materials']) - 1}]})
body_mesh = len(G2['meshes']) - 1
# the skeleton's new rest and bind
for j in joints:
    M = local_new[j]
    t = M[:3, 3]; R = M[:3, :3]
    sc_ = np.linalg.norm(R, axis=0); R = R / sc_
    n = G2['nodes'][j]
    n['translation'] = t.tolist(); n['rotation'] = m2q(R).tolist(); n['scale'] = sc_.tolist()
ibm = np.stack([np.linalg.inv(W_new[names[j]]).T.reshape(-1) for j in joints]) # column-major
G2['skins'][0]['inverseBindMatrices'] = add_acc(ibm, 5126, 'MAT4')
# clips: each translation key shifted by its joint's rest change
for a in G2['animations']:
    for ch in a['channels']:
        if ch['target']['path'] != 'translation': continue
        j = ch['target']['node']
        if names[j] not in W_new: continue
        smp = a['samplers'][ch['sampler']]
        keys = read_acc(smp['output'])
        dt = local_new[j][:3, 3] - local_old[j][:3, 3]
        smp['output'] = add_acc(keys + dt, 5126, 'VEC3')
# the body: the old Hide node now shows the AI hide; the old details go; dropped props go
hide_node = next(i for i, nm in enumerate(names) if nm.endswith('_Hide'))
G2['nodes'][hide_node]['mesh'] = body_mesh
gone = [i for i, nm in enumerate(names) if nm.endswith('_Details') or nm in drop]
for n in G2['nodes']:
    if 'children' in n:
        n['children'] = [c for c in n['children'] if c not in gone]
for i in gone: # orphaned: no mesh, so nothing is imported for them
    G2['nodes'][i].pop('mesh', None); G2['nodes'][i].pop('skin', None)
bin0 = out_name + '_rig.bin'
bin1 = out_name + '.bin'
open(os.path.join(out_dir, bin0), 'wb').write(old_bin)
open(os.path.join(out_dir, bin1), 'wb').write(bytes(blob))
G2['buffers'] = [{'uri': bin0, 'byteLength': len(old_bin)}, {'uri': bin1, 'byteLength': len(blob)}]
G2['asset']['generator'] = 'arena-elemental build_elf.py (TRELLIS body on the elf rig)'
json.dump(G2, open(os.path.join(out_dir, out_name + '.gltf'), 'w'), indent=1)
print('built', out_name, 'verts', nv, 'welded', nu, 'height', round(H, 3))
for k in jn:
    print(' ', k, np.round(head_old[k], 3), '->', np.round(head_new[k], 3))
