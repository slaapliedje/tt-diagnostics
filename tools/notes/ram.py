# tools/notes/ram.py - R: ST RAM and TT RAM test
# Falcon equivalent: RAM.S (ramtst), near line-for-line; TT adds TT-RAM.

MODULE_DOC = {"ram": """
R: ST RAM and TT RAM test.  Entered from the menu dispatcher with the
return address on the stack (popped into d5, because the test moves sp).
Falcon equivalent: RAM.S ramtst (same routine names; TT version adds a
TT-RAM pass and has no DSP RAM test or size-message table).

ST RAM, in this order:
 1. Error stack: find a good 256-byte block in $500-$FFF (complement
    test), a6 = top, a4 = bottom+$38 (20 entries of 10 bytes).
 2. Low:  copy $10-$3FF to $1000 (or $1400/$1800/$1C00), test $10 to
    a6-$400 with interrupts masked, restore.
 3. Mid:  save screen $10000-$17FFF at $20000, show it from there,
    sp=$500, test a6..$1FFFF, copy screen back.
 4. High: test $20000..topram ($204) with the '*' blinker on VBL.
 5. 64K boundary: write block number into the last 256 bytes of each
    64K block ($xFF00-$xFFFF) up to topram, read back.
Each tstblk = hilo (checkerboard $AAAA/$5555), addrtst (address and
byte-swapped address), vidtst (32K blocks displayed by the shifter
while an ascending/descending pattern is checked).
TT RAM ($1000000..$208): skipped if $208 = $1000000; first copies 4K of
ROM to $1020000 and verifies; then hilo + addrtst with the 68030
caches and burst fills on (CACR |= $1111).  No vidtst, no 64K test.

Errors (R0-R4, address, W: written, R: read, bad bits):
 R0 no usable error-stack block in $500-$FFF (address = $1000)
 R1 checkerboard mismatch, or low-RAM/TT-RAM copy verify failure
 R2 address / byte-swapped address mismatch
 R3 video-block pattern mismatch, AND (TT bug) 64K-boundary mismatch
 R4 never produced in this ROM (Falcon used it for the 64K test)
"""}

NAMES = {
    0xFA18BA: "ramtst",
    0xFA18E2: "chkes",
    0xFA18E6: "chkslp",
    0xFA190C: "nxtcell",
    0xFA1930: "copylow",
    0xFA1946: "testlow",
    0xFA197A: "testmid",
    0xFA19E0: "ramhi",
    0xFA1A14: "bound",
    0xFA1A34: "bound1",
    0xFA1A4A: "boundok",
    0xFA1A60: "ramdone",
    0xFA1A96: "ramstpf",
    0xFA1B36: "retram",
    0xFA1B3A: "ramexit",
    0xFA1B40: "estkfail",
    0xFA1B5E: "dspramsz",
    0xFA1B8A: "tstblk",
    0xFA1BB4: "tstblk1",
    0xFA1BB8: "hilo",
    0xFA1BD0: "chkbd1",
    0xFA1BD2: "chkbd2",
    0xFA1BDC: "chkbd3",
    0xFA1BF2: "chkbd4",
    0xFA1C0E: "chkbd5",
    0xFA1C16: "addrtst",
    0xFA1C1A: "wrtaddr",
    0xFA1C22: "rdaddr",
    0xFA1C2E: "rdaddr1",
    0xFA1C3A: "wrtadrs",
    0xFA1C46: "rdadrs",
    0xFA1C60: "rdadrs1",
    0xFA1C68: "vidtst",
    0xFA1C80: "skipv",
    0xFA1C82: "tstvid",
    0xFA1CA8: "scanmem",
    0xFA1CCA: "tstdone",
    0xFA1CE2: "wrtblk",
    0xFA1CEA: "wrtbk1",
    0xFA1CFC: "cmpblk",
    0xFA1D08: "cmpbk1",
    0xFA1D24: "cmpbk3",
    0xFA1D32: "cmpbk8",
    0xFA1D38: "cmpbk5",
    0xFA1D4A: "cmpbk6",
    0xFA1D5A: "cmpbk7",
    0xFA1D60: "newdsp",
    0xFA1D6A: "newds1",
    0xFA1D82: "copyver",
    0xFA1D8C: "copyv1",
    0xFA1D9E: "copyer",
    0xFA1DBA: "copyram",
    0xFA1DC0: "copyr1",
    0xFA1DCC: "stacker",
    0xFA1DE4: "stackx",
    0xFA1DE6: "chkstk",
    0xFA1DFE: "chkstkx",
    0xFA1E00: "dsprame",
    0xFA1E14: "dsprm1",
    0xFA1E22: "dsprm2",
    0xFA1E30: "dsprm3",
    0xFA1E3E: "dsprm4",
    0xFA1E44: "dsprm5",
    0xFA1E88: "dspbadb",
    0xFA1E94: "binlp",
    0xFA1EA4: "dbad1",
    0xFA1EB2: "vblkram",
    0xFA1ED4: "blkon",
    0xFA1EEE: "vblkrx",
    # data
    0xFABD56: "rammsg",
    0xFABD64: "err10",
    0xFABD74: "err11",
    0xFABD84: "err12",
    0xFABD94: "err13",
    0xFABDA4: "err14",
    0xFABDB4: "wdatam",
    0xFABDB8: "rdatam",
    0xFABDBC: "badbitm",
    0xFABDC9: "starmsg",
}

