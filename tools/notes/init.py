# tools/notes/init.py - power-up initialisation (group A, "core")
# Falcon equivalent: INIT.S (+ INIT2.S), "SWIPED FROM INIT.TT".

MODULE_DOC = {"init": """
Power-up sequence, entered from TOS at $FA0004 when the cartridge magic
$FA52235F is found at $FA0000.  TT TOS (STARTUP.S) checks the cartridge
right after its own RESET instruction and BEFORE it clears CACR/VBR/TC,
so the CPU state is the hardware-reset state (caches, MMU, TT0/TT1 off).

Order of events:
  1. SR=$2700, ACSI/FDC DMA reset ($FF8606 := $190,$90), RESET, VBR=0,
     word $0001 to $FFFF8000 (mconfig).
  2. Low RAM test without RAM: data lines at $8 (all 0/1, walking 1,
     walking 0), disturbance $8-$7FF vs $800-$3FFFF, address-in-data and
     complement $8-$7FF.  Failures I1/I2/I3 go to "fatal": message and
     bit patterns out of the MFP USART at 9600 bps, red screen, retest.
  3. Clear $8-$FFF, long write to $8FFFFC (bus error tolerated), word
     $0002 to $FFFF8000.
  4. Copy vector images from $FAB8F0: $8-$2C, $60-$7C, $100-$13C.
  5. Find 1 KB of good RAM for the stack ($1FC00-$20000, down to $1F000)
     with the R test's tstblk; failure = fatal4 (normal RAM error report).
  6. Init MFP, enable mono-detect interrupt (vector $13C restarts the
     diagnostic), init video and RS232, print "Hello World".
  7. ST RAM sizing: long write/read at the last long of each MB, $0FFFFC
     .. $9FFFFC.  Bus error at $2FFFFC or $4FFFFC = 2 or 4 MB, no bus
     error up to $9FFFFC = 10 MB.  Mismatch = I5, other bus error = I8.
  8. Write $FFD000E0 (TT-RAM refresh rate; expected to bus-error).
  9. TT RAM sizing at $01000000 in 1 MB steps (word write/read), up to
     $02000000 (Rev 1.5) or $41000000 (Rev 1.6, routine in bch2016).
 10. "Looking for VME RAM": one word write to $FE7F0000 (VME A24 $7F0000).
 11. "Looking for FPU": FNOP with line-F vector redirected.  No FPU = EF,
     red screen, continue.
 12. PSG silence and port setup, LMC1992 volume/tone via microwire, start
     a 100 Hz tone on PSG channel A.
 13. "Checking Bus error handling": word write to address 0 must bus-error
     (I7 otherwise, red screen, continue).
 14. SR=$2400, SCU masks, short delay, timing test (T), keyboard/MIDI ACIA
     init, then the main menu.
Error codes: I1 data line, I2 disturbance, I3 address check, I5 RAM
sizing, I7 bus error not detected, I8 bus error sizing memory, EF no FPU.
(I4 and I6 exist only in the Falcon source.)
"""}

