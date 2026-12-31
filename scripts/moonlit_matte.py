"""Batch portrait matting. All returned PNGs use straight alpha at source resolution.
The Moonlit profile is only applied to the three verified originals. Other images
can supply their own per-file background/foreground seeds through --hints.
"""
from pathlib import Path
import argparse, hashlib, os, json, gc
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageOps
from scipy import ndimage as nd

NAMES=('isnet-anime','birefnet-general','birefnet-general-lite')
PROFILES={
 '60a0aecc5cbf1ae8857de85d0aac1f0688ab6bbf29ee58fcace520f9c15a6771':'master',
 'e5997460f6f75d8fdb098c06ec0ae843fbfa0c4220cb521a601007a07794fcdf':'fold',
 'ab3adf6f5c0ac048c33db632cdde7016598b4bb254ec8bf5eef7d60e1150a560':'close'}
# Points INSIDE gaps, never points on a stroke. These index connected regions
# separated by line art. White skin, clothing, highlights and eyes have no seeds.
COMMON=[(606,217),(615,273),(344,308),(640,338),(279,481),(225,491),(218,591),(187,616),(675,1180)]
EXTRA={'master':[(685,405),(757,390),(677,485),(680,492),(705,490),(625,1016)],
       'close':[(685,405),(757,390),(679,482),(680,494),(705,491),(625,1016)],
       'fold':[(650,388),(682,397),(704,483),(684,1114)]}
def byte(x):return np.rint(255*np.clip(x,0,1)).astype('uint8')
def save(a,p):
 p.parent.mkdir(parents=True,exist_ok=True);Image.fromarray(a).save(p)
def rgb(a):return np.asarray(a.convert('RGB'))
def cached(model,img,cache):
 key=hashlib.sha256(img.tobytes()+str(img.size).encode()).hexdigest()[:18]
 return cache/(model+'-'+key+'.png')
def infer(model,files,cache):
 session=None
 for file in files:
  with Image.open(file) as src:
   if transparent(src):continue
   im=src.convert('RGB')
  dest=cached(model,im,cache)
  if not dest.exists():
   if session is None:
    from rembg import new_session
    session=new_session(model,providers=['CPUExecutionProvider'])
   mask=session.predict(im)[0]
   mask.save(dest)
  print(model,file.name,flush=True)
def transparent(im):
 return ('A' in im.getbands() or 'transparency' in im.info) and im.convert('RGBA').getchannel('A').getextrema()[0]<255
def regions(image,seeds,threshold=48,ref=None):
 # Build the ink barrier relative to the sampled paper, then perform only
 # seeded four-connected fills. No pixel is deleted based on its color alone.
 if ref is None:ref=np.median(np.concatenate([image[0],image[-1],image[:,0],image[:,-1]]),axis=0)
 residual=np.abs(image.astype('float32')-ref.astype('float32')).max(2)
 n,idx,stats,_=cv2.connectedComponentsWithStats((residual<threshold).astype('uint8'),connectivity=4)
 ext=set(int(q) for q in np.concatenate([idx[0],idx[-1],idx[:,0],idx[:,-1]]) if q)
 inside=set()
 for x,y in seeds:
  if not(0<=y<idx.shape[0] and 0<=x<idx.shape[1]):raise ValueError(f'Invalid seed {x},{y}')
  k=int(idx[y,x])
  if k>0 and k not in ext and stats[k,4]<idx.size*.035:inside.add(k)
 return np.isin(idx,list(ext)),np.isin(idx,list(inside)),idx,stats,residual,ref
