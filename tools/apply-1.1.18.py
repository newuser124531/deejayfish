#!/usr/bin/env python3
"""Apply the verified 1.1.18 inventory to the published 1.1.17 commit."""
import argparse
import hashlib
import shutil
import subprocess
from pathlib import Path, PurePosixPath
ROOT=Path(__file__).resolve().parents[1]
BASE_COMMIT='cfba0f350820fd6405a94d82a712f1bcd71d3338'
BASE_MANIFEST='94c0472a55593f1f282615c55bf7708a83f2146db454c69c89b1c1c47a755720'
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def git(root,*args):return subprocess.check_output(['git','-C',str(root),*args],text=True).strip()
def inventory(root):
    names=(root/'RELEASE-FILES.txt').read_text().splitlines()
    pairs=[line.split('  ',1) for line in (root/'SOURCE-SHA256SUMS').read_text().splitlines()]
    sums={name:checksum for checksum,name in pairs}
    if len(set(names))!=len(names) or len(sums)!=len(pairs) or set(names)!=set(sums)|{'SOURCE-SHA256SUMS'} or 'RELEASE-FILES.txt' not in sums:raise ValueError('Invalid source inventory')
    for name in names:
        rel=PurePosixPath(name);p=root/name
        if rel.is_absolute() or '..' in rel.parts or '.git' in rel.parts or p.is_symlink() or not p.is_file() or not p.resolve().is_relative_to(root):raise ValueError('Unsafe inventory path: '+name)
        if name in sums and digest(p)!=sums[name]:raise ValueError('Checksum mismatch: '+name)
    return set(names)
def apply(repo,check):
    repo=repo.resolve()
    if Path(git(repo,'rev-parse','--show-toplevel')).resolve()!=repo or git(repo,'status','--porcelain') or git(repo,'branch','--show-current')!='main' or git(repo,'rev-parse','HEAD')!=BASE_COMMIT:
        raise ValueError('Expected clean main branch at the published 1.1.17 commit')
    if digest(repo/'SOURCE-SHA256SUMS')!=BASE_MANIFEST:raise ValueError('Expected the published 1.1.17 source manifest')
    before=inventory(repo);after=inventory(ROOT)
    if set(git(repo,'ls-files','-z').rstrip('\0').split('\0'))!=before:raise ValueError('Tracked paths differ from the base release inventory')
    # Refuse collisions with ignored files or directories, not just untracked ones.
    for name in after-before:
        target=repo/name
        if target.exists() or target.is_symlink() or any(p.is_symlink() for p in target.parents if p!=repo):raise ValueError('Destination already exists or has a linked parent: '+name)
    changed={name for name in after if name not in before or digest(ROOT/name)!=digest(repo/name)}
    if check:print('Verified 1.1.17 checkout; %d files to update, %d to remove.'%(len(changed),len(before-after)));return
    for name in sorted(before-after):(repo/name).unlink()
    for name in sorted(changed):
        dest=repo/name;dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(ROOT/name,dest)
    if inventory(repo)!=after:raise ValueError('Post-apply verification failed')
    print('Applied and verified 1.1.18:',repo)
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--check',action='store_true');parser.add_argument('repo',type=Path);args=parser.parse_args()
    try:apply(args.repo,args.check)
    except (OSError,ValueError,subprocess.CalledProcessError) as e:raise SystemExit('Upgrade refused: '+str(e))