NAMES = {
    0xFA0012: "jmptab",
    0xFA0068: "tstdat",
    0xFA006A: "tstd6",
    0xFA0072: "tstd0",
    0xFA0086: "tstdl",
    0xFA008E: "datlin1",
    0xFA00A6: "datlin0",
    0xFA00CE: "fill0",
    0xFA00D8: "fill1",
    0xFA00EC: "fill2",
    0xFA00FE: "wrtlow",
    0xFA0106: "verlow",
    0xFA011C: "wrtcmp",
    0xFA012A: "vercmp",
    0xFA014A: "clrlow",
    0xFA0176: "vecinit",
    0xFA0184: "vect1",
    0xFA0198: "vect2",
    0xFA01AC: "vect3",
    0xFA01CA: "tststack",
    0xFA01EA: "setstack",
    0xFA0242: "stsize",
    0xFA025A: "stsize_bad",
    0xFA0264: "stsize_berr",
    0xFA0286: "stsize_top",
    0xFA028C: "stsized",
    0xFA02B0: "ttrefdone",
    0xFA02C6: "ttsize",
    0xFA02DC: "ttsized",
    0xFA0310: "novmeram",
    0xFA032A: "fpuck",
    0xFA0344: "nofpu",
    0xFA0362: "psgint",
    0xFA03F2: "be_ret",
    0xFA0408: "be_don",
    0xFA042A: "wtmsg0x",
    0xFA0444: "be_tst",
    0xFA0460: "fatal4",
    0xFA0474: "fatal0",
    0xFA047C: "fatal1",
    0xFA0484: "fatal2",
    0xFA048A: "fatal",
    0xFA04B4: "wtinit",
    0xFA04C2: "ptwdat",
    0xFA04D0: "ptcr0",
    0xFA04DC: "ptrdat",
    0xFA04E8: "ptcr1",
    0xFA04F4: "ptadd",
    0xFA0504: "ptadd1",
    0xFA050E: "ptadd_crlf",
    0xFA0516: "fdsp",
    0xFA052E: "fdsp1",
    0xFA053E: "ptmsg",
    0xFA0546: "ptmsg2",
    0xFA0552: "ptmsg1",
    0xFA0554: "ptcrlf",
    0xFA0560: "ptcrlf1",
    0xFA056E: "ptdat",
    0xFA0574: "ptdat1",
    0xFA0586: "ptdat2",
    0xFA058C: "ptdat3",
    0xFA0592: "pwrd",
    0xFA059E: "pwrd1",
    0xFA05A8: "pwrd2",
    0xFA05AA: "pbyt",
    0xFA05B6: "pbyt1",
    0xFA05C0: "pbyt2",
    0xFA05C2: "pasc",
    0xFA05D6: "pout",
    0xFA05E2: "pdecml",
    0xFA05E8: "setout",
    0xFA0602: "setdsp",
    0xFA061A: "wtvb",
    0xFA0622: "wtvb1",
    0xFA062A: "wtvb2",
    0xFA0650: "setdsp1",
    0xFA0662: "setdsp2",
    0xFA0666: "rsinit",
    0xFA066A: "setbps",
    0xFA0694: "initmfp2",
    0xFA06A0: "initmfp",
    0xFA06AA: "intmfp",
    0xFA06DC: "disint2",
    0xFA06E8: "disint",
    0xFA06F2: "disint0",
    0xFA0728: "enabint2",
    0xFA0734: "enabint",
    0xFA073E: "enabin0",
    0xFA0760: "initint",
    0xFA077C: "bselect",
    0xFA0786: "bselect1",
    0xFA078E: "bselect2",
    0xFA0790: "initkey",
    0xFA07F2: "kinit",
    0xFA0810: "wait",
    0xFA0818: "wait1",
    0xFA0820: "lbmove",
    # data
    0xFAB000: "datlin",
    0xFAB01A: "unique",
    0xFAB032: "addchk",
    0xFAB04A: "ramszer",
    0xFAB062: "hellomsg",
    0xFAB070: "stszmsg",
    0xFAB086: "vmelkmsg",
    0xFAB09C: "vmenfmsg",
    0xFAB0B0: "fpumsg",
    0xFAB0C2: "fpuerrmsg",
    0xFAB0D5: "bercvr",
    0xFAB0F3: "betstm",
    0xFAB111: "bszerm",
}

