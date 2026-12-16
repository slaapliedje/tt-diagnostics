# Bug hunt: hflop.s, dma.s, joy.s, hires.s

Note on flags, used by several findings below: `dspmsg` ($FA474E) leaves its
loop on `cmp.b #0,d1 / beq` and restores registers with `movem`, which does
not touch the CCR. So **every `bsr dspmsg` returns with Z=1 (EQ)**. Also,
`flopini` exits through `flopok` ($FA70E0), which does `clr.w curr_err`
whenever the restore works.

---

### Quick Test random-track retry never ends (the 3-try limit does not work)
- Module / address: hflop, $FA6710-$FA6740 (tstrnd)
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S tstrnd, `sub.b #1,tempb / bne.s tstrnd`)

`tstrnd` loads `tempb = 3` as an attempt counter. When the format fails, the
retry branch goes back to `tstrnd` itself, which sets `tempb` to 3 again.
The counter therefore never gets below 2, and the loop only ends when a
format succeeds. When every format attempt fails, the Quick Test (and the
whole Q/Z sequence in auto mode) loops forever. Each failure prints a format
error, and the test never checks for ESC. This happens once tracks 0, 1 and 79
have passed, for example when the disk is pulled or write-protected during the
test, or when the drive starts failing. A failure here also goes through
`set_err`, so the drive would have been reported as failed anyway.

```asm
tstrnd:
	move.b	#3,tempb.w			; FA6710  number of attempts
	move.b	mfptadr.w,d0			; FA6716
	...
	bsr.w	fmt_trk				; FA6732  format
	tst.w	d0				; FA6736
	beq.s	trnd1				; FA6738
	subi.b	#1,tempb.w			; FA673A  bad: try another track
	bne.s	tstrnd				; FA6740  -> resets tempb to 3
```

Fix: put a label after the `move.b #3,tempb.w` and branch to it
(`bne.s tstrnd1`). After three failures, go to `rnd_fal` instead of falling into
`trnd1`.

---

### Exerciser reports false "F6 Read compare error" on every track it marked bad
- Module / address: hflop, $FA6A62 (rd_trk), $FA6058-$FA6070 (rdt4)
- Kind: false-fail
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S rd_trk `rdtk1`, rdt4)

The exerciser first formats every track. `fmt_trk` sets `badtrack[trk+80*side]
= $FF` for any track whose format verify failed, including the "only one bad
sector, still passes" case. `wrt_trk` then skips that track. `rd_trk` also skips
it, but it does so by jumping to `rd_pas`, which returns d0=0 and EQ without
reading anything. The exerciser's `beq rdt1` then runs `cmpdata` against
`rbuf`, which still holds the previous track. The track byte (byte 1 of each
sector) never matches. Each skipped track therefore prints 9 "F6 Read compare
error" lines (one per sector), sets erflg0 and turns the screen red, on every
pass, even though the track was already reported at format time.

```asm
	tst.b	(a2,d2.w)			; FA6A62  bad track? skip it (give a pass)
	bne.s	rd_pas				; FA6A66
...
rd_pas:
	clr.l	d0				; FA6AB8
...
	bsr.w	rd_trk				; FA6058
	beq.s	rdt1				; FA605C  -> cmpdata on stale rbuf
```

Fix: in `rdt4`, skip `cmpdata` when the track is bad, for example by
re-testing `badtrack` before `bsr cmpdata`. Another option is to have `rd_trk`
return a distinct "skipped" code.

---

### Exerciser: a hard read error counts as a good read; the 20-error stop is dead code
- Module / address: hflop, $FA6AA0-$FA6AAE (rd_trk hard-error exit), $FA6058-$FA606C (rdt4)
- Kind: wrong-display / dead-code
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S rd_trk `rdtk4`, rdt4)

On the second failure, `rd_trk` returns with `bsr dspmsg / rts`. d0 holds the
error, but the flags come from `dspmsg`, which always returns EQ. `rdt4` tests
the flags (`beq rdt1`) rather than d0. The hard error is therefore treated as a
good read: `cmpdata` runs on a partly-read buffer and prints a burst of F6
lines on top of the "Hard error". The `rd_err >= 20 → pause` branch
($FA605E-$FA606C) can never be reached, so the exerciser never stops on
excessive read errors. The other `rd_trk` callers use `tst.w d0` and are not
affected.

