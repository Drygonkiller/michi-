"""Fail if a release APK/AAB loses WorkManager's reflective Room constructor.

Run after the release build, before submitting the artifact to Google Play:
    python tools/verify_android_startup.py path/to/app-release.aab
"""
from pathlib import Path
import argparse, struct, zipfile, json, re

def uleb(data,off):
 val=0;shift=0
 while True:
  b=data[off];off+=1;val|=(b&127)<<shift
  if b<128:return val,off
  shift+=7

def dex_db_ctor(data):
 if not data.startswith(b'dex\n'):return []
 def u32(off):return struct.unpack_from('<I',data,off)[0]
 sc,so=struct.unpack_from('<II',data,0x38)
 tc,to=struct.unpack_from('<II',data,0x40)
 pc,po=struct.unpack_from('<II',data,0x48)
 mc,mo=struct.unpack_from('<II',data,0x58)
 cc,co=struct.unpack_from('<II',data,0x60)
 def string(i):
  off=u32(so+4*i);_,off=uleb(data,off)
  return data[off:data.index(0,off)].decode('utf-8',errors='replace')
 strings=[string(i) for i in range(sc)]
 types=[strings[u32(to+4*i)] for i in range(tc)]
 def proto(i):
  _,ret,params=struct.unpack_from('<III',data,po+12*i)
  args=[]
  if params:
   n=u32(params)
   args=[types[struct.unpack_from('<H',data,params+4+2*j)[0]] for j in range(n)]
  return '('+''.join(args)+')'+types[ret]
 results=[]
 for i in range(cc):
  classidx,access,superidx,interface,source,ann,off,static=struct.unpack_from('<8I',data,co+32*i)
  if types[classidx]!='Landroidx/work/impl/WorkDatabase_Impl;':continue
  if not off:return [{'class':types[classidx],'classAccess':access,'methods':[]}]
  sf,off=uleb(data,off);inf,off=uleb(data,off);dm,off=uleb(data,off);vm,off=uleb(data,off)
  for _ in range(sf+inf):
   _,off=uleb(data,off);_,off=uleb(data,off)
  methods=[]
  for count in [dm,vm]:
   methodidx=0
   for _ in range(count):
    diff,off=uleb(data,off);flags,off=uleb(data,off);code,off=uleb(data,off);methodidx+=diff
    cls,prot,name=struct.unpack_from('<HHI',data,mo+8*methodidx)
    methods.append({'name':strings[name],'descriptor':proto(prot),'access':flags,'codeOffset':code})
  results.append({'class':types[classidx],'classAccess':access,'constructor':[m for m in methods if m['name']=='<init>']})
 return results

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('artifact',type=Path)
p=parser.parse_args().artifact
result=[]
with zipfile.ZipFile(p) as z:
 for n in z.namelist():
  if re.fullmatch(r'(?:base/dex/)?classes\d*\.dex',n):
   result.extend({'dex':n,**r} for r in dex_db_ctor(z.read(n)))
kept=any(m['descriptor']=='()V' and m['access']&1 and m['codeOffset'] for r in result for m in r.get('constructor',[]))
print(json.dumps({'artifact':str(p),'workDatabaseImpl':result,'publicNoArgConstructorPresent':bool(kept)}))
if not kept:
 raise SystemExit('FAIL: release artifact cannot construct WorkManager Room database; do not publish.')
