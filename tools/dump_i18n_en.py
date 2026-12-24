import pathlib
import re

text = pathlib.Path("src/scripts/lib/cinecam_lang_en.luau").read_text(encoding="utf-8")
pairs = re.findall(r'\["([^"]+)"\] = "(.*)",?\s*$', text, re.M)
print(len(pairs))
out = pathlib.Path("tools/i18n_en_dump.txt")
out.write_text("\n".join(f"{k}\t{v}" for k, v in pairs), encoding="utf-8")
print("wrote", out)
