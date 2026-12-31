from pathlib import Path
from PIL import Image,ImageDraw
import numpy as np
from scipy import ndimage as nd
from scipy.interpolate import PchipInterpolator
root=Path(__file__).parent
W,H=941,1672
def src(n):return np.array(Image.open(root/'source'/(n+'.png')).convert('RGB'),float)
im=src('master');alt=src('fold');close=src('close')
def clip(x):return np.clip(x,0,1)
def rgba(c,a):return Image.fromarray(np.clip(np.dstack((c,255*a)),0,255).astype('uint8'))
def poly(points):
 a=Image.new('L',(W,H))
 ImageDraw.Draw(a).polygon(points,fill=255)
 return np.asarray(a)>0
def clean(name):
 with Image.open(root/'clean'/(name+'.png')) as view:
  assert view.size==(W,H)
  return view.convert('RGBA')
def layer(a,m):
 z=np.array(a);z[:,:,3]*=m.astype('uint8')
 return Image.fromarray(z)
def split(fold):
 body=clean('fold' if fold else 'master')
 if fold:body.paste(clean('master').crop((0,0,W,338)),(0,0))
 nimbus=clean('Nimbus')
 wings=[[(21,947),(44,643),(250,520),(329,464),(306,548),(281,585),(246,689),(225,795),(120,857)],
 [(705,537),(876,560),(938,939),(898,908),(853,807),(780,799),(695,763),(672,727),(648,607)]]
 regions={}
 def take(name,points,pad=5):
  nonlocal body
  mask=points if isinstance(points,np.ndarray) else poly(points)
  regions[name]=layer(body,mask)
  body=layer(body,~nd.binary_erosion(mask,iterations=pad,border_value=1))
 # Split the external parts. Leave a narrow underlap hidden at joints.
 take('Tail',[(744,828),(864,810),(889,1000),(940,1420),(724,1370),(676,1262),(632,1200),(662,1060),(718,1012),(675,924),(728,907)] if not fold else [(672,755),(857,825),(891,1000),(941,1420),(724,1370),(656,1255),(650,1211),(712,1012),(692,917)],10)
 take('WingR',wings[0],10);take('WingL',wings[1],10)
 if not fold:
  take('Palm',[(650,446),(690,429),(704,396),(789,338),(841,369),(809,457),(707,445),(671,476)],6)
  take('SleeveL',[(565,403),(607,359),(633,431),(678,491),(666,555),(701,711),(766,818),(723,995),(650,1140),(605,1100),(580,899),(581,759),(560,589),(547,495)],7)
  take('SleeveR',[(326,429),(369,443),(371,632),(323,833),(277,986),(254,1172),(174,1144),(220,867),(272,665)],6)
 else:
  take('Clasp',[(317,583),(342,539),(385,557),(417,616),(460,614),(523,551),(557,539),(577,615),(523,644),(474,701),(398,739),(369,683)],6)
  take('SleeveL',[(532,449),(580,440),(615,494),(709,856),(682,1104),(636,1213),(588,1104),(581,763),(558,603),(523,539)],7)
  take('SleeveR',[(343,438),(385,469),(377,593),(312,829),(247,1127),(180,1028),(246,734)],7)
 take('HairR',[(142,505),(221,330),(339,280),(397,296),(369,374),(322,431),(301,514),(256,558),(184,550)],6)
 take('HairL',[(541,300),(644,234),(744,382),(746,515),(679,562),(626,532),(601,438),(580,363),(524,338)],6)
 take('Head',[(262,0),(721,0),(676,239),(620,317),(547,344),(527,377),(513,405),(495,390),(499,330),(475,322),(446,354),(401,365),(372,389),(364,343),(325,316),(262,329)],12)
 regions['Foundation']=body
 regions['Nimbus']=nimbus
 return regions
def sample(a,x,y):return np.stack([nd.map_coordinates(c,[y,x],order=1) for c in a.transpose(2,0,1)],2)
# Source pixel landmarks: outer-to-inner lid paths and neutral crease.
paths={
 'R':([398,403,408,413,419,425,431,437,441,445],[273,273,270,267,264,263,263,264,266,268],[273,274,275,277,280,281,279,277,275,269],[278,281,283,284,284,284,282,280,277,273]),
 'L':([474,479,484,490,497,503,508,513,518,526],[254,248,243,241,238,235,233,232,233,230],[254,254,255,256,255,254,252,247,239,230],[260,261,261,261,260,258,256,253,252,247])}
for side,(x,*curves) in list(paths.items()):
 xs=np.linspace(x[0],x[-1],80)
 paths[side]=(xs,*[PchipInterpolator(x,c)(xs) for c in curves])
