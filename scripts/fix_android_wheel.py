#!/usr/bin/env python3
import glob, os, zipfile, tempfile, shutil, subprocess, base64, csv, hashlib, io, re, sys

pyver = sys.argv[1]  # e.g. 3.11
cp = "cp" + pyver.replace(".", "")
whl = glob.glob('/tmp/wheels/*.whl')[0]
base = os.path.basename(whl)
parts = base.split('-')
# normalize platform tag
parts[-1] = 'android_24_arm64_v8a.whl'
# normalize python/abi tags for non-abi3
parts[2] = cp
parts[3] = cp
new_name = '-'.join(parts)

tmp = tempfile.mkdtemp()
with zipfile.ZipFile(whl) as z:
    z.extractall(tmp)

# rename .so files to Android's valid CPython extension suffix
want_suffix = f".cpython-{pyver.replace('.', '')}-aarch64-linux-android.so"
# also accept cpython-XYZ-...
for root, _, files in os.walk(tmp):
    for n in files:
        if not n.endswith('.so'):
            continue
        p = os.path.join(root, n)
        m = re.search(r'\.(cpython-\d+|cp\d+)[^.]*\.so$', n)
        if m and not n.endswith(want_suffix) and '.abi3.' not in n:
            new_n = n[:m.start()] + want_suffix
            os.rename(p, os.path.join(root, new_n))
            print(f'renamed {n} -> {new_n}')
        elif n.endswith('.abi3.so'):
            print(f'abi3 so kept: {n}')

# patch NEEDED
py_needed = f"libpython{pyver}.so" if pyver in ("3.13","3.14") else f"libpython{pyver}.so.1.0"
for root, _, files in os.walk(tmp):
    for n in sorted(files):
        if not n.endswith('.so'):
            continue
        p = os.path.join(root, n)
        needed = subprocess.check_output(['patchelf','--print-needed',p], text=True).splitlines()
        for lib in ('libc++_shared.so',):
            if lib in needed:
                subprocess.check_call(['patchelf','--remove-needed',lib,p])
                needed = [x for x in needed if x != lib]
        if not any(x.startswith('libpython') for x in needed):
            subprocess.check_call(['patchelf','--add-needed', py_needed, p])
            print(f'added NEEDED {py_needed} to {n}')
        print(n, 'NEEDED:', subprocess.check_output(['patchelf','--print-needed',p], text=True).split())

# update WHEEL
dist = [d for d in os.listdir(tmp) if d.endswith('.dist-info')][0]
wheel_file = os.path.join(tmp, dist, 'WHEEL')
txt = open(wheel_file).read()
txt = re.sub(r'^Tag: .*$', f'Tag: {cp}-{cp}-android_24_arm64_v8a', txt, flags=re.M)
open(wheel_file, 'w').write(txt)
print('--- WHEEL ---')
print(txt)

# repack
record = f"{dist}/RECORD"
out_fd, out_path = tempfile.mkstemp(suffix='.whl'); os.close(out_fd)
rows=[]
with zipfile.ZipFile(out_path,'w',zipfile.ZIP_DEFLATED) as z:
    for root,_,files in os.walk(tmp):
        for n in sorted(files):
            p=os.path.join(root,n); arc=os.path.relpath(p,tmp).replace(os.sep,'/')
            if arc==record: continue
            data=open(p,'rb').read()
            zi=zipfile.ZipInfo(arc,date_time=(2026,12,13,0,0,0)); zi.compress_type=zipfile.ZIP_DEFLATED; zi.external_attr=0o644<<16
            z.writestr(zi,data)
            h=base64.urlsafe_b64encode(hashlib.sha256(data).digest()).rstrip(b'=').decode()
            rows.append((arc,f'sha256={h}',str(len(data))))
    rows.append((record,'',''))
    buf=io.StringIO(); csv.writer(buf,lineterminator='\n').writerows(rows)
    z.writestr(record,buf.getvalue())

os.makedirs('/tmp/out', exist_ok=True)
final = os.path.join('/tmp/out', new_name)
shutil.move(out_path, final)
print('FINAL:', final)
