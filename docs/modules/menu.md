# menu: main menu and test sequencer ($FA0828-$FA0F8A, data $FAB130-$FAB8F0)

Falcon equivalent: `MENU.S` (`screen0` .. `ascdec`, `ikbdptr`, `ikbdput`,
`kbempty`) and the console input routines that the Falcon moved to
`CONSOLE.S` (`constat`, `rsstat`, `conin`). The TT version has no
production-test menus and reads RS232 from the MFP USART, not the SCC.

## 1. Purpose and operator interaction

Init jumps to `screen0` ($FA0828):
1. `driva`, `drivb`, `consol` := 0; keyboard reset test (keybd `keyres`,
   $FA2CBA). If it fails with `consol` bit 0 (kfail) set:
   "Keyboard failed, connect RS232 terminal".
2. `menu0` ($FA084C): IKBD $12 (mouse off), pass/fail sound, and if the
   screen is already red (power-up error) skip the screen clear.
3. `menu` ($FA085C, the return point after every command): clear
   keybuf/tstbuf/numbuf, clear screen, background $003, `consol &= $C7`,
   IKBD $12, sound off.
4. `menu1` ($FA088A): RS232 loopback check (see 2).
5. `menu2` ($FA08B6): banner, RAM sizes, keyboard revision, TOS version,
   menu text. If the keyboard works, IKBD $1A (joysticks off).
6. `getkey` ($FA0952): read a command line, run it, back to `menu`.

Command line: test letters, then an optional decimal cycle count, then
RETURN, e.g. `RSM25`. 0 cycles = endless (togo counts down from 0, so
2^32). Letters that are not tests are ignored. Tests run in the order
typed.

| Letter | Test | Entry | Letter | Test | Entry |
|---|---|---|---|---|---|
| R | RAM | $FA18BA | P | printer/joystick | $FA3F9A |
| O | OS ROM | $FA1EF0 | H | high resolution | $FA4200 |
| C | colour | $FA22EC | F | floppy | $FA592A |
| K | keyboard | $FA294E | L | real-time clock | $FA4314 |
| M | MIDI | $FA2DA4 | I | SCSI | $FA4E9C |
| S | MFP serial | $FA2F9A | V | VME | $FA7DAC |
| A | audio | $FA327E | J | SCC | $FA72D6 |
| T | timing | $FA3826 | Q | auto long: R O L T F I V M D P S J | $FA0AEC |
| D | DMA port | $FA3D5C | Z | auto internal: R O L T F I V | $FA0B04 |

Letters at `testl` ($FAB130), handler addresses at `testad` ($FAB156).

Immediate keys (act without RETURN, `getbuf` $FA0C96):

| Key | Action | ROM |
|---|---|---|
| ESC | stored in the line (quits the line) | $FA0C9E |
| HELP (scancode $62) or `?` | help text | $FA0DDE |
| E | examine/modify memory (wr) | $FA0D46 |
| B | RS232 rate: up arrow faster, down arrow slower, RETURN/SPACE done | $FA0DF4 |
| $ | "OCT 18, 1991"; then `~` shows " by T.F." | $FA0D4E |
| ! | toggle PSG port A bit 7, " toggle select bit" | $FA0D7C |
| @ | clear PSG port A bit 7 (scc $FA7CE0), " clear select bit" | $FA0DAA |
| # | set PSG port A bit 7 (scc $FA7CC6), " set select bit" | $FA0DC4 |
| ~ | `MOVEM.L D4,-(SP) / RTS`: jumps to the address in d4 | $FA0D76 |
| BS | delete | $FA0CEE |

PSG port A bit 7 is the SCC channel A LAN / RS-232 select line (corpus
V11 and V19 SCC sections; one V19 PSG table says bit 6 instead).

## 2. Hardware access table

| Address | Width | R/W | Value | Purpose | ROM |
|---|---|---|---|---|---|
| $FFFFFA2F MFP UDR | B | R | - | flush the USART receiver | $FA0890, $FA0EF0 |
| MFP UDR (via `dsprs`) | B | W | d1 (= $12, see 8) | loopback probe byte | $FA0898 |
| $FFFFFA2B MFP RSR bit 7 | B | R | 1 = byte waiting | `rsstat`; loopback check and console input | $FA0F14 |
| $FFFFFA2F MFP UDR | B | R | - | RS232 console input | $FA0F36 |
| $FFFFFC00 keyboard ACIA status bit 1 | B | R | 1 = TX empty | `ikbdput` | $FA0EC4 |
| $FFFFFC02 keyboard ACIA data | B | W | $12 mouse off, $1A joysticks off | `ikbdput` | $FA0ED2 |
| $FFFF8800/8802 PSG reg 14 | B | R/W | bit 7 toggled | `!` key | $FA0D7C |
| $FFFF8240 colour 0 | W | R | $500 (masked $777) = fail | `chkred`: the pass/fail flag | $FA0C88 |
| $FFFF8240 colour 0 | W | W | $003 menu, $020 pass | | $FA0874, $FA0A7C |
| `rsrate` $232 | W | W | 1..64 | B key, then `rsinit` reprograms the USART | $FA0E50 |

