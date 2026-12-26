#!/usr/bin/env python3
"""Offline unit tests for scripts/wallpaper-colors.py.

Run: python3 tests/test_wallpaper_colors.py
Needs python-pillow. Generates its own images in a temp dir.
"""

import importlib.util
import os
import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location('wc', ROOT / 'scripts' / 'wallpaper-colors.py')
wc = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(wc)

from PIL import Image  # noqa: E402

HEX = re.compile(r'^#[0-9a-f]{6}$')

CSS_TEMPLATE = """/* user stuff */
@define-color something-else #123456;
/* >>> xfce4-panel-rice BEGIN (managed) >>> */
@define-color panel-accent-color #cba6f7;
@define-color panel-fg-color alpha(#cdd6f4, 0.9);
@define-color panel-bg-color #1e1e2e;
/* <<< xfce4-panel-rice END <<< */
body { color: red; }
"""


class ExtractColorsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def _solid(self, name, rgb, size=(200, 120)):
        path = self.dir / name
        Image.new('RGB', size, rgb).save(path)
        return str(path)

    def test_solid_dark_blue_gives_valid_hex(self):
        accent, bg, fg = wc.extract_colors(self._solid('blue.png', (20, 40, 120)))
        for c in (accent, bg, fg):
            self.assertRegex(c, HEX)
        self.assertLessEqual(int(bg[1:3], 16) + int(bg[3:5], 16) + int(bg[5:7], 16), 3 * 255)

    def test_colorful_image_accent_is_saturated(self):
        img = Image.new('RGB', (100, 100))
        px = img.load()
        for x in range(100):
            for y in range(100):
                px[x, y] = (230, 60, 60) if x < 60 else (30, 30, 35)
        path = self.dir / 'red.png'
        img.save(path)
        accent, _, _ = wc.extract_colors(str(path))
        r, g, b = (int(accent[i:i + 2], 16) for i in (1, 3, 5))
        self.assertGreater(r, g)
        self.assertGreater(r, b)

    def test_invalid_image_returns_none(self):
        bad = self.dir / 'broken.png'
        bad.write_bytes(b'this is not an image')
        self.assertIsNone(wc.extract_colors(str(bad)))

    def test_missing_image_returns_none(self):
        self.assertIsNone(wc.extract_colors(str(self.dir / 'nope.png')))

    def test_repo_wallpaper_samples_if_present(self):
        # Optional: upstream wallpapers may be copied to tests/samples/ for manual runs.
        samples = ROOT / 'tests' / 'samples'
        if not samples.is_dir():
            self.skipTest('no tests/samples directory')
        files = sorted(samples.glob('*.png'))[:3]
        for f in files:
            result = wc.extract_colors(str(f))
            self.assertIsNotNone(result)
            for c in result:
                self.assertRegex(c, HEX)


class RewriteBlockTests(unittest.TestCase):
    def test_only_managed_block_changes(self):
        new, ok = wc.rewrite_managed_block(CSS_TEMPLATE, '#11ff22', '#0a0b0c', '#eeeeee')
        self.assertTrue(ok)
        self.assertIn('@define-color panel-accent-color #11ff22;', new)
        self.assertIn('@define-color panel-bg-color #0a0b0c;', new)
        self.assertIn('alpha(#eeeeee, 0.9);', new)
        # text outside the block is untouched
        self.assertIn('@define-color something-else #123456;', new)
        self.assertIn('body { color: red; }', new)

    def test_missing_block_is_refused(self):
        css = '@define-color panel-accent-color #cba6f7;\n'
        new, ok = wc.rewrite_managed_block(css, '#000000', '#000000', '#000000')
        self.assertFalse(ok)
        self.assertEqual(new, css)

    def test_idempotent(self):
        once, _ = wc.rewrite_managed_block(CSS_TEMPLATE, '#11ff22', '#0a0b0c', '#eeeeee')
        twice, _ = wc.rewrite_managed_block(once, '#11ff22', '#0a0b0c', '#eeeeee')
        self.assertEqual(once, twice)


class UpdateFileTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.css = Path(self.tmp.name) / 'gtk.css'
        self.css.write_text(CSS_TEMPLATE, encoding='utf-8')
        os.environ['XDG_RUNTIME_DIR'] = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def test_dry_run_writes_nothing(self):
        before = self.css.read_text()
        ok = wc.update_gtk_css('#11ff22', '#0a0b0c', '#eeeeee', self.css,
                               restart_panel=False, dry_run=True)
        self.assertTrue(ok)
        self.assertEqual(self.css.read_text(), before)

    def test_write_without_restart(self):
        ok = wc.update_gtk_css('#11ff22', '#0a0b0c', '#eeeeee', self.css, restart_panel=False)
        self.assertTrue(ok)
        self.assertIn('#11ff22', self.css.read_text())

    def test_missing_css_file(self):
        ok = wc.update_gtk_css('#000000', '#000000', '#000000', Path(self.tmp.name) / 'none.css',
                               restart_panel=False)
        self.assertFalse(ok)


if __name__ == '__main__':
    sys.exit(0 if unittest.main(exit=False).result.wasSuccessful() else 1)