```asm
	bsr.w	set_err				; FA6AA0
	lea.l	harder.l,a5			; FA6AA4  'Hard error'
	bsr.w	dspmsg				; FA6AAA
	rts					; FA6AAE  Z=1 from dspmsg
...
	bsr.w	rd_trk				; FA6058
	beq.s	rdt1				; FA605C
	cmpi.w	#$14,rd_err.w			; FA605E  unreachable
```

Fix: in `rdt4`, `bsr rd_trk / tst.w d0 / beq.s rdt1`. If the branch is made
live, its target `rdt41` ($FA6040) restarts the side from the first track, so
it should go to the next track instead.

---

### Interchange test always fails when drive A is flagged high density
- Module / address: hflop, $FA705E-$FA7086 (floplock), $FA5D0C-$FA5DE6 (flptst3)
- Kind: false-fail
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart (TT-only test; Falcon has no drive B)

`floplock` sets the FDC clock on every operation: $FFFF860E = 3 (16 MHz, HD)
when fdev=0 and driva bit 6 is set, and 0 (DD) for drive B. The interchange
test formats and writes 9 sectors on A at the HD data rate and on B at the DD
rate, swaps the disks, and reads each disk in the other drive. Each drive then
reads at the other data rate, so the reads fail ("Error reading", red).
driva bit 6 is set by `chkflp` (an HD disk was in A at the first Quick Test) or
by Install '3'. It is never cleared until the next probe. Any later test on A
with a DD disk also runs at 500 kbit/s.

```asm
	tst.w	fdev.w				; FA7062  drive B is always DD
	bne.w	flplock1			; FA7066
	btst	#6,driva.w			; FA706A  drive A high density?
	beq.s	flplock1			; FA7070
	move.w	#3,fdcdens.w			; FA7072  16 MHz FDC clock + HD mode
```

Fix: in `flptst3`, force DD on both drives, for example by saving driva and
doing `bclr #6,driva.w` for the duration of the test.

---

### Compare errors on drive B: the drive B line still says "Pass"; cmpdata returns EQ after mismatches
- Module / address: hflop, $FA68E8 and $FA693C-$FA6944 (cmpdata); $FA5AF6-$FA5B0A (flptst1)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S cmpdata `bset #0,erflg0`, `cmpd2`)

`cmpdata` always sets erflg0 bit 0, even when fdev=1. When it runs to the end
of the buffer it returns with the flags of `cmpa.l #$3200,a0`, which is EQ. It
only returns NE if a key is pressed during the error printout. As a result,
`tstsid`/`tstrnd` do not stop on a compare error. For drive B, flptst1 checks
only erflg1, finds it clear, and prints "Pass" on the drive B line. The final
"Fail" only appears because `flopend` ORs in erflg0. A data error on B therefore
shows as "Disk B: ... Pass" plus a red screen and "Fail".
Every mismatching word also prints its own line, up to 2304 lines per track.

```asm
	bset	#0,erflg0.w			; FA68E8  erflg0 bit 0 (even for drive B)
...
cmpd2:
	cmpa.l	#$3200,a0			; FA693C  end of 9 sectors
	blt.s	cmpd1				; FA6942
	rts					; FA6944  EQ even after mismatches
```

Fix: set the flag through `set_err` (indexed by fdev), and return NE when any
mismatch was seen.

---

### One bad sector on track 0, 1 or 79 ends the Quick Test early with "Pass"
- Module / address: hflop, $FA6996-$FA69AE (fmt_trk), $FA6690-$FA6698 (tstsid)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S fmt_trk `fmtt5`, tstsid)

`fmt_trk` is meant to let a track with exactly one bad sector pass. It returns
through `fmtt4` with Z=1, but with d0 = curr_err = $FFF0, and it does not call
`set_err`. `tstsid` tests `tst.w d0`, sees a failure, and returns NE. `tstdrv`
then returns without setting erflg0/1, which skips the other trk/write/read
steps and the side-select check. flptst1 sees no error flag, runs `tstrnd`, and
prints "Pass" for the drive, below a "Bad Sector: ... Sector n" line. The same
d0=$FFF0 makes `tstrnd` retry (see the first finding). It also makes the
interchange test and test 5 report a format failure.

