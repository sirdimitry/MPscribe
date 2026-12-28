import sys,zipfile,pathlib
base,dex,aar,out=sys.argv[1:]
with zipfile.ZipFile(out,'w') as z, zipfile.ZipFile(base) as b,zipfile.ZipFile(aar) as a:
 for info in b.infolist():z.writestr(info,b.read(info.filename))
 for p in pathlib.Path(dex).glob('classes*.dex'):z.write(p,p.name,compress_type=zipfile.ZIP_DEFLATED)
 for name in a.namelist():
  if name.startswith(('jni/arm64-v8a/','jni/x86_64/')) and name.endswith('.so'):z.writestr(name.replace('jni/','lib/',1),a.read(name),compress_type=zipfile.ZIP_DEFLATED)
