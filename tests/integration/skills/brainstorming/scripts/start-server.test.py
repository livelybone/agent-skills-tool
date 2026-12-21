"""Exercise only a private loopback session. No assistant, browser or external network."""
import http.client
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[5] / "skills/brainstorming/scripts"
ENV = {k: v for k, v in os.environ.items() if not k.startswith("BRAINSTORM_")}


def run(*args):
    return subprocess.run(args, cwd=SCRIPTS, env=ENV, capture_output=True, text=True, timeout=10)


class Preview(unittest.TestCase):
    def test_reject_before_start(self):
        for args in (("--host", "0.0.0.0"), ("--host", "::"), ("--host",), ("--project-dir",)):
            with self.subTest(args=args):
                self.assertNotEqual(run("bash", "start-server.sh", *args).returncode, 0)
        proc = run("env", "BRAINSTORM_HOST=0.0.0.0", "node", "server.cjs")
        self.assertIn("Non-loopback preview", proc.stderr)

    def test_unrelated_directory(self):
        with tempfile.TemporaryDirectory() as tree:
            state = Path(tree) / "state"
            state.mkdir()
            (state / "server.pid").write_text("99999999")
            self.assertNotEqual(run("bash", "stop-server.sh", tree).returncode, 0)
            self.assertTrue((state / "server.pid").is_file())
            self.assertFalse((state / "stop-request").exists())

    def exercise(self, project=None):
        args = ["bash", "start-server.sh", "--foreground"]
        if project:
            args.extend(["--project-dir", project])
        with subprocess.Popen(args, cwd=SCRIPTS, env=ENV, stdout=subprocess.PIPE, text=True) as preview:
            try:
                info = json.loads(preview.stdout.readline())
                directory = Path(info["screen_dir"])
                self.assertEqual(info["host"], "127.0.0.1")
                self.assertEqual(directory.stat().st_mode & 0o077, 0)
                (directory / "demo.html").write_text("<p>only this example</p>")
                (directory / "linked.html").symlink_to(SCRIPTS / "helper.js")
                for path, status in (("/", 200), ("/files/linked.html", 404)):
                    conn = http.client.HTTPConnection("127.0.0.1", info["port"], timeout=3)
                    try:
                        conn.request("GET", path)
                        response = conn.getresponse()
                        self.assertEqual(response.status, status)
                        if path == "/":
                            self.assertIn(b"only this example", response.read())
                    finally:
                        conn.close()
                # An unrelated old PID must never become a kill target.
                (Path(info["state_dir"]) / "server.pid").write_text("99999999")
                stopped = run("bash", "stop-server.sh", str(directory.parent))
                self.assertEqual(stopped.returncode, 0, stopped.stderr)
                self.assertEqual(json.loads(stopped.stdout)["status"], "stopped")
                self.assertEqual(preview.wait(timeout=5), 0)
                self.assertEqual(directory.parent.exists(), bool(project))
                if project:
                    self.assertTrue((directory / "demo.html").is_file())
            finally:
                if preview.poll() is None:
                    preview.terminate()
                    preview.wait(timeout=5)

    def test_private_temporary(self):
        self.exercise()

    def test_persistent(self):
        with tempfile.TemporaryDirectory(prefix="visual test ") as project:
            self.exercise(project)


if __name__ == "__main__":
    unittest.main()