def face(reg):
 h=np.array(reg['Head']);y,x=np.mgrid[:H,:W]
 for side,(xx,top,bot,rest) in paths.items():
  # Remove only pixels between the painted outlines. Keep forehead and forelocks intact.
  t=np.interp(x,xx,top);b=np.interp(x,xx,bot)
  mask=(x>=xx[0]-2)&(x<=xx[-1]+2)&(y>t-7)&(y<b+4)
  mask=nd.gaussian_filter(mask.astype(float),.72)
  color=np.array([253,232,234]) if side=='R' else np.array([252,226,230])
  c=np.interp(x,xx,rest)
  patch=close.copy()
  # Heal from actual blink painting along the lash normal.
  loc=(x>=xx[0]-1)&(x<=xx[-1]+1)&(y>c-5)&(y<c+5)
  patch[loc]=close[np.clip(c[loc].astype(int)-6,0,H-1),x[loc]]
  h[:,:,:3]=h[:,:,:3]*(1-mask[:,:,None])+patch*mask[:,:,None]
  v,u=np.mgrid[0:1:60j,0:1:185j]
  ax=xx[0]+u*(xx[-1]-xx[0])
  ty=np.interp(ax,xx,top)
  # Preserve original iris painting at a fixed height. Only the stencil closes.
  sy=min(top)-3+v*(max(bot)-min(top)+8)
  col=sample(im,ax,sy)
  under=sample(im,ax,np.maximum(sy,ty+3))
  white=sample(im,420+u*4,275+v*2)
  col=np.where((sy<ty+2)[:,:,None],under,col)
  col=np.where((sy>np.interp(ax,xx,bot)+1)[:,:,None],white,col)
  reg['Gaze'+side]=rgba(col,clip(12*u)*clip(12*(1-u)))
  reg['White'+side]=rgba(white,clip(7*(1-v))*clip(8*u)*clip((1-u)*10)*clip(v*11))
  line=sample(im,ax,ty+12*v-7)
  a=clip((249-line[:,:,0])/171)*clip((v-.15)*7)*clip((.90-v)*11)*clip(u*34)*clip((1-u)*34)
  lower=sample(im,ax,np.interp(ax,xx,bot)+6*v-1)
  al=clip((248-lower[:,:,0])/135)*clip((v-.12)*4)*clip((.94-v)*5)*clip((np.interp(ax,xx,bot)-ty-5)/6)
  reg['Water'+side]=rgba([253,232,234]+(lower-[253,232,234])/np.maximum(al[:,:,None],.05),al)
  reg['Lash'+side]=rgba([253,232,234]+(line-[253,232,234])/np.maximum(a[:,:,None],.05),a)
  cy=np.interp(ax,xx,rest)
  cr=sample(close,ax,cy+10*v-5)
  a=clip((252-cr[:,:,0])/174)*clip((v-.06)*5)*clip((.98-v)*8)
  reg['Sleep'+side]=rgba([253,232,234]+(cr-[253,232,234])/np.maximum(a[:,:,None],.06),a)
 h[296:303,463:475,:3]=nd.gaussian_filter(h[296:303,463:475,:3],(3,3,0))
 reg['Head']=Image.fromarray(h)
 reg['Seal']=imcrop=Image.fromarray(im[295:304,462:476].astype('uint8')).convert('RGBA')
 # Isolate the painted oral cavity from the skin of the expression plate.
 v,u=np.mgrid[0:1:84j,0:1:88j]
 lip=sample(close,462+21*u,293+20*v)
 a=clip((222-lip[:,:,1])/36)*clip(18*np.minimum.reduce([u,v,1-u,1-v]))
 a=a*a*(3-2*a)
 reg['Voice']=rgba(lip,a)
 # Supersampled painterly closed-mouth & delicate translucent brow parts matching master.png palette.
 def paint_lip(smile=True):
  sv,su=np.mgrid[0:1:96j,0:1:160j]
  s=(su-.5)/(.37 if smile else .33)
  in_span=clip((1-np.abs(s))*4.5)
  vc=(.56-.21*s*s+.025*s**4) if smile else (.40+.21*s*s)
  hw=(.056 if smile else .060)*(1-.55*clip(s*s))*in_span
  d=np.abs(sv-vc)
  line_a=clip((hw-d)/.032)*(.92 if smile else .90)
  # Gentle rose-mauve lower-lip dimple shadow beneath center
  sh_y=(.68 if smile else .60)+(.05 if smile else .04)*s*s
  sh_a=np.exp(-((s/.46)**2)-((sv-sh_y)/.11)**2)*(.34 if smile else .38)
  col_line=np.array([106.,72.,88.])[None,None,:]
  col_sh=np.array([232.,166.,179.])[None,None,:]
  tot_a=clip(line_a+sh_a*(1-line_a))
  rgb=(col_line*line_a[:,:,None]+col_sh*(sh_a*(1-line_a))[:,:,None])/np.maximum(tot_a[:,:,None],1e-4)
  return rgba(rgb,tot_a).resize((40,24),Image.LANCZOS)
 def paint_brow(left_side=False):
  sv,su=np.mgrid[0:1:96j,0:1:256j]
  t=1-su if left_side else su # 0 = outer tip, 1 = inner end near nose
  sp=clip((t-.07)/.86)
  end_fade=clip((t-.07)/.14)*clip((.93-t)/.12)
  vc=.58-.17*np.sin(np.pi*sp)
  hw=(.042+.036*sp*(1-.28*sp))*end_fade
  d=np.abs(sv-vc)
  a=clip((hw-d)/.026)*.88
  col=np.array([124.,102.,136.])[None,None,:]
  rgb=np.broadcast_to(col,sv.shape+(3,)).copy()
  return rgba(rgb,a).resize((64,24),Image.LANCZOS)
 reg['SmileLip']=paint_lip(True)
 reg['PoutLip']=paint_lip(False)
 reg['BrowR']=paint_brow(False)
 reg['BrowL']=paint_brow(True)
 reg['Tint']=rgba(sample(im,429+u*10,289+v*4)*[1,.68,.76],np.exp(-((u-.5)**2+(v-.5)**2)*19))
def assemble(fold):
 reg=split(fold);face(reg)
 result={}
 path=root/('clasp' if fold else 'open');path.mkdir(exist_ok=True)
 for k,img in reg.items():
  if img.size==(W,H):
   r=img.getbbox();img=img.crop(r);p=r[:2]
  else:p=(0,0)
  override=root/'override'/path.name/(k+'.png')
  if override.is_file():
   new=Image.open(override).convert('RGBA')
   assert new.size==img.size,override
   img=new
  img.save(path/(k+'.png'));result[k]=(p,img)
 return result
if __name__=='__main__':
 for f in [False,True]:
  a=assemble(f)
  print([(k,p,z.size) for k,(p,z) in a.items()][:11])
