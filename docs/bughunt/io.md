# Bug hunt: I/O modules (scc, vme, scsi, serial, midi)

Scope: src/scc.s, src/vme.s, src/scsi.s, src/serial.s, src/midi.s. Every
finding below was traced in the instructions. Hardware behaviour that the
trace cannot prove is labelled as such, and those findings are SUSPECTED.
Falcon references are to `reference/diagnottics from mikro v1.12/`.

---

## Crashes and hangs

### SCSI: a non-zero status byte returns to $00SS00FA
- Module / address: scsi, $FA5776 / $FA57BE (scsistat) -> $FA5862 (scsi_err)
- Kind: crash
- Status: CONFIRMED
- Known-issues entry: scsi `scsistat` $FA5756 -> $FA57BE
- Falcon: fixed in Falcon (SCSI.S `scsi_err` ends `move.w (sp)+,d0` / `rts`)

`scsistat` is entered by `beq.w` from `rdprg`/`wrtprg` (or by `bsr` from
`scsiwait`), so the only thing on the stack is the long return address
$00FAxxxx. It then pushes the status word. On status <> 0 it branches to
`scsi_err`, which never pops that word, so `rts` loads $00SS00FA. For CHECK
CONDITION (SS=$02) that is $000200FA. In the ST-RAM pass this address is
inside `scsibuf1`, which holds the disk's block 0, so the CPU executes disk
data. A write-protected target is enough to trigger it: WRITE(6) goes
straight to STATUS with $02.

```asm
	move.w	d0,-(sp)			; FA5776
	...
	move.w	(sp),d1				; FA57BC
	bne.s	scsi_err			; FA57BE  status <> 0: word left on stack
	...
	movea.l	#falmsg,a5			; FA5858
	bsr.w	dsppf				; FA585E
	rts					; FA5862
```

Fix: in `scsi_err`, `addq.l #2,sp` before the `rts` at $FA5862. Also make
the stubs return a negative d0 so that `scsiseq` stops.

### VME: busvec stays at `xycnobd` after the Xycom test
- Module / address: vme, $FA7E1E (xyctst); restored only at $FA7E30 (xycnobd)
- Kind: crash
- Status: CORRECTED
- Known-issues entry: vme $FA7E26…
- Falcon: no counterpart

The known-issues row says a later bus error "unwinds to the menu". That
holds only for a bus error inside this test, while a6 still holds vmetst's
sp. `xyclean` ($FA810C-$FA81C0) restores svmeim, SR and the vectors but
not busvec, so after any completed Xycom run every later bus error, in any
test, lands in `xycnobd`. There `movea.l a6,sp` uses whatever a6 holds by
then. The menu itself reloads a6 with its command-buffer pointer
(`lea tstbuf.w,a6` at $FA096A), so the `rts` pops command-buffer bytes as
an address. The result is a crash, or a repeat of the same bus error, under
the message "No VME board found in system". This also takes away excep2's
recovery from the E (wr) utility, which depends on it.

The other half of the row also needs correcting. A bus error during the
test does unwind, but it prints "No VME board found" for a board that was
found, sets no "Fail at cycle", and leaves SR at $2100. If the bus error
happens inside a level-6 ISR, SR is left at IPL 6 instead. The vectors
$C0-$CE are not restored, and the Xycom's MIE stays on.

```asm
	movea.l	sp,a6				; FA7E1C
	move.l	#xycnobd,busvec.w		; FA7E1E
	move.b	$feff000d.l,d0			; FA7E26  probe
	bra.s	xycfound			; FA7E2C  busvec never restored on this path
```

Fix: in `xycfound`, `move.l #excep2,busvec.w` right after the probe. If VME
faults during the test should still be caught, do it at the end of
`xyclean` instead, and have `xycnobd` restore SR/svmeim/vectors when it is
reached after the probe.

### SCC: special-receive interrupt for channel A is handled on channel B
- Module / address: scc, sccvtb $FADB5C (8th entry) -> sccspb $FA7BF2
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SCC.S `sccvtb` lists `sccspb` twice; `sccspb` uses `sccbase+4`)

In `scci`, WR1=$13 selects "Rx int on all characters or special
condition". A framing or overrun error on channel A therefore vectors to
$6E, which is `sccspb`. That handler reads RR8/RR1 and issues Error Reset on
channel **B** ($FF8C85), then Reset Highest IUS. Channel A's character and
its error stay in the FIFO, so (per the Z8530 manual: the Rx IP stays set
while a character is available, and overrun stays latched until Error Reset)
A's interrupt is pending again as soon as the `rte` drops back to IPL 4. The
CPU loops in the ISR for ever. A bad port A or a noisy loopback plug is
enough to trigger it, which is exactly when the test is run. `sccspb` also
changes d0 without saving it. `sccspa` exists ($FA7BE8) but is not in the
table, and it is not a correct channel-A handler either: it branches into
the ext/status code.

