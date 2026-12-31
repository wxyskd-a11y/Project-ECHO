"""Moonlit dragon. Model coordinates are in the approved painting's pixels."""
from art import *
import itertools,sys,json,shutil
from compiler import compile_model
out=Path('site/live2d/model/Moonlit')
def save(p,obj):p.write_bytes((json.dumps(obj,indent=2)+'\n').encode())
def smooth(t):return clip(t)**2*(3-2*clip(t))
def turn(x,y,c,d,r):
 r=np.radians(r)
 return c+np.cos(r)*(x-c)-np.sin(r)*(y-d),d+np.sin(r)*(x-c)+np.cos(r)*(y-d)
def grid(nx,ny):
 v,u=np.mgrid[0:1:complex(ny+1),0:1:complex(nx+1)]
 return u,v
def coords(x,y,world=False):
 X=(x-W/2)*1.16;Y=(y-H/2)*1.16
 return np.stack(np.broadcast_arrays(X/1334,Y/1334) if world else np.broadcast_arrays(.5+X/1334,.5+Y/2000),-1)
params={}
def declare(names,keys=(-1,0,1),initial=0):
 for k in names.split():params[k]=(initial,keys)
declare('AngleX AngleY AngleZ',[-18,-9,0,9,18])
declare('BodyAngleX BodyAngleZ',[-9,0,9])
declare('Breath',[0,.5,1],.5)
declare('Hair Drift Skirt SleeveR SleeveL Wind Wing Tail Palm Wave Ears Tassel Fringe BrowRY BrowLY BrowRAngle BrowLAngle EyeBallX EyeBallY MouthSkew CloudX CloudY CloudRoll')
declare('MouthWidth UpperLip LowerLip LipCorner')
declare('MouthForm',[-1,-.35,0,.35,1])
declare('HairR HairL WingR WingL RippleR RippleL Curl Tip')
declare('EyeLOpen EyeROpen',[0,.13,.4,.7,1,1.26],1)
declare('Cheek Hug CloudJoy MouthRound Puff EyeSmile',[0,1])
declare('MouthOpenY',[0,.09,.3,.72,1])
def keys(names):
 for vals in itertools.product(*[params[n][1] for n in names[::-1]]):yield vals[::-1]
def addwarp(name,parent,names,nx,ny,move):
 ids=names.split();u,v=grid(nx,ny)
 forms=[coords(*move((u-.5)*1334/1.16+W/2,(v-.5)*2000/1.16+H/2,*values),parent<0) for values in keys(ids)]
 warps.append(dict(name=name,parent=parent,keys=['Param'+n for n in ids],cols=nx,rows=ny,forms=forms))
def spine(x,y,a,z):
 w=smooth((1510-y)/1060)
 return turn(x+a*1.47*w,y,460,922,.46*z*w)
def breathing(x,y,b):
 return x+(b-.5)*.018*(x-449)*np.exp(-((y-495)/107)**2),y-(b-.5)*9*smooth((721-y)/273)
def neck(x,y,r):
 w=smooth((472-y)/167)*smooth((302-np.abs(x-465))/123)
 return turn(x,y,470,344,r*w)
def face(x,y,a,b):
 w=smooth((384-y)/84)*smooth((211-np.abs(x-455))/99)
 return x+w*(a*.68-.003*abs(a)*(x-459)),y-w*(b*.6+.002*abs(b)*(y-246))
