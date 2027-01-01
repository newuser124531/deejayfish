#!/usr/bin/env python3
"""Create a local release distribution from a verified source ZIP and audited RPM.

No device access, no credential collection and no RPM script execution.
Native SDK inventory is preserved separately from the Go component BOM.
"""
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import sys
import tempfile
from urllib.parse import quote
import zipfile

from select_rpm import select_rpm

ROOT = Path(__file__).resolve().parents[1]
FOLDER = 'newuser-deejay-d-1.1.27'
IMAGE = 'sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008'
PROVENANCE = ('go-modules.json', 'go.mod', 'go.sum', 'go-version.txt',
              'builder-packages.tsv', 'security-scan-status.txt',
              'govulncheck.txt', 'govulncheck-passed.txt', 'source-sha256sums.txt')
REV = 'a32bef06b86b0eb7b62f69ca60b2574b3c402e73'
INSTALL_RECEIPT = 'rpm-clean-install-sha256.txt'


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def verify_source(root, archive):
    names = (root / 'RELEASE-FILES.txt').read_text().splitlines()
    if not names or len(names) != len(set(names)) or not {'SOURCE-SHA256SUMS', 'RELEASE-FILES.txt'}.issubset(names):
        raise ValueError('Invalid release file inventory')
    expected = {FOLDER + '/' + name for name in names}
    with zipfile.ZipFile(archive) as z:
        infos = [i for i in z.infolist() if not i.is_dir()]
        if len(infos) != len(expected) or {i.filename for i in infos} != expected:
            raise ValueError('Source ZIP does not match the release inventory')
        for info in infos:
            path = PurePosixPath(info.filename)
            if path.is_absolute() or '..' in path.parts or stat.S_ISLNK(info.external_attr >> 16):
                raise ValueError('Unsafe archive member')
            local = root.joinpath(*path.parts[1:])
            if not local.is_file() or local.is_symlink() or hashlib.sha256(z.read(info)).hexdigest() != digest(local):
                raise ValueError('Source tree differs from archive: ' + info.filename)
    sums = {}
    for line in (root / 'SOURCE-SHA256SUMS').read_text().splitlines():
        value, name = line.split('  ', 1)
        if name in sums or len(value) != 64:
            raise ValueError('Invalid source checksum manifest')
        sums[name] = value
    if set(sums) != set(names) - {'SOURCE-SHA256SUMS'}:
        raise ValueError('Source checksum manifest is incomplete')
    for name, value in sums.items():
        if digest(root / name) != value:
            raise ValueError('Source checksum mismatch: ' + name)


def parse_modules(raw):
    decoder = json.JSONDecoder()
    values = []
    while raw.strip():
        raw = raw.lstrip()
        item, end = decoder.raw_decode(raw)
        if not isinstance(item, dict) or not isinstance(item.get('Path'), str) or item.get('Replace'):
            raise ValueError('Unexpected or replaced Go module')
        values.append(item)
        raw = raw[end:]
    if not values or sum(bool(m.get('Main')) for m in values) != 1:
        raise ValueError('Missing or ambiguous Go main module')
    if len({m['Path'] for m in values}) != len(values):
        raise ValueError('Duplicate Go module')
    return values


def make_bom(modules, go_version):
    components = []
    for item in modules:
        path = item['Path']
        version = 'v3.2.1' if item.get('Main') else item.get('Version')
        if not version:
            raise ValueError('Unversioned dependency: ' + path)
        props = [{'name': 'deejayfish:upstream-revision', 'value': REV}] if item.get('Main') else []
        for key in ('Sum', 'GoModSum'):
            if item.get(key):
                props.append({'name': 'go:' + key, 'value': item[key]})
        component = {'type': 'library', 'name': path, 'version': version,
                     'purl': 'pkg:golang/' + quote(path, safe='/') + '@' + quote(version, safe='')}
        if props:
            component['properties'] = props
        components.append(component)
    components.append({'type': 'library', 'name': 'Go standard library', 'version': go_version})
    return {'bomFormat': 'CycloneDX', 'specVersion': '1.5', 'version': 1,
            'metadata': {'component': {'type': 'application', 'name': 'Newuser Deejay D', 'version': '1.1.27'},
                         'properties': [{'name': 'deejayfish:scope', 'value': 'Resolved Go module inventory; native SDK packages are recorded separately; not a complete native SBOM.'}]},
            'components': components}