```asm
sccvtb:	...
	dc.l	sccrxa
	dc.l	sccspb				; vector $6E = ch A special: B handler
sccspb:
	move.l	a0,-(sp)			; FA7BF2  d0 not saved
	lea.l	sccbctl.l,a0			; FA7BF4  always channel B
```

Fix: write a channel-A special handler (as `sccspb`, with `lea sccbase.l,a0`
and d0 saved) and put it in the 8th `sccvtb` slot. Better still, branch to
`sccra`/`sccrb` so that the byte is stored and counted.

### VME RAM test leaves the VBL vector at `vblkram`; T then hangs
- Module / address: vme, $FA7DBE-$FA7DC4 (vmetst), no restore before $FA7E1A
- Kind: hang
- Status: NEW
- Known-issues entry: new (related: timer T1-T3 time-out row)
- Falcon: no counterpart

The VME RAM variant installs `vblkram` at $70 and returns with it still
there. The RAM test puts `vblank` back only inside `tstblk` ($FA1BA0), but
vmetst calls `hilo` directly. T1 (`vtime`, $FA390C-$FA391A) waits for the VBL
handler to clear `lcount`, and only `vblank` does that ($FA105A). Its
time-out cannot fire (known issue), so V (on a TT with VME RAM) followed by
T hangs in `vloop`. In the auto sequence, the R that starts the next cycle
usually restores `vblank` first, so the hang shows mainly when the tests are
run by hand.

```asm
	lea.l	vblkram.l,a0			; FA7DBE
	move.l	a0,vblvec.w			; FA7DC4
	...
	move.w	#$2400,sr			; FA7E16
	rts					; FA7E1A  vblvec not restored
```

Fix: `move.l #vblank,vblvec.w` before the `rts` at $FA7E1A (or save/restore
it, as color.s does with `vblsav`).

### SCSI: a DMA error leaves the 5380 in DMA mode and the bus unreset
- Module / address: scsi, scsiwait error branches $FA5640-$FA565C; next pass at $FA4F00 / $FA4F56
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: fixed in Falcon (SCSI.S `scsiwait` time-out calls `resetSCSI`)

Only the success path (`sw_ok`, $FA55FA-$FA5610) resets MODE, ICR and
`sdmactl`. Every DMA error stub returns with MODE=2 (DMA mode), the DMA
controller enabled, and the target possibly still in DATA phase holding
BSY. `scsitst` then goes on to the expansion-ST and TT-RAM passes without
`resetSCSI`. Only the target-1 pass resets. `selSCSI` starts with an
unbounded BSY wait ($FA5696), so a transfer that did not finish hangs the
next pass after its error message. On a TT with TT RAM, the TT-RAM pass
always follows. The hang needs the target to keep BSY asserted; that part is
target behaviour.

```asm
selSCSI:
	btst	#6,scsiids.l			; FA5696  BSY? (no time-out)
	bne.s	selSCSI				; FA569E
```

Fix: in `scsifail`, also `bsr resetSCSI` (and clear MODE). Or call
`resetSCSI` at the top of `scsi_xst` and `scsi_ttr`.

### SCSI: a selection time-out leaves SEL and the data bus asserted
- Module / address: scsi, $FA56DE-$FA56EE then $FA5718 -> scsistop $FA590A
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: fixed in Falcon (SCSI.S `scsistop`: `wscsi #0,#$89`)

`selSCSI` writes ICR=$0D, clears BSY, leaving ICR=$05 (SEL + assert data
bus), and on time-out branches to `scsistop`, which never clears ICR. The
TT keeps SEL and ID bits on the bus after the test ends. If the failed
selection was in the ST pass or the expansion-ST pass, the next pass
arbitrates without a reset. The 5380 only arbitrates on a free bus (SEL
false), so `sel_aip` ($FA56B8) spins for ever.

```asm
	move.b	#$d,scsiicr.l			; FA56DE  BSY+SEL+data bus
	andi.b	#$f7,scsiicr.l			; FA56EE  release BSY -> ICR = $05
	...
	bra.w	scsistop			; FA5718  ICR never cleared
```

Fix: `move.b #0,scsiicr.l` in `scsistop` (as in the Falcon).

### SCSI: bus-free, arbitration and REQ waits have no time-out
- Module / address: scsi, $FA5696, $FA56B8, all REQ loops in send6/send10/wrtprg/rdprg/rdprg_nc/scsistat/scsistat_nc ($FA51E6-$FA5818)
- Kind: hang
- Status: CONFIRMED
- Known-issues entry: scsi "bus-free, arbitration and REQ waits"
- Falcon: fixed in Falcon (SCSI.S `selSCSI` .0 loop -> `scsibusy`, `w4reqold`)

