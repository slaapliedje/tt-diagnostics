# Notes for module "bch2016" (Black Cat Hardware 2016 patch, Rev 1.6 only).
# Text $FA82A2-$FA8372, data $FAED9A-$FAEE0B.  Group F.

MODULE_DOC = {"bch2016": """
Black Cat Hardware's 2016 binary patch (Rev 1.6).  It is not a rebuild:
four call sites were overwritten with "jsr $FA82xx" + NOP padding and
three routines were put in the free space after the vme module.
1. TT-RAM sizing ($FA02C6 -> bchsize): probe up to $40FFFFFF (1 GB) in
   1 MB steps instead of stopping at $01FFFFFF (16 MB), 4 NOPs between
   write and read-back instead of 1.
2. TT-RAM size printing ($FA08EC banner, $FA1B70 R test -> bchttmb):
   full decimal conversion; 1.5 used SFA4858, which prints 0-19 only.
3. ST-RAM size printing in the R test ($FA1A6A -> bchstmb): same
   conversion, at column 35 row 0, without restoring the cursor.
4. "Mbytes" -> "MBytes" ($FAB1D5, $FAB1E7), banner "Rev. 1.6" with
   "Parts (c) 2016, Black Cat Hardware" moved to $FAEDA0, old banner at
   $FAB1F7 zero-filled.  Nothing else differs between the two ROMs.
Decimal digits are built in a scratch buffer at $2EF-$2F4 (unused by
Rev 1.5).  See docs/modules/bch2016.md.
"""}

NAMES = {
    0xFA82A2: "bchttmb",
    0xFA82C2: "bchttdig",
    0xFA82F4: "bchsize",
    0xFA8310: "bchszx",
    0xFA8312: "bchstmb",
    0xFA8334: "bchstdig",
    0xFAEDA0: "bchbanner",
}

BLOCKS = {
    0xFA82A2: """bchttmb: print TT-RAM size as "<n> MBytes TT RAM.<cr><lf>" (Rev 1.6)
in : d1 = TT-RAM size in bytes ($208 - $01000000)
Replaces "swap d1 / lsr.w #4,d1 / bsr SFA4858 / print a5" at $FA08EC
(banner) and $FA1B70 (R test, inside SFA1B5E, which saves and
restores the cursor).  Digits are written right to left below $2F3:
"    ",0 at $2F0-$2F4, so up to 3 digits fit in the buffer; 1024
(the maximum) also writes $2EF.  Always prints DFAB1E6 ("MBytes TT
RAM."), ignoring the caller's a5 (same string in both callers).""",
    0xFA82F4: """bchsize: TT-RAM sizing loop (Rev 1.6), called from $FA02C6
in : a0 = $01000000, d0 = $FA5E, busvec = LFA02DC (init)
out: a0 = first address that failed, or $41000000
Writes d0 at each 1 MB step, 4 NOPs, compares.  Stops at the first
mismatch (rts) or at $41000000 (1 GB of TT-RAM).  A bus error goes to
init's LFA02DC, which reloads sp from a6 and so drops this jsr's return
address.  Rev 1.5 stopped at $02000000 (16 MB) with one NOP.
No aliasing check: TT-RAM space above the fitted RAM must bus-error or
fail the read-back, or the size is overstated.""",
    0xFA8312: """bchstmb: print ST-RAM size "<n> MBytes ST RAM.  " (Rev 1.6)
in : d0 = 35 (column), d1 = 0 (row) set by the caller at $FA1A66
Replaces "lea DFAB1D3,a5 / move.l $204,d2 / bsr SFA1B5E" at $FA1A6A.
Converts $204 (ST-RAM top) >> 20 to decimal at $2F0 down, then moves
the cursor to (35,0) with SFA4E18.  Unlike SFA1B5E it does not save
and restore the cursor ($2CA/$2CC), and the "subi.w #1,$2cc" is dead:
SFA4E18 overwrites $2CC with d1 (0 after the digit loop).""",
    0xFAED9A: """Rev 1.6 data.  Six $FF bytes of Rev 1.5 padding stay in front.""",
    0xFAEDA0: """bchbanner: replaces DFAB1F7 in the menu banner ($FA08B6).""",
}

COMMENTS = {
    0xFA82A2: "d1 = TT-RAM bytes",
    0xFA82A6: "scratch buffer",
    0xFA82AC: "four spaces",
    0xFA82B2: "terminator at $2F4",
    0xFA82B6: "a0 = $2F3: keep one trailing space",
    0xFA82BC: "bytes -> MB (>> 20)",
    0xFA82C2: "d1 = MB / 10, remainder in high word",
    0xFA82C8: "remainder -> ASCII digit",
    0xFA82CC: "store right to left",
    0xFA82D0: "keep quotient",
    0xFA82DA: "a5 = first digit",
    0xFA82E0: "print number",
    0xFA82E6: "\"MBytes TT RAM.\"",
    0xFA82F4: "write $FA5E",
    0xFA82FE: "read back",
    0xFA8300: "no RAM here: done",
    0xFA8302: "next MB",
    0xFA8308: "1 GB of TT-RAM probed?",
    0xFA8316: "scratch buffer",
    0xFA831C: "\"  \",0,0 at $2F0-$2F3",
    0xFA8322: "a0 = $2F1: keep one trailing space",
    0xFA8328: "ST-RAM top",
    0xFA832E: "bytes -> MB (>> 20)",
    0xFA8334: "d1 = MB / 10, remainder in high word",
    0xFA833A: "remainder -> ASCII digit",
    0xFA833E: "store right to left",
    0xFA834C: "a5 = first digit",
    0xFA834E: "dead store: SFA4E18 rewrites $2CC",
    0xFA8354: "cursor to (35,0); not restored",
    0xFA835E: "print number",
    0xFA8364: "\"MBytes ST RAM.  \"",
}