```asm
	move.w	curr_err.w,d0			; FA6996
	cmpi.w	#$fff0,curr_err.w		; FA699A  bad sectors?
	bne.s	fmtt3				; FA69A0
	...
	tst.w	(a2)				; FA69AC  more than 1 bad sector?
	beq.s	fmtt4				; FA69AE  -> rts, Z=1, d0=$FFF0
```

Fix: choose one meaning. Either `moveq #0,d0` before `fmtt4` on the
one-bad-sector path (a real pass), or `bsr set_err` there (a real fail).

---

### Side-select check cannot detect a dead side select (and chkflp calls any drive DS)
- Module / address: hflop, $FA65C6-$FA65F8 (fsidsl0), $FA657C (fsidsel), $FA6620 (tstdrv)
- Kind: false-pass
- Status: CONFIRMED (and extended)
- Known-issues entry: "The side-select test only re-reads side 0 without comparing data"
- Falcon: also in Falcon (HFLOP.S fsidsl0)

`fsidsl0` formats track 79 on side 1, then reads sector 1 of side 0 and only
checks that the read succeeds. The data is not compared. If side select does
not work, the "side 1" format rewrites side 0 with 9/18 sectors numbered
1..n. The ID fields carry side=1, but the 1772's Read Sector has no
side-compare option (its type II flags are m/E/P/a0), so sector 1 reads back
without error, and `fsidsl0` returns 2 (both sides good). The same routine,
called through `fsidsel` from `chkflp`, decides SS or DS. A single-sided
mechanism, whose head ignores side select, is therefore reported as "DS".

```asm
	bsr.w	fmt_trk				; FA65D6  format side 1
	...
	move.w	#1,fcnt.w			; FA65E4
	bsr.w	rd_trk				; FA65EA  read side 0 sector 1
	tst.w	d0				; FA65EE
	bne.s	fsidsl1				; FA65F0
	moveq	#2,d0				; FA65F2  both sides ok
```

Fix: after the read, compare $4000-$41FF with the sector written by
`fsdsl`/`tstsid` (regenerate it with `fillbuf` using fsid=0, fsct=1). E5 fill
data there means side 0 was overwritten.

---

### "FC Side select error" message is effectively unreachable
- Module / address: hflop, $FA6622-$FA663C (tstdrv)
- Kind: wrong-display / dead-code
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S tstdrv)

`tstdrv` prints "FC Side select error--single sided drive" only when
`curr_err` is non-zero after `fsidsl0` returns 1. Both failure routes in
`fsidsl0` clear `curr_err` on the way out. `fmt_trk` calls `flopini` at `fmtt3`,
and `rd_trk` calls `flopini` at `rdtk4` before its retry and before returning
the hard error, and `flopini` → `flopok` clears `curr_err`. The message can
appear only when that restore also fails. The drive is still flagged
(`tstdr2`), but without the FC code. The `cmpi.b #0,d0 / beq tstdr2` test is
dead, because `fsidsl0` only returns 1 or 2.

```asm
	bsr.s	fsidsl0				; FA6620
	cmpi.b	#2,d0				; FA6622
	beq.s	tstdrve				; FA6626
	cmpi.b	#0,d0				; FA6628  never 0
	beq.s	tstdr2				; FA662C
	cmpi.w	#0,curr_err.w			; FA662E  0 after flopini
	beq.s	tstdr2				; FA6634
	lea.l	fsiderr.l,a5			; FA6636  'FC Side select error'
```

Fix: print `fsiderr` unconditionally when `fsidsl0` returns 1.

---

### HD mode: only sectors 1-9 of an 18-sector track are verified
- Module / address: hflop, $FA6898 (fillbuf), $FA693C (cmpdata), $FA6790 (setden)
- Kind: false-pass
- Status: CORRECTED
- Known-issues entry: "In HD mode the 18-sector write from $2000 overlaps the read buffer at $4000"
- Falcon: also in Falcon (HFLOP.S fillbuf `moveq #8,d2`, cmpd2 `wbuf+4608`)

The overlap is real: with fcnt=18, `flopwr` sends $2000-$43FF. It does no
harm, because the extra source bytes are never compared. The real defect is
that `fillbuf` builds 9 sectors only ($2000-$31FF) and `cmpdata` compares
those 9 only. Sectors 10-18 are written from whatever is at $3200-$43FF
(left over from the format image) and are read back without any compare. In
HD, half of every Quick Test and random track is checked only for read errors.

