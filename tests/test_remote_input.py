"""The phone as a mouse and keyboard: what it asks for, as kernel events, and through a real portal on its own bus."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("remote_input", ROOT / "scripts/remote-input.py")
R = importlib.util.module_from_spec(spec)
spec.loader.exec_module(R)
PORTAL = next((p for p in ("/usr/libexec/xdg-desktop-portal", "/usr/lib/xdg-desktop-portal") if os.path.exists(p)), None)


class Hands:
    def __init__(self): self.did = []
    def emit(self, *ev): self.did += ev


class Events(unittest.TestCase):
    def setUp(self):
        self.h, self.typed = Hands(), []
        self.i = R.Input(self.h, True, self.typed.append)

    def test_small_movements_add_up(self):
        for _ in range(10):
            self.i.move(0.25, -0.5)
        self.assertEqual((sum(v for t, c, v in self.h.did if c == R.REL_X), sum(v for t, c, v in self.h.did if c == R.REL_Y)), (2, -5))

    def test_scroll(self):
        for _ in range(3):
            self.i.scroll(0, 5)                    # 15 px down: one notch
        self.assertEqual([e for e in self.h.did if e[1] == R.REL_WHEEL], [(2, R.REL_WHEEL, -1)])
        self.assertEqual(sum(v for t, c, v in self.h.did if c == R.REL_WHEEL_HI), -120)

    def test_characters(self):
        self.i.sym(ord("A"), True); self.i.sym(ord("A"), False)
        self.assertEqual(self.h.did, [(1, 42, 1), (1, 30, 1), (1, 30, 0), (1, 42, 0)])
        self.i.sym(0xE9, True); self.i.sym(0xE9, False)
        self.i.sym(0x010020B9, True)
        self.assertEqual(self.typed, ["é", "₹"])

    def test_another_layout(self):
        self.i.us, self.h.did = False, []
        self.i.sym(ord("z"), True); self.i.sym(ord("z"), False)
        self.assertEqual((self.h.did, self.typed), ([], ["z"]))
        self.i.key(29, True); self.i.sym(ord("c"), True)       # Ctrl+C is still a key
        self.assertEqual(self.h.did[-1], (1, 46, 1))
        self.i.let_go()
        self.assertEqual({e[1] for e in self.h.did if e[2] == 0}, {29, 46})

    def test_choice(self):
        mine = "[preferred]\ndefault = hyprland;gtk\norg.freedesktop.impl.portal.FileChooser = kde\n"
        with_it = R.choose(mine, True)
        self.assertEqual(with_it.count(R.LINE), 1)
        self.assertEqual(R.choose(with_it, True), with_it)
        self.assertEqual(R.choose(with_it, False), mine)
        self.assertIn("default = hyprland;gtk", R.choose("", True))


CLIENT = r'''
import json, sys
from gi.repository import Gio, GLib
bus = Gio.bus_get_sync(Gio.BusType.SESSION); loop = GLib.MainLoop(); got = {}
D, P, I = "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.RemoteDesktop"
def answer(_b, _s, path, _i, _m, p): got["r"] = p.unpack(); loop.quit()
bus.signal_subscribe(D, "org.freedesktop.portal.Request", "Response", None, None, 0, answer)
def ask(m, sig, *a):
    bus.call_sync(D, P, I, m, GLib.Variant(sig, a), None, 0, 20000, None); GLib.timeout_add_seconds(15, loop.quit); got.clear(); loop.run(); return got.get("r", (9, {}))
S = lambda t: GLib.Variant("s", t)
def session(token):
    code, r = ask("CreateSession", "(a{sv})", {"session_handle_token": S("s"), "handle_token": S("a")}); s = r["session_handle"]
    o = {"handle_token": S("b"), "types": GLib.Variant("u", 7), "persist_mode": GLib.Variant("u", 2)}
    if token: o["restore_token"] = S(token)
    ask("SelectDevices", "(oa{sv})", s, o)
    return s, ask("Start", "(osa{sv})", s, "", {"handle_token": S("c")})
s, r = session(None)
print(json.dumps({"start": r}), flush=True)
if r[0] == 0:
    n = lambda m, sig, *a: bus.call_sync(D, P, I, m, GLib.Variant("(oa{sv}" + sig + ")", (s, {}, *a)), None, 0, 5000, None)
    n("NotifyPointerMotion", "dd", 5.0, 7.0); n("NotifyPointerButton", "iu", 272, 1); n("NotifyPointerButton", "iu", 272, 0); n("NotifyKeyboardKeysym", "iu", 97, 1); n("NotifyKeyboardKeysym", "iu", 97, 0)
    try: n("ConnectToEIS", "")
    except GLib.Error as e: print(json.dumps({"eis": "refused"}), flush=True)
    bus.call_sync(D, s, "org.freedesktop.portal.Session", "Close", None, None, 0, 5000, None)
'''


@unittest.skipUnless(PORTAL and shutil.which("dbus-daemon") and importlib.util.find_spec("gi"), "needs xdg-desktop-portal")
class ThroughThePortal(unittest.TestCase):
    def run_it(self, answer):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            env = {k: v for k, v in os.environ.items() if k in ("PATH", "LANG")}
            env.update(HOME=str(d), XDG_DATA_HOME=str(d / "data"), XDG_CONFIG_HOME=str(d / "config"), XDG_RUNTIME_DIR=str(d), XDG_CURRENT_DESKTOP="Hyprland", LUMEN_REMOTE_DRY=answer)
            out = open(d / "out", "w+")
            svc = d / f"data/dbus-1/services"; svc.mkdir(parents=True); (d / "data/xdg-desktop-portal/portals").mkdir(parents=True); (d / "config/xdg-desktop-portal").mkdir(parents=True)
            (d / "data/xdg-desktop-portal/portals/lumen.portal").write_text(f"[portal]\nDBusName={R.NAME}\nInterfaces={R.IFACE}\nUseIn=Hyprland\n")
            (d / "config/xdg-desktop-portal/hyprland-portals.conf").write_text(R.choose("[preferred]\ndefault = hyprland;gtk\n", True))
            (d / "bus.conf").write_text(f'<busconfig><type>session</type><listen>unix:path={d}/bus</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>')
            env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={d}/bus"
            started = [subprocess.Popen(["dbus-daemon", "--nofork", f"--config-file={d}/bus.conf"], env=env, stderr=subprocess.DEVNULL)]
            try:
                time.sleep(.4)
                started.append(subprocess.Popen([str(ROOT / "scripts/remote-input.py"), "serve"], env=env, stdout=out))
                time.sleep(.8)
                started.append(subprocess.Popen([PORTAL], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
                time.sleep(1.5)
                c = subprocess.run(["python3", "-c", CLIENT], env=env, capture_output=True, text=True, timeout=60)
                time.sleep(.3)
            finally:
                for p in reversed(started):
                    p.terminate(); p.wait(5)
            out.seek(0)
            return [json.loads(l) for l in c.stdout.splitlines()], [json.loads(l) for l in out.read().splitlines()], c.stderr[-600:]

    def test_allowed(self):
        said, did, err = self.run_it("yes")
        self.assertTrue(said, err)
        self.assertEqual(said[0]["start"][0], 0, said)
        self.assertEqual(said[0]["start"][1]["devices"], 3)
        self.assertEqual(said[1:], [{"eis": "refused"}])
        self.assertEqual([e for g in did for e in g], [[2, 0, 5], [2, 1, 7], [1, 272, 1], [1, 272, 0], [1, 30, 1], [1, 30, 0]])

    def test_not_allowed(self):
        said, did, err = self.run_it("no")
        self.assertTrue(said, err)
        self.assertEqual((said[0]["start"][0], did), (1, []))


if __name__ == "__main__":
    unittest.main()
