from pathlib import Path
import numpy as np, json, struct
# Legacy model only. The new Kamraz already includes right-hand drive.
# Reflect the cabin only. Keep exterior lettering, lights and wheels intact.
path=Path('Previous/v031/kamraz.glb')
raw=bytearray(path.read_bytes())
length=struct.unpack_from('<I',raw,12)[0]
doc=json.loads(raw[20:20+length])
def field(i):
 a=doc['accessors'][i]
 view=doc['bufferViews'][a['bufferView']]
 return np.frombuffer(raw, {5126:'<f4',5125:'<u4',5123:'<u2'}[a['componentType']],a['count']*(3 if a['type']=='VEC3' else 1),28+length+view.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,3)
for primitive in doc['meshes'][0]['primitives']:
 if doc['materials'][primitive['material']]['name']!='Interior':continue
 for key in ['POSITION','NORMAL']:
  index=primitive['attributes'][key];x=field(index);x[:,0]*=-1
  doc['accessors'][index].update(min=x.min(0).tolist(),max=x.max(0).tolist())
 tri=field(primitive['indices']);tri[:,[1,2]]=tri[:,[2,1]]
text=json.dumps(doc,separators=(',',':')).encode()
text+=b' '*(-len(text)%4)
blob=raw[20+length:]
Path('Previous/v031/kamraz-rhd-preview.glb').write_bytes(struct.pack('<4sIII4s',b'glTF',2,len(text)+len(blob)+20,len(text),b'JSON')+text+blob)