```asm
	moveq	#8,d2				; FA6898  9 sectors
...
	cmpa.l	#$3200,a0			; FA693C  end of 9 sectors
```

Fix: loop `fillbuf` over fcnt sectors and compare to `$2000 + fcnt*512`.
Move `rbuf` above $2000+18*512 (for example $6400) so the buffers don't
overlap.

---

### Joystick direction errors are reported against the wrong port
- Module / address: joy, $FA409C (jlp)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (JOY.S jlp `bset d0,erflg3`)

The value that was read, d0 = (joy0 & $F) | (joy1 << 4), is used as the bit
number in `bset d0,erflg3.w`. On a memory operand the bit number is taken mod
8, so the bit that gets set is (value read) & 7, not the bit that failed. The
report then uses the low nibble for "J0" and the high nibble for "J1". A dead
line reads 0 and always sets bit 0, which reports "J0" even when the expected
bit was a joystick-1 line ($10-$80). "J1" appears only when the bad reading
happens to have bit 2 set. A failure is always reported, but the port named
is arbitrary. (The code comment at $FA4092 also misreads the high nibble:
d1 is joystick 1, $23A, as reloaded by `joystat`, not `joytbl[i]`.)

```asm
	cmp.b	(a3,d2.w),d0			; FA4096  expected walking-1 value
	beq.s	jlp1				; FA409A
	bset	d0,erflg3.w			; FA409C  bit (value read) mod 8
```

Fix: `move.b (a3,d2.w),d1 / or.b d1,erflg3.w` (flag the expected bit).

---

### H test: ESC leaves `hiresi` as the mono-detect vector
- Module / address: hires, $FA4200-$FA4248 (hires/monotst)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HIRES.S monotst, `rts ;quit without doing anything`)

`hires` installs `hiresi` as the MFP channel 15 (GPIP7) vector before waiting.
The ESC exit returns at once, but only `nrmres` puts `monomon` back. After an
aborted H test, plugging in a mono monitor no longer restarts the diagnostic.
Instead, `hiresi` switches the shifter to TT high (1280x960) and sets palette 0
= 3 while the menu keeps drawing in the ST-mode layout at $10000, so the
screen is garbled.

```asm
	bsr.w	conin				; FA423E
	cmpi.b	#$1b,d0				; FA4242  ESC: quit
	bne.s	monotst				; FA4246
	rts					; FA4248  mfpv_mono still = hiresi
```

Fix: on the ESC path, `move.l #monomon,mfpv_mono.w` before the `rts`.

---

### H test: with the mono monitor already plugged in, TT high is never selected
- Module / address: hires, $FA422E-$FA42B0 (monotst, go_hi, mono5)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HIRES.S; the mode is only set by the hiresi interrupt)

The hires code never sets the video mode itself. Only `hiresi` does, and it
runs on a GPIP7 falling edge (AER bit 7 = 0, set by `initmfp`). If GPIP7 is
already 0 when H is chosen, `monotst` goes straight to `go_hi` with no edge, and
the shifter stays in its ST mode. That happens in particular after plugging the
monitor in from the menu, which restarts the diagnostic through `monomon`. The
1280x960 pattern is drawn but not shown in TT high. The test then waits for the
monitor to be unplugged.

```asm
monotst:
	btst	#7,mfp.w			; FA422E  GPIP7 = 0: mono monitor connected
	beq.s	go_hi				; FA4234  no interrupt -> no mode switch
```

Fix: in `go_hi`, set the mode directly (`move.l #$600,v_shf_mod.w` after a
VBL) instead of relying on the interrupt.

---

### H test waits for an unplug it never asks for, with no way out
- Module / address: hires, $FA420C (dsptst), $FA42AA-$FA42B0 (mono5); strings $FAD067
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HIRES.S; `discon`/`hrkmsg` never printed)

`monomsg` is three strings in one `dc.b`. `dsptst` stops at the first NUL, so
only "Connect monochrome monitor" is shown. "Disconnect monochrome monitor"
and "Press any key to return to menu" are never printed. After drawing, the
test either waits for a key (ST-high case) or spins on GPIP7 until the monitor
is unplugged. That loop has no prompt, no ESC check and no time-out.

