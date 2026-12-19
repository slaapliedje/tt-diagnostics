# Bug hunting in Atari's TT diagnostic cartridge

*A read-through of the TT030 Field Service Diagnostic, Rev 1.5 (1991) and
Black Cat Hardware's Rev 1.6 (2016), with the source recovered in this
repository.*

Atari shipped the TT030 with a diagnostic cartridge for its service centres.
It plugs into the cartridge port, takes over the machine at reset, and
offers a menu of tests: RAM, ROM, colour, keyboard, MIDI, serial ports,
sound, timers, floppy, SCSI, the RTC, the SCC, VME. Rev 1.5 from October
1991 was Atari's last. In 2016 Black Cat Hardware patched the binary to
size TT RAM beyond 16 MB, and that patched ROM is Rev 1.6, which most TT
owners use today.

The Falcon diagnostic has been maintained since then; the TT one has not.
Now that its source rebuilds byte-for-byte from this repository, the code
can be read like any other program. This article is the result of reading
all of it, about 15,000 lines of 68030 assembly in 23 modules, looking for
bugs.

## How the hunt was done

- The code was split into four groups of modules (core/menu, floppy, I/O,
  system), and each was read instruction by instruction. The comments in
  `src/` are reconstructions, so **only the instructions counted as
  evidence.**
- Each finding is tied to ROM addresses and comes with the code excerpt
  that shows it. Where the outcome depends on hardware behaviour the code
  can't show, the finding is marked SUSPECTED and says what would settle
  it.
- The earlier, unchecked list in `KNOWN-ISSUES.md` was checked entry by
  entry: entries were confirmed, corrected, or would have been refuted
  (none were).
- Every finding was compared with Atari's Falcon diagnostic source v1.12
  (1992), a direct descendant of this code, to see whether Atari fixed it
  a year later.
- The most serious findings were then traced a second time, independently.

Nothing here was run on real hardware: this is a code review, and the
"what you'd see" parts follow from the code.

## The numbers

**122 findings** (one appears twice, from two angles):

| Kind | Count | Meaning |
|---|---:|---|
| crash | 9 | the machine ends up executing garbage |
| hang | 21 | waits forever; only a reset gets out |
| false pass | 20 | broken hardware reported as "Pass" |
| false fail | 8 | good hardware reported as "Fail" |
| wrong display | 30 | the right verdict, but a wrong or missing message, address or value |
| cosmetic | 26 | harmless oddities |
| dead code | 7 | unreachable code or text, often an unfinished feature |

| Status | Count |
|---|---:|
| new | 72 |
| confirmed (from the earlier list) | 31 |
| corrected (real, but described wrongly before) | 8 |
| suspected | 11 |

Compared with the Falcon code: **71 are still there in the Falcon
diagnostic, 17 were fixed in it**, and 32 have no Falcon counterpart (VME,
SCC DMA, TT RAM and the other TT-only parts).

The full findings, each with code, are in four reports:
[core](bughunt/core.md) · [floppy](bughunt/floppy.md) ·
[I/O](bughunt/io.md) · [system](bughunt/system.md).

## Ten that matter

### 1. A SCSI drive reporting an error crashes the diagnostic

`scsistat` reads the SCSI status byte and pushes it on the stack. When it
isn't zero, it *branches*, not calls, to the error printer, with the word
still pushed:

```asm
	move.w	d0,-(sp)			; FA5776  status byte on the stack
	...
	move.w	(sp),d1				; FA57BC
	bne.s	scsi_err			; FA57BE  status <> 0: error (word left on stack)
	move.w	(sp)+,d0			; FA57C0
	rts					; FA57C2
...
scsi_err:
	...
	rts					; FA5862  returns to $00SS00FA
```

The final `rts` pops the status word plus the top half of the real return
address, and jumps to `$00SS00FA`. For CHECK CONDITION (status $02),
probably the most common error of all, that is `$000200FA`, inside the
buffer holding the disk's block 0. A write-protected drive is enough to
trigger it. The message printed just before the crash also always shows the
status as "00": the print loop reuses `d1`.
The Falcon version pops the word.

### 2. The floppy Quick Test can retry forever

`tstrnd` picks a random track and formats it, with three tries:

```asm
tstrnd:
	move.b	#3,tempb.w			; FA6710  number of attempts
	...
	bsr.w	fmt_trk				; FA6732  format
	tst.w	d0				; FA6736
	beq.s	trnd1				; FA6738
	subi.b	#1,tempb.w			; FA673A  bad: try another track
	bne.s	tstrnd				; FA6740  ...back to the line that sets 3
```

