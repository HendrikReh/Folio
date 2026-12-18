#!/usr/bin/env python3
"""Activate the shared release identity on this Mac."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
import macos_release as mac


def detect_team():
    result = subprocess.check_output(["security", "find-identity", "-v", "-p", "codesigning"], text=True)
    teams = re.findall(r'"Developer ID Application: [^"\n]+ \(([A-Z0-9]{10})\)"', result)
    if len(teams) != 1:
        raise SystemExit("Install a Developer ID Application identity or specify the Team ID")
    return teams[0]


def store_local_login(team, account):
    # notarytool handles the password prompt. Python never receives the local password.
    while True:
        apple_id = (account or input("Apple Account email for notarization: ")).strip()
        if not apple_id:
            raise SystemExit("An Apple Account is required")
        print("Use the generated app-specific password, including hyphens. Input is hidden.", flush=True)
        try:
            mac.run("xcrun", "notarytool", "store-credentials", mac.PROFILE, "--apple-id", apple_id,
                    "--team-id", team, "--validate")
            return apple_id
        except subprocess.CalledProcessError:
            print("Notarization setup failed. The local release configuration was not changed.",
                  file=sys.stderr)
            if account or not sys.stdin.isatty() or input("Try again? [y/N] ").strip().lower() != "y":
                raise SystemExit(1) from None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("team_id", nargs="?", help="Defaults to the only Developer ID Application team")
    parser.add_argument("--apple-id", help="Account used for notarization")
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS"):
        raise SystemExit("Run setup on the signing Mac only")
    os.environ["MACOS_TEAM_ID"] = args.team_id or detect_team()
    team = mac.team_id()
    mac.identity(team)
    store_local_login(team, args.apple_id)
    mac.TEAM_FILE.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=mac.TEAM_FILE.parent, delete=False) as config:
        config.write(team + "\n")
    Path(config.name).replace(mac.TEAM_FILE)
    print("Local Mac releases now require Developer ID signing and notarization.")


if __name__ == "__main__":
    main()