Each REQ assert/release loop and the BSY/AIP loops spin with no counter. A
target that stops handshaking, or a missing terminator, hangs the
cartridge. The PIO data loops also have no byte count: a target that never
leaves DATA IN writes through memory from `a1` onward without limit.

```asm
LFA51E6:
	btst	#5,scsiids.l			; FA51E6
	beq.s	LFA51E6				; FA51EE
```

Fix: a counted wait helper (as Falcon `w4reqold`), plus a byte limit in
`rdprg`/`wrtprg`.

### SCC: `scrxmt` flushes the receiver with no time-out
- Module / address: scc, $FA7746-$FA7758 (scrxmt); called at $FA76DE, $FA7814, $FA7956
- Kind: hang
- Status: CONFIRMED
- Known-issues entry: scc `scrxmt` $FA7746
- Falcon: fixed in Falcon (SCC.S `scrxmt` has a $FFFF limit and "nefifoerr"; the old version is kept commented out)

The loop reads data while RR0 bit 0 is set. A stuck Rx-available bit, or a
receiver that keeps receiving (a floating or noisy RxD with a plug fault),
never exits.

```asm
scrxmt:
	move.b	#0,(a0)				; FA7746
	move.b	(a0),d0				; FA774A
	btst	#0,d0				; FA774C
	beq.s	scrmtx				; FA7750
	move.b	2(a0),d0			; FA7752
	bra.s	scrxmt				; FA7756
```

Fix: the Falcon version, but set an error flag and restore d1 correctly
(the Falcon has `move.l d1,(sp)+`, which is wrong).

### VME: the Xycom transmit loop has no time-out
- Module / address: vme, $FA8098-$FA80A8 (xytxloop)
- Kind: hang
- Status: CONFIRMED
- Known-issues entry: vme $FA8098
- Falcon: no counterpart

The loop polls chip 1 channel A RR0 bit 2 for ever. A card whose BRG or
transmitter does not run hangs the test with SR=$2100 and the vectors
installed.

```asm
xytxloop:
	btst	#2,$feff000d.l			; FA8098
	beq.s	xytxloop			; FA80A0
```

Fix: a counter, then `bra xyfail` (which goes through `xyclean`).

### MIDI/RS232: further waits with no time-out
- Module / address: midi $FA2E9A-$FA2EA2 (midput1); serial $FA311E-$FA3130 (ovr1/ovr2)
- Kind: hang
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (MIDI.S `midput1`; SERIAL.S `or1`/`or2`)

`midout` polls ACIA TDRE with no limit, so a dead MIDI ACIA hangs M at the
first byte. In S, the overrun test waits for TSR buffer-empty and then RSR
buffer-full with no limit. It is reached only after the interrupt test has
passed, so only a receiver that fails between the two hangs it.

```asm
midput1:
	bsr.w	aciastat			; FA2E9A
	btst	#1,d7				; FA2E9E
	beq.s	midput1				; FA2EA2
```

Fix: counted waits that set M0 / S6.

---

## False passes

### SCC: DMA pointer read-back failure sets no flag and skips both DMA tests
- Module / address: scc, $FA75A6-$FA75D8 (sccdmat)
- Kind: false-pass
- Status: CONFIRMED (extended)
- Known-issues entry: scc $FA75A6
- Falcon: no counterpart

The row is right, but it understates the effect. A failed read-back of
$FFFFFFFF or 0 prints only "SCC DMA output:" (no reason) and jumps to
`sccdone`. That skips `scdmatx`/`scdmarx`, so `erflg10`/`erflg11` stay at
their cleared 0. A TT whose SCC DMA pointer register is broken shows PASS.

```asm
	cmp.l	d0,d1				; FA75AE
	beq.s	sccdma0				; FA75B0
	lea.l	dmatxm.l,a5			; FA75B2
	bsr.w	dspmsg				; FA75B8
	bra.w	sccdone				; FA75BC  no flag set
```

Fix: `move.b #4,erflg10.w` (or any non-zero value) before each
`bra.w sccdone`, and a message of its own.

### SCC: the LAN loopback result overwrites the channel A internal-loopback flag
- Module / address: scc, $FA7358 (erflg0 = A internal) then $FA7400 (erflg0 = LAN)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SCC.S `lanck`: `move.b d6,erflg0`)

`erflg0` holds the A internal-loopback result. `lanck` then stores the LAN
loopback result into the same byte with `move.b`, not `or.b`. If A's
internal loopback fails (the message is printed) but the LAN loop and
`sccmcl` pass, `erflg0` becomes 0 and `sccdone` shows PASS under an error
message. Also, any LAN loopback failure (data compare, overrun, time-out)
is reported as "LAN has no loopback connector".

