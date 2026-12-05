#!/usr/bin/env python3
"""Copy Audrey's interface art (GIFs) out of the stock 3Com firmware.

Usage: python3 -I src/audrey-app/extract_art.py [PATH/TO/kojak-1.02.08.01.afs] [OUTDIR]

Defaults: build/firmware/kojak-1.02.08.01.afs and build/ui-reference/firmware/.

The firmware is a QNX flash filesystem. Each GIF is stored whole, right after
its directory entry (the file name, then a zero byte), so this finds every
GIF signature, reads the GIF block structure to its end, and names the file
from the entry before it. The bytes are copied as they are, nothing is
converted. A name used more than once gets __<offset> added to the copies
after the first. A few GIFs cross a flash-unit boundary and come out broken;
the exhibit uses none of them.

The art is 3Com's: it stays out of git and out of the published repository.
Reading the firmware only as bytes means nothing in it is ever run; use
python3 -I as shown.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]


def gif_end(d, p):
    """End offset of the GIF starting at p, or None if it does not parse."""
    try:
        flags = d[p + 10]
        q = p + 13
        if flags & 0x80:
            q += 3 * (2 << (flags & 7))          # global colour table
        while q - p < 3_000_000:
            b = d[q]
            if b == 0x3B:                         # trailer
                return q + 1
            if b == 0x21:                         # extension
                q += 2
            elif b == 0x2C:                       # image
                f2 = d[q + 9]
                q += 10
                if f2 & 0x80:
                    q += 3 * (2 << (f2 & 7))
                q += 1                            # LZW minimum code size
            else:
                return None
            while d[q]:                           # data sub-blocks
                q += d[q] + 1
            q += 1
    except IndexError:
        pass
    return None


def name_before(d, p):
    names = re.findall(rb"([A-Za-z0-9_\-.]{3,64})\x00", d[max(0, p - 160):p])
    return names[-1].decode() if names else ""


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "build/firmware/kojak-1.02.08.01.afs"
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "build/ui-reference/firmware"
    if not src.is_file():
        sys.exit(f"missing {src}: the stock Audrey firmware image (see README)")
    d = src.read_bytes()
    out.mkdir(parents=True, exist_ok=True)
    seen = {}
    count = 0
    for m in re.finditer(rb"GIF8[79]a", d):
        p = m.start()
        end = gif_end(d, p)
        if end is None:
            continue
        name = name_before(d, p) or f"unnamed_{p:08x}.gif"
        if not name.lower().endswith(".gif"):
            name += ".gif"
        if seen.get(name):
            name = f"{name.rsplit('.', 1)[0]}__{p:08x}.gif"
        seen[name] = True
        (out / name).write_bytes(d[p:end])
        count += 1
    print(f"{count} GIFs written to {out}")


if __name__ == "__main__":
    main()
