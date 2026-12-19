# Bug hunt: core modules (init, menu, excep, wr, console, bch2016)

Scope: src/init.s, src/menu.s, src/excep.s, src/wr.s, src/console.s,
src/bch2016.s. Each finding was traced through the instructions. Where the
outcome depends on something the code cannot show (register contents at
entry, hardware faults), that condition is stated.

---

### Stack-block test at power-up runs with an undefined error-stack limit (a4)
- Module / address: init, $FA01B8-$FA01E8 (vecinit/tststack), with ram `stacker` $FA1DCC and `tstblk` $FA1B90
- Kind: crash | false-pass
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (INIT.S tststack: a7/a6 set, a4 never set)

`tststack` calls the R test's `tstblk` with a6 = $800 as the error stack but
never loads a4, which `stacker` and `tstblk` use as the "error stack full"
limit (`cmpa.l a4,a6 / ble`). a4 holds whatever it held before the jump to
the cartridge. There are three cases:
- a4 >= $800 (signed): no error is ever recorded, and `tstblk` skips
  `addrtst` after `hilo`. The first block is always accepted, so bad stack
  RAM passes.
- a4 below about $200, or negative (it is $FFFFFA01 after any `fatal`
  pass, because `fatal` loads a4 = MFP): a bad block logs one 10-byte record
  per bad word, downward from $800. A stuck bit gives up to 512 records per
  pass, so the records run into the live stack at $1EC-$1FF (sp = $200) and
  the vectors below it. Execution then returns into error-record data
  (crash).
- In between: the test works, but a6 is not reset between blocks. After one
  error in $1FC00-$1FFFF, every lower block "fails" too (a6 & $3FF != 0),
  so the step-down retry never helps and the code always ends in fatal4.

```asm
	movea.l	#$200,sp			; FA01B2  temporary stack below the variables
	movea.l	#$800,a6			; FA01B8  error-record stack for tstblk
	...
tststack:
	bsr.w	tstblk				; FA01CA
	move.w	a6,d0				; FA01CE
	andi.w	#$3ff,d0			; FA01D0
	beq.s	setstack			; FA01D4
	suba.w	#$400,a0			; FA01D6
stacker:
	cmpa.l	a4,a6				; FA1DCC  error stack full?
	ble.s	stackx				; FA1DCE
	move.w	d7,-(a6)			; FA1DD0
```

Fix: before `tststack`, add `movea.l #$600,a4` (room for 51 records, kept
above the stack at $200). Inside the loop, reload `movea.l #$800,a6` before
each `bsr tstblk`.

### fatal4 (no good stack RAM) reports nothing anywhere
- Module / address: init, $FA0460 (fatal4)
- Kind: hang (silent loop)
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (INIT.S fatal4; its comment "#2,consol ;enable RS232 display out" contradicts DEFS.S "bit 1 set=RS232 loopback")

The comment says "console to RS232", but `consol` = 2 sets bit 1, and
`ascii_out` ($FA49DA) and `clearsc` take bit 1 set to mean RS232 output
OFF. The screen does not work either: fatal4 runs before `setdsp`/`esc_init`,
low RAM was cleared at $FA014A, so all console variables are 0 and
`ascii_out` draws nothing (`v_fnt_nd` = 0). On top of that, `chkstk` treats
the error stack as empty when a6 >= a4+$C8. That matches the R test's layout,
not init's (top = $800, a4 undefined: see above), so usually nothing is
popped at all. Result: no red screen, no message, no serial output, and an
endless retest (`bra tstdat`). If `chkstk` does print a record, the first LF
scrolls with all-zero variables: `blnk_blt` writes a word to address 0, which
bus-errors on a TT (the I7 check depends on that). `excep2` then prints CR/LF
the same way, the bus errors nest until the stack runs into ROM, and the CPU
halts on a double bus fault.

```asm
fatal4:
	move.b	#2,consol.w			; FA0460  bit 1 set = RS232 output OFF
	moveq	#2,d0				; FA0466
	bsr.w	setbps				; FA0468
	bsr.w	chkstk				; FA046C
	bra.w	tstdat				; FA0470
```

