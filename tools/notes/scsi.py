# tools/notes/scsi.py - I: SCSI test, NCR 5380 + TT SCSI DMA (group D)
# Falcon equivalent: SCSI.S (same test plan, buffer sentinel, messages and
# many names), but the Falcon talks to its 5380 through the ACSI DMA chip;
# the TT code below drives the 5380 directly and uses the TT SCSI DMA.

MODULE_DOC = {"scsi": """
Menu 'I'.  Non-destructive read/write test of SCSI targets 0 and 1.
Needs two targets: ID 0 (ST RAM, expansion ST RAM, TT RAM) and ID 1 (ST
RAM).  Each pass, per buffer pair scsibuf/scsibuf1 (scsiseq):
  PIO: READ(6) blk 0 x1 -> buf, WRITE(6) it back, READ(6) -> buf1, cmp 512
       READ(10) blk 0 x64 -> buf, WRITE(10) back, READ(10) -> buf1, cmp 32K
  DMA: same three 32 KB transfers with the TT SCSI DMA, cmp 32K -> 'Pass'
Buffers: ST $8000/$20000; expansion ST $208000/$220000 (only if
topram <> $200000); TT RAM $1208000/$1220000 (only if TT-RAM top <>
$1000000).  Sentinel $18010000 at buf-4, buf1+$200 and buf1+$8000.
5380 accessed as bytes at EVEN addresses $00FF8780-$00FF878E.
DMA completion is not polled: fixed delay (wait100), then MFP2 GPIP
bits 7/5 and SCSI-DMA control bits 7/6 are checked once.
See docs/modules/scsi.md for the register-level account.
"""}

NAMES = {
    0xFA4E9C: "scsitst",
    0xFA4F00: "scsi_xst",
    0xFA4F48: "scsi_ttr",
    0xFA4F9E: "scsi_drv1",
    0xFA4FF0: "scsiseq",
    0xFA50CC: "scsi_prgerr",
    0xFA50D0: "scsi_no",
    0xFA50D2: "scsinorm",
    0xFA50DE: "rdlong",
    0xFA50F4: "scsinot",
    0xFA50F6: "wrtlong",
    0xFA510C: "rdshort",
    0xFA5122: "wrtshort",
    0xFA5138: "dmaset_r0",
    0xFA5148: "dmaset_w0",
    0xFA5158: "dmaset_r1",
    0xFA5168: "scsi_ck",
    0xFA5190: "sci_ck1",
    0xFA519A: "sci_ck2",
    0xFA519C: "scsi_ck1",
    0xFA51CA: "sc_ck1",
    0xFA51D4: "sc_ck2",
    0xFA51D6: "send10",
    0xFA539E: "send6",
    0xFA54B4: "wrtprg",
    0xFA54C4: "wrtprg1",
    0xFA54EE: "rdprg",
    0xFA54FE: "rdprg1",
    0xFA5528: "rdprg_nc",
    0xFA5538: "rdprg_nc1",
    0xFA5562: "rddma",
    0xFA559A: "wrtdma",
    0xFA55CA: "scsiwait",
    0xFA55F0: "sw_ok",
    0xFA561C: "sw_s1d1",
    0xFA5626: "sw_s0",
    0xFA5636: "sw_s0d1",
    0xFA5660: "resetSCSI",
    0xFA5680: "wait100",
    0xFA5682: "wait10a",
    0xFA568C: "wait400",
    0xFA568E: "wait40a",
    0xFA5696: "selSCSI",
    0xFA56B8: "sel_aip",
    0xFA56FC: "sel_bsy",
    0xFA571C: "sel_ok",
    0xFA5728: "setadma",
    0xFA5756: "scsistat",
    0xFA57C4: "scsistat_nc",
    0xFA5830: "scsi_err",
    0xFA5836: "scsi_er0",
    0xFA5846: "scsi_er1",
    0xFA5864: "scsifail",
    0xFA5878: "sce_zcscsi",
    0xFA5886: "sce_zcdmac",
    0xFA5894: "sce_zcnoint",
    0xFA58A2: "sce_nzboth",
    0xFA58B0: "sce_nzdmac",
    0xFA58BE: "sce_nzscsi",
    0xFA58CC: "sce_buserr",
    0xFA58DA: "scsilock",
    0xFA58EA: "scsicprg",
    0xFA58FA: "scsicdma",
    0xFA590A: "scsistop",
    0xFA591A: "sce_nzclr",
    # data
    0xFAD14A: "scsierr",
    0xFAD168: "csistop",
    0xFAD18D: "sm_zcnoint",
    0xFAD1CB: "sm_zcdmac",
    0xFAD204: "sm_zcscsi",
    0xFAD23D: "sm_nzboth",
    0xFAD294: "sm_nzdmac",
    0xFAD2DC: "sm_nzscsi",
    0xFAD324: "sm_nzclr",
    0xFAD356: "scsilck",
    0xFAD38C: "sm_buserr",
    0xFAD3A8: "scscdma",
    0xFAD3E0: "scscprg",
    0xFAD418: "scsi0msg",
    0xFAD459: "scsi1msg",
    0xFAD49A: "scsixmsg",
    0xFAD4C0: "scsittmsg",
}