The retry branches back to the line that resets the counter, so the limit
never applies. A disk that won't format (worn, write-protected after the
first tracks, or pulled out mid-test) loops forever, with no ESC check.
Still in the Falcon code.

### 3. The R0 error path returns to nowhere

The RAM test moves the stack around, so it pops its own return address into
`d5` on entry and pushes it back at the end, at `ramdone`. When no 256-byte
block in $500-$FFF works for its error stack, it reports R0 and then:

```asm
estkfail:
	...
	bsr.w	dsprame				; FA1B4C  print R0
	move.w	#$500,palette.w			; FA1B50  red
	movea.l	#falmsg,a5			; FA1B56
	bra.s	retram				; FA1B5C  -> dsppf -> ramexit -> rts
```

`retram` is past `ramdone`, so `d5` is never pushed back and `rts` returns
through whatever is on the stack. Rare, since it needs bad low RAM, but that
is exactly what a RAM test is for. Fixed in the Falcon.

### 4. The power-up stack test runs with an undefined limit register

Before anything else, init finds 1 KB of working RAM near $20000 for its
stack, using the general RAM routine `tstblk`. That routine records errors
on a stack between `a6` (top) and `a4` (bottom). Init sets `a6`, but never
`a4`:

```asm
	movea.l	#$200,sp			; FA01B2
	movea.l	#$800,a6			; FA01B8  error-record stack
	movea.l	#$1fc00,a0			; FA01BE
	movea.l	#$20000,a1			; FA01C4
	bsr.w	tstblk				; FA01CA  a4 = whatever it was at reset
```

After a 68030 reset, `a4` holds whatever it held before. If it is $800 or
more, every error is silently dropped and bad stack RAM passes. If it is
low, error records run down through the vectors. The retry with the next
block down also doesn't reset `a6`. Same code in the Falcon.

### 5. After the VME card test, any bus error crashes

The Xycom card probe points the bus-error vector at its "no board" handler:

```asm
	move.l	#xycnobd,busvec.w		; FA7E1E  bus error -> no board
```

Only the no-board path puts the default handler back. When a card *is*
found, the vector stays, so the next bus error anywhere goes to `xycnobd`.
That handler reloads `sp` from `a6`, which by then holds something else
(the menu uses `a6` as its command-buffer pointer). One VME test with the
card fitted, followed by any test or E-utility access that bus-errors,
and the machine crashes.

### 6. An SCC channel A receive error re-interrupts forever

The SCC interrupt vector table has one wrong entry:

```asm
sccvtb:
	dc.l	scctxb				; FADB40  channel B: tx, ext/status, rx, special
	dc.l	sccstb
	dc.l	sccrxb
	dc.l	sccspb
	dc.l	scctxa				;         channel A: tx, ext/status, rx...
	dc.l	sccsta
	dc.l	sccrxa
	dc.l	sccspb				;         ...special receive: channel B's handler
```

Channel A's special-receive condition (framing error, overrun, parity) goes
to the channel B handler, which resets channel B's error latch. Channel A's
condition stays pending, so the Z8530 interrupts again at once. The correct
handler, `sccspa`, exists in the ROM and is never used. One bad character
on port A during the interrupt test and the test hangs. The hang follows
the Z8530 manual's description; it hasn't been watched on a TT. Still in
the Falcon code.

### 7. Tests that leave a VBL handler behind make the T test hang

The timing test T1 waits for a vertical blank by setting `lcount` and
waiting for the normal VBL handler to clear it. Its time-out flag is only
cleared by a timer A interrupt that is never enabled, so the time-out can't
fire:

```asm
	move.b	#1,lcount.w			; FA390C  VBL handler clears it
vloop:
	tst.b	lcount.w			; FA3916
	beq.s	vb1				; FA391A
	tst.b	timout.w			; FA391C  never cleared
	bne.s	vloop				; FA3920
```

Two other tests install their own VBL handler (the blinking `*`), which
doesn't touch `lcount`, and don't put the normal one back:
- the **VME RAM test**, always ($FA7DC4);
- the **RAM test**, when 20 or more errors fill its error stack.

Run either before T (by hand, or in the Q/Z test sequences) and T1 hangs
with a blinking star. T2 and T3 have the same dead time-out.

### 8. The RTC test leaves the clock in BCD mode