### RS232 loopback check (`menu1`, $FA088A)

`consol` bit 1 := 0, read UDR, send one byte with `dsprs`, wait 41 x
`wait`, then `rsstat`. If a byte arrived (a loopback plug, or a terminal
that echoes), read it and set `consol` bit 1: RS232 is then not used for
console input (`constat` skips it, $FA0F0C). Output to RS232 goes on.

### Pass/fail protocol

A test fails by setting palette colour 0 ($FFFF8240) to red ($500) and
leaves it. After each test the sequencer sets it to $020 (green) if it is
not red ($FA0A7C, $FA0B6C). Colour 0 is the only pass/fail flag the
sequencer looks at; with several tests the screen stays red once any test
has failed. In Q/Z mode "Pass" is printed for each passing test.

## 3. Bus-error expectations

None of its own. The `E` key runs wr, which arms `wrflg` so that a bus
error returns to the wr prompt (see wr.md). Elsewhere a bus error goes
to `excep2`.

## 4. Interrupts

The menu relies on the MFP channel 6 ACIA interrupt (`midikey`) for
keyboard input (`constat` compares `kibufhead`/`kibuftail`, $FA0EF8;
`conin` masks interrupts while taking a key, $FA0F46). RS232 input is
polled. Interrupt level stays at IPL 4 as left by init.

## 5. Timing dependencies

All delays use init's `wait` ($FA0810), which is not calibrated:

| Where | Delay | Purpose |
|---|---|---|
| $FA089C | 41 x `wait` | time for the loopback byte to come back |
| $FA0A96 | 301 x `wait` | between tests ("so message is readable") |
| $FA0BDE `qdsp` | 301 x `wait` | between Q/Z tests |
| $FA0EC2 `ikbdput` | 65480 polls | ACIA TX-empty time-out. The source meant 200 (`moveq #200,d7` sign-extends to -56, counted with `SUBQ.W`) |

## 6. Messages

| Message | When | ROM |
|---|---|---|
| `Keyboard failed, connect RS232 terminal` | keyboard reset test failed (kfail) | $FAB47E |
| `Pass` | Q/Z: test passed | $FAB446 |
| `Fail at cycle:` | used by other tests | $FAB44B |
| `Q Tests Completed` / `Z Tests Completed` | end of a Q/Z cycle | $FAB45A, $FAB46C |
| `Cycle: nnnnnn` | after each full cycle, column 65 line 1 (BCD) | $FA0C48 |
| `Stopped. Press RET to continue, other key to quit.` | ESC during a run | $FA0C16 |
| `Keyboard buffer full` | more than 32 characters | $FA0D1A |
| `Mbytes ST RAM.` / `Mbytes TT RAM.` (1.6: `MBytes`) | menu header | $FAB1D3, $FAB1E5 |

## 7. Differences from the Falcon MENU.S; Rev 1.6 changes

- No production-test menu, no RTC status bits. Q/Z work as in the
  Falcon. Letters, Q/Z lists and the help text are the TT's own.
- RS232 console = MFP USART (Falcon: SCC channel B).
- RAM size shown in megabytes from `topram`/`$208` instead of a model
  table. Rev 1.5 prints the number with `dspdec` ($FA4858), which only
  handles 0-19.
- Extra immediate keys `B`, `!`, `@`, `#`, `~`; no UNDO-to-TOS key.
- `dspcycl` prints at column 65 (Falcon 66).

Black Cat Hardware Rev 1.6 changes in this module:
- $FA08B6: the banner pointer goes to $FAEDA0 in bch2016 ("Rev. 1.6 ...
  Parts (c) 2016, Black Cat Hardware"); the old banner `hdrmsg`
  ($FAB1F7) is zero-filled.
- $FA08EC: the TT RAM size print is replaced by `JSR $FA82A2`, which
  converts (`$208` - $01000000) >> 20 to decimal of any length (scratch
  buffer at $2F0) and prints it, then "MBytes TT RAM.". Needed because
  1.6 sizes up to 1024 MB.
- `Mbytes` -> `MBytes` in both size strings ($FAB1D5, $FAB1E7).

## 8. Unresolved / oddities

- `~` at the prompt (`jmpd4`, $FA0D76) jumps to whatever d4 holds;
  getbuf does not set d4. Debug hook? Not understood.
- The loopback probe sends d1 rather than the CR loaded into d0 (also in
  the Falcon source); d1 holds $12 from the last `ikbdput` call.
