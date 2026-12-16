# Bug hunt: ram, rom, color, keybd, audio, timer, rtc

Scope: src/ram.s, src/rom.s, src/color.s, src/keybd.s, src/audio.s,
src/timer.s, src/rtc.s (Rev 1.5; none of the findings touch a BCH2016
region except where noted). "Falcon" = reference/diagnottics from mikro
v1.12/*.S.

---

## Crashes and hangs

### R0 path returns through a lost return address
- Module / address: ram, $FA1B40 (estkfail) -> $FA1B3E (ramexit)
- Kind: crash
- Status: NEW
- Known-issues entry: new
- Falcon: fixed in Falcon (RAM.S retram pushes d5 before rts)

ramtst pops its return address into d5 at entry because it moves sp later;
only `ramdone` pushes it back. `estkfail` (no good 256-byte error-stack block
in $500-$FFF) prints R0 and branches to `retram`/`ramexit`, which ends in `rts`
without pushing d5 back. The `rts` pops whatever lies below the menu's return
address. The user sees "R0 RAM address=00001000 ...", a red screen and
"Fail", and then the CPU jumps into the weeds. It also leaves IMRB bit 6 (the
ACIA interrupt) masked.

```asm
ramtst:
	move.l	(sp)+,d5			; FA18BA  return address (sp is moved during the test)
...
	bge.w	estkfail			; FA1906
...
estkfail:
	...
	bsr.w	dsprame				; FA1B4C
	move.w	#$500,palette.w			; FA1B50  red background
	movea.l	#falmsg,a5			; FA1B56
	bra.s	retram				; FA1B5C
retram:
	bsr.w	dsppf				; FA1B36  dsppf: Pass/Fail
ramexit:
	move.w	#$2400,sr			; FA1B3A  IPL 4
	rts					; FA1B3E
```

Fix: in estkfail, `move.l d5,-(sp)` before `bra.s retram` (and
`bset #6,mfpimrb.w`).

### A failed low-RAM copy corrupts the copy length for the retry
- Module / address: ram, $FA1D9E (copyer) via $FA1930 (copylow)
- Kind: crash
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S copyer, copylow)

`copylow` saves $10-$3FF ($1F8 words) to $1000 and retries at
$1400/$1800/$1C00 if the verify fails, reusing d0 as the word count. `copyer`
overwrites d0 with a data word (`move.w (a0),d0`, upper word 0), and copyver
restores only a0/a1. The retry therefore copies an arbitrary 1-65536 words
from $10 to $1400. That is up to 128 KB, through the screen at $10000 and the
stack just below $20000 (init puts sp at $20000). Source and destination also
overlap, so the verify fails again with more R1 lines. Triggered by a bad
cell in $1000-$13FF (or unstable low RAM). Depending on the data word, the
result ranges from spurious R1 lines to a crash on copyram's `rts`.

```asm
	ori.w	#$1f8,d0			; FA192C  $1F8 words = $10-$3FF
copylow:
	bsr.w	copyver				; FA1930
	beq.s	testlow				; FA1934
	adda.l	#$400,a1			; FA1936  copy failed: try next 1K
	cmpa.l	#$2000,a1			; FA193C
	bne.s	copylow				; FA1942
...
copyer:
	move.w	#$500,palette.w			; FA1D9E
	move.w	(a0),d0				; FA1DA4  data written   <- d0 = count lost
	move.w	(a1),d1				; FA1DA6
```

Fix: reload the count inside the loop (`copylow: move.l #$1f8,d0 / bsr copyver`),
or save d0 in copyver (`movem.l d0/a0-a1`).

### Keyboard left dead after R when the low-RAM save fails
- Module / address: ram, $FA1944 (bra testmid) skipping $FA1970
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S copylow `bra.s testmid`)

ramtst masks the ACIA interrupt (IMRB bit 6) and raises IPL to 7 before the
low test. Only the end of `testlow` unmasks it. When all four copy attempts
fail, the code jumps to `testmid` and skips the `bset`. Nothing later in
ramtst, or in the menu, re-enables channel 6: only T (timen3) and K (keyres)
do. Back at the menu, no keystrokes arrive (conin waits on the interrupt-fed
buffer), so the diagnostic looks frozen unless an RS232 console is in use.

```asm
	bne.s	copylow				; FA1942
	bra.s	testmid				; FA1944  no place to save low RAM: skip low test
...
	bsr.w	chkstk				; FA196C
	bset	#6,mfpimrb.w			; FA1970  IMRB bit 6: unmask ACIA interrupt
	move.w	#$2400,sr			; FA1976  IPL 4
testmid:
```

Fix: move the `bset #6,mfpimrb.w` / `move.w #$2400,sr` pair to `testmid`
(and to ramexit).

### A full error stack leaves the blink handler on VBL, so T hangs later
- Module / address: ram, $FA1B90/$FA1B98 (tstblk) with $FA19E6/$FA1ACA; timer $FA390C (vtime)
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S tstblk, ramhi; TIMER.S vtime)

Before the high ST RAM test and the TT RAM test, ramtst installs `vblkram` (the
blinking '*') as the VBL vector. Only `tstblk` puts `vblank` back, and only
when the error stack is not full after hilo/addrtst. With 20 or more errors in
the TT RAM test, or in the high ST test on a machine without usable TT RAM,
vblkram stays installed after R returns. vblkram never clears `lcount`, and
timtst does not install its own VBL handler, so the next T test (run alone,
or later in a Q/Z sequence: R O L T) waits forever in T1. The user sees
"Testing MFP, Glue timing, Video" with a '*' blinking at row 0, column 13.

```asm
tstblk:
	bsr.w	hilo				; FA1B8C
	cmpa.l	a4,a6				; FA1B90  error stack full?
	ble.s	tstblk1				; FA1B92  -> vblvec still vblkram
	...
	move.l	#vblank,vblvec.w		; FA1BA0
...
vtime:	...
	move.b	#1,lcount.w			; FA390C  lcount = 1; VBL handler clears it
	move.w	#$2200,sr			; FA3912
vloop:	tst.b	lcount.w			; FA3916
```

Fix: in ramexit, `move.l #vblank,vblvec.w`. Better still, timtst should
install `vblank` itself.

### T1-T3 time-outs can never fire
- Module / address: timer, $FA3900-$FA39F4 (vtime, hblnk, hb1)
- Kind: hang
- Status: CONFIRMED
- Known-issues entry: timer T1-T3 $FA3900-$FA39F4
- Falcon: also in Falcon (TIMER.S vtime/hblnk; INIT.S setout)

`setout` starts timer A and sets `timout`=1. The only routine that counts
`timout` down is `timerav` ($FA155E), and nothing installs it: the timer A
vector is still `timerin` from T0, which never touches `timout`. Timer A's
channel is also disabled (`disint 13` at $FA389A). T3's `bset #5,mfpiera`
enables it but leaves IMRA bit 5 masked, so it only goes pending. Each wait
therefore ends only when the expected VBL, HBL or DE interrupt arrives. A
missing one hangs with no T1/T2/T3 message.

```asm
	moveq	#13,d0				; FA3898
	bsr.w	disint				; FA389A  timer A interrupt off
...
vloop:	tst.b	lcount.w			; FA3916
	beq.s	vb1				; FA391A
	tst.b	timout.w			; FA391C  never cleared
	bne.s	vloop				; FA3920
```

Fix: before `sync`, install `timerav` as the timer A vector and enable channel
13 (`lea timerav,a2 / moveq #13,d0 / bsr initint`); disable it at vend. Check
the 14.24 ms T1 limit against the TT's VBL period first.

### RAM video test waits for VBL forever
- Module / address: ram, $FA1D60 (newdsp)
- Kind: hang
- Status: CONFIRMED
- Known-issues entry: ram `newdsp` $FA1D60
- Falcon: also in Falcon (RAM.S newdsp)

newdsp sets `lcount`=1 and spins until the VBL handler (`vblank`, installed by
tstblk just before vidtst) clears it, with no count. A missing level-4 VBL
hangs the R test in the mid or high block.

```asm
newdsp:
	move.w	#$2200,sr			; FA1D60
	move.b	#1,lcount.w			; FA1D64
newds1:
	tst.b	lcount.w			; FA1D6A
	bne.s	newds1				; FA1D6E
```

Fix: count down a register (for example 2-3x the frame time in loop
iterations) and stack an R3 error on time-out.

### Microwire writes have no time-out
- Module / address: audio, $FA3712 (mwwrite)
- Kind: hang
- Status: CONFIRMED (audio part)
- Known-issues entry: init $FA0362, audio $FA3712
- Falcon: no counterpart (Falcon AUDIO.S mwwrite body is commented out)

Both loops poll the microwire registers with no limit. Apart from A,
`voltone` is reached from `grnsound`/`redsound`. That means every menu
pass/fail sound (gensnd) and every key release in the K test, so a dead
microwire hangs those as well (if init survived it).

```asm
mwwrite:
	move.w	#$7ff,mwmask.w			; FA3712
	move.w	d0,mwdata.w			; FA3718
mwwait1:
	tst.w	mwdata.w			; FA371C
	bne.s	mwwait1				; FA3720
mwwait2:
	cmpi.w	#$7ff,mwmask.w			; FA3722
	bne.s	mwwait2				; FA3728
```

Fix: bound both loops with a counter and give up silently (or set a flag the A
test reports).

### A second bus error in T5/T6 halts the machine; T5 message printed twice
- Module / address: timer, $FA3C62 (bustst), $FA3B56; init $FA0444 (be_tst)
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon for the re-arm problem (INIT.S be_tst); Falcon bustst does not set a6 at all

`be_tst` restores `busvec` to `excep2` on its first call. timtst sets
`busvec=be_tst` once for both T5 and T6. If T5 bus-errors, T6 then runs under
`excep2`. A T6 bus error goes to the generic handler, which reruns the faulted
cycle, faults again and halts after the second report, instead of printing
"T6 1772 Bus Test". Also, be_tst resumes at `busret` with the `jsr (a0)` return
address (= busret) still on the stack. So busret runs twice and "T5 PSG Bus
Test" is printed twice before control returns.

```asm
	move.l	#be_tst,busvec.w		; FA3B56  armed once for T5 and T6
	...
	bsr.w	bustst				; FA3B70  T5
	...
	bsr.w	bustst				; FA3B86  T6  (busvec = excep2 if T5 faulted)
bustst:
	movea.l	#busret,a6			; FA3C6C
	clr.l	d7				; FA3C72
	jsr	(a0)				; FA3C7A
busret:
	tst.w	d7				; FA3C7C
	...
	rts					; FA3C8C
be_tst:
	move.l	#excep2,busvec.w		; FA0444
```

Fix: in bustst, `move.l #be_tst,busvec.w` before the jsr, and point a6 at a
stub that drops the jsr return address (`addq.l #4,sp`) before falling into
busret.

### RTC test hangs if timer A does not tick, with NVRAM and clock left overwritten
- Module / address: rtc, $FA45CA (wait1s)
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RTC.S wait1s)

`wait1s` spins until the timer A ISR increments `tim_ah`, with no limit. It
needs MFP timer A, the timer A vector/enable and IPL < 6 (rtctst does not set
IPL). The RAM part runs before the first wait1s and leaves NVRAM cells 14-63
holding test patterns. The time is set to 1999/1989 dates. `resrtc` only runs
at the end, so a hang here leaves the user's NVRAM settings and clock
destroyed when they reset.

```asm
wait1s:
	clr.b	tim_ah.w			; FA45CA
wt1s:
	cmpi.b	#0,tim_ah.w			; FA45CE
	beq.s	wt1s				; FA45D4
```

Fix: bound the loop (for example a dbra count of several seconds); on time-out,
flag a timer error, call resrtc and quit. Also set `move.w #$2400,sr` at
rtctst entry (the Falcon does).

---

## False fails

### 64K-boundary test overlaps the stack at $1FFxx
- Module / address: ram, $FA19A8 (sp=$20000), $FA1A14-$FA1A5E (bound/bound1)
- Kind: false-fail
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S restores the saved sp, which init also put at ~$20000)

After the mid test sp is set to $20000. The boundary test writes block number 1
into $1FF00-$1FFFF and verifies it after writing all blocks. Any push in
between lands in that range:
- The `bsr stacker` for a real error in block 0, or earlier in block 1, writes
  $00FA1A44 at $1FFFC. That adds two phantom R3 errors at $1FFFC/$1FFFE (data
  $00FA and $1A44 instead of $0001).
- Any interrupt taken in the window also lands there: SR=$2400, so the MFP
  ACIA (unmasked at $FA1970) and other level 5/6 sources can still interrupt.
  An IKBD byte (key, joystick) pushes an exception frame at $1FFF8 plus the
  ISR's saves, giving phantom R3 errors on good RAM.

```asm
	movea.l	#$20000,sp			; FA19A8
...
bound:	move.w	d0,(a0)+			; FA1A14  writes $1FF00-$1FFFF (=1)
...
bound1:	cmp.w	(a0)+,d0			; FA1A34
	beq.s	boundok				; FA1A36
	suba.l	#2,a0				; FA1A38
	move.w	(a0),d1				; FA1A3E
	bsr.w	stacker				; FA1A40  pushes into $1FFFC
```

Fix: run the boundary test with sp in tested low memory, for example
`movea.l #$500,sp` as in the mid test, and at IPL 7 (`move.w #$2700,sr`)
around bound/bound1.

### Wait states left off after a failed ROM timing test
- Module / address: timer, $FA3C22 (cksfail), $FA3C2E (wsfail)
- Kind: false-fail
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart (TT-only ROM timing test)

The ROM timing test sets bit 7 of `$FF8001` (wait states off). Only the
success path clears it again ($FA3BFE). On "checksums do not match" (ROM reads
unreliable without wait states) and "wait states never turned off", it jumps
to `timen1` with the bit still set. TOS ROM reads stay at the faulty timing
until reset, so a later O test, for example in the next Q/Z cycle, can report
CRC mismatches that the ROMs don't have. If the same setting affects the
cartridge port, the diagnostic itself may crash. That part is SUSPECTED; it
would be settled by forcing cksfail on a real TT.

```asm
	move.w	mconfig.w,d0			; FA3BAA
	bset	#7,d0				; FA3BAE
	move.w	d0,mconfig.w			; FA3BB2
	...
	bne.w	cksfail				; FA3BD6  bit 7 still set
	...
	bge.w	wsfail				; FA3BFA  bit 7 still set
	move.w	mconfig.w,d0			; FA3BFE  only the pass path restores
	bclr	#7,d0				; FA3C02
	move.w	d0,mconfig.w			; FA3C06
```

Fix: restore bit 7 at `timen1`/`cksfail`/`wsfail` (move the bclr block into a
common exit).

### T4 reads the video counter non-atomically
- Module / address: timer, $FA3AD0-$FA3AD4 (dsplin)
- Kind: false-fail
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: fixed in Falcon (TIMER.S dsplin adds 7 NOPs; RWS note "needed to avoid reading the counter at a critical time (lo near $FF)")

`movep.w 2(a2),d4` reads $FF8207 (mid) and then $FF8209 (low) of a running
counter. If the low byte wraps between the two cycles, the value is 256 too
low. The window check `count < scrsta` then fails with a T4 error on good
hardware. The read phase relative to DE is nearly fixed, so whether a TT ever
hits the wrap depends on that phase. Settle: run T in a loop on a TT, or log
the low byte read.

```asm
	move.b	(a2),d4				; FA3AD0
	swap	d4				; FA3AD2
	movep.w	2(a2),d4			; FA3AD4  mid then low: not atomic
	...
	cmp.l	scrsta.w,d4			; FA3ADC
	blt.s	memcntl				; FA3AE0
```

Fix: read mid/low twice and retry until two reads agree.

---

## False passes and wrong results

### T4 skipped for 8 MB+ ST RAM, runs off its table for 4-8 MB
- Module / address: timer, $FA3A5C (vert)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart (Falcon compares byte $204 with bgt and ends its table with $8000)

The loop ends when the next base's bits 23-16 are `>=` byte $205 (the top of ST
RAM, bits 23-16), using a signed byte compare. With topram >= $800000 (8 or
10 MB ST RAM) byte $205 is >= $80, i.e. negative, so the first entry already
ends T4. The video counter test is skipped silently and T passes. With
$400000 < topram < $800000, every vadtbl entry (the last is $40) is below the
top. The loop then reads past the 15-entry table into dma.s's data at $FACEA2
($0000, $1000, $0000, $1800, ...), using screen bases such as $000000, and
stops at an unpredictable entry.

```asm
	move.w	(a6,d0.w),d1			; FA3A54
	move.w	d1,d7				; FA3A58
	lsr.w	#8,d7				; FA3A5A
	cmp.b	topramhi.w,d7			; FA3A5C
	bge.w	vcend				; FA3A60  signed
```

Fix: `bcc.w vcend` (unsigned), and add a terminating entry ($FFFF) to vadtbl
that is checked explicitly.

### Copy-verify failures never set the error flag
- Module / address: ram, $FA1D9E (copyer); callers $FA1930, $FA1968, $FA1ABC
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S copyer)

`copyer` prints R1 and turns the background red, but it does not set
`erflg0` (only `stacker` does). Low-RAM save failures, low-RAM restore
failures (whose result is ignored) and a dead TT RAM quick copy therefore
leave erflg0 clear:
- ST RAM: the line shows "Pass" under an R1 error on a red screen.
- TT RAM: the copy failure branches to ramexit with no Pass/Fail line.
- Callers that test erflg0 see no error. In Q/Z, chkred catches the red
  background.

```asm
copyer:
	move.w	#$500,palette.w			; FA1D9E
	...
	bsr.w	dsprame				; FA1DAC
	movem.l	(sp)+,a0-a1			; FA1DB0
	andi.w	#$fffb,sr			; FA1DB4  Z=0, erflg0 untouched
```

Fix: `bset #0,erflg0.w` in copyer; print Fail on the TT RAM early exit.

### TT RAM line shows Fail for ST RAM errors
- Module / address: ram, $FA1B24
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart

erflg0 is not cleared between the ST and TT RAM parts. When ST RAM failed,
the TT RAM line also prints "Fail at cycle" even if TT RAM had no error.

```asm
	move.b	erflg0.w,erflg1.w		; FA1A7E  erflg1 = erflg0
	...
	tst.b	erflg0.w			; FA1B24  any error (ST or TT)?
	beq.s	retram				; FA1B28
```

Fix: `clr.b erflg0.w` after the ST Pass/Fail (erflg1 already keeps the ST
result) and `or.b erflg1.w,erflg0.w` before ramexit.

### Low-RAM test range carried over from Falcon's 1 KB error-stack blocks
- Module / address: ram, $FA194E-$FA1950 (testlow)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart (Falcon blocks are es_size = 1 KB, so a6-$400 is the block bottom)

The end of the low test is `a6-$400`, where a6 is the top of a 256-byte block.
In the normal case (block $500, a6=$600), only $10-$1FF is tested, so
$200-$3FF is saved and restored but never tested. If blocks $500-$7FF are bad
and the stack lands at $800 or above, the range grows past $3FF into the live,
unsaved variables at $400-$4FF. Those include the keyboard I/O record at $466
and erflg0 at $4A6. erflg0 ends up holding an address pattern (forced Fail),
and the corrupted $466 record is used by the ACIA ISR as soon as IMRB bit 6 is
unmasked at $FA1970.

```asm
testlow:
	movea.l	a1,a5				; FA1946
	movea.l	#$10,a0				; FA1948
	movea.l	a6,a1				; FA194E  end = top of error stack - $400
	suba.l	#$400,a1			; FA1950
	bsr.w	tstblk				; FA1956
```

Fix: test to a fixed $400 (the saved range): `movea.l #$400,a1`.

### "Multiple-test mode" check reads the autoky bit
- Module / address: ram, $FA19CE
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S `btst #7,consol ;continuous mode?`)

consol bit 7 is `autoky`, which C, K, A and H set on exit. The multi-test flags
are bits 4/5 (3 for Q/Z). In a typed sequence such as "CR" or "KR", bit 7 is
still set when R runs. If a key is pending after the mid test, R jumps to
`ramdone`, which skips the high RAM and 64K tests, and prints Pass. In a
genuine multi-test run without bit 7, the intended early exit never happens.

```asm
	btst	#7,consol.w			; FA19CE
	beq.s	ramhi				; FA19D4
	bsr.w	constat				; FA19D6
	tst.b	d0				; FA19DA
	bne.w	ramdone				; FA19DC
```

Fix: test the multi-test bits (`move.b consol.w,d0 / andi.b #$38,d0 / beq.s ramhi`).

### 64K-boundary errors reported as R3; R4 unreachable
- Module / address: ram, $FA1A06
- Kind: wrong-display
- Status: CONFIRMED
- Known-issues entry: ram $FA1A06
- Falcon: fixed in Falcon (RAM.S `move.w #4,d7`)

d7 = 3 for the boundary test, the same code as the video-block test, so
dsprame's R4 branch (err14) is never reached.

```asm
	move.w	#3,d7				; FA1A06
```

Fix: `move.w #4,d7`.

### TT RAM: no aliasing check above A15 (description corrected)
- Module / address: ram, $FA1BA8 (tstblk), $FA1C1A (addrtst)
- Kind: false-pass
- Status: CORRECTED
- Known-issues entry: ram "Only TT RAM gets the R1/R2 patterns, and aliasing above A16 is not detected"
- Falcon: no counterpart (no TT RAM)

The known-issues entry has it backwards. ST RAM gets R1 (hilo), R2
(addrtst), R3 (vidtst) and the 64K test; TT RAM gets only R1 and R2. addrtst
writes only address bits A1-A15 (`move.w a0,(a0)+`) and hilo is
address-independent. A TT RAM bank whose high address lines (A16 and up)
alias therefore passes completely. ST RAM aliasing above A15 is caught by the
64K test.

```asm
	cmpa.l	#$1000000,a0			; FA1BA8  TT RAM: no video test
	beq.s	tstblk1				; FA1BAE
...
wrtaddr:
	move.w	a0,(a0)+			; FA1C1A  low word only
```

Fix: run the boundary test over TT RAM as well (with TT RAM limits), or write a
long address (`move.l a0,(a0)+`) in addrtst.

### Rev 1.5 MB printer wrong for 20 MB or more
- Module / address: ram, $FA1B70-$FA1B74 (dspramsz, `.else` branch)
- Kind: wrong-display
- Status: CONFIRMED
- Known-issues entry: ram / menu (Rev 1.5) dspdec
- Falcon: no counterpart (size-message table)

`dspdec` prints '1' plus the low nibble of (n-10) for n >= 10, so 20 shows as
"1A" and 32 as "16". Rev 1.6 replaces the call (bchttmb).

```asm
	swap	d1				; FA1B70
	lsr.w	#4,d1				; FA1B72
	bsr.w	dspdec				; FA1B74  0-19 only
```

Fix: as Rev 1.6.

### R3 address off by one word in the upper half of a video block
- Module / address: ram, $FA1D4A (cmpbk6)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S cmpbk6)

The upper 16 KB is verified with `move.w -(a0),d1`, so a0 already points at the
bad word. cmpbk6 adds 2 before stacking, which reports the next word's
address. The data and bad bits are correct.

```asm
cmpbk3:	move.w	-(a0),d1			; FA1D24
	cmp.w	d0,d1				; FA1D26
	bne.s	cmpbk6				; FA1D28
...
cmpbk6:	adda.l	#2,a0				; FA1D4A
	bsr.w	stacker				; FA1D50
```

Fix: drop the `adda`/`suba` pair in cmpbk6.

### Copy-verify R1 reports the word after the bad one
- Module / address: ram, $FA1D8C/$FA1DA4 (copyv1, copyer)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RAM.S copyer)

`cmpm.w (a0)+,(a1)+` post-increments both pointers before the `bne`. copyer
then reports the address of the next word, with its source and destination
data, which usually match ("bad bits:" empty).

```asm
copyv1:	cmpm.w	(a0)+,(a1)+			; FA1D8C
	bne.s	copyer				; FA1D8E
...
copyer:	...
	move.w	(a0),d0				; FA1DA4  next word
	move.w	(a1),d1				; FA1DA6
	movea.l	a1,a0				; FA1DA8
```

Fix: `move.w -(a0),d0 / move.w -(a1),d1` in copyer.

### RTC interrupt handler reads register B instead of C
- Module / address: rtc, $FA4638 (rtcint)
- Kind: false-pass
- Status: CONFIRMED
- Known-issues entry: rtc `rtcint` $FA4638
- Falcon: no counterpart (Falcon RTC.S rtcint_tst is commented out)

Nothing ever reads register C, so PF/AF/UF stay set and IRQ stays asserted
while the matching enable bit is on. A new falling edge only comes from
`settime` writing B=$82 (enables off) and the test re-enabling one source.
Because the flags are sticky, each sub-test sees its flag already set and
interrupts as soon as B is written, not within the 1.005 s window. PF is
left over from timdat (500 ms rate), AF from the alarm match during the PIE
sub-test's wait, and UF from any earlier update. The window is therefore not
really tested.

```asm
rtcint:
	move.l	d0,-(sp)			; FA4638
	move.b	#1,intflg.w			; FA463A
	move.b	#$b,rtcadd.l			; FA4640  register B (not C)
	move.b	rtcdat.l,d0			; FA4648
```

Fix: select $0C in rtcint, and read C once before each sub-test to clear stale
flags.

### RTC test leaves regs A/B changed; TOS clock then counts in BCD
- Module / address: rtc, $FA4608 (resrtc), $FA4402 (last B write)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (RTC.S resrtc restores time + NVRAM only)

savrtc/resrtc cover time registers 0,2,4,6-9 and NVRAM 14-63, not A/B. The
test ends with A=$2F and B=$12 (BCD, 24 h, UIE on, SQWE off). TT TOS runs the
RTC in binary mode: Settime writes B=%00001110 (DM=1, SQWE), per BIOS CLOCK.S.
It writes B only in Settime. After the L test, the restored binary time is
therefore incremented as BCD and TOS shows a wrong time until the time is set
again. The restored time is also the time at test start, so the test duration
is lost.

```asm
	move.b	d0,2(a0)			; FA4402  last pass: B = $12
...
resrtc:
	lea.l	rtcreg.l,a1			; FA4608  regs 0,2,4,6,7,8,9 only
```

Fix: save A and B in savrtc (read B first) and write them back last in resrtc.

### Break tone clobbers d2: released keys are never redrawn
- Module / address: keybd, $FA2A3A-$FA2A44; audio $FA365E (grnsound)
- Kind: wrong-display
- Status: CONFIRMED
- Known-issues entry: keybd / audio $FA363A
- Falcon: fixed in Falcon (KEYBD.S break path has no grnsound and redraws the key)

grnsound does `moveq #0,d2`, so `dspkey` is called with scan code 0, whose
keypos entry is 0, and draws nothing. Every key ever pressed stays in normal
video. A key that sticks closed looks the same as one that was released, which
undermines the stuck-key part of the visual test. Each release also costs 101
`wait` calls of beep.

```asm
	move.b	(a0)+,d2			; FA2A20  break code
	...
	bsr.w	grnsound			; FA2A3A  d2 := 0
	bset	#4,v_stat_0.w			; FA2A3E
	bsr.w	dspkey				; FA2A44
...
grnsound:	...
	moveq	#0,d2				; FA365E
```

Fix: `move.w d2,-(sp) / bsr grnsound / move.w (sp)+,d2`.

### usrom never set: U.S. layout header only by accident
- Module / address: keybd, $FA2998-$FA29A0
- Kind: wrong-display
- Status: CONFIRMED
- Known-issues entry: keybd $FA29A0
- Falcon: fixed in Falcon (KEYBD.S `move.b #$ff,usrom ;assume U.S.`)

Only `clr.b usrom` exists, so a U.S. TOS gets "European keyboard (U.K.
keytops shown)" unless $29A happened to be non-zero. The only other use of
usrom is the '#'/'\' substitution in dspkey, which never fires anyway (next
entry). In practice the header text is the only visible effect.

```asm
	tst.b	$e0001d.l			; FA2998
	beq.s	kbegin				; FA299E
	clr.b	usrom.w				; FA29A0
```

Fix: `st usrom.w` before the `tst.b`.

### European key legends never shown: dspkey compares a scaled index
- Module / address: keybd, $FA2C88/$FA2C8E (dspkey)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (KEYBD.S dspkey `cmpi #$2b00,d2`)

At this point d2 = scan code x 2 (at most $E4), so it can never equal $2B00 or
$6000. On non-U.S. layouts, key $2B shows '\' instead of '#', and the ISO key
$60 shows a blank instead of '\'.

```asm
	lsl.b	#1,d2				; FA2C64  word index
	...
	cmpi.w	#$2b00,d2			; FA2C88
	beq.s	dspkey2				; FA2C8C
	cmpi.w	#$6000,d2			; FA2C8E
	beq.s	dspkey3				; FA2C92
```

Fix: `cmpi.w #$2b*2,d2` and `cmpi.w #$60*2,d2`.

### Stuck-key check may run before the break codes arrive
- Module / address: keybd, $FA2D2E (gotstat)
- Kind: false-pass
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: also in Falcon (KEYBD.S keyres)

`brkcod` is tested immediately after the completion code is read. If the IKBD
sends stuck-key break codes after the $F0 (as its reset documentation
describes), they have not arrived yet, so K0 is not reported. Settle: hold a
key during K on a real TT and log the byte order.

```asm
gotstat:
	bsr.w	conin				; FA2D1C
	...
	cmpi.b	#$f0,brkcod.w			; FA2D2E
	blt.w	stuck				; FA2D34
```

Fix: after the completion code, wait some milliseconds (timer-based) for
break codes before checking brkcod.

### Mouse arrows show the previous packet and drop out after 5 loop passes
- Module / address: keybd, $FA2AEC-$FA2B8A (chkmouse), $FA2B94
- Kind: cosmetic
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: also in Falcon (KEYBD.S chkmouse, timflg 5)

The ACIA ISR sets `rmb` on the mouse header byte. The tight loop sees it
before dx/dy arrive (about 1.3 ms per byte), uses the stale jstat0/1 values
and clears them. Each packet's motion is therefore shown only when the next
packet arrives, and a single packet shows no arrow. The hold count of 5 loop
passes is microseconds, so arrows flicker at best. Settle: move the mouse
during K on a TT.

```asm
	tst.b	rmb.w				; FA2AEC
	...
	clr.b	jstat0.w			; FA2B4E
	...
	move.b	#5,timflg.w			; FA2B84  5 passes of the polling loop
```

Fix: process the packet when the ISR finishes it (kindex reaches 0), and time
the hold with the VBL.

### Pass sound leaves PSG channel A playing
- Module / address: audio, $FA363A-$FA3678 (grnsound)
- Kind: cosmetic
- Status: SUSPECTED (the code path is certain; what is audible is not)
- Known-issues entry: new
- Falcon: also in Falcon (AUDIO.S grnsound)

grnsound starts channel A at 100 Hz, amplitude 15, with the LMC1992 mix set to
PSG+DMA. It ends with `nospeak` (PSG port A bit 6 := 1) and never with
`sndoff`. The menu also calls only nospeak. The tone keeps running until the
next sndoff (a K click, the A test). If bit 6 only gates the internal
speaker, the external audio outputs hum at 100 Hz after every green result.
Settle: listen to the TT audio-out after a Pass.

```asm
	bsr.w	nxtsound1			; FA3664  channel A, amplitude 15
	...
	bsr.w	nospeak				; FA3674
	rts					; FA3678
```

Fix: `bsr sndoff` before nospeak.

### Time-out branch reads absolute $1E instead of TADR
- Module / address: audio, $FA3804
- Kind: cosmetic
- Status: CONFIRMED
- Known-issues entry: audio $FA3804
- Falcon: also in Falcon (AUDIO.S `move.b tadr,d6`)

The low byte of d6 comes from vector memory ($1E, inside the TRAPV vector).
The computed "cycles not played" goes to d0, which the closing movem restores.
Only the CCR survives, and it is Z=0 unless the garbage arithmetic gives
exactly 0, so the time-out is still reported in practice.

```asm
	move.b	$1e.w,d6			; FA3804
```

Fix: `move.b mfptadr.w,d6` (or drop the dead computation).

### Colour screen 1: shifter at $20000, bars drawn at $30000 (impact corrected)
- Module / address: color, $FA2372 (v_bas_h=2), $FA24F2 (colbars at $30000)
- Kind: cosmetic
- Status: CORRECTED
- Known-issues entry: color $FA2508 / $FA2372
- Falcon: also in Falcon in effect (COLOR.S draws and shows $20000, but chblank also writes all 16 registers)

The address mismatch is real, but nothing visible depends on it. chblank (the
timer B handler) writes the same colour into all 16 palette registers on every
event, up to line 68, and then leaves them all equal (coltb0 word 68 = $000).
colvbl switches the TT bank, and each bank's 16 entries were last set to equal
values too. A 4-plane bitmap shown through 16 identical registers looks the
same whatever it contains, so screen 1 shows the ramps and then black either
way. The bar drawing is dead work on both machines.

```asm
	bsr.w	colbars				; FA22FE  draws at $30000
	...
	move.b	#2,v_bas_h.w			; FA2372  shows $020000
...
	move.l	d1,-(a0)			; FA26FC  same colour into 15..0
```

Fix: to show bars, point the shifter at $30000 and write only some palette
entries per line in chblank. Otherwise drop colbars.

### resdsp does not wait for VBL (word write to a byte flag)
- Module / address: color, $FA24AC (resdsp)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (COLOR.S resdsp `move #1,lcount`)

`move.w #1,lcount.w` writes $00 to lcount ($29E) and $01 to the unused $29F.
The `cmpi.b #0,lcount` wait exits at once, so mode, base and palette are
restored mid-frame, which can cause a one-frame glitch. d6 is also clobbered
(not in the movem list).

```asm
	move.w	#1,lcount.w			; FA24AC
	...
resds0:	cmpi.b	#0,lcount.w			; FA24B8
	bne.s	resds0				; FA24BE
```

Fix: `move.b #1,lcount.w`.

### Colour test saves/restores $FF820C instead of v_bas_l $FF820D
- Module / address: color, $FA237C, $FA2484, $FA24D2
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: fixed in Falcon (COLOR.S uses v_bas_l)

The low byte of the video base is never saved, cleared or restored. The menu
screen is at $010000 (low byte 0), so there is no visible effect on a TT.

```asm
	clr.b	v_bas_lw.w			; FA237C  $FFFF820C
	move.b	v_bas_lw.w,d0			; FA2484
	move.b	v_bas_svl.w,v_bas_lw.w		; FA24D2
```

Fix: use $FFFF820D.

### ROM size compare uses a stale loop count
- Module / address: rom, $FA1F1C (romcmp)
- Kind: cosmetic
- Status: CONFIRMED (harmless in practice)
- Known-issues entry: rom $FA1F1C
- Falcon: no counterpart (Falcon ROM.S has no size detection; fixed 256 KB)

d0 is still country x 4 from dspvers, so country x 4 + 1 longs are compared.
The first long ($E00000 vs $E40000) already tells a 512 KB TOS (always the
case on a TT) from a mirrored 256 KB one, so the result is right.

```asm
romcmp:	cmpm.l	(a0)+,(a1)+			; FA1F16
	bne.w	isrom512			; FA1F18
	dbra	d0,romcmp			; FA1F1C
```

Fix: `move.w #$ff,d0` before romcmp.

### TOS version shown without its middle digit
- Module / address: rom, $FA221C-$FA2236 (dspvers)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: fixed in Falcon (ROM.S dspvers prints high byte, `lsr #4`, low nibble)

Only the low nibble of each version byte is printed: $0306 shows as "3.6"
and $0301 as "3.1", so 3.01 cannot be told from 3.10.

```asm
	move.w	$e00002.l,d1			; FA221C
	lsr.w	#8,d1				; FA2222
	bsr.w	dspasc				; FA2224
	...
	move.w	$e00002.l,d1			; FA2230
	bsr.w	dspasc				; FA2236
```

Fix: print `(d1>>4)&$F` before the last digit, as the Falcon does.

---

## Dead code

### Colour test has no monochrome check
- Module / address: color, $FAC189 (nocolor)
- Kind: dead-code
- Status: NEW
- Known-issues entry: new
- Falcon: fixed in Falcon (COLOR.S checks v_shf_mod and prints nocolor)

The "No color--Monochrome monitor" string is never referenced. On a mono
monitor, C still switches to ST low, ST medium and TT low.

```asm
nocolor:
	dc.b	'No color--Monochrome monitor',0 ; FAC189
```

Fix: test GPIP bit 7 / shift mode at colortst entry as the Falcon does.

### Unreferenced ROM-test data
- Module / address: rom, $FA2290 ('Nu' = rts), $FAC0CB (palmsg), $FAC0D1 (ntscms), $FAC175 (future)
- Kind: dead-code
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart

An unreachable `rts` sits between d_dsp and chksum. The PAL/NTSC and "New
version number" strings are never printed.

---

## Summary

| # | Module / address | Kind | Status | Title |
|---|---|---|---|---|
| 1 | ram $FA1B40 | crash | NEW | R0 path returns through lost return address |
| 2 | ram $FA1D9E/$FA1930 | crash | NEW | Failed low-RAM copy corrupts retry length |
| 3 | ram $FA1944 | hang | NEW | Keyboard IRQ left masked when low save fails |
| 4 | ram $FA1B90 / timer $FA390C | hang | NEW | Full error stack leaves vblkram; T1 hangs later |
| 5 | timer $FA3900-$FA39F4 | hang | CONFIRMED | T1-T3 time-outs never fire |
| 6 | ram $FA1D60 | hang | CONFIRMED | newdsp VBL wait without time-out |
| 7 | audio $FA3712 | hang | CONFIRMED | Microwire waits without time-out |
| 8 | timer $FA3C62 / init $FA0444 | hang | NEW | T6 bus error after T5 halts; T5 printed twice |
| 9 | rtc $FA45CA | hang | NEW | wait1s without time-out, NVRAM/clock left trashed |
| 10 | ram $FA19A8/$FA1A40 | false-fail | NEW | 64K test overlaps stack at $1FFxx |
| 11 | timer $FA3C22/$FA3C2E | false-fail | NEW | Wait states left off after ROM-timing failure |
| 12 | timer $FA3AD4 | false-fail | SUSPECTED | Non-atomic video counter read |
| 13 | timer $FA3A5C | false-pass | NEW | T4 skipped >= 8 MB, overruns table 4-8 MB |
| 14 | ram $FA1D9E | false-pass | NEW | Copy-verify failures don't set erflg0 |
| 15 | ram $FA1B24 | wrong-display | NEW | TT RAM Fail on ST errors |
| 16 | ram $FA194E | false-pass | NEW | Low test range a6-$400 (Falcon 1 KB blocks) |
| 17 | ram $FA19CE | false-pass | NEW | Multi-test check reads autoky bit 7 |
| 18 | ram $FA1A06 | wrong-display | CONFIRMED | 64K errors as R3, R4 unreachable |
| 19 | ram $FA1BA8/$FA1C1A | false-pass | CORRECTED | TT RAM only R1/R2; no A16+ alias check |
| 20 | ram $FA1B74 (1.5) | wrong-display | CONFIRMED | dspdec 0-19 for MB count |
| 21 | ram $FA1D4A | wrong-display | NEW | R3 upper-half address +2 |
| 22 | ram $FA1DA4 | wrong-display | NEW | Copy-verify R1 reports next word |
| 23 | rtc $FA4638 | false-pass | CONFIRMED | rtcint reads B not C; sticky flags |
| 24 | rtc $FA4608 | wrong-display | NEW | Regs A/B not restored; TOS clock in BCD |
| 25 | keybd $FA2A3A | wrong-display | CONFIRMED | Break tone clobbers d2 |
| 26 | keybd $FA29A0 | wrong-display | CONFIRMED | usrom never set |
| 27 | keybd $FA2C88 | wrong-display | NEW | '#'/'\' compare against scaled index |
| 28 | keybd $FA2D2E | false-pass | SUSPECTED | Stuck-key check before break codes arrive |
| 29 | keybd $FA2AEC | cosmetic | SUSPECTED | Mouse arrows lag one packet / flicker |
| 30 | audio $FA363A | cosmetic | SUSPECTED | Pass sound leaves channel A playing |
| 31 | audio $FA3804 | cosmetic | CONFIRMED | Reads $1E instead of TADR |
| 32 | color $FA2372 | cosmetic | CORRECTED | Screen 1 address mismatch has no visible effect |
| 33 | color $FA24AC | cosmetic | NEW | resdsp VBL wait never waits |
| 34 | color $FA237C | cosmetic | NEW | $FF820C used instead of v_bas_l |
| 35 | rom $FA1F1C | cosmetic | CONFIRMED | Stale ROM-size loop count (harmless) |
| 36 | rom $FA221C | cosmetic | NEW | Version middle digit dropped |
| 37 | color $FAC189 | dead-code | NEW | No mono check; nocolor unused |
| 38 | rom $FA2290 etc. | dead-code | NEW | Unused rts/PAL/NTSC/future strings |
