"""Lumen's Neovim (nvim/) and kitty setup: what can be checked without downloading plugins."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
NVIM = shutil.which('nvim')


def recent():
    try:
        out = subprocess.run([NVIM, '--version'], capture_output=True, text=True, timeout=10).stdout
        return tuple(map(int, re.search(r'v(\d+)\.(\d+)', out).groups())) >= (0, 12)
    except (AttributeError, OSError, TypeError, subprocess.SubprocessError):
        return False


@unittest.skipUnless(recent(), 'Neovim 0.12 or newer is not installed')
class NvimTest(unittest.TestCase):
    def lua(self, code, *args):
        with tempfile.TemporaryDirectory() as tmp:
            script = Path(tmp) / 't.lua'
            script.write_text(f'vim.opt.rtp:prepend("{ROOT}/nvim")\n' + code)
            env = dict(os.environ, XDG_STATE_HOME=tmp, LUMEN_ROOT=str(ROOT))
            env.pop('KITTY_WINDOW_ID', None)
            r = subprocess.run([NVIM, '--clean', '--headless', '-l', str(script), *args], capture_output=True, text=True, env=env, timeout=20)
            self.assertEqual(r.returncode, 0, r.stderr)
            return (r.stdout + r.stderr).strip()

    def test_every_file_parses(self):
        for f in (ROOT / 'nvim').rglob('*.lua'):
            self.lua(f'assert(loadfile("{f}"))')

    def test_theme_applies(self):
        for name in ('zed', 'lumen'):
            out = self.lua(f'require("lumen.theme").apply("{name}") print(vim.api.nvim_get_hl(0, {{ name = "Normal" }}).bg ~= nil)')
            self.assertIn('true', out)

    def test_autosave_never_overwrites_a_newer_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp) / 'a.txt'
            f.write_text('one\n')
            out = self.lua(f'''
                vim.notify = function(m) print("told") end
                local files = require("lumen.files")
                vim.cmd.edit("{f}")
                vim.api.nvim_buf_set_lines(0, 0, -1, false, {{ "mine" }})
                files.save(vim.api.nvim_get_current_buf())
                print(vim.fn.readfile("{f}")[1])
                vim.fn.system({{ "sh", "-c", "sleep 0.02; echo theirs, longer > {f}" }})
                vim.api.nvim_buf_set_lines(0, 0, -1, false, {{ "mine again" }})
                files.save(vim.api.nvim_get_current_buf())
                print(vim.fn.readfile("{f}")[1])''')
            self.assertEqual(out.split('\n'), ['mine', 'told', 'theirs, longer'])


class KittyTest(unittest.TestCase):
    conf = (ROOT / 'kitty/kitty.conf').read_text()

    def test_programs_can_only_change_the_margin_and_focus(self):
        self.assertIn('\nallow_remote_control password\n', self.conf)
        self.assertEqual(re.findall(r'^remote_control_password (.*)$', self.conf, re.M), ['"" set-spacing focus-window'])

    def test_scripts_exist(self):
        for name in re.findall(r'~/\.config/lumen/(scripts/\S+)', self.conf):
            self.assertTrue(os.access(ROOT / name, os.X_OK), name)

    def test_editor_gets_the_keys_kitty_would_take(self):
        passed = set(re.findall(r'^map --when-focus-on var:in_editor (\S+)$', self.conf, re.M))
        self.assertLessEqual({'ctrl+shift+p', 'ctrl+shift+e', 'ctrl+shift+f', 'ctrl+shift+g', 'ctrl+tab'}, passed)


    def test_closing_asks_while_something_runs(self):
        self.assertIn('\nconfirm_os_window_close -1\n', self.conf)

    def test_config_has_no_mistakes(self):
        if not shutil.which('kitty'):
            self.skipTest('kitty is not installed')
        with tempfile.TemporaryDirectory() as d:
            own = Path(d) / 'kitty.conf'         # without the user's own file, which isn't ours to judge
            own.write_text(re.sub(r'^include .*$', '', self.conf, flags=re.M))
            code = ('import sys; from kitty.config import load_config; bad = []; '
                    f'load_config({str(own)!r}, accumulate_bad_lines=bad); '
                    'print([(b.number, b.line, str(b.exception)) for b in bad])')
            r = subprocess.run(['kitty', '+runpy', code], capture_output=True, text=True)
        self.assertEqual(r.stdout.strip(), '[]', r.stderr)

    def test_tab_names(self):
        if not shutil.which('kitty'):
            self.skipTest('kitty is not installed')
        code = (f'import sys; sys.path.insert(0, {str(ROOT / "kitty")!r}); import tab_bar as t; '
                'print([t.split_title(x) for x in ("\u2802 Fix it", "\u2733 Fix it", "npm run dev")], '
                't.short("~/Projects/lumen/"), t.short("me@box: ~/a/b"), t.short("vim a/b c"))')
        r = subprocess.run(['kitty', '+runpy', code], capture_output=True, text=True, env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
        self.assertEqual(r.stdout.strip(), "[('busy', 'Fix it'), ('', 'Fix it'), ('', 'npm run dev')] lumen b vim a/b c", r.stderr)


if __name__ == '__main__':
    unittest.main()