def solve(im,shape,ref):
 # Edge trimap. Use the darkest local line sample as an opaque ink anchor,
 # so that strokes thinner than the erosion radius survive.
 from pymatting import estimate_alpha_cf
 m=shape.astype('uint8')
 a=im.astype('float64')/255.
 ref=ref/255.
 d=np.linalg.norm(a-ref,axis=2)
 darkest=cv2.dilate(d,np.ones((5,5),'uint8'))
 edge=cv2.morphologyEx(m,cv2.MORPH_GRADIENT,np.ones((5,5),'uint8')).astype(bool)
 if not edge.any():return m.astype(float)
 trim=m.astype(float);trim[edge]=.5
 ink=shape & (d>=darkest*.87) & (d>.25)
 trim[edge & shape & (d<.18)]=1
 trim[edge&ink]=1
 trim[edge&~shape&(d<.04)]=0
 # Solve local overlapping tiles to bound the Laplacian memory on large PNGs.
 al=m.astype(float)
 for y in range(0,len(m),448):
  for x in range(0,m.shape[1],448):
   core=np.s_[y:y+448,x:x+448]
   if not np.any(trim[core]==.5):continue
   yy,xx=max(y-18,0),max(x-18,0)
   sl=np.s_[yy:y+466,xx:x+466]
   t=trim[sl].copy()
   if t.max()!=1 or t.min()!=0:continue
   r=estimate_alpha_cf(a[sl].copy(),t,cg_kwargs={'maxiter':500})
   h,w=al[core].shape
   al[core]=r[y-yy:y-yy+h,x-xx:x-xx+w]
 # Stabilize alpha on subpixel contours where CF may select a light hair
 # sample as foreground. Never touch the opaque interior or enclosed details.
 q=np.clip(d/np.maximum(darkest,.11),0,1)
 mix=np.clip((d-.016)/.09,0,1)
 band=edge & (trim==.5)
 al[band]=(.55*al+.45*q)[band]*mix[band]
 al[edge & (trim==1)]=1
 return np.clip(al,0,1)
def unmix(im,al,ref):
 # Reuse v9 / art.py nearest-solid color recovery, with sampled paper color.
 opaque=al>=.965
 if not opaque.any():return im
 ids=nd.distance_transform_edt(~opaque,return_distances=False,return_indices=True)
 near=im[tuple(ids)].astype('float32')
 a=al[...,None].astype('float32')
 fg=(im-(1-a)*ref.astype('float32'))/np.maximum(.04,a)
 # At very low alpha the inverse is ill conditioned. Edge extension avoids
 # leaking the original paper into a linear-filtered transparent texel.
 mix=np.clip((a-.04)/.47,0,1)
 color=near*(1-mix)+np.clip(fg,0,255)*mix
 color=np.where(a>=.998,im,color)
 return np.rint(color).clip(0,255).astype('uint8')
def refine(im,masks,profile,prior,hints):
 seeds=hints.get('background',[])
 if profile:seeds=seeds+COMMON+EXTRA[profile]
 outside,gaps,idx,stats,delta,ref=regions(im,seeds)
 net=.66*masks[0]+.34*masks[1] if len(masks)>1 else masks[0]
 if profile:
  # The approved silhouettes and pose-specific contours supersede a network
  # whenever it loses the white costume. Re-open only annotated pockets.
  if gaps.sum()>26000:raise ValueError("Check enclosed regions")
  anchor=prior if prior is not None else net
  core=anchor>.52
  near=cv2.dilate(core.astype('uint8'),np.ones((13,13),'uint8'))>0
  shape=~outside & ~gaps & (near | (net>.5))
  # Cloud and speed marks are separate from the single connected figure.
  _,labels=cv2.connectedComponents(shape.astype('uint8'),connectivity=8)
  main=labels[296,464]
  if main==0:raise ValueError('Moonlit body seed missing')
  shape=labels==main
  # Reattach any stroke connected to this character at the ink barrier.
  _,raw=cv2.connectedComponents((~outside&~gaps).astype('uint8'),connectivity=8)
  shape|=(raw==raw[296,464]) & (cv2.dilate(shape.astype('uint8'),np.ones((11,11),'uint8'))>0)
 else:
  shape=net>.5
  near=cv2.dilate(shape.astype('uint8'),np.ones((7,7),'uint8'))>0
  # Only light flat backgrounds support contour snapping. Colored or busy
  # backgrounds use network boundaries and explicit hints instead.
  paper=ref.min()>215 and np.mean(delta[0]<16)>.95
  if paper:
   shape=(shape | (near & (delta>75))) & ~(outside & (net<.88))
   for i,(x,y,w,h,n) in enumerate(stats):
    if not i or n<9 or n>idx.size*.06 or not x or not y:continue
    r=np.s_[y:y+h,x:x+w];sel=idx[r]==i
    if np.median(delta[r][sel])<8 and net[r][sel].mean()<.29:
     gaps[r]|=sel
  shape[gaps]=False
 for x,y in hints.get('foreground',[]):
  if not(0<=x<shape.shape[1] and 0<=y<len(shape)):raise ValueError('Foreground hint outside image')
  if idx[y,x] and not outside[y,x]:shape[idx==idx[y,x]]=True
  else:raise ValueError('Foreground hint is on a stroke or outside')
 al=solve(im,shape,ref)
 if prior is not None:
  # Alpha hints from an existing render are authoritative away from its edge.
  stable=cv2.erode((prior>.995).astype('uint8'),np.ones((7,7),'uint8'))>0
  al[stable & ~gaps & shape]=1
 return np.dstack([unmix(im,al,ref),byte(al)])
