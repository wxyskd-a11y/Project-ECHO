from pathlib import Path
import json
import numpy as np
from PIL import Image
from psd_writer import write_psd,validate_psd,PsdLayer
d=Path(__file__).parent
out=d/'deliver';out.mkdir(exist_ok=True)
def save(name,layers,size):
 comp=Image.new('RGBA',size)
 for item in layers:
  if item.visible:comp.alpha_composite(Image.fromarray(item.rgba),(item.left,item.top))
 file=out/(name+'.psd')
 write_psd(file,*size,layers,np.array(comp))
 print(file,validate_psd(file))
for pose,part in [('open','Palm'),('clasp','Clasp')]:
 source=Image.open(d/'source/master.png').convert('RGBA')
 loc=json.loads((d/(pose+'.json')).read_bytes())
 layers=[]
 for k in 'Foundation Tail WingL WingR HairL HairR SleeveL SleeveR'.split()+[part,'Head','Nimbus']:
  x,y=loc[k]
  layers.append(PsdLayer(k,np.array(Image.open(d/pose/(k+'.png'))),y,x))
 # Aligned neutral paint for compositing. The runtime uses the separate UV parts below.
 for name,box in [('Neutral R',(395,252,448,287)),('Neutral L',(470,219,531,262)),('Lip',(462,295,476,304))]:
  layers.append(PsdLayer(name,np.array(source.crop(box)),box[1],box[0]))
 for name,box in [('Closed R',(395,252,448,292)),('Closed L',(470,219,531,268)),('Speech',(462,293,485,314))]:
  layers.append(PsdLayer(name,np.array(Image.open(d/'source/close.png').convert('RGBA').crop(box)),box[1],box[0],False))
 save('Moonlit-'+pose,layers,source.size)
layers=[]
for i,k in enumerate('WhiteR GazeR LashR WaterR SleepR WhiteL GazeL LashL WaterL SleepL Seal Voice Tint SmileLip PoutLip BrowR BrowL'.split()):
 layers.append(PsdLayer(k,np.array(Image.open(d/'open'/(k+'.png'))),18+86*(i//5),18+205*(i%5)))
save('Moonlit-UV',layers,(1040,362))
