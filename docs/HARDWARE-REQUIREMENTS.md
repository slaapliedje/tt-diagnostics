# What a TT has to do for the TT Field Service Diagnostic to pass

This document collects, from the recovered source, every hardware behaviour
that Atari's TT diagnostic cartridge (Rev 1.5, and Black Cat's Rev 1.6)
depends on. It is written for anyone building TT-compatible hardware. Each
item cites the ROM address of the code that relies on it; the details,
including full access tables, are in `docs/modules/<module>.md`.

"Must" means the cartridge code depends on it: otherwise a test fails, hangs
or crashes. Items marked *(inferred)* come from what the code does and expects
and have not been measured on a real TT.

## 1. Bus errors are part of the test, not a failure

The diagnostic finds hardware by touching it and watching for bus errors. A
re-implementation must raise a bus error where a real TT does, and must not
raise one where a real TT completes the cycle.

| Where | Access | Must |
|---|---|---|
| ST RAM sizing, init $FA0242 | long write then read at $0FFFFC, $1FFFFC … $9FFFFC | bus-error at the first MB above installed ST RAM. Only 2, 4 and 10 MB are valid: a bus error at $2FFFFC means 2 MB, at $4FFFFC means 4 MB. A bus error at any other MB is fatal (I8); a read-back mismatch is I5. RAM that aliases instead of faulting is sized as 10 MB. |
| TT-RAM refresh, init $FA02AA | word write to $FFD000E0 | either outcome is accepted (TOS expects a bus error) |
| TT-RAM sizing, init $FA02C6 (1.5) / $FA82F4 (1.6) | word write $FA5E then read at $01000000 + n MB | at the end of TT RAM: bus error, or no read-back of the value just written. 1.5 probes up to 16 MB, 1.6 up to $41000000 (1 GB). There is no alias test. |
| VME RAM probe, init $FA0308 | **one word write to $FE7F0000** (A24 $7F0000), never read back | no bus error = "VME RAM present" (flag $238 = $5E); bus error = "VME RAM not found" (informational only) |
| FPU detection, init $FA033E | `FNOP` (coprocessor cycle, CPU space, CpID 1) | with no FPU, the coprocessor cycle must **end in a bus error** so the 68030 takes the line-F trap. Vectors $30-$3C are still 0 here, so any other exception crashes. With an FPU fitted it must complete. A missing FPU is reported as "EF FPU not found" (red, not fatal). |
| Bus-error check, init $FA03EE | word write to address 0 (ROM image) | must bus-error; if not, "I7 Bus error not detected" (red, not fatal) |
| Timing T5/T6, timer $FA3C62 | PSG write $FF8800/$FF8802; DMA mode $80 then word read of $FF8604, run from ST RAM at $4000 | must **not** bus-error |
| DMA sound, audio $FA3732 | `movep.l` that also writes $FF8909, $FF890D (read-only frame-counter bytes) | must not bus-error |
| Joystick test, joy $FA40C0/$FA40C4 | word writes of 0 to $FF8808 and $FF880A (PSG mirrors) | must decode and not bus-error |
| Xycom probe, vme $FA7E26 | byte read of $FEFF000D (A16 $000D) | bus error = "No VME board found in system" |

The bus-error handler used for probing (`be_tst`, $FA0444) rewrites the frame
PC and clears the SSW DF/RC/RB bits, so the faulted cycle is not rerun. The
default handler (`excep2`) prints the fault and returns with the frame
unchanged, so the 68030 retries the access. A second fault at the same PC
halts. Hardware must produce standard 68030 bus-error frames.

## 2. VME (module `vme`, init)

- **Only one VME test per power-up.** The A24 word write at power-up
  ($FA0308) decides which one: no bus error runs the **VME RAM** test, a bus
  error runs the **Xycom SCC card** test. The operator swaps boards and powers
  up again.
- **VME RAM test** ($FA7DAC): word-only fill/verify with $AAAA/$5555, then the
  inverse, over A24 $7F0000-$8EFFFF ($FE7F0000-$FE8EFFFF). There is no
  bus-error handler: a fault crashes into the generic exception report.