TOS keeps the MC146818 in binary mode: its BIOS `CLOCK.S` writes register
B as `%10001110`, "DM=binary, 24hr". The RTC test reprograms registers A
and B for its interrupt tests and leaves B at $12, which is BCD mode. TOS
then reads BCD values as binary, so the date and time go wrong until they
are set again.

The test is also more lenient than it looks. Its interrupt handler reads
register **B** where it should read **C**, so the interrupt flags are never
cleared and each sub-test can pass on a flag left over from the previous
one. And the 1-second wait for timer A has no time-out: if it hangs, the
NVRAM and clock have already been overwritten.

### 9. The 64K-boundary RAM test overlaps its own stack

By the time the 64K test runs, `sp` has been set to $20000, and the test
writes markers into the last 256 bytes of every 64K block, including
$1FF00-$1FFFF:

```asm
	movea.l	#$20000,sp			; FA19A8  new stack top $20000 (tested area)
	...
	bsr.w	stacker				; FA1A40  pushes $00FA1A44 at $1FFFC
```

The first real error pushes a return address over the markers at
$1FFFC-$1FFFF, which then show up as two extra errors. An interrupt in that
window (an IKBD byte, say) leaves an exception frame there and produces
errors on good RAM. These errors are also labelled R3, the video-block
code, because the TT version sets the wrong type (the Falcon uses R4).

### 10. The one bug in the Rev 1.6 patch

Black Cat's patch replaces two calls: the TT RAM sizing loop (now up to
1 GB) and the RAM-size printer (now any number of digits). Both are
correct, checked down to the bus-error path. There is one regression. In
1.5, `dspramsz` saves the cursor, prints the size in the top-right corner,
and puts the cursor back. The 1.6 replacement for the ST RAM line,
`bchstmb`, moves the cursor and doesn't restore it:

```asm
	subi.w	#1,v_cur_cy.w			; FA834E  dead store
	jsr	move_cursor.l			; FA8354  cursor to (35,0); not restored
	...
	jsr	dspmsg.l			; FA836A  "MBytes ST RAM."
	rts
```

So in 1.6, the ST RAM "Pass"/"Fail" and the TT RAM error lines that follow
are printed in the header rows, after "MBytes ST RAM.", instead of in the
test area, and in the Q/Z sequences the next test's first lines can be
overwritten. The TT RAM line is fine: it still goes through `dspramsz`,
which restores the cursor around the new printer.

## "Pass" doesn't always mean pass

For anyone using the cartridge to check a machine, the false passes matter
most. Some of the clearer ones:

| Test | What gets through | Where |
|---|---|---|
| SCSI read/write | The compare can't see a stuck SCSI data line. The DMA phase reuses buffers that the PIO phase has already filled with matching data, so DMA data that never arrives still passes. The test also writes the corrupted data back over blocks 0-63 of the disk. | scsi $FA4FF0-$FA50C4 |
| VME RAM | Data patterns only, no address test: aliased address lines pass | vme $FA7DF2 |
| TT RAM | Only checkerboard and the low 16 address bits: banks whose A16+ lines alias pass | ram $FA1C1A |
| TT RAM size | No alias check at init, so RAM that wraps instead of bus-erroring is sized wrong (1.5 and 1.6) | init $FA02C6 |
| RS232 parity | Odd parity is set, then reset by `setbps` before every speed: parity is never tested | serial $FA3066 |
| SCC DMA | A failed DMA pointer read-back prints a message but sets no error flag, and skips both DMA tests: "Pass" | scc $FA75A6 |
| SCC LAN | The LAN result overwrites channel A's internal-loopback error flag | scc $FA7400 |
| Floppy side select | The WD1772 doesn't compare the side byte, so the check can't fail; a single-sided drive is reported double-sided | hflop $FA65EA |
| Floppy HD | Only sectors 1-9 of an 18-sector track are ever compared | hflop $FA6898 |
| Floppy Quick Test | One bad sector on track 0, 1 or 79 ends the side test early with "Pass" | hflop $FA69AE |
| ST RAM copy | Copy-verify failures paint the screen red but don't set the error flag: "Pass" under an R1 error | ram $FA1D9E |

And some false fails on good hardware:
- **Floppy interchange test:** with drive A flagged HD, drive A runs at the
  HD clock and drive B at DD, so after the swap each disk is read at the
  wrong rate.
- **Floppy exerciser:** tracks marked bad during formatting are skipped,
  but the compare still runs on a stale buffer: nine "F6 Read compare
  error" lines per bad track, every pass.
- **ROM timing test:** after a failed run, wait states are left off, which
  can upset later tests.
