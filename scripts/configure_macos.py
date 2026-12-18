#!/usr/bin/env python3
"""Activate the shared release identity on this Mac and optionally on GitHub."""
import argparse
import base64
import getpass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
import macos_release as mac

REPOS = ("HendrikReh/Folio", "HendrikReh/fireshark")
ENVIRONMENT = "macos-signing"


def api(path, method="GET", body=None):
    command = ["gh", "api", "--hostname", "github.com", "-X", method, path]
    if body is not None:
        command.extend(["--input", "-"])
    return json.loads(subprocess.check_output(
        command, input=json.dumps(body) if body is not None else None, text=True))


def require_tag_environment(repo):
    """Create only a missing environment. Never overwrite an existing policy."""
    root = f"repos/{repo}/environments"
    path = f"{root}/{ENVIRONMENT}"
    policies = path + "/deployment-branch-policies"
    listing = api(root + "?per_page=100")
    if listing["total_count"] > len(listing["environments"]):
        raise SystemExit(f"Review the environments on {repo} before provisioning")
    if not any(item["name"].lower() == ENVIRONMENT for item in listing["environments"]):
        api(path, "PUT", {"deployment_branch_policy": {
            "protected_branches": False, "custom_branch_policies": True}})
        api(policies, "POST", {"name": "v*", "type": "tag"})
    policy = api(path).get("deployment_branch_policy") or {}
    if policy.get("custom_branch_policies"):
        rules = api(policies)
        if rules["total_count"] == 1 and all(
                rule.get("type") == "tag" and rule["name"] == "v*" for rule in rules["branch_policies"]):
            return
    raise SystemExit(f"Restrict {repo} → Settings → Environments → {ENVIRONMENT} to tags v* only")


def provision(team, apple_id, p12):
    payload = base64.b64encode(p12.read_bytes())
    if not payload or p12.suffix.lower() != ".p12" or len(payload) > 48 * 1024:
        raise SystemExit("Expected a password-protected .p12 suitable for a GitHub secret")
    password = getpass.getpass("Password for the exported .p12: ")
    token = getpass.getpass("Apple app-specific password for the two GitHub workflows: ")
    if not password or not token:
        raise SystemExit("Both passwords are required")
    values = {"MACOS_P12_BASE64": payload, "MACOS_P12_PASSWORD": password.encode(),
              "MACOS_APPLE_ID": apple_id.encode(), "MACOS_APP_PASSWORD": token.encode()}
    for repo in REPOS:
        require_tag_environment(repo)
    # Set the required team in both repositories first. A partial setup blocks publication.
    for repo in REPOS:
        mac.run("gh", "variable", "set", "MACOS_TEAM_ID", "--repo", repo, "--body", team)
    for repo in REPOS:
        for name, value in values.items():
            subprocess.run(["gh", "secret", "set", name, "--repo", repo, "--env", ENVIRONMENT],
                           input=value, check=True)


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
    parser.add_argument("--github-p12", type=Path,
                        help="Also provision Folio and Fireshark from an exported signing identity")
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS"):
        raise SystemExit("Run setup on the signing Mac only")
    os.environ["MACOS_TEAM_ID"] = args.team_id or detect_team()
    team = mac.team_id()
    mac.identity(team)
    apple_id = store_local_login(team, args.apple_id)
    mac.TEAM_FILE.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=mac.TEAM_FILE.parent, delete=False) as config:
        config.write(team + "\n")
    Path(config.name).replace(mac.TEAM_FILE)
    print("Local Mac releases now require Developer ID signing and notarization.")
    if args.github_p12:
        os.environ["GH_HOST"] = "github.com"
        provision(team, apple_id, args.github_p12)
        print("Configured both GitHub release environments.")


if __name__ == "__main__":
    main()