BLOCKS = {
    0xFA0000: """cartmagic: $FA52235F = TOS "diagnostic cartridge" magic.  TT TOS
(STARTUP.S reseth) compares it right after its RESET instruction, loads
a6 with its own return address and jumps to $FA0004.  That happens
before TOS writes CACR/VBR/TC, so the CPU is in hardware-reset state.
The diagnostic never uses a6 (no return to TOS).""",
    0xFA0004: """diagentry: cold entry from TOS (see above).""",
    0xFA0008: """tosentry: entry for running the cart from TOS (Super(0L), GEMDOS $20).
It falls straight into the first jmptab entry, i.e. the O (ROM) test.
How this entry is meant to be used is not known.""",
    0xFA0012: """jmptab: 14 BRA.W entries, one per test (O C K M S A T D P* I F J R H).
Not referenced from inside the ROM.  *P points at $FA401C, inside the
joy module, not at the menu's P entry $FA3F9A.""",
    0xFA004A: """start: power-up initialisation (Falcon INIT.S "start", INIT.TT).
in : nothing usable; RAM is not trusted until tstdat has run.
Also re-entered from the mono-detect interrupt (excep monomon).
The RAM tests below use no stack: subroutine returns go through a0/a1/
a2 ("lea ret,a0 / bra x / jmp (a0)").""",
    0xFA0068: """tstdat: test the data lines at location $8 (no stack, no RAM).
Each failure goes to fatal0..2 with d0 = written, d1 = read, a0 = addr.
d6 = data for the first all-0/all-1 write (always 0: see fdsp).""",
    0xFA00BA: """Disturbance test: $8-$7FF := 0, $800-$3FFFF := $FFFFFFFF, then
$8-$7FF must still read 0 (I2).  Then address-in-data and its
complement over $8-$7FF (I3).""",
    0xFA0142: """Clear $8-$FFF, then two unexplained steps (Falcon has neither):
a long write of $0000FA5E to $8FFFFC with the bus-error vector pointing
at vecinit (a fault is tolerated, nothing is read back), and word $0002
to $FFFF8000.  Debug markers?  Purpose unresolved.""",
    0xFA0176: """vecinit: install the exception vectors (Falcon vectb1/2/3 copy loop).
  $FAB8F0 -> $008-$02C  (vectors 2-11: bus error .. line F)
  $FAB918 -> $060-$07C  (spurious, autovectors 1-7)
  $FAB938 -> $100-$13C  (MFP #1 channels 0-15, VR base $40)
Vectors 12-23 ($30-$5C), TRAPs, MFP #2 ($140-$17C) and SCC ($180+)
stay 0 (low RAM was cleared).  sp = $200, error stack a6 = $800.""",
    0xFA01CA: """tststack: find 1 KB of good RAM for the stack.  Tests $1FC00-$20000
with tstblk (R test, $FA1B8A), stepping down 1 KB to $1F000.  tstblk
pushes error records at (a6)+, so a6 still $800 means no error.""",
    0xFA01EA: """setstack: sp = top of the good block (normally $20000).
Initialise MFP #1, enable its mono-detect interrupt, video, console.""",
    0xFA0224: """ST RAM sizing.  Probe = long write of d0 at the LAST long of each
megabyte, $0FFFFC, $1FFFFC, ... $9FFFFC; read back after 3 NOPs.
 - read back differs                  -> I5 "Ram sizing error" (fatal)
 - no fault through $9FFFFC           -> 10 MB
 - bus error at $2FFFFC or $4FFFFC    -> 2 or 4 MB
 - bus error anywhere else            -> I8 "Bus error sizing memory"
So the memory controller MUST bus-error above the installed ST RAM;
wrap-around (aliasing) would size as 10 MB.  ST RAM top -> topram
($204).  The bus-error frame is left on the stack (harmless).""",
    0xFA0264: """stsize_berr: bus error during ST RAM sizing (frame not removed).
The $AFFFFC case can never happen (loop ends at $9FFFFC).""",
    0xFA02A0: """TT-RAM refresh: word write to $FFD000E0 (TOS STARTUP.S "refresh":
low byte of the address = refresh rate, $E0, data don't care).  TOS
says this write always causes a bus error; either way is accepted.""",
    0xFA02B2: """TT RAM sizing.  Probe = word write of $FA5E at the FIRST word of
each megabyte from $01000000, read back after a NOP (1.6: 4 NOPs).
Stops at the first mismatch or bus error (both are "end of RAM").
Rev 1.5 stops at $02000000 (16 MB max); Rev 1.6 calls the loop in
bch2016 ($FA82F4) which runs to $41000000 (1024 MB max).
No alias check: TT RAM that wraps is over-sized; an empty TT RAM
window must bus-error or read back something other than $FA5E.
End address (=$01000000 if none) -> $208.  No message is printed.""",
    0xFA02DC: """ttsized: end of TT RAM sizing (mismatch, bus error, or limit).""",
    0xFA02EA: """VME RAM probe: one word write of $FA5E to $FE7F0000 = VME A24
address $7F0000 (A24:D16 window at $FE000000).  Nothing is read back.
No bus error -> $238 := $5E (non-zero = VME RAM present, used by the
V test); bus error (VME bus timeout) -> $238 := 0, "VME RAM not found"
(informational, screen stays blue).""",
    0xFA032A: """fpuck: FPU detection (Falcon fpuck).  FNOP with the line-F vector
($2C) pointing at nofpu.  A 68030 takes the line-F trap when the
coprocessor access (CPU space, FC=7, CpID 1) ends in a bus error, so
an absent FPU must bus-error that cycle.  Vectors $30-$3C are 0 here:
a protocol-violation exception instead would crash.  FPU present:
nothing printed.""",
    0xFA0344: """nofpu: line-F trap from FNOP.  Restore sp and vector, red screen,
"EF FPU not found".  Unlike the Falcon, a missing FPU is an error.""",
    0xFA0362: """psgint: PSG initialisation (Falcon psgint): volumes 0, ports A/B
outputs, port B = $C0, port A = $66 (floppies deselected, strobe and
GPO high, bit 7 = 0).  Then LMC1992 settings through the microwire
(audio voltone, which busy-waits for the microwire shift to finish)
and a 100 Hz tone on channel A (period $4E2, volume 15) as a sign of
life.  Fails silently; a microwire that never completes hangs here.""",
    0xFA03D4: """Bus error check (Falcon "OLD STe TEST").  busvec = be_tst, a6 =
be_ret, d7 = 0, then word write to address 0.  On the TT $0-$7 is the
ROM image, so the write must bus-error; be_tst sets d7 = -1 and
resumes at be_ret.  No bus error -> I7 + red screen (not fatal).""",
    0xFA0408: """be_don: enable interrupts level 5-7 (SR=$2400), SCU masks, wait,
run the timing test (T, $FA3826), init the ACIAs and go to the menu.
initflg ($23C) = 0 during the timing test, $EA afterwards.""",
    0xFA0444: """be_tst: bus-error handler for the address-0 write (also used by
the timing test, $FA3B56).  Restores the default bus-error vector,
d7 = -1, sets the frame PC to a6 and clears SSW DF/RC/RB ($CEFF) so the
faulted cycle is not rerun, then RTE.""",
    0xFA0460: """fatal4: no good 1 KB found for the stack.  Console to RS232, MFP
USART at 9600 bps, print the RAM error records (chkstk) and restart
the RAM tests at tstdat.""",
    0xFA0474: """fatal0/1/2: data line (I1), disturbance (I2), address check (I3).
I5 and I8 (sizing) also arrive at fatal.""",
    0xFA048A: """fatal: report a RAM failure without RAM (Falcon fatal).
in : a5 = message, d0 = data written, d1 = data read, a0 = address
Programs MFP #1 USART: timer C/D prescale /4, TDDR = 2 (9600 bps),
UCR = $98 (/16, 8 data, 2 stop, no parity), RX and TX enabled; waits
2000 DBRA loops.  Prints message, d0 and d1 in binary (if different),
the address in hex, then red screen and retest (never returns).""",
    0xFA050E: """Dead code (also in the Falcon source): "print CR/LF and go fdsp".""",
    0xFA0516: """fdsp: red screen, screen base $010000, clear $10000-$17FFF, shift
d6 left and repeat the RAM tests.  d6 starts at 0, so the retest
pattern stays 0 forever (same bug in the Falcon source).""",
    0xFA053E: """ptmsg: send NUL-terminated (a5) to MFP USART; return via jmp (a0).
Polls TSR bit 7 (buffer empty) with no timeout: a dead USART hangs.""",
    0xFA0554: """ptcrlf: send CR LF to the USART; return via jmp (a0).""",
    0xFA056E: """ptdat: send d0.w as 16 binary digits; return via jmp (a0).""",
    0xFA0592: """pwrd: send d1.w as 4 hex digits; return via jmp (a0).""",
    0xFA05AA: """pbyt: send d2.b as 2 hex digits; return via jmp (a1).""",
    0xFA05C2: """pasc: send nibble d3 as hex ASCII; return via jmp (a2).""",
    0xFA05E8: """setout: start MFP #1 timer A as a time-out timer.
in : d0 = TACR value (prescale/mode), d1 = TADR count
out: timout ($20E) = 1; the timer A ISR counts it down.""",
    0xFA0602: """setdsp: set up the display (Falcon setdsp).
Sync mode := 1, screen base $010000, wait until the video address
counter reads $010000 (start of frame), then pick the mode from
MFP GPIP bit 7 (0 = mono monitor): ST high, else ST medium with
colour 3 = $666.  Background colour 0 = $003.  Falls into rsinit.
The counter wait has no timeout: dead video hangs here.""",
    0xFA0666: """rsinit: set the MFP USART to the rate in rsrate ($232).""",
    0xFA066A: """setbps: program MFP #1 USART (Falcon setbps).
in : d0 = timer D data (1,2,4..64 = 19200,9600,..300 bps)
Timer C/D prescale /4, UCR $98, RX/TX enable, read UDR, then wait.""",
    0xFA0694: """initmfp2: clear MFP #2 ($FFFFFA81) interrupt registers, AER, DDR,
GPIP; VR = $58 (vectors $140-$17C, software end-of-interrupt).""",
    0xFA06A0: """initmfp: clear MFP #1 ($FFFFFA01) interrupt registers, AER, DDR,
GPIP; VR = $48 (vectors $100-$13C, software end-of-interrupt).""",
    0xFA06DC: """disint2/disint: disable MFP #2 / MFP #1 interrupt channel d0 (0-15):
clear its IMR, IER, IPR and ISR bits with SR=$2700.""",
    0xFA0728: """enabint2/enabint: enable MFP #2 / MFP #1 interrupt channel d0:
set its IER and IMR bits with SR=$2700.""",
    0xFA0760: """initint: install a2 as the MFP #1 vector for channel d0
($100 + 4*d0), disabling the channel first and enabling it after.""",
    0xFA077C: """bselect: d0 = MFP channel 0-15, a1 -> "A" register of a pair.
out: d1 = bit number, a1 advanced by 2 for channels 0-7 (B reg).""",
    0xFA0790: """initkey: keyboard software/hardware init (Falcon initkey).
consol, kbshift, kstate, kindex := 0; copy kinit to kbufrec ($466);
break-code queue $48C-$493; vkbderr ($494) = aciaexit.  Master-reset
MIDI and keyboard ACIAs, keyboard ACIA control = $96 (/64, 8N1, RTS
low, RX interrupt on), then MFP #1 channel 6 vector = midikey.""",
    0xFA07F2: """kinit: two 15-word I/O records copied to $466 (kbufrec):
keyboard buffer $3E6 size $40, head 0, tail 0, low $10, high $30;
second record buffer $426 size $40 ... (Falcon kobuffer).""",
    0xFA0810: """wait: fixed software delay, 1000 x (SUBQ.L / BNE).  Not calibrated
to CPU speed or cache state (Falcon WAIT.S checks the clock).  With
caches off and code in cartridge ROM it is a few hundred us on a TT.""",
    0xFA0820: """lbmove: copy d0+1 bytes from (a1)+ to (a0)+.""",
}