```asm
mono5:
	btst	#7,mfp.w			; FA42AA  wait for GPIP7 = 1: monitor removed
	beq.s	mono5				; FA42B0
```

Fix: print the second (or third) string before `mono5` (or before `conin`).
Allow ESC in `mono5`.

---

### F6 compare error shows a meaningless sector number
- Module / address: hflop, $FA6922 (cmpdata → dspsct), $FA6C4A (floprd)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S cmpdata `bsr dspsct`)

`dspsct` prints `csect`. `floprd` increments `csect` for each sector it reads,
so after a successful read `csect` = fsct + fcnt. Every F6 line therefore shows
"Sector 10" (DD) or "Sector 19" (HD) instead of the sector holding the bad
word. On the bad-track path of the exerciser it shows whatever an earlier
operation left behind.

```asm
	bsr.w	dsptrk				; FA691E
	bsr.w	dspsct				; FA6922  csect, not the failing sector
```

Fix: print `((a0 - 2 - $2000) >> 9) + fsct`.

---

### Interchange write failure prints "Track " instead of "Error writing"
- Module / address: hflop, $FA5E5C-$FA5E66 (intwrtf)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart

`intwrtf` loads `a5 = wrtfal` and calls `dspfail` before printing `a5`. When
`curr_err` ≠ 0, `dspfail` reloads a5 itself and ends in `dspinfo` → `dsptrk`
(`lea trackm,a5`). The `bra LFA5E38 / dspmsg` then prints "Track " a second
time. "Error writing" appears only when `curr_err` = 0.

```asm
intwrtf:
	lea.l	wrtfal.l,a5			; FA5E5C
	bsr.w	dspfail				; FA5E62  clobbers a5
	bra.s	LFA5E38				; FA5E66  dspmsg a5
```

Fix: swap the order (`bsr dspfail` first, then `lea wrtfal,a5`), as
`cpyfal` does.

---

### Track-number input can overrun numbuf into driva/drivb
- Module / address: hflop, $FA5BB4-$FA5BC2 (gtdr2)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S gtdr2; the overrun target depends on the Falcon VAR.S)

`getbuf` accepts up to 32 characters in `keybuf` ($23D-$25C). `gtdr2` copies all
of them, reversed, into `numbuf` ($26D), which is 16 bytes long. Typing 17 or
more characters writes ASCII codes over `tst_len`, `driva`, `drivb`,
`cur_drv`, `kbrev` and so on, up to $28C. The range check also accepts large
numbers whose low word is ≤ 79 (`cmp.w`), and non-digits count as digits
(`andi #$f`).

```asm
gtdr2:
	move.b	-(a4),d0			; FA5BB8
	move.b	d0,(a3)+			; FA5BBA  numbuf is 16 bytes
	cmpa.l	#$23d,a4			; FA5BBC
	bne.s	gtdr2				; FA5BC2
```

Fix: reject input longer than 2 characters (`a4 - #keybuf > 2` → `gettrk`).

---

### Leaving the floppy submenu leaks 4 bytes of stack
- Module / address: hflop, $FA59E0 (menuret)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S menuret `bra menu`)

`floptst` is entered with `jsr (a1)` from the menu ($FA0A74/$FA0B64).
`menuret` leaves with `bra.w menu`, and `menu` never reloads SP, so the return
address stays on the stack. Each exit through the submenu loses 4 bytes. The
stack starts at $20000, so it takes thousands of exits before this matters.

```asm
	bsr.w	setporta			; FA59DC
	bra.w	menu				; FA59E0  jsr return address left on stack
```

Fix: `addq.l #4,sp` before `bra.w menu` (or `rts` to `rettst`).

---

### Random track is only ever 0-63
- Module / address: hflop, $FA6716-$FA6722 (tstrnd)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HFLOP.S tstrnd)

`andi.w #$3f` limits the track to 0-63, so the `cmpi.b #79 / bgt` re-pick never
fires and tracks 64-78 are never tested.

```asm
	andi.w	#$3f,d0				; FA671A
	cmpi.b	#$4f,d0				; FA671E  never > 79
```

Fix: `andi.w #$7f,d0` (the existing `bgt` then re-picks 80-127).

---

### Install '3' (High Density) for drive B is accepted but ignored
- Module / address: hflop, $FA64B6 (instlf), $FA6782 (setden), $FA7062 (floplock), $FA5A80 (flop10)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart (no drive B)

