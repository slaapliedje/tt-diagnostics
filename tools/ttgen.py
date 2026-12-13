#!/usr/bin/env python3
"""
ttgen.py - generate the TT diagnostic cartridge source tree.

    ttgen.py PRIMARY.bin [SECONDARY.bin] OUTDIR

PRIMARY is Atari's last release (Rev 1.5).  SECONDARY (Rev 1.6, the 2016
Black Cat Hardware binary patch) is optional: where the two ROMs differ the
generator emits

        .if BCH2016
        <1.6 code/data>
        .else
        <1.5 code/data>
        .endif

so one source tree rebuilds either ROM byte-for-byte.

Layout is modelled on Atari's own build: every module is a separate object
with a .text part (linked from $FA0000) and a .data part (linked from
$FAB000), exactly as the ROM was laid out by aln.  See tools/ttcfg.py for the
module list, names, comments and data typing.
"""
import os, re, sys, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ttdis
from ttdis import BASE, Rom, Fmt, fmt_bytes, h, load_cfg, QUIRK

HERE = os.path.dirname(os.path.abspath(__file__))
FLAG = "BCH2016"


def analyse(path, cfg, limits):
    data = open(path, "rb").read()
    r = Rom(data, cfg)
    r.limits = limits
    ents = [BASE + 4, BASE + 8] + list(cfg.ENTRIES)
    for a, n in cfg.CODEPTR_TABLES:
        for k in range(n):
            v = struct.unpack(">I", data[a - BASE + 4 * k:a - BASE + 4 * k + 4])[0]
            ents.append(v)
            r.add_ref(v, a + 4 * k)
    for lo, hi in limits:
        pass
    ents = [e for e in ents if r.content(e)] if hasattr(r, "content") else ents
    r.trace([e for e in ents if any(lo <= e < hi for lo, hi in limits)])
    # data pointers
    for (a, b), kind in cfg.DATA.items():
        if kind == "ptr":
            for x in range(a, b, 4):
                v = struct.unpack(">I", data[x - BASE:x - BASE + 4])[0]
                if r.inrom(v):
                    r.add_ref(v, x)
    # implicit pointer tables in the data section: aligned longs into the ROM
    for lo, hi in limits:
        if lo < 0xFAB000:
            continue
        for x in range(lo, hi - 3, 2):
            if any(x in rng for rng in ()):
                pass
    return r


def in_limits(r, a):
    return any(lo <= a < hi for lo, hi in r.limits)