def read_rpm_file(rpm, member):
    # Both path spellings occur in RPM cpio payloads. Extract only one known file to stdout.
    cmd = ['docker', 'run', '--rm', '--pull=never', '--platform', 'linux/arm64', '--network', 'none',
           '--read-only', '--cap-drop', 'ALL', '--security-opt', 'no-new-privileges',
           '-v', str(rpm.parent.resolve()) + ':/rpms:ro', '--entrypoint', '/bin/sh', IMAGE,
           '-c', 'set -eu; rpm2cpio "$1" | cpio -i --quiet --to-stdout "$2" "./$2"',
           'sh', '/rpms/' + rpm.name, member]
    data = subprocess.run(cmd, check=True, stdout=subprocess.PIPE).stdout
    if not data:
        raise ValueError('Missing RPM provenance: ' + member)
    return data


def curate(archive, destination):
    verify_source(ROOT, archive)
    rpm = select_rpm(ROOT / 'RPMS')
    receipt = ROOT / 'RPMS/.verified-sha256'
    rpm_digest = digest(rpm)
    if receipt.is_symlink() or not receipt.is_file() or receipt.read_text().split()[:1] != [rpm_digest]:
        raise ValueError('RPM does not match inspected build receipt')
    install_check = rpm.with_name('.verified-install-sha256')
    install_receipt = f'{rpm_digest}  {rpm.name}\n'
    if install_check.is_symlink() or not install_check.is_file() or install_check.read_text() != install_receipt:
        raise ValueError('Run the SDK clean-install check against this exact RPM before curation')
    subprocess.run(['sh', str(ROOT / 'tools/inspect-rpm.sh'), str(rpm)],
                   env=dict(os.environ, OD_SECURITY_SCAN='1'), check=True)
    prefix = 'usr/share/harbour-deejayd/'
    payload = {name: read_rpm_file(rpm, prefix + 'build-provenance/' + name) for name in PROVENANCE}
    payload['upstream-revision.txt'] = read_rpm_file(rpm, prefix + 'upstream-revision.txt')
    payload[INSTALL_RECEIPT] = install_receipt.encode()
    if payload['source-sha256sums.txt'] != (ROOT / 'SOURCE-SHA256SUMS').read_bytes():
        raise ValueError('RPM source checksum manifest does not match this source release')
    if payload['upstream-revision.txt'].decode().strip() != 'v3.2.1 ' + REV:
        raise ValueError('Unexpected upstream revision in RPM')
    if b'govulncheck v1.10.0: passed' not in payload['security-scan-status.txt'] or b'Successful source-mode Go vulnerability scan' not in payload['govulncheck-passed.txt']:
        raise ValueError('Missing successful audited scan status')
    go = payload['go-version.txt'].decode().strip().split()
    if go != ['go', 'version', 'go1.27.5', 'linux/arm64']:
        raise ValueError('Unexpected Go toolchain in RPM')
    bom = make_bom(parse_modules(payload['go-modules.json'].decode()), go[2][2:])
    if destination.exists() or destination.is_symlink():
        raise ValueError('Destination already exists; refusing overwrite')
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.deejayfish-', dir=destination.parent) as tmp:
        staged = Path(tmp) / 'release'
        staged.mkdir()
        shutil.copyfile(archive, staged / (FOLDER + '.zip'))
        shutil.copyfile(rpm, staged / rpm.name)
        provenance = staged / 'build-provenance'
        provenance.mkdir()
        for name, data in payload.items():
            (provenance / name).write_bytes(data)
        (staged / 'SBOM.json').write_text(json.dumps(bom, indent=2) + '\n')
        for name in ('RELEASE-NOTES.md', 'RELEASE-CHECKLIST.md', 'THIRD-PARTY-NOTICES.md', 'SECURITY.md'):
            shutil.copyfile(ROOT / name, staged / name)
        (staged / 'SHA256SUMS').write_text(''.join(digest(p) + '  ' + p.relative_to(staged).as_posix() + '\n'
                                                  for p in sorted(staged.rglob('*')) if p.is_file()))
        staged.rename(destination)
    print('Curated release distribution:', destination)
    print('Record device/security acceptance separately; release status is not certification.')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit('Usage: python3 tools/curate-release.py SOURCE_ZIP NEW_RELEASE_DIRECTORY')
    try:
        curate(Path(sys.argv[1]).expanduser().resolve(), Path(sys.argv[2]).expanduser().absolute())
    except (OSError, ValueError, IndexError, subprocess.CalledProcessError, zipfile.BadZipFile) as exc:
        sys.exit('Curation refused: ' + str(exc))
