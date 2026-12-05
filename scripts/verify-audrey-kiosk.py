#!/usr/bin/env python3
"""Verify the immutable Audrey boot region and trailer after macOS mounts D:."""
import hashlib
import plistlib
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
if len(sys.argv) == 3 and sys.argv[1] == "--app":
    image = root / f"build/audrey-{sys.argv[2]}-62720.img"
    expected_sha = Path(str(image) + ".sha256").read_text().strip()
elif sys.argv[1:] == ["--single"]:
    image = root / "build/audrey-single-62720.img"
    expected_sha = "7bed73ed19656dc6803dda7e02db4270c5ac88de72e39e1815e8d283fc1ae7a6"
elif sys.argv[1:] == ["--autostart"]:
    image = root / "build/audrey-autostart-62720.img"
    expected_sha = "ac8b2edb29cb3cb74f2c5a259da97a01231c75c154e6a67355666533fe69e84b"
elif not sys.argv[1:]:
    image = root / "build/audrey-kiosk-62720.img"
    expected_sha = "4afbcaf4b51d4f1a3ae41c4bc653996cc07485f9b879d76306e9913d4516aa9b"
else:
    sys.exit("Usage: verify-audrey-kiosk.py [--single|--autostart|--app NAME]")
raw = Path("/dev/rdisk6")
size = 32112640
boot_bytes = 16515072

info = plistlib.loads(subprocess.check_output(["diskutil", "info", "-plist", "/dev/disk6"]))
for key, value in {"DeviceIdentifier": "disk6", "TotalSize": size,
                   "Internal": False, "Removable": True, "WholeDisk": True}.items():
    if info.get(key) != value:
        sys.exit(f"Wrong card: {key}={info.get(key)!r}, expected {value!r}")

if image.stat().st_size != size or hashlib.sha256(image.read_bytes()).hexdigest() != expected_sha:
    sys.exit("Prepared image changed")

with image.open("rb") as source, raw.open("rb") as card:
    offset = 0
    while offset < boot_bytes:
        count = min(1024 * 1024, boot_bytes - offset)
        if source.read(count) != card.read(count):
            sys.exit(f"Boot region mismatch near byte {offset}")
        offset += count
    source.seek(size - 512)
    card.seek(size - 512)
    if source.read(512) != card.read(512):
        sys.exit("Audrey card trailer mismatch")

print("SUCCESS: Audrey boot region and card trailer match the prepared image.")
print("The writable D: filesystem can differ because macOS adds metadata.")