class Gen:
    def __init__(self, cfg, roms):
        self.cfg = cfg
        self.roms = roms                     # [primary, secondary?]
        self.labels = {}
        self.kmap = {}
        for (s, e), k in cfg.DATA.items():
            for x in range(s, e):
                self.kmap[x] = k
        self.make_labels()
        for r in roms:
            r.labels = self.labels
        self.fmts = [Fmt(r) for r in roms]
        for f in self.fmts:
            f.equ = cfg.EQU
            f.equ_imm = cfg.EQU_IMM

    # ------------------------------------------------------------ labels
    def make_labels(self):
        cfg = self.cfg
        L = {}
        called = set()
        for r in self.roms:
            for t, frm in r.refs.items():
                if not r.inrom(t) or not in_limits(r, t):
                    continue
                L.setdefault(t, None)
                for f in frm:
                    i = r.insn.get(f)
                    if i is not None and i.mnemonic.split(".")[0] in ("bsr", "jsr"):
                        called.add(t)
        for a in cfg.NAMES:
            L.setdefault(a, None)
        for a in cfg.EXTRA_LABELS:
            L.setdefault(a, None)
        # owners of mid-instruction targets need a label (in any rom)
        for r in self.roms:
            for a in list(L):
                o = r.owner.get(a)
                if o is not None and o != a:
                    L.setdefault(o, None)
        for a in sorted(L):
            nm = cfg.NAMES.get(a)
            if not nm:
                code = any(a in r.insn for r in self.roms)
                if code:
                    nm = (f"S{a:06X}" if a in called else f"L{a:06X}")
                else:
                    nm = f"D{a:06X}"
            L[a] = nm
        self.labels = L

    # ------------------------------------------------------------ diff
    def diff_regions(self):
        if len(self.roms) < 2:
            return []
        p, s = self.roms
        d1, d2 = p.d, s.d
        diffs = [BASE + k for k in range(len(d1)) if d1[k] != d2[k]]
        # content present in only one rom
        for (lo1, hi1), (lo2, hi2) in zip(p.limits, s.limits):
            if hi2 > hi1:
                diffs += list(range(hi1, hi2))
            elif hi1 > hi2:
                diffs += list(range(hi2, hi1))
        diffs = sorted(set(diffs))
        regs = []
        for a in diffs:
            if regs and a <= regs[-1][1] + 3:
                regs[-1][1] = a + 1
            else:
                regs.append([a, a + 1])
        # expand to unit boundaries in both roms
        changed = True
        while changed:
            changed = False
            for rg in regs:
                for r in self.roms:
                    o = r.owner.get(rg[0])
                    if o is not None and o < rg[0]:
                        rg[0] = o; changed = True
                    o = r.owner.get(rg[1] - 1)
                    if o is not None:
                        e = o + r.insn[o].size
                        if e > rg[1]:
                            rg[1] = e; changed = True
                k = self.kmap.get(rg[0])
                if k in ("ptr", "words"):
                    u = 4 if k == "ptr" else 2
                    st = min(x for x, kk in self.cfg.DATA.items() if x[0] <= rg[0] < x[1])[0]
                    n0 = rg[0] - (rg[0] - st) % u
                    if n0 != rg[0]:
                        rg[0] = n0; changed = True
                    n1 = rg[1] + (-(rg[1] - st)) % u
                    if n1 != rg[1]:
                        rg[1] = n1; changed = True
            regs.sort()
            m = []
            for rg in regs:
                if m and rg[0] <= m[-1][1]:
                    m[-1][1] = max(m[-1][1], rg[1]); changed = True
                else:
                    m.append(rg)
            regs = m
        return [tuple(x) for x in regs]

    # ------------------------------------------------------------ emit
    def emit_range(self, ri, s, e, with_blocks=True):
        r, f, cfg = self.roms[ri], self.fmts[ri], self.cfg
        out = []
        # clip to rom content
        segs = []
        for lo, hi in r.limits:
            a, b = max(s, lo), min(e, hi)
            if a < b:
                segs.append((a, b))
        for s2, e2 in segs:
            a = s2
            while a < e2:
                if with_blocks and a in cfg.BLOCKS:
                    out.append("")
                    for ln in cfg.BLOCKS[a].strip("\n").split("\n"):
                        out.append(("; " + ln) if ln.strip() else ";")
                own = r.owner.get(a)
                if a in self.labels and (own is None or own == a):
                    out.append(f"{self.labels[a]}:")
                if a in r.insn:
                    i = r.insn[a]
                    if a + i.size > e2:
                        raise SystemExit(f"insn at {a:06X} crosses boundary {e2:06X}")
                    txt = None if a in cfg.RAW else f.insn(i)
                    com = cfg.COMMENTS.get(a, "")
                    if txt is None:
                        ws = ",".join(f"${int.from_bytes(i.bytes[k:k+2],'big'):04x}"
                                      for k in range(0, i.size, 2))
                        q = f"[hi byte ${i.bytes[2]:02x}] " if a in QUIRK else ""
                        com = (f"{i.mnemonic} {i.op_str}  {q}{com}").strip()
                        txt = f"dc.w\t{ws}"
                    out.append(self.line(txt, a, com))
                    a += i.size
                    continue
                kind = self.kmap.get(a)
                b = a + 1
                while b < e2 and b not in r.insn and b not in self.labels \
                        and b not in cfg.BLOCKS and self.kmap.get(b) == kind \
                        and not any(b == x[0] for x in cfg.DATA):
                    b += 1
                chunk = r.d[a - BASE:b - BASE]
                com = cfg.COMMENTS.get(a, "")
                lines = []
                if kind == "ptr" and len(chunk) % 4 == 0:
                    for x in range(0, len(chunk), 4):
                        v = struct.unpack(">I", chunk[x:x + 4])[0]
                        lb = f.lab(v) if r.inrom(v) else None
                        lines.append(f"dc.l\t{lb or h(v)}")
                elif kind == "words" and len(chunk) % 2 == 0:
                    for x in range(0, len(chunk), 16):
                        ws = [f"${int.from_bytes(chunk[k:k+2],'big'):04x}"
                              for k in range(x, min(x + 16, len(chunk)), 2)]
                        lines.append("dc.w\t" + ",".join(ws))
                elif kind and kind.startswith("hex"):
                    w = int(kind[3:])
                    for x in range(0, len(chunk), w):
                        lines.append("dc.b\t" + ",".join(f"${c:02x}" for c in chunk[x:x + w]))
                elif len(chunk) >= 8 and len(set(chunk)) == 1:
                    lines.append(f"dcb.b\t{len(chunk)},{h(chunk[0])}")
                else:
                    lines = [x.lstrip("\t") for x in fmt_bytes(chunk)]
                # address (and comment) on the first line of each data run
                out.append(self.line(lines[0], a, com))
                out.extend("\t" + x for x in lines[1:])
                a = b
        return out

    def line(self, txt, a, com):
        txt = "\t" + txt
        w = len(txt.expandtabs(8))
        pad = "\t" * max(1, (48 - w + 7) // 8) if w < 48 else " "
        return f"{txt}{pad}; {a:06X}" + (f"  {com}" if com else "")

    def emit(self, s, e, regions, only=False):
        """emit [s,e) honouring diff regions"""
        out = []
        cuts = sorted({s, e} | {x for rg in regions for x in rg if s < x < e})
        for a, b in zip(cuts, cuts[1:]):
            inreg = any(lo <= a < hi for lo, hi in regions)
            if inreg and len(self.roms) > 1:
                sec = self.emit_range(1, a, b)
                pri = self.emit_range(0, a, b, with_blocks=False)
                if only:
                    out += sec
                    continue
                out.append(f"\t.if\t{FLAG}")
                out += sec
                if pri:
                    out.append("\t.else")
                    out += pri
                out.append("\t.endif")
            else:
                out += self.emit_range(0, a, b)
        return out


# ---------------------------------------------------------------- files
HEADER = """\
;----------------------------------------------------------------------------
; {fn} : {desc}
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if {flag}.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------
"""


def write_tree(gen, outdir):
    cfg = gen.cfg
    regions = gen.diff_regions()
    mods = cfg.MODULES
    tstarts = sorted(m[2] for m in mods if m[2] is not None)
    dstarts = sorted(m[3] for m in mods if m[3] is not None)
    tend = max(hi for r in gen.roms for lo, hi in r.limits if lo < 0xFAB000)
    dend = max(hi for r in gen.roms for lo, hi in r.limits if lo >= 0xFAB000)

    def rng(st, starts, end):
        if st is None:
            return None
        nx = [x for x in starts if x > st]
        return (st, nx[0] if nx else end)

    files = {}
    for name, desc, ts, ds, *opt in mods:
        only = bool(opt and opt[0] == "only")
        tr, dr = rng(ts, tstarts, tend), rng(ds, dstarts, dend)
        text = gen.emit(*tr, regions, only) if tr else []
        data = gen.emit(*dr, regions, only) if dr else []
        files[name] = dict(desc=desc, text=text, data=data, only=only, tr=tr, dr=dr)

    # cross-module symbols
    lab_re = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*):")
    tok_re = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
    defs = {}
    for nm, fd in files.items():
        for ln in fd["text"] + fd["data"]:
            m = lab_re.match(ln)
            if m:
                defs[m.group(1)] = nm
    for nm, fd in files.items():
        uses = set()
        for ln in fd["text"] + fd["data"]:
            body = ln.split(";")[0]
            body = re.sub(r"'[^']*'", "", body)
            for t in tok_re.findall(body.split(":", 1)[-1] if lab_re.match(body) else body):
                if t in defs and defs[t] != nm:
                    uses.add(t)
        fd["ext"] = sorted(uses)
        for t in uses:
            files[defs[t]].setdefault("glob", set()).add(t)

    os.makedirs(outdir, exist_ok=True)
    order = []
    for name, desc, *_ in mods:
        fd = files[name]
        fn = f"{name}.s"
        order.append(name)
        L = [HEADER.format(fn=fn, desc=desc, flag=FLAG)]
        if name in cfg.MODULE_DOC:
            L.append("\n".join("; " + x if x.strip() else ";" for x in cfg.MODULE_DOC[name].strip("\n").split("\n")))
            L.append("")
        L.append('\t.include\t"hdr.s"\n')
        if fd["only"]:
            L.append(f"\t.if\t{FLAG}")
        g = sorted(fd.get("glob", ()))
        for k in range(0, len(g), 6):
            L.append("\t.globl\t" + ",".join(g[k:k + 6]))
        for k in range(0, len(fd["ext"]), 6):
            L.append("\t.extern\t" + ",".join(fd["ext"][k:k + 6]))
        if fd["text"]:
            L.append(f"\n\t.text\t\t\t; ${fd['tr'][0]:06X}-${fd['tr'][1]:06X}")
            L.extend(fd["text"])
        if fd["data"]:
            L.append(f"\n\t.data\t\t\t; ${fd['dr'][0]:06X}-${fd['dr'][1]:06X}")
            L.extend(fd["data"])
        if fd["only"]:
            L.append(f"\t.endif\t\t\t; {FLAG}")
        with open(os.path.join(outdir, fn), "w") as fp:
            fp.write("\n".join(L) + "\n")
    with open(os.path.join(outdir, "modules.lst"), "w") as fp:
        fp.write("\n".join(order) + "\n")
    M = [";" + "-" * 76,
         "; ttdiag.s : single-unit build of the whole cartridge",
         ";",
         "; Assemble with -DSINGLE=1 -DBCH2016=0 (Rev 1.5) or -DBCH2016=1 (Rev 1.6)",
         "; to one object, then link text at $FA0000 and data at $FAB000.  Each",
         "; module can also be assembled on its own with -DSINGLE=0.",
         ";" + "-" * 76,
         '\t.include\t"hardware.s"',
         '\t.include\t"var.s"', ""]
    M += [f'\t.include\t"{n}.s"' for n in order]
    M.append("\t.end")
    with open(os.path.join(outdir, "ttdiag.s"), "w") as fp:
        fp.write("\n".join(M) + "\n")
    return files, regions


