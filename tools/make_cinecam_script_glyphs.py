"""Build glyph and word sheets for Hebrew, Arabic-script and CJK menus.

Manrope covers the Latin and Cyrillic menus. These languages need their own
Noto faces (SIL OFL). Word sprites stay the cheap draw path. CJK phrases that
are wider than a sheet are stored as shorter runs, and the menu matches the
longest run it knows.
"""

from __future__ import annotations

import hashlib
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFont

try:
    import arabic_reshaper
    from bidi.algorithm import get_display
except ImportError as exc:
    raise SystemExit("install arabic-reshaper and python-bidi to build RTL sheets") from exc

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "tools", "fonts")
UI = os.path.join(ROOT, "src", "scripts", "cinecam_ui")
LIB = os.path.join(ROOT, "src", "scripts", "lib")

LANGS = {
    "he": "NotoSansHebrew.ttf",
    "ar": "NotoSansArabic.ttf",
    "fa": "NotoSansArabic.ttf",
    "ur": "NotoSansArabic.ttf",
    "ja": "NotoSansJP.ttf",
    "ko": "NotoSansKR.ttf",
    "zh": "NotoSansTC.ttf",
}
RTL = {"he", "ar", "fa", "ur"}
CJK = {"ja", "ko", "zh"}
# Picker values come from I18n.NATIVE, not the language tables.
NATIVE = {
    "he": "עברית",
    "ar": "العربية",
    "fa": "فارسی",
    "ur": "اردو",
    "ja": "日本語",
    "ko": "한국어",
    "zh": "繁體中文",
}
SIZES = (20, 34, 60)
WORD_SIZES = (24, 34)
SHEET = 2048
CAP, LINE, BASE = 0.7, 37 / 30, 29 / 30
EDGE, GAP = 1, 2
LATIN = list(range(32, 127)) + [0xA0, 0xB0, 0x2013, 0x2014, 0x2026]


def load(path: str, px: float) -> ImageFont.FreeTypeFont:
    font = ImageFont.truetype(path, px, layout_engine=ImageFont.Layout.BASIC)
    try:
        axes = font.get_variation_axes()
        values = []
        for axis in axes:
            name = axis.get("name", b"")
            tag = name.decode() if isinstance(name, bytes) else str(name)
            if "Weight" in tag or tag == "wght":
                values.append(500)
            elif "Width" in tag or tag == "wdth":
                values.append(100)
            else:
                values.append(axis.get("default", 0))
        if values:
            font.set_variation_by_axes(values)
    except Exception:
        pass
    return font


def visual(code: str, text: str) -> str:
    if code in ("ar", "fa", "ur"):
        return get_display(arabic_reshaper.reshape(text))
    if code == "he":
        return get_display(text)
    return text


def save_sheet(alpha: Image.Image, name: str) -> str:
    sheet = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
    sheet.putalpha(alpha)
    tag = hashlib.sha1(alpha.tobytes() + repr(alpha.size).encode()).hexdigest()[:6]
    path = f"{name}_{tag}.png"
    sheet.save(os.path.join(UI, path), "PNG", optimize=True)
    return "cinecam_ui/" + path


def lang_text(code: str) -> str:
    with open(os.path.join(LIB, f"cinecam_lang_{code}.luau"), encoding="utf-8") as f:
        return f.read()


def lang_pairs(code: str) -> list[tuple[str, str]]:
    return re.findall(r'\["([^"]+)"\] = "((?:[^"\\]|\\.)*)"', lang_text(code))


def collect_codes(code: str) -> list[int]:
    chars = set(LATIN)
    texts = [text.replace('\\"', '"') for _, text in lang_pairs(code)]
    if code in NATIVE:
        texts.append(NATIVE[code])
    for text in texts:
        chars.update(ord(ch) for ch in text)
        shaped = visual(code, text)
        chars.update(ord(ch) for ch in shaped)
    chars.discard(0x22)
    return sorted(chars)


