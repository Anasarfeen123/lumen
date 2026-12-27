"""shell/services/plain.js: notification text as people would read it."""
import json
import os
import shutil
import subprocess
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


@unittest.skipUnless(shutil.which("node"), "no node")
class Plain(unittest.TestCase):
    def go(self, f, *texts):
        with open(ROOT + "/shell/services/plain.js", encoding="utf-8") as js:
            code = js.read().replace(".pragma library", "")
        r = subprocess.run(["node", "-e", code + "\nprocess.stdout.write(JSON.stringify(%s.map(t => %s(t))))" % (json.dumps(texts), f)],
                           capture_output=True, text=True, timeout=20)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def check(self, f, pairs):
        self.assertEqual(self.go(f, *pairs), list(pairs.values()))

    def test_whatsapp(self):
        self.check("chat", {
            "hey @\u2068918012345678\u2069 *important* _please_ ~old~": "hey @someone important please old",
            "@123456789012345@lid see": "@someone see",
            "*_both_* and ```code``` `x`": "both and code x",
            "don&#x27;t &amp; won&apos;t": "don't & won't",
            "2*3*4 = 24, snake_case_name, ~5 min": "2*3*4 = 24, snake_case_name, ~5 min",
            "I <3 it, 5 < 6 > 2": "I <3 it, 5 < 6 > 2",
            "https://github.com/a_b_c": "github.com/a_b_c",
            "see https://www.instagram.com/reel/DAbCdEf_12/?igsh=MzRlODBiNWFlZA== now": "see instagram.com/… now",
            "mail me at a@b.com": "mail me at a@b.com",
            "a\n\n\nb": "a\nb",
            "one\\ntwo\\r\\nthree\r\nfour": "one\ntwo\nthree\nfour",
            "open C:\\new\\names": "open C:\\new\\names",
        })

    def test_scripts_and_emoji_survive(self):
        for t in ("வணக்கம்", "नमस्ते क्\u200dष", "\U0001F468\u200d\U0001F469\u200d\U0001F467", "\U0001F44D\U0001F3FD ❤️ 1️⃣ \U0001F1EE\U0001F1F3"):
            self.assertEqual(self.go("chat", t), [t])

    def test_other_apps(self):
        self.check("banner", {"<b>Done</b><br>&quot;x&quot; &amp;lt;": 'Done "x" &lt;', "a\u200eb\ufffc\ue001": "ab", "one\ntwo\\n\\nthree": "one two three", "&#0; &#x110000; &bogus;": "&#0; &#x110000; &bogus;"})
        self.check("rich", {"one\ntwo\\nthree": "one<br>two<br>three", "<b>a</b> &lt;b&gt; &#x27;x&#x27; &#60;i&#62; &amp;": "<b>a</b> &lt;b&gt; 'x' &#60;i&#62; &amp;"})


if __name__ == "__main__":
    unittest.main()
