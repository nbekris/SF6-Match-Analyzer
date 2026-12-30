"""Build from the working tree. Only the explicit deploy action writes to SF6."""
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
sys.path.insert(0, str(ROOT / ".test-deps"))
from lupa.lua54 import LuaRuntime

GAME = Path(os.environ.get("SF6_GAME_DIR", r"D:\Steamv2\steamapps\common\Street Fighter 6"))
ENTRY = Path("reframework/autorun/SF6Analyzer.lua")
SCRIPTS = [ENTRY, *sorted(ENTRY.with_suffix("").rglob("*.lua"))]
FILES = SCRIPTS + [Path("reframework/fonts") / name for name in
                   ("BarlowCondensed-ExtraBoldItalic.ttf", "OFL.txt")]
VERSION = re.search(r'local version\s*=\s*"([\d.]+)"', ENTRY.read_text()).group(1)


def check():
    lua = LuaRuntime()
    for path in FILES:
        if not path.stat().st_size:
            raise ValueError(f"Empty file {path}")
    for path in SCRIPTS:
        lua.compile(path.read_bytes(), name="@" + path.as_posix())
    print(f"SF6 Analyzer {VERSION} - checked {len(SCRIPTS)} Lua files")


def test():
    check()
    for path in sorted(Path("tests").glob("*.lua")):
        LuaRuntime().execute(path.read_bytes(), name="@" + path.as_posix())


def package():
    test()
    archive = Path("out") / f"SF6Analyzer-v{VERSION}.zip"
    archive.parent.mkdir(exist_ok=True)
    files = [Path("README.md"), *FILES]
    with ZipFile(archive, "w", ZIP_DEFLATED) as z:
        for path in files:
            z.write(path)
    with ZipFile(archive) as z:
        for path in files:
            if z.read(path.as_posix()) != path.read_bytes():
                raise IOError(path)
    print("Verified", archive)


def deploy():
    package()
    if not (GAME / "StreetFighter6.exe").is_file() or not (GAME / "reframework/autorun").is_dir():
        raise SystemExit("Set SF6_GAME_DIR to the SF6 installation with REFramework installed")
    backup = Path("out/backups") / datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    changed = [p for p in reversed(FILES) if not (GAME / p).exists()
               or (GAME / p).read_bytes() != p.read_bytes()]
    for path in changed:
        if (GAME / path).exists():
            (backup / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(GAME / path, backup / path)
    for path in changed:
        target = GAME / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)
        if target.read_bytes() != path.read_bytes():
            raise IOError(target)
    print(f"Updated {len(changed)} files in {GAME}")
    if backup.exists():
        print("Previous files saved to", backup)


def diagnostics():
    test()
    env = dict(os.environ, PYTHONPATH=str(ROOT / ".test-deps"))
    for script, fixture in [("career", "history-v120"), ("trends", "history-v120"),
                            ("lifetime", "history-v111"), ("overlay", "v099")]:
        path = GAME / "reframework/data" / f"SF6Analyzer-{fixture}.json"
        subprocess.run([sys.executable, f"tests/{script}.py", str(path)], env=env, check=True)


if __name__ == "__main__":
    actions = dict(check=check, test=test, package=package, deploy=deploy, diagnostics=diagnostics)
    actions[sys.argv[1] if len(sys.argv) > 1 else "test"]()