warps=[]
addwarp('Weight',-1,'BodyAngleX BodyAngleZ',9,24,spine)
addwarp('Ribs',0,'Breath',10,32,breathing)
addwarp('Nape',1,'AngleZ',30,50,neck)
addwarp('Head',2,'AngleX AngleY',52,57,face)
def make(fold):
 dest=out/'Folded' if fold else out;dest.mkdir(parents=True,exist_ok=True)
 items=assemble(fold)
 # Bin-pack source rasters without resampling.
 tiles={};pages=[];rows=[]
 for n,(p,z) in sorted(items.items(),key=lambda t:-t[1][1].height):
  w,h=z.size
  row=next((r for r in rows if h<=r[3] and r[1]+w+4<2048),None)
  if not row:
   y=rows[-1][2]+rows[-1][3]+8 if rows else 2048
   if y+h+5>2048:pages.append(Image.new('RGBA',(2048,2048)));y=4
   row=[len(pages)-1,4,y,h];rows.append(row)
  i,x,y,_=row;pages[i].paste(z,(x,y));row[1]+=w+8
  tiles[n]=(i,x,y,w,h)
 art=[]
 def mesh(n,part,control,fn,nx=16,ny=16,alpha=lambda *v:1,mask=None,parent=3):
  page,tx,ty,w,h=tiles[n];u,v=grid(nx,ny);px,py=items[n][0];x=px+w*u;y=py+h*v
  uv=np.stack(((tx+.5+(w-1)*u)/2048,(ty+.5+(h-1)*v)/2048),-1)
  j=np.arange(u.size).reshape(u.shape)[:-1,:-1].flatten()
  ix=np.stack([j,j+1,j+nx+1,j+1,j+nx+2,j+nx+1],axis=1).flatten().tolist()
  ids=control.split()
  forms=[(alpha(*args),coords(*fn(x,y,u,v,*args),parent<0)) for args in keys(ids)]
  art.append(dict(id=n,part='Part'+part,parent=parent,keys=['Param'+k for k in ids],page=page,uv=uv.flatten().tolist(),ix=ix,forms=forms,mask=[] if not mask else [next(i for i,e in enumerate(art) if e['id']==mask)]))
 # Shared deformations across overlapping cuts: both sides of every sleeve seam
 # see the same field. The cuffs stay fixed even at full extension.
 def cloth(x,y,l,r):
  s=smooth((x-414)/120)
  w=smooth((y-558)/476)*smooth((1370-y)/245)
  weight=w*smooth((np.abs(x-460)-66)/126)*smooth((370-np.abs(x-460))/105)
  a=r*(1-s)+l*s
  return x+weight*26*a,y-weight*4*a*(2*s-1)
 def ripple(x,y,l,r):
  s=smooth((x-414)/120)
  h=smooth((y-615)/414)
  w=h*smooth((1360-y)/246)*smooth((np.abs(x-460)-65)/98)*smooth((375-np.abs(x-460))/106)
  a=r*(1-s)+l*s
  return x+13*w*a*np.sin((y-735)/103),y+6*w*a*np.cos((x-441)/73)
 def tip(x,y,a):
  # Last visible coil emerges behind the lower left skirt.
  w=smooth((y-1108)/124)*smooth((1460-y)/116)*smooth((240-x)/88)
  return turn(x,y,105,1264,13*w*a)
 # The underpainting contains a few isolated edge pixels. Deform the shared
 # silhouette, including those fragments, not just the foreground layer.
 def span(x,y,a,l,r):
  sign=np.where(x>463,1,-1)
  b=np.where(x>463,l,r)
  outer=np.where(x>463,smooth((x-848)/43)*smooth((947-y)/44),smooth((132-x)/58)*smooth((981-y)/44))
  w=smooth((abs(x-463)-238)/174)*outer*smooth((y-507)/131)
  return turn(x,y,463+sign*215,561,-sign*w*(11*a+4.5*b*w))
 def spineTail(x,y,a,b):
  v=clip((y-813)/557)
  w=smooth((x-670)/127)*np.sin(np.pi*v)**2
  return x+w*(35*a+14*b*np.cos(4*v)),y+w*(12*b-8*a)
 # Use a dedicated facial warp for subtle brow movement without mixing it into hair physics.
 def brows(x,y,l,r,la,ra):
  d=np.exp(-((x-424)/25)**2-((y-243+(x-424)*.29)/10)**2)*(r*4.5+ra*(x-424)*.20)+np.exp(-((x-489)/24)**2-((y-217+(x-489)*.23)/10)**2)*(l*4.5+la*(489-x)*.20)
  return x,y-d
 def cheeks(x,y,p):
  wL=np.exp(-((x-407)/22)**2-((y-293)/19)**2)
  wR=np.exp(-((x-511)/21)**2-((y-271)/18)**2)
  return x+p*(-5.8*wL+4.8*wR),y+p*(1.8*wL+1.6*wR)
 if len(warps)==4:
  addwarp('Expression',3,'BrowLY BrowRY BrowLAngle BrowRAngle',74,119,brows)
  addwarp('Silk',3,'SleeveL SleeveR',33,52,cloth)
  addwarp('Creases',5,'RippleL RippleR',32,54,ripple)
  addwarp('LastScale',6,'Tip',29,48,tip)
  addwarp('Spars',7,'Wing WingL WingR',63,79,span)
  addwarp('TailCurve',8,'Tail Curl',33,54,spineTail)
  addwarp('Cheeks',4,'Puff',30,36,cheeks)
 def skirt(x,y,u,v,b,d):
  f=smooth((y-1120)/430)*smooth((np.abs(x-446)-47)/202)
  return x+f*(23*b+14*d*np.sin(y/141)),y+f*7*d
 mesh('Foundation','Silk','Skirt Wind',skirt,69,106,parent=9)
 mesh('Tail','Tail','Curl',lambda x,y,u,v,a:(x,y+1.2*a*np.sin(np.pi*v)),29,40,parent=9)
 for side,s in [('L',1),('R',-1)]:
  def membrane(x,y,u,v,a,b):
   w=smooth((abs(x-463)-238)/174)*smooth((y-507)/131)
   return turn(x,y,463+s*215,561,-s*w*(11*a+4.5*b*w))
  mesh('Wing'+side,'Wings','Wing Wing'+side,membrane,28,32,parent=7)
  def locks(x,y,u,v,a,b,c):
   # Stay clear of the ear, near hand and detached tassel.
   spread=smooth((np.abs(x-455)-115)/82)
   w=spread*smooth((y-285)/90)*smooth((515-y)/80)
   if s>0:w*=smooth((710-x)/60)*smooth((423-y)/49)
   else:w*=smooth((340-x)/79)
   return x+w*(13*(1-v)*a+22*v*b+11*c),y+w*s*(4*c+3*b)
  mesh('Hair'+side,'Cascade','Hair Drift Hair'+side,locks,28,30,parent=7)
  def sleeve(x,y,u,v,a):
   w=smooth((y-744)/287)*smooth((1165-y)/151)
   return x+w*2*a,y-w*2*a
  mesh('Sleeve'+side,'Sleeves','Ripple'+side,sleeve,23,52,parent=7)
 if fold:mesh('Clasp','Hands','Hug',lambda x,y,u,v,a:(x,y-10*a*np.sin(np.pi*u)*np.sin(np.pi*v)),20,16)
 else:mesh('Palm','Hands','Palm Wave',lambda x,y,u,v,a,b:turn(x,y,674,444,(a*8.5+b*11.5)*smooth((x-664)/53)),26,16)
 def skull(x,y,u,v,t,e,f,l,r,la,ra):
  tip=smooth((138-y)/68)*np.exp(-((x-435)/56)**2)
  ear_tas=smooth((y-222)/56)*smooth((342-y)/32)*np.exp(-((x-572)/19)**2)
  ear_tip=np.exp(-((x-590)/24)**2-((y-233)/22)**2)
  brow=np.exp(-((x-424)/23)**2-((y-242+(x-424)*.29)/9)**2)*(r*5+ra*(x-424)*.24)+np.exp(-((x-489)/22)**2-((y-217+(x-489)*.23)/9)**2)*(l*5+la*(489-x)*.23)
  return (x+t*(16*tip+11*ear_tas)+f*4.5*np.exp(-((x-460)/15)**2-((y-268)/33)**2),y-brow-e*10*ear_tip)
 mesh('Head','Face','Tassel Ears Fringe',lambda x,y,u,v,t,e,f:skull(x,y,u,v,t,e,f,0,0,0,0),42,48,parent=10)
 for side,(xx,top,bot,rest) in paths.items():
  eye='Eye'+side+'Open'
  def env(u,o,sm=0):
   x=xx[0]+u*(xx[-1]-xx[0]);a=np.interp(x,xx,top);b=np.interp(x,xx,bot);c=np.interp(x,xx,rest)
   lift=sm*3.0*np.sin(np.pi*u)*clip(o)
   # Lid travels over a fixed-size iris. Ease the lower rim upward mid-blink.
   shift=2.85*np.sin(np.pi*clip(o))*np.sin(np.pi*u)
   return x,c+(a-c)*o-shift,c+(b-lift-c)*min(1,o)-shift*.65
  def white(x,y,u,v,o,sm):
   x,a,b=env(u,o,sm);return x,a+(b-a)*v
  mesh('White'+side,'Eyes',eye+' EyeSmile',white,48,8,lambda o,sm:min(1,o*6))
  mesh('Gaze'+side,'Eyes','EyeBallX EyeBallY',lambda x,y,u,v,a,b:(xx[0]+u*(xx[-1]-xx[0])+a*4.1,min(top)-3+v*(max(bot)-min(top)+8)-b*3.1),17,8,mask='White'+side)
  mesh('Water'+side,'Eyes',eye+' EyeSmile',lambda x,y,u,v,o,sm:(env(u,o,sm)[0],env(u,o,sm)[2]+6*v-1),32,4,lambda o,sm:min(.8,o))
  def lid(x,y,u,v,o):
   x,a,b=env(u,o);return x,a+(12*v-7)*(.77+.23*clip(o))
  mesh('Lash'+side,'Eyes',eye,lid,34,4,lambda o:smooth((o-.12)/.4))
  def sleep_lid(x,y,u,v,o,sm):
   xe,a,_=env(u,o)
   arc=-sm*3.2*np.sin(np.pi*u)
   return xe,a+10*v-5+arc
  mesh('Sleep'+side,'Eyes',eye+' EyeSmile',sleep_lid,34,4,lambda o,sm:1-smooth((o-.12)/.4))
 # Translucent anime eyebrow accents (0 alpha on daily, crisp expression on emotions).
 for side,cx,cy,bw,sgn in [('R',418,241,45,-1),('L',489,217,47,1)]:
  by,ba='Brow'+side+'Y','Brow'+side+'Angle'
  def brow_fn(x,y,u,v,yv,av,cx=cx,cy=cy,bw=bw,sgn=sgn):
   lx=cx+(u-.5)*bw;ly=cy+(v-.5)*14-yv*6.8-av*1.8*np.sin(np.pi*u)
   return turn(lx,ly,cx,cy,-17.5+sgn*av*15.5)
  mesh('Brow'+side,'Face',by+' '+ba,brow_fn,10,3,lambda yv,av:.72*smooth(clip(max(abs(yv),abs(av))*1.15)))
 mesh('Seal','Lips','MouthOpenY MouthForm',lambda x,y,u,v,o,f:(469+(u-.5)*(14+f*3),295+9*v-f*(2.8*(2*u-1)**2+1.2*(u-.5))),12,4,lambda o,f:max(0,1-o*10)*clip(1-abs(f)*2.6))
 def smile_lip(x,y,u,v,o,f,sk):
  fp=clip(f);w=17+8.5*fp;h=11.5+2.5*fp
  lx=470.5+(u-.5)*w
  ly=299.2+(v-.5)*h-fp*2.5*(2*u-1)**2-sk*2.8*(u-.5)
  return turn(lx,ly,470.5,299.2,-18.5)
 mesh('SmileLip','Lips','MouthOpenY MouthForm MouthSkew',smile_lip,12,4,lambda o,f,sk:max(0,1-o*10)*clip(f/.36))
 def pout_lip(x,y,u,v,o,f,pf):
  fn=clip(-f);w=15.5+5.5*fn-4.8*pf;h=11.5+2.8*pf
  lx=470.5+(u-.5)*w
  ly=299.5+(v-.5)*h+fn*2.0*(2*u-1)**2-pf*1.4
  return turn(lx,ly,470.5,299.5,-18.5)
 mesh('PoutLip','Lips','MouthOpenY MouthForm Puff',pout_lip,12,4,lambda o,f,pf:max(0,1-o*10)*clip(-f/.36))
 def voice_lip(x,y,u,v,o,r,w,up,lo,k):
  t=2*u-1
  width=19.7+4.2*o+4.5*w-3*r
  depth=(2.1+10.5*o)*(1-.24*t*t)
  cx=469.8+(u-.5)*width
  cy=299.6+(v-.42)*depth+o*(lo*v*1.6-up*(1-v)*1.45)-k*2.7*t*t
  return turn(cx,cy,469.8,299.6,-16)
 mesh('Voice','Lips','MouthOpenY MouthRound MouthWidth UpperLip LowerLip LipCorner',voice_lip,12,6,lambda o,*_:min(1,o*10))
 for i in range(2):
  k='Rouge'+str(i);tiles[k]=tiles['Tint'];items[k]=items['Tint']
  mesh(k,'Face','Cheek',lambda x,y,u,v,a:(427+74*i+(u-.5)*57,289-24*i+(v-.5)*26),6,5,lambda a:.41*a)
 mesh('Nimbus','Cloud','CloudX CloudY CloudRoll CloudJoy',lambda x,y,u,v,a,b,c,j:turn(811+a*320+(u-.5)*91,290+300*b+(v-.5)*84*(1-.13*j),811+a*320,290+300*b,c*21),10,9,parent=-1)
 defs={'Param'+k:v for k,v in params.items() if any('Param'+k in a['keys'] for a in art+warps)}
 compile_model(dest/'Moonlit.moc3',defs,warps,art)
 textures=[]
 for i,page in enumerate(pages):
  textures.append(f'ink{i}.png');page.save(dest/textures[-1],compress_level=2)
 save(dest/'Moonlit.cdi3.json',dict(Version=3,Parameters=[dict(Id=k,GroupId='',Name=k[5:]) for k in defs],Parts=[dict(Id=k,Name=k[4:]) for k in dict.fromkeys(a['part'] for a in art)],ParameterGroups=[]))
 settings=[]
 drives=[('Hair','AngleZ'),('Drift','AngleX'),('SleeveR','BodyAngleZ'),('SleeveL','BodyAngleX'),('Wind','BodyAngleZ'),('Tail','BodyAngleX'),('Tassel','AngleZ'),('Fringe','AngleX')]
 for i,(k,driver) in enumerate(drives):
  settings.append(dict(Id='Pendulum'+str(i),Input=[dict(Source=dict(Target='Parameter',Id='Param'+driver),Weight=100,Type='Angle',Reflect=False)],Output=[dict(Destination=dict(Target='Parameter',Id='Param'+k),VertexIndex=1,Scale=.055,Weight=100,Type='Angle',Reflect=False)],Vertices=[dict(Position=dict(X=0,Y=0),Mobility=.9,Delay=.15,Acceleration=1,Radius=0),dict(Position=dict(X=0,Y=9),Mobility=.79+i*.018,Delay=.11+i*.029,Acceleration=1.41-i*.08,Radius=9)],Normalization=dict(Position=dict(Minimum=-10,Maximum=10,Default=0),Angle=dict(Minimum=-18,Maximum=18,Default=0))))
 save(dest/'Moonlit.physics3.json',dict(Version=3,Meta=dict(PhysicsSettingCount=8,TotalInputCount=8,TotalOutputCount=8,VertexCount=16,Fps=60,EffectiveForces=dict(Gravity=dict(X=0,Y=-1),Wind=dict(X=0,Y=0)),PhysicsDictionary=[dict(Id=s['Id'],Name=s['Output'][0]['Destination']['Id']) for s in settings]),PhysicsSettings=settings))
 save(dest/'Moonlit.model3.json',dict(Version=3,FileReferences=dict(Moc='Moonlit.moc3',Textures=textures,DisplayInfo='Moonlit.cdi3.json',Physics='Moonlit.physics3.json'),Groups=[dict(Target='Parameter',Name='EyeBlink',Ids=['ParamEyeLOpen','ParamEyeROpen']),dict(Target='Parameter',Name='LipSync',Ids=['ParamMouthOpenY'])]))
 save(root/('clasp.json' if fold else 'open.json'),{k:list(p) for k,(p,img) in items.items()})
for fold in [False,True]:make(fold)
shutil.copytree(out,'runtime/live2d/model/Moonlit',dirs_exist_ok=True)
