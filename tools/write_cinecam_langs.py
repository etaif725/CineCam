"""Write cinecam_lang_*.luau from English keys plus per-language line lists."""

from __future__ import annotations

import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
EN = ROOT / "src" / "scripts" / "lib" / "cinecam_lang_en.luau"
LIB = ROOT / "src" / "scripts" / "lib"
TOOLS = ROOT / "tools"


def english_pairs() -> list[tuple[str, str]]:
    text = EN.read_text(encoding="utf-8")
    return re.findall(r'\["([^"]+)"\] = "(.*)",?\s*$', text, re.M)


def escape(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"')


def write_lang(code: str, values: list[str], pairs: list[tuple[str, str]]) -> None:
    if len(values) != len(pairs):
        raise SystemExit(f"{code}: {len(values)} lines, expected {len(pairs)}")
    lines = [
        f"-- {code} UI strings. Missing keys fall back to English at runtime.",
        "return {",
    ]
    for (key, _), value in zip(pairs, values):
        lines.append(f'\t["{key}"] = "{escape(value)}",')
    lines += ["}", ""]
    (LIB / f"cinecam_lang_{code}.luau").write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    pairs = english_pairs()
    for code in ("es", "ru", "uk", "fr", "de", "pt"):
        path = TOOLS / f"i18n_{code}.txt"
        values = path.read_text(encoding="utf-8").splitlines()
        write_lang(code, values, pairs)
        print("wrote", code, len(values))


if __name__ == "__main__":
    main()
