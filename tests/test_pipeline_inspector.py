"""A release path retains its ID through a rename, collision and terminal resize."""
import csv
import os
import subprocess
import termios
import unittest

from test_compositions import RecipeSession
from test_features import ROOT, ZSH


class PipelineInspectorTests(unittest.TestCase):
    def test_trace_explains_every_output_and_rejection(self):
        trace = subprocess.check_output(
            [ZSH, '-df', ROOT / 'examples/pipeline-inspector.zsh', '--trace'], text=True)
        records = list(csv.DictReader(trace.splitlines(), delimiter='\t'))
        self.assertEqual([r['id'] for r in records], [str(i) for i in range(1, 13)])
        self.assertEqual([r['id'] for r in records if r['decision'] == 'dropped'],
                         ['2', '5', '8', '9'])
        self.assertEqual(records[0]['output'], records[1]['normalize'])
        self.assertEqual(records[1]['reason'], 'Name already kept by #1')
        self.assertEqual(records[4]['reason'], 'Backup suffix (~)')
        for record in records:
            self.assertEqual(record['output'], record['normalize'] if record['decision'] == 'kept' else '')

    def test_follow_and_inspect_peers(self):
        s = RecipeSession(self, 'view', fixture='pipeline-inspector.zsh', term='vt100')

        def screen(*args, **kwargs):
            kind, frame = s.advance(*args, **kwargs)
            self.assertEqual(kind, 'frame')
            return bytes.fromhex(frame).decode()

        try:
            self.assertIn('Record #2 / Discover', screen())
            normalized = screen(b'l')
            self.assertIn('./Guide/Quick Start.md', normalized)
            self.assertIn('guide/quick-start.md', normalized)
            narrow = screen(size=(16, 38))
            self.assertIn('Record #2 / Normalize', narrow)
            self.assertNotIn('All source records', narrow)
            filtered = screen(b'l')
            self.assertIn('(no manifest entry)', filtered)
            self.assertIn('Name already kept by #1', filtered)
            screen(b'd')
            self.assertIn('Dropped records (4)', screen(b'\t'))
            peers = screen(size=(24, 80))
            self.assertIn('Record #2 / Filter / dropped', peers)
            self.assertIn('Backup suffix (~)', screen(b'j'))
            self.assertIn('Name already kept by #4', screen(b'j'))
            self.assertIn('Resize', screen(size=(6, 20)))
            self.assertIn('Record #8', screen(size=(24, 80)))
            self.assertIn('Record #4 / Filter / kept', screen(b'w'))
            s.finish()
        finally:
            s.close()

    def test_pick_quoting_and_cancellation(self):
        for variant in ('pick', 'cancel'):
            with self.subTest(variant=variant):
                s = RecipeSession(self, variant, fixture='pipeline-inspector.zsh')
                try:
                    s.advance()
                    if variant == 'cancel':
                        s.finish()
                        continue
                    s.advance(b'j')
                    s.advance(b'j')
                    kind, word = s.advance(b'\r')
                    self.assertEqual(kind, 'word')
                    quoted = bytes.fromhex(word).decode()
                    parsed = subprocess.check_output(
                        [ZSH, '-dfc', 'words=(${(z)1}); (( ${#words} == 1 )) && print -rn -- ${(Q)words[1]}',
                         'parse-word', quoted], text=True)
                    self.assertEqual(parsed, "./Notes/What's New [v2].md")
                    self.assertEqual(s.read(), ['done'])
                    self.assertEqual(termios.tcgetattr(s.terminal), s.baseline)
                    _, result = os.waitpid(s.pid, 0)
                    s.reaped = True
                    self.assertEqual(os.waitstatus_to_exitcode(result), 0)
                finally:
                    s.close()
