"""Halo's reliability baseline: text chat with a local model through Ollama.

This is the one supported Halo setup these checks stand behind. Everything is
exercised against tests/mock_ollama.py, so no model or network is needed:

- scripts/ai.sh: streaming, Ollama's errors, Ollama not running, an answer cut
  off mid-stream, and Stop closing the model's connection.
- services/Ai.qml under an offscreen Quickshell: the chat flow, its loading
  states, errors, Stop, and context only when its chip is on.

LUMEN_LIVE_OLLAMA=1 also asks the real local Ollama one question.
Voice, vision, the agent, memory and the cloud providers are not covered here.
"""
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
AI = ROOT / "scripts/ai.sh"
TIMEOUT = int(os.environ.get("LUMEN_QA_TIMEOUT", "90"))


def isolated_bus(command):
    """Run under a private D-Bus session, so a test shell never registers a
    polkit agent or watches notifications on the user's real desktop."""
    return ["dbus-run-session", "--"] + command if shutil.which("dbus-run-session") else command


def run_shell(command, env, timeout, log_path):
    """Run a test shell to completion. Output goes to a file, not a pipe:
    services the shell starts (a D-Bus-activated portal, say) can outlive it
    and would hold a pipe open, so waiting for EOF could hang after a pass.
    Returns (returncode or None on timeout, output)."""
    with open(log_path, "w") as log:
        process = subprocess.Popen(command, env=env, stdout=log, stderr=subprocess.STDOUT,
                                   text=True, start_new_session=True)
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            code = None
        finally:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait()
    return code, Path(log_path).read_text(errors="replace")


class MockOllama:
    def __init__(self, folder):
        self.port_file = Path(folder) / "port"
        self.log = Path(folder) / "ollama.log"
        self.log.touch()
        self.process = subprocess.Popen([sys.executable, str(ROOT / "tests/mock_ollama.py"), str(self.port_file), str(self.log)])
        deadline = time.time() + 10
        while not self.port_file.exists():
            if time.time() > deadline or self.process.poll() is not None:
                raise RuntimeError("mock Ollama did not start")
            time.sleep(0.05)
        self.url = f"http://127.0.0.1:{self.port_file.read_text()}"

    def events(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()]

    def chats(self):
        return [e["chat"] for e in self.events() if "chat" in e]

    def stop(self):
        self.process.kill()
        self.process.wait()


@unittest.skipUnless(shutil.which("jq") and shutil.which("curl"), "ai.sh needs jq and curl")
class AiScriptTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="lumen-halo-")
        self.base = Path(self.temp.name)
        self.run_dir = self.base / "run"
        self.run_dir.mkdir(mode=0o700)
        self.mock = MockOllama(self.base)
        self.env = dict(os.environ, LUMEN_OLLAMA_URL=self.mock.url, XDG_RUNTIME_DIR=str(self.run_dir),
                        XDG_STATE_HOME=str(self.base / "state"))

    def tearDown(self):
        self.mock.stop()
        self.temp.cleanup()

    def request(self, text, model="tiny:1b"):
        path = self.base / "request.json"
        path.write_text(json.dumps({"provider": "ollama", "model": model, "system": "s",
                                    "messages": [{"role": "user", "text": text}]}))
        return path

    def ask(self, text, model="tiny:1b", env=None):
        result = subprocess.run([str(AI), "ask", str(self.request(text, model))], env=env or self.env,
                                capture_output=True, text=True, timeout=30)
        return [json.loads(line) for line in result.stdout.splitlines()]

    def test_streams_an_answer_and_its_stats(self):
        lines = self.ask("hello")
        self.assertEqual("".join(l.get("t", "") for l in lines), "Hello from mock.")
        self.assertEqual(lines[-1], {"s": {"n": 3, "ms": 30}})
        self.assertFalse(any("e" in l for l in lines))
        self.assertEqual(self.mock.chats()[0]["messages"][-1], {"role": "user", "content": "hello"})

    def test_reports_ollamas_own_error(self):
        self.assertEqual(self.ask("hello", model="missing"), [{"e": 'model "missing" not found, try pulling it first'}])

    def test_reports_ollama_not_running(self):
        lines = self.ask("hello", env=dict(self.env, LUMEN_OLLAMA_URL="http://127.0.0.1:9"))
        self.assertEqual(len(lines), 1)
        self.assertIn("Ollama isn't running", lines[0]["e"])

    def test_an_answer_cut_off_is_not_passed_off_as_finished(self):
        lines = self.ask("CUT")
        self.assertEqual("".join(l.get("t", "") for l in lines), "The first half")
        self.assertIn("incomplete", lines[-1].get("e", ""))

    def test_stop_closes_the_models_connection(self):
        process = subprocess.Popen([str(AI), "ask", str(self.request("STALL"))], env=self.env, stdout=subprocess.PIPE)
        try:
            self.assertIn('"t"', process.stdout.readline().decode())
            stopped = time.time()
            process.send_signal(signal.SIGTERM)    # what Quickshell's Process does on Stop
            process.wait(timeout=5)
            deadline = time.time() + 5
            while time.time() < deadline and not any(e.get("stream") == "client-gone" for e in self.mock.events()):
                time.sleep(0.05)
            gone = [e["at"] for e in self.mock.events() if e.get("stream") == "client-gone"]
            self.assertTrue(gone, "the request to the model stayed open after Stop")
            self.assertLess(gone[0] - stopped, 3)
            self.assertEqual(list(self.run_dir.iterdir()), [], "temporary request files were left behind")
        finally:
            process.kill()
            process.stdout.close()


