#!/usr/bin/env python3
"""pad.py IN OUT [SIZE] - pad a raw image with $FF to SIZE bytes (default 64K)."""
import sys
d = open(sys.argv[1], "rb").read()
n = int(sys.argv[3], 0) if len(sys.argv) > 3 else 0x10000
if len(d) > n:
    sys.exit(f"{sys.argv[1]}: {len(d)} bytes, larger than {n}")
open(sys.argv[2], "wb").write(d + b"\xff" * (n - len(d)))