- **Xycom test** ($FA7E1C-$FA81C0):
  - Accesses are only bytes at odd A16 addresses ($FEFF0001/05/09/0B/0D/0F)
    or words at even addresses: no long or misaligned VME cycles.
  - Interrupts: the code sets **SCU `svmeim` bit 6** ($FF8E0D, $FA805E) and
    SR = $2100. It never touches `sim`, `svmei` or `svmes` (init leaves `sim`
    = $14). Level 3 is not used.
  - **The level-6 interrupt must be acknowledged with a VME IACK that returns
    the card's vector byte**, $C0 | (source<<1), i.e. vectors $C0-$CE with
    handlers at $300-$338.
    - An autovectored acknowledge goes to $78: "E6 Autovector error".
    - A bus error during IACK goes to $60: "E7 Spurious Interrupt".
  - `svmeim` bit 6 is the same SCU enable that init sets for the MFPs (init
    $FA0414; the RTC test sets it too). Level 6 is therefore shared by the
    MFPs (vectors $40-$4F) and VME IRQ6. The IACK at level 6 must return the
    vector of whichever device is requesting, and MFP interrupts stay enabled
    during the Xycom test.
  - Pass: after $2000 bytes are sent in loopback, exactly $2000 interrupts
    arrive on vector $CC (channel A receive) and none on the other seven.
  - **Timing:** the transmit loop has no time-out, and the wait before the
    counts are compared is only `wait` (1000 × subq/bne, $FA80AC). The last
    characters must be received and their interrupts taken within that
    window: late VME interrupts, or a CPU faster than a TT, can fail the
    test *(inferred)*.
- The full Z8530 initialisation sequence and the per-site VME access table
  are in `docs/modules/vme.md`.

## 3. Interrupt system

- Init sets SR = $2400, SCU `sim` = $14 (levels 2 and 4), `svmeim` = $40
  ($FA0408).
- MFP #1: VR = $48 (vectors $100-$13C, **software end-of-interrupt**), AER = 0.
  Several handlers check or clear their own in-service bit (T0 timer test
  $FA1582; the speed test's `ticka`), so the MFP must implement S mode
  in-service bits.
- VBL (level 4, $70) and HBL (level 2, $68) autovectors are required. The
  RAM test (`newdsp`, $FA1D60) and the T1/T2 sync tests **wait for them
  without a time-out**: a missing VBL or HBL hangs the cartridge.
- T3 needs MFP timer B in event-count mode on display enable (TBI); there is
  no time-out either.
- TT MFP #2: the RTC interrupt on GPIP6, channel 14, vector $178 (rtc
  $FA43CA); `itime1s` also sets `svmeim` bit 6 so MFP interrupts reach the
  CPU.
- The SCC is on level 5 with vectors $60-$6E ($180-$1B8), enabled through
  `svmeim` bit 5 ($FA7522).

## 4. Devices with exact register behaviour

**SCSI (NCR 5380 + TT SCSI DMA), module `scsi`:**
- Every 5380 access is a **byte access at an even address, $00FF8780-$00FF878E**
  (24-bit absolute form, verified from the instruction bytes). The corpus puts
  the 5380 at odd addresses. A TT that passes this cartridge must answer at
  these even addresses, and must alias $00FF8xxx to the I/O page.
- The DMA pointer and count are written LSB first ($FFFF8707…01,
  $FFFF870F…09); then `sdmactl` = $0000 then $0002 (read), or $0001 then
  $0003 (write).
- Completion is sampled once, after a fixed delay. It requires all of: MFP2
  GPIP bit 7 = 1, GPIP bit 5 = 0, `sdmactl` bit 7 = 0 and bit 6 = 1, and a
  second immediate read of `sdmactl` showing bit 6 = 0 (count-zero clears on
  read, *inferred*).
- The DMA must reach TT RAM ($01208000).

**RTC (MC146818), module `rtc`:**
- The IRQ must be combinational: (PF and PIE) or (AF and AIE) or (UF and UIE).
  The handler reads register **B**, not C, so the flags are never cleared.
  IRQ must drop when B is rewritten; an RTC that only releases IRQ when C is
  read fails "RTC alarm error".
- The first update must come within about 1.005 s of the B = $02 write.

**Microwire (LMC1992), init $FA0362 and audio:**
- After each write, the code spins until `mwdata` reads 0 and `mwmask` reads
  $7FF again, with **no time-out**. Without a shift-out model the cartridge
  **hangs at power-up**.