def patch_rgba(src,hints):
 # Existing transparent art is already unmixed. Never feed it through rembg.
 z=np.array(src.convert('RGBA'))
 seeds=hints.get('background',[])
 if seeds:
  # RGB of a transparent border may be black, or invalid. Only the
  # indicated sealed pockets have the matte specified by the user.
  ref=np.array(hints.get('paper',[255,255,255]),dtype=float)
  _,gaps,*_=regions(z[:,:,:3],seeds,ref=ref)
  if not all(gaps[y,x] for x,y in seeds):raise ValueError('Open, unbounded or mismatched RGBA pocket')
  band=cv2.dilate(gaps.astype('uint8'),np.ones((5,5),'uint8'))>0
  al=solve(z[:,:,:3],~gaps,ref)
  fixed=unmix(z[:,:,:3],al,ref)
  changed=band & (byte(al)<z[:,:,3])
  z[changed,:3]=fixed[changed]
  z[changed,3]=byte(al)[changed]
 if hints.get('white_matted',False):
  edge=cv2.dilate((z[:,:,3]==0).astype('uint8'),np.ones((7,7),'uint8'))>0
  out=unmix(z[:,:,:3],z[:,:,3]/255.,np.full(3,255.))
  if seeds:edge &= ~band
  z[edge,:3]=out[edge]
 return z
