#!/usr/bin/env python3
import re
import sys


def section(text, version):
    lines = text.splitlines()
    heading = re.compile(r"^## \[" + re.escape(version) + r"\]")
    start = next((index for index, line in enumerate(lines) if heading.match(line)), None)
    if start is None:
        return ""
    body = []
    for line in lines[start + 1 :]:
        if line.startswith("## [") or re.match(r"^\[[^\]]+\]: ", line):
            break
        body.append(line)
    return "\n".join(body).strip("\n")


def main():
    if len(sys.argv) != 2:
        print("usage: changelog-section.py <version>", file=sys.stderr)
        return 2
    version = sys.argv[1].lstrip("v").split("-")[0]
    with open("CHANGELOG.md", encoding="utf-8") as handle:
        result = section(handle.read(), version)
    if not result:
        print(f"No CHANGELOG entry for {version}", file=sys.stderr)
        return 1
    print(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
