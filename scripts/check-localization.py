"""Validate catalog encoding, translation coverage, and common replacement artifacts."""

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BROKEN = re.compile(r"[\uFFFD]|[\u00C2\u00C3][\u0080-\u00BF]|\w\?\w| \? (?=[%@])")
LANGUAGES = {"en", "pt-BR"}


def strings_in(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for key, item in value.items():
            yield key
            yield from strings_in(item)
    elif isinstance(value, list):
        for item in value:
            yield from strings_in(item)


def main():
    issues = []
    for path in sorted((ROOT / "Resources").glob("*.xcstrings")):
        try:
            catalog = json.loads(path.read_text(encoding="utf-8"))
        except (UnicodeError, ValueError):
            issues.append(f"{path.name}: expected UTF-8 JSON")
            continue
        for key, entry in catalog["strings"].items():
            missing = LANGUAGES - entry.get("localizations", {}).keys()
            if missing:
                issues.append(f"{path.name}: {key!r} missing {', '.join(sorted(missing))}")
            if any(BROKEN.search(text) for text in strings_in({key: entry})):
                issues.append(f"{path.name}: damaged characters in {key!r}")
    if issues:
        raise SystemExit("\n".join(issues))
    print("String catalogs passed UTF-8 and English/Brazilian Portuguese coverage checks.")


if __name__ == "__main__":
    main()
