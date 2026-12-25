"""The shake detector: a real shake is found; quick everyday movement isn't."""
import importlib.util, math, random, unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("pg", Path(__file__).parent.parent / "scripts/pointer-gestures.py")
pg = importlib.util.module_from_spec(spec); spec.loader.exec_module(pg)


def play(path, hz=125, travel=pg.MOUSE, count=pg.SWINGS):
    """path(t) → (x, y) or None when it ends; returns the times it was called a shake."""
    ax, ay, hits, i = pg.Shake(travel, count), pg.Shake(travel, count), [], 0
    x0, y0 = path(0)
    while True:
        i += 1
        p = path(i / hz)
        if p is None:
            return hits
        x, y = round(p[0]), round(p[1])
        dx, dy = x - round(x0), y - round(y0)
        x0, y0 = x, y
        got = [ax.feed(dx, dy, i / hz), ay.feed(dy, dx, i / hz)]
        if any(got):
            hits.append(i / hz)


def swing(freq, size, seconds, vx=0, jitter=0, seed=1):
    r = random.Random(seed)
    return lambda t: None if t > seconds else (size / 2 * math.sin(2 * math.pi * freq * t) + vx * t, r.uniform(-jitter, jitter))


class ShakeTest(unittest.TestCase):
    def test_a_real_shake_is_found_within_two_seconds(self):
        for freq in (3.5, 4.5, 6):
            hits = play(swing(freq, 900, 2, jitter=20))
            self.assertTrue(hits and hits[0] < 1.8, (freq, hits))

    def test_up_and_down_counts_too(self):
        f = swing(4.5, 900, 2)
        self.assertTrue(play(lambda t: f(t) and f(t)[::-1]))

    def test_a_few_quick_swings_do_not(self):
        self.assertEqual(play(swing(4.5, 900, 0.55)), [])

    def test_on_a_touchpad(self):
        # a 101 × 52 mm pad, 32 units per mm: a small rub isn't a shake, two and a half centimetres is
        need = pg.pad_travel(0, 0, 3252, 32)
        self.assertEqual(play(swing(5, 14 * 32, 3), travel=need), [])
        for mm in (24, 40):
            for hz in (2.6, 4, 5.5):
                self.assertTrue(play(swing(hz, mm * 32, 3, jitter=3), travel=need), (mm, hz))
        self.assertLess(pg.pad_travel(1, 0, 1670, 32) * pg.SENS["hard"], 1670 * 0.8)      # still possible up and down

    def test_a_trembling_turn_does_not_break_it(self):
        # the finger slows to turn, and the pad reports a hair back and forth
        f, r = swing(4, 30 * 32, 3), random.Random(3)
        self.assertTrue(play(lambda t: f(t) and (f(t)[0] + r.uniform(-4, 4), r.uniform(-4, 4)), travel=pg.pad_travel(0, 0, 3252, 32)))

    def test_a_slanted_shake_counts(self):
        f = swing(4, 30 * 32, 3)
        self.assertTrue(play(lambda t: f(t) and (f(t)[0], f(t)[0] * 0.6), travel=pg.pad_travel(0, 0, 3252, 32)))

    def test_it_learns_your_shake(self):
        """whatever you taught it is found again, and half of it isn't"""
        for mm, hz in ((12, 4), (22, 3), (45, 3.5)):
            t = (pg.pad_travel(0, 0, 3252, 32), pg.pad_travel(1, 0, 1670, 32))
            l, f, x0, i = pg.Learn(t), swing(hz, mm * 32, 1.6, jitter=2), 0, 0
            while f(i / 125):
                x = round(f(i / 125)[0]); l.feed(x - x0, 0, i / 125); x0 = x; i += 1
            got = l.result()
            self.assertTrue(l.done(3))
            again = lambda size: play(swing(hz, size * 32, 2, seed=9), travel=t[0] * got["fit"], count=got["count"])
            self.assertTrue(again(mm), (mm, got)); self.assertEqual(again(mm * 0.5), [], (mm, got))
        self.assertIsNone(pg.Learn((640, 512)).result())

    def test_going_somewhere_does_not(self):
        self.assertEqual(play(swing(4.5, 900, 2, vx=4000)), [])

    def test_circles_do_not(self):
        self.assertEqual(play(lambda t: None if t > 3 else (450 * math.sin(28 * t), 450 * math.cos(28 * t))), [])

    def test_small_wobble_does_not(self):
        self.assertEqual(play(swing(5, 250, 3)), [])

    def test_slow_back_and_forth_does_not(self):
        self.assertEqual(play(swing(1.5, 1500, 5)), [])

    def test_ordinary_pointing_does_not(self):
        # ten minutes of quick hops between random targets, some overshooting
        for seed in range(3):
            r = random.Random(seed)
            pts, t = [(0, 0, 0)], 0
            while t < 600:
                t += r.uniform(0.12, 0.5)
                pts.append((t, r.uniform(0, 3000), r.uniform(0, 1700)))
            state = {"i": 0}
            def path(now):
                while state["i"] + 1 < len(pts) and pts[state["i"] + 1][0] <= now:
                    state["i"] += 1
                if state["i"] + 1 >= len(pts):
                    return None
                a, b = pts[state["i"]], pts[state["i"] + 1]
                k = (now - a[0]) / (b[0] - a[0]); k = k * k * (3 - 2 * k)
                return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k
            self.assertEqual(play(path), [], seed)


if __name__ == "__main__":
    unittest.main()
