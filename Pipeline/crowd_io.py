from pathlib import Path
import struct,json,numpy as np
def read(p):
 global g,b
 f=open(p,'rb');f.seek(12);n=struct.unpack('<I',f.read(4))[0];f.read(4);g=json.loads(f.read(n));f.read(8);b=f.read()
def data(i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];n={'MAT4':16,'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
 t=np.dtype({5126:'f',5125:'I',5123:'H',5121:'B'}[a['componentType']])
 return np.ndarray((a['count'],n),t,b,v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',t.itemsize*n),t.itemsize))
def view(raw):
 i=len(out['bufferViews'])
 out['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=len(raw)))
 buf.extend(raw);buf.extend(bytes(-len(buf)%4))
 return i
def add(x,t,c=5126):
 x=np.ascontiguousarray(x,dtype={5126:'<f4',5125:'<u4',5123:'<u2'}[c])
 a=dict(bufferView=view(x.tobytes()),componentType=c,count=len(x),type=t)
 if t=='VEC3':a.update(min=x.min(0).tolist(),max=x.max(0).tolist())
 out['accessors'].append(a)
 return len(out['accessors'])-1
def smooth(x):
 x=np.clip(x,0,1);return x*x*(3-2*x)
def save(name):
 out['buffers']=[dict(byteLength=len(buf))]
 raw=json.dumps(out,separators=(',',':')).encode()
 raw+=b' '*(-len(raw)%4)
 Path(name+'.glb').write_bytes(struct.pack('<4sIII4s',b'glTF',2,len(raw)+len(buf)+28,len(raw),b'JSON')+raw+struct.pack('<I4s',len(buf),b'BIN\0')+buf)

