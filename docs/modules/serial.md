# S: RS232 loopback test (`serial`, $FA2F9A-$FA327E, data $FAC706-$FAC9A8)

## 1. Purpose and sequence

Menu key **S**. Entry `rs232tst` ($FA2F9A). This is the Falcon `SERIAL.S`, the same code. It tests the MFP #1 68901 USART and the handshake lines on PSG port A and the MFP GPIP. It needs a loopback plug: TxD to RxD, DTR to RI and DCD, RTS to CTS.

1. `consol` bit 1 is set (no terminal I/O) and later restored.
2. PSG register 7 = $C0 (ports A and B output), register 14 = $18 (DTR and RTS high).
3. For each handshake pair: set the `intflg` ($20C) bit, enable the MFP channel, drop the output line, `wait`, check that the handler cleared the bit.
   - DTR to RI: channel 14, bit 6. Failure gives S9.
   - DTR to DCD: channel 1, bit 1. Failure gives SA.
   - RTS to CTS: channel 2, bit 2. Failure gives SB.
4. 9600 bps, UCR $98: polled `xmtrcv` of "No loopback connector\r\n" with 1000 polls per wait.
5. UCR $9C (odd parity): polled `xmtrcv` of $55,$AA,$00,$FF,$E5,$D1 at 300, 600, 1200, 2400, 4800, 9600 and 19200 bps (timer D = 64..1), 32000 polls per wait. A failure prints the rate.
6. Interrupt transfer at 9600: enable channels 9-12; the handlers send 0..$FF and receive into `rcvbyt`. Wait for rcvbyt = $FF (54000 polls), otherwise S5. Then check that `rsostat` bit 6 (TSR underrun) was seen.
7. Overrun: with only channel 11 enabled, send $55, wait for the receive buffer to fill, send $AA, `wait`, read UDR, `wait`. `rsistat` bit 6 (overrun) must be set by the rx-error handler.
8. Show error messages, then Pass/Fail. Restore the rate from `rsrate` ($232).

## 2. Hardware access table

| address | width | R/W | value | purpose |
|---|---|---|---|---|
| $FFFF8800 | B | W | 7, 14 | PSG register select |
| $FFFF8802 | B | W | reg 7 = $C0; reg 14 = $18 | ports output; DTR (bit 4) and RTS (bit 3) high, per Atari's comments |
| $FFFF8802 | B | **RMW** bclr/bset #4, bclr #3 | DTR low/high, RTS low | **the read of $FFFF8802 must return register 14** for the RMW to keep the other port A bits |
| MFP IERA/IMRA/IERB/IMRB | B | via enabint/disint | channels 14 (RI), 1 (DCD), 2 (CTS), 9-12 (USART) | |
| $FFFFFA1D TCDCR | B | W | $11 (in init `setbps` $FA066A) | timer C and timer D prescale /4. Side effect: timer C changes too |
| $FFFFFA25 TDDR | B | W | 1, 2, 4..64 | baud = 19200 / TDDR (2.4576 MHz / 4 / 2 / 16) |
| $FFFFFA29 UCR | B | W | $98 in setbps (clock /16, 8 data, 2 stop, no parity); $9C in step 5 (odd parity) | |
| $FFFFFA2B RSR | B | W 1 / R | bit 7 buffer full, 6 overrun, 5 parity, 4 framing | |
| $FFFFFA2D TSR | B | W 1 / R | bit 7 buffer empty, bit 6 underrun (in the handler) | |
| $FFFFFA2F UDR | B | W/R | data | |
| $FFFF8240 | W | W | $500 | failure |

The MFP USART bit meanings are from the MC68901 data sheet and match the code's use. PSG port A bits follow Atari's SERIAL.S comments. The atari-st-tech corpus gives a different port A map: see section 8.

## 3. Bus errors

None expected or handled.

## 4. Interrupts (handlers in excep)

| channel | vector | handler | action |
|---|---|---|---|
| 14 RI | $138 | $FA10A8 | clear intflg bit 6 |
| 1 DCD | $104 | $FA1606 | clear intflg bit 1 |
| 2 CTS | $108 | $FA15F8 | clear intflg bit 2 |
| 12 rx full | $130 | $FA10B6 | rsistat \|= RSR & $70; rcvbyt = UDR |
| 10 tx empty | $128 | $FA10D4 | rsostat = TSR; if xmtbyt <> $FF, xmtbyt+1 to UDR |
| 11 rx error | $12C | $FA10F6 | rsistat = RSR |
| 9 tx error | $124 | $FA1104 | rsostat = TSR |

All handlers clear their ISR bit (the MFP is in software end-of-interrupt mode).

## 5. Timing (loop counts, all executed from uncached cartridge ROM)

| wait | count | must cover | implied minimum time per loop iteration |
|---|---|---|---|
| `wait` (init $FA0810) after a handshake change | 1000 x `subq.l/bne` | interrupt latency of the GPIP edge | — |
| step 4, polled 9600 | 1000 RSR polls (`xmt3`/`xmt4` $FA31FC) | one 11-bit character (8N2) at 9600 = 1.15 ms | **≥ 1.15 µs** |
| step 5, polled 300 bps | 32000 RSR polls | one 12-bit character (8 + parity + 2 stop) at 300 = 40 ms | ≥ 1.25 µs |
| step 6, interrupt transfer | 54000 polls of `rcvbyt` (`rcvint` $FA30D6, 7 code words, no I/O) | 256 characters at 9600 8N2 ≈ 293 ms | **≥ 5.4 µs** |
| TSR empty wait | same counts | | sets S6 on timeout |

So the test only passes if these loops run at least this slowly. On a real TT they run uncached from the cartridge ROM. A faster re-implementation (cached, or zero-wait-state ROM or MFP) gives S0 and/or S5 although the hardware is fine. The 54000-poll wait in step 6 is the tightest.

## 6. Error codes

`rserror` prints one message per set bit of erflg1:erflg0, bits 0-12 (`rsermsg`):

| bit | code | trigger |
|---|---|---|
| erflg0 0 | S4 data overrun | RSR bit 6 |
| erflg0 1 | S3 parity | RSR bit 5 |
| erflg0 2 | S2 framing | RSR bit 4 |
| erflg0 3 | S1 data mismatch | echo <> sent |
| erflg0 4 | S0 not received | RSR not full within the poll count |
| erflg0 5 | S5 IRQ | step 6 timeout |
| erflg0 6/7 | S7 / S8 | never set in this ROM |
| erflg1 0/1/2 | S9 / SA / SB | handshake interrupt missing |
| erflg1 3 | S6 transmit error (68901) | TSR not empty within the poll count |
| erflg1 4 | SC shorted | never set |
| erflg1 6 | (no message) | no transmitter underrun in step 6 |
| erflg1 7 | (no message) | no overrun interrupt in step 7 |

Any error: Fail, red background, `rsinit` restores the rate.

## 7. Differences from Falcon

None besides addresses. The string `rsbutn` ('Hold down button...') at $FAC7DC is unused, as in Falcon.

## 8. Unresolved

- PSG port A bit map: Atari's comments say bit 4 = DTR and bit 3 = RTS (the ST layout). The corpus lists another map (bit 2 DTR, bit 0 RTS). The code follows Atari's.
- PSG register 14 = $18 also drives bits 1-2 (floppy drive selects, ST layout) low, which selects both drives. This is a side effect, not verified on a TT.
- `DFAC99E` (10 bytes at the end of this data range) is used by audio, not serial.
