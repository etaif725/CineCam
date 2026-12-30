"""Build every language module from i18n_en_dump.txt and matching line lists."""

from __future__ import annotations

import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
LIB = ROOT / "src" / "scripts" / "lib"
TOOLS = ROOT / "tools"


def english_pairs() -> list[tuple[str, str]]:
    text = (TOOLS / "i18n_en_dump.txt").read_text(encoding="utf-8")
    pairs = []
    seen = set()
    for n, line in enumerate(text.splitlines(), 1):
        key, _, value = line.partition("\t")
        if not re.fullmatch(r"[\w.]+", key) or key in seen or not value.strip():
            raise SystemExit(f"en: invalid or duplicate entry on line {n}: {key}")
        seen.add(key)
        pairs.append((key, value))
    if not pairs:
        raise SystemExit("en: empty translation file")
    return pairs


def escape(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"')


def write_lang(code: str, values: list[str], pairs: list[tuple[str, str]]) -> None:
    lines = [
        "-- English UI strings. Other languages fall back here for any missing key."
        if code == "en" else f"-- {code} UI strings. Missing keys fall back to English at runtime.",
        "return {",
    ]
    for (key, _), value in zip(pairs, values):
        lines.append(f'\t["{key}"] = "{escape(value)}",')
    lines += ["}", ""]
    (LIB / f"cinecam_lang_{code}.luau").write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    pairs = english_pairs()
    languages = {"en": [value for _, value in pairs]}
    for code in ("es", "ru", "uk", "fr", "de", "pt", "he", "ar", "fa", "ur", "ja", "ko", "zh"):
        path = TOOLS / f"i18n_{code}.txt"
        values = path.read_text(encoding="utf-8").splitlines()
        if len(values) != len(pairs):
            raise SystemExit(f"{code}: {len(values)} lines, expected {len(pairs)}")
        for (key, english), value in zip(pairs, values):
            if not value.strip() or re.findall(r"%[sd]", value) != re.findall(r"%[sd]", english):
                raise SystemExit(f"{code}: empty text or mismatched placeholders for {key}")
        languages[code] = values

    for code, values in languages.items():
        write_lang(code, values, pairs)
        print("wrote", code, len(values))


if __name__ == "__main__":
    main()
