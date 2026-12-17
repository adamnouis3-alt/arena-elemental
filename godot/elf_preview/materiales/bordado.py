"""Generate the Argentum silk / silver-sage embroidery on the original elf gown UV layout."""
from pathlib import Path
import math, os, sys
import numpy as np
from PIL import Image, ImageFilter

out = Path(__file__).resolve().parent
src = Path.home() / "models/pipeline/elfa_final/vestido"
os.chdir(src)
sys.path.insert(0,str(src))
import tex
from tex import Canvas as BaseCanvas, D, S, fbm, folds, HI
sys.path.insert(0,str(out.parent))
from foliage import traits,outline

class Canvas(BaseCanvas):
    def leaf(self,x,y,ang,L,w=None):
        shape=traits(x,y,ang)
        L*=shape[3]; w=(w or L*.42)*shape[4]
        ca,sa=math.cos(ang),math.sin(ang)
        def point(t,k=0.):
            mid,lf,rt=outline(t,shape)
            dw=(mid+(lf if k>=0 else rt)*k)*w*.5
            return self.P(x+ca*L*t-sa*dw,y+sa*L*t+ca*dw)
        steps=np.linspace(0,1,47)
        contour=[point(t,1.) for t in steps]+[point(t,-1.) for t in steps[::-1]]
        self.df.polygon(contour,fill=255)
        tone=shape[-1]
        # Shade each half separately before laying the curving primary and
        # secondary stitches. This gives the leaf a genuinely folded face.
        for side in (-1,1):
            wing=[point(t,side) for t in steps]+[point(t) for t in steps[::-1]]
            self.dv.polygon(wing,fill=72+int(45*tone)+(26 if side*shape[1]>0 else 0))
            count=max(14,int(L*HI/1.26))
            for q in range(count):
                t=.012+.92*(q+.61*self.r.random())/count
                end=min(.986,t+.062+.19*w/L)
                self.dv.line([point(t,0.0),point((t+end)*.5,side*.52),point(end,side*.88)],fill=int(100+135*self.r.random()),width=1)
            for q,t in enumerate(np.linspace(.105,.85,9)):
                t+=side*.018+.009*math.sin(q*4.44+tone)
                end=min(.992,t+.15)
                elbow=(t+end)*.5
                self.dv.line([point(t),point(elbow,side*.51),point(end,side*.92)],fill=210+int(29*tone),width=max(1,int(HI*.00064)))
                if L>.039:
                    for side2 in (-1,1):
                        self.dv.line([point(elbow,side*.49),point(min(.99,end+.028*side2),side*.67)],fill=175+int(24*tone),width=1)
        self.dv.line([point(t) for t in steps if .014<t<.987],fill=246,width=max(2,int(HI*.00113)),joint="curve")
        if L>.039 and (shape[0] in (3,4) or tone>.67):
            self.dv.line([point(t) for t in np.linspace(.90,.995,7)],fill=255,width=max(2,int(HI*.00188)),joint="curve")

from leaf_layout import FRONT, BACK, SLEEVES, make

def draw(c, branches):
    for kind, stem, leaves in branches:
        c.stem(stem,.0034 if kind in ('long','short','hem') else .00220)
        for x,y,angle,length,width,_,_ in leaves:
            c.leaf(x,y,angle,length,width)