Fix: report through the no-RAM `fatal` path instead (`movea.l #<new
"I4 no stack RAM" msg>,a5 / bra fatal`), or clear `consol`, run
`setdsp`/`esc_init` first and print from a known top (a6 vs $800).

### `~` at the menu prompt jumps to whatever d4 holds
- Module / address: menu, $FA0D76 (jmpd4)
- Kind: crash
- Status: CONFIRMED
- Known-issues entry: "menu `~` key $FA0D76"
- Falcon: no counterpart (Falcon MENU.S getbuf has no `~`/d4 hook)

`getbuf` sends '~' to `movem.l d4,-(sp) / rts`. Nothing in getbuf, conin or
the menu sets d4. After power-up it holds what the timing test left (timer.s
reads video counters and checksums into d4); later it holds whatever the last
test left. On a real TT the jump lands in data or the screen. The usual
outcomes are E9 with a halt, or an odd address giving "EA Address Error"
twice and a halt.

```asm
jmpd4:
	movem.l	d4,-(sp)			; FA0D76
	rts					; FA0D7A
```

Fix: delete the `cmpi.b #$7e,d0 / beq.w jmpd4` pair at $FA0CCE.

### Cartridge jump table P entry enters joytst with a0/a1 unset
- Module / address: init, $FA0032 (jmptab) -> joy $FA401C
- Kind: crash
- Status: CONFIRMED
- Known-issues entry: "jump table $FA0032"
- Falcon: no counterpart (no jmptab in Falcon INIT.S)

The table's P entry is `bra.w joytst` ($FA401C). The menu runs `portst`
($FA3F9A), which sets up the PSG pointers first. `joytst` calls `ikbdput`,
which saves and restores a0/a1, and then does `move.b #7,(a1)` /
`move.b #$c0,(a0)` through the caller's registers. That writes to wild
addresses. The table is not referenced inside the ROM, so only external code
that calls $FA0032 is affected.

```asm
	bra.w	joytst				; FA0032
joytst:
	move.w	#$2400,sr			; FA401C
	...
	move.b	#7,(a1)				; FA402A  a1 = caller's
	move.b	#$c0,(a0)			; FA402E
```

Fix: `bra.w portst` at $FA0032.