```asm
	move.b	d6,erflg0.w			; FA7358  A internal loopback
	...
	bsr.w	sccasn				; FA73FC  LAN loopback
	move.b	d6,erflg0.w			; FA7400  overwrites it
```

Fix: `or.b d6,erflg0.w` at $FA7400 (keeping d6 for the branch), or give
the LAN test a flag of its own.

### SCSI: the compare cannot see faults that corrupt both directions, or DMA data that never lands
- Module / address: scsi, scsiseq $FA4FF0-$FA50C4
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon for the read-write-read scheme (SCSI.S `scsitst`); the stale-buffer part has no counterpart (the Falcon has no PIO phase)

Every check is "read block(s) -> buf, write buf back, read -> buf1, compare
buf1 with buf". There is no known pattern. A stuck SCSI data line, a common
cable or terminator fault, corrupts the first read, writes the corrupted
data back to blocks 0-63, and corrupts the second read the same way. The
compare passes and the disk's boot sector and partition table are
destroyed. So the test is not "non-destructive" on exactly the hardware it
is meant to find. Also, the DMA phase starts with buf and buf1 already
holding identical data from the 32 KB PIO phase, and nothing clears them.
A DMA that reaches count zero but stores to the wrong address (address
counter fault) leaves both buffers untouched, and the compare passes. The
DMA write would then copy the wrong memory to the disk.

```asm
	bsr.w	scsi_ck1			; FA5070  PIO 32K compare: buf == buf1 now
	bne.w	scsi_prgerr			; FA5074
	bsr.w	dmaset_r0			; FA5078  DMA into the same, uncleared buffers
	...
	bsr.w	scsi_ck1			; FA50C0  DMA compare
```

Fix: fill buf1 (and buf before the DMA read) with a pattern such as the
complement of the expected data before each read. Keep a RAM copy of the
original blocks and compare against it.

### SCSI: four DMA error messages can return "no error"
- Module / address: scsi, scsifail $FA5874 via sce_nzboth/sce_nzscsi/sce_nzdmac/scsilock
- Kind: false-pass
- Status: CORRECTED
- Known-issues entry: scsi "On the NOT RESPONDING path, if `sdmactl` reads 0…"
- Falcon: fixed in Falcon (SCSI.S `scsilock` returns `move.l #$ff,d0`)

`dspmsg` and the fail path of `dsppf` preserve d0, so `neg.l d0` negates the
`sdmactl` word read at $FA55D2. In every row where `sdmactl` bit 6 = 0 (the
three "NOT COUNTED TO ZERO" messages and NOT RESPONDING), bits 7 and 6 are
both 0. So d0 is 0 whenever the control register's enable/direction bits
(written $0002/$0003) do not read back. `neg.l` then leaves Z=1 and N=0,
`scsiseq` falls through `bmi`/`bne`, and the pass continues to the next
transfer after printing a fail. The problem is not limited to NOT
RESPONDING. If bits 1-0 do read back (unverified on a TT), d0 = 2 or 3 and
the error is seen.

```asm
	move.w	sdmactl.w,d0			; FA55D2
	...
scsifail:
	...
	neg.l	d0				; FA5874  0 stays 0
	rts					; FA5876
```

Fix: `moveq #-1,d0` instead of `neg.l d0`.

### VME RAM test: no address-line test
- Module / address: vme, $FA7DF2 (`bsr hilo`)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new (related: ram "aliasing above A16 not detected")
- Falcon: no counterpart

The RAM module's `tstblk` runs `hilo` and then `addrtst`. The VME RAM test
calls `hilo` alone: alternating $AAAA/$5555 words, all written and then all
read. A board with a dead or shorted VME address line, or one smaller than 1 MB
that wraps, aliases words that hold the same pattern, and it passes.

```asm
	bsr.w	hilo				; FA7DF2  data pattern only
	bsr.w	chkstk				; FA7DF6
```

Fix: call `tstblk`-style `addrtst` (or an address-in-address pattern) after
`hilo`.

### RS232: the "odd parity" rate test never enables parity
- Module / address: serial, $FA3066 then `setbps` at $FA3082 (setbps $FA0678)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SERIAL.S `move.b #$9c,ucr(a0)` then `repeat: bsr setbps`; INIT.S `setbps` writes $98)

UCR is set to $9C (odd parity) once, before the loop. Each pass of `rsrept`
then calls `setbps`, which writes UCR=$98 (no parity). The seven rates run
8N2, the MFP parity generator and checker are never exercised, and S3 can
never be set.

