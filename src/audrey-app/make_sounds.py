#!/usr/bin/env python3
"""Extract Audrey's own interface sounds for the exhibit.

Usage: python3 src/audrey-app/make_sounds.py [PATH/TO/kojak-1.02.08.01.afs]

Default input: build/firmware/kojak-1.02.08.01.afs (the stock 3Com QNX
filesystem). In it, each sound's file name is stored right before its RIFF
data. This finds the four the exhibit uses and writes them, byte for byte as
3Com shipped them (16-bit PCM, 11,025 Hz), to src/audrey-app/exhibit/
(git-ignored: they are 3Com's). AUDREY.COM plays them through the Sound
Blaster 16's 16-bit DMA.

They are not converted to 8-bit: the originals are quiet (MENUOPEN peaks at
-23.5 dBFS), and 8-bit left it only 11 of 256 levels, which sounded grainy.
"""
from pathlib import Path
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "exhibit"
SOUNDS = {
    "wake_up-PCM.wav": "WAKEUP.WAV",             # the startup chuckle
    "menu_open-PCM.wav": "MENUOPEN.WAV",         # chapter buttons
    "scroll_down_left-PCM.wav": "SCROLLDN.WAV",  # knob: next
    "scroll_up_right-PCM.wav": "SCROLLUP.WAV",   # knob: previous
}


def carve(fs, name):
    hits = [m.end() for m in re.finditer(re.escape(name.encode()) + b"\0", fs)]
    if len(hits) != 1:
        sys.exit(f"{name}: found {len(hits)} times in the image, expected once")
    start = fs.find(b"RIFF", hits[0], hits[0] + 256)
    if start < 0 or fs[start + 8:start + 12] != b"WAVE":
        sys.exit(f"{name}: no WAVE data right after its name")
    size = struct.unpack("<I", fs[start + 4:start + 8])[0] + 8
    return fs[start:start + size]


def describe(blob, name):
    fmt = data = None
    p = 12
    while p + 8 <= len(blob):
        cid, clen = blob[p:p + 4], struct.unpack("<I", blob[p + 4:p + 8])[0]
        if cid == b"fmt ":
            fmt = struct.unpack("<HHIIHH", blob[p + 8:p + 24])
        elif cid == b"data":
            data = clen
        p += 8 + clen + (clen & 1)
    if not fmt or data is None:
        sys.exit(f"{name}: missing fmt or data chunk")
    tag, channels, rate, _, _, bits = fmt
    if tag != 1 or bits not in (8, 16) or channels not in (1, 2):
        sys.exit(f"{name}: not 8/16-bit mono/stereo PCM (tag {tag}, {bits} bits, {channels} ch)")
    if data > 0xFFFC:
        sys.exit(f"{name}: {data} bytes of audio; AUDREY.COM plays at most 65,532")
    seconds = data / (rate * channels * bits // 8)
    return f"{bits}-bit {'stereo' if channels == 2 else 'mono'} {rate} Hz, {seconds:.2f} s"


def main():
    src = Path(sys.argv[1]) if len(sys.argv) == 2 else ROOT / "build/firmware/kojak-1.02.08.01.afs"
    if len(sys.argv) > 2 or not src.is_file():
        sys.exit(__doc__)
    fs = src.read_bytes()
    OUT.mkdir(exist_ok=True)
    for name, dos_name in SOUNDS.items():
        blob = carve(fs, name)
        info = describe(blob, name)
        (OUT / dos_name).write_bytes(blob)
        print(f"{dos_name}: {len(blob)} bytes, {info}, from {name}")


if __name__ == "__main__":
    main()