@unittest.skipUnless(shutil.which("qs") and shutil.which("jq") and shutil.which("curl"), "Quickshell, jq and curl are needed")
class AiServiceTest(unittest.TestCase):
    def test_chat_flow_states_errors_stop_and_context(self):
        with tempfile.TemporaryDirectory(prefix="lumen-halo-") as folder:
            base = Path(folder)
            mock = MockOllama(base)
            try:
                shell = base / "shell"
                shutil.copytree(ROOT / "shell", shell)
                shutil.copy2(ROOT / "tests/qml/halo.qml", shell / "shell.qml")
                runtime = base / "run"
                runtime.mkdir(mode=0o700)
                env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                           XDG_RUNTIME_DIR=str(runtime), XDG_CACHE_HOME=str(base / "cache"),
                           XDG_STATE_HOME=str(base / "state"), LUMEN_ROOT=str(ROOT),
                           LUMEN_OLLAMA_URL=mock.url, LUMEN_QA_MOCK_DOWN=str(mock.log) + ".down",
                           QS_DISABLE_CRASH_HANDLER="1")
                for name in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "LUMEN_NESTED"):
                    env.pop(name, None)
                code, output = run_shell(isolated_bus(["qs", "-p", str(shell), "--no-color"]), env, TIMEOUT, base / "qs.log")
                if code is None:
                    self.fail(f"qs did not exit within {TIMEOUT}s\n" + "\n".join(output.splitlines()[-40:]))
                tail = "\n--- last output ---\n" + "\n".join(output.splitlines()[-40:])
                self.assertEqual(re.findall(r"LUMEN_QA_FAIL: (.*)", output), [], tail)
                self.assertIn("LUMEN_QA_SUCCESS", output, tail)
                self.assertEqual(code, 0, tail)

                chats = mock.chats()
                users = [c["messages"][-1]["content"] for c in chats]
                plain = next(u for u in users if "NOCONTEXT" in u)
                with_context = next(u for u in users if "WITHCONTEXT" in u)
                self.assertNotIn("System snapshot", plain, "context was sent without its chip")
                self.assertIn("System snapshot", with_context, "the system chip did not add its context")
                self.assertFalse(any("NOTREADY" in u or "OFF question" in u for u in users), "a question went out while Halo was not ready")
                careful = [c for c in chats if c["model"] == "qwen3.5:9b"]
                self.assertEqual(len(careful), 1, "Think harder asks the careful model, and only that once")
                self.assertEqual(careful[0]["keep_alive"], "1m", "and gives its memory back soon")
                self.assertTrue(all(c["model"] == "tiny:1b" for c in chats if c not in careful), {c["model"] for c in chats})

                stopped = int(re.search(r"LUMEN_QA_STOPPED (\d+)", output).group(1)) / 1000
                gone = [e["at"] for e in mock.events() if e.get("stream") == "client-gone"]
                self.assertTrue(gone, "Stop in Halo left the model's request open")
                self.assertLess(gone[0] - stopped, 3)
            finally:
                mock.stop()


@unittest.skipUnless(os.environ.get("LUMEN_LIVE_OLLAMA") == "1", "set LUMEN_LIVE_OLLAMA=1 to ask the real local Ollama")
class LiveOllamaTest(unittest.TestCase):
    def test_real_local_model_answers(self):
        status = json.loads(subprocess.run([str(AI), "status"], capture_output=True, text=True, timeout=20).stdout)
        self.assertTrue(status["ollama"], "Ollama is not running")
        info = sorted(status["ollamaInfo"], key=lambda i: i["size"])
        model = next((i["name"] for i in info if not i["vision"]), info[0]["name"] if info else None)
        self.assertTrue(model, "no local models installed")
        with tempfile.TemporaryDirectory() as folder:
            request = Path(folder) / "request.json"
            request.write_text(json.dumps({"provider": "ollama", "model": model, "system": "Answer in one word.",
                                           "messages": [{"role": "user", "text": "What is the capital of France?"}]}))
            started = time.time()
            result = subprocess.run([str(AI), "ask", str(request)], capture_output=True, text=True, timeout=300)
        lines = [json.loads(line) for line in result.stdout.splitlines()]
        self.assertFalse([l for l in lines if "e" in l], lines)
        answer = "".join(l.get("t", "") for l in lines)
        self.assertIn("paris", answer.lower())
        print(f"\n  live: {model} answered {answer.strip()!r} in {time.time() - started:.1f}s", file=sys.stderr)


if __name__ == "__main__":
    unittest.main()
