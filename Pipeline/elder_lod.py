"""Reduce the scanned driver before import. Retain UV islands and the nine-bone skin."""
from pathlib import Path
import numpy as np
import crowd_io as io
io.read(Path('Previous/pre-stream/elder.glb'))
g=io.g
io.out={**g,'accessors':[],'bufferViews':[]}
io.buf=bytearray()
for image in g['images']:
    view=g['bufferViews'][image['bufferView']]
    start=view.get('byteOffset',0)
    image['bufferView']=io.view(io.b[start:start+view['byteLength']])
io.add(io.data(0).reshape(-1,4,4),'MAT4')
total=0
for p in g['meshes'][0]['primitives']:
    fields=p['attributes']
    v=io.data(fields['POSITION'])
    uv=io.data(fields['TEXCOORD_0'])
    fine=v[:,1]>1.48
    coords=np.column_stack((fine,v/np.where(fine,.005,.013)[:,None],uv*24))
    _,pick,idx=np.unique(np.floor(coords).astype('i'),axis=0,return_index=True,return_inverse=True)
    idx=idx.ravel()
    faces=idx[io.data(p['indices']).reshape(-1,3)]
    a,b,c=faces.T
    faces=faces[(a!=b)&(a!=c)&(b!=c)]
    total+=len(faces)
    count=np.bincount(idx)[:,None]
    for key,accessor in fields.items():
        values=io.data(accessor)
        if key in ['POSITION','NORMAL','TEXCOORD_0']:
            values=np.stack([np.bincount(idx,weights=x) for x in values.T],axis=1)/count
            if key=='NORMAL':values/=np.maximum(1e-6,np.linalg.norm(values,axis=1)[:,None])
        else:values=values[pick]
        fields[key]=io.add(values,g['accessors'][accessor]['type'],g['accessors'][accessor]['componentType'])
    p['indices']=io.add(faces.ravel(),'SCALAR',5125)
io.save('Game/crowd/elder')
print(total,'triangles')

