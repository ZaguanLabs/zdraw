"""Follow a wide glyph and inspect the fresh replay on both layouts."""
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
import sys
import unittest
from unittest.mock import patch

from test_compositions import RecipeSession
from test_features import ROOT

sys.path.insert(0, str(ROOT / 'scripts'))
import cell_history


class CellHistoryTests(unittest.TestCase):
    def test_comparison_distinguishes_different_frames_and_events(self):
        before = [{'context': {'features': '61'}, 'events': [], 'frame': 'original'}]
        after = [{'context': {'features': '62'}, 'events': ['paste'], 'frame': 'changed'}]
        self.assertEqual(list(cell_history.comparison(before, after)), [
            'Frames differ at 0', 'Events differ at 0', 'Startup context differs',
            '  + b', '  - a',
        ])
        self.assertEqual(list(cell_history.comparison(before, before)), [
            'Frames match', 'Events match', 'Startup context matches',
        ])

    def test_saved_history_survives_failed_local_replay(self):
        output, diagnostic = StringIO(), StringIO()
        with patch.object(cell_history.replay, 'capture', side_effect=ValueError('recipe exited')):
            with redirect_stdout(output), redirect_stderr(diagnostic):
                cell_history.main()
        self.assertIn('Local replay unavailable', output.getvalue())
        self.assertIn('step\t5\tpaste end', output.getvalue())
        self.assertIn('recipe exited', diagnostic.getvalue())

    def test_follow_paste_across_resize(self):
        session = RecipeSession(self, 'form', fixture='cell-history.zsh')

        def screen(*args, **kwargs):
            fields = session.advance(*args, **kwargs)
            self.assertEqual(fields[0], 'frame', bytes(session.output[-2000:]))
            return bytes.fromhex(fields[1]).decode()

        try:
            wide = screen()
            self.assertIn('Step 9/10', wide)
            self.assertIn('Step  Cell    Event', wide)
            self.assertIn('Recorded form', wide)
            self.assertIn('Cell 4,3  界', wide)
            self.assertIn('Cell 4,4  界', screen(b'l'))
            self.assertIn('Step 8/10', screen(b'['))
            self.assertIn('Step 5/10  paste end', screen(b'['))
            narrow = screen(size=(16, 38))
            self.assertIn('Cell 4,4  界', narrow)
            self.assertNotIn('Step  Cell    Event', narrow)
            timeline = screen(b'\t')
            self.assertIn('paste data  e7', timeline)
            self.assertIn('paste data  95 8c', timeline)
            self.assertIn('Input 95 8c   Cell 4,4  space', screen(b','))
            self.assertIn('Step 5/10  paste end', screen(b']'))
            report = screen(b'c')
            self.assertIn('Frames match', report)
            self.assertIn('Events match', report)
            self.assertIn('Startup context', report)
            self.assertIn('resize', screen(size=(6, 20)).lower())
            self.assertIn('Frames match', screen(size=(24, 80)))
            self.assertIn('Step 5/10', screen(b'c'))
            session.finish()
        finally:
            session.close()
