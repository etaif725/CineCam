"""Verify the staged Studio kit and copy missing runtime files only."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
KIT = ROOT / "installer_media/New Concept 2.3.0/CineCam-Asset-Kit"
RUNTIME = KIT / "src/scripts"


def main():
    for line in (KIT / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines():
        digest, name = line.split("  ", 1)
        if hashlib.sha256((KIT / name).read_bytes()).hexdigest() != digest:
            raise SystemExit(f"Kit mismatch: {name}")
    files = [p for p in RUNTIME.rglob("*") if p.is_file()]
    images = [p for p in files if p.suffix == ".png"]
    if len(images) != 205 or len(list((KIT / "reference").glob("*.png"))) != 15:
        raise SystemExit("Incomplete Studio kit")
    for path in images:
        with Image.open(path) as im:
            im.load()
            if max(im.size) > 2048:
                raise SystemExit(f"Oversized texture: {path}")
    for src in files:
        dst = ROOT / src.relative_to(KIT)
        if dst.exists() and dst.read_bytes() != src.read_bytes():
            raise SystemExit(f"Runtime conflict: {dst}")
    with tempfile.TemporaryDirectory() as tmp:
        check = Path(tmp) / "smoke.luau"
        module = (RUNTIME / "lib/cinecam_studio.luau").read_text(encoding="utf-8")
        smoke = (KIT / "source/smoke.luau").read_text(encoding="utf-8")
        check.write_text(f"local Studio = (function()\n{module}\nend)()\nprint((function()\n{smoke}\nend)())", encoding="utf-8")
        subprocess.run([ROOT / ".tools/luau.exe", check], check=True)
    for src in files:
        dst = ROOT / src.relative_to(KIT)
        if not dst.exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, dst)
    print(f"Verified {len(files)} runtime files, including {len(images)} textures")


if __name__ == "__main__":
    main()
