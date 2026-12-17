"""Bundles the ViceCam scripts with tests/harness.luau and runs them with luau.exe.

Usage: python tests/run.py [path-to-luau.exe]
The default luau.exe is .tools/luau.exe (from https://github.com/luau-lang/luau/releases).
"""

import glob
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(ROOT, "src", "scripts")


def read(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


def main() -> int:
    luau = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, ".tools", "luau.exe")
    sources = glob.glob(os.path.join(SCRIPTS, "lib", "*.luau"))
    # VISE's own libraries the mod requires (menu_bridge.luau, MIT, from letilav0/VISE).
    sources += glob.glob(os.path.join(ROOT, "tests", "vendor", "*.luau"))
    modules = {os.path.splitext(os.path.basename(p))[0]: read(p) for p in sources}
    modules["vicecam_main"] = read(os.path.join(SCRIPTS, "vicecam.luau"))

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
