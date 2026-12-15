#!/usr/bin/env python3
"""Verify QML files do not use unguarded GPU-only shader items under QT_QUICK_BACKEND=software."""

import glob
import re
import sys


FORBIDDEN_TOKENS = ("ClippingRectangle", "ShaderEffect", "ShaderEffectSource")
EXCLUDED_PREFIXES = ("sddm/", "widgets/examples/", ".git/")


def main() -> int:
    bad = []
    for path in sorted(glob.glob("**/*.qml", recursive=True)):
        if path.startswith(EXCLUDED_PREFIXES):
            continue
        with open(path, "r", encoding="utf-8") as f:
            txt = f.read()
        for tok in FORBIDDEN_TOKENS:
            if re.search(rf"\b{tok}\b\s*\{{", txt):
                bad.append((path, tok))
        if (
            re.search(r"\bMultiEffect\b\s*\{", txt)
            and "softwareRendering" not in txt
            and "GraphicsInfo.Software" not in txt
        ):
            bad.append((path, "unguarded MultiEffect"))
    if bad:
        print("Software-backend incompatible QML found:", bad, file=sys.stderr)
        return 1
    print("Software-backend QML check OK.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
