"""Plan native frontend CI from the exact commits in the GitHub event."""

import json
import os
import re
import subprocess

SHARED_PATHS = {
    ".github/workflows/ci.yml",
    ".metadata",
    "analysis_options.yaml",
    "flutter_launcher_icons.yaml",
    "l10n.yaml",
    "pubspec.yaml",
    "pubspec.lock",
    "tool/native_ci.py",
    "tool/test_native_ci.py",
}


def platforms(paths):
    android = apple = False
    for path in paths:
        if (path in SHARED_PATHS or path.startswith("assets/")
                or (path.startswith("lib/") and not path.endswith("_web.dart"))):
            return True, True
        android |= path.startswith("android/") or path == ".java-version"
        apple |= path.startswith(("ios/", "macos/")) or path == "scripts/codeql-swift.sh"
    return android, apple


def commits(event_name, event):
    if event_name == "pull_request":
        pr = event["pull_request"]
        return pr["base"]["sha"], pr["head"]["sha"]
    if event_name == "push":
        return event["before"], event["after"]
    return None


def plan(event_name, event):
    revisions = commits(event_name, event)
    if revisions is None or any(
        not re.fullmatch(r"[a-f0-9]{40}", sha) or sha == "0" * 40 for sha in revisions
    ):
        return True, True
    # PRs compare from the merge base. Pushes include every commit in the push.
    diff_range = ("...".join(revisions),) if event_name == "pull_request" else revisions
    try:
        # Count removals and both sides of renames.
        changed = subprocess.check_output(
            ["git", "diff", "--no-renames", "--name-only", "-z", *diff_range, "--"],
            stderr=subprocess.DEVNULL,
        )
    except subprocess.CalledProcessError:
        print("::warning::Cannot compare revisions. Running both native checks.")
        return True, True
    return platforms(os.fsdecode(changed).split("\0"))


if __name__ == "__main__":
    with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as event_file:
        android, apple = plan(os.environ["GITHUB_EVENT_NAME"], json.load(event_file))
    print(f"Native builds selected: Android={android}, Apple={apple}")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
        print(f"android={str(android).lower()}", file=output)
        print(f"apple={str(apple).lower()}", file=output)
