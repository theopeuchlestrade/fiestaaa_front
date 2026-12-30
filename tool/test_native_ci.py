"""Regression tests for the CI trigger matrix and the actual required gate."""

from pathlib import Path
import re
import subprocess
import textwrap
import unittest
from unittest.mock import patch

from native_ci import plan, platforms


class NativeSelection(unittest.TestCase):
    def test_scopes(self):
        for paths, expected in [
            (["web/index.html", "nginx.conf", "lib/src/browser_session_web.dart",
              "docs/testing/web-journeys.md"], (False, False)),
            (["android/app/build.gradle.kts"], (True, False)),
            ([".java-version"], (True, False)),
            (["ios/Runner/AppDelegate.swift"], (False, True)),
            (["macos/Runner/Info.plist"], (False, True)),
            (["scripts/codeql-swift.sh"], (False, True)),
            (["ios/Runner/AppDelegate.swift", "android/app/build.gradle.kts"], (True, True)),
            (["pubspec.lock"], (True, True)),
            (["lib/src/app.dart"], (True, True)),
            (["assets/icons/logo.png"], (True, True)),
            ([".github/workflows/ci.yml"], (True, True)),
        ]:
            with self.subTest(paths=paths):
                self.assertEqual(platforms(paths), expected)

    @patch("native_ci.subprocess.check_output")
    def test_events(self, diff):
        before, after = "a" * 40, "b" * 40
        diff.return_value = b"web/index.html\0"
        self.assertEqual(plan("pull_request", {"pull_request": {
            "base": {"sha": before}, "head": {"sha": after},
        }}), (False, False))
        self.assertIn(f"{before}...{after}", diff.call_args.args[0])
        diff.return_value = b"android/path with spaces\0web/index.html\0"
        self.assertEqual(plan("push", {"before": before, "after": after}), (True, False))
        self.assertEqual(diff.call_args.args[0][-3:], [before, after, "--"])
        self.assertIn("--no-renames", diff.call_args.args[0])
        for event in ("schedule", "workflow_dispatch"):
            self.assertEqual(plan(event, {}), (True, True))
        self.assertEqual(plan("push", {"before": "0" * 40, "after": after}), (True, True))
        diff.side_effect = subprocess.CalledProcessError(1, "git")
        with patch("builtins.print") as warning:
            self.assertEqual(plan("push", {"before": before, "after": after}), (True, True))
            warning.assert_called_once()


class RequiredGate(unittest.TestCase):
    def test_native_results_and_mandatory_checks(self):
        workflow = Path(".github/workflows/ci.yml").read_text(encoding="utf-8")
        script = textwrap.dedent(workflow.split("- name: Check required jobs\n        run: |\n")[1])
        for android, apple, result_a, result_i, web, expected in [
            ("false", "false", "skipped", "skipped", "success", 0),
            ("true", "false", "success", "skipped", "success", 0),
            ("false", "true", "skipped", "success", "success", 0),
            ("true", "false", "failure", "skipped", "success", 1),
            ("false", "true", "skipped", "cancelled", "success", 1),
            ("false", "true", "skipped", "skipped", "success", 1),
            ("false", "false", "skipped", "skipped", "skipped", 1),
            ("", "false", "skipped", "skipped", "success", 1),
        ]:
            values = {
                "native-changes.outputs.android": android, "native-changes.outputs.apple": apple,
                "android-build.result": result_a, "ios-build.result": result_i,
                "web-container-build.result": web,
            }
            rendered = re.sub(r"\$\{\{ needs\.([\w.-]+) \}\}",
                              lambda match: values.get(match[1], "success"), script)
            with self.subTest(values=values):
                result = subprocess.run(["bash", "-e", "-c", rendered], capture_output=True)
                self.assertEqual(result.returncode, expected, result.stdout)