- **Timing loops:** several time-outs are fixed loop counts, calibrated for
  a stock 32 MHz TT running from ROM. An accelerated TT or a clone can fail
  them on good hardware (VME interrupt tail, RS232 interrupt transfer,
  SCSI DMA wait). See [HARDWARE-REQUIREMENTS.md](HARDWARE-REQUIREMENTS.md)
  §6.

## Found after publication

jradomski read the source after this article came out and sent two
corrections. Both of the fixes below are his. Both were tried in Hatari on
a patched Rev 1.6 build.

### Backspace past the top of the screen

This review had the console's `bckup` routine down as cosmetic and
unreachable. It isn't.

`bckup` moves the cursor one cell left. At column 0 it moves up a row,
but it reads the last-column number with `move.b` from a word variable,
gets 0, and lands on column 0 instead of 79. At (0,0) nothing stops it:
the row becomes -1, and the cursor address lands about 80 MB past the
screen ($0500FB00).

You can reach it at the floppy track prompt: F, RETURN, 2, A. The prompt is
50 characters wide, so type 30 or more characters to wrap the line, then
hold backspace. Each backspace blanks column 0 one row higher ("Enter",
"Disk A or B?", "Read analog...") until the cursor goes off the top and
the blanks are written into TT RAM space. In Hatari the cartridge keeps
running with the cursor on row $FFFF. On a real TT the write probably bus
errors, or with more than 64 MB of TT RAM silently changes memory (not
tried on hardware). The Falcon diagnostic has the same code.

```asm
bckup1:	subq.w	#1,d1		;prev. line
	bmi.s	bckup3		;already at top-left (0,0)? do nothing
	move.w	v_cel_mx,d0	;last col. of prev. line
bckup2:	bsr	move_cursor
bckup3:	rts
```

With this fix, backspace follows a wrapped entry back across the line
break and stops at the end of the prompt.

### The power-up data test's all-ones write

At power-up the cartridge tests the data lines at address 8: it writes 0,
should then write $FFFF, then walks a 1 and a 0 across the word. A wrong
branch means $FFFF is never written. The review found this but suggested
rewriting the logic. Changing one branch is enough:

```asm
	tst.w	d0
	bne.s	tstdl		; was beq.s
	moveq	#-1,d0		; 0 written: now all ones
	bra.s	tstd0
```

Details: [core report](bughunt/core.md#backspace-at-column-0-goes-up-a-row-to-column-0-and-at-00-to-row--1),
[data test](bughunt/core.md#power-up-data-test-never-writes-ffff).

## What Atari fixed for the Falcon, and what it didn't

The Falcon diagnostic is this code a year later. Of the TT findings with a
Falcon counterpart, Atari fixed 17. Most of them are SCSI:
- the status-stack crash;
- the 5380 left in DMA mode, or with SEL asserted, after an error, which
  hangs the next pass;
- the unbounded bus waits;
- error stubs that could return "no error".

The R0 return-address bug, the SCC receive time-out and the joystick port
writes were fixed too. The other 71 were carried over unchanged: the floppy
retry loop, the stack-test `a4`, the SCC vector table, the RS232 parity,
the RTC handler. So a fix made here may well belong in the Falcon
diagnostic too.

## If you're making Rev 1.7

A suggested order, roughly by how much each costs a technician:

1. **Crashes:**
   - the SCSI status stack;
   - the VME `busvec`;
   - the R0 path;
   - the `~` key (jumps to whatever `d4` holds);
   - the P entry in the cartridge jump table (enters the joystick test
     without its setup).
2. **Hangs a user can hit in normal use:**
   - the floppy retry counter;
   - the VBL handlers left behind;
   - T1-T3 time-outs that can't fire;
   - the SCC channel A vector.
   Then give every hardware wait a time-out, using the MFP timers rather
   than loop counts, so the cartridge also behaves on accelerated TTs and
   FPGA re-implementations.
3. **False passes,** from the table above.
4. **Leave the machine as you found it:**
   - RTC mode and registers;
   - wait states;
   - the SCSI bus;
   - interrupt masks.
5. **The 1.6 cursor regression:** save and restore `v_cur_cx`/`v_cur_cy` in
   `bchstmb`, as `dspramsz` does.

`src/` builds Rev 1.6 with `BCH2016=1`, and `git diff v1.5-exact` shows
every change against Atari's code. The reports linked above have a
suggested fix for most findings.

---

*Every finding was traced in the instructions, but none has been
reproduced on a TT yet. If you can confirm or refute one on real hardware,
please open an issue.*