def merge_notes(cfg):
    """merge tools/notes/*.py into cfg; report conflicts"""
    import glob, importlib.util
    cfg.VARS = dict(getattr(cfg, "VARS", {}))
    problems = []
    for fn in sorted(glob.glob(os.path.join(HERE, "notes", "*.py"))):
        spec = importlib.util.spec_from_file_location("n", fn)
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        tag = os.path.basename(fn)
        for key in ("NAMES", "COMMENTS", "BLOCKS", "VARS", "DATA"):
            src = getattr(m, key, {})
            dst = getattr(cfg, key)
            for k, v in src.items():
                if k in dst and dst[k] != v and key != "COMMENTS":
                    problems.append(f"{tag}: {key}[{k if isinstance(k, str) else hex(k) if isinstance(k, int) else k}] already set")
                    continue
                dst[k] = v
        for k, v in getattr(m, "MODULE_DOC", {}).items():
            cfg.MODULE_DOC[k] = v
        cfg.ENTRIES += list(getattr(m, "ENTRIES", []))
    # equates: exception vectors and variables
    for ln in open(os.path.join(HERE, "var_vectors.s")):
        mm = re.match(r"^([A-Za-z_]\w*)\s+(?:equ|=)\s+\$([0-9a-fA-F]+)", ln)
        if mm:
            cfg.EQU.setdefault(int(mm.group(2), 16), mm.group(1))
    for a, v in cfg.VARS.items():
        cfg.EQU[a] = v[0]
    # unique names
    seen = {}
    for a, n in list(cfg.NAMES.items()) + [(a, v[0]) for a, v in cfg.VARS.items()]:
        if n in seen and seen[n] != a:
            problems.append(f"duplicate name {n}: ${seen[n]:X} and ${a:X}")
        seen[n] = a
    for n in set(cfg.EQU.values()):
        pass
    return problems