```asm
	move.b	#$9c,$28(a0)			; FA3066  odd parity
rsrept:
	move.b	index1.w,d0			; FA307E
	bsr.w	setbps				; FA3082  -> UCR = $98 again
```

Fix: write UCR=$9C after `bsr setbps` inside the loop.

### SCC: receive errors in the interrupt test are ignored unless Tx also timed out
- Module / address: scc, $FA787A-$FA7886 (scci)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SCC.S `scci` lines after `txwt1`)

The ISR ORs RR1 framing/overrun/parity bits into `rxstat`. `scci` copies
`rxstat` to d6 only on the Tx-time-out path, and there it replaces the
time-out code. When all 512 bytes arrive, a framing error on a byte with
the right data is never reported. A lost byte still fails, through the
count.

```asm
	cmpi.l	#$a78,templ.w			; FA7870
	beq.s	txdone				; FA7878  rxstat not checked
	move.b	#1,d6				; FA787A
	cmpi.b	#0,rxstat.w			; FA787E
```

Fix: `or.b rxstat.w,d6` at `txdone`.

### RS232: interrupt-test receive errors are never checked and leak into the overrun check
- Module / address: serial, $FA30C8 (clr rsistat), $FA3144 (btst #6,rsistat)
- Kind: false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SERIAL.S, same sequence)

`rcvrint` ORs RSR error bits into `rsistat` throughout the 256-byte
interrupt test. Nothing checks them, and only the last byte ($FF) is
compared. `rsistat` is not cleared before the overrun test, so an overrun
during the interrupt test (bit 6) makes the overrun check pass even if the
rx-error interrupt (channel 11) never fires.

```asm
	clr.b	rsistat.w			; FA30C8
	...
ovr2:	...
	btst	#6,rsistat.w			; FA3144  may be left over from the interrupt test
```

Fix: test `rsistat` after `ridone`, then `clr.b rsistat.w` before `ovr1`.

---

## Possible false fails (timing)

### SCSI: a fixed delay is the only allowance for a 32 KB DMA
- Module / address: scsi, $FA55CA (scsiwait -> wait100)
- Kind: false-fail
- Status: SUSPECTED
- Known-issues entry: new (design note "uncalibrated loops")
- Falcon: fixed in Falcon (SCSI.S `scsiwait` polls GPIP5 up to $1000 x `wait`)

The code waits `wait100` (100 x 1000 `subq.l`/`bne`) and samples GPIP and
`sdmactl` once. A drive slower than that (seek, spin-up, a sleeping or
removable drive, a slow emulator) fails with a "NOT COUNTED TO ZERO" or
"NOT RESPONDING" message on good hardware. Measuring `wait100` on a real TT
(it is uncached from the cartridge) against a slow drive would settle it.

```asm
scsiwait:
	bsr.w	wait100				; FA55CA
	move.b	mfp2.w,d1			; FA55CE
	move.w	sdmactl.w,d0			; FA55D2
```

Fix: poll GPIP7 / `sdmactl` bit 6 with a counted time-out.

### VME: the tail delay may miss the last receive interrupts
- Module / address: vme, $FA80AC (`bsr wait`)
- Kind: false-fail
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: no counterpart

The check is for exactly $2000 interrupts. When the loop ends, the last
one or two characters are still being shifted. Only one `wait` (1000
`subq.l`/`bne`, roughly 0.25-1 ms) covers them. At the card's rate (TC=4,
so PCLK/192) that is marginal if the Xycom PCLK is low. A short count fails
with $1FFE or $1FFF. Measuring `wait` and knowing the card's PCLK would
settle it.

```asm
	bsr.w	wait				; FA80AC
	move.w	#7,d3				; FA80B0
```

Fix: poll until `icnt6` = $2000 or a counted time-out.

### RS232: the interrupt-transfer time-out depends on poll speed
- Module / address: serial, $FA30CC-$FA30E2 (rcvint)
- Kind: false-fail
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: also in Falcon (SERIAL.S `move.w #54000,d3`)

256 characters at 9600 bps 8N2 take about 293 ms, so the 54000-poll loop
needs at least 5.4 µs per poll. The loop is 7 instruction words plus one
RAM read, fetched uncached over the 16-bit cartridge port. It may well run
faster than that on a TT, which would give "S5 RS232 IRQ" on good hardware.
Timing the loop on a real TT would settle it.

```asm
	move.w	#$d2f0,d3			; FA30CC  54000
rcvint:
	cmpi.b	#$ff,rcvbyt.w			; FA30D6
	beq.s	ridone				; FA30DC
	subi.w	#1,d3				; FA30DE
	bne.s	rcvint				; FA30E2
```

Fix: time out with an MFP timer, or with a count derived from the
character time.

---

## Wrong display

