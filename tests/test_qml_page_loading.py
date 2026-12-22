"""Guard the signal-handler syntax that broke shared library/search navigation in 0.5.0.

These are source regressions, not a substitute for loading the pages in Sailfish.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class BrowsePageSyntaxTests(unittest.TestCase):
    def test_collection_filters_use_explicit_signal_blocks(self):
        source = (ROOT / 'qml/pages/BrowsePage.qml').read_text()
        guards = [
            r'albumGridView\.visible && !page\.fixedCollectionHeader && ',
            r'list\.visible && !page\.fixedCollectionHeader && !page\.playlistSearch && page\.kind!=="offline" && ',
            r'page\.playlistSearch && ',
        ]
        for guard in guards:
            with self.subTest(guard=guard):
                pattern = (r'onTextChanged:\s*\{\s*if\s*\(' + guard +
                           r'page\.localFilter!==text\)\s*\{\s*page\.localFilter\s*=\s*text;\s*localFilterTimer\.restart\(\);?\s*\}\s*\}\s*EnterKey\.onClicked:')
                self.assertRegex(source, pattern)
        self.assertIn('interval: 120; repeat: false; onTriggered: { page.rebuild();', source)
        self.assertIn('autoScrollEnabled: false; canHide: false', source)

    def test_no_original_unbraced_conditional_handler_with_trailing_separator(self):
        for path in (ROOT / 'qml').rglob('*.qml'):
            with self.subTest(path=path.name):
                self.assertNotRegex(path.read_text(), r'onTextChanged:\s*if\([^\n]*\}\s*;\s*EnterKey\.onClicked:')