COMMENTS = {
    0xFA0008: "Super(0L): GEMDOS $20",
    0xFA004A: "supervisor, all interrupts masked",
    0xFA0052: "DMA mode: toggle bit 8 to reset the ACSI/FDC DMA",
    0xFA0056: "...and leave it in the read state",
    0xFA005A: "RESET: pulse the peripheral reset line",
    0xFA005E: "VBR = 0 (already 0 after reset)",
    0xFA0062: "word $0001 to $FFFF8000 (TOS writes $0005/$000A)",
    0xFA0072: "write pattern at $8",
    0xFA0074: "let the bus settle",
    0xFA007A: "I1 RAM/data line error",
    0xFA0082: "now all ones",
    0xFA0086: "walking 1 across the word",
    0xFA0096: "I1",
    0xFA00A2: "walking 0 across the word",
    0xFA00AE: "I1",
    0xFA00BA: "top of disturbance area = 256 KB",
    0xFA00C6: "sp used as a spare register (= $8)",
    0xFA00CE: "$8-$7FF := 0",
    0xFA00D8: "$800-$3FFFF := $FFFFFFFF",
    0xFA00EE: "I2 RAM disturbance",
    0xFA00FE: "data = low word of address",
    0xFA010C: "I3 RAM address check",
    0xFA011C: "data = complement of address",
    0xFA0134: "I3",
    0xFA014A: "clear $8-$FFF",
    0xFA0154: "sp = $1000",
    0xFA0156: "bus error -> vecinit (fault tolerated)",
    0xFA0168: "long $0000FA5E to $8FFFFC, not read back",
    0xFA016A: "word $0002 to $FFFF8000",
    0xFA0172: "dead padding",
    0xFA01B2: "temporary stack below the variables",
    0xFA01B8: "error-record stack for tstblk",
    0xFA01CA: "tstblk: patterns over (a0)..(a1)",
    0xFA01D0: "a6 moved off $800 -> errors logged",
    0xFA01E4: "no good RAM between $1F000-$20000",
    0xFA01EC: "MFP #1 interrupts off, VR = $48",
    0xFA01F2: "enable MFP ch 15 (mono detect): restart on change",
    0xFA01F6: "write-only variable (meaning unknown)",
    0xFA01FE: "write-only variable (meaning unknown)",
    0xFA0204: "rsrate = 2: 9600 bps",
    0xFA020A: "video + MFP USART",
    0xFA020E: "console escape init",
    0xFA0212: "clear screen",
    0xFA0216: "leftover debug message",
    0xFA0224: "probe pattern (high word of d0 is whatever)",
    0xFA022C: "first probe: last long of MB 1",
    0xFA0232: "last probe: last long of MB 10",
    0xFA023A: "bus error = end of ST RAM",
    0xFA0242: "probe write (long)",
    0xFA024A: "read back",
    0xFA024C: "mismatch -> I5",
    0xFA0250: "10 MB without fault",
    0xFA0252: "next megabyte",
    0xFA025A: "I5 Ram sizing error (fatal)",
    0xFA0264: "fault at 2 MB boundary -> 2 MB",
    0xFA026C: "fault at 4 MB boundary -> 4 MB",
    0xFA0274: "never reached (loop stops at $9FFFFC)",
    0xFA027C: "I8 Bus error sizing memory (fatal)",
    0xFA0286: "back to last good probe",
    0xFA028C: "end address of ST RAM",
    0xFA0292: "topram ($204) = $200000, $400000 or $A00000",
    0xFA02A2: "bus error expected",
    0xFA02AA: "TT-RAM refresh rate $E0 (TOS: always bus-errors)",
    0xFA02B2: "bus error = end of TT RAM",
    0xFA02BE: "TT RAM base",
    0xFA02C6: "1.5: probe word | 1.6: call 1 GB loop (bch2016)",
    0xFA02C8: "1.5: one NOP between write and read",
    0xFA02CA: "1.5: read back",
    0xFA02DC: "drop bus-error frame / return address",
    0xFA02DE: "default bus-error handler again",
    0xFA02E6: "TT RAM end ($01000000 = no TT RAM)",
    0xFA02F6: "bus error = no VME RAM",
    0xFA0302: "VME A24 address $7F0000",
    0xFA0308: "single word write, no read back",
    0xFA030A: "VME RAM flag = $5E (found)",
    0xFA031C: "VME RAM flag = 0 (not found)",
    0xFA0336: "line-F trap = no FPU",
    0xFA033E: "coprocessor cycle; traps if no FPU answers",
    0xFA034C: "default line-F handler again",
    0xFA0354: "red screen",
    0xFA036A: "PSG reg 8: channel A volume 0",
    0xFA0372: "PSG reg 9: channel B volume 0",
    0xFA037A: "PSG reg 10: channel C volume 0",
    0xFA0382: "PSG reg 7: ports A and B output",
    0xFA038A: "PSG reg 15: port B (printer data) = $C0",
    0xFA0392: "PSG reg 14: port A = $66",
    0xFA0396: "floppies deselected, strobe+GPO high, b7 = 0",
    0xFA039A: "LMC1992 master volume 0 dB",
    0xFA03A2: "LMC1992 left volume 0 dB",
    0xFA03AA: "LMC1992 right volume 0 dB",
    0xFA03B2: "LMC1992 treble flat",
    0xFA03BA: "LMC1992 bass flat",
    0xFA03C2: "LMC1992 mix: DMA sound + PSG",
    0xFA03CA: "PSG channel A",
    0xFA03CC: "coarse period 4",
    0xFA03CE: "fine period $E2: period $4E2 = 100 Hz",
    0xFA03D0: "start the tone",
    0xFA03DE: "resume address after the bus error",
    0xFA03E4: "bus error handler for the test",
    0xFA03EC: "bus error flag",
    0xFA03EE: "write to ROM at 0: must bus-error",
    0xFA03F4: "d7 = -1 if the bus error happened",
    0xFA0402: "red screen (I7)",
    0xFA0408: "IPL mask 4: levels 5-7 enabled",
    0xFA040C: "SCU system mask: HSYNC (2) and VSYNC (4)",
    0xFA0414: "SCU VME mask: bit 6 = MFP (level 6)",
    0xFA041C: "consol: RS232 input disabled",
    0xFA0422: "initflg = 0 during the timing test",
    0xFA0426: "301 x wait",
    0xFA0432: "timing test (T)",
    0xFA0436: "initflg = $EA: init complete",
    0xFA043C: "keyboard and MIDI ACIA init",
    0xFA0440: "main menu",
    0xFA044C: "flag: bus error seen",
    0xFA044E: "resume at a6",
    0xFA0452: "SSW",
    0xFA0456: "clear DF, RC, RB: do not rerun the cycle",
    0xFA0460: "consol: RS232 input disabled",
    0xFA0466: "9600 bps",
    0xFA046C: "print error records (ram module)",
    0xFA048A: "save failing address",
    0xFA0490: "TCDCR: timers C/D prescale /4",
    0xFA0496: "TDDR = 2: 9600 bps",
    0xFA049C: "UCR: /16, 8 data, 2 stop, no parity",
    0xFA04A2: "RSR: receiver enable",
    0xFA04A8: "TSR: transmitter enable",
    0xFA04AE: "let the USART settle",
    0xFA04C2: "equal: skip the data dump",
    0xFA04F6: "address 0: skip it",
    0xFA0516: "red screen",
    0xFA051C: "screen base $010000",
    0xFA0538: "always 0: the retest pattern never changes",
    0xFA0546: "TSR bit 7: buffer empty",
    0xFA054C: "UDR",
    0xFA0554: "TSR bit 7",
    0xFA055A: "CR",
    0xFA0566: "LF",
    0xFA057E: "'1'",
    0xFA0586: "'0'",
    0xFA05D6: "TSR bit 7",
    0xFA05DC: "UDR",
    0xFA05EC: "TACR: stop timer A",
    0xFA05F2: "TADR",
    0xFA05F6: "TACR: start",
    0xFA05FA: "timout = 1",
    0xFA0602: "$FF820A sync mode := 1",
    0xFA0610: "video base high = $01",
    0xFA0616: "video base mid = $00: screen at $010000",
    0xFA061A: "video counter high = $01?",
    0xFA0622: "video counter mid = $00?",
    0xFA062A: "video counter low = $00? (frame start)",
    0xFA063A: "GPIP bit 7: 0 = mono monitor",
    0xFA0642: "ST shift mode 2: high res",
    0xFA0648: "(written twice)",
    0xFA0650: "ST shift mode 1: medium res",
    0xFA0656: "TT shift mode high byte = 1: ST medium",
    0xFA065C: "colour 3 = $666 (text)",
    0xFA0662: "colour 0 = $003 (dark blue background)",
    0xFA066E: "TCDCR: timers C/D prescale /4",
    0xFA0674: "TDDR: baud rate divisor",
    0xFA0678: "UCR: /16, 8 data, 2 stop, no parity",
    0xFA067E: "RSR: receiver enable",
    0xFA0684: "TSR: transmitter enable",
    0xFA068A: "read UDR to clear it",
    0xFA069A: "VR: vectors $140-$17C, software EOI",
    0xFA06A6: "VR: vectors $100-$13C, software EOI",
    0xFA06AA: "IMRA",
    0xFA06AE: "IMRB",
    0xFA06B2: "IERA",
    0xFA06B6: "IERB",
    0xFA06BA: "IPRA",
    0xFA06BE: "IPRB",
    0xFA06C2: "ISRA",
    0xFA06C6: "ISRB",
    0xFA06CA: "AER: all falling edge",
    0xFA06CE: "DDR: all inputs",
    0xFA06D2: "GPIP",
    0xFA06D6: "VR",
    0xFA06F8: "IMRx",
    0xFA0702: "IERx",
    0xFA070C: "IPRx",
    0xFA0716: "ISRx",
    0xFA0744: "IERx",
    0xFA074E: "IMRx",
    0xFA076A: "vector = $100 + 4 * channel",
    0xFA0790: "consol = 0",
    0xFA0794: "kbshift = 0",
    0xFA0798: "kstate = 0",
    0xFA079C: "kindex = 0",
    0xFA07A0: "kbufrec",
    0xFA07AC: "30 bytes",
    0xFA07B2: "brkptrh = start of break-code queue",
    0xFA07BA: "brkptrt",
    0xFA07C2: "vkbderr = aciaexit",
    0xFA07CA: "a1 = MIDI ACIA",
    0xFA07CE: "MIDI ACIA master reset",
    0xFA07D4: "a1 = keyboard ACIA",
    0xFA07D8: "keyboard ACIA master reset",
    0xFA07DE: "/64, 8N1, RTS low, RX int on",
    0xFA07E4: "MFP channel 6: ACIA interrupt",
    0xFA07E6: "midikey",
    0xFA0812: "1000 loops",
}