### SCSI: the status code is always printed as 00
- Module / address: scsi, $FA5836-$FA584E (scsi_err)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SCSI.S `scsi_er0` loop)

`scsi_err` prints its prefix with its own loop, `move.b (a5)+,d1`, which
ends with d1.b = 0 (the terminator). The high byte of d1 was the status
word's 0. So `rol.w #8,d1` / `move.b d3,d1` gives $00MM, and the status byte
is lost. On the TT this message is followed by the crash above. On the
Falcon, which does not crash, the user sees "00mm".

```asm
	move.w	(sp),d1				; FA57BC  d1 = $00SS
scsi_er0:
	move.b	(a5)+,d1			; FA5836  overwrites SS
	...
	rol.w	#8,d1				; FA584A  $0000
	move.b	d3,d1				; FA584C
	bsr.w	dspwrd				; FA584E  prints 00mm
```

Fix: `move.w (sp),d1` again before `rol.w` (or use `dspmsg` for the
prefix).

### SCSI: the MFP2 GPIP decode messages cannot all be right
- Module / address: scsi, $FA55DE-$FA5654 (scsiwait), strings $FAD18D-$FAD356
- Kind: wrong-display
- Status: CORRECTED
- Known-issues entry: scsi "DMAC and NO-INTERRUPTS are swapped"
- Falcon: no counterpart (the Falcon uses ACSI DMA and GPIP5 only)

GPIP7 is the 5380 IRQ and GPIP5 is the SCSI DMA controller (MFP2 channels
15 and 7). With GPIP7=1, GPIP5=1 is labelled "SCSI IRQ" and GPIP5=0
"BOTH". With GPIP7=0, GPIP5=0 is labelled "NO INTERRUPTS" and GPIP5=1
"DMAC". The first pair needs GPIP5 to be active-low, the second
active-high. No polarity makes all eight texts right, so two of them are
always wrong, whichever polarity the hardware has. The row's specific claim
(DMAC/NO-INTERRUPTS swapped) is correct only if GPIP5 is active-low.
Measuring the GPIP5 level during a DMA bus error would settle which pair is
wrong.

```asm
	btst	#7,d1				; FA55DE  GPIP7
	beq.s	sw_s0				; FA55E2
	btst	#5,d1				; FA55E4  GPIP5 = 1 -> "SCSI" texts
	...
sw_s0:
	btst	#5,d1				; FA5626  GPIP5 = 1 -> "DMAC" texts
```

Fix: decode the levels with one polarity and pick the strings to match.

### MIDI: framing and overrun errors are always reported as "M0 not received"
- Module / address: midi, $FA2E08 (miderr); ISR excep astatus $FA126E-$FA127C
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (MIDI.S `miderr: move.b comstat(a1),d3`; EXCEP.S `mk1` writes $96)

`midin` checks the status that the ISR saved at record+$1C. `miderr` instead
decodes the live ACIA status register (`0(a1)`, a1 = $FFFFFC04); the comment
"saved ACIA status (record +$1C)" is wrong. By the time `miderr` runs, the
ISR's `astatus` has seen the error bit and master-reset the ACIA, so no
error bits remain. M2/M4 are never printed, and M0 is shown instead. `astatus`
also re-programs the MIDI ACIA to $96 (/64, 7812.5 baud, the keyboard
setting) rather than the test's $95 (/16, 31250).

```asm
miderr:
	move.b	0(a1),d3			; FA2E08  live status, not $1C(a0)
```

Fix: `move.b $1c(a0),d3` (a0 = $650 after `midiptr`).

### RS232: underrun/overrun-interrupt failures print no message; S7/S8 are unreachable
- Module / address: serial, $FA3106, $FA314C; rserror loop $FA3184-$FA3198
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SERIAL.S, `n_of_e` = 13)

The missing-underrun and missing-overrun cases set `erflg1` bits 6 and 7.
The message loop covers bits 0-12 only, so it prints just "Fail". The
messages that fit, "S7 RS232 Transmit error interrupt" and "S8 … Receive
error interrupt", are mapped to `erflg0` bits 6/7, which nothing sets. "SC …
input shorted" (`erflg1` bit 4) is never set either.

```asm
	bset	#6,erflg1.w			; FA3106  no message
	...
	bset	#7,erflg1.w			; FA314C  no message
	...
	cmp.w	#$d,d0				; FA3194  bits 0-12 only
```

Fix: set `erflg0` bits 6/7 instead (the S7/S8 slots).

### SCC: the LAN modem-line messages name RTS, but the code drives DTR
- Module / address: scc, $FA77C2 / $FA77E6 (sccmcl), strings $FADE0B / $FADE35
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SCC.S `landcd`/`landcdn`)

