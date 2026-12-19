"""Push the Windows build in builds/windows to itch.io with butler.

The itch.io API key is never kept in this repository. butler reads it from the
BUTLER_API_KEY environment variable (a Windows user variable on the dev machine)
or from butler's own credentials (`butler login`). This script only checks that
one of them exists and never prints the key.

Usage:
    python tools/build/push_itch.py                # push to the default target
    python tools/build/push_itch.py --dry-run      # show what would be pushed
    python tools/build/push_itch.py --target user/game --channel windows

The target defaults to ITCH_TARGET from the environment, else DEFAULT_TARGET.
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUILD_DIR = ROOT / "builds" / "windows"
DEFAULT_TARGET = "khuzul/satans-folks-santa-regola"
DEFAULT_CHANNEL = "windows"
# Local logs from smoke runs stay on this machine.
IGNORE = ["*.log"]


def find_butler() -> str:
    found = shutil.which("butler")
    if found:
        return found
    local = Path(os.environ.get("LOCALAPPDATA", "")) / "itch-butler" / "butler.exe"
    if local.is_file():
        return str(local)
    sys.exit("butler not found: install it to %LOCALAPPDATA%\\itch-butler or put it on PATH.")


def have_credentials() -> bool:
    if os.environ.get("BUTLER_API_KEY"):
        return True
    if sys.platform == "win32":
        # A user variable set after this shell started is not in os.environ yet.
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
                value, _ = winreg.QueryValueEx(key, "BUTLER_API_KEY")
                if value:
                    os.environ["BUTLER_API_KEY"] = value
                    return True
        except OSError:
            pass
    creds = Path(os.environ.get("USERPROFILE", Path.home())) / ".config" / "itch" / "butler_creds"
    return creds.is_file()


def build_version() -> str:
    try:
        out = subprocess.run(
            ["git", "describe", "--tags", "--always", "--dirty"],
            cwd=ROOT, capture_output=True, text=True, check=True,
        )
        return out.stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return "dev"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--target", default=os.environ.get("ITCH_TARGET", DEFAULT_TARGET))
    ap.add_argument("--channel", default=DEFAULT_CHANNEL)
    ap.add_argument("--version", default=None, help="user version shown on itch.io (default: git describe)")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    exe = BUILD_DIR / "SantaRegola.exe"
    if not exe.is_file():
        sys.exit(f"No build at {exe}. Run tools/build/build_windows.py first.")
    if not have_credentials():
        sys.exit("No itch.io credentials: set the BUTLER_API_KEY user variable or run `butler login`.")

    butler = find_butler()
    cmd = [butler, "push", str(BUILD_DIR), f"{args.target}:{args.channel}",
           "--userversion", args.version or build_version()]
    for pattern in IGNORE:
        cmd += ["--ignore", pattern]
    if args.dry_run:
        cmd.append("--dry-run")
    print("Pushing", BUILD_DIR, "to", f"{args.target}:{args.channel}")
    return subprocess.run(cmd).returncode


if __name__ == "__main__":
    raise SystemExit(main())
