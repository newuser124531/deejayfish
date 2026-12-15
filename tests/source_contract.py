"""Verify protected implementation bytes against the reviewed 1.0.0 baseline."""
import hashlib
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]

def verify(test, prefixes=(), names=()):
    count = 0
    for line in (ROOT/'tests/protected-source.sha256').read_text().splitlines():
        checksum, name = line.split('  ', 1)
        if name.startswith(prefixes) or name in names:
            test.assertEqual(hashlib.sha256((ROOT/name).read_bytes()).hexdigest(), checksum, name)
            count += 1
    test.assertGreater(count, 0)
