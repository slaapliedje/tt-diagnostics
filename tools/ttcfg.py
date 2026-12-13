# ttcfg.py - knowledge base for ttdis.py (TT030 Field Service Diagnostic cart)
# Addresses are absolute ($FA0000-based).
# Everything below CODE_END is code except the DATA regions; an address
# loaded by lea/move.l #/movea.l # into that area is traced as code.
CODE_END = 0xFA8372    # end of text in Rev 1.6 (Rev 1.5: $FA82A2)
REFS_AS_CODE = True

ENTRIES = [0xFA0012 + 4*k for k in range(14)] + [
    # no direct reference found (dead code or reached by computed jump)
    0xFA0172, 0xFA050E, 0xFA0554, 0xFA1136, 0xFA155E, 0xFA238C, 0xFA2EF6,
    0xFA2F74, 0xFA42EC, 0xFA46B8, 0xFA46F0, 0xFA47CE, 0xFA47F2, 0xFA481C,
    0xFA4CCC, 0xFA4E08, 0xFA4E10, 0xFA6F56, 0xFA7164, 0xFA7A60, 0xFA7BE8,
]
DATA = {
    (0xFA0000, 0xFA0004): "words",
    (0xFA07F2, 0xFA0810): "words",   # table copied to $466.. at init
    (0xFA13DE, 0xFA145E): "bytes",   # keyboard scancode -> ASCII, unshifted
    (0xFA145E, 0xFA14DE): "bytes",   # keyboard scancode -> ASCII, shifted
    (0xFA14DE, 0xFA155E): "bytes",   # keyboard scancode -> ASCII, caps lock
    (0xFA2726, 0xFA294E): "words",   # palette / colour tables
    (0xFA118C, 0xFA120C): "words",   # palette ramp used by colour-bar interrupt
    (0xFA4954, 0xFA4966): "words",
    (0xFA49AE, 0xFA49C6): "words",
    (0xFA49C6, 0xFA49D2): "ptr",
    (0xFA59B4, 0xFA59D0): "ptr",     # submenu dispatch table
    (0xFAB156, 0xFAB19E): "ptr",
    (0xFAB8F0, 0xFAB978): "ptr",
    (0xFADB40, 0xFADBC0): "ptr",
    (0xFADF7E, 0xFADF9E): "ptr",
    (0xFABFCC, 0xFAC00C): "ptr",     # country-code name table
    (0xFAC29A, 0xFAC466): "ptr",     # keyboard test: key-cap legend tables
    (0xFAC706, 0xFAC73A): "ptr",     # RS232 error message table
    (0xFAC742, 0xFAC75E): "ptr",     # RS232 baud-rate name table
    (0xFACC66, 0xFACC72): "ptr",     # PSG channel name table
    (0xFAD0F8, 0xFAD104): "ptr",     # RTC error message table
}
NAMES = {
    0xFA13DE: "keytbl_norm",
    0xFA145E: "keytbl_shift",
    0xFA14DE: "keytbl_caps",
    0xFA0000: "cartmagic",
    0xFA0004: "diagentry",
    0xFA0008: "tosentry",
    0xFA004A: "start",
}
COMMENTS = {}
BLOCKS = {}
MODULES = []
CODEPTR_TABLES = [
    (0xFA59B4, 7),    # submenu dispatch table
    (0xFAB156, 18),   # menu test dispatch table (parallel to letter string at $FAB130)
    (0xFAB8F0, 34),   # exception vector images copied to $8.. and $60..
    (0xFADB40, 8),    # SCC test step table
    (0xFADF7E, 8),    # VME: Xycom SCC card interrupt handlers (vectors $C0-$CE)
]