BLOCKS = {
    0xFA4E9C: """scsitst: I - SCSI test (menu entry; also TOS entry $FA0036)
in : -     out: -  (result shown with dsppf: 'Pass' or 'Fail at cycle')
1. target 0, ST RAM buffers $8000/$20000: resetSCSI, READ(6) + PIO read
   with status ignored (absorbs UNIT ATTENTION after the bus reset),
   then scsiseq.  Selection failure here ends the whole test.
2. if topram <> $200000: expansion ST RAM $208000/$220000, scsiseq
3. if TT-RAM top <> $1000000: TT RAM $1208000/$1220000, scsiseq
4. target 1, ST RAM: as step 1, falling into scsiseq (its rts ends it).
Failures inside scsiseq do NOT stop steps 2-4.
d6 = target ID bit used by selSCSI (1 = ID 0, 2 = ID 1).""",
    0xFA4F00: """scsi_xst: expansion ST RAM pass (ST RAM larger than 2 MB)""",
    0xFA4F48: """scsi_ttr: TT RAM pass (TT RAM present: top <> $1000000)""",
    0xFA4F9E: """scsi_drv1: SCSI target 1, on-board ST RAM""",
    0xFA4FF0: """scsiseq: one PIO + DMA pass over the buffers in scsibuf/scsibuf1
Sentinels must already be in place.  Stops at the first error (the
error routine has printed the message and 'Fail at cycle').
PIO:  READ(6)  blk0 x1  -> buf  (rdprg)   WRITE(6)  buf  (wrtprg)
      READ(6)  blk0 x1  -> buf1 (rdprg)   scsi_ck   512 B
      READ(10) blk0 x64 -> buf  (rdprg)   WRITE(10) buf  (wrtprg)
      READ(10) blk0 x64 -> buf1 (rdprg)   scsi_ck1  32 KB
DMA:  dmaset buf,  READ(10)  -> rddma
      dmaset buf,  WRITE(10) -> wrtdma
      dmaset buf1, READ(10)  -> rddma     scsi_ck1  -> Pass / scsicdma""",
    0xFA50DE: """rdlong: select, then READ(10) ($28) block 0, 64 blocks (32 KB)
out: N set if selection failed""",
    0xFA50F6: """wrtlong: select, then WRITE(10) ($2A) block 0, 64 blocks""",
    0xFA510C: """rdshort: select, then READ(6) ($08) block 0, 1 block (512 B)""",
    0xFA5122: """wrtshort: select, then WRITE(6) ($0A) block 0, 1 block""",
    0xFA5138: """dmaset_r0 / dmaset_w0 / dmaset_r1: load SCSI DMA address
(scsibuf or scsibuf1) and byte count $8000.  Done BEFORE selection.""",
    0xFA5168: """scsi_ck: compare 512 bytes buf1 vs buf after checking the
sentinels at buf-4 and buf1+$200.   out: Z set = OK""",
    0xFA519C: """scsi_ck1: compare 32 KB buf1 vs buf after checking the sentinels
at buf-4 and buf1+$8000.   out: Z set = OK""",
    0xFA51D6: """send10: send a 10-byte CDB by programmed I/O
in : d0.b = opcode, d1.l = LBA, d2.w = block count
TCR=2 (C/D: command phase), ICR=1 (assert data bus).  Each byte:
wait REQ (bus status b5) = 1, write data, ICR |= $11 (ACK), wait REQ = 0,
ICR &= $EF.  No time-outs and no phase check.
CDB: op, 0, LBA3..LBA0, 0, count hi, count lo, 0""",
    0xFA539E: """send6: send a 6-byte CDB by programmed I/O
in : d0.b = opcode, d1.w = block, d2.b = count
Same handshake as send10.  CDB: op, 0, blk hi, blk lo, count, 0""",
    0xFA54B4: """wrtprg: programmed-I/O DATA OUT until the target leaves the phase
in : a1 = buffer.  TCR=0, read reg 7 (reset IRQ/parity).  Per byte: wait
REQ, if phase mismatch (bus&status b3 = 0) go to scsistat, else write
data, set ACK, wait REQ = 0, clear ACK.  No byte count, no time-out.
out: via scsistat: d0 = SCSI status, Z set when 0""",
    0xFA54EE: """rdprg: programmed-I/O DATA IN until the target leaves the phase
in : a1 = buffer.  TCR=1 (I/O).  As wrtprg but reads the data register.
out: via scsistat: d0 = SCSI status, Z set when 0""",
    0xFA5528: """rdprg_nc: as rdprg but ends in scsistat_nc (status not checked).
Used once per target after the bus reset.""",
    0xFA5562: """rddma: start a DMA read (target -> memory) and check it
DMA address/count are already loaded, the READ CDB already sent.
ICR=0, TCR=1 (DATA IN), read reg 7, MODE=2 (DMA mode),
write reg 7 (start DMA initiator receive), DMA ctl=0, then =2 (enable,
direction in), scsiwait.""",
    0xFA559A: """wrtdma: start a DMA write (memory -> target) and check it
TCR=0 (DATA OUT), read reg 7, MODE=2, write reg 5 (start DMA send),
DMA ctl=1 (direction out), then =3 (enable + out), scsiwait.
ICR keeps $01 (assert data bus) from the CDB.""",
    0xFA55CA: """scsiwait: wait for the DMA and judge the result (no polling)
Waits wait100, then samples MFP2 GPIP (d1) and DMA control (d0) ONCE:
  ctl b7 = 1                     -> BUS ERROR
  GPIP b7=1 b5=0 ctl b6=1        -> OK if a 2nd ctl read has b6 = 0
                                    (else 'HAS NOT CLEARED COUNT ZERO')
  GPIP b7=1 b5=0 ctl b6=0        -> NOT COUNTED TO ZERO, BOTH
  GPIP b7=1 b5=1 ctl b6=1 / 0    -> ZERO COUNT, SCSI / NOT ZERO, SCSI
  GPIP b7=0 b5=0 ctl b6=1 / 0    -> ZERO COUNT, NO INTS / NOT RESPONDING
  GPIP b7=0 b5=1 ctl b6=1 / 0    -> ZERO COUNT, DMAC / NOT ZERO, DMAC
OK path: read reg 7, DMA ctl=0, MODE=0, ICR=0, then scsistat.
out: d0 = status (Z set when 0) or negative after an error message""",
    0xFA5660: """resetSCSI: DMA ctl = 0, assert SCSI RST (ICR=$80) for wait100,
release, then wait400 for the targets to recover""",
    0xFA5680: """wait100: 100 x wait (SFA0810, 1000-pass loop).  Atari nominal
250 ms; real time depends on CPU speed and cache.  d0 destroyed.""",
    0xFA568C: """wait400: 4 x wait100.  d0, d1 destroyed.""",
    0xFA5696: """selSCSI: arbitrate (own ID bit 6) and select the target in d6
in : d6.b = target ID bit (1 or 2)
1. wait until bus status BSY (b6) = 0 (no time-out)
2. select enable reg = 0; output data |= $40; MODE |= 1 (arbitrate)
3. wait ICR b6 (AIP) = 1 (no time-out), 2 nops, if ICR b5 (LA) retry
4. TCR=0, output data |= d6, ICR=$0D (BSY+SEL+data bus), MODE &= $FE,
   ICR &= $F7 (release BSY), 2 nops
5. up to 100 x (BSY test twice, wait): target BSY -> ICR=0, d0=0
   time-out -> scsistop ('CANNOT SELECT SCSI DISK'), N set
No ATN, so no IDENTIFY message: the target goes to COMMAND phase.""",
    0xFA5728: """setadma: write SCSI DMA address d0.l and count d1.l, byte by byte,
least significant byte first ($8707,$8705,$8703,$8701 then
$870F,$870D,$870B,$8709).""",
    0xFA5756: """scsistat: STATUS and MESSAGE IN by programmed I/O
TCR=3 (status phase), read reg 7, then REQ/ACK handshake for the
status byte (pushed) and the message byte (d3).  MESSAGE IN is read
with TCR still 3.  Status 0: d0=d1=0, Z set.  Otherwise scsi_err.""",
    0xFA57C4: """scsistat_nc: as scsistat but the status is not checked
out: d0 = d1 = status""",
    0xFA5830: """scsi_err: print 'ERROR - SCSI STATUS CODE - ' ssmm (status,msg),
red background, 'Fail at cycle'.
BUG: the status word pushed by scsistat is not popped (Falcon pops
it), so rts returns to $00SS00FA (SS = status) - inside scsibuf1 for
the ST RAM pass.  Never reached with a healthy target (status 0).""",
    0xFA5864: """scsifail: colour 0 = red ($500), print 'Fail at cycle', d0 = -d0
(so the caller's bmi/bne sees an error when d0 was nonzero)""",
    0xFA5878: """DMA error messages: each prints its text then scsifail.""",
    0xFA58DA: """scsilock: 'ERROR DMA MODE -5380 OR SCSI DISK IS NOT RESPONDING-'""",
    0xFA58EA: """scsicprg: PIO read/write buffers differ (or a sentinel changed)""",
    0xFA58FA: """scsicdma: DMA read/write buffers differ (or a sentinel changed)""",
    0xFA590A: """scsistop: selection time-out""",
    0xFAD14A: """SCSI test messages (Falcon names where the text matches)""",
}