### Microwire handshake has no time-out (power-up hang)
- Module / address: init $FA039E (psgint, first `voltone`); the loops are in audio `mwwrite` $FA371C/$FA3722
- Kind: hang
- Status: CONFIRMED (the address in the list is psgint's start; the wait loops are in audio)
- Known-issues entry: "init $FA0362, audio $FA3712"
- Falcon: fixed in Falcon (INIT.S psgint `voltone` calls commented out)

The code waits for `mwdata` to read 0 and then for `mwmask` to read $7FF
again, with no limit. If the microwire never shifts, the diagnostic hangs
before "Checking Bus error handling" is printed. Six calls are made at power-up.

```asm
mwwait1:
	tst.w	mwdata.w			; FA371C
	bne.s	mwwait1				; FA3720
mwwait2:
	cmpi.w	#$7ff,mwmask.w			; FA3722
	bne.s	mwwait2				; FA3728
```

Fix: count each wait down (e.g. `move.w #$ffff,d7 / ... / dbra d7`) and
report an audio error on time-out.

### setdsp waits for the video counter with no time-out
- Module / address: init, $FA061A-$FA0630 (wtvb/wtvb1/wtvb2)
- Kind: hang
- Status: CONFIRMED
- Known-issues entry: "init setdsp $FA061A"
- Falcon: also in Falcon (INIT.S setdsp wtvb..wtvb2)

Three open loops wait for the counter bytes $01/$00/$00. Dead video timing
hangs init before "Hello World", with nothing on the screen or the serial
port. As a side note, the last loop also matches $010100, $010200 and so on,
so it is not a strict frame-start wait.

```asm
wtvb:
	cmpi.b	#1,5(a2)			; FA061A
	bne.s	wtvb				; FA0620
```

Fix: bound each loop with a counter and fall through (video is not needed for
the serial report).

### ACIA interrupt handler loops forever if the IRQ line stays low
- Module / address: excep, $FA121A-$FA124A (midikey)
- Kind: hang
- Status: NEW (triggers only on a hardware fault)
- Known-issues entry: new (noted in excep.md, not in the list)
- Falcon: also in Falcon (EXCEP.S midikey)

The handler repeats while MFP GPIP4 reads low. `astatus` clears only
conditions it can see in an ACIA status register. If GPIP4 is held low with
neither ACIA showing IRQ (a stuck line, a faulty ACIA or MFP input), the CPU
stays in the level-6 ISR for good, and the keyboard test can never report
the fault.

```asm
	btst	#4,0(a1)			; FA1242  GPIP bit 4
	bne.s	midiky1				; FA1248
	bra.s	midiky2				; FA124A
```

Fix: limit the loop to a few passes, then disable channel 6 and flag a
keyboard/MIDI error.

### Handlers that resume with RTE corrupt the interrupted code's registers
- Module / address: excep, $FA1036 (spuri), $FA1048 (autov), $FA0F8A/$FA1000 (excep2/excep3)
- Kind: crash | wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (EXCEP.S spuri/autov/excep2)

`spuri` and `autov` load a5 with their message, call `dspmsg` and RTE
without saving a5. a5 is the message pointer that most tests use, so after a
spurious interrupt or a stray autovector the test continues with a5 = "E7
..." / "E6 ...". `excep2`/`excep3` also clobber d0, d1 (`dspadd`), a0
(`rsinit`, frame reads), a5 and d7 before the plain RTE that reruns the
faulted cycle. If that rerun succeeds (a transient fault), the code goes on
with corrupted registers.

```asm
spuri:
	move.w	#$500,palette.w			; FA1036
	movea.l	#spurina,a5			; FA103C
	bsr.w	dspmsg				; FA1042
	rte					; FA1046
```

Fix: `movem.l d0-d1/a0/a5,-(sp)` on entry and restore before RTE (for
excep2/3, adjust the frame offsets by 16).

### All no-RAM fatal reports print address bits 16-23 as "00"
- Module / address: init, $FA04F4-$FA0500 (ptadd)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (INIT.S ptadd: `swap d2` / "print ms byte (d2)")

`ptadd` is meant to print the address's high byte and then its low word. It
swaps d2 instead of loading d2 from d1. At that point d2 = $0000FFFF (left by
`moveq #15,d2` / `dbra` in ptdat), so `swap` gives $FFFF0000 and `pbyt`
always prints "00". I1-I3 addresses ($8-$7FF) are unaffected. For I5/I8 the
failing address is $xFFFFC, so it prints as "00FFFC" for every megabyte, and
the operator cannot tell which MB failed.

```asm
ptadd:
	move.l	d5,d1				; FA04F4
	beq.s	fdsp				; FA04F6
	swap	d2				; FA04F8  should take bits 16-23 of d1
	lea.l	ptadd1.l,a1			; FA04FA
	bra.w	pbyt				; FA0500
```

Fix: `move.l d1,d2` before `swap d2`.

### I5/I8 (ST RAM sizing) report bogus data and lose the red screen
- Module / address: init, $FA0228/$FA024A (stsize), $FA025A/$FA027C -> fatal $FA048A -> fdsp $FA0516
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: no counterpart (no I5/I8 path in Falcon INIT.S)

`fatal` prints d0 as "written" and d1 as "read". The sizing loop compares
memory directly (`cmp.l (a0),d0`), so d1 is the constant $05A1 (= ~$FA5E)
loaded at $FA0228, never the value read. For I8 no read happened at all.
After the serial report, `fdsp` turns the screen red and jumps back to
`tstd6`. The low-RAM tests pass, init runs again, `setdsp` sets colour 0 to
$003, and the screen shows "Hello World" before I5/I8 repeats. The red lasts
milliseconds and the screen never shows the error. Only a terminal on the
MFP serial port sees it.

```asm
	move.w	#$5a1,d1			; FA0228  never updated
	...
	cmp.l	(a0),d0				; FA024A  read value not kept
	bne.s	stsize_bad			; FA024C
stsize_bad:
	movea.l	#ramszer,a5			; FA025A
	bra.w	fatal				; FA0260
```

Fix: `move.l (a0),d1 / cmp.l d1,d0`. For I5/I8 (RAM below $40000 is good),
show the message on screen and stop with a red screen instead of using
`fatal`'s retest loop.

### Rev 1.6: bchstmb leaves the cursor on row 0; later output lands in the header rows
- Module / address: bch2016, $FA8312-$FA8370 (bchstmb), called from ram $FA1A6A
- Kind: wrong-display
- Status: NEW (Rev 1.6 regression)
- Known-issues entry: new
- Falcon: no counterpart

Rev 1.5 printed the ST RAM size with `dspramsz`, which saves and restores
the cursor (savx/savy). The 1.6 replacement moves the cursor to (35,0) and
does not restore it, so after "nn MBytes ST RAM." the cursor stays on row 0.
What follows is printed from there:
- the ST "Fail at cycle:" line;
- the TT RAM error records from `chkstk`, which `dspramsz` (TT size at col
  35, row 1) and `dsppf` (Pass at col 66, row 0, `escK` erases to the end of
  the line) then partly overwrite;
- in a multi-test or Q/Z run, the first lines of the next test.

`clr2lin` ($FA0BF0) and `qdsp` blank rows 0-1 between tests, so in Q/Z (R
first, then O) the start of the O test's output can be erased. With no
errors in a single R run nothing visible goes wrong.

```asm
bchstmb:
	...
	subi.w	#1,v_cur_cy.w			; FA834E  dead store
	jsr	move_cursor.l			; FA8354  cursor to (35,0); not restored
	movem.l	(sp)+,d1/a0			; FA835A
	jsr	dspmsg.l			; FA835E
	lea.l	stmbmsg1.l,a5			; FA8364
	jsr	dspmsg.l			; FA836A
	rts					; FA8370
```

Fix: save v_cur_cx/v_cur_cy on entry and `move_cursor` back before `rts`, as
`dspramsz` does ($FA1B5E/$FA1B7C).

### E utility: "W addr=bb" writes the byte to addr AND addr+1
- Module / address: wr, $FA16A4-$FA16F4 (wrtlin)
- Kind: wrong-display (wrong memory/register write)
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (WR.S wrtlin: "default end address = start + 1", `ble.s wrtl1`)

The default end address is addr+1 and the loop continues while a4 <= addr2.
For a byte write, after the first store a4 = addr+1 = addr2, so a second byte
is written at addr+1. The help text's own example "W 200=3 writes 3 into
location 200" also writes $201. On hardware registers this hits the
neighbouring address. On the TT that can be another register, or an unmapped
even MFP address that bus-errors and prints "EB Bus Error" after a write that
succeeded. Word writes and explicit ranges are correct.

```asm
	move.l	a0,addr2.w			; FA16A4
	addi.l	#1,addr2.w			; FA16A8  default end = start + 1
	...
	cmpa.l	addr2.w,a4			; FA16F0
	ble.s	wrtl1				; FA16F4
```

Fix: drop the `addi.l #1,addr2.w` at $FA16A8 (default end = start: one byte
or one word).

### Modifier keys are queued as NUL keystrokes
- Module / address: excep, $FA1328-$FA1338 (itsakey/key1 -> askey)
- Kind: wrong-display
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (EXCEP.S key1 "get ascii and save"); Falcon's `$` follow-up key was changed to `*`

Shift makes ($2A/$36) set `kbshift` and then go on to `askey`. The table
entry is 0, so a word $2A00/$3600 is put in the keyboard buffer. Control and
Alternate makes also map to 0 and are queued the same way. `conin` returns
d0 = 0. Effects:
- `getbuf`/`getcmd` store and echo a NUL for every Shift press, using up
  buffer space and leaving a visible gap.
- After `$`, the `~` (shift + `) check reads the Shift first and fails, so
  " by T.F." can be reached only from an RS232 terminal.
- At "Stopped. Press RET to continue", pressing Shift alone counts as "quit".

```asm
	cmpi.b	#$2a,d0				; FA1328  left shift make
	bne.s	key2				; FA132C
	bset	#7,kbshift.w			; FA132E
key1:
	andi.w	#$ff,d0				; FA1334
	bra.s	askey				; FA1338  queued with ASCII 0
```

Fix: `rts` after the `bset` for $2A/$36 (and skip queuing for any key whose
table entry is 0).

### IKBD joystick-event packets ($FE/$FF) swallow the next byte
- Module / address: excep, $FA1318 (keycod3)
- Kind: wrong-display (lost keystroke)
- Status: SUSPECTED (the code path is certain; whether it triggers depends on IKBD joystick-event mode)
- Known-issues entry: new
- Falcon: also in Falcon (EXCEP.S keycod3 "F8-FB = mouse packet")

Every header from $F4 to $FF other than $FC/$FD is handled as a mouse packet
with 2 data bytes. IKBD joystick events ($FE/$FF) carry 1 data byte, so the
next byte (usually a key make code) is taken as packet data and lost. Event
mode is the IKBD default after reset. The menu turns it off ($1A) only after
the banner, and only if the keyboard passed. To settle: move a joystick in
port 1 between power-up and the menu, or during a test that resets the IKBD,
and check that a key pressed right after it is lost.

```asm
keycod3:
	move.b	#2,kindex.w			; FA1318  also for $FE/$FF (1 byte)
	move.b	d0,rmb.w			; FA131E
	rts					; FA1322
```

Fix: for $FE/$FF set `kindex` to 1.

### dskint clears the wrong in-service bit, but is never used
- Module / address: excep, $FA1212 (dskint)
- Kind: dead-code
- Status: CORRECTED
- Known-issues entry: "excep `dskint` $FA120C"
- Falcon: also in Falcon (EXCEP.S dskint `bclr.b #$80,isrb+mfp`)

The instruction is wrong as described: on memory the bit number is taken mod
8, so it clears ISRB bit 0, not bit 7. But MFP channel 7 is never enabled.
`initmfp` clears IERB, and no `enabint`/`initint` call in the ROM passes 7
(the only other IERB write is color.s, which sets $40 = channel 6). So the
handler never runs and the bug has no effect in this ROM. If someone enabled
channel 7, ISRB bit 7 would stay set and block channels 0-6, including the
keyboard ACIA.

```asm
dskint:
	bclr	#0,intflg.w			; FA120C
	bclr	#$80,mfpisrb.w			; FA1212  = bclr #0
	rte					; FA1218
```

Fix: `bclr #7,mfpisrb.w`.

### Rev 1.5 MB printer limit (0-19) is unreachable for TT RAM
- Module / address: console $FA4858 (dspdec); menu $FA08EC, ram $FA1B70
- Kind: wrong-display (none in 1.5)
- Status: CORRECTED
- Known-issues entry: "ram / menu (Rev 1.5) dspdec handles 0-19 only"
- Falcon: no counterpart (Falcon prints sizes from a message table)

`dspdec` does handle only 0-19. But in Rev 1.5 the TT RAM sizing loop stops
at $02000000 ($FA02D4), so the TT RAM size is at most 16, and ST RAM is at
most 10. 16 prints correctly as "16". A machine with more TT RAM is
under-sized to 16 MB, not mis-printed. The real 1.5 limit is the sizing
cap. Rev 1.6 lifts the cap (bchsize) and so needs the new printer.

```asm
	adda.l	#$100000,a0			; FA02CE
	cmpa.l	#$2000000,a0			; FA02D4  16 MB maximum in 1.5
	bne.s	ttsize				; FA02DA
```

Fix: none needed in 1.5 beyond the sizing cap; 1.6 already fixes both.

### TT RAM sizing has no alias check
- Module / address: init $FA02C6-$FA02DA (1.5), bch2016 $FA82F4-$FA830E (1.6)
- Kind: false-pass (size)
- Status: CONFIRMED
- Known-issues entry: "init TT-RAM sizing"
- Falcon: no counterpart

Every megabyte gets the same word $FA5E, which is read back at the same
address. A board that mirrors (partial decode) instead of bus-erroring is
counted up to the probe limit: 16 MB in 1.5, up to 1 GB in 1.6 (the loop still
stops at the first bus error or mismatch, so a gap ends it). Whether a given
TT-RAM board mirrors is a hardware question; the code cannot detect it.

```asm
bchsize:
	move.w	d0,(a0)				; FA82F4  same $FA5E every MB
	...
	cmp.w	(a0),d0				; FA82FE
```

Fix: write the MB number (or the address) at each step and, after the loop,
check that $01000000 still holds its own value.

### Menu RS232 loopback probe sends d1, not CR
- Module / address: menu, $FA0894-$FA0898 (menu1); console dsprs $FA4798
- Kind: cosmetic
- Status: CONFIRMED
- Known-issues entry: "menu RS232 loopback probe sends d1"
- Falcon: also in Falcon (MENU.S menu1 / SCRN16.S dsprs sends d1)

`dsprs` sends d1.b. On the `menu` path d1 = $12, left by `ikbdput` (and
`nospeak` does not touch it). On the red-screen path through `gensnd` it is
whatever the sound code leaves. Loopback detection works with any byte. A
terminal on the port gets a DC2 ($12) instead of a CR.

```asm
	move.b	#$d,d0				; FA0894
	bsr.w	dsprs				; FA0898  sends d1
```

Fix: `move.b #$d,d1`.

### Cycle count of 100000 or more is parsed wrongly
- Module / address: menu, $FA0E8E-$FA0EAA (ascdec)
- Kind: wrong-display (wrong run length)
- Status: NEW
- Known-issues entry: new
- Falcon: also in Falcon (MENU.S ascdec, `mulu d1,d0`)

The place value d1 reaches 100000 after the fifth digit, but `mulu.w` uses
only its low word ($86A0 = 34464). "R100000" therefore runs 34464 cycles and
"R999999" runs 410175. The BCD counter still shows 6 digits.

```asm
	mulu.w	d1,d0				; FA0EA0  low word of d1 only
	add.l	d0,d2				; FA0EA2
	mulu.w	#$a,d1				; FA0EA4
```

Fix: limit input to 5 digits, or build d2 as `d2*10 + digit` with
`mulu.l`/shift-add.

### Backspace at column 0 goes up a row to column 0, and at (0,0) to row -1
- Module / address: console, $FA4AE0-$FA4AFA (bckup)
- Kind: wrong display, plus a write far outside the screen
- Status: NEW. The first version of this report filed it as cosmetic and
  said no caller could reach it. That was wrong: jradomski pointed out the
  (0,0) case on Discord, and it is reachable from the floppy menu.
  Reproduced in Hatari (TT, Rev 1.6).
- Known-issues entry: new
- Falcon: also in Falcon (SCRN16.S `bckup`, same code)

`bckup` moves the cursor one cell left. At column 0 it goes to the end of
the row above, with two mistakes:

```asm
bckup:
	move.w	v_cur_cx.w,d0			; FA4AE0
	move.w	v_cur_cy.w,d1			; FA4AE4
	tst.w	d0				; FA4AE8
	beq.s	bckup1				; FA4AEA
	subq.w	#1,d0				; FA4AEC
	bra.s	bckup2				; FA4AEE
bckup1:
	subq.w	#1,d1				; FA4AF0  no check for row 0
	move.b	v_cel_mx.w,d0			; FA4AF2  high byte of a word = 0
bckup2:
	bsr.w	move_cursor			; FA4AF6
```

1. `v_cel_mx` is a word ($004F at $2B6), and `move.b` reads its high byte,
   which is 0. So the cursor goes to column 0 of the row above, not column
   79.
2. At (0,0) nothing stops it: the row becomes -1 ($FFFF). `cell_addr`
   multiplies that unsigned, so the cursor address lands 65535 rows below
   the screen base: $0500FB00 with the screen at $010000.

BS in `ascii_out` is `bckup`, print a space, `bckup`, so every backspace at
column 0 also blanks the first cell of the row above.

**How to reach it.** Only `getbuf` (menu, floppy) and `getcmd` (E) echo
backspaces, and both refuse one when the buffer is empty, so the cursor
reaches column 0 only when the typed line has wrapped. The menu prompt
leaves the cursor at column 34, and input is capped at 31-32 characters,
so the menu can't wrap. The floppy track prompt can: F, RETURN, 2, A
prints `Enter track number (if none entered, default=40): ` at column 0,
50 characters, so 30 typed characters fill the row and the cursor wraps to
the next one. Then:

- each backspace after the wrap blanks column 0 one row higher: the "E" of
  "Enter", the "D" of "Disk A or B?", the "R" of "Read analog alignment
  disk";
- the next one moves the cursor to row -1 and writes a blank cell at
  $0500FB00, and each further one about 1280 bytes lower in memory.

In Hatari (TT, ST RAM 10 MB, no TT RAM) the cartridge keeps running: after
those backspaces, `v_cur_cy` = $FFFF and `v_cur_ad` = $0500FB00. On a real
TT the address is in the TT RAM range, 64 MB in, so the write probably bus
errors on a TT with less TT RAM than that and silently changes TT RAM on
one with more (SUSPECTED; not tried on hardware).

Fix (jradomski's): stop at the top row, and read the width as a word.

```asm
bckup1:	subq.w	#1,d1		;prev. line
	bmi.s	bckup3		;already at top-left (0,0)? do nothing
	move.w	v_cel_mx,d0	;last col. of prev. line
bckup2:	bsr	move_cursor
bckup3:	rts
```

Tried in Hatari: backspace now follows a wrapped entry back across the
line break and stops at the end of the prompt. With the column right, the
buffer-empty check stops the cursor before it can reach (0,0), so the
`bmi` is a safety net.

### Power-up data test never writes $FFFF
- Module / address: init, $FA0068-$FA0084 (tstdat/tstd0) and $FA0538 (fdsp)
- Kind: dead-code
- Status: NEW
- Known-issues entry: new (related comment at fdsp)
- Falcon: also in Falcon (INIT.S tstd0, `lsl #1,d6`)

`tstd0` writes d0 = d6 = 0, and because d0 is 0 it goes on to the walking
tests. The `moveq #-1,d0` branch (all ones) is reached only if d6 != 0. d6
starts at 0 and `fdsp` only shifts it, so it stays 0. Had d6 ever been
non-zero, that branch would loop forever (`moveq #-1` / `bra tstd0` never
reaches `tstdl`). Coverage is still fine (walking 1/0 exercise every bit
both ways).

```asm
	tst.w	d0				; FA007E
	beq.s	tstdl				; FA0080
	moveq	#-1,d0				; FA0082  unreachable while d6 = 0
	bra.s	tstd0				; FA0084
```

Fix (jradomski's): invert the one branch. The 0 pass then falls through to
the all-ones write, and the all-ones pass branches on to the walking tests.
This also removes the endless loop.

```asm
	tst.w	d0
	bne.s	tstdl		; was beq.s: $FFFF written too, go on
	moveq	#-1,d0		; 0 written: now all ones
	bra.s	tstd0
```

The first version of this report suggested rewriting the logic. One
instruction is enough. Tried in Hatari: the cartridge powers up to the menu
as before.

### Unused console/excep/init code (design-limits list)
- Module / address: console bckspcs $FA46B8, dspln0 $FA46F0, dspreg $FA47CE, dspwrds $FA47F2 (and dspbyts $FA481C, reached only from dspwrds), p_sc_dwn $FA4CCC, escv $FA4E08, escw $FA4E10; excep hblank $FA1136, timerav $FA155E; init ptadd_crlf $FA050E, NOPs $FA0172
- Kind: dead-code
- Status: CONFIRMED (dspbyts added)
- Known-issues entry: "Unused code and data"
- Falcon: also in Falcon (same routines in SCRN16.S/EXCEP.S/INIT.S)

None of these labels is referenced except by itself. `dspbyts` is also dead,
because its only caller is `dspwrds`.

```asm
dspwrds:
	cmpi.w	#$fff,d1			; FA47F2
	...
	bls.w	dspbyts				; FA47FE  only reference to dspbyts
```

Fix: remove them when the layout is allowed to change.

---

## Rev 1.6 patch check (bch2016)

- `bchsize` ($FA82F4): correct. It probes from $01000000 in 1 MB steps up to
  and including $40F00000, stops at the first mismatch (`rts` to $FA02CC,
  NOPs, `ttsized`) or at a0 = $41000000. A bus error goes to `ttsized`, which
  reloads sp from a6 (taken at $FA02A0, before the `jsr`), so the bus-error
  frame and the return address are both dropped. Result: 0-1024 MB.
- `bchttmb` ($FA82A2): correct for 0-1024. bytes >> 20, `divu.w #10` cannot
  overflow, and digits are stored right to left from $2F2. 1024 uses $2EF.
  $2DA-$2FF is not used by anything else in the ROM. The output is
  "<n> MBytes TT RAM." + CR/LF, the same as 1.5 apart from the B.
- `bchstmb` ($FA8312): digits are correct (10 MB uses $2EF, $2F0), and the
  cursor row is right only because the digit loop leaves d1 = 0. It does not
  restore the cursor: see the finding above (the only 1.6 regression found).
- The "MBytes" strings and the banner are as described. `hdrmsg` is zeroed
  and not referenced in 1.6.

## Summary table

| # | Finding | Where | Kind | Status |
|---|---|---|---|---|
| 1 | tststack: a4 (error-stack limit) never set | init $FA01CA | crash / false-pass | NEW |
| 2 | fatal4 silent (consol=2 = RS232 off, no screen) | init $FA0460 | hang | NEW |
| 3 | `~` jumps to d4 | menu $FA0D76 | crash | CONFIRMED |
| 4 | jmptab P enters joytst with a0/a1 unset | init $FA0032 | crash | CONFIRMED |
| 5 | microwire wait, no time-out | init $FA039E / audio $FA371C | hang | CONFIRMED |
| 6 | setdsp video-counter wait, no time-out | init $FA061A | hang | CONFIRMED |
| 7 | midikey loops while GPIP4 low | excep $FA1242 | hang | NEW |
| 8 | spuri/autov/excep2 clobber regs before RTE | excep $FA1036, $FA1048, $FA0F8A | crash / wrong-display | NEW |
| 9 | fatal address bits 16-23 always "00" | init $FA04F8 | wrong-display | NEW |
| 10 | I5/I8: read value is constant $05A1; red screen lost | init $FA0228, $FA0516 | wrong-display | NEW |
| 11 | 1.6 bchstmb does not restore cursor | bch2016 $FA8354 | wrong-display | NEW |
| 12 | W addr=byte also writes addr+1 | wr $FA16A8 | wrong-display | NEW |
| 13 | Shift/Ctrl/Alt queued as NUL keys | excep $FA1338 | wrong-display | NEW |
| 14 | IKBD $FE/$FF packets eat the next byte | excep $FA1318 | wrong-display | SUSPECTED |
| 15 | dskint bclr #$80 (handler never enabled) | excep $FA1212 | dead-code | CORRECTED |
| 16 | dspdec 0-19 limit unreachable in 1.5 | console $FA4858 | none | CORRECTED |
| 17 | TT RAM sizing: no alias check | init $FA02C6 / bch2016 $FA82F4 | false-pass | CONFIRMED |
| 18 | loopback probe sends d1 | menu $FA0898 | cosmetic | CONFIRMED |
| 19 | cycle count >= 100000 mis-parsed | menu $FA0EA0 | wrong-display | NEW |
| 20 | BS at column 0: column 0 of the row above; at (0,0) row -1 | console $FA4AE0 | wrong-display (reachable) | NEW |
| 21 | all-ones data pattern never written | init $FA0082 | dead-code | NEW |
| 22 | unused routines (+ dspbyts) | console/excep/init | dead-code | CONFIRMED |