Install offers "3 High Density" for both drives and stores $43 in `drivb`.
`setden` and `floplock` test bit 6 only for drive A, so drive B is still run as
DD with 9 sectors. The status line for B shows only "SS/DS".

```asm
	move.b	#$43,d2				; FA64B6  high density + double sided
...
	tst.w	fdev.w				; FA6782
	bne.s	stden0				; FA6786  drive B: always 9 sectors
```

Fix: drop option 3 for B, or test bit 6 of the selected drive's byte.

---

### Alignment test: left arrow at track 0 does not wrap to 79
- Module / address: hflop, $FA5CA8 (dec0)
- Kind: cosmetic
- Status: CONFIRMED
- Known-issues entry: "`dec0` sets d0, not `ftrk`"
- Falcon: also in Falcon (HFLOP.S dec0 `move #79,d0`)

`move.w #$4f,d0` loads a scratch register. `ftrk` stays 0, so the alignment
read stays on track 0. (Right arrow wraps 79→0 correctly.)

```asm
dec0:
	move.w	#$4f,d0				; FA5CA8  should be ftrk
	bra.w	gtdr4				; FA5CAC
```

Fix: `move.w #$4f,ftrk.w`.

---

### Interchange test: word clear of tempb also zeroes rndbyt
- Module / address: hflop, $FA5D82 (intchgsw)
- Kind: cosmetic
- Status: CONFIRMED (harmless)
- Known-issues entry: "a word write that should clear `tempb` also clears `rndbyt`"
- Falcon: no counterpart

`move.w #0,tempb.w` writes $2A2-$2A3, which includes `rndbyt`. `rndbyt` only
feeds byte 3 of each `fillbuf` sector. The exerciser reloads it each pass, and
the Quick Test never sets it, so a zero there changes nothing visible.

```asm
	move.w	#0,tempb.w			; FA5D82  word write: also clears rndbyt ($2A3)
```

Fix: `clr.b tempb.w`.

---

### wrt_trk returns the caller's d0 for a skipped bad track
- Module / address: hflop, $FA69E8-$FA69EC (wrt_trk)
- Kind: cosmetic
- Status: CONFIRMED (harmless)
- Known-issues entry: "`wrt_trk` returns d0 uncleared"
- Falcon: (same structure in HFLOP.S wrt_trk)

The skip path goes to `wrtt4` without clearing d0. Only the exerciser can
reach it, because the other callers format the track first and stop on a
format failure. In the exerciser, d0 is 0 after `chkesc`, or $FFFF after
`dspcycl` for track 0 side 0. A non-zero d0 only leads to the `wrt_err < 20`
comparison, and since `wrt_err` is not incremented, there is no visible effect.

```asm
	tst.b	(a2,d2.w)			; FA69E8  bad track? skip (d0 not cleared)
	bne.s	wrtt4				; FA69EC
```

Fix: `moveq #0,d0` before the skip branch.

---

### Index-wait time-out is 34464 polls, not 100000
- Module / address: hflop, $FA62F8-$FA632C (wtindh/wtindl)
- Kind: cosmetic
- Status: CONFIRMED (harmless as shipped)
- Known-issues entry: "The index-wait time-out is 34464 polls, not 100000"
- Falcon: also in Falcon (HFLOP.S wtindh `subq #1,d5`)

d5 = $186A0, but it is counted down with `subq.w`, so the loop ends at
$86A0 = 34464 polls. Each poll calls `rdiskctl`, which runs `rwdelay` twice
(two 21-turn `dbra` loops) from uncached cartridge ROM, so 34464 polls still
last well over one 200 ms revolution. This would only matter with caches on
or a faster CPU.

```asm
	move.l	#$186a0,d5			; FA62F8
	...
	subq.w	#1,d5				; FA630E
```

Fix: `subq.l #1,d5`.

---

### Cartridge jump table enters the P test half-way
- Module / address: init jmptab $FA0032 → joy $FA401C (joytst)
- Kind: crash
- Status: CONFIRMED
- Known-issues entry: "The cartridge-entry table points the P test at $FA401C"
- Falcon: no counterpart (no jump table in the Falcon source)