# ---------------------------------------------------------------- layout
# Content ranges per ROM (text, data).  The linker zero-fills text up to
# $FAB000 and the cartridge is padded with $FF after the data.
LIMITS = [
    [(0xFA0000, 0xFA82A2), (0xFAB000, 0xFAED9A)],   # Rev 1.5 (Atari)
    [(0xFA0000, 0xFA8372), (0xFAB000, 0xFAEE0B)],   # Rev 1.6 (Black Cat 2016)
]

# (name, description, text start, data start[, "only"])
# Modules are linked in this order; text and data of each follow the same
# order, which is how the original aln link laid the ROM out.  Names follow
# the Falcon (Sparrow) diagnostic source wherever it has the same module.
MODULES = [
    ("init",    "power-up: low RAM test, vectors, RAM sizing, VME RAM, FPU, bus error", 0xFA0000, 0xFAB000),
    ("menu",    "main menu, banner, test dispatch, auto modes Q and Z",           0xFA0828, 0xFAB130),
    ("excep",   "exception handlers and interrupt service routines",             0xFA0F8A, 0xFAB8F0),
    ("wr",      "E: examine/modify memory utility",                              0xFA1622, 0xFABA1E),
    ("ram",     "R: ST RAM and TT RAM test",                                     0xFA18BA, 0xFABD56),
    ("rom",     "O: OS ROM checksum/CRC, version and country",                   0xFA1EF0, 0xFABDCC),
    ("color",   "C: colour display test",                                        0xFA22EC, 0xFAC189),
    ("keybd",   "K: keyboard test",                                              0xFA294E, 0xFAC1A6),
    ("midi",    "M: MIDI loopback test",                                         0xFA2DA4, 0xFAC668),
    ("serial",  "S: MFP RS232 loopback test",                                    0xFA2F9A, 0xFAC6FE),
    ("audio",   "A: PSG and DMA sound test",                                     0xFA327E, 0xFAC99E),
    ("timer",   "T: MFP timer, sync, display enable, video counter, bus timing", 0xFA3826, 0xFACD34),
    ("dma",     "D: ACSI/floppy DMA port test",                                  0xFA3D5C, 0xFACEA2),
    ("joy",     "P: printer and joystick port test",                             0xFA3F9A, 0xFACF54),
    ("hires",   "H: high-resolution monitor test",                               0xFA4200, 0xFAD033),
    ("rtc",     "L: real-time clock test",                                       0xFA4314, 0xFAD0C6),
    ("console", "screen and RS232 console output, number printing",              0xFA46AA, None),
    ("scsi",    "I: SCSI bus test (NCR 5380 + SCSI DMA)",                        0xFA4E9C, 0xFAD14A),
    ("hflop",   "F: floppy disk tests",                                          0xFA592A, 0xFAD4E6),
    ("scc",     "J: SCC (Z85C30) serial/LAN test",                               0xFA72D6, 0xFADB40),
    ("vme",     "V: VME bus tests",                                              0xFA7DAC, 0xFADF7E),
    ("fonts",   "system fonts 8x8 and 8x16",                                     None,     0xFAE19A),
    ("bch2016", "Black Cat Hardware 2016 patch: TT RAM sizing beyond 16 MB",     0xFA82A2, 0xFAED9A, "only"),
]
MODULE_DOC = {}
EXTRA_LABELS = []


# ---------------------------------------------------------------- equates
def _read_equ(path):
    import os, re
    out = []
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", path)
    for ln in open(p):
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s+(?:equ|=)\s+\$([0-9a-fA-F]+)", ln)
        if m:
            out.append((m.group(1), int(m.group(2), 16)))
    return out


EQU = {}       # absolute operand value -> name (last definition wins)
EQU_IMM = {}   # immediate value -> name (first definition wins; I/O bases only)
for _n, _v in _read_equ("hardware.s"):
    if _v >= 0xFE000000 or 0xFF0000 <= _v < 0x1000000:
        EQU[_v] = _n
        EQU_IMM.setdefault(_v, _n)
VARS = {}      # low-RAM variables: addr -> (name, size, comment); see tools/notes
