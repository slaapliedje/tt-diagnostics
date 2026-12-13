#!/usr/bin/env python3
"""
ttdis.py - recursive-descent disassembler for the Atari TT030 diagnostic
cartridge ROM (64 KB at $FA0000), emitting MADMAC/rmac-syntax source that
reassembles byte-for-byte.

Usage:
    ttdis.py ROM.bin OUT.s [--cfg tools/ttcfg.py] [--report]

Knowledge about the ROM (extra entry points, data regions, names, comments)
lives in the config module, so the generator can be re-run at any time.
"""
import argparse, importlib.util, re, sys, struct
import capstone
from capstone import m68k as M

BASE = 0xFA0000
FALLBACK = {}
QUIRK = []

# ---------------------------------------------------------------- config
def load_cfg(path):
    spec = importlib.util.spec_from_file_location("ttcfg", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    for k, v in dict(ENTRIES=[], DATA={}, NAMES={}, COMMENTS={}, BLOCKS={},
                     RAW={}, MODULES=[], NOTCODE=[], CODEPTR_TABLES=[],
                     WORDTABLES=[]).items():
        if not hasattr(mod, k):
            setattr(mod, k, v)
    return mod

# ---------------------------------------------------------------- decode
md = capstone.Cs(capstone.CS_ARCH_M68K,
                 capstone.CS_MODE_BIG_ENDIAN | capstone.CS_MODE_M68K_030)
md.detail = True

FLOW_END = {"rts", "rte", "rtr", "jmp", "bra", "illegal", "stop"}


class Rom:
    def __init__(self, data, cfg):
        self.d = data
        self.size = len(data)
        self.end = BASE + self.size
        self.cfg = cfg
        self.insn = {}       # addr -> capstone insn
        self.owner = {}      # byte addr -> insn start addr
        self.labels = {}     # addr -> name
        self.refs = {}       # addr -> set(from)
        self.bad = []        # (addr, reason)
        self.dataset = set()
        for (a, b), _ in cfg.DATA.items():
            for x in range(a, b):
                self.dataset.add(x)
        for a in cfg.NOTCODE:
            self.dataset.add(a)

    def inrom(self, a):
        return BASE <= a < self.end

    def decode(self, a):
        off = a - BASE
        try:
            i = next(md.disasm(self.d[off:off + 22], a, count=1))
        except StopIteration:
            return None
        return i

    def add_ref(self, tgt, frm):
        self.refs.setdefault(tgt, set()).add(frm)

    def trace(self, entries):
        work = list(entries)
        while work:
            a = work.pop()
            while True:
                if not self.inrom(a) or a & 1:
                    self.bad.append((a, "entry outside rom/odd"))
                    break
                if a in self.insn:
                    break
                if a in self.dataset:
                    self.bad.append((a, "flow runs into data"))
                    break
                if a in self.owner:
                    self.bad.append((a, f"flow into middle of insn @{self.owner[a]:06X}"))
                    break
                i = self.decode(a)
                if i is None:
                    self.bad.append((a, "undecodable"))
                    break
                self.insn[a] = i
                for x in range(a, a + i.size):
                    self.owner[x] = a
                mn = i.mnemonic.split(".")[0]
                tgts = self.targets(i)
                for t, kind in tgts:
                    self.add_ref(t, a)
                    if kind == "code":
                        work.append(t)
                    elif getattr(self.cfg, "REFS_AS_CODE", False) and \
                            BASE <= t < self.cfg.CODE_END and not t & 1 and \
                            t not in self.dataset and t not in self.insn:
                        work.append(t)
                if mn in FLOW_END:
                    break
                a += i.size

    def targets(self, i):
        """return [(addr, 'code'|'ref')] for an instruction"""
        out = []
        mn = i.mnemonic.split(".")[0]
        ops = i.operands
        for op in ops:
            if op.type == M.M68K_OP_BR_DISP:
                t = i.address + 2 + op.br_disp.disp
                out.append((t, "code"))
            elif op.type == M.M68K_OP_IMM:
                v = op.imm & 0xFFFFFFFF
                if self.inrom(v):
                    out.append((v, "ref"))
            elif op.type == M.M68K_OP_MEM:
                am = op.address_mode
                if am == M.M68K_AM_ABSOLUTE_DATA_LONG:
                    v = op.imm & 0xFFFFFFFF
                    if self.inrom(v):
                        k = "code" if mn in ("jmp", "jsr") else "ref"
                        out.append((v, k))
                elif am in (M.M68K_AM_PCI_DISP, M.M68K_AM_PCI_INDEX_8_BIT_DISP):
                    t = i.address + 2 + op.mem.disp
                    k = "code" if (mn in ("jmp", "jsr") and am == M.M68K_AM_PCI_DISP) else "ref"
                    out.append((t, k))
        return out


# ---------------------------------------------------------------- format
HEXRE = re.compile(r"\$([0-9a-f]+)")


def h(v, w=0):
    return f"${v:0{w}x}" if v > 9 else f"{v}"


class Fmt:
    def __init__(self, rom):
        self.r = rom
        self.equ = {}       # absolute address value -> symbol
        self.equ_imm = {}   # immediate value -> symbol (hardware bases only)

    def sym(self, v, table):
        """symbol (or symbol+off) for an address value"""
        if v in table:
            return table[v]
        return None

    def lab(self, a):
        """label expression for an address (may be label+off)"""
        r = self.r
        if a in r.labels:
            return r.labels[a]
        if a in r.owner and r.owner[a] != a and r.owner[a] in r.labels:
            o = r.owner[a]
            return f"{r.labels[o]}+{a - o}"
        return None

    def ea(self, i, op, opidx):
        t = op.type
        if t == M.M68K_OP_REG:
            if op.address_mode == M.M68K_AM_REGI_ADDR_PRE_DEC:
                return f"-({self.reg(op.reg)})"
            if op.address_mode == M.M68K_AM_REGI_ADDR_POST_INC:
                return f"({self.reg(op.reg)})+"
            return self.reg(op.reg)
        if t == M.M68K_OP_IMM:
            v = op.imm & 0xFFFFFFFF
            if self.r.inrom(v) and self.lab(v):
                return "#" + self.lab(v)
            if i.operands[-1] is not op or len(i.operands) == 1:
                n = self.sym(v, self.equ_imm)
                if n:
                    return "#" + n
            return "#" + h(v)
        if t == M.M68K_OP_BR_DISP:
            tg = i.address + 2 + op.br_disp.disp
            return self.lab(tg) or h(tg)
        if t == M.M68K_OP_MEM:
            am = op.address_mode
            m = op.mem
            if am == M.M68K_AM_ABSOLUTE_DATA_SHORT:
                v = op.imm & 0xFFFF
                v = v | 0xFFFF0000 if v & 0x8000 else v
                n = self.sym(v, self.equ)
                return f"{n or h(v)}.w"
            if am == M.M68K_AM_ABSOLUTE_DATA_LONG:
                v = op.imm & 0xFFFFFFFF
                if self.r.inrom(v) and self.lab(v):
                    return self.lab(v) + ".l"
                n = self.sym(v, self.equ)
                return f"{n or h(v)}.l"
            br = m.base_reg if m.base_reg else op.reg
            if am == M.M68K_AM_REGI_ADDR:
                return f"({self.reg(br)})"
            if am == M.M68K_AM_REGI_ADDR_POST_INC:
                return f"({self.reg(br)})+"
            if am == M.M68K_AM_REGI_ADDR_PRE_DEC:
                return f"-({self.reg(br)})"
            if am == M.M68K_AM_REGI_ADDR_DISP:
                return f"{self.sdisp(m.disp)}({self.reg(m.base_reg)})"
            if am == M.M68K_AM_AREGI_INDEX_8_BIT_DISP:
                return f"{self.sdisp(m.disp)}({self.reg(m.base_reg)},{self.idx(m)})"
            if am == M.M68K_AM_PCI_DISP:
                tg = i.address + 2 + m.disp
                l = self.lab(tg)
                return f"{l or h(tg)}(pc)"
            if am == M.M68K_AM_PCI_INDEX_8_BIT_DISP:
                tg = i.address + 2 + m.disp
                l = self.lab(tg)
                return f"{l or h(tg)}(pc,{self.idx(m)})"
        raise ValueError(f"unhandled ea am={op.address_mode}")

    def sdisp(self, d):
        if d < 0:
            return f"-{h(-d)}"
        return h(d)

    def idx(self, m):
        s = "w" if m.index_size == 0 else "l"
        sc = f"*{m.scale}" if m.scale and m.scale > 1 else ""
        return f"{self.reg(m.index_reg)}.{s}{sc}"

    def reg(self, r):
        n = md.reg_name(r)
        return "sp" if n == "a7" else n

    def insn(self, i):
        """Return MADMAC text, or None to force dc.w."""
        mn = i.mnemonic
        base = mn.split(".")[0]
        # branches: capstone gives bxx.b / bxx.w / bxx.l
        if i.operands and i.operands[-1].type == M.M68K_OP_BR_DISP:
            sz = mn.split(".")[1] if "." in mn else ""
            if base.startswith("db"):
                regs = self.reg(i.operands[0].reg)
                return f"{base}\t{regs},{self.ea(i, i.operands[-1], 1)}"
            suf = {"b": ".s", "w": ".w", "l": ".l"}.get(sz, "")
            return f"{base}{suf}\t{self.ea(i, i.operands[-1], 0)}"
        if base in ("movem", "fmovem", "movec", "moves", "pmove", "pflush",
                    "ptest", "pload", "fmove", "cas", "cas2", "chk2", "cmp2",
                    "bfextu", "bfexts", "bfins", "bfset", "bfclr", "bftst",
                    "bfchg", "bfffo", "divul", "divsl", "mulu", "muls", "divu",
                    "divs", "link", "unlk", "move16") or base.startswith("f"):
            # use capstone text with light fix-ups; the round-trip catches errors
            return self.fixup(i)
        if base in ("btst", "bchg", "bclr", "bset"):
            mn = base
        # MADMAC quirk: byte immediates whose unused high byte is non-zero
        if i.operands and i.operands[0].type == M.M68K_OP_IMM and \
                (mn.endswith(".b") or base in ("btst", "bchg", "bclr", "bset")) \
                and base not in ("moveq", "addq", "subq") and i.size >= 4 and i.bytes[2] != 0:
            QUIRK.append(i.address)
            return None
        if base == "moveq":
            v = i.operands[0].imm & 0xFF
            v = v - 256 if v & 0x80 else v
            return f"moveq\t#{v},{self.reg(i.operands[1].reg)}"
        try:
            parts = [self.ea(i, op, n) for n, op in enumerate(i.operands)]
        except ValueError:
            return self.fixup(i)
        return f"{mn}\t{','.join(parts)}" if parts else mn

    def fixup(self, i):
        s = i.op_str.replace(" ", "").replace("a7", "sp")
        s = re.sub(r"\$([89a-f][0-9a-f]{3})\.w", lambda m: "$ffff" + m.group(1) + ".w", s)
        FALLBACK.setdefault(i.mnemonic.split(".")[0], []).append(i.address)
        return f"{i.mnemonic}\t{s}" if s else i.mnemonic


# ---------------------------------------------------------------- data
def is_text(b):
    return 32 <= b < 127 and b not in (34, 39, 92, 59)


def fmt_bytes(bs):
    """dc.b line(s) with strings where readable."""
    out, cur, txt = [], [], []

    def flush_txt():
        if txt:
            cur.append("'" + "".join(txt) + "'")
            txt.clear()
    for b in bs:
        if is_text(b):
            txt.append(chr(b))
        else:
            flush_txt()
            cur.append(h(b))
        if len(cur) >= 12:
            flush_txt()
            out.append(cur[:])
            cur.clear()
    flush_txt()
    if cur:
        out.append(cur)
    return ["\tdc.b\t" + ",".join(c) for c in out]


# ---------------------------------------------------------------- emit
def build(rom_path, out_path, cfg_path, report, raw_list):
    cfg = load_cfg(cfg_path)
    data = open(rom_path, "rb").read()
    r = Rom(data, cfg)
    entries = [BASE + 4, BASE + 8] + list(cfg.ENTRIES)
    # code pointer tables (dc.l lists of handlers)
    for a, n in cfg.CODEPTR_TABLES:
        for k in range(n):
            v = struct.unpack(">I", data[a - BASE + 4 * k:a - BASE + 4 * k + 4])[0]
            entries.append(v)
            r.add_ref(v, a + 4 * k)
    r.trace(entries)

    # second pass: rom-pointing refs that land on non-code
    for t in list(r.refs):
        if r.inrom(t):
            r.labels.setdefault(t, None)
    # pointers inside data regions
    for (a, b), kind in cfg.DATA.items():
        if kind in ("ptr", "ptrs"):
            for x in range(a, b, 4):
                v = struct.unpack(">I", data[x - BASE:x - BASE + 4])[0]
                if r.inrom(v):
                    r.labels.setdefault(v, None)
                    r.add_ref(v, x)
        if kind == "wordtable":
            pass
    for a in cfg.NAMES:
        r.labels.setdefault(a, None)
    # resolve label names
    for a in sorted(r.labels):
        nm = cfg.NAMES.get(a)
        if not nm:
            if a in r.insn:
                nm = f"L{a:06X}" if a not in r.refs or any(f in r.insn and r.insn[f].mnemonic.startswith(("bsr", "jsr")) for f in r.refs.get(a, ())) is False else f"S{a:06X}"
                if any(f in r.insn and r.insn[f].mnemonic.split(".")[0] in ("bsr", "jsr") for f in r.refs.get(a, ())):
                    nm = f"S{a:06X}"
                else:
                    nm = f"L{a:06X}"
            else:
                nm = f"D{a:06X}"
        r.labels[a] = nm
    # labels inside instructions: drop to label+off form
    for a in list(r.labels):
        if a in r.owner and r.owner[a] != a:
            o = r.owner[a]
            if o not in r.labels:
                r.labels[o] = f"L{o:06X}"
            del r.labels[a]

    f = Fmt(r)
    lines = []
    covered = 0
    a = BASE
    modstarts = {s: (n, d) for s, n, d in cfg.MODULES}
    files = []   # (name, lines)
    cur = ("ttdiag_top", "top", [])
    files.append(cur)

    def emit(s):
        cur[2].append(s)

    stats = dict(code=0, data=0, rawcode=0)
    datamap = {}
    kmap = {}
    for (s, e), k in cfg.DATA.items():
        datamap[s] = (e, k)
        for x in range(s, e):
            kmap[x] = k
    kindat = kmap.get
    while a < r.end:
        if a in modstarts:
            nm, desc = modstarts[a]
            cur = (nm, desc, [])
            files.append(cur)
        if a in cfg.BLOCKS:
            emit("")
            for ln in cfg.BLOCKS[a].strip("\n").split("\n"):
                emit("; " + ln if ln else ";")
        if a in r.labels and (a in r.insn or a not in r.owner):
            emit(f"{r.labels[a]}:")
        if a in r.insn:
            i = r.insn[a]
            txt = None if (a in raw_list or a in cfg.RAW) else f.insn(i)
            com = cfg.COMMENTS.get(a, "")
            if txt is None and a in QUIRK:
                com = ("[hi byte $%02x] " % i.bytes[2]) + com
            if txt is None:
                ws = ",".join(f"${int.from_bytes(i.bytes[k:k+2],'big'):04x}" for k in range(0, i.size, 2))
                txt = f"dc.w\t{ws}"
                com = (f"{i.mnemonic} {i.op_str}" + ("  " + com if com else "")).strip()
                stats["rawcode"] += 1
            emit(f"\t{txt}" + (f"\t\t; {com}" if com else ""))
            a += i.size
            stats["code"] += i.size
            continue
        # data run: until next insn / label / module / data-region boundary
        kind = kindat(a)
        e = a + 1
        while e < r.end and e not in r.insn and e not in r.labels \
                and e not in modstarts and e not in cfg.BLOCKS \
                and kindat(e) == kind and e not in datamap:
            e += 1
        if kind in ("ptr", "words"):
            # keep element alignment
            unit = 4 if kind == "ptr" else 2
            if (e - a) % unit:
                kind = None
        chunk = data[a - BASE:e - BASE]
        if kind in ("ptr", "ptrs") or (kind is None and False):
            for x in range(0, len(chunk), 4):
                v = struct.unpack(">I", chunk[x:x + 4])[0]
                lb = f.lab(v) if r.inrom(v) else None
                emit(f"\tdc.l\t{lb or h(v)}")
                # labels inside the table
                if a + x + 4 < e and (a + x + 4) in r.labels:
                    emit(f"{r.labels[a + x + 4]}:")
        elif kind == "words":
            for x in range(0, len(chunk), 16):
                ws = [f"${int.from_bytes(chunk[k:k+2],'big'):04x}" for k in range(x, min(x + 16, len(chunk)), 2)]
                emit("\tdc.w\t" + ",".join(ws))
        elif kind == "fill" and len(set(chunk)) == 1:
            emit(f"\tdcb.b\t{len(chunk)},{h(chunk[0])}")
        else:
            # trailing $ff fill at end of rom
            if len(chunk) > 32 and set(chunk) == {0xFF}:
                emit(f"\tdcb.b\t{len(chunk)},$ff")
            else:
                for ln in fmt_bytes(chunk):
                    emit(ln)
        stats["data"] += len(chunk)
        a = e

    # write: one master file + included module files
    import os
    outdir = os.path.dirname(os.path.abspath(out_path))
    master = []
    master.append("; " + os.path.basename(out_path) + " - generated by tools/ttdis.py")
    master.append("\t.include\t\"hdr.s\"")
    for nm, desc, ls in files:
        if not ls:
            continue
        if nm == "ttdiag_top" and len(files) == 1:
            master.extend(ls)
            continue
        fn = f"{nm}.s"
        with open(os.path.join(outdir, fn), "w") as fp:
            fp.write(f"; {fn} - {desc}\n")
            fp.write("\n".join(ls) + "\n")
        master.append(f"\t.include\t\"{fn}\"")
    master.append("\t.end")
    with open(out_path, "w") as fp:
        fp.write("\n".join(master) + "\n")
    if report:
        for k, v in sorted(FALLBACK.items()):
            print(f"  fallback {k}: {len(v)} e.g. {v[0]:06X}")
        print(f"  byte-imm quirks: {len(QUIRK)}")
        print(f"code bytes {stats['code']}  data bytes {stats['data']}  raw insns {stats['rawcode']}  labels {len(r.labels)}")
        for a, why in sorted(set(r.bad)):
            print(f"  BAD {a:06X} {why}")
    return r


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("rom")
    ap.add_argument("out")
    ap.add_argument("--cfg", default=__file__.replace("ttdis.py", "ttcfg.py"))
    ap.add_argument("--report", action="store_true")
    ap.add_argument("--raw", default="", help="file with addresses to force as dc.w")
    a = ap.parse_args()
    raw = set()
    if a.raw:
        try:
            raw = {int(x, 16) for x in open(a.raw).read().split()}
        except FileNotFoundError:
            pass
    build(a.rom, a.out, a.cfg, a.report, raw)
