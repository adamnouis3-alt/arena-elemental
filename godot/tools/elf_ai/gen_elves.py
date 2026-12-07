## TRELLIS, one pipeline load: single-image jobs and a multi-view job. Args: out_dir
import os, sys
sys.path.insert(0, os.getcwd())
os.environ.setdefault('ATTN_BACKEND', 'sdpa')
os.environ.setdefault('SPARSE_ATTN_BACKEND', 'xformers')
os.environ.setdefault('XFORMERS_DISABLED', '1')
os.environ.setdefault('SPCONV_ALGO', 'native')
from PIL import Image
from trellis.pipelines import TrellisImageTo3DPipeline
from trellis.utils import postprocessing_utils
R = '/tmp/claude-1000/s/725813384650/scratchpad/elf/ref/'
out = sys.argv[1]
pipe = TrellisImageTo3DPipeline.from_pretrained("JeffreyXiang/TRELLIS-image-large")
pipe.cuda()
ss = {"steps": 25, "cfg_strength": 7.5}
sl = {"steps": 25, "cfg_strength": 3}
for name in ['warrior', 'archer', 'darkf']:
    o = pipe.run(Image.open(R + name + '.png'), seed=1, formats=["gaussian", "mesh"],
                 sparse_structure_sampler_params=ss, slat_sampler_params=sl)
    postprocessing_utils.to_glb(o["gaussian"][0], o["mesh"][0], simplify=0.95, texture_size=2048).export(f'{out}/{name}.glb')
    print("WROTE", name, flush=True)
o = pipe.run_multi_image([Image.open(R + 'darkm_front.png'), Image.open(R + 'darkm_back.png')], seed=1,
                         formats=["gaussian", "mesh"], mode="stochastic", sparse_structure_sampler_params=ss, slat_sampler_params=sl)
postprocessing_utils.to_glb(o["gaussian"][0], o["mesh"][0], simplify=0.95, texture_size=2048).export(f'{out}/darkm.glb')
print("WROTE darkm", flush=True)
