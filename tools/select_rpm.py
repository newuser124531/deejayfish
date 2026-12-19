"""Select exactly one main application ARM64 RPM. Reject ambiguity."""
from pathlib import Path
import sys


def select_rpm(root):
    root = Path(root)
    files = sorted(p for p in root.rglob('harbour-deejayfish-1.1.16-3*.aarch64.rpm')
                   if (p.name == 'harbour-deejayfish-1.1.16-3.aarch64.rpm' or p.name.startswith('harbour-deejayfish-1.1.16-3.'))
                   and p.is_file() and not p.is_symlink()
                   and root.resolve() in p.resolve().parents)
    if len(files) != 1:
        raise ValueError('Expected exactly one main application RPM, found %d' % len(files))
    return files[0]


if __name__ == '__main__':
    try:
        print(select_rpm('RPMS'))
    except ValueError as exc:
        sys.exit(str(exc))
