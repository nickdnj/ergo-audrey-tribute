#!/usr/bin/env python3
"""Build an Audrey card that runs our own DOS program instead of PC/GEOS.

Usage: python3 scripts/build-audrey-app.py PATH/TO/audrey-pcgeos-card.zip NAME

NAME is a folder under src/audrey-app/ (for example "probe"). Everything in it
goes onto the card's D: drive: *.ASM files are assembled with nasm into .COM
files, *.BAT files get DOS line endings, other files are copied as they are.

The only change to the kit's boot region is one hook in AUTOEXEC.BAT: when
D:\\KIOSK.BAT exists, it runs instead of GEOS. Boot with Datebook ONLY; the
Audrey's internal flash is not touched.

Writes build/audrey-NAME-62720.img and a .sha256 file next to it, which
scripts/flash-audrey.sh --app NAME and verify-audrey-kiosk.py --app NAME use.
Requires nasm, mtools, and dosfstools (for the kit's mkcf.py --log).
"""
import hashlib
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile

ROOT = Path(__file__).resolve().parent.parent
SECTORS = 62720
DOS_OFFSET = 556544
DATA_OFFSET = 16777216
HOOK_OLD = b"if exist D:\\NOGEOS.TXT goto done\r\n"
HOOK_NEW = (b"if exist D:\\KIOSK.BAT call D:\\KIOSK.BAT\r\n"
            b"if exist D:\\KIOSK.BAT goto done\r\n" + HOOK_OLD)


def run(*args, env=None):
    subprocess.run([str(a) for a in args], check=True, env=env)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    kit_zip = Path(sys.argv[1]).expanduser().resolve()
    name = sys.argv[2]
    src = ROOT / "src/audrey-app" / name
    if not kit_zip.is_file():
        sys.exit(f"Missing kit: {kit_zip}")
    if not src.is_dir():
        sys.exit(f"Missing app folder: {src}")
    if not (src / "KIOSK.BAT").is_file():
        sys.exit(f"{src} needs a KIOSK.BAT")
    out = ROOT / f"build/audrey-{name}-{SECTORS}.img"

    with TemporaryDirectory(prefix="audrey-app-") as tmpdir:
        tmp = Path(tmpdir)
        with zipfile.ZipFile(kit_zip) as archive:
            archive.extract("audrey-pcgeos.cf", tmp)
            archive.extract("mkcf.py", tmp)
        base = tmp / "audrey-pcgeos.cf"
        if base.stat().st_size != 16515072:
            sys.exit("Unexpected PC/GEOS base image size")
        with base.open("rb") as stream:
            stream.seek(DOS_OFFSET + 3)
            if stream.read(8) != b"FRDOS5.1":
                sys.exit("Embedded DOS volume not found at expected offset")

        dos = f"{base}@@{DOS_OFFSET}"
        autoexec = tmp / "AUTOEXEC.BAT"
        run("mcopy", "-i", dos, "::AUTOEXEC.BAT", autoexec)
        data = autoexec.read_bytes()
        if data.count(HOOK_OLD) != 1:
            sys.exit("AUTOEXEC.BAT hook point not found exactly once")
        autoexec.write_bytes(data.replace(HOOK_OLD, HOOK_NEW))
        run("mcopy", "-o", "-i", dos, autoexec, "::AUTOEXEC.BAT")
        readback = tmp / "AUTOEXEC.CHK"
        run("mcopy", "-i", dos, "::AUTOEXEC.BAT", readback)
        if HOOK_NEW not in readback.read_bytes():
            sys.exit("AUTOEXEC.BAT hook readback failed")

        stage = tmp / "d"
        stage.mkdir()
        for item in sorted(src.iterdir()):
            if item.name.startswith("."):
                continue
            suffix = item.suffix.upper()
            if suffix == ".ASM":
                run("nasm", "-f", "bin", "-o", stage / (item.stem.upper() + ".COM"), item)
            elif suffix in (".BAT", ".TXT"):
                text = item.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
                (stage / item.name.upper()).write_bytes(text)
            elif item.is_file():
                (stage / item.name.upper()).write_bytes(item.read_bytes())

        out.parent.mkdir(parents=True, exist_ok=True)
        env = os.environ.copy()
        env["PATH"] = "/opt/homebrew/sbin:" + env.get("PATH", "")
        run(sys.executable, tmp / "mkcf.py", "--log", base, SECTORS, out, env=env)
        files = sorted(stage.iterdir())
        run("mcopy", "-i", f"{out}@@{DATA_OFFSET}", *files, "::")
        for f in files:
            back = tmp / ("back-" + f.name)
            run("mcopy", "-i", f"{out}@@{DATA_OFFSET}", "::" + f.name, back)
            if back.read_bytes() != f.read_bytes():
                sys.exit(f"D: readback mismatch: {f.name}")

    if out.stat().st_size != SECTORS * 512:
        sys.exit("Image is not the card's exact size")
    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    Path(str(out) + ".sha256").write_text(digest + "\n")
    print(f"Built {out} ({out.stat().st_size} bytes), SHA-256 {digest}")
    print("D: files: " + ", ".join(f.name for f in files))


if __name__ == "__main__":
    main()
