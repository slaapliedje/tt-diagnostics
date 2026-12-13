#!/usr/bin/env python3
"""gaps.py ROM - list non-code runs after tracing, and guess what each is."""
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
print(f"code bytes: {sum(i.size for i in r.insn.values())}")
for a, w in sorted(set(r.bad)): print(f"BAD {a:06X} {w}")
a = ttdis.BASE
while a < r.end:
    if a in r.owner: a += 1; continue
    s = a
    while a < r.end and a not in r.owner: a += 1
    chunk = data[s-ttdis.BASE:a-ttdis.BASE]
    if set(chunk) == {0xff}: kind = "FF-fill"
    else:
        pr = sum(32 <= b < 127 or b in (0, 9, 10, 13) for b in chunk) / len(chunk)
        # code-likeness: linear decode, stop at first invalid
        x, n, ends = s, 0, 0
        while x < a:
            i = r.decode(x) if not x & 1 else None
            if not i: break
            n += 1; x += i.size
            if i.mnemonic.split(".")[0] in ("rts", "rte", "bra", "jmp"): ends += 1
        cov = (x - s) / max(1, a - s)
        kind = f"text {pr:.0%}" if pr > .85 else f"code? cov={cov:.0%} ends={ends}"
    refd = "ref" if s in r.refs else ""
    if len(sys.argv) < 3 or (a - s) >= int(sys.argv[2]):
        print(f"{s:06X}-{a:06X} {a-s:6d} {kind} {refd}")

if os.environ.get("XREF"):
    a = ttdis.BASE
    while a < 0xFA8372:
        if a in r.owner: a += 1; continue
        s = a
        while a < r.end and a not in r.owner: a += 1
        if a - s < 6: continue
        print(f"\n### gap {s:06X}-{a:06X}")
        for t in sorted(r.refs):
            if s <= t < a:
                for f in sorted(r.refs[t]):
                    i = r.insn.get(f)
                    print(f"   ref {t:06X} from {f:06X}: {i.mnemonic} {i.op_str}" if i else f"   ref {t:06X} from data {f:06X}")
        # who ends right before
        p = s - 2
        while p > ttdis.BASE and p not in r.insn: p -= 2
        if p in r.insn: print(f"   prev {p:06X}: {r.insn[p].mnemonic} {r.insn[p].op_str}")
        x = s
        for _ in range(4):
            i = r.decode(x)
            if not i: break
            print(f"   {x:06X}: {i.mnemonic} {i.op_str}"); x += i.size
