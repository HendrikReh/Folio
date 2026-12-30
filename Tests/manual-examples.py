"""Check documented invocations against the pinned ArgumentParser without executing examples."""
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys


def signature(root, words):
    command = root
    result = []
    while command.get("subcommands"):
        name = words.pop(0) if words else None
        commands = {c["commandName"]: c for c in command["subcommands"]}
        if name not in commands:
            raise ValueError(f"unknown or missing command {name!r}")
        command = commands[name]
        result.append(name)

    arguments = command["arguments"]
    options = {"--" + n["name"]: a for a in arguments for n in a.get("names", []) if n["kind"] == "long"}
    positional = iter(a for a in arguments if a["kind"] == "positional")
    required = {a["valueName"] for a in arguments if not a["isOptional"]}
    tokens = iter(words)
    for word in tokens:
        if word.startswith("-"):
            arg = options.get(word)
            if not arg:
                raise ValueError(f"unknown option {word}")
            result.append(word)
            required.discard(arg["valueName"])
            if arg["kind"] == "flag":
                continue
            word = next(tokens, "")
        else:
            arg = next(positional, None)
            if not arg:
                raise ValueError(f"unexpected argument {word}")
            required.discard(arg["valueName"])
        if not word or word.startswith("-") or ("allValues" in arg and word not in arg["allValues"]):
            raise ValueError(f'invalid or missing {arg["valueName"]} {word!r}')
        # Compare flags, choices, numbers and template fields across translations.
        if arg["valueName"] in ("title", "keywords") or "/" in word or "{" in word:
            word = tuple(re.findall(r"\{[^}]+\}", word))
        result.append(word)
    if required:
        raise ValueError(f"missing {sorted(required)}")
    return result


def examples(root, path):
    results = []
    text = Path(path).read_text().replace("\\\n", " ")
    for block in re.findall(r"^```bash\n(.*?)^```", text, re.M | re.S):
        for line in block.splitlines():
            match = re.match(r"^\s*(?:swift run )?folio-cli (.*)", line)
            if match:
                try:
                    results.append(signature(root, shlex.split(match[1], comments=True)))
                except ValueError as error:
                    raise SystemExit(f"{path} {line}\n{error}") from error
    if not results:
        raise SystemExit(f"No CLI examples in {path}")
    print(f"{path} checked {len(results)} CLI examples")
    return results


def main(binary):
    root = json.loads(subprocess.check_output([binary, "--experimental-dump-help"]))["command"]
    for bad in ("backup erase", "stats --missing", "export --picked", "backup restore",
                "export --to --private", "import --subfolders invalid folder"):
        try:
            signature(root, bad.split())
        except ValueError:
            continue
        raise SystemExit(f"Unexpectedly accepted {bad}")
    en = examples(root, "docs/Manual.md")
    de = examples(root, "docs/Handbuch.md")
    for flag in ("--private", "--dry-run"):
        if not any(flag in command for command in en):
            raise SystemExit(f"Missing manual example for {flag}")
    if en != de:
        raise SystemExit("English and German CLI examples differ in commands, options or values")
    for path in ("README.md", "knowledge/reference/cli.md"):
        examples(root, path)


if __name__ == "__main__":
    main(sys.argv[1])