VARS = {
    0x0294: ("init294", "l", "set to $8000 at init, never read"),
    0x0298: ("init298", "b", "set to 4 at init, never read"),
    0x049D: ("kindex", "b", "IKBD packet bytes still expected"),
    0x0494: ("vkbderr", "l", "keyboard ACIA error vector (= aciaexit)"),
}

SHARED_VARS = {
    0x0204: ("topram", "l", "end of ST RAM: $200000/$400000/$A00000"),
    0x0208: ("ttramtop", "l", "end of TT RAM ($01000000 = none)"),
    0x020E: ("timout", "bw", "time-out counter, timer A ISR"),
    0x0232: ("rsrate", "w", "MFP USART timer D data (2 = 9600)"),
    0x0238: ("vmeram", "b", "$5E: VME A24 write at $FE7F0000 ok, 0 none"),
    0x023C: ("initflg", "b", "$EA once power-up init is complete"),
    0x0299: ("consol", "b", "console flags (Falcon consol bits)"),
    0x0466: ("kbufrec", "l", "keyboard I/O record (immediate only)"),
    0x046C: ("kibufhead", "w", "keyboard buffer head"),
    0x046E: ("kibuftail", "w", "keyboard buffer tail"),
    0x0484: ("brkptrh", "l", "break-code queue write pointer"),
    0x0488: ("brkptrt", "l", "break-code queue read pointer"),
    0x049C: ("kstate", "b", "IKBD packet state"),
    0x049E: ("kbshift", "b", "bit 7 = shift held"),
}
