"""Compile ECHO keyforms in normalized warp coordinates for Cubism Core."""
import sys,json,itertools,shutil,math
from pathlib import Path as P
from collections import defaultdict
import numpy as np
D=P(__file__).parent
sys.path.insert(0,str(D/'py-moc3/src'))
from moc3._core import Moc3,CanvasInfo,ElemType
def compile_model(path,defs,warps,art):
 m=Moc3();m.header.version=2;m.canvas=CanvasInfo(1334,667,1000,1334,2000,0)
 s=defaultdict(list);m._sections=s
 def row(group,*args):
  cols=[e.name for e in m._build_layout() if e.name.startswith(group+'.') and e.elem_type!=ElemType.RUNTIME]
  assert len(cols)==len(args),(group,cols,args)
  for k,v in zip(cols,args):s[k].append(v)
 def n(k):return len(s[k])
 def add(k,vs):
  offset=n(k);s[k].extend(vs);return offset
 def position(a):
  x=add('keyform_position.xys',a.flatten().tolist())
  s['keyform_position.xys'].extend([0]*((-a.size)%16))
  return x
 ids=list(defs)
 for i,(k,(v,keys)) in enumerate(defs.items()):
  row('parameter',k,max(keys),min(keys),v,False,3,i,1)
  row('keyform_binding',add('keys.values',keys),len(keys))
 bands={}
 def band(names):
  b=tuple(names)
  if b not in bands:
   bands[b]=len(bands)
   row('keyform_binding_band',add('keyform_binding_index.indices',[ids.index(k) for k in names]),len(names))
  return bands[b]
 parts=list(dict.fromkeys(a['part'] for a in art))
 for i,k in enumerate(parts):
  row('part',k,band([]),i,1,True,True,-1)
  row('part_keyform',500.)
 for i,w in enumerate(warps):
  b=band(w['keys'])
  row('deformer',w['name'],b,True,True,-1,w['parent'],0,i)
  row('warp_deformer',b,n('warp_deformer_keyform.opacities'),len(w['forms']),(w['rows']+1)*(w['cols']+1),w['rows'],w['cols'])
  s['additional.quad_transforms'].append(True)
  for v in w['forms']:row('warp_deformer_keyform',1,position(v))
 for i,a in enumerate(art):
  uv=np.array(a['uv']).reshape(-1,2)
  ix=a['ix'];mask=a.get('mask',[])
  # In the binary layout the first count is the vertex count and the
  # fourth is the number of triangle indices (swapped labels in py-moc3).
  row('art_mesh',a['id'],band(a['keys']),n('art_mesh_keyform.opacities'),len(a['forms']),True,True,parts.index(a['part']),a['parent'],a['page'],4,
     len(uv),add('uv.xys',uv.flatten()),add('position_index.indices',ix),len(ix),add('drawable_mask.art_mesh_indices',mask),len(mask))
  for alpha,vs in a['forms']:
   assert vs.size==uv.size and np.isfinite(vs).all()
   row('art_mesh_keyform',alpha,100+i,position(vs))
  row('draw_order_group_object',0,i,0)
 row('draw_order_group',0,len(art),len(art),99+len(art),100)
 for e in m._build_layout():
  if e.elem_type==ElemType.RUNTIME or e.count_idx<0:continue
  count=len(s[e.name]);assert m.counts[e.count_idx] in (0,count),e.name
  m.counts[e.count_idx]=count
 path.parent.mkdir(parents=True,exist_ok=True)
 m.to_file(path)
 print(path,m.counts)
