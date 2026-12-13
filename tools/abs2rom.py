#!/usr/bin/env python3
"""
abs2rom.py IN.abs OUT.bin [--text 0xfa0000] [--data 0xfab000] [--size 0x10000]

Turn an absolute-linked executable into a cartridge image: text at --text,
data at --data, the gap zero-filled and the end padded with $FF (what
Atari's `glue -b fa0000` did).  Understands the formats rln can write:
  $601B  Alcyon/DRI absolute (36-byte header, carries text/data addresses)
  $601A  GEMDOS/DRI program  (28-byte header)
  $0107  BSD a.out OMAGIC    (32-byte header)
"""
import argparse, struct, sys

ap = argparse.ArgumentParser()
ap.add_argument("inp"); ap.add_argument("out")
ap.add_argument("--text", type=lambda x: int(x, 0), default=0xFA0000)
ap.add_argument("--data", type=lambda x: int(x, 0), default=0xFAB000)
ap.add_argument("--size", type=lambda x: int(x, 0), default=0x10000)
a = ap.parse_args()
d = open(a.inp, "rb").read()
m16 = struct.unpack(">H", d[:2])[0]
tbase, dbase = a.text, a.data
if m16 == 0x601B:
    ts, ds, bs, ss, _stk, tbase = struct.unpack(">IIIIII", d[2:26])
    dbase = struct.unpack(">I", d[28:32])[0]
    hdr = 36
elif m16 == 0x601A:
    ts, ds = struct.unpack(">II", d[2:10]); hdr = 28
elif struct.unpack(">I", d[:4])[0] & 0xFFFF == 0x0107:
    ts, ds = struct.unpack(">II", d[4:12]); hdr = 32
else:
    sys.exit(f"{a.inp}: unknown header ${m16:04X}")
text = d[hdr:hdr + ts]
data = d[hdr + ts:hdr + ts + ds]
if tbase != a.text or dbase != a.data:
    sys.exit(f"{a.inp}: linked at text ${tbase:X} data ${dbase:X}, expected ${a.text:X}/${a.data:X}")
if a.text + len(text) > a.data:
    sys.exit(f"text ({len(text)} bytes) runs into data at ${a.data:X}")
img = bytearray(text) + bytes(a.data - a.text - len(text)) + data
if len(img) > a.size:
    sys.exit(f"image {len(img)} bytes > {a.size}")
img += b"\xff" * (a.size - len(img))
open(a.out, "wb").write(img)
print(f"{a.out}: text {len(text)} bytes @ ${a.text:X}, data {len(data)} bytes @ ${a.data:X}")