WR5=$68 / $E8 toggles bit 7 (DTR). RTS (bit 1) stays off. The messages say
"DCD IS ACTIVE WITHOUT RTS ON" and "RTS IS ACTIVE BUT DCD IS NOT RESPONDING".

```asm
	move.b	#$e8,(a0)			; FA77E6  DTR on
```

Fix: change the texts to DTR.

### VME: "Pass: 0x" is always 0 and RR2 is never checked
- Module / address: vme, $FA806C-$FA8082; $FA8038-$FA8046
- Kind: cosmetic
- Status: CONFIRMED
- Known-issues entry: vme "Pass: 0x always prints 0 … RR2 never checked"
- Falcon: no counterpart

`nPassNo` is cleared and printed, and never incremented. RR2 is printed and
never compared. A wrong vector would still fail the test through the
interrupt counts, so this gives no false pass.

```asm
	move.l	#0,nPassNo.w			; FA806C
	move.b	$feff000d.l,d5			; FA8040  RR2, display only
```

Fix: `cmpi.b #$c0,d5` / fail, and drop or implement the pass counter.

### SCC: `sccresid` clobbers a0, so the final WR1=0 goes to the DMA pointer
- Module / address: scc, $FA79CC (sccresid) -> $FA79D4 (scdix)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart

`sccresid` loads a0 with `#sccdmap` ($FF8C01), or with an address in RAM
when the residue path applies. `scdix` then writes $01,$00 "to WR1" through
a0, so it writes the DMA pointer's top byte instead. SCC channel A is left
with WR1=$E0 (W/REQ DMA request enabled) until the next reset.

```asm
	bsr.w	sccresid			; FA79CC  a0 := sccdmap
	bsr.w	scccmpb				; FA79D0
scdix:
	move.b	#1,(a0)				; FA79D4  meant for SCC A control
	move.b	#0,(a0)				; FA79D8
```

Fix: save/restore a0 in `sccresid`, or reload `lea sccbase.l,a0` at `scdix`.

### SCC: "$1000000-poll" receive time-outs are 65536 polls
- Module / address: scc, $FA7706-$FA7714 (sccasn); $FA7D5C-$FA7D6C (dporttst)
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SCC.S `scst2: move.l #$ffffff,d7`)

`dbra` decrements only the low word, so `move.l #$ffffff,d7` gives 65536
iterations, not 16 M. That is still many character times at 9600/19200
bps, so this has no functional effect. Only the intent and the comments are
wrong.

```asm
	move.l	#$ffffff,d7			; FA7706
scst2a:	...
	dbra	d7,scst2a			; FA7714  word counter
```

Fix: use `subq.l #1,d7` / `bne`, or fix the comment.

### MIDI: the parity error message is never printed
- Module / address: midi, $FA2E44
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (MIDI.S `mtst2`)

`a5` is loaded with `mparity`, but there is no `bsr dspmsg`. With $95
(8N1) there is no parity anyway, so M3 cannot happen.

```asm
	bset	#1,erflg2.w			; FA2E3E
	movea.l	#mparity,a5			; FA2E44  never printed
```

Fix: add `bsr.w dspmsg`, or drop M3.

### MIDI input ring overlaps the RAM/VME error log
- Module / address: midi minit ring $550-$5CF / $5D0-$64F; vme error log $538-$600 ($FA7DE6/$FA7DEC)
- Kind: wrong-display
- Status: SUSPECTED
- Known-issues entry: new
- Falcon: no counterpart (no VME RAM test)

The MIDI ISR, which is always enabled after init, stores incoming bytes at
$550+head. The VME RAM test (like the RAM test) logs errors downwards from
$600 to $538. MIDI input during those tests corrupts logged entries. A
logged error also overwrites ring bytes. Only MIDI traffic during the test
triggers it. It was not observed.

```asm
	movea.l	#$538,a4			; FA7DE6
	movea.l	#$600,a6			; FA7DEC
```

Fix: move the error log or the MIDI rings.

### RS232: the S5 path leaves MFP channels 9 and 11 enabled
- Module / address: serial, $FA30EA-$FA30F6
- Kind: cosmetic
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (SERIAL.S, same branch)

On the time-out branch only channels 10 and 12 are disabled. The tx-error
and rx-error interrupts stay enabled after the test. Their handlers are
installed, so nothing breaks.

```asm
	moveq	#10,d0				; FA30EA
	bsr.w	disint				; FA30EC
	moveq	#12,d0				; FA30F0
	bsr.w	disint				; FA30F2
	bra.w	rserror				; FA30F6
```

Fix: also `disint` 9 and 11.

### VME: the two-board procedure strings are never printed
- Module / address: vme, vmeswapm $FAE098, vmeendm $FAE132
- Kind: dead-code
- Status: CONFIRMED
- Known-issues entry: vme "two-board procedure strings"
- Falcon: no counterpart

