# wr: E, examine/modify memory ($FA1622-$FA18BA, data $FABA1E-$FABD56)

Falcon equivalent: `WR.S` (`wrmem`), almost instruction for instruction.
The Falcon help text has one more line ("Data Size determines Byte/Word
write"); the TT prints the header with `dspmsg` where the Falcon uses
inverse video.

## 1. Purpose and use

`E` at the menu prompt (immediate key, `getbuf` $FA0CB6) runs `wrmem`
($FA1622). It clears the screen, prints a warning header and the `>`
prompt. One command per line, RETURN to execute:

| Command | Meaning |
|---|---|
| `W addr=data` | write data to addr |
| `W addr,addr2=data` | fill addr..addr2 inclusive |
| `R addr` | read one byte |
| `R addr addr2` | dump bytes addr..addr2 |
| `RW addr` | read one word |
| `?` | help |
| ESC | back to the menu |

- Addresses: hex, any non-hex character is a delimiter. The value is
  32 bits (`lsl.l #4` per digit, $FA1850), so TT RAM ($01000000+), VME
  ($FE000000+) and the I/O area ($FFFF8000 or $FF8000) can all be
  reached. The help text says 1-6 digits.
- Data: 1-2 hex digits = byte write, 3-4 = word write ($FA16D0).
- Default end address = start + 1 for W and RW ($FA16A8, $FA171A): a
  byte W writes two bytes, a word W one word.
- Dumps: 16 values per line; at each 256-byte boundary the address is
  printed first ($FA1740). A key (keyboard or RS232) pauses; ESC then
  goes back to the prompt, any other key continues ($FA178E).
- Fills check for a key after every write and stop on one ($FA16DC).

## 2. Hardware access table

The utility makes exactly the accesses the operator types:

| Access | Instruction | ROM |
|---|---|---|
| byte write | `move.b d1,(a4)+` | $FA16D6 |
| word write | `move.w d1,(a4)+` | $FA16DA |
| byte read | `move.b (a4)+,d1` | $FA1760 |
| word read | `move.w (a4)+,d1` | $FA1758 |

Console I/O between accesses: keyboard buffer and MFP USART (menu
`constat` $FA0EF8, `rsstat` $FA0F14).

## 3. Bus-error expectations

`wrflg` ($288) is set to $FF at each prompt ($FA1642) and cleared on ESC
($FA1694). While it is set, the bus- and address-error handler `excep2`
(excep, $FA0FD6) prints "EB Bus Error" / "EA Address Error" with the
access address and PC, then resumes at `comlin` ($FA1630) with SSW
DF/RC/RB cleared so that the faulted cycle is not rerun. So:
- a byte access to a word-only register, or any access to an unmapped
  address, must give a bus error (the header warns about this);
- a word access to an odd address gives an address error;
- both are recoverable and show the fault address.

## 4. Interrupts

None of its own. Keyboard input needs the ACIA interrupt (`midikey`).

## 5. Timing dependencies

None.

## 6. Messages

| Text | Condition | ROM |
|---|---|---|
| `Not a valid command: W,R,RW,?,<esc>` | no W, R, ? or ESC in the line | $FABB11 |
| `Invalid address given.` | no hex digits where an address is expected | $FABB37 |
| `No "=" in write command` | W with two addresses but no `=` | $FABB50 |
| `Invalid data in write command` | no hex digits after `=` | $FABB6A |
| `Keyboard buffer full` | line longer than 32 characters | $FAB4E3 (menu) |

## 7. Differences from the Falcon WR.S

Same code. Header printed normally instead of in inverse video; help
text one line shorter. `hexchr` keeps the Falcon's `andi.b #$ffffff0f`,
whose immediate word $FF0F is emitted as `dc.w` ($FA1892, $FA18A6).

## 8. Unresolved

Nothing.