def write_vars(cfg, outdir):
    L = [open(os.path.join(HERE, "var_vectors.s")).read().rstrip("\n"), "",
         ";---- diagnostic variables in low RAM " + "-" * 38]
    for a in sorted(cfg.VARS):
        nm, sz, com = (list(cfg.VARS[a]) + ["", ""])[:3]
        tab = "\t" if len(nm) < 8 else " "
        L.append(f"{nm}{tab}equ\t${a:x}\t\t; {sz:2s} {com}".rstrip())
    with open(os.path.join(outdir, "var.s"), "w") as fp:
        fp.write("\n".join(L) + "\n")


def manifest_check(outdir, force):
    """refuse to overwrite generated files that were edited by hand"""
    import hashlib
    mf = os.path.join(outdir, ".generated")
    if force or not os.path.exists(mf):
        return
    edited = []
    for ln in open(mf):
        h, fn = ln.split(None, 1)
        p = os.path.join(outdir, fn.strip())
        if os.path.exists(p) and hashlib.sha1(open(p, "rb").read()).hexdigest() != h:
            edited.append(fn.strip())
    if edited:
        sys.exit("ttgen: these files were edited since they were generated:\n  "
                 + " ".join(edited) + "\nRegenerating would lose the edits; "
                 "use FORCE=1 (make) / --force to overwrite.")


