#!/usr/bin/env python3
"""Copy only verified release source into a new repository directory."""
from pathlib import Path, PurePosixPath
import hashlib, shutil, sys
ROOT=Path(__file__).resolve().parents[1]
def prepare(dest):
    names=(ROOT/'RELEASE-FILES.txt').read_text().splitlines()
    sums=dict((name,digest) for digest,name in (line.split('  ',1) for line in (ROOT/'SOURCE-SHA256SUMS').read_text().splitlines()))
    if len(names)!=len(set(names)) or set(names)!=set(sums)|{'SOURCE-SHA256SUMS'} or 'RELEASE-FILES.txt' not in sums:
        raise ValueError('Invalid source inventory')
    if dest.exists() or dest.is_symlink():raise ValueError('Repository destination already exists')
    for name in names:
        rel=PurePosixPath(name);src=ROOT/name
        if rel.is_absolute() or '..' in rel.parts or '.git' in rel.parts or src.is_symlink() or not src.is_file() or not src.resolve().is_relative_to(ROOT):
            raise ValueError('Unsafe inventory path: '+name)
        if name in sums and hashlib.sha256(src.read_bytes()).hexdigest()!=sums[name]:raise ValueError('Source checksum mismatch: '+name)
    dest.mkdir(parents=True)
    for name in names:
        target=dest/name;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/name,target)
    print('Prepared exact source inventory:',dest)
if __name__=='__main__':
    if len(sys.argv)!=2:sys.exit('Usage: python3 tools/prepare-private-repo.py NEW_DIRECTORY')
    try:prepare(Path(sys.argv[1]).expanduser().absolute())
    except (OSError,ValueError) as exc:sys.exit('Preparation refused: '+str(exc))
