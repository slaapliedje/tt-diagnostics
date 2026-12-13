#!/usr/bin/env python3
"""blockmap.py ROM - list code blocks (starts after a flow end) with first data refs."""
import sys, os, struct
sys.path.insert(0, os.path.dirname(__file__))
import ttdis
cfg = ttdis.load_cfg(os.path.join(os.path.dirname(__file__), "ttcfg.py"))
data = open(sys.argv[1], "rb").read()
r = ttdis.Rom(data, cfg)
ents = [ttdis.BASE + 4, ttdis.BASE + 8] + list(cfg.ENTRIES)
for a, n in cfg.CODEPTR_TABLES:
    for k in range(n):
        ents.append(struct.unpack(">I", data[a-ttdis.BASE+4*k:a-ttdis.BASE+4*k+4])[0])
r.trace(ents)
lo = int(sys.argv[2], 16) if len(sys.argv) > 2 else ttdis.BASE
hi = int(sys.argv[3], 16) if len(sys.argv) > 3 else cfg.CODE_END
addrs = sorted(r.insn)
blk = None; prev_end = True; refs = []
def show():
    if blk is not None:
        strs = []
        for t in refs:
            if t >= 0xFAB000:
                s = data[t-ttdis.BASE:t-ttdis.BASE+24].split(b"\0")[0]
                s = bytes(c if 32 <= c < 127 else 46 for c in s).decode()
                strs.append(f"{t:06X}'{s[:22]}'")
        called = "C" if blk in r.refs else " "
        print(f"{blk:06X} {called} " + " ".join(strs[:4]))
for a in addrs:
    if not (lo <= a < hi): continue
    i = r.insn[a]
    if prev_end or (a in r.refs and any(f in r.insn and r.insn[f].mnemonic.split('.')[0] in ('bsr','jsr') for f in r.refs[a])):
        show(); blk = a; refs = []
    for t, k in r.targets(i):
        if t >= 0xFAB000: refs.append(t)
    prev_end = i.mnemonic.split(".")[0] in ttdis.FLOW_END
show()