def pack_glyphs(code: str, font_path: str, codes: list[int], em: float):
    sheets: list[Image.Image] = []
    fonts = []

    def new_sheet():
        sheets.append(Image.new("L", (SHEET, SHEET), 0))
        return 0, GAP, 0

    for size in SIZES:
        font = load(font_path, size * em)
        big = load(font_path, 1000)
        glyphs = []
        if not sheets:
            sheet_i, x, y, row_h = 0, *new_sheet()
        else:
            sheet_i, x, y, row_h = len(sheets) - 1, GAP, GAP, 0
            # Continue on the last sheet when it still has room.
            bbox = sheets[-1].getbbox()
            if bbox:
                y = bbox[3] + GAP
        draw = ImageDraw.Draw(sheets[sheet_i])
        for cp in codes:
            ch = chr(cp)
            adv = big.getlength(ch) / 1000 * size * em
            left, top, right, bottom = font.getbbox(ch, anchor="ls")
            if cp in (32, 0xA0) or right <= left or bottom <= top:
                glyphs.append((cp, sheet_i + 1, 0, 0, 0, 0, 0, 0, adv))
                continue
            left, top, right, bottom = left - EDGE, top - EDGE, right + EDGE, bottom + EDGE
            w, h = int(right - left), int(bottom - top)
            if x + w + GAP > SHEET:
                x, y, row_h = GAP, y + row_h + GAP, 0
            if y + h + GAP > SHEET:
                sheet_i, x, y, row_h = len(sheets), *new_sheet()
                draw = ImageDraw.Draw(sheets[sheet_i])
            draw.text((x - left, y - top), ch, font=font, fill=255, anchor="ls")
            glyphs.append((cp, sheet_i + 1, x, y, w, h, left, BASE * size + top, adv))
            x += w + GAP
            row_h = max(row_h, h)
        fonts.append((size, glyphs))

    files = []
    for i, alpha in enumerate(sheets, 1):
        box = alpha.getbbox() or (0, 0, SHEET, 8)
        used = min(SHEET, (box[3] + 3) // 4 * 4)
        files.append(save_sheet(alpha.crop((0, 0, SHEET, used)), f"cinecam_text_{code}_{i}"))
        # Height is stored per file below.
        files[-1] = (files[-1], used)
    return files, fonts


def write_glyphs(code: str, files, fonts) -> None:
    lines = [
        "-- Generated by tools/make_cinecam_script_glyphs.py. Do not edit by hand.",
        f"-- {code} menu glyphs. glyphs[code] = {{ x, y, w, h, left, top, advance, sheet }}.",
        "return {",
        f'\tfile = "{files[0][0]}",',
        "\tfiles = {",
    ]
    for path, height in files:
        lines.append(f'\t\t{{ file = "{path}", width = {SHEET}, height = {height} }},')
    lines += [
        "\t},",
        f"\twidth = {SHEET},",
        f"\theight = {files[0][1]},",
        f"\tline = {LINE:.5f},",
        f"\tbase = {BASE:.5f},",
        "\tfonts = {",
    ]
    for size, glyphs in fonts:
        lines += ["\t\t{", f"\t\t\tsize = {size},", "\t\t\tglyphs = {"]
        for cp, sheet, gx, gy, w, h, xoff, yoff, adv in glyphs:
            lines.append(
                f"\t\t\t\t[{cp}] = {{ {gx}, {gy}, {w}, {h}, {xoff:g}, {yoff:.2f}, {adv:.2f}, {sheet} }},"
            )
        lines += ["\t\t\t},", "\t\t},"]
    lines += ["\t},", "}", ""]
    with open(os.path.join(LIB, f"cinecam_glyphs_{code}.luau"), "w", encoding="utf-8", newline="\n") as out:
        out.write("\n".join(lines))


def menu_words(code: str) -> list[str]:
    words = set()
    for key, text in lang_pairs(code):
        if key.startswith("vise."):
            continue
        raw = text.replace('\\"', '"')
        for word in raw.split():
            if len(word) > 1 and "%" not in word:
                words.add(word)
        if code in CJK:
            chars = [ch for ch in raw if not ch.isspace() and ch != "%"]
            words.update(chars)
            compact = "".join(chars)
            # Two and three character runs keep CJK pages under the sprite cap.
            for n in (2, 3):
                for i in range(0, max(0, len(compact) - n + 1)):
                    words.add(compact[i : i + n])
    native = NATIVE.get(code)
    if native:
        words.add(native)
    return sorted(words)


def write_word_parts(code: str, size: int, spots: list[str]) -> str:
    """Keep each required module under VISE's source limit."""
    prefix = f"cinecam_words_{code}_{size}_"
    for old in Path_glob(prefix):
        os.remove(old)
    if not spots:
        return '[==[]==]'
    chunks: list[list[str]] = [[]]
    used = 0
    for line in spots:
        extra = len(line.encode("utf-8")) + 1
        if chunks[-1] and used + extra > 120_000:
            chunks.append([])
            used = 0
        chunks[-1].append(line)
        used += extra
    if len(chunks) == 1:
        return "[==[\n" + "\n".join(chunks[0]) + "\n]==]"
    names = []
    for i, chunk in enumerate(chunks, 1):
        name = f"cinecam_words_{code}_{size}_{i}"
        path = os.path.join(LIB, name + ".luau")
        body = "-- Generated by tools/make_cinecam_script_glyphs.py. Do not edit by hand.\nreturn [==[\n"
        body += "\n".join(chunk) + "\n]==]\n"
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(body)
        names.append(name)
    return "{ " + ", ".join(f'"{name}"' for name in names) + " }"


def Path_glob(prefix: str) -> list[str]:
    folder = LIB
    out = []
    for name in os.listdir(folder):
        if name.startswith(prefix) and name.endswith(".luau") and name[len(prefix) : -5].isdigit():
            out.append(os.path.join(folder, name))
    return out


def word_sheets(code: str, font_path: str, em: float) -> int:
    words = menu_words(code)
    out = [
        "-- Generated by tools/make_cinecam_script_glyphs.py. Do not edit by hand.",
        "-- Each line: word, sheet, x, y, w, h, left, top, advance.",
        "return {",
    ]
    for size in WORD_SIZES:
        font = load(font_path, size * em)
        cells = []
        for word in words:
            drawn = visual(code, word)
            adv = font.getlength(drawn)
            tile = Image.new("L", (int(adv) + 2 * size, 2 * size), 0)
            ImageDraw.Draw(tile).text((size // 2, size * 1.4), drawn, font=font, fill=255, anchor="ls")
            box = tile.getbbox()
            if not box:
                continue
            box = (box[0] - EDGE, box[1] - EDGE, box[2] + EDGE, box[3] + EDGE)
            tile = tile.crop(box)
            if tile.width + 2 * GAP > SHEET:
                continue
            cells.append((word, tile, box[0] - size // 2, BASE * size + box[1] - size * 1.4, adv))
        cells.sort(key=lambda c: (-c[1].height, c[0]))
        sheets, spots = [], []
        x = y = row_h = 0
        for word, tile, left, top, adv in cells:
            if not sheets or x + tile.width + GAP > SHEET:
                x, y, row_h = GAP, y + row_h + GAP, 0
            if not sheets or y + tile.height + GAP > SHEET:
                sheets.append([Image.new("L", (SHEET, SHEET), 0), 0])
                x, y = GAP, GAP
            sheets[-1][0].paste(tile, (x, y))
            spots.append(f"{word} {len(sheets)} {x} {y} {tile.width} {tile.height} {left} {top:.2f} {adv:.2f}")
            x += tile.width + GAP
            row_h = max(row_h, tile.height)
            sheets[-1][1] = y + row_h + GAP
        out += ["\t{", f"\t\tsize = {size},", "\t\tsheets = {"]
        for i, (alpha, used) in enumerate(sheets, 1):
            used = (used + 3) // 4 * 4
            name = save_sheet(alpha.crop((0, 0, SHEET, used)), f"cinecam_words_{code}_{size}_{i}")
            out.append(f'\t\t\t{{ file = "{name}", width = {SHEET}, height = {used} }},')
        parts = write_word_parts(code, size, spots)
        out += ["\t\t},"]
        if parts.startswith("{"):
            out += ["\t\tparts = " + parts + ",", "\t},"]
        else:
            out += ["\t\twords = " + parts + ",", "\t},"]
    out += ["}", ""]
    with open(os.path.join(LIB, f"cinecam_words_{code}.luau"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    return len(words)


def main() -> int:
    missing = [name for name in set(LANGS.values()) if not os.path.isfile(os.path.join(FONTS, name))]
    if missing:
        raise SystemExit("missing fonts: " + ", ".join(missing))
    wanted = set(sys.argv[1:]) or set(LANGS)
    unknown = wanted - set(LANGS)
    if unknown:
        raise SystemExit("unknown language: " + ", ".join(sorted(unknown)))
    for code, name in LANGS.items():
        if code not in wanted:
            continue
        path = os.path.join(FONTS, name)
        big = load(path, 1000)
        left, top, right, bottom = big.getbbox("H", anchor="ls")
        em = CAP / (-top / 1000) if top < 0 else 1.0
        codes = collect_codes(code)
        files, fonts = pack_glyphs(code, path, codes, em)
        write_glyphs(code, files, fonts)
        print(code, len(codes), "glyphs", word_sheets(code, path, em), "words")
    return 0


if __name__ == "__main__":
    sys.exit(main())
