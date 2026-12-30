"""Build a player ZIP from a committed revision, never the working directory.

Run `python -m pip install Pillow` and `python tools/build_release.py` after
committing the release changes. Use --ref for a different commit. An existing
ZIP is preserved unless --replace is given. Nothing is uploaded by this tool.
"""

import argparse
import hashlib
import io
from pathlib import Path
import re
import struct
import subprocess
import tarfile
import tempfile
import zipfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ENTRY = "src/scripts/cinecam.luau"
PLAYER_FILES = (
    "Install CineCam.cmd", "install_launch.vbs", "install.ps1", "install_ui.ps1",
    "install_gui.ps1", "install_share.json", "Send CineCam report.cmd", "send_report.js",
    "LICENSE", "START HERE.txt", "READ ME FIRST.txt", "README.md", "CHANGELOG.md",
)
MEDIA = ("palm", "lamp", "skyline")
VISE_MODULES = {"menu_bridge", "ui_kit_draw"}
IMPORT = re.compile(r'''(?:\brequire\s*\(|\bpcall\s*\(\s*require\s*,)\s*["']([\w]+)["']''')
TEXTURE = re.compile(r'''["'](cinecam_ui/(?:[\w-]+/)*[\w-]+\.png)["']''')
STUDIO_FONT = re.compile(r'''["'](cinecam_fonts/studio/[\w-]+\.ttf)["']''')


def snapshot(ref):
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT)

    commit = git("rev-parse", "--verify", "--end-of-options", f"{ref}^{{commit}}").decode().strip()
    print(f"Source: {commit}")
    data = git("archive", "--format=tar", commit, "--", *PLAYER_FILES, "src/scripts", "installer_media")
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        return {item.name: archive.extractfile(item).read() for item in archive if item.isfile()}


def runtime_files(source):
    pending = [ENTRY]
    scripts, textures = set(), set()
    while pending:
        path = pending.pop()
        if path in scripts:
            continue
        scripts.add(path)
        code = source[path].decode("utf-8-sig")
        if re.search(r"\blocal\s+LIVE_TEST\s*=\s*true\b", code):
            raise ValueError(f"Disable live testing before publishing {path}")
        for module in IMPORT.findall(code):
            if module not in VISE_MODULES:
                pending.append(f"src/scripts/lib/{module}.luau")
        textures.update("src/scripts/" + name for name in TEXTURE.findall(code))
    return scripts, textures


def png(image):
    out = io.BytesIO()
    image.save(out, format="PNG", optimize=True)
    return out.getvalue()


def mask(raw):
    # Match CineCamArt.Mask's luminance and alpha cutoff. Store only the
    # opacity, so the installer can still apply any theme's tint at runtime.
    with Image.open(io.BytesIO(raw)) as image:
        rgba = image.convert("RGBA")
    pixels = struct.iter_unpack("BBBB", rgba.tobytes())
    opacity = bytes(
        min(a, max(0, ((3*r + 6*g + b) // 10 - 16) * 255 // 170)) if a > 12 else 0
        for r, g, b, a in pixels
    )
    return png(Image.frombytes("L", rgba.size, opacity))


def package(source):
    files = {path: source[path] for path in PLAYER_FILES}
    scripts, textures = runtime_files(source)
    files.update({path: source[path] for path in scripts})
    studio = files.get("src/scripts/lib/cinecam_studio.luau")
    if studio:
        fonts = STUDIO_FONT.findall(studio.decode("utf-8"))
        if len(set(fonts)) != 4 or sum("/studio/" in path for path in textures) < 205:
            raise ValueError("Incomplete CineCam Studio runtime")
        for name in fonts:
            path = "src/scripts/" + name
            files[path] = source[path]
        for family in ("Barlow", "Inter", "Montserrat"):
            path = f"src/scripts/cinecam_fonts/studio/{family}-OFL.txt"
            files[path] = source[path]
    # The installer uses the original logos even when F2 uses Studio artwork.
    for logo in re.findall(rb'logo\s*=\s*"([\w-]+\.png)"', files["install_gui.ps1"]):
        textures.add("src/scripts/cinecam_ui/" + logo.decode())
    if b'"mask.png"' not in files["install_gui.ps1"]:
        raise ValueError("This revision's installer does not support packaged masks")
    for name in MEDIA:
        files[f"installer_media/{name}.mask.png"] = mask(source[f"installer_media/{name}.png"])
    for path in textures:
        data = source[path]
        with Image.open(io.BytesIO(data)) as image:
            if Path(path).name.startswith("CineCam_"):
                # One texture serves both the overlay and the 2048px-limited kit.
                image.thumbnail((1536, 1536), Image.Resampling.LANCZOS)
                data = png(image)
            elif max(image.size) > 2048:
                # Never rescale atlases: their coordinates are baked into Luau.
                raise ValueError(f"Oversize font sheet: {path}")
        files[path] = data
    for logo in re.findall(rb'logo\s*=\s*"([\w-]+\.png)"', files["install_gui.ps1"]):
        if "src/scripts/cinecam_ui/" + logo.decode() not in files:
            raise ValueError(f"Missing installer logo: {logo!r}")
    return files


def build(ref, output_dir, replace):
    source = snapshot(ref)
    version = re.search(rb'local VERSION = "(\d+\.\d+\.\d+)"', source[ENTRY])[1].decode()
    target = output_dir / f"CineCam-{version}.zip"
    if target.exists() and not replace:
        raise FileExistsError(f"{target} exists. Use another --output-dir or --replace.")
    files = package(source)
    output_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output_dir) as tmp:
        path = Path(tmp) / target.name
        with zipfile.ZipFile(path, "w") as archive:
            for name, data in sorted(files.items()):
                archive.writestr(zipfile.ZipInfo(name), data, zipfile.ZIP_DEFLATED, compresslevel=9)
        with zipfile.ZipFile(path) as archive:
            if sorted(archive.namelist()) != sorted(files):
                raise ValueError("Unexpected ZIP contents")
            for name, data in files.items():
                if archive.read(name) != data:
                    raise ValueError(f"Incorrect ZIP payload: {name}")
                if name.endswith(".png"):
                    with Image.open(io.BytesIO(data)) as image:
                        image.load()
        path.replace(target)
    print(f"{target}: {len(files)} files, {target.stat().st_size:,} bytes")
    print("SHA256:", hashlib.sha256(target.read_bytes()).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ref", default="HEAD")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "dist")
    parser.add_argument("--replace", action="store_true")
    args = parser.parse_args()
    build(args.ref, args.output_dir, args.replace)
