from pathlib import Path

en = Path("tools/i18n_en_dump.txt").read_text(encoding="utf-8").splitlines()
print("en", len(en))
for code in ("es", "ru", "uk", "fr", "de", "pt", "he", "ar", "fa", "ur", "ja", "ko", "zh"):
    lines = Path(f"tools/i18n_{code}.txt").read_text(encoding="utf-8").splitlines()
    print(code, len(lines), "MATCH" if len(lines) == len(en) else "MISMATCH")
    for i, (e, t) in enumerate(zip(en, lines), 1):
        ek, ev = e.split("\t", 1)
        for ph in ("%s", "%d"):
            if ev.count(ph) != t.count(ph):
                print(f"  placeholder {ph} line {i} {ek}: en={ev.count(ph)} {code}={t.count(ph)}")
