"""Offline checks for the Codex Cloud bootstrap. Never install development tools."""
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import tempfile
import unittest


CLOUD = Path(__file__).resolve().parents[1] / "scripts" / "cloud"


@unittest.skipUnless(shutil.which("bash"), "Requires Bash")
class CloudSetupTest(unittest.TestCase):
    def test_script_syntax(self):
        for script in CLOUD.glob("*.sh"):
            with self.subTest(script=script.name):
                subprocess.run(["bash", "-n", str(script)], check=True)
                for body in re.findall(r"<<'PY'\n(.*?)\nPY\n", script.read_text(), re.S):
                    compile(body, str(script), "exec")

    @unittest.skipUnless(
        platform.system() == "Linux" and platform.machine() == "x86_64"
        and str(CLOUD).startswith("/workspace/"),
        "Requires Cloud workspace",
    )
    def test_empty_workspace_check_does_not_install(self):
        with tempfile.TemporaryDirectory(dir=CLOUD.parents[2]) as folder:
            root = Path(folder)
            scripts = root / "waterbe" / "scripts" / "cloud"
            scripts.mkdir(parents=True)
            for name in ("env.sh", "setup.sh"):
                shutil.copyfile(CLOUD / name, scripts / name)
            before = set(root.rglob("*"))
            result = subprocess.run(
                ["bash", str(scripts / "setup.sh"), "--check"],
                cwd=root, capture_output=True, text=True, timeout=15,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Missing ", result.stderr)
            self.assertEqual(set(root.rglob("*")), before)

    @unittest.skipUnless(str(CLOUD).startswith("/workspace/"), "Requires Cloud workspace")
    def test_java_proxy_drops_user_info(self):
        env = {"PATH": os.environ["PATH"], "https_proxy": "https://example:dummy@proxy.invalid:443"}
        result = subprocess.run(
            ["bash", "-ec", 'source "$1"; printf "%s" "$JAVA_TOOL_OPTIONS"', "bash", str(CLOUD / "env.sh")],
            env=env, capture_output=True, text=True, check=True,
        )
        self.assertIn("-Dhttps.proxyHost=proxy.invalid -Dhttps.proxyPort=443", result.stdout)
        self.assertNotIn("example", result.stdout)
        self.assertNotIn("dummy", result.stdout)