`bra.w joytst` skips `portst`. At `joytst`, a0/a1 (PSG write/select) and
erflg0-3 have not been set up. `move.b #7,(a1)`, `move.b #$c0,(a0)` and the
following writes go to whatever addresses the caller left in a0/a1. The
results are then judged on stale error flags. No code in the ROM uses this
table, so it only affects an external caller.

```asm
	bra.w	joytst				; FA0032
...
joytst:
	move.w	#$2400,sr			; FA401C
	...
	move.b	#7,(a1)				; FA402A  a1 not set on this entry
```

Fix: `bra.w portst`.

---

### Joy test end: buffer clear goes to PSG mirrors instead of the IKBD record
- Module / address: joy, $FA40C0-$FA40C4
- Kind: cosmetic
- Status: CONFIRMED
- Known-issues entry: "`clr.w` through a stale a0 writes to $FF8808/$FF880A"
- Falcon: fixed in Falcon (JOY.S, `bsr ikbdptr` added 18JUN92 before `clr.w ibufhead(a0)`)

a0 is still `psgwr` ($FF8802). The two `clr.w` instructions write $FF8808
(select register 0) and $FF880A (data 0 → channel A fine tune = 0), which is
harmless. The intended clear of the keyboard ring head and tail
($46C/$46E) does not happen, so bytes received during the joystick test stay
in the key buffer.

```asm
	clr.w	6(a0)				; FA40C0  a0 = psgwr: word to $FF8808
	clr.w	8(a0)				; FA40C4  word to $FF880A
```

Fix: `bsr.w ikbdptr` (a0 = $466) before the two `clr.w`.

---

### DMA test pattern cannot catch a write-side fault in DMA address bits 16-23
- Module / address: dma, $FA3DFE-$FA3E04 (dmabuf), dmatbl $FACEA2
- Kind: false-pass
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: also in Falcon (DMA.S, code under `.if 0`)

Every buffer is filled with the low word of its own address. The table visits
$8000 before $18000, and $40000 before $50000, and so on. If an upper DMA
address line fails on the memory-read (ACSI write) side, the transfer from
$18000 actually fetches $8000, which already holds the identical pattern. The
jig echoes correct data, the read goes to $18800 correctly, and the compare
passes. The address-counter check (D1) reads only the counter register, not
the bus. To settle it, test with the high-address line held low, or check
whether the hardware can fail on one direction only.

```asm
dmabuf:
	move.w	a3,d0				; FA3DFE
	move.w	d0,(a3)+			; FA3E00  pattern = address bits 15-0 only
```

Fix: mix the high byte into the pattern (for example
`move.l a3,d0 / swap d0 / eor.w a3,d0`), or invert the pattern on alternate
entries.

---

### DMA completion time-out may be too short on a TT
- Module / address: dma, $FA3EDE-$FA3EEE (dmawt/xferpol)
- Kind: false-fail
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: also in Falcon (DMA.S, disabled)

The wait is 499 polls of `subq/beq/btst mfp/bne` (the first `subq` happens
before the first test), covering a 4-sector (2 KB) jig transfer. At a few
microseconds per poll from cartridge ROM this is about 1-2 ms, which is about
the time 2 KB takes at ACSI speeds. A slow jig could hit "D0 DMA time-out".
Timing the poll loop and the jig transfer on a real TT would settle it.

```asm
dmawt:
	move.w	#$1f4,d2			; FA3EDE  time-out: 500 polls
xferpol:
	subq.w	#1,d2				; FA3EE2
	beq.w	dtime				; FA3EE4
```

Fix: use a long counter (for example `move.l #$40000,d2 / subq.l`) or a timer.

---

### Hires pattern fill writes 160 bytes past the 1280x960 screen
- Module / address: hires, $FA426A-$FA428C (mono1)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (HIRES.S mono1, different sizes)

The loop starts at $200A0 and steps in $500-byte blocks, testing the end only
after each block. It stops at $458A0, which is 160 bytes past the end of the
screen ($45800). The extra bytes land in unused RAM.

```asm
	cmpa.l	#$45800,a0			; FA4286  end of pattern
	blt.s	mono1				; FA428C
```

Fix: start the block loop at $20000+$A0 with a count of 119 blocks, or test
the end inside the inner loops.

---