BLOCKS = {
    0xFA18BA: """ramtst: R - ST RAM and TT RAM test (menu entry)
in : return address on stack (popped to d5: sp is moved during test)
out: erflg0 ($4A6) bit 0 set on any error; Pass/Fail displayed twice
     (ST RAM line, then TT RAM line if TT RAM present)
Falcon RAM.S ramtst.  Error stack a6 (top) / a4 (bottom) lives in one
256-byte block of $500-$FFF; each entry is 10 bytes (stacker).
Low RAM test runs with SR=$2700 and the MFP ACIA interrupt masked.""",
    0xFA18E2: """Test the error stack: $500-5FF, 600-6FF, ... F00-FFF.  Each word
at a6+$100 down to a6+2 is complemented, written, read back.  The
complement is left in place (not restored).""",
    0xFA1910: """Found a block: a4 = bottom+$38, a6 = top (bottom+$100).
Copy system RAM $10-$3FF ($1F8 words) to $1000 and verify; on failure
try $1400, $1800, $1C00; if all fail skip the low test.""",
    0xFA1946: """testlow: test $10 .. (a6-$400) (= $10-$1FF with the stack at $500).
Exception vectors $10-$1FF are overwritten (bus/address error kept),
so no interrupt or exception other than bus/address error may occur.""",
    0xFA197A: """testmid: screen $10000-$17FFF copied to $20000 and the shifter moved
there (v_bas_h=2), sp=$500 (stack in $400-$4FF), test a6..$1FFFF.
Then sp=$20000 (hard-coded; Falcon restored the saved sp), screen
copied back and v_bas_h=1.  Assumes a 32000-byte ST-mode screen.""",
    0xFA19CE: """Multiple-test mode (consol bit 7 set): quit to ramdone if a key
is waiting (constat).""",
    0xFA19E0: """ramhi: VBL vector -> vblkram (blinking '*'), SR=$2200, test
$20000..topram.  Then the 64K-boundary test.""",
    0xFA1A06: """64K boundary test: for a0 = $FF00, $1FF00, ... while a0 <= topram,
fill $xFF00-$xFFFF with the block number (0,1,2...) then verify.  Finds
address lines that alias 64K blocks.  TT bug: d7=3, so failures are
reported as R3 (Falcon: R4).  sp = $20000 here, so a stacker call on
an error pushes into $1FFFC and can corrupt the $1FF00 block.""",
    0xFA1A60: """ramdone: print pending errors, ST RAM size at row 0 col 35, then
Pass/Fail for ST RAM.""",
    0xFA1A9A: """TT RAM: skipped when $208 (TT RAM top) = $1000000.  Quick check:
copy $800 words of ROM (from tstblk) to $1020000 and verify; on
failure an R1 is printed and the TT RAM test is abandoned without a
Pass/Fail line.""",
    0xFA1ADC: """CACR |= $1111: instruction cache + burst, data cache + burst.  The
TT RAM test (hilo + addrtst only, see tstblk) therefore exercises
68030 burst line fills from TT RAM.  Restored from $4DC afterwards.""",
    0xFA1B40: """estkfail: no good error-stack block: R0 at the failing block
address ($1000), red screen, Fail.""",
    0xFA1B5E: """dspramsz: print RAM size in Mbytes at (d0,d1), cursor restored
in : d0 = column, d1 = row, d2 = size in bytes, a5 = ' Mbytes ...' text
Rev 1.5 prints size>>20 with dspdec, which only handles 0-19 (wrong
for >= 20 MB TT RAM).  Rev 1.6 calls bch2016 $FA82A2: full decimal.""",
    0xFA1B8A: """tstblk: test a block of RAM
in : a0 = start, a1 = end+1, a6/a4 = error stack
out: a0 preserved; errors on the error stack
hilo, then addrtst, then (unless the error stack is full, or a0 =
$1000000 i.e. TT RAM) vidtst with VBL vector -> excep vblank ($FA105A)
and SR=$2600 (vidtst lowers it to $2200 itself).""",
    0xFA1BB8: """hilo: checkerboard test, type 1 (R1)
Pass 1 writes $AAAA,$5555 alternately over a0..a1, verifies; pass 2
writes $5555,$AAAA.  Word accesses only.""",
    0xFA1BD0: """chkbd1: write d0/d2 alternately over a0..a1 (a1-a0 must be a
multiple of 4), then read back and stack mismatches.""",
    0xFA1C16: """addrtst: address test, type 2 (R2)
Write the low word of each word's address (A15-A1), verify; then the
same word byte-swapped (rol.w #8), verify.  Only A1-A15 are encoded,
so aliasing on A16+ is only caught by the 64K test (ST RAM only).""",
    0xFA1C68: """vidtst: video RAM test, type 3 (R3).  Skipped for a0 < $400 or a
block shorter than 32K.  For each 32K block a0..a0+$8000 that fits:
point the shifter at it (newdsp, waits for VBL), write an ascending
word count from the bottom and descending from the top (wrtblk),
compare (cmpblk) while the video DMA is reading the block.  Stops at
the first failing block.  Video base restored from templ ($21E).""",
    0xFA1CE2: """wrtblk: write 0,1,2.. upward from a0 and $FFFF,$FFFE.. downward
from a1 until the pointers meet (32K block).""",
    0xFA1CFC: """cmpblk: verify wrtblk pattern; lower 16K from the bottom, upper 16K
from the top.  On error: stack it, set d7 bit 31, stop.""",
    0xFA1D60: """newdsp: wait for the next VBL (lcount $29E cleared by the VBL
handler, SR=$2200), then set v_bas_m / v_bas_h from d0.
Hangs forever if no VBL (level 4 autovector $70) interrupt arrives.""",
    0xFA1D82: """copyver: copy d0 words a0 -> a1, verify
out: Z=1 ok; Z=0 after printing an R1 error (immediately, red screen)""",
    0xFA1DBA: """copyram: copy d0 words a0 -> a1 (word moves)""",
    0xFA1DCC: """stacker: push an error (d7 type, a0 address, d0 written, d1
read; 10 bytes) unless the stack is full; set erflg0 bit 0, red.""",
    0xFA1DE6: """chkstk: pop and print every stacked error (dsprame).""",
    0xFA1E00: """dsprame: print 'Rn RAM address=aaaaaaaa W:wwww R:rrrr  bad bits: ..'
in : d7 = type 0-4, a0 = address, d0 = written, d1 = read""",
    0xFA1E88: """dspbadb: print the bit numbers (0-15, decimal) set in d7
(= written XOR read), then CR/LF.""",
    0xFA1EB2: """vblkram: VBL handler during the high-RAM test; every 30 VBLs
toggles reverse video and prints '*' at row 0, column 13.""",
}

