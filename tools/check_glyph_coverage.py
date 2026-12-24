"""Every UI character in the 7 languages must exist in the CineCam extra atlas."""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
glyphs_text = (ROOT / "src/scripts/lib/cinecam_glyphs.luau").read_text(encoding="utf-8")
codes = {int(n) for n in re.findall(r"\[(\d+)\] =", glyphs_text)}
codes.add(32)

missing = {}
for code in ("en", "es", "ru", "uk", "fr", "de", "pt"):
    text = (ROOT / f"src/scripts/lib/cinecam_lang_{code}.luau").read_text(encoding="utf-8")
    values = re.findall(r'\] = "(.*)",\s*$', text, re.M)
    blob = "".join(values)
    for ch in blob:
        o = ord(ch)
        if o > 126 or (o < 32 and ch not in "\t"):
            if o not in codes:
                missing.setdefault(ch, set()).add(code)

for name in ("English", "Español", "Русский", "Українська", "Français", "Deutsch", "Português"):
    for ch in name:
        o = ord(ch)
        if (o > 126 or o < 32) and o not in codes:
            missing.setdefault(ch, set()).add("native")

if missing:
    for ch, langs in sorted(missing.items(), key=lambda kv: ord(kv[0])):
        print(f"U+{ord(ch):04X} {ch!r} missing in atlas; used by {sorted(langs)}")
    raise SystemExit(1)
print("all UI characters covered", len(codes), "glyphs")