**Floppy (WD1772 via DMA), module `hflop`:**
- Completion is polled on MFP GPIP bit 5 (active low), never by interrupt.
- After a read, the DMA address read back must equal start + 512 × count.
- `$FFFF860E` is written as word 3 (HD) or 0 (DD); it is never read.

**PSG port A ($FFFF8802):**
- It is read-modify-written (`bset`/`bclr`, serial and floppy), so reading
  $FFFF8802 with register 14 selected must return the port value.

**ROM test, module `rom`:**
- CRC-16/XMODEM per byte lane (u601-u604 = address mod 4), over the OS ROM at
  $E00000 except the last 2 bytes of each chip. Expected values can be
  computed: there is a Python reference in `rom.md`.

**Memory controller:**
- Timing test ($FA3B8E): set bit 7 of the word at $FFFF8000; it must read back
  as 1 ("MCU msb (7) never set"), and the 512 KB ROM read must then be
  **strictly faster** ("wait states never turned off"). Meaning of the bit is
  *inferred* from the messages.
- Word writes of $0001 and $0002 to $FFFF8000 at init ($FA0062, $FA016A)
  look like debug markers; their effect is unknown.

**Video:**
- Video address counter $FF8205/07/09 must track display enable exactly
  (T4, $FA3AC8).
- The colour test byte-accesses **$FFFF820C** (not $820D) and reaches the TT
  palette through **$00FF8400**.
- Console mono detect: GPIP7. The handler writes the long $00000600 to
  $FF8260, which sets the TT shift mode.

## 5. Caches, MMU and CPU state

- The cartridge is entered with the 68030 in its reset state. Init writes only
  VBR = 0; CACR, TC and TT0/TT1 are never set, so the caches and MMU are off.
- **Only the RAM test enables the caches**, CACR |= $1111 with burst, and only
  while testing TT RAM ($FA1AE4). TT RAM must therefore handle 68030 burst
  line fills.

## 6. Timing: loops calibrated to a real TT

Almost every time-out and delay is a loop count, executed **uncached from the
cartridge ROM**. A machine much faster than a real TT fails some tests on
good hardware; a much slower one times out.

| Where | Loop | Covers |
|---|---|---|
| `wait` $FA0810 | 1000 × subq/bne | the basic delay; used for SCSI, the VME tail, menu pauses |
| SCSI `wait100` $FA5680 | 100 × `wait` | the only allowance for a 32 KB DMA, seek included |
| RS232 9600 bps $FA3050 | 1000 RSR polls | ≥ 1.15 µs per poll needed |
| RS232 300 bps $FA3072 | 32000 polls | ≥ 1.25 µs per poll |
| RS232 interrupt transfer $FA30CC | 54000 polls | 256 characters, ~293 ms |
| IKBD reset reply | 61440 polls | |
| Joystick report $FA41D2 | between two 10001-iteration dbra delays | the IKBD report must arrive inside that window |
| DMA port test $FA3EDE | 500 MFP polls | |
| Floppy commands $FA71E2 | $40000 / $60000 iterations | |

Interval measurements made with MFP timers (exact):
- Floppy speed: 196-204 ms per revolution (timer A, 651 µs ticks).
- RTC: 1.005 s windows (timer A at 192 Hz).
- DMA sound: 800 cycles within 5 s (timer B at 48 Hz).
- ROM read time: no limits, only "faster with bit 7 set" (timer A, 40.69 µs
  ticks).

## 7. Things that hang rather than fail

These wait without a time-out:
- microwire handshake (power-up);
- VBL in the RAM test;
- VBL/HBL/DE in T1-T3;
- video address counter in `setdsp` ($FA061A);
- MFP USART transmit-empty on the fatal-error path;
- SCSI bus-free, arbitration and REQ waits;
- the Xycom transmit loop;
- `scrxmt` in the SCC test.

## 8. Rev 1.6 (Black Cat Hardware, 2016) differences

- TT-RAM sizing up to 1 GB; addresses above the fitted RAM up to $40FFFFFF
  must bus-error or fail read-back, or 1.6 overstates the size.
- TT-RAM size printed in decimal of any length (1.5 shows 20 MB or more
  wrongly).
- "Mbytes" becomes "MBytes"; a new banner is placed after the fonts.
- Nothing else changes; in particular the VME, SCSI and timing tests are
  identical.
