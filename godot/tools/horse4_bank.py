"""Pack the integrated Horse4 and reviewed motion into a shared, runtime-sized GLB."""
from pathlib import Path
import copy,sys,struct,json,io
import numpy as np
from PIL import Image,ImageFile
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial.transform import Rotation as R
ImageFile.LOAD_TRUNCATED_IMAGES=True
H=Path.home()/'models/pipeline/horse4'
C=H/'estudio-cola-gravedad/final'
D=Path(sys.argv[1]) if len(sys.argv)>1 else Path('assets/horse4')
D.mkdir(parents=True,exist_ok=True);(D/'coats').mkdir(exist_ok=True)
class GLB:
 def __init__(self,p):
  b=p.read_bytes();n=struct.unpack_from('<I',b,12)[0];self.g=json.loads(b[20:20+n]);self.raw=b[28+n:];self.nodes={n['name']:i for i,n in enumerate(self.g['nodes'])}
 def acc(self,i):
  a=self.g['accessors'][i];dt=np.dtype({5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]);k={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1,'MAT4':16}[a['type']]
  if 'bufferView' not in a:q=np.zeros((a['count'],k),dt)
  else:
   v=self.g['bufferViews'][a['bufferView']];q=np.ndarray((a['count'],k),dtype=dt,buffer=self.raw,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',k*dt.itemsize),dt.itemsize)).copy()
  if 'sparse' in a:
   s=a['sparse'];i=s['indices'];v=s['values'];iv=self.g['bufferViews'][i['bufferView']];vv=self.g['bufferViews'][v['bufferView']]
   idx=np.frombuffer(self.raw,dtype={5121:'u1',5123:'<u2',5125:'<u4'}[i['componentType']],offset=iv.get('byteOffset',0)+i.get('byteOffset',0),count=s['count'])
   q[idx]=np.frombuffer(self.raw,dtype=dt,offset=vv.get('byteOffset',0)+v.get('byteOffset',0),count=s['count']*k).reshape(-1,k)
  return q
 def img(self,idx):
  image=self.g['images'][idx];w=self.g['bufferViews'][image['bufferView']];o=w.get('byteOffset',0);return Image.open(io.BytesIO(self.raw[o:o+w['byteLength']])).copy()
 def coat(self):
  p=self.g['meshes'][self.g['nodes'][self.nodes['Horse']]['mesh']]['primitives'][0]
  mt=self.g['materials'][p['material']]['pbrMetallicRoughness']; t=self.g['textures'][mt['baseColorTexture']['index']]
  h=next(m for m in self.g['meshes'] if m.get('name')=='Mane')['primitives'][0]['material']
  hair=self.g['materials'][h]['pbrMetallicRoughness'].get('baseColorFactor',[1,1,1,1])
  return self.img(t['source']),hair
G=GLB(C/'Horse4-Castano.glb');g=copy.deepcopy(G.g);g.pop('animations',None);g['bufferViews']=[];g['accessors']=[];g['images']=[];g['textures']=[];g['samplers']=copy.deepcopy(G.g['samplers']); B=bytearray()
def view(b,t=None):
 B.extend(b'\0'*(-len(B)%4));o=len(B);B.extend(b);r=dict(buffer=0,byteOffset=o,byteLength=len(b))
 if t:r['target']=t
 g['bufferViews'].append(r);return len(g['bufferViews'])-1
def put(a,ct,ty,target=None,bounds=False,normalized=False):
 d=np.asarray(a,dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[ct])
 z=dict(bufferView=view(d.tobytes(),target),componentType=ct,count=len(d),type=ty)
 if bounds:z.update(min=np.atleast_1d(d.min(0)).tolist(),max=np.atleast_1d(d.max(0)).tolist())
 if normalized:z['normalized']=True
 g['accessors'].append(z);return len(g['accessors'])-1
def morph(a):
 x=np.asarray(a,dtype='<f4');ids=np.flatnonzero(np.max(abs(x),axis=1)>1.e-7)
 d=dict(componentType=5126,count=len(x),type='VEC3')
 if not len(ids):d['bufferView']=view(x.tobytes())
 else:
  dv=x[ids];d.update(sparse=dict(count=len(ids),indices=dict(bufferView=view(ids.astype('<u2' if len(x)<65536 else '<u4').tobytes()),componentType=5123 if len(x)<65536 else 5125),values=dict(bufferView=view(dv.tobytes()))),min=np.minimum(dv.min(0),0).tolist(),max=np.maximum(dv.max(0),0).tolist())
 g['accessors'].append(d);return len(g['accessors'])-1
rng=np.random.default_rng(42)
# Closed fine fibers decimated by whole strand connectivity so no skinning
# or silhouette holes at the tail dock coverage layer.
trim={'Mane':.21,'Tail':.28,'Tail_Dock_Hair':.32,'Mane_Crest_Fibers':.26,'Mane_Poll_Hair':.42}
hair_n=0
skin=G.g['skins'][0]
for m,m0 in zip(g['meshes'],G.g['meshes']):
 name=m.get('name')
 if name in ['Lower rounded lip','Upper rounded lip','Tongue']:
  m.pop('weights',None)
  m.pop('extras',None)
 for p,p0 in zip(m['primitives'],m0['primitives']):
  f=G.acc(p0['indices']).reshape(-1,3)
  n=G.g['accessors'][p0['attributes']['POSITION']]['count'];ix=np.arange(n)
  if name in trim:
   e0=f.ravel();e1=np.roll(f,1,axis=1).ravel()
   k,co=connected_components(coo_matrix((np.ones(len(e0)),(e0,e1)),shape=(n,n)).tocsr(),directed=False)
   P=G.acc(p0['attributes']['POSITION']); sz=np.bincount(co,minlength=k)
   keep=rng.random(k)<trim[name]
   # Keep larger contour-designing locks; preserve fine strokes by seeded sampling.
   keep|=sz>=112
   f=f[keep[co[f[:,0]]]]
   ix,re=np.unique(f.reshape(-1),return_inverse=True);f=re.reshape(-1,3)
   hair_n+=len(f)
  for a,aid in p0['attributes'].items():
   rec=G.g['accessors'][aid];vv=G.acc(aid)[ix];ct=rec['componentType']
   if a=='JOINTS_0' and np.max(vv)<256:ct=5121
   p['attributes'][a]=put(vv,ct,rec['type'],34962,a=='POSITION',rec.get('normalized',False))
  p['indices']=put(f.reshape(-1),5123 if len(ix)<65536 else 5125,'SCALAR',34963)
  # Downsample the expensive jump deformation targets with linear interpolation.
  tt=p0.get('targets')
  if tt and name=='Horse':
   inds=list(range(0,len(tt),3))
   if inds[-1]!=len(tt)-1:inds.append(len(tt)-1)
   p['targets']=[{a:morph(G.acc(v)[ix]) for a,v in tt[k].items() if a=='POSITION'} for k in inds]
  else:p.pop('targets',None)
 if name=='Horse':
  m['weights']=[m0['weights'][i] for i in inds]
  if 'extras' in m:m['extras']['targetNames']=[m0['extras'].get('targetNames',['']*len(tt))[i] for i in inds]
print('runtime hair triangles',hair_n,'jump deformation bank',len(inds))
for skin,orig in zip(g['skins'],G.g['skins']):
 skin['inverseBindMatrices']=put(G.acc(orig['inverseBindMatrices']),5126,'MAT4')
# Only embed texture data actually used by runtime materials; preserve PNG
# normals and use compact JPEG for diffuse maps with no alpha channel.
tex_map={}
def texture(idx):
 if idx in tex_map:return tex_map[idx]
 t0=G.g['textures'][idx];s=t0['source'];i=G.g['images'][s];p=G.img(s);p.thumbnail((1536,1536),Image.Resampling.LANCZOS)
 out=io.BytesIO(); name=i.get('name','texture')
 is_rgb=('albedo' in name.lower() or 'coat' in name.lower()) and p.mode=='RGB'
 p.save(out,'JPEG',quality=91,subsampling=0,optimize=True) if is_rgb else p.save(out,'PNG',compress_level=4)
 im=dict(name=name,mimeType='image/jpeg' if is_rgb else 'image/png',bufferView=view(out.getvalue()))
 g['images'].append(im);t=copy.deepcopy(t0);t['source']=len(g['images'])-1
 g['textures'].append(t);tex_map[idx]=len(g['textures'])-1;return tex_map[idx]
def mats(n):
 if isinstance(n,dict):
  for key,val in n.items():
   if 'Texture' in key and isinstance(val,dict) and 'index' in val:val['index']=texture(val['index'])
   else:mats(val)
 elif isinstance(n,list):
  for v in n:mats(v)
mats(g['materials'])
# Normalize source clips onto the same rest shapes by name. Root motion
# stays in the simulation. Keep the approved positional correction morph
# curve on Jump; nonmatching gait mesh morphs are not transferred.
body0=G.nodes['Horse']; sr=G.nodes['root']; maxlen=len(g['meshes'][G.g['nodes'][body0]['mesh']]['weights'])
plan=[(C/'Horse4-Castano.glb','jump_forward','jump'),*( (H/'estudio-acabado-realista/clips'/k,orig,dest) for k,orig,dest in [
 ('01-Walk.glb','walk','walk'),('02-Trot.glb','Trot','trot'),('03-Canter.glb','Canter','canter'),('04-Gallop.glb','Galope completo · esternón estabilizado','gallop'),('07-Rear.glb','rear','rear')])]
anim=[]
def add(clip,target,path,t,v):
 q=put(t,5126,'SCALAR',bounds=True)
 a=put(v,5126,{'rotation':'VEC4','translation':'VEC3','scale':'VEC3','weights':'SCALAR'}[path])
 clip['channels'].append(dict(target=dict(node=target,path=path),sampler=len(clip['samplers'])))
 clip['samplers'].append(dict(input=q,output=a,interpolation='LINEAR'))
for src,a0,name in plan:
 Q=G if src==C/'Horse4-Castano.glb' else GLB(src)
 orig=next(a for a in Q.g['animations'] if a['name']==a0)
 clip=dict(name=name,samplers=[],channels=[])
 for ch in orig['channels']:
  ni=ch['target']['node']; path=ch['target']['path']; key=Q.g['nodes'][ni]['name']
  if key not in G.nodes or path not in ('rotation','translation','weights') or key=='root':continue
  if path=='weights' and not (key=='Horse' and name=='jump'):continue
  s=orig['samplers'][ch['sampler']];t=Q.acc(s['input'])[:,0];v=Q.acc(s['output'])
  if path=='weights':
   q=v.reshape(len(t),-1)
   # Split each omitted morph target linearly between nearest retained shapes.
   v=np.zeros((len(t),len(inds)),np.float32)
   for i in range(q.shape[1]):
    b=int(np.searchsorted(inds,i));a=max(0,b-1)
    if a==b:v[:,a]+=q[:,i]
    else:
     w=(i-inds[a])/(inds[b]-inds[a]);v[:,a]+=q[:,i]*(1-w);v[:,b]+=q[:,i]*w
   v=v.reshape(-1)
  elif path=='rotation':
   qa=np.array(Q.g['nodes'][ni].get('rotation',[0,0,0,1]));qb=np.array(G.g['nodes'][G.nodes[key]].get('rotation',[0,0,0,1]))
   if np.linalg.norm(qa-qb)>1e-5:v=(R.from_quat(qb)*R.from_quat(qa).inv()*R.from_quat(v)).as_quat()
   for k in range(1,len(v)):
    if v[k]@v[k-1]<0:v[k]*=-1
  elif path=='translation':
   qa=np.array(Q.g['nodes'][ni].get('translation',[0,0,0]));qb=np.array(G.g['nodes'][G.nodes[key]].get('translation',[0,0,0]));v=v-qa+qb
  add(clip,G.nodes[key],path,t,v)
 # Reset the body corrective bank between unlike clips.
 if name!='jump':
  v=np.zeros((2,maxlen),np.float32);v[:,0]=1
  add(clip,body0,'weights',np.array([0.,max(np.asarray(Q.acc(s['input'])).max() for s in orig['samplers'])]),v.ravel())
 anim.append(clip)
 print('clip',name,len(clip['channels']))
# Preserve a natural neutral skin pose without moving the actor or seat.
idle=dict(name='idle',samplers=[],channels=[])
tt=np.array([0.,1.0])
for j0 in G.g['skins'][0]['joints']:
 n=G.g['nodes'][j0]
 if 'rotation' in n:add(idle,j0,'rotation',tt,np.tile(n['rotation'],(2,1)))
 if 'translation' in n and n['name']!='root':add(idle,j0,'translation',tt,np.tile(n['translation'],(2,1)))
w=np.zeros((2,maxlen));w[:,0]=1
add(idle,body0,'weights',tt,w.reshape(-1));anim.append(idle);g['animations']=anim
B.extend(b'\0'*(-len(B)%4));g['buffers']=[dict(byteLength=len(B))]
j=json.dumps(g,separators=(',',':'),ensure_ascii=False).encode();j+=b' '*(-len(j)%4)
(D/'Horse4-runtime.glb').write_bytes(struct.pack('<III',0x46546c67,2,28+len(j)+len(B))+struct.pack('<II',len(j),0x4e4f534a)+j+struct.pack('<II',len(B),0x004e4942)+B)
coats=[]
for k in ['Castano','Marfil','Obsidiana','Palomino','Bahia','Dapple','Ruano','Tambor']:
 q=GLB(C/('Horse4-'+k+'.glb'));p,h=q.coat();p=p.convert('RGB');p.thumbnail((1280,1280),Image.Resampling.LANCZOS);p.save(D/'coats'/f'{k}.webp','WEBP',quality=88,method=4)
 coats.append(dict(id=k,hair=h))
(D/'coats.json').write_text(json.dumps(coats))
print('shared model bytes', (D/'Horse4-runtime.glb').stat().st_size, 'coats',len(coats))