COMMENTS = {
    0xFA18BA: "return address (sp is moved during the test)",
    0xFA18BC: "d6 = topram (ST RAM top, exclusive)",
    0xFA18C6: "dsptst: title at top of screen",
    0xFA18CA: "clear erflg0",
    0xFA18CE: "clear erflg1",
    0xFA18D2: "IMRB bit 6: mask keyboard/MIDI ACIA interrupt",
    0xFA18D8: "IPL 7: all interrupts off",
    0xFA18DC: "first error-stack block",
    0xFA18E2: "bytes per block",
    0xFA18E6: "read",
    0xFA18EA: "complement",
    0xFA18EE: "write",
    0xFA18F2: "read back",
    0xFA18FA: "bad cell: try next block",
    0xFA1900: "all blocks up to $FFF bad?",
    0xFA1910: "a4 = bottom of block",
    0xFA1912: "a6 = top of error stack",
    0xFA1918: "a4 = bottom + 56 spare bytes",
    0xFA191E: "copy from $10 (bus/address error vectors kept)",
    0xFA1924: "to $1000",
    0xFA192C: "$1F8 words = $10-$3FF",
    0xFA1936: "copy failed: try next 1K",
    0xFA193C: "up to $1C00",
    0xFA1944: "no place to save low RAM: skip low test",
    0xFA1946: "a5 = saved copy",
    0xFA194E: "end = top of error stack - $400",
    0xFA1968: "restore $10-$3FF",
    0xFA1970: "IMRB bit 6: unmask ACIA interrupt",
    0xFA1976: "IPL 4",
    0xFA197A: "save current screen $10000-$17FFF",
    0xFA1980: "to $20000",
    0xFA1986: "16K words",
    0xFA1990: "shifter now displays $02xx00",
    0xFA1996: "stack in $400-$4FF during mid test",
    0xFA199C: "test from top of error stack",
    0xFA199E: "to $1FFFF",
    0xFA19A8: "new stack top $20000 (tested area)",
    0xFA19AE: "copy screen back $20000 -> $10000",
    0xFA19C4: "shifter back to $01xx00",
    0xFA19CA: "print errors",
    0xFA19CE: "consol bit 7: multiple-test mode?",
    0xFA19D6: "constat: key waiting?",
    0xFA19E0: "VBL handler: blink '*'",
    0xFA19E6: "VBL vector $70",
    0xFA19EA: "blkcnt = 30 VBLs",
    0xFA19F0: "blkstat",
    0xFA19F4: "IPL 2: allow VBL",
    0xFA19F8: "test $20000..topram",
    0xFA1A06: "type 3 (Falcon: 4) - TT reports 64K errors as R3",
    0xFA1A0A: "last 256 bytes of first 64K block",
    0xFA1A10: "data = block number",
    0xFA1A14: "write block number",
    0xFA1A16: "until low word wraps to 0",
    0xFA1A1E: "next block number",
    0xFA1A20: "+$FF00: last 256 bytes of next 64K",
    0xFA1A26: "while a0 <= topram",
    0xFA1A34: "read back",
    0xFA1A3E: "data read",
    0xFA1A40: "stacker",
    0xFA1A62: "print errors",
    0xFA1A66: "column 35",
    0xFA1A68: "row 0",
    0xFA1A6A: "1.5 ' Mbytes ST RAM.'; 1.6 bch2016 $FA8312",
    0xFA1A70: "1.5: size = topram",
    0xFA1A74: "1.5: print ST RAM size",
    0xFA1A78: "'Pass'",
    0xFA1A7E: "erflg1 = erflg0",
    0xFA1A84: "any ST RAM error?",
    0xFA1A8A: "red background",
    0xFA1A90: "'Fail at cycle:'",
    0xFA1A96: "dsppf: Pass/Fail for ST RAM",
    0xFA1A9A: "TT RAM start",
    0xFA1AA0: "TT RAM top (exclusive), set by init",
    0xFA1AA6: "no TT RAM: done",
    0xFA1AAA: "source: 4K of ROM code",
    0xFA1AB0: "dest: TT RAM + 128K",
    0xFA1AB6: "$800 words",
    0xFA1ABC: "copy and verify",
    0xFA1AC0: "TT RAM unusable: give up (R1 printed)",
    0xFA1AC4: "VBL handler: blink '*'",
    0xFA1AD8: "IPL 2: allow VBL",
    0xFA1ADC: "save CACR",
    0xFA1AE0: "in $4DC",
    0xFA1AE4: "EI+IBE+ED+DBE: both caches and bursts on",
    0xFA1AEC: "test $1000000..TT RAM top",
    0xFA1AFA: "restore CACR",
    0xFA1B02: "print errors",
    0xFA1B06: "column 35",
    0xFA1B08: "row 1",
    0xFA1B0A: "' Mbytes TT RAM.'",
    0xFA1B10: "size = top - $1000000",
    0xFA1B24: "any error (ST or TT)?",
    0xFA1B2A: "red background",
    0xFA1B36: "dsppf: Pass/Fail",
    0xFA1B3A: "IPL 4",
    0xFA1B40: "a0 = failing block ($1000)",
    0xFA1B4A: "type 0 (R0)",
    0xFA1B50: "red background",
    0xFA1B5E: "save cursor x",
    0xFA1B64: "save cursor y",
    0xFA1B6A: "gotoxy(d0,d1)",
    0xFA1B70: "1.5 size>>20; 1.6 bch2016 $FA82A2 (decimal)",
    0xFA1B74: "dspdec: valid for 0-19 only",
    0xFA1B78: "1.5: dspmsg ' Mbytes ...'",
    0xFA1B84: "gotoxy: restore cursor",
    0xFA1B90: "error stack full?",
    0xFA1B9C: "IPL 6 (vidtst drops to 2)",
    0xFA1BA0: "VBL -> excep vblank: clears lcount",
    0xFA1BA8: "TT RAM: no video test",
    0xFA1BB8: "type 1 (R1)",
    0xFA1BBA: "pattern word 1",
    0xFA1BBE: "pattern word 2",
    0xFA1BC6: "$5555",
    0xFA1BC8: "$AAAA",
    0xFA1BD2: "write even word",
    0xFA1BD4: "write odd word",
    0xFA1BDC: "read even word",
    0xFA1BF2: "read odd word",
    0xFA1BFE: "keep pattern 1 in high word",
    0xFA1C00: "d0 = data written",
    0xFA1C18: "type 2 (R2)",
    0xFA1C1A: "write address low word",
    0xFA1C3C: "byte-swapped address",
    0xFA1C68: "below $400: skip",
    0xFA1C70: "at least 32K left?",
    0xFA1C82: "type 3 (R3)",
    0xFA1C96: "IPL 2: allow VBL",
    0xFA1C9A: "save video base high",
    0xFA1CA0: "and mid",
    0xFA1CA4: "templ",
    0xFA1CAA: "display this 32K block",
    0xFA1CAE: "write pattern",
    0xFA1CB2: "verify",
    0xFA1CB6: "bit 31 set by cmpblk on error",
    0xFA1CC6: "block within the range?",
    0xFA1CCE: "restore video base mid",
    0xFA1CD4: "restore video base high",
    0xFA1CD8: "IPL 4",
    0xFA1D00: "a1 = midpoint",
    0xFA1D5A: "flag error, stop the video test",
    0xFA1D60: "IPL 2: allow VBL",
    0xFA1D64: "lcount = 1",
    0xFA1D6A: "wait until the VBL handler clears it",
    0xFA1D70: "IPL 4",
    0xFA1D76: "video base mid = bits 15-8",
    0xFA1D7C: "video base high = bits 23-16",
    0xFA1D8C: "verify copy",
    0xFA1D98: "Z=1: success",
    0xFA1D9E: "red at once in case we die",
    0xFA1DA4: "data written",
    0xFA1DA6: "data read",
    0xFA1DAA: "type 1 (R1)",
    0xFA1DB4: "Z=0: failure",
    0xFA1DCC: "error stack full?",
    0xFA1DD0: "type",
    0xFA1DD2: "address",
    0xFA1DD4: "data written",
    0xFA1DD6: "data read",
    0xFA1DD8: "erflg0 bit 0",
    0xFA1DDE: "red background",
    0xFA1DE8: "+200: top of error stack",
    0xFA1DEC: "empty?",
    0xFA1E44: "dspmsg error code",
    0xFA1E48: "d7 = written XOR read",
    0xFA1E50: "dspadd: address",
    0xFA1E54: "dspspc",
    0xFA1E64: "dspwrd: data written",
    0xFA1E78: "dspwrd: data read",
    0xFA1EAC: "crlf",
    0xFA1EB2: "every 30 VBLs",
    0xFA1EC4: "escp: reverse video on",
    0xFA1EC8: "toggle blkstat",
    0xFA1ED0: "escq: reverse video off",
    0xFA1EE2: "dsppos '*' at column 13, row 0",
}

VARS = {
    0x04DC: ("cacrsav", "l", "CACR saved by RAM and colour tests"),
}

SHARED_VARS = {
    0x0204: ("topram", "l", "ST RAM top (exclusive), set by init"),
    0x0208: ("tttop", "l", "TT RAM top (exclusive), $1000000 = none"),
    0x0212: ("savx", "w", "saved cursor column"),
    0x0214: ("savy", "w", "saved cursor row"),
    0x021E: ("templ", "l", "temp long (RAM test: saved video base)"),
    0x0299: ("consol", "b", "console/test flags (Falcon DEFS.S)"),
    0x029E: ("lcount", "b", "VBL flag / timer-B line counter"),
    0x02CA: ("v_cur_cx", "w", "cursor column"),
    0x02CC: ("v_cur_cy", "w", "cursor row"),
    0x04A6: ("erflg0", "b", "test error flags 0"),
    0x04A7: ("erflg1", "b", "test error flags 1"),
    0x04F6: ("blkcnt", "w", "blink VBL countdown (ram, vme)"),
    0x04F8: ("blkstat", "w", "blink state (ram, vme)"),
}
