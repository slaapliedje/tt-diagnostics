# K: keyboard test (`keybd`, $FA294E-$FA2DA4, data $FAC1A6-$FAC668)

## 1. Purpose and sequence

Menu key **K**. Entry `keytst` ($FA294E). This is the Falcon `KEYBD.S`, an older form: no KeyStruck "all keys hit, turn green" tracking and no RTC pass flags.

1. `keyres` ($FA2CBA): IKBD reset and self-test check.
2. If `consol` & $38 (multiple-test mode): print Pass/Fail and return ($FA2960).
3. Otherwise `keyfull` ($FA2982), an interactive display:
   - Clear the screen and choose the layout from the TOS configuration byte $E0001D.
   - Draw every key legend ($01-$72, `keypos`/`keychr`) in reverse video, plus a MOUSE block (L, R and four arrows).
   - Loop at `keydsp` ($FA2A0A):
     - **Make code**: click, redraw the key in normal video, add its name to the log starting at row 16.
     - **Break code** (ring $48C-$493): play a tone (audio $FA363A), then call `dspkey`. Because of a d2 bug this draws nothing (see section 7).
     - **Mouse**: buttons and arrows are lit while active.
   - **Shift+Esc** sets consol bit 7 and returns. There is no Pass/Fail in interactive mode.

## 2. Hardware access table

| address | width | R/W | value | purpose |
|---|---|---|---|---|
| MFP IERB/IMRB bit 6 | B | bset (bclr on K1/K2) | channel 6 via enabint/disint | ACIA interrupt on ($FA2CBC); off after K1/K2 ($FA2D0E) |
| $FFFFFC00 | B | R | bit 1 TDRE, polled up to $FFC8 times (menu `ikbdput` $FA0EBC) | before each command byte |
| $FFFFFC02 | B | W | $80, then $01 | IKBD reset command ($FA2CC0-$FA2CC8) |
| $FFFFFC02 | B | R | in the ACIA interrupt handler | reply and scan codes |
| $E0001D | B | R | 0 = USA | layout choice ($FA2998) |
| $FFFF8800 | B | W | clicktb registers 0, 6, 7, 8, 13, 11, 12 | key click ($FA2D84) |
| $FFFF8802 | B | W | $3B, $00, $FE, $10, $03, $80, $01 | clicktb values |
| $FFFF8800/8802 | B | W | regs 8, 9, 10 = 0 | sndoff (audio $FA3344) after $C00 loops |
| $FFFF8240 | W | W | $500 | K0/K1/K2 |

The break tone (audio $FA363A, not this module) clears PSG port A bit 6, sends microwire words $4E8, $554, $514, $401 to $FFFF8922/8924, plays a PSG tone, waits 101 x `wait`, and sets port A bit 6 again.

## 3. Bus errors

None expected or handled.

## 4. Interrupts

MFP channel 6 (ACIA, vector $118, handler excep $FA121A) must deliver IKBD bytes. `kstate` ($49C) bit 3, set at $FA2CD8, makes the handler put the reset completion code into the key buffer. Break codes go to `brkcod` ($290) and to the break ring.

## 5. Timing

- Reset reply timeout: **$F000 = 61440 calls of `constat`** (keydsp-style poll loop, $FA2CE4-$FA2CF2). This is a loop count, so it depends on CPU and ROM speed: the IKBD must answer the $80,$01 reset within that many polls. Each poll is a `bsr` to menu `constat`, about 10 instructions fetched from uncached ROM.
- Click: $C00 iterations of `sub.l/bne`.
- Mouse arrows stay lit for 5 passes of `chkmouse` with no new mouse data.

## 6. Error codes

| code | condition |
|---|---|
| K0 Stuck key: \<name\> | the reply was $Fx, but `brkcod` < $F0 as a signed byte (so a break code $80-$EF arrived) ($FA2D2E). Break codes of keys $70-$72 equal completion codes and are not detected. The ACIA interrupt stays enabled. |
| K1 Keyboard not responding | no byte within 61440 polls. Sets consol bit 0 and disables channel 6. |
| K2 Keyboard status error | the first byte & $F0 <> $F0. Sets consol bit 0 and disables channel 6. |

Pass: `kbrev` ($281) = (reply & $0F) + 1, and consol bit 0 is cleared.

## 7. Differences from Falcon and bugs

- **US layout never selected by this code.** The TT only *clears* `usrom` ($29A) for non-US TOS ($FA29A0). Falcon first set it to $FF. So the U.S. legend is shown only if $29A was already non-zero (no other module writes $29A).
- **Release display.** After a break code the TT calls the audio tone routine ($FA363A), which returns with d2 = 0. The following `dspkey` then draws nothing, so released keys are not re-inverted: every key pressed stays highlighted.
- No KeyStruck table, no green "all keys hit" screen, no RTC pass flags.
- The make-code legend log, mouse block, tables (`keypos` identical to Falcon) and messages are the same.

## 8. Unresolved

- PSG port A bit 6 meaning on the TT (toggled by the audio routine), and whether the microwire (LMC1992) commands are TT-specific. That belongs to the audio module.
- Real IKBD reset response time versus the 61440-poll timeout on real TT hardware.
