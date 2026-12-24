import pathlib
import re

text = pathlib.Path("src/scripts/lib/cinecam_lang_en.luau").read_text(encoding="utf-8")
keys = re.findall(r'\["([^"]+)"\]', text)
print(len(keys))
