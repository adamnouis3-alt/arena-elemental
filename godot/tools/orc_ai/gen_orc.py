## TRELLIS: one image -> textured GLB. Args: image out.glb [seed]
import os, sys
sys.path.insert(0, os.getcwd())
os.environ.setdefault('ATTN_BACKEND', 'sdpa')
os.environ.setdefault('SPARSE_ATTN_BACKEND', 'xformers')
os.environ.setdefault('XFORMERS_DISABLED', '1')
os.environ.setdefault('SPCONV_ALGO', 'native')
from PIL import Image
from trellis.pipelines import TrellisImageTo3DPipeline
from trellis.utils import postprocessing_utils
img, out = sys.argv[1], sys.argv[2]
seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
pipe = TrellisImageTo3DPipeline.from_pretrained("JeffreyXiang/TRELLIS-image-large")
pipe.cuda()
o = pipe.run(Image.open(img).convert('RGB'), seed=seed, formats=["gaussian", "mesh"],
             sparse_structure_sampler_params={"steps": 25, "cfg_strength": 7.5}, slat_sampler_params={"steps": 25, "cfg_strength": 3})
postprocessing_utils.to_glb(o["gaussian"][0], o["mesh"][0], simplify=float(os.environ.get("SIMP", "0.93")), texture_size=int(os.environ.get("TEX", "2048"))).export(out)
print("WROTE", out, flush=True)
