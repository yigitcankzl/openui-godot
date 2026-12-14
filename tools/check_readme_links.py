#!/usr/bin/env python3
"""Fail when README.md or docs/GUIDE.md names a missing relative file."""

import re
from pathlib import Path
from urllib.parse import unquote


ROOT = Path(__file__).resolve().parent.parent
README = ROOT / "README.md"
LINK = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)|(?:src|href)=\"([^\"]+)\"")


def relative_targets(markdown: str) -> list[str]:
    return [match.group(1) or match.group(2) for match in LINK.finditer(markdown)]


assert relative_targets('[x](a.md) <img src="b.png">') == ["a.md", "b.png"]

missing = []
count = 0
for page in (README, ROOT / "docs" / "GUIDE.md"):
    for target in relative_targets(page.read_text(encoding="utf-8")):
        count += 1
        path = unquote(target.split("#", 1)[0])
        if path and "://" not in path and not path.startswith(("#", "mailto:")):
            if not (page.parent / path).exists():
                missing.append(f"{page.name}: {target}")

if missing:
    raise SystemExit("missing README links:\n" + "\n".join(missing))
print(f"README and guide links: {count} resolved")
