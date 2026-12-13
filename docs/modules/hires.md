# H: high-resolution (monochrome monitor) test

Source: `src/hires.s` ($FA4200-$FA4314, data $FAD033-$FAD0C6). Notes in
`tools/notes/hires.py`. Falcon equivalent: `HIRES.S` hires.

## 1. Purpose, how to run it, step order

Entry points: the menu key `H` and the cartridge jump table entry at $FA0046.
It is a visual check only, with no pass/fail. The string "HIGH RESOLUTION
TEST NOT IMPLAMENTED AT THIS TIME" ($FAD033) exists but is never printed.

1. Install hiresi ($FA107A) on MFP channel 15 (GPIP7, vector $13C) with
   initint ($FA4200). Print "Connect monochrome monitor". Save the ST shift
   mode bits 1-0 (resmod $4DA) and palette 0 (colsav $4BA).
2. monotst ($FA422E): poll GPIP7 until it reads 0 (monochrome monitor
   connected). ESC returns.
3. When the monitor is plugged in, the GPIP7 edge interrupt runs hiresi
   (excep, $FA107A). It waits for a VBL, then writes **long $00000600 to
   $FF8260**: ST shift mode = 0 and TT shift mode $FF8262 = $0600 (TT high,
   1280x960). Palette 0 = 3.
4. go_hi ($FA424A) fills $20000-$457FF with the test pattern, then sets
   v_bas_h = 2 and v_bas_m = 0 (screen base $020000). The pattern is:
   - one 160-byte line of $FFFF;
   - then blocks of 4 lines of $F0F0 and 4 lines of $FFFF.
5. Wait for the operator:
   - previous mode ST high: wait for a key;
   - otherwise: wait until GPIP7 reads 1 (monitor removed), then wait,
     restore the shift mode, and set v_bas_h = 1.
6. Restore the VBL vector and the default GPIP7 handler monomon ($FA1066;
   on any later monitor change it restarts the cartridge at `start`).
   Restore palette 0 and set IPL 4.

## 2. Hardware accesses

| Address | Width | R/W | Value | Purpose | ROM |
|---|---|---|---|---|---|
| MFP GPIP bit 7 | b | R | 0 = mono monitor present | monitor detect | $FA422E, $FA42AA |
| MFP channel 15 IER/IMR, vector $13C | | via initint | hiresi, later monomon | monitor change interrupt | $FA4208, $FA42CA |
| v_shf_mod $FF8260 | b | R, W | bits 1-0 saved and restored | ST mode | $FA4216, $FA42BA |
| $FF8260/$FF8262 | l | W | $00000600 | TT high mode (in hiresi) | $FA1090 |
| palette $FF8240 | w | R, W | 3; saved value | colour 0 | $FA4222, $FA424A, $FA42E0 |
| v_bas_h/v_bas_m | b | W | 2/0, then 1 | screen base $020000, then $010000 | $FA4256, $FA425C, $FA42A2, $FA42C0 |
| RAM $20000-$457FF | w | W | pattern | 153600 bytes = 1280 x 960 / 8 | $FA4262-$FA428C |

## 3. Bus errors

None expected.

## 4. Interrupts

- MFP channel 15 (GPIP7) at vector $13C: hiresi during the test and monomon
  afterwards. hiresi briefly lowers the IPL to 2 so that a VBL can arrive,
  and waits for lcount ($29E) to be cleared by the VBL handler.
- The VBL vector is saved and restored, but no handler is installed (the
  Falcon's blink routine vbhires at $FA42EC is dead code).

## 5. Timing

There are no measurements. The only delay is one `wait` ($FA0810) before the
mode is restored.

## 6. Error messages

None.

## 7. Differences from Falcon HIRES.S

- The Falcon reads SPConfig instead of GPIP7.
- The Falcon draws a 640x400 pattern ($6666/0 up to $28000).
- The Falcon blinks the screen every 2 s with vbhires and waits 2 s for the
  connection to settle. The TT does neither.

## 8. Unresolved

- Whether hiresi's long write to $FF8260 (which also writes 0 to the byte
  ST shift register) is required behaviour for a TT clone is not tested
  anywhere else.
