"""One inline value map drives two differently shaped applications."""
import os
import termios
import unittest

from test_compositions import RecipeSession


class InlineValuesTests(unittest.TestCase):
    def session(self, variant, term='xterm-256color'):
        session = RecipeSession(self, variant, fixture='inline-values.zsh', term=term)
        self.addCleanup(session.close)
        return session

    def screen(self, session, *args, **kwargs):
        tag, frame = session.advance(*args, **kwargs)
        self.assertEqual(tag, 'frame')
        return bytes.fromhex(frame).decode()

    def finished(self, session, packet):
        self.assertEqual(packet, ['done'])
        self.assertEqual(termios.tcgetattr(session.terminal), session.baseline)
        _, status = os.waitpid(session.pid, 0)
        session.reaped = True
        self.assertEqual(os.waitstatus_to_exitcode(status), 0)

    def test_geometry_unicode_validation_and_repaint(self):
        session = self.session('contract')
        self.finished(session, session.advance())

    def test_retention_sentence_and_dates_agree(self):
        s = self.session('calendar')
        self.assertIn('Keep from June 24', self.screen(s))
        self.assertIn('8 kept', self.screen(s, b'l'))
        self.assertIn('7 kept', self.screen(s, b'\x1b'))
        self.screen(s, b'\t')
        earlier = self.screen(s, b'h')
        self.assertIn('Keep from June 23', earlier)
        self.assertIn('8 kept', earlier)
        self.assertIn('Saved cutoff: June 23', self.screen(s, b'\r'))
        self.screen(s, size=(16, 38))
        # June 16 is Tuesday in week 3; its date field starts at (6,8).
        picked = self.screen(s, b'\x1b[<0;7;9M\x1b[<0;7;9m')
        self.assertIn('15 kept / 15 expire', picked)
        self.assertIn('7 more kept', picked)
        # After reflow the named value is on row 3. Clicking it restores
        # sentence navigation (Right adds a day instead of advancing the date).
        self.screen(s, b'\x1b[<0;2;4M\x1b[<0;2;4m')
        self.assertIn('16 kept', self.screen(s, b'l'))
        self.assertIn('Resize', self.screen(s, size=(5, 20)))
        self.assertIn('Keep from June 15', self.screen(s, size=(24, 80)))
        self.assertIn('Keep from June 23', self.screen(s, b'\x1b'))
        self.finished(s, s.advance(b'q'))

    def test_monochrome_policy_endpoints(self):
        s = self.session('mono', term='vt100')
        self.screen(s)
        self.screen(s, b'\t')
        for _ in range(5):
            first = self.screen(s, b'k')
        self.assertIn('30 kept', first)
        self.assertIn('>01', first)
        for _ in range(5):
            last = self.screen(s, b'j')
        self.assertIn('1 kept', last)
        self.assertIn('>30', last)
        self.finished(s, s.advance(b'q'))

    def test_score_uses_same_focus_and_hit_contract(self):
        s = self.session('score')
        self.assertIn('offset by 2 beats', self.screen(s))
        self.screen(s, b'\t')
        self.screen(s, b'h')
        self.assertIn('2 / 16', self.screen(s, b'h'))
        self.screen(s, size=(16, 38))
        self.screen(s, b'\x1b[<0;8;7M\x1b[<0;8;7m')
        self.assertIn('Kick hits every 4', self.screen(s, b'\x1b'))
        self.finished(s, s.advance(b'q'))
