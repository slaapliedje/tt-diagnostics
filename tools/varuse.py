#!/usr/bin/env python3
"""varuse.py - table of low-RAM absolute-short operands: address, sizes, modules."""
import os, re, sys, struct, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ttdis
from capstone import m68k as M
cfg = ttdis.load_cfg(os.path.join(os.path.dirname(os.path.abspath(__file__)), "ttcfg.py"))
d = open(sys.argv[1], "rb").read()
r = ttdis.Rom(d, cfg)
ents = [0xFA0004, 0xFA0008] + cfg.ENTRIES
for a, n in cfg.CODEPTR_TABLES:
    ents += [struct.unpack(">I", d[a-0xFA0000+4*k:a-0xFA0000+4*k+4])[0] for k in range(n)]
r.trace(ents)
mods = sorted((m[2], m[0]) for m in cfg.MODULES if m[2])
def mod(a):
    nm = None
    for s, n in mods:
        if a >= s: nm = n
    return nm
use = collections.defaultdict(lambda: [collections.Counter(), set(), 0])
for a, i in r.insn.items():
    sz = i.mnemonic.split(".")[1] if "." in i.mnemonic else "?"
    for op in i.operands:
        if op.type == M.M68K_OP_MEM and op.address_mode == M.M68K_AM_ABSOLUTE_DATA_SHORT:
            v = op.imm & 0xffff
            if v < 0x8000 and v >= 0x200:
                u = use[v]; u[0][sz] += 1; u[1].add(mod(a)); u[2] += 1
for v in sorted(use):
    sizes, ms, n = use[v]
    print(f"${v:04x}  {''.join(sorted(sizes)):4s} x{n:<3d} {' '.join(sorted(ms))}")
