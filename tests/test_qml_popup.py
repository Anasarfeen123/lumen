"""Exercise the actual Quickshell PopupWindow lifecycle offscreen."""
import os
import re
import signal
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
# The fixture normally finishes in 2-5 s. The limit is generous so a slow or
# loaded machine is not mistaken for a hang.
TIMEOUT = int(os.environ.get("LUMEN_QA_TIMEOUT", "60"))
# Known environment problems that make a failure or hang inconclusive.
ENVIRONMENT_HINTS = {
    "was built against Qt": "Quickshell and system Qt versions differ; rebuild or update quickshell.",
    "Could not find the Qt platform plugin": "Qt offscreen platform plugin is missing.",
}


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


def diagnose(output):
    steps = re.findall(r"LUMEN_QA_STEP (\d+)", output)
    last = f"last step reached: {steps[-1]}" if steps else "the fixture never started its steps (shell did not finish loading)"
    hints = [hint for marker, hint in ENVIRONMENT_HINTS.items() if marker in output]
    notes = "\n".join(["", last] + [f"environment: {hint}" for hint in hints])
    tail = "\n".join(output.splitlines()[-40:])
    return f"{notes}\n--- last output ---\n{tail}"


@unittest.skipUnless(shutil.which("qs"), "Quickshell is needed for popup runtime checks")
class PopupTest(unittest.TestCase):
    def test_reopen_dismiss_focus_exclusivity_and_reduced_motion(self):
        self.run_fixture("popup.qml")

    def test_island_glances_and_cards(self):
        self.run_fixture("island.qml")

    def run_fixture(self, fixture):
        with tempfile.TemporaryDirectory(prefix="lumen-ui-") as folder:
            base = Path(folder)
            shell = base / "shell"
            shutil.copytree(ROOT / "shell", shell)
            shutil.copy2(ROOT / "tests/qml" / fixture, shell / "shell.qml")
            # An offscreen platform has no layer-shell backend. Compile Halo's
            # full content using FloatingWindow; native layer-shell properties
            # still need the documented real-session smoke check.
            ai = shell / "modules/ai/AiPanel.qml"
            source = ai.read_text().replace("PanelWindow {", "FloatingWindow {", 1)
            source = "\n".join(line for line in source.splitlines() if not line.strip().startswith(("anchors { top: true; bottom: true; left: true; right: true }", "exclusionMode:", "WlrLayershell.")))
            ai.write_text(source)
            runtime = base / "run"
            runtime.mkdir(mode=0o700)
            env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                       XDG_RUNTIME_DIR=str(runtime), XDG_CACHE_HOME=str(base / "cache"),
                       XDG_STATE_HOME=str(base / "state"), LUMEN_ROOT=str(ROOT), QS_DISABLE_CRASH_HANDLER="1")
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("DISPLAY", None)
            # A private D-Bus session: the test shell must not register a polkit
            # agent or watch notifications on the user's real desktop.
            command = ["qs", "-p", str(shell), "--no-color"]
            if shutil.which("dbus-run-session"):
                command = ["dbus-run-session", "--"] + command
            code, output = run_shell(command, env, TIMEOUT, base / "qs.log")
            if code is None:
                self.fail(f"qs did not exit within {TIMEOUT}s" + diagnose(output))
            failures = re.findall(r"LUMEN_QA_FAIL: (.*)", output)
            self.assertEqual(failures, [], fixture + " checks failed" + diagnose(output))
            self.assertIn("LUMEN_QA_SUCCESS", output, diagnose(output))
            self.assertEqual(code, 0, diagnose(output))


if __name__ == "__main__":
    unittest.main()