def dress():
    h=D["H"]; ar=np.asarray(D["arc"]); per=np.asarray(D["per"])
    wm=float(per.max())+.20
    front=Canvas(wm,h+.03); back=Canvas(wm,h+.03)
    period=lambda v:float(np.interp(v*h,ar,per))
    draw(front,make(FRONT,period,h)); draw(back,make(BACK,period,h))
    f,v=front.small(); b,bv=back.small()
    sz=(2700,3712)
    profile=lambda y:float(np.interp(y,ar,per))
    f,v=tex.project(f,v,wm,h+.03,profile,h,sz,False)
    b,bv=tex.project(b,bv,wm,h+.03,profile,h,sz,False)
    b=np.roll(b,sz[1]//2,axis=1); bv=np.roll(bv,sz[1]//2,axis=1)
    xf=np.abs(np.arange(sz[1])/sz[1]-.5)
    w=np.clip((.29-xf)/.075,0,1)[None,:]
    return np.maximum(f*w,b*(1-w)),np.maximum(v*w,bv*(1-w))

def sleeves():
    length=S["len"]; per=np.asarray(S["per"]); wm=float(per.max())+.14
    c=Canvas(wm,length+.04)
    period=lambda v:float(np.interp(v,np.linspace(0,1,len(per)),per))
    draw(c,make(SLEEVES,period,length))
    f,v=c.small()
    return tex.project(f,v,wm,length+.04,lambda y:period(y/length),length,(1536,1856),False)

def bake(name, data, sheer):
    mask, stitch = data
    H,W=mask.shape
    n=fbm(mask.shape,53)
    y,x=np.ogrid[:H,:W]
    folds_=folds(mask.shape,69,np.linspace(.35,1.08,H,dtype=np.float32))
    weave=.013*np.sin(x*.98)*np.sin(y*1.42)
    pleat_shade = .052*np.cos(2*np.pi*12*x/W + .36*np.sin(y/H*5.2)) * (0.25 + .75*(y/H)**1.4)
    lumen = .95 + .095*n + .13*folds_ + pleat_shade + weave
    light=lumen
    pearl=np.array([.884,.900,.911],dtype=np.float32)
    deep=np.array([.137,.277,.133],dtype=np.float32)
    floss=np.array([.549,.704,.446],dtype=np.float32)
    fab=light[:,:,None]*pearl
    s=np.clip((stitch-.17)/.67,0,1)
    raised=deep+(floss-deep)*s[:,:,None]
    raised*= (.93+.12*n+.055*folds_)[:,:,None]
    blend=np.clip(mask*1.36,0,1)
    color=fab*(1-blend[:,:,None])+raised*blend[:,:,None]
    u=(x+.5)/W; v=(y+.5)/H
    if sheer:
        # Keep the gauntlet-like cap off the bare shoulder and keep the loose cuff readable.
        top=np.clip((v-.018)/.080,0,1)
        drape=np.clip((v-.53)/.44,0,1)
        ripple=(.87+.13*np.cos(34*u+5*v))
        hem_line=0.11*np.exp(-((v-.82)/.020)**2)
        sheer_alpha=(.30+.27*drape+hem_line)*light*ripple
        alpha=top*np.clip(sheer_alpha*(1-blend)+(.91+.08*s)*blend,0,1)
    else:
        def smooth(a,b,z):
            t=np.clip((z-a)/(b-a),0,1); return t*t*(3-2*t)
        side_dist=np.minimum(np.abs(u-.25),np.abs(u-.75))
        dFront=np.abs(u-.5)
        shoulder=1-smooth(.019,.084,v+1.00*np.maximum(side_dist-.036,0))
        shoulder*=smooth(.09,.18,dFront)
        inset=(1-smooth(.033,.077,side_dist)) * smooth(.032,.070,v) * (1-smooth(.215,.273,v))
        upper=np.maximum(shoulder*.99,inset*.84)
        # Keep the front of the bodice lined. Embroidery lays over the sheer side panels.
        alpha=np.clip(1-upper*(1-.84*blend),0,1)
    color=np.dstack((color,alpha))
    def save(kind,a):
        Image.fromarray(np.uint8(np.clip(a,0,1)*255+.5)).save(out/(name+'_'+kind+'.png'),compress_level=4)
    save('albedo',color)
    rough=(.61+.09*n)*(1-mask)+(.25+.28*(1-s))*mask
    spec=.010*(1-mask)+(.26+.17*s)*mask
    save('orm',np.stack((np.ones_like(mask),rough,spec),axis=-1))
    height=mask*(.38+.58*s)
    height=np.asarray(Image.fromarray(np.uint8(height*255)).filter(ImageFilter.GaussianBlur(.52)),dtype=np.float32)/255
    dx=np.gradient(height,axis=1); dy=np.gradient(height,axis=0)
    normal=np.stack((-dx*4.25-np.gradient(folds_,axis=1)*5.,dy*4.25,np.ones_like(mask)),axis=-1)
    normal /= np.linalg.norm(normal,axis=-1,keepdims=True)
    save('normal',.5*normal+.5)
    glow=blend*(.18+.82*np.clip((stitch-.57)/.42,0,1)**2.1)
    if sheer: glow*=top
    save('glow',glow)

    print("Baked",name,W,H,"embroidered coverage",float((mask>.5).mean()),flush=True)
if __name__=="__main__":
    bake("vestido",dress(),False)
    bake("manga",sleeves(),True)