def manifest_write(outdir, names):
    import hashlib
    with open(os.path.join(outdir, ".generated"), "w") as fp:
        for fn in sorted(names):
            p = os.path.join(outdir, fn)
            fp.write(f"{hashlib.sha1(open(p, 'rb').read()).hexdigest()} {fn}\n")


def main():
    args = sys.argv[1:]
    force = "--force" in args
    args = [a for a in args if a != "--force"]
    manifest_check(args[-1], force)
    cfg = load_cfg(os.path.join(HERE, "ttcfg.py"))
    probs = merge_notes(cfg)
    for p_ in probs:
        print("  NOTE CONFLICT:", p_)
    outdir = args[-1]
    roms = []
    for k, p in enumerate(args[:-1]):
        lim = cfg.LIMITS[k]
        roms.append(analyse(p, cfg, lim))
    gen = Gen(cfg, roms)
    files, regions = write_tree(gen, outdir)
    write_vars(cfg, outdir)
    manifest_write(outdir, [f"{m[0]}.s" for m in cfg.MODULES] +
                   ["var.s", "ttdiag.s", "modules.lst"])
    print(f"modules: {len(files)}  diff regions: {len(regions)}")
    for lo, hi in regions:
        print(f"  {FLAG} region ${lo:06X}-${hi:06X}")
    for k, r in enumerate(roms):
        if r.bad:
            for a, w in sorted(set(r.bad)):
                print(f"  rom{k} BAD {a:06X} {w}")
    if ttdis.FALLBACK:
        print("  capstone-text fallbacks:", ", ".join(f"{k}:{len(v)}" for k, v in sorted(ttdis.FALLBACK.items())))
    print(f"  byte-immediate quirk insns: {len(set(QUIRK))}")


if __name__ == "__main__":
    main()