def backgrounds(size,sky):
 for name,color in [('Black','#000000'),('Red','#ff0000'),('Green','#00ff00'),('Midnight','#101a42')]:
  yield name,Image.new('RGB',size,color)
 w,h=size
 y,x=np.ogrid[:h,:w]
 yield 'Grid',Image.fromarray(np.uint8(160+64*((x//22+y//22)%2))).convert('RGB')
 if sky:yield 'Moon',ImageOps.fit(Image.open(sky).convert('RGB'),size)
def boards(out,key,z,sky,crops):
 im=Image.fromarray(z);w,h=im.size
 sheet=Image.new('RGB',(3*306,2*494),'#141929');draw=ImageDraw.Draw(sheet)
 zoom=Image.new('RGB',(3*500,2*336),'#141929')
 for i,(name,b) in enumerate(backgrounds(im.size,sky)):
  b.paste(im,mask=im.getchannel('A'))
  tile=ImageOps.contain(b,(300,460),Image.Resampling.LANCZOS)
  sheet.paste(tile,(i%3*306+(306-tile.width)//2,i//3*494+4))
  draw.text((i%3*306+12,i//3*494+470),name,fill='white')
  if key=='Nimbus':
   r=b.crop((749,248,874,332)).resize((500,336),Image.Resampling.NEAREST)
   zoom.paste(r,(i%3*500,i//3*336))
   continue
  for j,(x,y) in enumerate(crops[:4]):
   r=b.crop((x-31,y-21,x+31,y+21)).resize((248,168),Image.Resampling.NEAREST)
   zoom.paste(r,(i%3*500+j%2*248,i//3*336+j//2*168))
 sheet.save(out/(key+'-backgrounds.png'));zoom.save(out/(key+'-400.png'))
def main():
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('source',type=Path)
 parser.add_argument('--out',required=True,type=Path)
 parser.add_argument('--models',nargs='+',choices=NAMES,default=list(NAMES[:2]))
 parser.add_argument('--sky',type=Path)
 parser.add_argument('--hints',type=Path)
 parser.add_argument('--cache',type=Path)
 parser.add_argument('--compare',action='store_true')
 args=parser.parse_args()
 sky=Path(__file__).resolve().parents[1]/'site/assets/wallpapers/gpt-observatory.webp'
 if not args.sky and sky.exists():args.sky=sky
 os.environ.setdefault('OMP_NUM_THREADS','5')
 out=args.out;out.mkdir(exist_ok=True,parents=True)
 cache=args.cache or out/'cache';cache.mkdir(exist_ok=True,parents=True)
 files=sorted(f for f in args.source.iterdir() if f.is_file() and f.suffix.lower() in ('.png','.jpg','.jpeg','.webp') and not f.stem.lower().endswith(('_alpha','_mask')))
 if not files or len(set(f.stem.lower() for f in files))!=len(files):parser.error('No inputs or duplicate stems')
 if args.source.resolve()==out.resolve():parser.error('Use a separate output folder')
 if any(f.stem.lower()=='nimbus' for f in files) and any(PROFILES.get(hashlib.sha256(f.read_bytes()).hexdigest())=='fold' for f in files):
  parser.error('Nimbus is reserved for the extracted cloud when processing fold')
 hints=json.loads(args.hints.read_text('utf8')) if args.hints else {}
 def local(f):
  return f.with_name(f.stem+'_alpha.png').is_file() and hashlib.sha256(f.read_bytes()).hexdigest() not in PROFILES
 for model in args.models:
  infer(model,[f for f in files if not local(f)],cache);gc.collect()
 report={}
 for f in files:
  src=Image.open(f);k=f.stem;im=rgb(src);h,w=im.shape[:2];prior=None
  profile=PROFILES.get(hashlib.sha256(f.read_bytes()).hexdigest())
  ap=f.with_name(k+'_alpha.png')
  if not transparent(src) and local(f):
   prior_image=Image.open(ap).convert('L')
   if prior_image.size!=src.size:raise ValueError(ap)
   src=src.convert('RGBA');src.putalpha(prior_image)
   z=patch_rgba(src,hints.get(k,{}));method='local sidecar'
  elif transparent(src):
   z=patch_rgba(src,hints.get(k,{}));method='local RGBA'
  else:
   masks=[np.asarray(Image.open(cached(model,src.convert('RGB'),cache)),float)/255 for model in args.models]
   if ap.is_file():
    prior=np.asarray(Image.open(ap).convert('L'),float)/255
    if prior.shape!=(h,w):raise ValueError(ap)
   z=refine(im,masks,profile,prior,hints.get(k,{}))
   method=profile or 'auto'
   if args.compare:
    for model,m in zip(args.models,masks):save(byte(m),out/'benchmark'/f'{k}-{model}.png')
   if profile=='fold':
    outside,_,_,_,_,ref=regions(im,[])
    _,labels=cv2.connectedComponents((~outside).astype('uint8'),connectivity=8)
    cloud=labels==labels[285,813]
    if labels[285,813]==0 or cloud.sum()>12000:raise ValueError('Cloud seed failed')
    al=solve(im,cloud,ref)
    cz=np.dstack([unmix(im,al,ref),byte(al)])
    save(cz,out/'Nimbus.png');save(cz[:,:,3],out/'Nimbus_alpha.png')
    boards(out,'Nimbus',cz,args.sky,[(787,271),(830,265),(794,309),(845,292)])
  save(z,out/(k+'.png'));save(z[:,:,3],out/(k+'_alpha.png'))
  crops=hints.get(k,{}).get('crops')
  if not crops:
   if profile:crops=[(345,302),(612,269),(679,402),(754,389) if profile!='fold' else (682,460)]
   else:
    yy,xx=np.where(cv2.morphologyEx(z[:,:,3],cv2.MORPH_GRADIENT,np.ones((3,3),'uint8'))>0)
    crops=[(int(xx[i]),int(yy[i])) for i in np.linspace(0,len(xx)-1,4).astype(int)] if len(xx) else [(w//2,h//2)]*4
  boards(out,k,z,args.sky,crops)
  before=src.convert('RGBA')
  if prior is not None:before.putalpha(Image.fromarray(byte(prior)))
  comp=Image.new('RGB',(992,672),'#08132b')
  for j,(x,y) in enumerate(crops[:4]):
   for i,b in enumerate([before,Image.fromarray(z)]):
    tile=b.crop((x-62,y-21,x+62,y+21)).resize((496,168),Image.Resampling.NEAREST)
    comp.paste(tile,(496*i,168*j),tile)
  comp.save(out/(k+'-before-after.png'))
  report[k]={'size':[w,h],'path':method,'alpha_sha256':hashlib.sha256(z[:,:,3].tobytes()).hexdigest()}
  print('saved',k,method,flush=True)
 (out/'batch.json').write_text(json.dumps(report,indent=2))
if __name__=='__main__':main()
