from pathlib import Path

for path in (Path("tools/i18n_uk.txt"), Path("src/scripts/lib/cinecam_lang_uk.luau")):
    raw = path.read_text(encoding="utf-8")
    raw = raw.replace("Шеврон" + "\u044b", "Шеврон" + "\u0438")
    raw = raw.replace("шеврон" + "\u044b", "шеврон" + "\u0438")
    path.write_text(raw, encoding="utf-8")
    left = raw.count("\u044b")
    print(path, "remaining U+044B", left)
