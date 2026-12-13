#!/usr/bin/env python3
"""modstrip.py: comments in the MODULE.TXT files of the repository.

A line that starts with ';' in a MODULE.TXT is a comment (the description of the section below it: see
scripts/chkmsg.py, which wants one above every [NAME]). The board does not read comments: they are taken out when the
module is shipped (the module is loaded whole into the REU, and its size is limited: 8,940 bytes for GLOBAL).

  python3 scripts/modstrip.py strip <in> <out>      one file
  python3 scripts/modstrip.py stage <src> <dst>     a copy of the tree <src> (system/) with every MODULE.TXT stripped
  python3 scripts/modstrip.py put <local> <remote>  strip and FTP to the board (anonymous), e.g. put system/boards/MODULE.TXT /SD/U64BBS/SYSTEM/boards/MODULE.TXT
Used as a module: strip(bytes), read(path) (a MODULE.TXT stripped, any other file as it is).
"""
import os, re, shutil, sys

def strip(b):
    """b without the lines that start with ';' (the line ends of the others are kept as they are)"""
    return re.sub(rb'(?m)^;[^\n]*\n?', b'', b)

def read(path):
    b = open(path, 'rb').read()
    return strip(b) if os.path.basename(path).upper() == 'MODULE.TXT' else b

def stage(src, dst):
    if os.path.exists(dst):
        shutil.rmtree(dst)
    for dp, dn, fn in os.walk(src):
        rel = os.path.relpath(dp, src)
        os.makedirs(os.path.join(dst, rel), exist_ok=True)
        for f in fn:
            open(os.path.join(dst, rel, f), 'wb').write(read(os.path.join(dp, f)))

def put(local, remote, host='192.168.1.64'):
    """strip and FTP to the board with curl (the board's FTP server refuses Python's ftplib: 452)"""
    import subprocess, tempfile
    t = tempfile.NamedTemporaryFile(delete=False)
    t.write(read(local)); t.close()
    try:
        subprocess.run(['curl', '-s', '--fail', '--max-time', '60', '-T', t.name, 'ftp://%s%s' % (host, remote)], check=True)
    finally:
        os.unlink(t.name)

if __name__ == '__main__':
    a = sys.argv[1:]
    if len(a) == 3 and a[0] == 'strip':
        open(a[2], 'wb').write(strip(open(a[1], 'rb').read()))
    elif len(a) == 3 and a[0] == 'stage':
        stage(a[1], a[2])
    elif len(a) == 3 and a[0] == 'put':
        put(a[1], a[2])
    else:
        print(__doc__); sys.exit(1)
