#!/usr/bin/env python3
"""drift.py LISTING BASEHEX - report first generated label (S/L/D + address)
whose assembled offset differs from the address in its name."""
import re, sys
base = int(sys.argv[2], 16)
pend = None
for l in open(sys.argv[1]):
    m = re.search(r"\b([SLD]FA([0-9A-F]{4})):", l)
    if m:
        pend = m
        continue
    a = re.match(r"^\s*00:([0-9A-F]+)\s", l)
    if a and pend:
        off = int(a.group(1), 16)
        exp = 0xFA0000 + int(pend.group(2), 16) - base
        if off != exp:
            print(f"first drift at {pend.group(1)}: offset {off:#x}, expected {exp:#x}")
            sys.exit(1)
        pend = None
print("no drift")