COMMENTS = {
    0xFA4E9C: "scsibuf: ST RAM $8000",
    0xFA4EA4: "scsibuf1: ST RAM $20000",
    0xFA4EBE: "d6 = target ID bit: ID 0",
    0xFA4EC2: "sentinel below buf (underrun)",
    0xFA4ECA: "sentinel at buf1+$8000 (32K overrun)",
    0xFA4ED2: "sentinel at buf1+$200 (512 B overrun)",
    0xFA4EDA: "reset SCSI bus and DMA",
    0xFA4EE2: "no target 0: end the test",
    0xFA4EEA: "PIO read, status ignored (UNIT ATTN)",
    0xFA4EF8: "topram = 2 MB? then no expansion ST",
    0xFA4F00: "expansion ST RAM buffer",
    0xFA4F08: "expansion ST RAM compare buffer",
    0xFA4F2E: "a0 = 32K offset for the sentinel",
    0xFA4F4E: "TT-RAM top = $1000000? then none",
    0xFA4F56: "TT RAM buffer",
    0xFA4F5E: "TT RAM compare buffer",
    0xFA4FC0: "d6 = target ID bit: ID 1",
    0xFA4FE4: "no target 1: end the test",
    0xFA4FEC: "falls into scsiseq",
    0xFA4FF4: "selection failed",
    0xFA5000: "bad SCSI status",
    0xFA5030: "512-byte PIO compare failed",
    0xFA5074: "32 KB PIO compare failed",
    0xFA508C: "DMA error or bad status",
    0xFA50C0: "32 KB DMA compare",
    0xFA50E6: "READ(10)",
    0xFA50EC: "64 blocks = 32 KB",
    0xFA50FC: "WRITE(10)",
    0xFA5112: "READ(6)",
    0xFA5118: "1 block",
    0xFA5128: "WRITE(6)",
    0xFA513C: "count 32 KB",
    0xFA5170: "underrun sentinel intact?",
    0xFA517A: "512-byte overrun sentinel intact?",
    0xFA51A4: "underrun sentinel intact?",
    0xFA51B4: "32K overrun sentinel intact?",
    0xFA51D6: "TCR: C/D = command phase",
    0xFA51DE: "ICR: assert data bus",
    0xFA51E6: "bus status b5: REQ?",
    0xFA51F0: "CDB byte 0: opcode",
    0xFA51F6: "ICR: ACK + data bus",
    0xFA51FE: "wait REQ released",
    0xFA5208: "ICR: drop ACK",
    0xFA521A: "CDB byte 1: 0",
    0xFA5248: "CDB bytes 2-5: LBA, MSB first",
    0xFA52F6: "CDB byte 6: 0",
    0xFA5324: "CDB byte 7: count hi",
    0xFA5350: "CDB byte 8: count lo",
    0xFA537A: "CDB byte 9: control 0",
    0xFA539E: "TCR: C/D = command phase",
    0xFA53A6: "ICR: assert data bus",
    0xFA53B8: "CDB byte 0: opcode",
    0xFA53E2: "CDB byte 1: 0",
    0xFA5410: "CDB byte 2: block hi",
    0xFA543C: "CDB byte 3: block lo",
    0xFA5466: "CDB byte 4: block count",
    0xFA5490: "CDB byte 5: control 0",
    0xFA54B4: "a0 = 5380 base ($00FF8780)",
    0xFA54BA: "TCR = 0: DATA OUT phase",
    0xFA54C0: "read reg 7: reset IRQ/parity",
    0xFA54C4: "bus status b5: REQ?",
    0xFA54CC: "bus&status b3: phase match?",
    0xFA54D6: "output data",
    0xFA54D8: "ICR b4: assert ACK",
    0xFA54DE: "wait REQ released",
    0xFA54E6: "drop ACK",
    0xFA54EE: "a0 = 5380 base ($00FF8780)",
    0xFA54F4: "TCR = 1: I/O = DATA IN phase",
    0xFA54FA: "read reg 7: reset IRQ/parity",
    0xFA54FE: "bus status b5: REQ?",
    0xFA5506: "bus&status b3: phase match?",
    0xFA5510: "current SCSI data",
    0xFA5512: "ICR b4: assert ACK",
    0xFA5518: "wait REQ released",
    0xFA5520: "drop ACK",
    0xFA5528: "a0 = 5380 base ($00FF8780)",
    0xFA552E: "TCR = 1: DATA IN phase",
    0xFA5534: "read reg 7: reset IRQ/parity",
    0xFA5540: "phase changed: status, unchecked",
    0xFA5562: "ICR = 0: release data bus",
    0xFA556A: "TCR = 1: DATA IN phase",
    0xFA5572: "read reg 7: reset IRQ/parity",
    0xFA5578: "MODE = 2: DMA mode",
    0xFA5580: "write reg 7: start DMA initiator rx",
    0xFA5588: "DMA ctl: disabled, direction in",
    0xFA558E: "DMA ctl: enable, direction in",
    0xFA559A: "TCR = 0: DATA OUT phase",
    0xFA55A2: "read reg 7: reset IRQ/parity",
    0xFA55A8: "MODE = 2: DMA mode",
    0xFA55B0: "write reg 5: start DMA send",
    0xFA55B8: "DMA ctl: disabled, direction out",
    0xFA55BE: "DMA ctl: enable, direction out",
    0xFA55CA: "fixed delay; no completion polling",
    0xFA55CE: "MFP2 GPIP: b7 5380 IRQ, b5 DMAC IRQ",
    0xFA55D2: "DMA control: b7 bus error, b6 cnt 0",
    0xFA55D6: "DMA bus error?",
    0xFA55DE: "GPIP b7 (5380 IRQ line)",
    0xFA55E4: "GPIP b5 (DMAC IRQ line)",
    0xFA55EA: "count zero?",
    0xFA55F0: "read DMA control again",
    0xFA55F4: "count-zero must have cleared",
    0xFA55FA: "read reg 7: reset 5380 IRQ",
    0xFA5600: "DMA ctl = 0",
    0xFA5606: "MODE = 0: DMA mode off",
    0xFA560E: "ICR = 0",
    0xFA5616: "STATUS + MESSAGE IN",
    0xFA5660: "DMA ctl = 0",
    0xFA5666: "ICR b7: assert SCSI RST",
    0xFA5672: "release RST",
    0xFA5680: "100 x wait",
    0xFA568C: "4 x wait100",
    0xFA5696: "bus status b6: BSY? (no time-out)",
    0xFA56A0: "select enable = 0: no select IRQ",
    0xFA56A8: "own ID: data bit 6 (ID 6)",
    0xFA56B0: "MODE b0: start arbitration",
    0xFA56B8: "ICR b6: arbitration in progress?",
    0xFA56C6: "ICR b5: lost arbitration -> retry",
    0xFA56D0: "TCR = 0",
    0xFA56D8: "add target ID bit to data",
    0xFA56DE: "ICR: BSY + SEL + assert data bus",
    0xFA56E6: "MODE: stop arbitrating",
    0xFA56EE: "ICR: release BSY",
    0xFA56FA: "time-out: 100 x wait",
    0xFA56FC: "target answers with BSY?",
    0xFA5718: "time-out: CANNOT SELECT",
    0xFA571C: "ICR = 0: release SEL and data bus",
    0xFA5728: "DMA address bits 7-0",
    0xFA572E: "DMA address bits 15-8",
    0xFA5734: "DMA address bits 23-16",
    0xFA573A: "DMA address bits 31-24",
    0xFA573E: "DMA count bits 7-0",
    0xFA5744: "DMA count bits 15-8",
    0xFA574A: "DMA count bits 23-16",
    0xFA5750: "DMA count bits 31-24",
    0xFA5756: "TCR = 3: STATUS phase",
    0xFA575E: "read reg 7: reset IRQ/parity",
    0xFA5764: "wait REQ (no time-out)",
    0xFA5770: "status byte",
    0xFA5778: "ACK",
    0xFA579C: "message byte",
    0xFA57BE: "status <> 0: error (word left on stack)",
    0xFA57C4: "TCR = 3: STATUS phase",
    0xFA57CC: "read reg 7: reset IRQ/parity",
    0xFA57DE: "status byte",
    0xFA580A: "message byte",
    0xFA584A: "status in high byte",
    0xFA584C: "message byte in low byte",
    0xFA5852: "colour 0 = red",
    0xFA5862: "BUG: status word still on the stack",
    0xFA5864: "colour 0 = red",
    0xFA5874: "make the result negative (error)",
}

VARS = {
    0x0828: ("scsibuf", "l", "SCSI test write/read buffer"),
    0x082C: ("scsibuf1", "l", "SCSI test compare buffer"),
}

SHARED_VARS = {
    0x0204: ("topram", "l", "end of ST RAM (Falcon name)"),
    0x0208: ("ttramtop", "l", "end of TT RAM ($1000000 = none)"),
}