No reference to either label exists in the code. The choice between the VME
RAM and Xycom tests is fixed at power-up by `vmeramf`.

```asm
vmeswapm:
	dc.b	$d,$a,$a,$a,9,9,'To complete this test',...	; FAE098
```

Fix: print `vmeswapm` after the first board's PASS, and `vmeendm` after the
second.

---

## Summary

| # | Finding | Module / addr | Kind | Status | Falcon |
|---|---|---|---|---|---|
| 1 | Non-zero SCSI status returns to $00SS00FA | scsi $FA57BE/$FA5862 | crash | CONFIRMED | fixed |
| 2 | busvec left at xycnobd; later bus errors crash | vme $FA7E1E | crash | CORRECTED | none |
| 3 | Ch A special-receive vector -> ch B handler, interrupt storm | scc sccvtb/$FA7BF2 | hang | NEW | also |
| 4 | VME RAM test leaves vblvec=vblkram; T1 then hangs | vme $FA7DC4 | hang | NEW | none |
| 5 | DMA error leaves 5380 in DMA mode; next pass hangs on BSY | scsi $FA5640-$FA565C | hang | NEW | fixed |
| 6 | Selection time-out leaves SEL asserted; next arbitration hangs | scsi $FA5718/$FA590A | hang | NEW | fixed |
| 7 | BSY/AIP/REQ waits unbounded; PIO loops unbounded | scsi $FA5696… | hang | CONFIRMED | fixed |
| 8 | scrxmt no time-out | scc $FA7746 | hang | CONFIRMED | fixed |
| 9 | Xycom Tx loop no time-out | vme $FA8098 | hang | CONFIRMED | none |
| 10 | MIDI TDRE wait, RS232 overrun waits unbounded | midi $FA2E9A, serial $FA311E | hang | NEW | also |
| 11 | DMA pointer failure: no flag, DMA tests skipped | scc $FA75A6 | false-pass | CONFIRMED | none |
| 12 | LAN result overwrites A internal-loopback flag | scc $FA7400 | false-pass | NEW | also |
| 13 | Read-write-read compare blind to stuck lines / stale DMA buffers; corrupts disk | scsi $FA4FF0-$FA50C4 | false-pass | NEW | also (partly) |
| 14 | Four DMA error stubs can return d0=0 | scsi $FA5874 | false-pass | CORRECTED | fixed |
| 15 | VME RAM: no address-line test | vme $FA7DF2 | false-pass | NEW | none |
| 16 | Odd parity overwritten by setbps; parity never tested | serial $FA3066/$FA3082 | false-pass | NEW | also |
| 17 | rxstat ignored unless Tx timed out | scc $FA7870 | false-pass | NEW | also |
| 18 | Interrupt-test rsistat unchecked, leaks into overrun check | serial $FA30C8/$FA3144 | false-pass | NEW | also |
| 19 | Fixed wait100 for a 32 KB DMA | scsi $FA55CA | false-fail | SUSPECTED | fixed |
| 20 | One `wait` for the last Xycom interrupts | vme $FA80AC | false-fail | SUSPECTED | none |
| 21 | 54000 polls may be shorter than 293 ms | serial $FA30CC | false-fail | SUSPECTED | also |
| 22 | SCSI status printed as 00 | scsi $FA5836 | wrong-display | NEW | also |
| 23 | GPIP decode texts inconsistent under any polarity | scsi $FA55DE | wrong-display | CORRECTED | none |
| 24 | MIDI FE/OVRN always shown as M0 | midi $FA2E08 | wrong-display | NEW | also |
| 25 | Underrun/overrun-int failures have no message; S7/S8/SC unreachable | serial $FA3106/$FA314C | wrong-display | NEW | also |
| 26 | LAN messages say RTS, code drives DTR | scc $FA77E6 | cosmetic | NEW | also |
| 27 | Pass counter always 0, RR2 unchecked | vme $FA806C/$FA8040 | cosmetic | CONFIRMED | none |
| 28 | sccresid clobbers a0; WR1=0 lands in the DMA pointer | scc $FA79D4 | cosmetic | NEW | none |
| 29 | `move.l #$ffffff` + dbra = 65536 polls | scc $FA7706/$FA7D5C | cosmetic | NEW | also |
| 30 | M3 parity message never printed | midi $FA2E44 | cosmetic | NEW | also |
| 31 | MIDI ring overlaps error log $538-$600 | midi/vme | wrong-display | SUSPECTED | none |
| 32 | S5 path leaves MFP ch 9/11 enabled | serial $FA30EA | cosmetic | NEW | also |
| 33 | Two-board VME strings never printed | vme $FAE098/$FAE132 | dead-code | CONFIRMED | none |