### Dead code in these modules
- Module / address: hflop `flopver` $FA6F56, `reseek` $FA7164, `tstdrv` `cmpi.b #0` branch $FA6628,
  rd_trk path `rdt41` restart from `rdt4` (see above); hires `vbhires` $FA42EC, string `hinotimp` $FAD033,
  the `vblvec` save/restore at $FA428E/$FA42C6
- Kind: dead-code
- Status: NEW (flopver, reseek and hinotimp are already listed under "Unused code")
- Known-issues entry: "Unused code and data"
- Falcon: `flopver`/`reseek` also in Falcon; `vbhires` is live in Falcon (installed at HIRES.S mono4)

None of these are reachable. The `vblvec` push/pop in hires is balanced but
pointless, because nothing installs a VBL handler in between.

---

## Summary table

| # | Finding | Module / addr | Kind | Status |
|---|---|---|---|---|
| 1 | tstrnd retry counter reset each loop: endless format retry | hflop $FA6740 | hang | NEW |
| 2 | Exerciser compares stale rbuf for skipped bad tracks (false F6) | hflop $FA6A66/$FA605C | false-fail | NEW |
| 3 | Hard read error returns EQ (dspmsg); 20-error stop dead | hflop $FA6AAE/$FA605C | wrong-display | NEW |
| 4 | Interchange: A at HD clock, B at DD: cross-read fails | hflop $FA7072 | false-fail | NEW |
| 5 | cmpdata: erflg0 for drive B, returns EQ; B shows Pass | hflop $FA68E8/$FA6944 | wrong-display | NEW |
| 6 | One bad sector: d0=$FFF0, Quick Test aborts side test with Pass | hflop $FA69AE/$FA6694 | false-pass | NEW |
| 7 | Side-select check has no compare; 1772 ignores side; SS seen as DS | hflop $FA65EA | false-pass | CONFIRMED |
| 8 | FC message unreachable (flopini clears curr_err) | hflop $FA662E | wrong-display | NEW |
| 9 | HD: only 9 of 18 sectors compared (overlap itself harmless) | hflop $FA6898/$FA693C | false-pass | CORRECTED |
| 10 | Joystick error bit = value read mod 8: wrong port named | joy $FA409C | wrong-display | NEW |
| 11 | ESC leaves hiresi as GPIP7 vector | hires $FA4248 | wrong-display | NEW |
| 12 | Monitor already plugged: no edge, no TT-high switch | hires $FA4234 | wrong-display | NEW |
| 13 | No unplug prompt; mono5 has no escape | hires $FA42AA | wrong-display | NEW |
| 14 | F6 shows csect (10/19), not the failing sector | hflop $FA6922 | wrong-display | NEW |
| 15 | intwrtf prints "Track " instead of "Error writing" | hflop $FA5E62 | cosmetic | NEW |
| 16 | numbuf (16 B) overrun by up to 32 keystrokes | hflop $FA5BBA | cosmetic | NEW |
| 17 | menuret `bra menu` leaks the jsr return address | hflop $FA59E0 | cosmetic | NEW |
| 18 | Random track only 0-63 | hflop $FA671A | cosmetic | NEW |
| 19 | Install '3' for drive B ignored | hflop $FA64B6 | cosmetic | NEW |
| 20 | dec0 sets d0, not ftrk | hflop $FA5CA8 | cosmetic | CONFIRMED |
| 21 | move.w clears rndbyt with tempb | hflop $FA5D82 | cosmetic | CONFIRMED (harmless) |
| 22 | wrt_trk skip path leaves d0 | hflop $FA69EC | cosmetic | CONFIRMED (harmless) |
| 23 | Index wait 34464 polls (subq.w) | hflop $FA630E | cosmetic | CONFIRMED (harmless) |
| 24 | Jump table P → joytst with a0/a1 unset | init $FA0032 / joy $FA401C | crash | CONFIRMED |
| 25 | clr.w via psgwr instead of IKBD record | joy $FA40C0 | cosmetic | CONFIRMED |
| 26 | DMA pattern = low address word: write-side high-address fault masked | dma $FA3E00 | false-pass | SUSPECTED |
| 27 | DMA 500-poll completion time-out may be short | dma $FA3EDE | false-fail | SUSPECTED |
| 28 | Hires fill 160 bytes past screen | hires $FA4286 | cosmetic | NEW |
| 29 | Dead code: flopver, reseek, vbhires, hinotimp, tstdrv d0=0 test | various | dead-code | NEW |
