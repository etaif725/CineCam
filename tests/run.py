"""Bundles the CineCam scripts with tests/harness.luau and runs them with luau.exe.

Usage: python tests/run.py [path-to-luau.exe]
The default luau.exe is .tools/luau.exe (from https://github.com/luau-lang/luau/releases).

Every native the scripts name must be in the game's native map, or the mock would happily
answer for a native the game does not have. The map is VISE's profiles/natives.<build>.json:
set VISE_NATIVES to it, or keep the VISE runner bundle beside this repository.
"""

import glob
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(ROOT, "src", "scripts")
NATIVE_NAME = re.compile(r'"([A-Z0-9_]+::[A-Z0-9_]+)"')


def read(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


def native_map() -> str | None:
    path = os.environ.get("VISE_NATIVES")
    if path:
        return path
    found = sorted(glob.glob(os.path.join(os.path.dirname(ROOT), "VISE-Runner-Bundle-*", "profiles", "natives.*.json")))
    return found[-1] if found else None


def check_natives(paths: list[str]) -> bool:
    path = native_map()
    if path is None:
        print("natives: no VISE native map found, names not checked (set VISE_NATIVES)")
        return True
    with open(path, encoding="utf-8") as f:
        known = {n["name"] for n in json.load(f)["natives"]}
    missing = []
    for p in paths:
        for line_no, line in enumerate(read(p).splitlines(), 1):
            for name in NATIVE_NAME.findall(line):
                # VISE registers its own VISE:: natives at runtime; they are not in the game's map.
                if not name.startswith("VISE::") and name not in known:
                    missing.append(f"{os.path.basename(p)}:{line_no}: {name}")
    for m in missing:
        print("natives: not in " + os.path.basename(path) + ": " + m)
    return not missing


# These fault inside GTA VI 1.0.2.1 and can hang the game. Both read a 64-bit model hash.
UNSAFE_NATIVES = ("VEHICLE::GET_CLOSEST_VEHICLE", "VEHICLE::GET_RANDOM_VEHICLE_IN_SPHERE")


def check_unsafe(paths: list[str]) -> bool:
    bad = [f"{os.path.basename(p)}: {n}" for p in paths for n in UNSAFE_NATIVES if f'"{n}"' in read(p)]
    for b in bad:
        print("natives: crashes the game: " + b)
    return not bad


UI_PATH = re.compile(r'"(cinecam_ui/[^"]+)"')


def check_ui_files(paths: list[str]) -> bool:
    """Every cinecam_ui image the scripts draw must ship in src/scripts/cinecam_ui."""
    missing = []
    for p in paths:
        for line_no, line in enumerate(read(p).splitlines(), 1):
            for rel in UI_PATH.findall(line):
                if not os.path.isfile(os.path.join(SCRIPTS, *rel.split("/"))):
                    missing.append(f"{os.path.basename(p)}:{line_no}: {rel}")
    for m in missing:
        print("ui: missing file: " + m)
    return not missing


def main() -> int:
    luau = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, ".tools", "luau.exe")
    sources = glob.glob(os.path.join(SCRIPTS, "lib", "*.luau"))
    # VISE's own libraries the mod requires (menu_bridge.luau, MIT, from letilav0/VISE).
    sources += glob.glob(os.path.join(ROOT, "tests", "vendor", "*.luau"))
    modules = {os.path.splitext(os.path.basename(p))[0]: read(p) for p in sources}
    modules["cinecam_main"] = read(os.path.join(SCRIPTS, "cinecam.luau"))
    own = glob.glob(os.path.join(SCRIPTS, "lib", "*.luau")) + [os.path.join(SCRIPTS, "cinecam.luau")]
    if not check_natives(own):
        return 1
    if not check_unsafe(own):
        return 1
    if not check_ui_files(own):
        return 1

    parts = [
        "local __modules = {}",
        "local __cache = {}",
        "local function require(name)",
        "\tif __cache[name] ~= nil then return __cache[name] end",
        "\tlocal f = __modules[name]",
        "\tif f == nil then error('no module ' .. name) end",
        "\tlocal v = f()",
        "\t__cache[name] = if v == nil then true else v",
        "\treturn __cache[name]",
        "end",
        "local __harness = (function()\n" + read(os.path.join(ROOT, "tests", "harness.luau")) + "\nend)()",
    ]
    for name, src in modules.items():
        parts.append(f"__modules[{name!r}] = function()\n{src}\nend")
    parts.append("__harness(require)")

    bundle = os.path.join(ROOT, ".tools", "bundle.luau")
    os.makedirs(os.path.dirname(bundle), exist_ok=True)
    with open(bundle, "w", encoding="utf-8") as f:
        f.write("\n".join(parts))
    return subprocess.call([luau, bundle])


if __name__ == "__main__":
    sys.exit(main())
